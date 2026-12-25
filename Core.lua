-- AutoGear Core.lua: addon object, saved variables, compat helpers, scoring,
-- event routing, and slash commands.
local ADDON, NS = ...

AutoGear = AutoGear or {}
local AG = AutoGear
local getMetadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
AG.version = getMetadata and getMetadata(ADDON, "Version") or "unknown"

-- Forever detection: Interface 16001 (WOW_PROJECT_CAMELOT when defined,
-- else build number check, mirroring Pawn's VgerCore approach).
local _, _, _, interface = GetBuildInfo()
AG.isForever = (WOW_PROJECT_ID ~= nil and WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT)
    or (type(interface) == "number" and interface >= 16000 and interface < 20000)

-- Compat: prefer C_ namespaces, fall back to globals.
local C_Item = C_Item
local C_Container = C_Container

-- Forever returns the classic multi-value list, but the 12.x API docs allow a
-- single ItemInfo table as well. Normalize both so positional reads (min level,
-- equip location, bind type) keep working if the shape changes.
local INFO_FIELDS = {
    "itemName", "itemLink", "itemQuality", "itemLevel", "itemMinLevel",
    "itemType", "itemSubType", "itemStackCount", "itemEquipLoc", "itemTexture",
    "sellPrice", "classID", "subclassID", "bindType", "expansionID", "setID",
    "isCraftingReagent", "itemDescription",
}

function AG.GetItemInfo(link)
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not fn then return nil end
    local values = { fn(link) }
    if #values == 1 and type(values[1]) == "table" then
        local info = values[1]
        local out = {}
        for i, key in ipairs(INFO_FIELDS) do out[i] = info[key] end
        return unpack(out, 1, #INFO_FIELDS)
    end
    return unpack(values)
end

function AG.GetItemInfoInstant(link)
    if C_Item and C_Item.GetItemInfoInstant then
        return C_Item.GetItemInfoInstant(link)
    end
    return nil
end

-- Equip location string (INVTYPE_*) from the instant cache, falling back to
-- the full GetItemInfo shape.
function AG.InvTypeOf(link)
    if not link then return nil end
    local _, _, _, invType = AG.GetItemInfoInstant(link)
    if invType and invType ~= "" then return invType end
    local _, _, _, _, _, _, _, _, itemEquipLoc = AG.GetItemInfo(link)
    if itemEquipLoc and itemEquipLoc ~= "" then return itemEquipLoc end
    return nil
end

-- Shield policy shared by auto-equip and the quest picker:
--  * only classes with vanilla shield proficiency may use one at all
--    (IsEquippableItem cannot be trusted for this on Forever);
--  * a shield only replaces a shield already worn next to a one-hand weapon,
--    so dual-wield and 2H setups are never converted to sword-and-board.
local SHIELD_CLASSES = { WARRIOR = true, PALADIN = true, SHAMAN = true }
function AG.CanUseShieldSetup()
    if type(UnitClass) ~= "function" then return false end
    local _, class = UnitClass("player")
    if not (class and SHIELD_CLASSES[class]) then return false end
    local main, off = GetInventoryItemLink("player", 16), GetInventoryItemLink("player", 17)
    if not (main and off) then return false end
    local mainType = AG.InvTypeOf(main)
    return (mainType == "INVTYPE_WEAPON" or mainType == "INVTYPE_WEAPONMAINHAND")
        and AG.InvTypeOf(off) == "INVTYPE_SHIELD"
end

-- Equippability lives in C_Item on current clients; the old global wrappers
-- are gone. Testing only the global skipped every bag item silently. Item IDs
-- are what Blizzard's own UI passes. IsUsableItem is deliberately not used as
-- an equipment gate: on Forever it reports false for ordinary gear.
function AG.IsEquippable(link)
    local fn = (C_Item and C_Item.IsEquippableItem) or IsEquippableItem
    if not fn then return true end
    local id = AG.GetItemInfoInstant(link)
    local ok, result = pcall(fn, id or link)
    if not ok then ok, result = pcall(fn, link) end
    if not ok or result == nil then return true end
    return result
end

-- Item class and subclass (LE_ITEM_CLASS_*, LE_ITEM_ARMOR_*) from the instant
-- cache, falling back to the full GetItemInfo shape when it is not populated.
function AG.ItemClassOf(link)
    if not link then return nil, nil end
    local ok, _, _, _, _, _, classID, subclassID = pcall(AG.GetItemInfoInstant, link)
    if ok and type(classID) == "number" then return classID, subclassID end
    local _, _, _, _, _, _, _, _, _, _, _, classID2, subclassID2 = AG.GetItemInfo(link)
    if type(classID2) == "number" then return classID2, subclassID2 end
    return nil, nil
end

-- Armor gate. IsEquippableItem passes armor a class was never trained for on
-- Forever, and every class may still wear the lighter tiers. AutoGear only
-- equips the heaviest type the character can currently wear: plate for
-- warriors/paladins at 40, mail for hunters/shamans at 40, leather for
-- druids/rogues, cloth for priests/mages/warlocks. Lighter tiers are not
-- upgrades once the heavier one is available — Forever's 5% primary-stat
-- bonus only applies when the whole set matches the class's armor type.
-- The spellbook knows exactly which passives this character has trained
-- (mail and plate still come from the trainer at 40 on Forever); the
-- class/level table mirrors those trainer requirements when it cannot answer.
local ARMOR_SKILL = { [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate Mail" }
local ARMOR_LEVEL = {
    [2] = { DRUID = 1, HUNTER = 1, PALADIN = 1, ROGUE = 1, SHAMAN = 1, WARRIOR = 1 },
    [3] = { HUNTER = 40, PALADIN = 1, SHAMAN = 40, WARRIOR = 1 },
    [4] = { PALADIN = 40, WARRIOR = 40 },
}

local function SpellbookKnows(name)
    local find = C_SpellBook and C_SpellBook.FindSpellBookSlotForSpell
    if type(find) ~= "function" then return nil end
    -- includeHidden/includeOffSpec so replaced or off-spec passives still count
    -- (a proficiency trained in another spec is still a proficiency).
    local ok, slot = pcall(find, name, true, true, false, true)
    if not ok then return nil end
    return slot ~= nil and slot ~= 0
end

local function SpellbookKnowsAny(names)
    for i = 1, #names do
        if SpellbookKnows(names[i]) == true then return true end
    end
    return false
end

-- Highest armor subclass this character may wear right now. "Cloth" is the
-- canary for readable proficiency passives; when they are visible they are
-- authoritative (a missing passive means "not trained yet"), and the
-- class/level table is only the fallback.
local function BestArmorSubclass(class, level)
    local best = 1
    if SpellbookKnows("Cloth") == true then
        for subclass = 2, 4 do
            if SpellbookKnows(ARMOR_SKILL[subclass]) == true then best = subclass end
        end
        return best
    end
    for subclass = 2, 4 do
        local needed = ARMOR_LEVEL[subclass] and ARMOR_LEVEL[subclass][class]
        if needed and level >= needed then best = subclass end
    end
    return best
end

-- Armor tier of an item (1 cloth .. 4 plate), or nil when the item is not
-- tiered armor (weapons, shields, relics, misc).
function AG.ArmorSubclassOf(link)
    local classID, subclassID = AG.ItemClassOf(link)
    if classID ~= 4 or type(subclassID) ~= "number" or subclassID < 1 or subclassID > 4 then
        return nil
    end
    return subclassID
end

-- Highest armor tier the character may wear right now (1..4), or nil when
-- the client can't be read. Same source as the gate: spellbook passives
-- first, class/level table as fallback.
function AG.BestArmorSubclass()
    if type(UnitClass) ~= "function" then return nil end
    local _, class = UnitClass("player")
    if not class then return nil end
    local level = (type(UnitLevel) == "function" and UnitLevel("player")) or 0
    if type(level) ~= "number" or level <= 0 then return nil end
    return BestArmorSubclass(class, level)
end

-- Relics are class-bound (ItemArmorSubclass 7 libram, 8 idol, 9 totem,
-- 10 sigil); the client refuses a relic the class cannot use.
local RELIC_CLASS = { [7] = "PALADIN", [8] = "DRUID", [9] = "SHAMAN", [10] = "DEATHKNIGHT" }

function AG.CanUseArmor(link)
    local classID, subclassID = AG.ItemClassOf(link)
    if classID ~= 4 then return true end -- not armor: other gates decide
    local relic = RELIC_CLASS[subclassID]
    if relic then
        if type(UnitClass) ~= "function" then return true end
        local _, class = UnitClass("player")
        return not class or class == relic
    end
    if type(subclassID) ~= "number" or subclassID < 1 or subclassID > 4 then
        return true -- misc armor, shields: not tiered
    end
    -- Cloaks are itemized as cloth but have no heavier counterpart.
    if AG.InvTypeOf(link) == "INVTYPE_CLOAK" then return true end
    local best = AG.BestArmorSubclass()
    if not best then return true end
    return subclassID == best
end

-- Off-hand weapons need the client's dual-wield ability; held-in-off-hand
-- items (orbs, books) do not. CanDualWield is the client's own answer.
function AG.CanDualWield()
    if type(CanDualWield) ~= "function" then return true end
    local ok, can = pcall(CanDualWield)
    if not ok or can == nil then return true end
    return can == true
end

-- Weapon proficiency gate. The client refuses equips for weapons the
-- character has no proficiency in, and IsEquippableItem does not report it.
-- The authoritative source is the character's skill lines (the Skills tab):
-- Blizzard_UIPanels_Game/Camelot/SkillsFrame.lua enumerates the weapon lines
-- by id (43 Swords, 44 Axes, 45 Bows, 46 Guns, 54 Maces, 55 Two-Handed
-- Swords, 136 Staves, 160 Two-Handed Maces, 162 Fist Weapons/Unarmed,
-- 172 Two-Handed Axes, 173 Daggers, 176 Thrown, 226 Crossbows, 228 Wands,
-- 229 Polearms), and those are exactly what the client enforces. Weapon
-- subclasses are ItemWeaponSubclass ids. The spellbook passives are a
-- fallback for clients where C_SkillInfo is unavailable; if neither source
-- can be read, allow the weapon and let the refused-equip backoff handle it
-- rather than block legal gear.
local WEAPON_SKILLS = {
    [0]  = { ids = { 44 },  names = { "Axes", "Axe", "One-Handed Axes", "One-Handed Axe" } },
    [1]  = { ids = { 172 }, names = { "Two-Handed Axes", "Two-Handed Axe", "2H Axes", "2H Axe" } },
    [2]  = { ids = { 45 },  names = { "Bows", "Bow" } },
    [3]  = { ids = { 46 },  names = { "Guns", "Gun" } },
    [4]  = { ids = { 54 },  names = { "Maces", "Mace", "One-Handed Maces", "One-Handed Mace" } },
    [5]  = { ids = { 160 }, names = { "Two-Handed Maces", "Two-Handed Mace", "2H Maces", "2H Mace" } },
    [6]  = { ids = { 229 }, names = { "Polearms", "Polearm" } },
    [7]  = { ids = { 43 },  names = { "Swords", "Sword", "One-Handed Swords", "One-Handed Sword" } },
    [8]  = { ids = { 55 },  names = { "Two-Handed Swords", "Two-Handed Sword", "2H Swords", "2H Sword" } },
    [10] = { ids = { 136 }, names = { "Staves", "Staff" } },
    -- Bearclaw/Catclaw are unused item subclasses; Unarmed carries fist
    -- weapons, and all three share the one skill line.
    [11] = { ids = { 162 }, names = { "Fist Weapons", "Fist Weapon", "Unarmed" } },
    [12] = { ids = { 162 }, names = { "Fist Weapons", "Fist Weapon", "Unarmed" } },
    [13] = { ids = { 162 }, names = { "Fist Weapons", "Fist Weapon", "Unarmed" } },
    [15] = { ids = { 173 }, names = { "Daggers", "Dagger" } },
    [16] = { ids = { 176 }, names = { "Thrown", "Throwing" } },
    [18] = { ids = { 226 }, names = { "Crossbows", "Crossbow" } },
    [19] = { ids = { 228 }, names = { "Wands", "Wand" } },
}

-- Skill lines: { byID = {...}, byName = {...} }, or false when unreadable.
local skillLines
local function ReadSkillLines()
    if skillLines ~= nil then return skillLines or nil end
    local function finish(byID, byName)
        skillLines = { byID = byID, byName = byName }
        return skillLines
    end
    local info = C_SkillInfo
    if info and type(info.GetNumSkillLines) == "function" and type(info.GetSkillLineInfo) == "function" then
        local ok, n = pcall(info.GetNumSkillLines)
        if ok and type(n) == "number" and n > 0 then
            local byID, byName = {}, {}
            for i = 1, n do
                local ok2, entry = pcall(info.GetSkillLineInfo, i)
                if ok2 and type(entry) == "table" then
                    if type(entry.skillID) == "number" then byID[entry.skillID] = true end
                    if type(entry.name) == "string" then byName[entry.name:lower()] = true end
                end
            end
            return finish(byID, byName)
        end
    end
    if type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
        local ok, n = pcall(GetNumSkillLines)
        if ok and type(n) == "number" and n > 0 then
            local byName = {}
            for i = 1, n do
                local ok2, name = pcall(GetSkillLineInfo, i)
                if ok2 and type(name) == "string" then byName[name:lower()] = true end
            end
            return finish({}, byName)
        end
    end
    skillLines = false
    return nil
end

local weaponSkillsReadable
local function AnyWeaponSkillKnown()
    if weaponSkillsReadable == nil then
        weaponSkillsReadable = false
        for _, skill in pairs(WEAPON_SKILLS) do
            if SpellbookKnowsAny(skill.names) then weaponSkillsReadable = true break end
        end
    end
    return weaponSkillsReadable
end

-- Cleared when skills change. Returns true when the known skill-line set
-- actually changed, so callers only drop the refused-equip backoff for real
-- training (SKILL_LINES_CHANGED also fires on profession skill-ups).
function AG.ResetSpellbookCache()
    local before = skillLines and skillLines.byID or nil
    skillLines = nil
    weaponSkillsReadable = nil
    local lines = ReadSkillLines()
    if not (lines and before) then return false end
    for id in pairs(lines.byID) do
        if before[id] ~= true then return true end
    end
    for id in pairs(before) do
        if lines.byID[id] ~= true then return true end
    end
    return false
end

function AG.CanUseWeapon(link)
    local classID, subclassID = AG.ItemClassOf(link)
    if classID ~= 2 then return true end -- not a weapon
    local skill = WEAPON_SKILLS[subclassID]
    if not skill then return true end -- warglaive/misc/fishing pole: other gates decide
    local lines = ReadSkillLines()
    if lines then
        for _, id in ipairs(skill.ids) do
            if lines.byID[id] then return true end
        end
        for _, name in ipairs(skill.names) do
            if lines.byName[name:lower()] then return true end
        end
        return false
    end
    if AnyWeaponSkillKnown() then
        return SpellbookKnowsAny(skill.names)
    end
    return true
end

-- Right-click-equip a bag item by location: the proven path (BagBrother and
-- Scrap equip through it). Returns true when the client accepted the call.
function AG.UseBagItem(bag, invSlot)
    if not (bag and invSlot) or InCombatLockdown() then return false end
    if C_Container and C_Container.UseContainerItem then
        return pcall(C_Container.UseContainerItem, bag, invSlot)
    elseif UseContainerItem then
        return pcall(UseContainerItem, bag, invSlot)
    end
    return false
end

-- Equip paths, most specific first. EquipItemByName targets an exact slot but
-- is unproven on Forever, so a raised error falls through to the bag use path
-- instead of aborting the scan. RunScan verifies the outcome afterwards.
function AG.EquipAction(action)
    if InCombatLockdown() or AG.BagItemLink(action.bag, action.invSlot) ~= action.link then return false end
    if not action.sameItemCopies and C_Item and C_Item.EquipItemByName then
        if pcall(C_Item.EquipItemByName, action.link, action.slot) then return "name" end
    elseif not action.sameItemCopies and EquipItemByName then
        if pcall(EquipItemByName, action.link, action.slot) then return "name" end
    end
    if action.canUseBag and AG.UseBagItem(action.bag, action.invSlot) then return "use" end
    return false
end

-- True when the client can equip into an exact slot. Without it the fallback
-- "use" call picks its own slot, so dual-slot upgrades must beat BOTH sides.
function AG.HasSlotTargetedEquip()
    return (C_Item and C_Item.EquipItemByName) or EquipItemByName
end

-- Bag helpers across C_Container / legacy APIs.
local NUM_BAG_SLOTS = NUM_BAG_SLOTS or 4
function AG.BagItemLink(bag, slot)
    local getLink = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
    if getLink then return getLink(bag, slot) end
end

function AG.EachBagSlot(fn)
    for bag = 0, NUM_BAG_SLOTS do
        local slots = 0
        if C_Container and C_Container.GetContainerNumSlots then
            slots = C_Container.GetContainerNumSlots(bag) or 0
        elseif GetContainerNumSlots then
            slots = GetContainerNumSlots(bag) or 0
        end
        for slot = 1, slots do
            local link = AG.BagItemLink(bag, slot)
            if link then fn(bag, slot, link) end
        end
    end
end

-- Saved variables.
local DEFAULTS = { specKey = nil, scaleName = nil, autoQuest = true, autoEquip = true, equipBinds = false, verbose = true, lockWeapons = true, skipTools = true, toolHold = true, minimapShown = true, minimapAngle = 220 }
local function ApplyDefaults(db)
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then db[k] = v end
    end
    return db
end

-- Settings are saved per character. The saved root holds every character's
-- profile in `chars`; a metatable forwards AutoGearDB.<setting> to the active
-- one, so the rest of the addon keeps using AutoGearDB unchanged. A character
-- seen for the first time inherits the shared options (not spec/scale) from
-- another character of the same class.
local SETTING_KEYS = {
    "questMode", "equipMode", "lockedSlots",
    "specKey", "scaleName", "scalePinned", "autoQuest", "autoEquip", "equipBinds",
    "verbose", "lockWeapons", "skipTools", "toolHold", "minimapShown", "minimapAngle", "log",
}

local DB_SCHEMA = 3

local function IsRootKey(key)
    return key == "chars" or key == "schema" or key == "activeKey"
end

local function CopySharedSettings(from, to)
    for _, key in ipairs(SETTING_KEYS) do
        if key ~= "specKey" and key ~= "scaleName" and key ~= "scalePinned" and key ~= "lockedSlots" and key ~= "log" then
            if to[key] == nil and from[key] ~= nil then to[key] = from[key] end
        end
    end
end

-- Forever characters are "Name Surname" and names are regionally unique.
-- UnitName() only returns the first part there, and GetRealmName() can still be
-- empty during startup, so the old "<first name> - <realm>" key both collided
-- between characters sharing a first name and split one character across two
-- profiles. Read the full identity instead.
local NAME_FUNCS = { "UnitFullName", "UnitNameUnmodified", "UnitName" }
local function PlayerIdentity()
    for i = 1, #NAME_FUNCS do
        local fn = _G[NAME_FUNCS[i]]
        if type(fn) == "function" then
            local ok, name, tail = pcall(fn, "player")
            if ok and type(name) == "string" and name ~= "" then
                if type(tail) ~= "string" or tail == "" then tail = nil end
                return name, tail
            end
        end
    end
    return nil, nil
end

-- Stable storage key, or nil while the client has not supplied the identity yet
-- (retried at PLAYER_LOGIN). Never fall back to a first name alone: that is
-- exactly what merged different characters into one profile.
function NS.CharacterKey()
    local name, tail = PlayerIdentity()
    if not name then return nil end
    if AG.isForever then
        -- Surname is mandatory here; a missing one means "not ready yet".
        return tail and (name .. " " .. tail) or nil
    end
    -- Elsewhere the second return is the realm.
    local realm = tail or (GetRealmName and GetRealmName())
    if type(realm) ~= "string" or realm == "" then return nil end
    return name .. " - " .. realm
end

local function SpecBelongsTo(specKey, classToken)
    local spec = specKey and NS.SPEC_BY_KEY and NS.SPEC_BY_KEY[specKey]
    return spec ~= nil and (not classToken or spec.class == classToken)
end

local function LastLogStamp(profile)
    local log = type(profile.log) == "table" and profile.log
    local entry = log and log[#log]
    return (type(entry) == "table" and entry.t) or ""
end

local function InstallForwarding(root)
    local mt = getmetatable(root)
    if not mt then
        mt = {}
        setmetatable(root, mt)
    end
    mt.__index = function(t, k)
        if IsRootKey(k) then return rawget(t, k) end
        local chars, activeKey = rawget(t, "chars"), rawget(t, "activeKey")
        local active = chars and activeKey and chars[activeKey]
        return active and active[k]
    end
    mt.__newindex = function(t, k, v)
        if IsRootKey(k) then rawset(t, k, v) return end
        local chars = rawget(t, "chars")
        if type(chars) ~= "table" then
            chars = {}
            rawset(t, "chars", chars)
        end
        local activeKey = rawget(t, "activeKey")
        if not activeKey then
            -- Identity not resolved yet: keep the value raw for the next init
            -- to fold in rather than dropping it.
            rawset(t, k, v)
            return
        end
        local active = chars[activeKey]
        if type(active) ~= "table" then
            active = {}
            chars[activeKey] = active
        end
        active[k] = v
    end
end

-- Returns true when the per-character store is ready. False means the client
-- has not given us the name/class yet; PLAYER_LOGIN retries.
function NS.InitSettingsDB()
    local root = type(AutoGearDB) == "table" and AutoGearDB or {}
    AutoGearDB = root
    local key = NS.CharacterKey()
    local classToken = UnitClass and select(2, UnitClass("player")) or nil
    if not key or not classToken then return false end

    local chars = rawget(root, "chars")
    if type(chars) ~= "table" then
        chars = {}
        rawset(root, "chars", chars)
    end

    -- Settings stored directly on the root (a flat schema-1 DB, or a write made
    -- before the character was known) belong to this character. They must be
    -- folded in and removed: a raw key permanently shadows every profile
    -- because __index/__newindex only run for keys the table does not have, and
    -- saved metatables are not restored on load.
    local stray
    for i = 1, #SETTING_KEYS do
        local setting = SETTING_KEYS[i]
        local value = rawget(root, setting)
        if value ~= nil then
            stray = stray or {}
            stray[setting] = value
            rawset(root, setting, nil)
        end
    end
    if stray and stray.specKey and not SpecBelongsTo(stray.specKey, classToken) then
        stray.specKey, stray.scaleName, stray.scalePinned = nil, nil, nil
    end

    local profile = chars[key]
    local fresh = type(profile) ~= "table"
    if fresh then
        profile = {}
        chars[key] = profile
    elseif profile.class and profile.class ~= classToken then
        -- Same key, different class: the character was recreated under this
        -- name, so its old spec/scale no longer apply.
        profile.specKey, profile.scaleName, profile.scalePinned = nil, nil, nil
        profile.log = nil
    end

    -- Schema 2 keyed profiles by first name + realm. The realm part is
    -- unreliable (empty at some logins, the real realm name at others), so
    -- find every "<first name> - ..." profile rather than reconstructing the
    -- key. Import the ones that belong to this class (newest last-log first)
    -- and then drop them; they are the duplicated/shared profiles this fix
    -- exists to remove.
    local first = key:match("^(%S+)")
    local legacyPrefix = first .. " - "
    local legacyKeys = {}
    for otherKey in pairs(chars) do
        if otherKey ~= key and otherKey:sub(1, #legacyPrefix) == legacyPrefix then
            legacyKeys[#legacyKeys + 1] = otherKey
        end
    end
    if fresh and #legacyKeys > 0 then
        local primary, others = nil, {}
        for i = 1, #legacyKeys do
            local old = chars[legacyKeys[i]]
            if legacyKeys[i] ~= key and type(old) == "table" and old.class == classToken then
                others[#others + 1] = old
                local valid = SpecBelongsTo(old.specKey, classToken)
                if not primary
                    or (valid and not primary.valid)
                    or (valid == primary.valid and LastLogStamp(old) >= LastLogStamp(primary.profile)) then
                    primary = { profile = old, valid = valid }
                end
            end
        end
        if primary then
            local ordered = { primary.profile }
            for i = 1, #others do
                if others[i] ~= primary.profile then ordered[#ordered + 1] = others[i] end
            end
            for i = 1, #ordered do
                local src = ordered[i]
                for s = 1, #SETTING_KEYS do
                    local setting = SETTING_KEYS[s]
                    if profile[setting] == nil and src[setting] ~= nil then
                        profile[setting] = src[setting]
                    end
                end
            end
        end
    end

    -- Root strays fill gaps only, so an existing profile is never overwritten.
    if stray then
        for setting, value in pairs(stray) do
            if profile[setting] == nil then profile[setting] = value end
        end
    end

    profile.class = classToken

    if fresh and not stray then
        -- Copy the toggles from another character of the same class, but
        -- never the spec or scale: those are matched for this character.
        local template
        for otherKey, other in pairs(chars) do
            if otherKey ~= key and type(other) == "table" and other.class == classToken then
                template = other
                break
            end
        end
        if template then CopySharedSettings(template, profile) end
    end

    -- First-name profiles of this class are redundant now: their settings
    -- were imported above, or (profile already existed) were migrated by an
    -- earlier run. Keep them if the import did not run, in case they hold
    -- later writes from a login that could not resolve the full name.
    if fresh then
        for i = 1, #legacyKeys do
            local old = chars[legacyKeys[i]]
            if type(old) == "table" and old.class == classToken then
                chars[legacyKeys[i]] = nil
            end
        end
    end

    rawset(root, "activeKey", key)
    rawset(root, "schema", DB_SCHEMA)
    InstallForwarding(root)
    return true
end

local automationKeys = { quest = "autoQuest", equip = "autoEquip" }

function AG.GetMode(kind)
    local db = AutoGearDB
    if not db then return "off" end
    local mode = db[kind .. "Mode"]
    if mode == "recommend" then return mode end
    return db[automationKeys[kind]] and "automatic" or "off"
end

function AG.SetSetting(key, value)
    if not AutoGearDB then return end
    AutoGearDB[key] = value
    if key == "scaleName" and NS.ResetFailedLinks then NS.ResetFailedLinks() end
    if key == "questMode" and NS.OnQuestComplete and NS.QuestRewardOpen() then
        NS.OnQuestComplete()
    end
    if NS.UI then NS.UI.Refresh() end
    if key == "minimapShown" and NS.Minimap then NS.Minimap.Refresh() end
    if key ~= "verbose" and key ~= "minimapShown" and NS.OnBagsChanged then
        NS.OnBagsChanged("SETTINGS_CHANGED")
    end
end

function AG.SetMode(kind, mode)
    AutoGearDB[automationKeys[kind]] = mode == "automatic"
    AG.SetSetting(kind .. "Mode", mode)
end

function AG.GetSpec()
    local key = AutoGearDB and AutoGearDB.specKey or nil
    return key and NS.SPEC_BY_KEY[key] or nil
end

function AG.SetSpec(spec)
    AutoGearDB.specKey = spec and spec.key or nil
    -- Re-suggest the Pawn scale whenever the target spec changes, unless the
    -- user pinned a scale explicitly with "/ag scale <name>".
    if spec and not (AutoGearDB and AutoGearDB.scalePinned) then
        local suggested = NS.Pawn.SuggestScale(spec)
        AutoGearDB.scaleName = suggested
    end
    if NS.OnBagsChanged then NS.OnBagsChanged("SPEC_CHANGED") end
    if NS.ResetFailedLinks then NS.ResetFailedLinks() end
    if NS.UI and NS.UI.Refresh then NS.UI.Refresh() end
end

-- C_Item.GetItemStats() keys are GlobalStrings constant names. Normalize the
-- spelling before lookup so client-side key drift (ARMOR vs RESISTANCE0_NAME,
-- FIRE_DAMAGE_DONE vs FIRE_SPELL_DAMAGE, legacy regen names) still lands on
-- the Pawn-style stat names used by Specs.lua weights.
local STAT_ALIASES = {
    STRENGTH = "Strength",
    AGILITY = "Agility",
    STAMINA = "Stamina",
    INTELLECT = "Intellect",
    SPIRIT = "Spirit",
    MANA = "Mana",
    HEALTH = "Health",
    ARMOR = "Armor",
    EXTRA_ARMOR = "Armor",
    POWER_REGEN0 = "Mp5",
    MANA_REGENERATION = "Mp5",
    HEALTH_REGEN = "Hp5",
    HEALTH_REGENERATION = "Hp5",
    ATTACK_POWER = "Ap",
    RANGED_ATTACK_POWER = "Rap",
    FERAL_ATTACK_POWER = "FeralAp",
    SPELL_DAMAGE_DONE = "SpellDamage",
    SPELL_HEALING_DONE = "Healing",
    SPELL_POWER = "SpellPower",
    DAMAGE_PER_SECOND = "Dps",
    DAMAGE_PER_SECOND_SHORT_RANGED = "Dps",
    HIT_RATING = "HitRating",
    HIT_MELEE_RATING = "HitRating",
    HIT_RANGED_RATING = "HitRating",
    HIT_SPELL_RATING = "SpellHitRating",
    CRIT_RATING = "CritRating",
    CRIT_MELEE_RATING = "CritRating",
    CRIT_RANGED_RATING = "CritRating",
    CRIT_SPELL_RATING = "SpellCritRating",
    HASTE_RATING = "HasteRating",
    HASTE_MELEE_RATING = "HasteRating",
    HASTE_RANGED_RATING = "HasteRating",
    HASTE_SPELL_RATING = "SpellHasteRating",
    SPELL_PENETRATION = "SpellPenetration",
    DEFENSE_SKILL_RATING = "DefenseRating",
    DODGE_RATING = "DodgeRating",
    PARRY_RATING = "ParryRating",
    BLOCK_RATING = "BlockRating",
    BLOCK_VALUE = "BlockValue",
    EXPERTISE_RATING = "ExpertiseRating",
    EXPERTISE_MELEE_RATING = "ExpertiseRating",
    EXPERTISE_RANGED_RATING = "ExpertiseRating",
    ARMOR_PENETRATION_RATING = "ArmorPenetration",
    ARMOR_PENETRATION = "ArmorPenetration",
    RESILIENCE_RATING = "ResilienceRating",
    FIRE_DAMAGE_DONE = "FireSpellDamage",
    FIRE_SPELL_DAMAGE = "FireSpellDamage",
    FROST_DAMAGE_DONE = "FrostSpellDamage",
    FROST_SPELL_DAMAGE = "FrostSpellDamage",
    ARCANE_DAMAGE_DONE = "ArcaneSpellDamage",
    ARCANE_SPELL_DAMAGE = "ArcaneSpellDamage",
    SHADOW_DAMAGE_DONE = "ShadowSpellDamage",
    SHADOW_SPELL_DAMAGE = "ShadowSpellDamage",
    NATURE_DAMAGE_DONE = "NatureSpellDamage",
    NATURE_SPELL_DAMAGE = "NatureSpellDamage",
    HOLY_DAMAGE_DONE = "HolySpellDamage",
    HOLY_SPELL_DAMAGE = "HolySpellDamage",
}

-- GetItemStats keys are global-string *names*, not their localized values, so
-- these must be literal keys. (The old value-keyed form never matched, which
-- silently dropped armor and resistances from the built-in weights.)
local RESIST_NAMES = {
    ["RESISTANCE0_NAME"] = "Armor",
    ["RESISTANCE1_NAME"] = "HolyResist",
    ["RESISTANCE2_NAME"] = "FireResist",
    ["RESISTANCE3_NAME"] = "NatureResist",
    ["RESISTANCE4_NAME"] = "FrostResist",
    ["RESISTANCE5_NAME"] = "ShadowResist",
    ["RESISTANCE6_NAME"] = "ArcaneResist",
}
-- Some clients key the stats table by the localized string instead; accept
-- both shapes. Build the aliases first so the table is not modified in pairs().
do
    local extra = {}
    for literal, stat in pairs(RESIST_NAMES) do
        local localized = _G[literal]
        if type(localized) == "string" and localized ~= literal then extra[localized] = stat end
    end
    for k, v in pairs(extra) do RESIST_NAMES[k] = v end
end

local function StatNameForKey(key)
    if type(key) ~= "string" then return nil end
    local name = RESIST_NAMES[key]
    if name then return name end
    local mod = key:match("^ITEM_MOD_(.+)$")
    if not mod then return nil end
    return STAT_ALIASES[mod:gsub("_SHORT$", "")]
end

function AG.GetItemStats(link)
    local fn = (C_Item and C_Item.GetItemStats) or GetItemStats
    if not fn then return nil end
    local ok, stats = pcall(fn, link)
    if ok and type(stats) == "table" then return stats end
    return nil
end

-- Unified scoring: Pawn scale value first, built-in spec weights fallback
-- (which also covers items Pawn hasn't cached yet). Returns (score, source)
-- where source is "pawn:<scale>", "weights:<SPECKEY>", or nil.
function AG.ScoreBuiltIn(link)
    local spec = AG.GetSpec()
    if spec then
        -- GetItemStats exposes no reliable weapon DPS, so built-in weights would
        -- score every weapon 0 (and never upgrade it) without Pawn. Score
        -- weapons by item level instead; the candidate and the worn weapon use
        -- the same path, so the per-slot comparison stays consistent.
        local classID = AG.ItemClassOf(link)
        if classID == 2 then
            local ok, ilvl = pcall(function() return select(4, AG.GetItemInfo(link)) end)
            if ok and type(ilvl) == "number" and ilvl > 0 then
                return ilvl, "ilevel:weapon"
            end
        end
        local stats = AG.GetItemStats(link)
        if stats then
            local total = 0
            for rawStat, rawQty in pairs(stats) do
                local stat = StatNameForKey(rawStat) or rawStat
                local w = spec.weights[stat]
                local qty = tonumber(rawQty)
                if type(w) == "number" and type(qty) == "number" then
                    total = total + w * qty
                end
            end
            return total, "weights:" .. spec.key
        end
    end
    return nil, nil
end

-- Lock a scoring source for a complete decision, including the worn items.
function AG.NewScorer()
    local scale
    if NS.Pawn.IsAvailable() then
        scale = (AutoGearDB and AutoGearDB.scaleName) or NS.Pawn.SuggestScale(AG.GetSpec())
    end
    local values, pawnIncomplete = {}, false
    local function Score(link)
        if values[link] then return values[link].score, values[link].source end
        local value, source
        if scale then
            value = NS.Pawn.Score(link, scale)
            source = "Pawn: " .. NS.Pawn.ScaleLabel(scale)
            if value == nil then pawnIncomplete = true end
        else
            value, source = AG.ScoreBuiltIn(link)
            if source then source = source:find("^ilevel") and "Built-in: weapon item level" or "Built-in weights" end
        end
        values[link] = { score = value, source = source }
        return value, source
    end
    local function Fallback()
        if not pawnIncomplete then return false end
        scale, values, pawnIncomplete = nil, {}, false
        return true
    end
    return Score, Fallback
end

function AG.Score(link)
    local score, fallback = AG.NewScorer()
    local value, source = score(link)
    if fallback() then return score(link) end
    return value, source
end

function AG.Reply(msg)
    print("|cff7fd4ffAutoGear|r " .. tostring(msg))
end

function AG.Say(msg)
    if AutoGearDB and not AutoGearDB.verbose then return end
    AG.Reply(msg)
end

-- In-addon debug log: ring buffer in SavedVariables (survives reloads, and
-- readable from WTF/Account/<acct>/SavedVariables/AutoGearDB.lua when chat
-- can't be copied). /ag log views it in game.
local LOG_CAP = 120
function AG.Log(msg)
    if not AutoGearDB then return end
    local log = AutoGearDB.log
    if type(log) ~= "table" then log = {} AutoGearDB.log = log end
    local stamp = (date and date("%H:%M:%S")) or "?"
    log[#log + 1] = { t = stamp, msg = tostring(msg):sub(1, 220) }
    while #log > LOG_CAP do table.remove(log, 1) end
end

-- True when the Pawn addon is installed and will load (or already loaded),
-- so "not found" is only claimed when Pawn genuinely isn't there.
function AG.IsPawnLoadable()
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, "Pawn")
        if ok and loaded then return true end
    end
    if IsAddOnLoaded and IsAddOnLoaded("Pawn") then return true end
    return false
end

function AG.Status()
    local spec = AG.GetSpec()
    local pawn = NS.Pawn.IsAvailable() and "ready" or "not loaded"
    local scale = AutoGearDB and AutoGearDB.scaleName
    if scale and NS.Pawn.IsAvailable() then
        scale = NS.Pawn.ScaleLabel(scale) .. " [" .. scale .. "]"
    end
    print("|cff7fd4ffAutoGear|r v" .. AG.version .. (AG.isForever and " (Forever 16001)" or ""))
    print("  Character: " .. tostring(NS.CharacterKey() or "?") .. " (settings saved per character)")
    print("  Spec: " .. (spec and (spec.className .. " " .. spec.name) or "|cffff8888not set|r  (/ag spec <class> <spec>)"))
    print("  Pawn: " .. pawn .. "  Scale: " .. tostring(scale or "auto"))
    print("  Quest rewards: " .. AG.GetMode("quest") .. "  Bag upgrades: " .. AG.GetMode("equip") .. "  BoE: " .. (AutoGearDB and AutoGearDB.equipBinds and "ON" or "OFF"))
    print("  Weapon setup: " .. (AutoGearDB and AutoGearDB.lockWeapons == false and "FREE (2H can replace 1H+off-hand)" or "LOCKED") .. "  Skip tools: " .. (AutoGearDB and AutoGearDB.skipTools == false and "OFF" or "ON"))
    print("  Keep worn tools equipped: " .. (AutoGearDB and AutoGearDB.toolHold == false and "OFF" or "ON"))
end

-- Event routing.
local frame = CreateFrame("Frame", "AutoGearFrame")
AG.frame = frame
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("QUEST_COMPLETE")
frame:RegisterEvent("QUEST_FINISHED")
frame:RegisterEvent("QUEST_TURNED_IN")
frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
frame:RegisterEvent("BAG_UPDATE_DELAYED")
frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
frame:RegisterEvent("PLAYER_LEVEL_UP")
frame:RegisterEvent("SPELLS_CHANGED")
frame:RegisterEvent("SKILL_LINES_CHANGED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        local name = ...
        if name == ADDON then NS.OnAddonLoaded()
        elseif name == "Pawn" then NS.OnPawnLoaded() end -- Pawn loads after us; re-check then
    elseif event == "PLAYER_LOGIN" then
        -- The character's full name is only certain at login on Forever, so
        -- the per-character store is usually built here, not at ADDON_LOADED.
        if not NS.FinishStartup() then
            print("|cffff5555AutoGear|r could not read your character name; settings for this session are not saved per character.")
        end
        -- Pawn finishes initializing around login too; adopting its scale
        -- here covers a Pawn whose ADDON_LOADED came before ours.
        NS.OnPawnLoaded()
        if NS.Minimap and NS.Minimap.Init then pcall(NS.Minimap.Init) end
        NS.OnBagsChanged("PLAYER_LOGIN")
    elseif event == "QUEST_TURNED_IN" then
        NS.OnQuestTurnedIn(...)
    elseif event == "QUEST_FINISHED" then
        NS.ResetQuestInteraction()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        NS.OnItemDataReceived(...)
    elseif event == "QUEST_COMPLETE" then
        NS.OnQuestComplete(true)
    elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_LEVEL_UP" or event == "SPELLS_CHANGED" or event == "SKILL_LINES_CHANGED" or event == "PLAYER_REGEN_ENABLED" then
        NS.OnBagsChanged(event)
        if event == "PLAYER_REGEN_ENABLED" then
            NS.OnQuestComplete() -- retries only while the reward panel is open
        end
    end
end)

local startupReady = false

-- One-time startup. Needs the character's full name and class, which the
-- client can only be trusted for at PLAYER_LOGIN: at ADDON_LOADED the name is
-- often just the first token and the realm is empty, which is how profiles
-- used to end up shared between characters. Returns false until it succeeds.
function NS.FinishStartup()
    if startupReady then return true end
    if not NS.InitSettingsDB() then return false end
    AutoGearDB = ApplyDefaults(AutoGearDB)
    -- 1.2.0 split Feral into Cat/Bear; move the old single key onto Cat so an
    -- existing druid profile keeps scoring and the dropdown shows the spec.
    if AutoGearDB.specKey == "DRUID_FERAL" then AutoGearDB.specKey = "DRUID_FERAL_CAT" end
    -- Default the target spec to the player's own class on first run so
    -- scoring has a fallback even before "/ag spec" is used.
    if not AutoGearDB.specKey and UnitClass then
        local _, token = UnitClass("player")
        if token then
            for _, s in ipairs(NS.SPECS) do
                if s.class == token then
                    AutoGearDB.specKey = s.key
                    break
                end
            end
        end
    end
    if NS.Pawn and NS.Pawn.IsAvailable() and not AutoGearDB.scalePinned then
        local suggested = NS.Pawn.SuggestScale(AG.GetSpec())
        AutoGearDB.scaleName = suggested
    end
    if NS.UI and NS.UI.Init then
        local ok, err = pcall(NS.UI.Init)
        if not ok then AG.Log("UI init error: " .. tostring(err)) end
    end
    if NS.Minimap and NS.Minimap.Init then
        local ok, err = pcall(NS.Minimap.Init)
        if not ok then AG.Log("minimap init error: " .. tostring(err)) end
    end
    -- AutoGear (letter A) loads before Pawn, so Pawn is usually not ready yet
    -- here even when installed. Only claim "not found" when it isn't coming.
    if NS.Pawn and NS.Pawn.IsAvailable() then
        AG.Say("loaded. Pawn connected. Type /ag for help.")
    elseif AG.IsPawnLoadable() then
        AG.Say("loaded. Pawn detected, waiting for it to finish loading.")
    else
        AG.Say("loaded. Pawn not found — using built-in weights. Type /ag for help.")
    end
    AG.Log("addon loaded; char=" .. tostring(NS.CharacterKey()) ..
        "; pawn=" .. (NS.Pawn and NS.Pawn.IsAvailable() and "ready" or (AG.IsPawnLoadable() and "loading" or "absent")))
    startupReady = true
    return true
end

function NS.OnAddonLoaded()
    NS.FinishStartup() -- may be too early for the name; PLAYER_LOGIN retries
end

-- Runs when Pawn finishes loading (after us) and again at PLAYER_LOGIN.
-- Adopts the spec-matched scale unless the user pinned one.
local pawnAnnounced = false
function NS.OnPawnLoaded()
    if not startupReady or not NS.Pawn.IsAvailable() then return end
    if not AutoGearDB.scalePinned then
        local suggested = NS.Pawn.SuggestScale(AG.GetSpec())
        AutoGearDB.scaleName = suggested
    end
    if NS.UI and NS.UI.Refresh then NS.UI.Refresh() end
    if NS.OnBagsChanged then NS.OnBagsChanged("PAWN_READY") end
    if not pawnAnnounced then
        pawnAnnounced = true
        local label = AutoGearDB.scaleName and NS.Pawn.ScaleLabel(AutoGearDB.scaleName)
        AG.Say("Pawn connected" .. (label and (": " .. label) or "."))
        AG.Log("pawn connected; scale=" .. tostring(AutoGearDB.scaleName))
    end
end

-- Slash commands: /autogear, /ag.
local function Help()
    print("|cff7fd4ffAutoGear|r commands:")
    print("  /ag status — show spec, Pawn scale, toggles")
    print("  /ag spec <class> <spec> — e.g. /ag spec mage frost, /ag spec pal ret")
    print("  /ag scale <name|auto|list> — pin a Pawn scale, or follow the spec")
    print("  /ag quest on|off|recommend — auto-pick best quest reward")
    print("  /ag equip on|off|recommend — auto-equip best bag upgrades")
    print("  /ag binds on|off — also auto-equip bind-on-equip (default off)")
    print("  /ag weapons lock|free — keep 1H+off-hand vs 2H setup (default lock)")
    print("  /ag tools on|off — never auto-equip skinning/fishing/etc. tools (default on)")
    print("  /ag toolhold on|off — keep a worn fishing pole/tool equipped (default on)")
    print("  /ag minimap on|off — show the minimap button (default on)")
    print("  /ag pawn — diagnose Pawn detection step by step")
    print("  /ag log [n|clear] — show the last n internal log lines (default 15)")
    print("  /ag test — score quest choices / bags with the current setup")
    print("  Settings are saved per character (new same-class characters copy the toggles).")
end

SLASH_AUTOGEAR1, SLASH_AUTOGEAR2 = "/autogear", "/ag"
SlashCmdList["AUTOGEAR"] = function(raw)
    raw = (raw or ""):match("^%s*(.-)%s*$")
    local cmd, rest = raw:match("^(%S+)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "" then AG.ToggleOptions()
    elseif cmd == "help" then Help()
    elseif cmd == "status" then AG.Status()
    elseif cmd == "spec" then
        local spec = NS.FindSpec(rest)
        if spec then
            AG.SetSpec(spec)
            local label = AutoGearDB.scaleName and NS.Pawn.ScaleLabel(AutoGearDB.scaleName)
            AG.Reply("Gearing for " .. spec.className .. " " .. spec.name .. (label and (" (scale: " .. label .. ")") or "") .. ".")
        else
            AG.Reply("Unknown or ambiguous spec '" .. rest .. "'. Try /ag spec mage frost or /ag spec pal ret.")
        end
    elseif cmd == "scale" then
        local arg = (rest or ""):match("^%s*(.-)%s*$")
        if arg == "" or arg:lower() == "auto" then
            AutoGearDB.scalePinned = false
            local s = NS.Pawn.SuggestScale(AG.GetSpec())
            AG.SetSetting("scaleName", s)
            AG.Reply("Scale set to auto" .. (s and (": " .. NS.Pawn.ScaleLabel(s)) or "."))
        elseif arg:lower() == "list" then
            local scales = NS.Pawn.GetVisibleScales()
            if #scales == 0 then
                AG.Reply("No Pawn scales visible" .. (NS.Pawn.IsAvailable() and "." or " (Pawn not loaded)."))
            else
                local labels = {}
                for _, name in ipairs(scales) do labels[#labels + 1] = NS.Pawn.ScaleLabel(name) end
                AG.Reply("Visible Pawn scales: " .. table.concat(labels, ", "))
            end
        elseif not NS.Pawn.IsAvailable() then
            AutoGearDB.scalePinned = true
            AG.SetSetting("scaleName", arg)
            AG.Reply("Pawn not loaded; pinned '" .. arg .. "' to use once it appears.")
        else
            local name = NS.Pawn.FindScale(arg)
            if not name then
                AG.Reply("Unknown or ambiguous Pawn scale '" .. arg .. "'.")
                local scales = NS.Pawn.GetVisibleScales()
                if #scales > 0 then
                    local labels = {}
                    for _, n in ipairs(scales) do labels[#labels + 1] = NS.Pawn.ScaleLabel(n) end
                    AG.Reply("Visible: " .. table.concat(labels, ", "))
                end
            else
                AutoGearDB.scalePinned = true
                AG.SetSetting("scaleName", name)
                AG.Reply("Pinned Pawn scale: " .. NS.Pawn.ScaleLabel(name))
            end
        end
    elseif cmd == "quest" or cmd == "equip" then
        local arg = rest:lower()
        if arg == "on" then arg = "automatic" end
        if arg == "off" or arg == "recommend" or arg == "automatic" then AG.SetMode(cmd, arg) end
        AG.Reply((cmd == "quest" and "Quest rewards: " or "Bag upgrades: ") .. AG.GetMode(cmd))
    elseif cmd == "binds" then
        if rest == "on" or rest == "off" then AG.SetSetting("equipBinds", rest == "on") end
        AG.Reply("Bind-on-equip: " .. (AutoGearDB.equipBinds and "ON" or "OFF"))
    elseif cmd == "weapons" then
        if rest == "lock" or rest == "free" then AG.SetSetting("lockWeapons", rest == "lock") end
        AG.Reply("Weapon setup: " .. (AutoGearDB.lockWeapons and "LOCKED" or "FREE"))
    elseif cmd == "tools" then
        if rest == "on" or rest == "off" then AG.SetSetting("skipTools", rest == "on") end
        AG.Reply("Skip profession tools: " .. (AutoGearDB.skipTools and "ON" or "OFF"))
    elseif cmd == "toolhold" then
        if rest == "on" or rest == "off" then AG.SetSetting("toolHold", rest == "on") end
        AG.Reply("Keep worn tools equipped: " .. (AutoGearDB.toolHold and "ON" or "OFF"))
    elseif cmd == "minimap" then
        if rest == "on" or rest == "off" then AG.SetSetting("minimapShown", rest == "on") end
        AG.Reply("Minimap button: " .. (AutoGearDB.minimapShown and "shown" or "hidden"))
    elseif cmd == "pawn" then
        for _, line in ipairs(NS.Pawn.Diagnose()) do AG.Reply(line) end
    elseif cmd == "log" then
        local arg = (rest or ""):match("^%s*(.-)%s*$"):lower()
        if arg == "clear" then
            AutoGearDB.log = {}
            AG.Reply("Log cleared.")
        else
            local log = (AutoGearDB and AutoGearDB.log) or {}
            local n = math.max(1, math.floor(tonumber(arg) or 15))
            if #log == 0 then
                AG.Reply("Log is empty.")
            else
                for i = math.max(1, #log - n + 1), #log do
                    print("|cff9fbfffAutoGearLog|r " .. log[i].t .. " " .. log[i].msg)
                end
            end
        end
    elseif cmd == "test" then
        NS.Test()
    else
        Help()
    end
end

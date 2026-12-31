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
AG.isForever = interface == 16001

-- A successful API call can still return an inaccessible/secret value.
function AG.Accessible(value)
    if type(issecretvalue) == "function" and issecretvalue(value) then return false end
    if type(canaccessvalue) == "function" and not canaccessvalue(value) then return false end
    return true
end
function AG.SafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local function pack(...) return {n=select("#", ...), ...} end
    local results = pack(pcall(fn, ...))
    if not results[1] then return nil end
    for i=2,results.n do if not AG.Accessible(results[i]) then return nil end end
    return unpack(results, 2, results.n)
end
function AG.PlayerClass() return select(2, AG.SafeCall(UnitClass, "player")) end
function AG.PlayerLevel() return AG.SafeCall(UnitLevel, "player") end
function AG.InCombat() return AG.SafeCall(InCombatLockdown) ~= false end
function AG.ReadWorn(slot)
    if type(GetInventoryItemLink)~="function" then return nil,false end
    local ok,link=pcall(GetInventoryItemLink,"player",slot)
    if not ok or not AG.Accessible(link) or (link~=nil and type(link)~="string") then return nil,false end
    return link,true
end
function AG.Worn(slot) return (AG.ReadWorn(slot)) end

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
    if not AG.Accessible(link) then return nil end
    local values = { AG.SafeCall(fn, link) }
    if #values == 1 and type(values[1]) == "table" then
        local info = values[1]
        local out = {}
        for i, key in ipairs(INFO_FIELDS) do if not AG.Accessible(info[key]) then return nil end; out[i] = info[key] end
        return unpack(out, 1, #INFO_FIELDS)
    end
    return unpack(values,1,#INFO_FIELDS)
end

local instantCache, instantCount={},0
function AG.ClearItemCache() instantCache,instantCount={},0 end
function AG.GetItemInfoInstant(link)
    if not AG.Accessible(link) or (type(link)~="string" and type(link)~="number") then return nil end
    local cached=instantCache[link]
    if cached then return unpack(cached,1,7) end
    if C_Item and C_Item.GetItemInfoInstant then
        local results={AG.SafeCall(C_Item.GetItemInfoInstant,link)}
        if type(results[1])=="number" and type(results[4])=="string" and type(results[6])=="number" and type(results[7])=="number" then
            if instantCount>=512 then AG.ClearItemCache() end
            instantCache[link]=results; instantCount=instantCount+1
        end
        return unpack(results,1,7)
    end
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
    local class = AG.PlayerClass()
    if not (class and SHIELD_CLASSES[class]) then return false end
    local main, off = AG.Worn(16), AG.Worn(17)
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
    if not fn then return nil end
    local id = AG.GetItemInfoInstant(link)
    local result = AG.SafeCall(fn, id or link)
    if result == nil then result = AG.SafeCall(fn, link) end
    if type(result) == "boolean" then return result end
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

-- Armor proficiency: guaranteed starting tier plus a trained level-40 unlock.
-- Never infer training merely from level or from a readable Cloth passive.
-- IDs are locale-independent; names cover older spellbook wrappers.
local START_ARMOR = { WARRIOR = 3, PALADIN = 3, HUNTER = 2, SHAMAN = 2,
    DRUID = 2, ROGUE = 2, PRIEST = 1, MAGE = 1, WARLOCK = 1 }
local ARMOR_UNLOCK = {
    WARRIOR = { tier = 4, spell = 750, name = "Plate Mail", skill = 293 },
    PALADIN = { tier = 4, spell = 750, name = "Plate Mail", skill = 293 },
    HUNTER = { tier = 3, spell = 8737, name = "Mail", skill = 413 },
    SHAMAN = { tier = 3, spell = 8737, name = "Mail", skill = 413 },
}
local ARMOR_LABELS = { "Cloth", "Leather", "Mail", "Plate" }

local function SpellbookKnows(name)
    local find = C_SpellBook and C_SpellBook.FindSpellBookSlotForSpell
    if type(find) ~= "function" then return nil end
    -- includeHidden/includeOffSpec so replaced or off-spec passives still count
    -- (a proficiency trained in another spec is still a proficiency).
    local slot = AG.SafeCall(find, name, true, true, false, true)
    return slot ~= nil and slot ~= 0
end

local function SpellbookKnowsAny(names)
    for i = 1, #names do
        if SpellbookKnows(names[i]) == true then return true end
    end
    return false
end

-- A positive learned spell/skill or an already worn piece proves training.
-- If the client cannot answer, keep the lower tier instead of guessing.
local function BestArmorSubclass(class, level)
    local best = START_ARMOR[class]
    if not best then return nil end
    local unlock = ARMOR_UNLOCK[class]
    if not unlock or level < 40 then return best end
    if SpellbookKnows(unlock.spell) == true or SpellbookKnows(unlock.name) == true then
        return unlock.tier
    end
    local known = C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell or IsSpellKnown
    if type(known) == "function" then
        local learned = AG.SafeCall(known, unlock.spell)
        if learned == true then return unlock.tier end
    end
    local skillInfo = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID
    if type(skillInfo) == "function" then
        local skill = AG.SafeCall(skillInfo, unlock.skill)
        if type(skill)=="table" and AG.Accessible(skill.isHeader) and AG.Accessible(skill.rank) and not skill.isHeader
            and type(skill.rank)=="number" and skill.rank>0 then return unlock.tier end
    end
    -- Some clients hide passive proficiencies. An already worn piece in the
    -- newly unlocked tier is also evidence that the character can wear it.
    if type(GetInventoryItemLink) == "function" then
        for _, slot in ipairs({ 1, 3, 5, 6, 7, 8, 9, 10 }) do
            local worn = AG.Worn(slot)
            if worn and AG.ArmorSubclassOf(worn) == unlock.tier then return unlock.tier end
        end
    end
    return best
end

-- Armor tier of an item (1 cloth .. 4 plate), or nil when the item is not
-- tiered armor (weapons, shields, relics, misc).
function AG.ArmorSubclassOf(link)
    if AG.InvTypeOf(link) == "INVTYPE_CLOAK" then return nil end
    local classID, subclassID = AG.ItemClassOf(link)
    if classID ~= 4 or type(subclassID) ~= "number" or subclassID < 1 or subclassID > 4 then
        return nil
    end
    return subclassID
end

-- Highest armor tier the character may wear right now (1..4), or nil when
-- the client can't be read. Starting tiers are class-based; upgrades require
-- positive evidence of a learned proficiency.
function AG.BestArmorSubclass()
    if type(UnitClass) ~= "function" then return nil end
    local class = AG.PlayerClass()
    if not class then return nil end
    local level = AG.PlayerLevel() or 0
    if type(level) ~= "number" or level <= 0 then return nil end
    return BestArmorSubclass(class, level)
end

function AG.GetArmorPolicy()
    local policy = AutoGearDB and AutoGearDB.armorPolicy
    return (policy == "usable" or policy == "force") and policy or "preferred"
end

function AG.ArmorStatus()
    return ARMOR_LABELS[AG.BestArmorSubclass() or 0] or "Unknown"
end

-- Relics are class-bound (ItemArmorSubclass 7 libram, 8 idol, 9 totem,
-- 10 sigil); the client refuses a relic the class cannot use.
local RELIC_CLASS = { [7] = "PALADIN", [8] = "DRUID", [9] = "SHAMAN", [10] = "DEATHKNIGHT" }

function AG.CanUseArmor(link)
    local classID, subclassID = AG.ItemClassOf(link)
    if classID == nil then return nil end
    if classID ~= 4 then return true end -- not armor: other gates decide
    local relic = RELIC_CLASS[subclassID]
    if relic then
        local class = AG.PlayerClass()
        if not class then return nil end
        return class == relic
    end
    if type(subclassID)~="number" then return nil end
    if subclassID < 1 or subclassID > 4 then return true end -- misc armor, shields
    -- Cloaks are itemized as cloth but have no heavier counterpart.
    if AG.InvTypeOf(link) == "INVTYPE_CLOAK" then return true end
    local best = AG.BestArmorSubclass()
    if not best then return nil end
    if subclassID > best then return false end
    return AG.GetArmorPolicy() == "usable" or subclassID == best
end

-- Off-hand weapons need the client's dual-wield ability; held-in-off-hand
-- items (orbs, books) do not. CanDualWield is the client's own answer.
function AG.CanDualWield()
    local can = AG.SafeCall(CanDualWield)
    if type(can) == "boolean" then return can end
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
        local n=AG.SafeCall(info.GetNumSkillLines)
        if type(n)=="number" and n>0 and n<=1000 then
            local byID, byName = {}, {}
            for i = 1, n do
                local entry=AG.SafeCall(info.GetSkillLineInfo,i)
                if type(entry)=="table" then
                    if AG.Accessible(entry.isHeader) and AG.Accessible(entry.rank) and not entry.isHeader and type(entry.rank)=="number" and entry.rank>0 then
                        if AG.Accessible(entry.skillID) and type(entry.skillID)=="number" then byID[entry.skillID]=true end
                        if AG.Accessible(entry.name) and type(entry.name)=="string" then byName[entry.name:lower()]=true end
                    end
                end
            end
            return finish(byID, byName)
        end
    end
    if type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
        local n=AG.SafeCall(GetNumSkillLines)
        if type(n)=="number" and n>0 and n<=1000 then
            local byName = {}
            for i = 1, n do
                local name=AG.SafeCall(GetSkillLineInfo,i)
                if type(name)=="string" then byName[name:lower()] = true end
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
    if classID == nil then return nil end
    if classID ~= 2 then return true end -- not a weapon
    local skill = WEAPON_SKILLS[subclassID]
    if not skill then return nil end -- unknown weapon subclass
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
    return nil
end

-- Right-click-equip a bag item by location: the proven path (BagBrother and
-- Scrap equip through it). Returns true when the client accepted the call.
function AG.UseBagItem(bag, invSlot)
    if not (bag and invSlot) or AG.InCombat() then return false end
    -- UseContainerItem can have contextual behavior in interaction panels.
    for _, frame in ipairs({"MerchantFrame","TradeFrame","BankFrame","MailFrame","AuctionHouseFrame"}) do
        local panel=_G[frame]
        if panel and panel.IsShown and panel:IsShown() then return false end
    end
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
    if AG.InCombat() or AG.BagItemLink(action.bag, action.invSlot) ~= action.link then return false end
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
    if getLink then return AG.SafeCall(getLink, bag, slot) end
end

function AG.EachBagSlot(fn)
    for bag = 0, NUM_BAG_SLOTS do
        local slots = 0
        if C_Container and C_Container.GetContainerNumSlots then
            slots = AG.SafeCall(C_Container.GetContainerNumSlots, bag) or 0
        elseif GetContainerNumSlots then
            slots = AG.SafeCall(GetContainerNumSlots, bag) or 0
        end
        for slot = 1, math.min(100, math.max(0, type(slots)=="number" and slots or 0)) do
            local link = AG.BagItemLink(bag, slot)
            if link then fn(bag, slot, link) end
        end
    end
end

-- Saved variables.
local DEFAULTS = { specAuto = true, armorPolicy = "preferred", specKey = nil, scaleName = nil, autoQuest = true, autoEquip = true, equipBinds = false, verbose = true, lockWeapons = true, skipTools = true, toolHold = true, minimapShown = true, minimapAngle = 220 }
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
    "questMode", "equipMode", "lockedSlots", "armorPolicy",
    "specKey", "specAuto", "scaleName", "scalePinned", "autoQuest", "autoEquip", "equipBinds",
    "verbose", "lockWeapons", "skipTools", "toolHold", "minimapShown", "minimapAngle", "log",
}

local DB_SCHEMA = 4

local function IsRootKey(key)
    return key == "chars" or key == "schema" or key == "activeKey"
end

local function CopySharedSettings(from, to)
    for _, key in ipairs(SETTING_KEYS) do
        if key ~= "specKey" and key ~= "specAuto" and key ~= "scaleName" and key ~= "scalePinned" and key ~= "lockedSlots" and key ~= "log" then
            if to[key] == nil and from[key] ~= nil then to[key] = from[key] end
        end
    end
end

-- Forever characters are "Name Surname" and names are regionally unique.
-- UnitName() only returns the first part there, and GetRealmName() can still be
-- empty during startup, so the old "<first name> - <realm>" key both collided
-- between characters sharing a first name and split one character across two
-- profiles. Read the full identity instead.
local NAME_FUNCS = { "UnitNameUnmodified", "UnitFullName", "UnitName" }
local function PlayerIdentity()
    for i = 1, #NAME_FUNCS do
        local fn = _G[NAME_FUNCS[i]]
        if type(fn) == "function" then
            local name, tail = AG.SafeCall(fn, "player")
            if type(name) == "string" and name ~= "" then
                if type(tail) ~= "string" or tail == "" then tail = nil end
                if tail or not AG.isForever then return name, tail end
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
    local realm = tail or AG.SafeCall(GetRealmName)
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
    return (type(entry) == "table" and type(entry.t)=="string" and entry.t) or ""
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
    local classToken = AG.PlayerClass()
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
        if type(otherKey)=="string" and otherKey ~= key and otherKey:sub(1, #legacyPrefix) == legacyPrefix then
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

    -- Keep the original legacy profiles as recovery evidence; never delete them.
    -- Preserve existing manual specialization selections on migration.
    if profile.specAuto == nil and profile.specKey then profile.specAuto = false end
    for setting, default in pairs(DEFAULTS) do
        local value=profile[setting]
        if value~=nil and type(value)~=type(default) then
            if setting=="autoQuest" or setting=="autoEquip" then profile[setting]=false
            else profile[setting]=nil end
        end
    end
    if profile.armorPolicy~="preferred" and profile.armorPolicy~="usable" and profile.armorPolicy~="force" then profile.armorPolicy=nil end
    for _, k in ipairs({"questMode","equipMode"}) do
        if profile[k]~=nil and profile[k]~="off" and profile[k]~="recommend" and profile[k]~="automatic" then profile[k]="off" end
    end
    if not SpecBelongsTo(profile.specKey,classToken) then profile.specKey=nil; profile.specAuto=true end
    if type(profile.scaleName)~="string" then profile.scaleName=nil; profile.scalePinned=false end
    if type(profile.scalePinned)~="boolean" then profile.scalePinned=false end
    local angle=profile.minimapAngle
    if type(angle)~="number" or angle~=angle or math.abs(angle)==math.huge then profile.minimapAngle=nil end
    local locks={}
    if type(profile.lockedSlots)=="table" then
        for k,v in pairs(profile.lockedSlots) do if type(k)=="number" and k%1==0 and k>=1 and k<=18 and v==true then locks[k]=true end end
    end
    profile.lockedSlots=locks
    local log={}
    if type(profile.log)=="table" then
        for i=math.max(1,#profile.log-119),#profile.log do
            local e=profile.log[i]
            if type(e)=="table" and type(e.t)=="string" and type(e.msg)=="string" then log[#log+1]={t=e.t:sub(1,32),msg=e.msg:sub(1,220)} end
        end
    end
    profile.log=log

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
    if mode == "recommend" or mode == "off" or mode == "automatic" then return mode end
    return db[automationKeys[kind]] and "automatic" or "off"
end

function AG.SetSetting(key, value)
    if not AutoGearDB then return end
    AutoGearDB[key] = value
    if (key == "scaleName" or key == "armorPolicy") and NS.ResetFailedLinks then NS.ResetFailedLinks() end
    if NS.InvalidateQuest and key ~= "verbose" and key ~= "minimapShown" then NS.InvalidateQuest() end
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

function AG.SetSpec(spec, automatic)
    if not AutoGearDB then return end
    AutoGearDB.specAuto = automatic == true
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
    if NS.InvalidateQuest then NS.InvalidateQuest() end
end

function AG.SyncSpec()
    if not AutoGearDB or AutoGearDB.specAuto~=true or AG.InCombat() then return end
    local class=AG.PlayerClass()
    local api=C_SpecializationInfo
    local index=AG.SafeCall(api and api.GetSpecialization)
    AG.detectedSpec=nil
    if type(index)~="number" or index<1 then return end
    local id,name=AG.SafeCall(api and api.GetSpecializationInfo,index)
    if type(id)~="number" or id<=0 or type(name)~="string" then return end
    -- The actual client name corroborates the catalog index. Do not assume
    -- Mainline spec IDs or order are Camelot's; unknown localized names and
    -- Feral's cat/bear ambiguity require a manual selection.
    local normalized=name:lower():gsub("[^%w]","")
    for _,spec in ipairs(NS.SPECS) do
        if spec.class==class and normalized==spec.name:lower():gsub("[^%w]","") then
            AG.detectedSpec=spec.key
            if AutoGearDB.specKey~=spec.key then AG.SetSpec(spec,true) end
            return
        end
    end
end

function AG.FollowSpec()
    if not AutoGearDB then return end
    AutoGearDB.specAuto=true
    AG.SyncSpec()
    if NS.ResetFailedLinks then NS.ResetFailedLinks() end
    if NS.OnBagsChanged then NS.OnBagsChanged("SPEC_CHANGED") end
    if NS.InvalidateQuest then NS.InvalidateQuest() end
    if NS.UI then NS.UI.Refresh() end
end

-- Raw item stats accessor retained for compatibility.
function AG.GetItemStats(link)
    local fn = (C_Item and C_Item.GetItemStats) or GetItemStats
    if not fn then return nil end
    local ok, stats = pcall(fn, link)
    if ok and type(stats) == "table" then return stats end
    return nil
end

-- The shared scorer is the default. Pawn is only an explicitly pinned
-- comparison provider; no source mixing within a decision.
function AG.ScoringSource()
    if AutoGearDB and AutoGearDB.scalePinned and NS.Pawn and NS.Pawn.IsAvailable() then
        return "Pawn comparison: " .. NS.Pawn.ScaleLabel(AutoGearDB.scaleName)
    end
    if LibForeverGear and LibForeverGear.ScoreLiveItem then return "LibForeverGear (advisory)" end
    return "Shared scorer unavailable"
end

local function ScoreSlot(link, slot)
    if slot == 16 then return "MAINHAND" end
    if slot == 17 then return "OFFHAND" end
    if slot == 18 then return "RANGED" end
    local loc = AG.InvTypeOf(link)
    if loc == "INVTYPE_RANGED" or loc == "INVTYPE_RANGEDRIGHT" or loc == "INVTYPE_THROWN" then return "RANGED" end
    if loc == "INVTYPE_WEAPONOFFHAND" or loc == "INVTYPE_SHIELD" or loc == "INVTYPE_HOLDABLE" then return "OFFHAND" end
    if AG.ItemClassOf(link) == 2 then return "MAINHAND" end
end

function AG.ScoreBuiltIn(link, slot)
    local lib, spec = LibForeverGear, AG.GetSpec()
    if not lib or type(lib.ScoreLiveItem)~="function" or type(lib.GetProfile)~="function" or not spec then return nil, "Shared scorer unavailable" end
    local level=AG.PlayerLevel()
    if type(level)~="number" or level<=0 then return nil,"Character level unavailable" end
    local profile = AG.SafeCall(lib.GetProfile,spec.class,spec.spec,level)
    if not profile then return nil, "Profile unavailable" end
    return AG.SafeCall(lib.ScoreLiveItem, link, ScoreSlot(link, slot), profile)
end

function AG.NewScorer()
    local scale = AutoGearDB and AutoGearDB.scalePinned and AutoGearDB.scaleName
    if not (NS.Pawn and NS.Pawn.IsAvailable()) then scale = nil end
    local values = {}
    local function Score(link, slot)
        if not AG.Accessible(link) or type(link) ~= "string" then return nil, "Exact link unavailable" end
        local key = link .. "|" .. tostring(slot or "auto")
        if values[key] then return values[key].score, values[key].source end
        local value, source
        if scale then
            value = NS.Pawn.Score(link, scale)
            source = "Pawn comparison: " .. NS.Pawn.ScaleLabel(scale)
        else value, source = AG.ScoreBuiltIn(link, slot) end
        values[key] = { score=value, source=source }
        return value, source
    end
    return Score, function() return false end
end

-- User-selected automation for modeled live comparisons only. Quest.lua
-- additionally requires a complete comparison of the eligible reward choices.
function AG.CanAutomaticallyAct(kind, action)
    if (kind ~= "equip" and kind ~= "quest") or AG.GetMode(kind) ~= "automatic" or not action then return false end
    if not AG.isForever or action.source ~= "LibForeverGear (advisory)" or AG.ScoringSource() ~= action.source then return false end
    local spec = AG.GetSpec()
    if not spec or spec.class ~= AG.PlayerClass() or action.eligibility ~= "confirmed" then return false end
    if AutoGearDB.specAuto==true and AG.detectedSpec~=spec.key then return false end
    -- Explicit user-selected modeled automation, not a claim of validated EP.
    -- The dependency's global accuracy flag remains advisory. Only complete live
    -- comparisons with confirmed eligibility receive this per-action confidence.
    if action.confidence ~= "modeled-live" then return false end
    local accuracy=AG.SafeCall(LibForeverGear and LibForeverGear.GetAccuracyStatus)
    if type(accuracy)~="table" then return false end
    if not AG.Accessible(accuracy.automatic) or type(accuracy.automatic)~="boolean" then return false end
    if not AG.Accessible(action.gain) or type(action.gain) ~= "number" or action.gain ~= action.gain or math.abs(action.gain) == math.huge then return false end
    return action.gain > 0 or (AG.GetArmorPolicy() == "force" and action.note == "Armor tier upgrade")
end

function AG.AutomationStatus()
    if AG.ScoringSource() ~= "LibForeverGear (advisory)" then return "Manual comparison only" end
    local bags, quests = AG.GetMode("equip") == "automatic", AG.GetMode("quest") == "automatic"
    if bags and quests then return "Modeled auto: bags + quests" end
    if bags then return "Auto: bags" end
    if quests then return "Auto: quests" end
    return "Automation off"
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
-- readable from WTF/Account/<acct>/SavedVariables/AutoGear.lua when chat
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
    print("  Armor: " .. AG.ArmorStatus() .. " (" .. AG.GetArmorPolicy() .. ")")
    print("  Scorer: " .. AG.ScoringSource() .. " | " .. AG.AutomationStatus())
    local accuracy=LibForeverGear and LibForeverGear.GetAccuracyStatus and LibForeverGear.GetAccuracyStatus()
    if accuracy then print("  Library accuracy: "..tostring(accuracy.reason).." (source "..tostring(accuracy.sourceBuild)..", client "..tostring(accuracy.clientBuild)..")") end
    if AutoGearDB and AutoGearDB.specAuto and not AG.detectedSpec then print("  Active spec unknown; select a spec manually to authorize modeled automation.") end
    print("  Pawn: " .. pawn .. "  Scale: " .. tostring(scale or "auto"))
    print("  Quest rewards: " .. AG.GetMode("quest") .. "  Bag upgrades: " .. AG.GetMode("equip") .. "  BoE: " .. (AutoGearDB and AutoGearDB.equipBinds and "ON" or "OFF"))
    print("  Weapon setup: " .. (AutoGearDB and AutoGearDB.lockWeapons == false and "FREE (2H can replace 1H+off-hand)" or "LOCKED") .. "  Skip tools: " .. (AutoGearDB and AutoGearDB.skipTools == false and "OFF" or "ON"))
    print("  Keep worn tools equipped: " .. (AutoGearDB and AutoGearDB.toolHold == false and "OFF" or "ON"))
end

-- Event routing.
local startupReady = false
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
frame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
frame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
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
        if not startupReady then return end
        AG.SyncSpec()
        NS.OnPawnLoaded()
        if NS.Minimap and NS.Minimap.Init then pcall(NS.Minimap.Init) end
        NS.OnBagsChanged("PLAYER_LOGIN")
    elseif not startupReady then
        if event=="PLAYER_REGEN_ENABLED" and NS.FinishStartup() then NS.OnBagsChanged(event) end
        return -- never act on an uninitialized/wrong character profile
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
        AG.SyncSpec()
    elseif event == "QUEST_TURNED_IN" then
        NS.OnQuestTurnedIn(...)
    elseif event == "QUEST_FINISHED" then
        NS.ResetQuestInteraction()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        AG.ClearItemCache()
        NS.OnItemDataReceived(...)
    elseif event == "QUEST_COMPLETE" then
        NS.OnQuestComplete(true)
    elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_LEVEL_UP" or event == "SPELLS_CHANGED" or event == "SKILL_LINES_CHANGED" or event == "PLAYER_REGEN_ENABLED" then
        NS.OnBagsChanged(event)
        if event=="SPELLS_CHANGED" or event=="PLAYER_LEVEL_UP" then AG.SyncSpec() end
        if event=="PLAYER_EQUIPMENT_CHANGED" and NS.InvalidateQuest then NS.InvalidateQuest() end
        if event == "PLAYER_REGEN_ENABLED" then
            AG.SyncSpec()
            NS.OnQuestComplete() -- retries only while the reward panel is open
        end
    end
end)

-- One-time startup. Needs the character's full name and class, which the
-- client can only be trusted for at PLAYER_LOGIN: at ADDON_LOADED the name is
-- often just the first token and the realm is empty, which is how profiles
-- used to end up shared between characters. Returns false until it succeeds.
function NS.FinishStartup()
    if startupReady then return true end
    if AG.InCombat() or not NS.InitSettingsDB() then return false end
    AutoGearDB = ApplyDefaults(AutoGearDB)
    -- 1.2.0 split Feral into Cat/Bear; move the old single key onto Cat so an
    -- existing druid profile keeps scoring and the dropdown shows the spec.
    if AutoGearDB.specKey == "DRUID_FERAL" then AutoGearDB.specKey = "DRUID_FERAL_CAT" end
    -- Default the target spec to the player's own class on first run so
    -- scoring has a fallback even before "/ag spec" is used.
    if not AutoGearDB.specKey and UnitClass then
        local token = AG.PlayerClass()
        if token then
            for _, s in ipairs(NS.SPECS) do
                if s.class == token then
                    AutoGearDB.specKey = s.key
                    break
                end
            end
        end
    end
    AG.SyncSpec()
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
    AG.Say("loaded. " .. AG.ScoringSource() .. "; " .. AG.AutomationStatus() .. ". Type /ag for help.")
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
    if NS.InvalidateQuest then NS.InvalidateQuest() end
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
    print("  /ag spec auto — follow the active specialization")
    print("  /ag spec <class> <spec> — e.g. /ag spec mage frost, /ag spec pal ret")
    print("  /ag scale <name|auto|list> — pin a Pawn scale, or follow the spec")
    print("  /ag quest on|off|recommend — auto-pick best quest reward")
    print("  /ag equip on|off|recommend — auto-equip best bag upgrades")
    print("  /ag armor preferred|usable|force - armor selection policy")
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
    if not startupReady and not NS.FinishStartup() then AG.Reply("Character settings not ready. Try again after login.") return end
    if cmd == "" then AG.ToggleOptions()
    elseif cmd == "help" then Help()
    elseif cmd == "status" then AG.Status()
    elseif cmd == "spec" then
        if rest:lower()=="auto" then AG.FollowSpec(); AG.Reply("Following active specialization where available."); return end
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
    elseif cmd == "armor" then
        local arg = rest:lower()
        if arg == "preferred" or arg == "usable" or arg == "force" then AG.SetSetting("armorPolicy", arg) end
        AG.Reply("Armor: " .. AG.ArmorStatus() .. " (" .. AG.GetArmorPolicy() .. ")")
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
            if type(log)~="table" then log={} end
            local n = math.max(1, math.floor(tonumber(arg) or 15))
            if #log == 0 then
                AG.Reply("Log is empty.")
            else
                for i = math.max(1, #log - n + 1), #log do
                    local entry=log[i]
                    if type(entry)=="table" and type(entry.t)=="string" and type(entry.msg)=="string" then print("|cff9fbfffAutoGearLog|r "..entry.t.." "..entry.msg) end
                end
            end
        end
    elseif cmd == "evidence" then
        NS.EvidenceCommand(rest)
    elseif cmd == "test" then
        NS.Test()
    else
        Help()
    end
end

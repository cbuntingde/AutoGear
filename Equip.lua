-- AutoGear Equip.lua: scan bags and auto-equip the single biggest upgrade.
-- One equip per scan so multi-slot cases (2H vs 1H+offhand) stay consistent;
-- follow-up scans converge on the rest. Never equips in combat.
local _, NS = ...

local SKIP_TYPES = {
    INVTYPE_BAG = true, INVTYPE_QUIVER = true, INVTYPE_TABARD = true,
    INVTYPE_BODY = true, INVTYPE_AMMO = true,
}

local DUAL_SLOTS = { INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 } }

-- Profession tools and other non-combat gear that must never be auto-equipped,
-- even if their raw stats look like an upgrade (e.g. a skinning knife's DPS
-- beating an empty weapon slot). IDs cover the classic tools; name patterns
-- catch variants (e.g. stronger fishing poles).
local TOOL_ITEM_IDS = {
    [7005] = true, -- Skinning Knife
    [2901] = true, -- Mining Pick
    [5956] = true, -- Blacksmith Hammer
    [6256] = true, [6365] = true, [6366] = true, [6367] = true, -- fishing poles
}
local TOOL_NAME_PATTERNS = {
    "skinning", "mining pick", "blacksmith", "fishing",
    "arclight spanner", "enchanting rod",
}

local function ItemIDOf(link)
    local id = AutoGear.GetItemInfoInstant(link)
    if type(id) == "number" then return id end
    return nil
end

local function IsProfessionTool(link)
    local id = ItemIDOf(link)
    if id and TOOL_ITEM_IDS[id] then return true end
    local name = AutoGear.GetItemInfo(link)
    if type(name) == "string" then
        local lower = name:lower()
        for _, pat in ipairs(TOOL_NAME_PATTERNS) do
            if lower:find(pat, 1, true) then return true end
        end
    end
    return false
end

local function SkipTools()
    return not (AutoGearDB and AutoGearDB.skipTools == false)
end

-- Weapon-setup lock: with a 1H + off-hand (e.g. weapon + shield) equipped,
-- 2H candidates are ignored, and vice versa. No setup equipped: anything goes.
local function LockWeapons()
    return not (AutoGearDB and AutoGearDB.lockWeapons == false)
end

local function InvSlots(invType)
    if not invType or SKIP_TYPES[invType] then return nil end
    if DUAL_SLOTS[invType] then return DUAL_SLOTS[invType] end
    local map = {
        INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 },
        INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 },
        INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
        INVTYPE_HAND = { 10 }, INVTYPE_CLOAK = { 15 },
        INVTYPE_WEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
        INVTYPE_2HWEAPON = { 16 }, INVTYPE_RANGED = { 18 },
        INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
        INVTYPE_RELIC = { 18 },
    }
    if invType == "INVTYPE_WEAPONOFFHAND" or invType == "INVTYPE_SHIELD" or invType == "INVTYPE_HOLDABLE" then
        return { 17 }
    end
    return map[invType]
end

local InvTypeOf = AutoGear.InvTypeOf

local function EquippedScore(slot)
    local link = GetInventoryItemLink("player", slot)
    if not link then return -1, nil end
    local score = AutoGear.Score(link)
    return score or -1, link
end

local function IsBindOnEquip(link)
    -- bindType is the 14th GetItemInfo return; select() avoids miscounting.
    local ok, bindType = pcall(function()
        return select(14, AutoGear.GetItemInfo(link))
    end)
    if not ok then return false end
    return bindType == 2 -- LE_ITEM_BIND_ON_EQUIP
end

-- Scan diagnostics for the log and /ag test.
local report = {}
local function ResetReport()
    for k in pairs(report) do report[k] = nil end
    report.items, report.equippable, report.scored = 0, 0, 0
    report.boe, report.failed, report.tools = 0, 0, 0
    report.level, report.slot, report.unscored = 0, 0, 0
    report.armor, report.notEquip, report.skill = 0, 0, 0
    report.tier, report.upgrades = 0, 0
end

function NS.ScanSummary()
    return string.format(
        "items=%d equippable=%d notEquip=%d armor=%d skill=%d tier=%d scored=%d boe=%d failed=%d tool=%d level=%d slot=%d unscored=%d upgrades=%d",
        report.items or 0, report.equippable or 0, report.notEquip or 0, report.armor or 0, report.skill or 0, report.tier or 0,
        report.scored or 0, report.boe or 0, report.failed or 0, report.tools or 0,
        report.level or 0, report.slot or 0, report.unscored or 0, report.upgrades or 0)
end

-- The client can silently refuse an equip (unique-equipped second ring, wrong
-- armor/weapon proficiency, level too low). Those leave the item in the bags,
-- so the same link would win every scan. Back off only that link, escalating
-- each time it is refused again: a one-off refusal (bag race, unique-equipped
-- pair) clears in two minutes, while a genuinely unusable item stretches to
-- half-hour gaps instead of clogging every scan.
local FAIL_BACKOFF_BASE = 120
local FAIL_BACKOFF_MAX = 1800
local failedLinks = {}

local function Now()
    return (GetTime and GetTime()) or 0
end

local function IsFailed(link)
    local entry = failedLinks[link]
    if not entry then return false end
    if entry.retryAt <= Now() then
        entry.retryAt = nil -- strikes kept, so the next failure backs off longer
        return false
    end
    return true
end

local function MarkFailed(link)
    local entry = failedLinks[link] or { strikes = 0 }
    entry.strikes = entry.strikes + 1
    local delay = FAIL_BACKOFF_BASE * 2 ^ (entry.strikes - 1)
    if delay > FAIL_BACKOFF_MAX then delay = FAIL_BACKOFF_MAX end
    entry.retryAt = Now() + delay
    failedLinks[link] = entry
end

function NS.ResetFailedLinks()
    failedLinks = {}
end

-- Armor tier/proficiency rules live in Core so the quest path uses the same gate.
local CanUseArmor = AutoGear.CanUseArmor

local function MeetsLevel(link)
    local ok, _, _, _, _, minLevel = pcall(AutoGear.GetItemInfo, link)
    if not ok or type(minLevel) ~= "number" then return true end
    local level = UnitLevel and UnitLevel("player")
    if type(level) ~= "number" or level <= 0 then return true end
    return level >= minLevel
end

-- Find the single best equip action. Returns { link, slot, gain, note } or nil.
local function FindBestUpgrade()
    local best = nil
    ResetReport()
    local mainLink = GetInventoryItemLink("player", 16)
    local mainInvType = mainLink and InvTypeOf(mainLink) or nil
    local mainIs2H = mainInvType == "INVTYPE_2HWEAPON"

    AutoGear.EachBagSlot(function(bag, invSlot, link)
        report.items = report.items + 1
        if not AutoGear.IsEquippable(link) then report.notEquip = report.notEquip + 1 return end
        if not CanUseArmor(link) then report.armor = report.armor + 1 return end
        if not AutoGear.CanUseWeapon(link) then report.skill = report.skill + 1 return end
        report.equippable = report.equippable + 1
        if IsFailed(link) then report.failed = report.failed + 1 return end
        if SkipTools() and IsProfessionTool(link) then report.tools = report.tools + 1 return end
        if not MeetsLevel(link) then report.level = report.level + 1 return end
        local invType = InvTypeOf(link)
        local slots = InvSlots(invType)
        if not slots then report.slot = report.slot + 1 return end
        local cand = AutoGear.Score(link)
        if not cand or cand <= 0 then report.unscored = report.unscored + 1 return end
        report.scored = report.scored + 1
        if IsBindOnEquip(link) and not (AutoGearDB and AutoGearDB.equipBinds) then
            report.boe = report.boe + 1
            return
        end

        if invType == "INVTYPE_2HWEAPON" then
            if LockWeapons() and mainLink and not mainIs2H then return end -- keep 1H + off-hand
            local mainScore = EquippedScore(16)
            local offScore = EquippedScore(17)
            local wearing = mainScore + (offScore > 0 and offScore or 0)
            if cand > wearing then
                local gain = cand - wearing
                if not best or gain > best.gain then
                    best = { link = link, slot = 16, bag = bag, invSlot = invSlot, gain = gain, note = "2H vs worn" }
                end
            end
        elseif invType == "INVTYPE_WEAPONOFFHAND" or invType == "INVTYPE_SHIELD" or invType == "INVTYPE_HOLDABLE" then
            if mainIs2H then return end -- no off-hand while a 2H is equipped
            if invType == "INVTYPE_SHIELD" and not AutoGear.CanUseShieldSetup() then
                -- Never start a shield setup (dual-wielders, empty off-hand)
                -- and never for classes without shield proficiency.
                report.slot = report.slot + 1
                return
            end
            if invType == "INVTYPE_WEAPONOFFHAND" and not AutoGear.CanDualWield() then
                -- The client refuses off-hand weapons for classes that cannot
                -- dual-wield; held-in-off-hand items stay allowed.
                report.slot = report.slot + 1
                return
            end
            local eq = EquippedScore(17)
            if cand > eq and (not best or (cand - eq) > best.gain) then
                best = { link = link, slot = 17, bag = bag, invSlot = invSlot, gain = cand - eq, note = "off-hand" }
            end
        elseif #slots == 2 then -- finger / trinket
            local s1 = EquippedScore(slots[1])
            local s2 = EquippedScore(slots[2])
            if AutoGear.HasSlotTargetedEquip() then -- beat the weaker one
                local weakSlot, weak = slots[1], s1
                if s2 < s1 then weakSlot, weak = slots[2], s2 end
                if cand > weak and (not best or (cand - weak) > best.gain) then
                    best = { link = link, slot = weakSlot, bag = bag, invSlot = invSlot, gain = cand - weak, note = "weaker slot" }
                end
            else
                -- "use" fallback picks its own finger: only safe beating both.
                local strong = math.max(s1, s2)
                if cand > strong and (not best or (cand - strong) > best.gain) then
                    best = { link = link, slot = slots[1], bag = bag, invSlot = invSlot, gain = cand - strong, note = "either slot" }
                end
            end
        else
            -- With a locked setup a 2H stays a 2H: 1H candidates can't evict it.
            if LockWeapons() and mainIs2H and slots[1] == 16 then return end
            local eq = EquippedScore(slots[1])
            local note = "slot " .. slots[1]
            -- Forever's 5% primary-stat bonus needs every armor piece at the
            -- class's top tier, so a worn lighter piece is replaced by any
            -- top-tier candidate, even one whose raw score is lower.
            if slots[1] ~= 16 then
                local wornLink = GetInventoryItemLink("player", slots[1])
                local wornTier = wornLink and AutoGear.ArmorSubclassOf(wornLink)
                if wornTier then
                    local bestTier = AutoGear.BestArmorSubclass()
                    if bestTier and wornTier < bestTier and AutoGear.ArmorSubclassOf(link) == bestTier then
                        eq = -1
                        note = note .. ", tier"
                        report.tier = report.tier + 1
                    end
                end
            end
            if cand > eq and (not best or (cand - eq) > best.gain) then
                best = { link = link, slot = slots[1], bag = bag, invSlot = invSlot, gain = cand - eq, note = note }
            end
        end
    end)
    if best then report.upgrades = report.upgrades + 1 end
    return best
end

local scanPending = false
-- Failed equips report no error, so the same action would be picked on every
-- scan. Back off the link (see failedLinks) and immediately look for the next
-- best upgrade instead of stalling all equips.
local lastAttemptLink, lastAttemptTime = nil, 0
local lastNoActionLog = 0
local function RunScan()
    scanPending = false
    if not (AutoGearDB and AutoGearDB.autoEquip) then return end
    if InCombatLockdown() then return end
    local action = FindBestUpgrade()
    if not action then
        -- Explain the silence in /ag log, but at most twice a minute.
        local now = Now()
        if now - lastNoActionLog >= 30 then
            lastNoActionLog = now
            AutoGear.Log("equip: no upgrade (" .. NS.ScanSummary() .. ")")
        end
        return
    end
    local now = Now()
    if action.link == lastAttemptLink and (now - lastAttemptTime) < 2 then return end
    lastAttemptLink, lastAttemptTime = action.link, now
    local how = AutoGear.EquipAction(action)
    AutoGear.Log("equip: " .. action.link .. " gain=" .. string.format("%.1f", action.gain) .. " via " .. tostring(how))
    if not how then
        MarkFailed(action.link)
        AutoGear.Say("Found an upgrade but no working equip API — leaving " .. action.link .. " in your bags.")
        return
    end
    AutoGear.Say("Equipping upgrade: " .. action.link .. " (+" .. string.format("%.1f", action.gain) .. ", " .. action.note .. ").")
    if C_Timer and C_Timer.After then
        local link, bag, invSlot, how = action.link, action.bag, action.invSlot, how
        local function Refused()
            MarkFailed(link)
            AutoGear.Log("equip refused by client: " .. link)
            NS.OnBagsChanged("EQUIP_REFUSED")
        end
        C_Timer.After(0.8, function()
            if not (AutoGearDB and AutoGearDB.autoEquip) then return end
            if not AutoGear.BagHasLink(link) then return end
            -- The name path can no-op without raising; try the proven bag use
            -- once before treating the equip as refused.
            if how == "name" and AutoGear.UseBagItem(bag, invSlot) then
                AutoGear.Log("equip: name path left " .. link .. " in bags; tried use fallback")
                C_Timer.After(0.8, function()
                    if (AutoGearDB and AutoGearDB.autoEquip) and AutoGear.BagHasLink(link) then Refused() end
                end)
                return
            end
            Refused()
        end)
    end
end

function NS.OnBagsChanged(event)
    if event == "PLAYER_LEVEL_UP" or event == "SPELLS_CHANGED" then
        failedLinks = {}
        if AutoGear.ResetSpellbookCache then AutoGear.ResetSpellbookCache() end
    elseif event == "SKILL_LINES_CHANGED" then
        -- Fires for every profession skill-up too; only drop the backoff when
        -- a skill line was actually learned (e.g. a weapon proficiency).
        if AutoGear.ResetSpellbookCache and AutoGear.ResetSpellbookCache() then failedLinks = {} end
    end
    if scanPending then return end
    scanPending = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.6, RunScan)
    else
        RunScan() -- no timer API: run inline (rare on Forever)
    end
end

-- /ag test helper: list what would be equipped, without equipping.
function NS.TestEquip()
    local action = FindBestUpgrade()
    if action then
        AutoGear.Say("Would equip: " .. action.link .. " (+" .. string.format("%.1f", action.gain) .. ", " .. action.note .. ").")
    else
        AutoGear.Say("No bag upgrades found for the current spec/scale.")
    end
    AutoGear.Say("  scan: " .. NS.ScanSummary())
    if not (AutoGearDB and AutoGearDB.equipBinds) and (report.boe or 0) > 0 then
        AutoGear.Say("  " .. report.boe .. " bind-on-equip item(s) skipped — /ag binds on to include them.")
    end
end

function NS.Test()
    NS.TestQuest()
    NS.TestEquip()
end

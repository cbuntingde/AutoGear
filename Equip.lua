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
NS.IsProfessionTool = IsProfessionTool

local function SkipTools()
    return not (AutoGearDB and AutoGearDB.skipTools == false)
end

local function ToolHold()
    return not (AutoGearDB and AutoGearDB.toolHold == false)
end

-- Weapon-setup lock: with a 1H + off-hand (e.g. weapon + shield) equipped,
-- 2H candidates are ignored, and vice versa. No setup equipped: anything goes.
local function LockWeapons()
    return not (AutoGearDB and AutoGearDB.lockWeapons == false)
end

local SLOT_MAP = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 },
    INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_2HWEAPON = { 16 }, INVTYPE_RANGED = { 18 },
    INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
    INVTYPE_RELIC = { 18 },
}

local function InvSlots(invType)
    if not invType or SKIP_TYPES[invType] then return nil end
    if DUAL_SLOTS[invType] then return DUAL_SLOTS[invType] end
    if invType == "INVTYPE_WEAPONOFFHAND" or invType == "INVTYPE_SHIELD" or invType == "INVTYPE_HOLDABLE" then
        return { 17 }
    end
    return SLOT_MAP[invType]
end

local InvTypeOf = AutoGear.InvTypeOf

local failedLinks = {}
local pendingData = {}
local report = {}
local EQUIP_TIMEOUT = 0.8

local function Now()
    return (GetTime and GetTime()) or 0
end

local function IsFailed(link)
    local entry = failedLinks[link]
    if not entry or not entry.retryAt then return false end
    if entry.retryAt <= Now() then
        entry.retryAt = nil -- strikes kept, so the next failure backs off longer
        return false
    end
    return true
end

local function MarkFailed(link)
    local entry = failedLinks[link] or { strikes = 0 }
    entry.strikes = entry.strikes + 1
    local delay = 120 * 2 ^ math.min(entry.strikes - 1, 4)
    delay = math.min(delay, 1800)
    entry.retryAt = Now() + delay
    failedLinks[link] = entry
end

function NS.ResetFailedLinks()
    failedLinks = {}
end

local function SlotLocked(slot)
    local locks = AutoGearDB and AutoGearDB.lockedSlots
    return type(locks) == "table" and locks[slot] == true
end

local CanUseArmor = AutoGear.CanUseArmor

local function Worn(slot)
    return GetInventoryItemLink("player", slot)
end

local function WornScore(link, score)
    if not link then return 0 end
    return score(link)
end

-- Shared by bag scanning and the reward picker. A nil result has a reason,
-- including "pending" when a decision needs more item data.
function NS.CompareGear(link, score, forBag)
    if not link then return nil, "pending" end
    local invType = InvTypeOf(link)
    local slots = InvSlots(invType)
    if not invType then
        if AutoGear.GetItemInfo(link) then return nil, "Not equipment" end
        return nil, "pending"
    end
    if not slots or not AutoGear.IsEquippable(link) then return nil, "Not equipment" end

    local itemName, _, _, _, minLevel = AutoGear.GetItemInfo(link)
    if not itemName or type(minLevel) ~= "number" then return nil, "pending" end
    local level = UnitLevel("player")
    if type(level) ~= "number" or level <= 0 then return nil, "Character level unavailable" end
    if minLevel > level then return nil, "Requires level " .. minLevel end
    if not CanUseArmor(link) then return nil, "Armor proficiency or tier" end
    if not AutoGear.CanUseWeapon(link) then return nil, "Weapon proficiency" end
    if SkipTools() and IsProfessionTool(link) then return nil, "Profession tool" end
    if forBag and not (AutoGearDB and AutoGearDB.equipBinds) then
        local bindType = select(14, AutoGear.GetItemInfo(link))
        if type(bindType) ~= "number" then return nil, "pending" end
        if bindType == 2 then return nil, "Bind on Equip" end
    end

    local main, off = Worn(16), Worn(17)
    local mainType = main and InvTypeOf(main)
    if main and not mainType then return nil, "pending", main end
    -- A worn tool (fishing pole etc.) is not a combat weapon: leave the
    -- weapon slots alone until the player swaps it out.
    if ToolHold() and (slots[1] == 16 or slots[1] == 17)
        and ((main and IsProfessionTool(main)) or (off and IsProfessionTool(off))) then
        return nil, "Profession tool equipped"
    end
    local mainIs2H = mainType == "INVTYPE_2HWEAPON"
    local hasShield = off and InvTypeOf(off) == "INVTYPE_SHIELD"
    if invType == "INVTYPE_2HWEAPON" then
        if LockWeapons() and main and not mainIs2H then return nil, "Weapon setup locked" end
        if off and SlotLocked(17) then return nil, "Off hand locked" end
    elseif slots[1] == 16 and mainIs2H and LockWeapons() then
        return nil, "Weapon setup locked"
    elseif slots[1] == 17 then
        if not main or mainIs2H then return nil, "Needs a one-hand main weapon" end
        if LockWeapons() and hasShield and invType ~= "INVTYPE_SHIELD" then
            return nil, "Weapon setup locked"
        end
        if invType == "INVTYPE_SHIELD" and not AutoGear.CanUseShieldSetup() then
            return nil, "Requires an existing shield setup"
        end
        if invType == "INVTYPE_WEAPONOFFHAND" and not AutoGear.CanDualWield() then
            return nil, "Dual wield unavailable"
        end
    end
    local targeted = AutoGear.HasSlotTargetedEquip()
    if invType == "INVTYPE_WEAPON" and main and not mainIs2H and AutoGear.CanDualWield()
        and not (LockWeapons() and hasShield) and (not forBag or targeted) then
        slots = { 16, 17 }
    end

    local candidate, source = score(link)
    if candidate == nil then return nil, "pending" end
    if candidate <= 0 then return nil, "No score for this setup" end
    local best, canUseBag
    local dualSlot = DUAL_SLOTS[invType] ~= nil
    for _, slot in ipairs(slots) do
        local worn = Worn(slot)
        local current = WornScore(worn, score)
        if current == nil then return nil, "pending", worn end
        if invType == "INVTYPE_2HWEAPON" and off then
            local offScore = WornScore(off, score)
            if offScore == nil then return nil, "pending", off end
            current = current + offScore
        end
        local tier = AutoGear.ArmorSubclassOf(link)
        local wornTier = worn and AutoGear.ArmorSubclassOf(worn)
        local transition = tier and wornTier and tier > wornTier and tier == AutoGear.BestArmorSubclass()
        local gain = candidate - current
        local improves = worn ~= link and (gain > 0 or transition)
        if dualSlot then
            if not improves or SlotLocked(slot) then canUseBag = false
            elseif canUseBag == nil then canUseBag = true end
        end
        if improves and not SlotLocked(slot) and (not best or gain > best.gain) then
            best = { link = link, worn = worn, slot = slot, gain = gain, source = source,
                note = transition and "Armor tier upgrade" or "Higher gear score" }
        end
    end
    if not best then return nil, "No upgrade for an unlocked slot" end
    if dualSlot and forBag and not targeted and not canUseBag then
        return nil, "Cannot safely target the weaker slot"
    end
    if dualSlot then best.otherWorn = Worn(slots[1] == best.slot and slots[2] or slots[1]) end
    best.canUseBag = dualSlot and canUseBag == true
        or (not dualSlot and (best.slot ~= 17 or invType ~= "INVTYPE_WEAPON"))
    return best
end

local function FindBestUpgrade()
    local score, fallback = AutoGear.NewScorer()
    local function Scan()
        report, pendingData = {}, {}
        local best, seen, candidates = nil, {}, {}
        AutoGear.EachBagSlot(function(bag, slot, link)
            seen[link] = (seen[link] or 0) + 1
            local action, reason, missingLink
            if IsFailed(link) then reason = "Retry cooldown"
            else action, reason, missingLink = NS.CompareGear(link, score, true) end
            if action then
                action.bag, action.invSlot = bag, slot
                candidates[#candidates + 1] = action
            else
                report[reason] = (report[reason] or 0) + 1
                if reason == "pending" then
                    local dependency = missingLink or link
                    local id = ItemIDOf(dependency) or tonumber(dependency:match("item:(%d+)"))
                    if id then pendingData[id] = true end
                end
            end
        end)
        for _, action in ipairs(candidates) do
            action.sameItemCopies = seen[action.link] > 1
            if action.sameItemCopies and not action.canUseBag then
                local reason = "Identical items prevent exact targeting"
                report[reason] = (report[reason] or 0) + 1
            elseif not best or action.gain > best.gain then
                best = action
            end
        end
        return best
    end
    local best = Scan()
    if fallback() then best = Scan() end
    return best
end

function NS.ScanSummary()
    local parts = {}
    for reason, count in pairs(report) do
        parts[#parts + 1] = (reason == "pending" and "Waiting for item data" or reason) .. " (" .. count .. ")"
    end
    table.sort(parts)
    return table.concat(parts, ", ")
end

local scanPending, attempt, lastStatus
local lastIdleLog = 0
local announcedUpgrade

local function Publish(action, status)
    NS.BagRecommendation, NS.BagStatus = action, status
    if NS.UI then NS.UI.Refresh() end
    if (status ~= lastStatus or status == "Equipped" or status == "Equip could not be verified")
        and status ~= "Checking equipment change" then
        if action or Now() - lastIdleLog >= 30 then
            AutoGear.Log("Bags: " .. status .. (action and (" - " .. action.link) or ""))
            if not action then lastIdleLog = Now() end
        end
        lastStatus = status
    end
end

local function ConfirmEquip()
    if not attempt then return false end
    local action = attempt.action
    local destination = Worn(action.slot)
    if destination ~= action.link then
        if attempt.how ~= "use" or not action.canUseBag then return false end
        local invType = InvTypeOf(action.link)
        local slots = DUAL_SLOTS[invType]
        if not slots then return false end
        local other = slots[1] == action.slot and slots[2] or slots[1]
        if action.otherWorn == action.link or Worn(other) ~= action.link then return false end
    end
    attempt = nil
    failedLinks[action.link] = nil
    Publish(action, "Equipped")
    AutoGear.Say("Equipped " .. action.link .. ".")
    NS.OnBagsChanged("EQUIP_CONFIRMED")
    return true
end

local function VerifyEquip(current)
    if attempt ~= current or ConfirmEquip() then return end
    local action = current.action
    if current.how == "name" and action.canUseBag and AutoGear.GetMode("equip") == "automatic"
        and not InCombatLockdown() and AutoGear.BagItemLink(action.bag, action.invSlot) == action.link then
        local score, fallback = AutoGear.NewScorer()
        local fresh = NS.CompareGear(action.link, score, true)
        if fallback() then fresh = NS.CompareGear(action.link, score, true) end
        if fresh and fresh.canUseBag and fresh.slot == action.slot and fresh.worn == action.worn
            and AutoGear.UseBagItem(action.bag, action.invSlot) then
            current.how = "use"
            if ConfirmEquip() then return end
            C_Timer.After(EQUIP_TIMEOUT, function() VerifyEquip(current) end)
            return
        end
    end
    attempt = nil
    MarkFailed(action.link)
    Publish(action, "Equip could not be verified")
    NS.OnBagsChanged("EQUIP_UNVERIFIED")
end

local function RunScan(preview)
    local mode = AutoGear.GetMode("equip")
    if attempt then return end
    if mode ~= "recommend" then announcedUpgrade = nil end
    if not preview and mode == "off" then Publish(nil, "Bag automation off") return end
    local action = FindBestUpgrade()
    if InCombatLockdown() then Publish(action, "Paused in combat") return end
    if not action then
        if not report.pending then announcedUpgrade = nil end
        local status = report.pending and "Waiting for item data" or "No eligible bag upgrade"
        if report["Bind on Equip"] then status = status .. " | Bind on Equip skipped" end
        Publish(nil, status)
        return
    end
    if preview or mode == "recommend" then
        if not preview and AutoGearDB.verbose and (not announcedUpgrade
            or announcedUpgrade.link ~= action.link or announcedUpgrade.slot ~= action.slot
            or announcedUpgrade.worn ~= action.worn or announcedUpgrade.gain ~= action.gain) then
            AutoGear.Say(string.format("Recommended upgrade: %s (%+.1f, %s).", action.link, action.gain, action.note))
            announcedUpgrade = action
        end
        Publish(action, "Recommended upgrade")
        return
    end
    if not C_Timer or not C_Timer.After then Publish(action, "Equip verification unavailable") return end
    local current = { action = action }
    attempt = current
    current.how = AutoGear.EquipAction(action)
    if not current.how then
        attempt = nil
        MarkFailed(action.link)
        Publish(action, "Could not safely equip")
        NS.OnBagsChanged("EQUIP_UNAVAILABLE")
        return
    end
    if attempt ~= current or ConfirmEquip() then return end
    Publish(action, "Checking equipment change")
    C_Timer.After(EQUIP_TIMEOUT, function() VerifyEquip(current) end)
end

function NS.OnBagsChanged(event)
    if event == "PLAYER_LEVEL_UP" or event == "SPELLS_CHANGED" then
        NS.ResetFailedLinks()
        AutoGear.ResetSpellbookCache()
    elseif event == "SKILL_LINES_CHANGED" and AutoGear.ResetSpellbookCache() then
        NS.ResetFailedLinks()
    end
    if attempt then
        if event == "PLAYER_EQUIPMENT_CHANGED" then ConfirmEquip() end
        return
    end
    if scanPending then return end
    if C_Timer and C_Timer.After then
        scanPending = true
        C_Timer.After(0.6, function()
            scanPending = false
            RunScan()
        end)
    end
end

function NS.OnItemDataReceived(id, success)
    if success and pendingData[id] then NS.OnBagsChanged("ITEM_DATA_READY") end
    if success and NS.OnQuestItemData then NS.OnQuestItemData(id) end
end

function NS.PreviewBags()
    RunScan(true)
end

function NS.TestEquip()
    local action = FindBestUpgrade()
    if action then
        AutoGear.Reply(string.format("Would equip: %s (%+.1f, %s)", action.link, action.gain, action.note))
    else
        AutoGear.Reply("No eligible bag upgrade.")
    end
    AutoGear.Reply(NS.ScanSummary())
end

function NS.Test()
    NS.TestQuest()
    NS.TestEquip()
end

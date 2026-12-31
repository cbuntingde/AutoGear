-- AutoGear PawnBridge.lua: safe bridge to Pawn scoring.
-- Pawn is an optional manual comparison provider, never automatic authority.
local ADDON, NS = ...

local bridge = {}
NS.Pawn = bridge

-- WoW class IDs, used to read Pawn's ClassID/SpecID metadata on provider
-- scales instead of guessing from localized scale names.
local CLASS_IDS = {
    WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5,
    DEATHKNIGHT = 6, SHAMAN = 7, MAGE = 8, WARLOCK = 9, MONK = 10, DRUID = 11,
}

function bridge.IsAvailable()
    if type(PawnIsReady)~="function" then return false end
    local ok, ready=pcall(PawnIsReady)
    return ok and (not AutoGear or AutoGear.Accessible(ready)) and ready==true
        and type(PawnGetItemData) == "function"
        and type(PawnGetSingleValueFromItem) == "function"
        and type(PawnCommon) == "table" and type(PawnCommon.Scales) == "table"
end

-- Full scale list ({ Name, LocalizedName, IsVisible, ... }), or {} when Pawn
-- is unavailable/not initialized yet.
function bridge.GetScales()
    local out = {}
    if not bridge.IsAvailable() then return out end
    local ok, scales = pcall(PawnGetAllScalesEx)
    if not ok or type(scales) ~= "table" then return out end
    for _, s in ipairs(scales) do
        if type(s) == "table" and type(s.Name) == "string" then
            out[#out + 1] = s
        end
    end
    return out
end

-- List visible scale names (the internal names PawnGetSingleValueFromItem
-- expects), sorted. Empty table when Pawn is unavailable.
function bridge.GetVisibleScales()
    local out = {}
    for _, s in ipairs(bridge.GetScales()) do
        if s.IsVisible then out[#out + 1] = s.Name end
    end
    table.sort(out)
    return out
end

function bridge.ScaleLabel(name)
    local scales = type(PawnCommon) == "table" and PawnCommon.Scales
    local scale = scales and scales[name]
    return (scale and scale.LocalizedName) or name
end

-- Score an item link with a Pawn scale. Returns number or nil.
function bridge.Score(itemLink, scaleName)
    if not bridge.IsAvailable() or not itemLink or not scaleName then return nil end
    local ok, item = pcall(PawnGetItemData, itemLink)
    if not ok or not item then return nil end
    local ok2, value = pcall(PawnGetSingleValueFromItem, item, scaleName)
    if not ok2 or not AutoGear.Accessible(value) or type(value) ~= "number" or value~=value or math.abs(value)==math.huge then return nil end
    return value
end

-- Step-by-step detection report for "/ag pawn". Each line names one link in
-- the chain so a missing Pawn can be pinned to its exact cause.
function bridge.Diagnose()
    local out = {}
    local function add(k, v) out[#out + 1] = k .. ": " .. tostring(v) end
    add("bridge available", bridge.IsAvailable())
    add("PawnIsReady fn", type(PawnIsReady) == "function")
    if type(PawnIsReady) == "function" then
        local ok, ready = pcall(PawnIsReady)
        add("PawnIsReady()", (ok and ready) and "true" or (ok and "false (not ready yet)" or ("error: " .. tostring(ready))))
    end
    add("PawnGetItemData fn", type(PawnGetItemData) == "function")
    add("PawnGetSingleValueFromItem fn", type(PawnGetSingleValueFromItem) == "function")
    local scales = (type(PawnCommon) == "table" and type(PawnCommon.Scales) == "table") and PawnCommon.Scales or nil
    add("PawnCommon.Scales", scales and "table" or type(PawnCommon))
    if scales then
        local total, visible = 0, 0
        for name in pairs(scales) do
            total = total + 1
            local ok, v = pcall(PawnIsScaleVisible, name)
            if ok and v then visible = visible + 1 end
        end
        add("scales total/visible", total .. "/" .. visible)
    end
    add("suggested scale", tostring(bridge.SuggestScale(AutoGear and AutoGear.GetSpec and AutoGear.GetSpec())))
    return out
end

-- SpecID of a spec for matching Pawn's ClassID/SpecID metadata. Vanilla/classic
-- Pawn scales use SpecID 1..3 in class order (Paladin: 1 Holy, 2 Protection,
-- 3 Retribution), so position is normally the SpecID. Specs that don't fit
-- that shape (Druid's split Feral: Cat and Bear both need SpecID 2) carry an
-- explicit pawnSpecID.
local function SpecOrdinal(spec)
    if spec.pawnSpecID then return spec.pawnSpecID end
    local n = 0
    for _, s in ipairs(NS.SPECS) do
        if s.class == spec.class then
            n = n + 1
            if s == spec then return n end
        end
    end
    return nil
end

local function Contains(haystack, needle)
    return haystack and haystack ~= "" and haystack:find(needle, 1, true) ~= nil
end

-- Best scale for a spec.
-- 1) Match Pawn's ClassID/SpecID metadata (language-independent, handles Ret
--    paladins getting the Retribution scale instead of the first class scale).
-- 2) Match class+spec in LocalizedName/Name.
-- 3) Prefer any visible scale for the class.
-- 4) First visible scale.
function bridge.SuggestScale(spec)
    local scales = bridge.GetScales()
    if #scales == 0 then return nil end

    if spec then
        local classID = CLASS_IDS[spec.class]
        local ordinal = SpecOrdinal(spec)
        if classID and ordinal then
            local fallback
            for _, s in ipairs(scales) do
                local scale = PawnCommon.Scales[s.Name]
                if type(scale) == "table" and scale.ClassID == classID and scale.SpecID == ordinal then
                    if s.IsVisible then return s.Name end
                    fallback = fallback or s.Name
                end
            end
            if fallback then return fallback end
        end

        local classNeedle = tostring(spec.className):upper()
        local specNeedle = tostring(spec.name):upper()
        local fallback
        for _, s in ipairs(scales) do
            local label = (tostring(s.LocalizedName or "") .. " " .. s.Name):upper()
            if Contains(label, classNeedle) and Contains(label, specNeedle) then
                if s.IsVisible then return s.Name end
                fallback = fallback or s.Name
            end
        end
        if fallback then return fallback end

        for _, s in ipairs(scales) do
            if s.IsVisible and Contains((tostring(s.LocalizedName or "") .. " " .. s.Name):upper(), classNeedle) then
                return s.Name
            end
        end
    end

    for _, s in ipairs(scales) do
        if s.IsVisible then return s.Name end
    end
    return nil
end

-- Resolve user input ("Paladin: Retribution", "classic:paladin3", "ret")
-- to a scale's internal name. Returns nil when unknown or ambiguous.
function bridge.FindScale(input)
    local raw = tostring(input or ""):lower():match("^%s*(.-)%s*$")
    if raw == "" then return nil end
    local function Key(v) return tostring(v):upper():gsub("[^%w]", "") end
    local q = Key(raw)
    if q == "" then return nil end

    local partial, partialCount = nil, 0
    for _, s in ipairs(bridge.GetScales()) do
        local nameKey = Key(s.Name)
        local labelKey = Key(s.LocalizedName or "")
        if nameKey == q or labelKey == q then return s.Name end
        if #q >= 3 and (Contains(nameKey, q) or Contains(labelKey, q)) then
            partial = partial or s.Name
            partialCount = partialCount + 1
        end
    end
    if partialCount == 1 then return partial end
    return nil
end

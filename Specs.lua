-- AutoGear specialization catalog; weights are supplied by LibForeverGear.
local ADDON, NS = ...
NS.SPECS = {}
NS.SPEC_BY_KEY = {}

-- pawnSpecID overrides the classic Pawn SpecID that PawnBridge otherwise
-- derives from the spec's position in its class. Needed where a class has more
-- entries than Pawn's 1..3 scales (Druid's Feral is split into Cat and Bear).
local function Spec(classToken, className, specKey, specName, role, pawnSpecID)
    local s = { class = classToken, className = className, key = classToken .. "_" .. specKey, spec = specKey, name = specName, role = role, pawnSpecID = pawnSpecID }
    table.insert(NS.SPECS, s)
    NS.SPEC_BY_KEY[s.key] = s
    return s
end

-- Class/spec identifiers only; weights are owned by LibForeverGear.
Spec("WARRIOR", "Warrior", "ARMS", "Arms", "DPS")
Spec("WARRIOR", "Warrior", "FURY", "Fury", "DPS")
Spec("WARRIOR", "Warrior", "PROT", "Protection", "TANK")
Spec("PALADIN", "Paladin", "HOLY", "Holy", "HEALER")
Spec("PALADIN", "Paladin", "PROT", "Protection", "TANK")
Spec("PALADIN", "Paladin", "RETRI", "Retribution", "DPS")
Spec("HUNTER", "Hunter", "BM", "Beast Mastery", "DPS")
Spec("HUNTER", "Hunter", "MM", "Marksmanship", "DPS")
Spec("HUNTER", "Hunter", "SURV", "Survival", "DPS")
Spec("ROGUE", "Rogue", "ASSA", "Assassination", "DPS")
Spec("ROGUE", "Rogue", "COMBAT", "Combat", "DPS")
Spec("ROGUE", "Rogue", "SUB", "Subtlety", "DPS")
Spec("PRIEST", "Priest", "DISC", "Discipline", "HEALER")
Spec("PRIEST", "Priest", "HOLY", "Holy", "HEALER")
Spec("PRIEST", "Priest", "SHADOW", "Shadow", "DPS")
Spec("SHAMAN", "Shaman", "ELE", "Elemental", "DPS")
Spec("SHAMAN", "Shaman", "ENH", "Enhancement", "DPS")
Spec("SHAMAN", "Shaman", "RESTO", "Restoration", "HEALER")
Spec("MAGE", "Mage", "ARCANE", "Arcane", "DPS")
Spec("MAGE", "Mage", "FIRE", "Fire", "DPS")
Spec("MAGE", "Mage", "FROST", "Frost", "DPS")
Spec("WARLOCK", "Warlock", "AFF", "Affliction", "DPS")
Spec("WARLOCK", "Warlock", "DEMO", "Demonology", "DPS")
Spec("WARLOCK", "Warlock", "DESTRO", "Destruction", "DPS")
Spec("DRUID", "Druid", "BAL", "Balance", "DPS", 1)
Spec("DRUID", "Druid", "FERAL_CAT", "Feral (Cat)", "DPS", 2)
Spec("DRUID", "Druid", "FERAL_BEAR", "Feral (Bear)", "TANK", 2)
Spec("DRUID", "Druid", "RESTO", "Restoration", "HEALER", 3)

-- 1.2.0 replaced the single Feral entry with Cat/Bear. Keep the old key valid
-- so a saved profile is not read as another class's and cleared on startup.
NS.SPEC_BY_KEY["DRUID_FERAL"] = NS.SPEC_BY_KEY["DRUID_FERAL_CAT"]

-- Match user input like "mage frost", "pal ret", "PRIEST_SHADOW" or
-- "beast mastery" to a spec. Returns spec table, or nil when unknown or
-- ambiguous ("holy" alone matches both Paladin and Priest).
local CLASS_ALIASES = {
    PALLY = "PALADIN", PALA = "PALADIN", PAL = "PALADIN",
    LOCK = "WARLOCK", SHAM = "SHAMAN", DROOD = "DRUID",
    WAR = "WARRIOR", HUNT = "HUNTER",
}
local SPEC_ALIASES = {
    PROT = "PROTECTION", RET = "RETRIBUTION", RETRI = "RETRIBUTION",
    DISC = "DISCIPLINE", RESTO = "RESTORATION",
    BM = "BEASTMASTERY", MM = "MARKSMANSHIP", SURV = "SURVIVAL",
    ASSA = "ASSASSINATION", SUB = "SUBTLETY",
    AFF = "AFFLICTION", DEMO = "DEMONOLOGY", DESTRO = "DESTRUCTION",
    ENH = "ENHANCEMENT", ELE = "ELEMENTAL", BAL = "BALANCE",
    -- Druid Feral split (1.2.0): bare "feral" defaults to the Cat DPS role.
    FERAL = "FERALCAT", CAT = "FERALCAT", FERALDPS = "FERALCAT",
    BEAR = "FERALBEAR", FERALTANK = "FERALBEAR",
}

local function Squash(value)
    return (value or ""):upper():gsub("[^%w]", "")
end

local function Words(input)
    local out = {}
    for word in input:upper():gmatch("%w+") do out[#out + 1] = word end
    return out
end

local CLASS_NAMES = {}
for _, s in ipairs(NS.SPECS) do CLASS_NAMES[Squash(s.className)] = true end

local function IsClassWord(word)
    word = CLASS_ALIASES[word] or word
    for name in pairs(CLASS_NAMES) do
        if #word >= 3 and name:sub(1, #word) == word then return true end
    end
    return false
end

local function MatchesPrefix(value, query)
    if #query < 2 then return value == query end
    return value:sub(1, #query) == query
end

function NS.FindSpec(input)
    if not input or input == "" then return nil end
    local raw = input:match("^%s*(.-)%s*$")
    if raw == "" then return nil end

    -- Exact key / class+spec / class+name first. A bare spec name is handled
    -- below so shared names ("holy", "protection") can be reported ambiguous.
    local q = Squash(raw)
    for _, s in ipairs(NS.SPECS) do
        if Squash(s.class .. s.spec) == q or Squash(s.key) == q then return s end
    end
    for _, s in ipairs(NS.SPECS) do
        if Squash(s.className .. s.name) == q then return s end
    end

    local words = Words(raw)
    local classQ, specQ
    if #words == 1 then
        specQ = Squash(words[1])
    else
        classQ = Squash(words[1])
        specQ = Squash(table.concat(words, "", 2))
        if not IsClassWord(classQ) and IsClassWord(Squash(words[#words])) then
            classQ = Squash(words[#words])
            specQ = Squash(table.concat(words, "", 1, #words - 1))
        elseif not IsClassWord(classQ) then
            classQ, specQ = nil, Squash(raw) -- multi-word spec: "beast mastery"
        end
    end
    classQ = classQ and (CLASS_ALIASES[classQ] or classQ)
    specQ = SPEC_ALIASES[specQ] or specQ

    local matches = {}
    for _, s in ipairs(NS.SPECS) do
        local classOK = (not classQ) or MatchesPrefix(Squash(s.className), classQ)
        local specOK = MatchesPrefix(Squash(s.name), specQ) or MatchesPrefix(Squash(s.spec), specQ)
        if classOK and specOK then matches[#matches + 1] = s end
    end
    if #matches == 1 then return matches[1] end
    return nil
end

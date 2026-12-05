-- AutoGear Specs.lua: class/spec catalog + fallback stat weights.
-- Used when Pawn is missing (or has no visible scale). Weights use Pawn stat
-- names so both paths score the same GetItemStats() table.
local ADDON, NS = ...
NS.SPECS = {}
NS.SPEC_BY_KEY = {}

-- pawnSpecID overrides the classic Pawn SpecID that PawnBridge otherwise
-- derives from the spec's position in its class. Needed where a class has more
-- entries than Pawn's 1..3 scales (Druid's Feral is split into Cat and Bear).
local function Spec(classToken, className, specKey, specName, role, weights, pawnSpecID)
    local s = { class = classToken, className = className, key = classToken .. "_" .. specKey, spec = specKey, name = specName, role = role, weights = weights, pawnSpecID = pawnSpecID }
    table.insert(NS.SPECS, s)
    NS.SPEC_BY_KEY[s.key] = s
    return s
end

-- Shared building blocks (classic-style weights for Forever's 9 classes).
local TANK = { Stamina = 1.0, Armor = 0.5, DefenseRating = 1.0, DodgeRating = 0.8, ParryRating = 0.8, BlockRating = 0.5, BlockValue = 0.3, Strength = 0.5, Agility = 0.3, Health = 0.05, HitRating = 0.4 }
local MELEE_STR = { Strength = 1.0, Agility = 0.6, Ap = 0.45, HitRating = 0.8, CritRating = 0.55, HasteRating = 0.3, Stamina = 0.3, Health = 0.02, Armor = 0.05 }
local MELEE_AGI = { Agility = 1.0, Strength = 0.7, Ap = 0.5, HitRating = 0.8, CritRating = 0.6, HasteRating = 0.35, Stamina = 0.3, Health = 0.02, Armor = 0.05 }
local CASTER = { SpellDamage = 0.9, SpellPower = 0.9, Intellect = 0.6, Spirit = 0.35, Stamina = 0.3, Mana = 0.02, Mp5 = 0.5, SpellHitRating = 0.8, SpellCritRating = 0.6, SpellHasteRating = 0.5 }
local HEALER = { Healing = 1.0, Intellect = 0.7, Spirit = 0.7, Mana = 0.03, Mp5 = 0.8, SpellCritRating = 0.4, SpellHasteRating = 0.3, Stamina = 0.3, SpellPower = 0.5 }

local function With(base, extra)
    local t = {}
    for k, v in pairs(base) do t[k] = v end
    for k, v in pairs(extra) do t[k] = v end
    return t
end

-- Warrior
Spec("WARRIOR", "Warrior", "ARMS", "Arms", "DPS", With(MELEE_STR, {}))
Spec("WARRIOR", "Warrior", "FURY", "Fury", "DPS", With(MELEE_STR, { HasteRating = 0.4 }))
Spec("WARRIOR", "Warrior", "PROT", "Protection", "TANK", With(TANK, {}))
-- Paladin
Spec("PALADIN", "Paladin", "HOLY", "Holy", "HEALER", With(HEALER, {}))
Spec("PALADIN", "Paladin", "PROT", "Protection", "TANK", With(TANK, { Intellect = 0.2, SpellDamage = 0.2 }))
Spec("PALADIN", "Paladin", "RETRI", "Retribution", "DPS", With(MELEE_STR, { SpellDamage = 0.25, Intellect = 0.25 }))
-- Hunter (all three lean Agility/Ranged AP)
local HUNTER = { Agility = 1.0, Rap = 0.5, Ap = 0.35, HitRating = 0.8, CritRating = 0.6, HasteRating = 0.35, Intellect = 0.3, Spirit = 0.1, Stamina = 0.3, Mana = 0.01, Mp5 = 0.3 }
Spec("HUNTER", "Hunter", "BM", "Beast Mastery", "DPS", With(HUNTER, {}))
Spec("HUNTER", "Hunter", "MM", "Marksmanship", "DPS", With(HUNTER, { Rap = 0.6 }))
Spec("HUNTER", "Hunter", "SURV", "Survival", "DPS", With(HUNTER, {}))
-- Rogue
Spec("ROGUE", "Rogue", "ASSA", "Assassination", "DPS", With(MELEE_AGI, {}))
Spec("ROGUE", "Rogue", "COMBAT", "Combat", "DPS", With(MELEE_AGI, { Strength = 0.8 }))
Spec("ROGUE", "Rogue", "SUB", "Subtlety", "DPS", With(MELEE_AGI, {}))
-- Priest
Spec("PRIEST", "Priest", "DISC", "Discipline", "HEALER", With(HEALER, {}))
Spec("PRIEST", "Priest", "HOLY", "Holy", "HEALER", With(HEALER, {}))
Spec("PRIEST", "Priest", "SHADOW", "Shadow", "DPS", With(CASTER, { ShadowSpellDamage = 1.0, SpellDamage = 0.8, Spirit = 0.45 }))
-- Shaman
Spec("SHAMAN", "Shaman", "ELE", "Elemental", "DPS", With(CASTER, { SpellDamage = 1.0 }))
Spec("SHAMAN", "Shaman", "ENH", "Enhancement", "DPS", { Strength = 0.8, Agility = 1.0, Ap = 0.5, Intellect = 0.35, SpellDamage = 0.4, HitRating = 0.8, CritRating = 0.55, HasteRating = 0.35, Stamina = 0.3, Mp5 = 0.3 })
Spec("SHAMAN", "Shaman", "RESTO", "Restoration", "HEALER", With(HEALER, {}))
-- Mage
Spec("MAGE", "Mage", "ARCANE", "Arcane", "DPS", With(CASTER, { ArcaneSpellDamage = 1.0, SpellDamage = 0.8 }))
Spec("MAGE", "Mage", "FIRE", "Fire", "DPS", With(CASTER, { FireSpellDamage = 1.0, SpellDamage = 0.8 }))
Spec("MAGE", "Mage", "FROST", "Frost", "DPS", With(CASTER, { FrostSpellDamage = 1.0, SpellDamage = 0.8 }))
-- Warlock
Spec("WARLOCK", "Warlock", "AFF", "Affliction", "DPS", With(CASTER, { ShadowSpellDamage = 1.0, SpellDamage = 0.85, Stamina = 0.4 }))
Spec("WARLOCK", "Warlock", "DEMO", "Demonology", "DPS", With(CASTER, { ShadowSpellDamage = 1.0, SpellDamage = 0.85, Stamina = 0.45 }))
Spec("WARLOCK", "Warlock", "DESTRO", "Destruction", "DPS", With(CASTER, { FireSpellDamage = 0.9, ShadowSpellDamage = 0.9, SpellDamage = 0.85 }))
-- Druid. Feral is split: Cat is the melee DPS form, Bear the tank form, and
-- Forever scales both forms' paw damage off equipped weapon DPS (see
-- doc/feral-cat-bear-specs.md). Weights are normalized from published
-- level-60 EP tables, not Pawn. Both feral entries map to Pawn's single Feral
-- scale (SpecID 2), so Restoration must stay at SpecID 3.
local FERAL_CAT = { Agility = 1.0, Strength = 0.87, Ap = 0.43, FeralAp = 0.43, HitRating = 1.2, CritRating = 1.4, ExpertiseRating = 0.9, HasteRating = 0.6, Stamina = 0.13, Intellect = 0.05, Armor = 0.01, Health = 0.02 }
local FERAL_BEAR = { Stamina = 1.0, Armor = 0.2, Strength = 0.41, Agility = 0.33, Ap = 0.19, FeralAp = 0.19, HitRating = 0.75, ExpertiseRating = 0.9, DefenseRating = 0.45, CritRating = 0.45, HasteRating = 0.28, DodgeRating = 0.05, Health = 0.08 }
Spec("DRUID", "Druid", "BAL", "Balance", "DPS", With(CASTER, { ArcaneSpellDamage = 1.0, NatureSpellDamage = 1.0, SpellDamage = 0.8 }), 1)
Spec("DRUID", "Druid", "FERAL_CAT", "Feral (Cat)", "DPS", FERAL_CAT, 2)
Spec("DRUID", "Druid", "FERAL_BEAR", "Feral (Bear)", "TANK", FERAL_BEAR, 2)
Spec("DRUID", "Druid", "RESTO", "Restoration", "HEALER", With(HEALER, {}), 3)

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

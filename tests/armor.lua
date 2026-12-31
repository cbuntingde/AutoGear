-- Offline armor regression checks against the actual Core/Equip modules.
-- Run from repository root: lua tests/armor.lua
unpack = unpack or table.unpack
local class, level, learned, skills, worn = "HUNTER", 1, {}, {}, {}
function UnitClass() return class, class end
function UnitLevel() return level end
function GetBuildInfo() return "1.60.1", "71619", "", 16001 end
function GetInventoryItemLink(_, slot) return worn[slot] end
function CreateFrame() return { RegisterEvent = function() end, SetScript = function() end } end
SlashCmdList = {}
C_SpellBook = { FindSpellBookSlotForSpell = function(id) return learned[id] and 1 or nil end }
C_SkillInfo = { GetSkillLineInfoByID = function(id) return skills[id] end }
local items = {
    cloth = { 1, "INVTYPE_CHEST", 20 }, leather = { 2, "INVTYPE_CHEST", 30 },
    mail = { 3, "INVTYPE_CHEST", 10 }, strongmail = { 3, "INVTYPE_CHEST", 40 },
    plate = { 4, "INVTYPE_CHEST", 50 }, cloak = { 1, "INVTYPE_CLOAK", 10 },
}
C_Item = {
    GetItemInfoInstant = function(link)
        local i = items[link]; if i then return 1, "Armor", "Type", i[2], 1, 4, i[1] end
    end,
    GetItemInfo = function(link)
        local i = items[link]; if i then return link, link, 2, 10, 1, "Armor", "Type", 1, i[2], 0, 0, 4, i[1], 1 end
    end,
    IsEquippableItem = function() return true end,
}
local ns = {}
assert(loadfile("Specs.lua"))("AutoGear", ns)
assert(loadfile("Core.lua"))("AutoGear", ns)
assert(loadfile("Equip.lua"))("AutoGear", ns)
AutoGearDB = {}
local ag = AutoGear
local checks = 0
local function eq(actual, expected, label)
    checks = checks + 1
    assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
for token, tier in pairs({ HUNTER=2, SHAMAN=2, WARRIOR=3, PALADIN=3, DRUID=2, ROGUE=2, PRIEST=1, MAGE=1, WARLOCK=1 }) do
    class, level = token, 1
    eq(ag.BestArmorSubclass(), tier, token .. " starting tier")
end
for _, token in ipairs({"HUNTER", "SHAMAN", "WARRIOR", "PALADIN"}) do
    class = token
    local start = (token == "HUNTER" or token == "SHAMAN") and 2 or 3
    local spell = start == 2 and 8737 or 750
    local skill = start == 2 and 413 or 293
    learned, skills, worn = {}, {}, {}
    level = 39; learned[spell] = true
    eq(ag.BestArmorSubclass(), start, token .. " pre-40")
    level = 40; learned[spell] = nil
    eq(ag.BestArmorSubclass(), start, token .. " untrained level 40")
    skills[skill] = { rank = 0, isHeader = false }
    eq(ag.BestArmorSubclass(), start, token .. " rank zero")
    learned[spell] = true
    eq(ag.BestArmorSubclass(), start + 1, token .. " learned spell ID")
    learned[spell] = nil; skills[skill].rank = 1
    eq(ag.BestArmorSubclass(), start + 1, token .. " learned skill ID")
end
class, level, learned, skills, worn = "HUNTER", 40, {}, {}, {}
eq(ag.CanUseArmor("leather"), true, "untrained hunter leather")
eq(ag.CanUseArmor("mail"), false, "untrained hunter mail")
eq(ag.CanUseArmor("cloak"), true, "cloak exempt")
eq(ag.ArmorSubclassOf("cloak"), nil, "cloak is not armor transition")
learned[8737] = true
worn[5] = "leather"
local function score(link) return items[link][3], "test" end
eq(ns.CompareGear("mail", score, true), nil, "preferred policy avoids downgrade")
local action = ns.CompareGear("strongmail", score, true)
eq(action and action.gain, 10, "preferred tier positive upgrade")
AutoGearDB.armorPolicy = "force"
action = ns.CompareGear("mail", score, true)
eq(action and action.gain, -20, "force policy retains true negative gain")
eq(action and action.note, "Armor tier upgrade", "force policy explanation")
AutoGearDB.armorPolicy = "usable"
eq(ag.CanUseArmor("leather"), true, "usable policy lighter armor")
eq(ag.CanUseArmor("plate"), false, "usable policy still rejects untrained armor")
eq(ns.CompareGear("mail", score, true), nil, "usable policy avoids downgrade")
learned = {}; worn[5] = "mail"
eq(ag.BestArmorSubclass(), 3, "already worn mail proves eligibility")
print("Armor regression checks passed: " .. checks)

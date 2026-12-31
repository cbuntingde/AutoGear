-- Run from AutoGear. No client calls except mocked documented APIs.
local ns={}
local checkCount=0
local function check(condition,message) checkCount=checkCount+1; assert(condition,message) end
unpack=unpack or table.unpack
CR_HIT_MELEE=6; CR_HIT_SPELL=8; CR_CRIT_MELEE=9
local SECRET={}
function issecretvalue(v) return v==SECRET end
function GetCombatRating(index) if index==8 then return SECRET end return 20 end
function GetCombatRatingBonus(index) return index==9 and 2 or 1 end
function GetCombatRatingBonusForCombatRatingValue(index,value) if index==8 then return SECRET end return value/10 end
function GetBuildInfo() return "1.60.1","71619","",16001 end
function GetLocale() return "enUS" end
function GetServerTime() return 1798650000 end
function UnitClass() return "Hunter","HUNTER" end
function UnitLevel() return 40 end
local combat=false
function InCombatLockdown() return combat end
assert(loadfile("../LibForeverGear/Core.lua"))("LibForeverGear",{})
assert(loadfile("../LibForeverGear/Live.lua"))("LibForeverGear",{})
assert(loadfile("../LibForeverGear/Evidence.lua"))("LibForeverGear",{})
local lib=LibForeverGear
local rows=lib.CaptureRatingEvidence()
check(#rows==3,"only available rating constants")
check(rows[1].key=="CR_HIT_MELEE" and rows[1].samples[3].rating==20 and rows[1].samples[3].bonus==2,"direct conversion probe")
check(rows[2].equippedRating==nil and #rows[2].samples==0,"restricted values omitted")
local a="|Hitem:100:0:0:0:0:0:1|h[Test A]|h"
local b="|Hitem:100:0:0:0:0:0:2|h[Test B]|h"
local calls=0
local cached=true
local stats={ITEM_MOD_AGILITY_SHORT=9}
local classID=2
C_Item={
    IsItemDataCachedByID=function() return cached end,
    GetItemInfoInstant=function() calls=calls+1; return 100,"Weapon","Bow","INVTYPE_RANGED",1,classID,2 end,
    GetItemInfo=function() return "Test",a,2,40,30,"Weapon","Bow",1,"INVTYPE_RANGED",1,1,classID,2,2,0,12 end,
    GetItemStats=function() return stats end,
    GetItemSpell=function() return nil end,
    GetItemUniquenessByID=function() return false,nil,2,17 end,
}
C_TooltipInfo={GetHyperlink=function() return {lines={{leftText="10 - 30 Damage",rightText="Speed 2.00"},{leftText="(10.0 damage per second)"}}} end}
local item=lib.CaptureItemEvidence(a)
check(item.id==100 and item.itemString=="item:100:0:0:0:0:0:1" and item.setID==12,"exact link and item info")
check(item.stats.ITEM_MOD_AGILITY_SHORT==9 and item.weapon.dps==10,"raw stats and weapon evidence")
check(item.unique==false and item.limitCount==2 and item.limitID==17 and item.spellID==0,"availability evidence")
check(lib.CaptureItemEvidence(b).itemString~=item.itemString,"same base variants preserved")
cached=false; calls=0
local missing,reason=lib.CaptureItemEvidence(a)
check(missing==nil and reason=="uncached" and calls==0,"no uncached queries")
cached=true; stats={ITEM_MOD_AGILITY_SHORT=SECRET}
check(lib.CaptureItemEvidence(a).stats==nil,"restricted stat table rejected as incomplete")
stats={ITEM_MOD_AGILITY_SHORT=9}; classID=0
check(lib.CaptureItemEvidence(a)==nil,"non-gear ignored")
classID=2
check(lib.CaptureItemEvidence("item:100")==nil,"bare ID not a variant link")
local payload, replies, serials=nil,{},0
AutoGear={GetSpec=function() return {key="HUNTER_BM"} end, BestArmorSubclass=function() return 2 end,
    Reply=function(msg) replies[#replies+1]=msg end}
C_EncodingUtil={SerializeJSON=function(v) payload=v; serials=serials+1; return "{}" end, EncodeBase64=function() return "e30=" end}
function GetInventoryItemLink(_,slot) if slot==18 then return a end end
C_Container={GetContainerNumSlots=function(bag) return bag==0 and 1 or 0 end, GetContainerItemLink=function() return b end}
assert(loadfile("Evidence.lua"))("AutoGear",ns)
ns.EvidenceCommand("status"); check(AutoGearEvidenceDB==nil and serials==0,"status does not collect")
ns.EvidenceCommand("capture")
check(payload.build==71619 and payload.class=="HUNTER" and payload.level==40 and payload.armorTier==2,"client provenance")
check(#payload.items==2 and payload.items[1].origin=="equipped" and payload.items[2].origin=="bag","capture provenance and exact slots")
check(payload.character==nil and payload.realm==nil and payload.guid==nil,"no player identity")
check(AutoGearEvidenceDB=="AGE1:e30=","persist only explicit capture")
local before=AutoGearEvidenceDB; combat=true
ns.EvidenceCommand("capture"); check(AutoGearEvidenceDB==before and serials==1,"combat blocked")
combat=false
ns.EvidenceCommand("item "..a); check(#payload.items==1 and payload.items[1].origin=="linked","linked item evidence separate")
for i=1,12 do ns.EvidenceCommand("capture") end
local n=0; for _ in AutoGearEvidenceDB:gmatch("e30=") do n=n+1 end
check(n==8,"bounded captures")
ns.EvidenceCommand("clear"); check(AutoGearEvidenceDB==nil,"local capture clear")
print("Evidence capture checks passed: "..checkCount)

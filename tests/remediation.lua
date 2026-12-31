-- AutoGear 1.5.0: source-level regression tests using mocked Forever APIs.
unpack=unpack or table.unpack
local ns, checks={},0
local function check(v,msg) checks=checks+1; assert(v,msg) end
local class, combat, level, specName, name, surname="MAGE",false,40,"Frost","Tester","Forever"
local slots, items={},{}
function UnitClass() return class,class end
function UnitLevel() return level end
function UnitNameUnmodified() return name,surname end
function GetBuildInfo() return "1.60.1","71619","",16001 end
function InCombatLockdown() return combat end
function GetInventoryItemLink(_,slot) return slots[slot] end
function CreateFrame() return {RegisterEvent=function() end,SetScript=function() end} end
function GetTime() return 0 end
SlashCmdList={}
C_SpecializationInfo={GetSpecialization=function() return 3 end,GetSpecializationInfo=function() return 123,specName end}
local a,b,c="|Hitem:10:0|h[A]|h","|Hitem:11:0|h[B]|h","|Hitem:12:0|h[C]|h"
items[a]={id=10,score=10}; items[b]={id=11,score=20}; items[c]={id=12,score=15}
C_Item={GetItemInfoInstant=function(link) local i=items[link]; if i then return i.id,"Armor","Misc","INVTYPE_FINGER",1,4,0 end end,
GetItemInfo=function(link) if items[link] then return "Ring",link,2,10,1,"Armor","Misc",1,"INVTYPE_FINGER",1,0,4,0,1 end end,
IsEquippableItem=function() return true end,
GetItemUniquenessByID=function(link) local item=items[link]; return item.unique==true,nil,item.limit,item.category end,
EquipItemByName=function() error("not called by this fixture") end}
C_Container={GetContainerItemInfo=function() return {isLocked=false,isBound=true,hyperlink=b} end}
assert(loadfile("Specs.lua"))("AutoGear",ns)
assert(loadfile("PawnBridge.lua"))("AutoGear",ns)
assert(loadfile("Core.lua"))("AutoGear",ns)
assert(loadfile("Equip.lua"))("AutoGear",ns)
local ag=AutoGear
AutoGearDB={chars={[12]={class="MAGE"},["Tester - Realm"]={class="MAGE",specKey="MAGE_FIRE",minimapAngle="bad",autoEquip="bad",log={{t=17,msg="bad"},{t="ok",msg="good"}}}},schema=2}
check(ns.InitSettingsDB(),"corrupt profile migrated")
check(AutoGearDB.schema==4 and AutoGearDB.specKey=="MAGE_FIRE","manual selection preserved")
check(AutoGearDB.chars["Tester - Realm"]~=nil,"legacy data retained")
check(AutoGearDB.minimapAngle==nil and AutoGearDB.autoEquip==false,"invalid fields sanitized")
check(#AutoGearDB.log==1 and AutoGearDB.log[1].msg=="good","invalid log dropped")
AutoGearDB.specAuto=true; ag.SyncSpec()
check(AutoGearDB.specKey=="MAGE_FROST" and ag.detectedSpec=="MAGE_FROST","verified spec name matched")
specName="Unrecognized"; ag.SyncSpec(); check(ag.detectedSpec==nil,"unknown active spec cannot authorize automation")
local secret={}; issecretvalue=function(v) return v==secret end
name=secret; check(ns.CharacterKey()==nil,"restricted identity not used as key"); name="Tester"; issecretvalue=nil
AutoGearDB.specAuto=false; AutoGearDB.armorPolicy="usable"; AutoGearDB.lockedSlots=nil
local function score(link) return items[link].score,"LibForeverGear (advisory)" end
slots[11],slots[12]=a,b
items[b].unique=true
check(ns.CompareGear(b,score,true,0,1)==nil,"duplicate unique-equipped ring cannot replace other slot")
items[b].unique=false; items[b].category=9; items[b].limit=1; items[c].category=9; items[c].limit=1
slots[12]=c
local action=ns.CompareGear(b,score,true,0,1)
check(action and action.slot==12,"unique category allows replacing its own existing item only")
C_Item.GetItemUniquenessByID=function() return nil end
local unknown=ns.CompareGear(b,score,true,0,1)
check(unknown and unknown.eligibility=="unknown","missing uniqueness only yields advisory action")
local calls=0; ag.EachBagSlot=function() calls=calls+1 end
combat=true; ns.PreviewBags(); ns.TestEquip(); check(calls==0,"combat preview/test does not enumerate bags")
-- Test actual incremental bag scan, then cancel it before further API work.
combat=false; AutoGearDB.equipMode="recommend"
local timers,visited={},0
C_Timer={After=function(_,fn) timers[#timers+1]=fn end}
ag.EachBagSlot=function(fn) for i=1,24 do visited=visited+1; fn(0,i,b) end end
ns.OnBagsChanged("BAG_UPDATE_DELAYED")
check(#timers==1,"scan scheduled once")
table.remove(timers,1)()
check(visited==12 and #timers==1,"scan yields after twelve items")
combat=true; table.remove(timers,1)()
check(visited==12 and ns.BagStatus=="Paused in combat","in-progress scan stops before further combat reads")
combat=false; ns.OnBagsChanged("PLAYER_REGEN_ENABLED")
local cycles=0
while #timers>0 do cycles=cycles+1; assert(cycles<10,"scan loop"); table.remove(timers,1)() end
check(visited==36,"deferred scan resumes from a fresh snapshot")
print("Remediation checks passed: "..checks)

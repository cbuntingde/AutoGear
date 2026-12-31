-- Run from AutoGear. Real library and addon scoring, mocked client.
unpack = unpack or table.unpack
function GetBuildInfo() return "1.60.1", "71619", "", 16001 end
function UnitLevel() return 40 end
function UnitClass() return "Mage", "MAGE" end
function CreateFrame() return { RegisterEvent=function() end, SetScript=function() end } end
SlashCmdList = {}
for line in io.lines("../LibForeverGear/LibForeverGear.toc") do
    if line:match("%.lua$") then assert(loadfile("../LibForeverGear/"..line))("LibForeverGear",{}) end
end
local lib=LibForeverGear
local ns={}
assert(loadfile("Specs.lua"))("AutoGear",ns)
assert(loadfile("PawnBridge.lua"))("AutoGear",ns)
local checks=0
local function check(ok,label) checks=checks+1; assert(ok,label) end
for _, spec in ipairs(ns.SPECS) do
    for _,level in ipairs({1,10,20,30,39,40,50,60}) do
        local profile=lib.GetProfile(spec.class,spec.spec,level)
        check(profile and profile.automatic==false,spec.key.." profile at "..level)
        if profile.channel=="SPELL" and spec.role=="DPS" then check((profile.weights.HIT_RATING or 0)>0,spec.key.." caster hit") end
    end
end
check(lib.GetProfile("DRUID","FERAL_CAT",40).weights.ARMOR < lib.GetProfile("DRUID","FERAL_BEAR",40).weights.ARMOR,"cat and bear differ")
check(not lib.GetAccuracyStatus().buildMatched and not lib.GetAccuracyStatus().automatic,"stale data gate")
local w={STRENGTH=1,AGILITY=0.5,HIT_RATING=2,ARMOR=0.1,EXTRA_ARMOR=0.1,WEAPON_DPS=4,RANGED_DPS=6}
check(lib.ScoreStats({[4]=3,ITEM_MOD_STRENGTH_SHORT=3},w)==3,"duplicate alias")
check(lib.ScoreStats({[72]=4},w)==6,"hybrid")
check(lib.ScoreStats({HIT_RATING=5,HIT_SPELL_RATING=5,HIT_MELEE_RATING=5},w,"SPELL")==10,"rating family deduplicated")
check(lib.ScoreStats({HIT_MELEE_RATING=8,HIT_SPELL_RATING=3},w,"SPELL")==6,"channel")
check(lib.ScoreStats({HIT_RATING=5},w,"SPELL",{HIT_RATING=2})==4,"explicit marginal cap budget")
check(lib.ScoreRecord({stats={EXTRA_ARMOR=30},armor=50,dps=10},w,"OFFHAND")==25,"armor and offhand parity")
local raw, loc, itemClass, set, effect = {}, "INVTYPE_CHEST",4,nil,nil
C_Item={ GetItemStats=function(link) return raw[link] end,
    GetItemInfoInstant=function() return 1,"Armor","Type",loc,1,itemClass,1 end,
    GetItemInfo=function() return "Item","link",2,10,1,"Armor","Type",1,loc,1,1,itemClass,1,1,0,set end,
    GetItemSpell=function() return effect end }
local a,b="|Hitem:1:0:0:0:0:0:1|h[Test]|h","|Hitem:1:0:0:0:0:0:2|h[Test]|h"
raw[a]={STRENGTH=5}; raw[b]={STRENGTH=10}
local profile={weights=w,channel="MELEE"}
check(lib.ScoreLiveItem(a,nil,profile)==5 and lib.ScoreLiveItem(b,nil,profile)==10,"same ID suffix variants")
set=123; check(lib.ScoreLiveItem(a,nil,profile)==nil,"set bonus abstention"); set=nil
effect="Proc"; check(lib.ScoreLiveItem(a,nil,profile)==nil,"effect abstention"); effect=nil
loc,itemClass="INVTYPE_WEAPON",2; check(lib.ScoreLiveItem(a,"MAINHAND",profile)==nil,"missing DPS never substitutes ilvl")
raw[a]={STRENGTH=5,DAMAGE_PER_SECOND=10}
check(lib.ScoreLiveItem(a,"MAINHAND",profile)==45 and lib.ScoreLiveItem(a,"OFFHAND",profile)==25,"slot-aware weapon scoring")
raw[a]={UNKNOWN_FUTURE_STAT=10}; check(lib.ScoreLiveItem(a,"MAINHAND",profile)==nil,"unknown stat abstention")
loc,itemClass="INVTYPE_CHEST",4; raw[a]={INTELLECT=10}
assert(loadfile("Core.lua"))("AutoGear",ns)
AutoGearDB={specKey="MAGE_FIRE"}
check(AutoGear.ScoringSource():find("LibForeverGear",1,true)~=nil,"library default without Pawn")
check(AutoGear.Score(a)==10,"AutoGear shared profile scoring")
local modeled={source="LibForeverGear (advisory)",gain=5,note="Higher gear score",eligibility="confirmed",confidence="modeled-live"}
check(not AutoGear.CanAutomaticallyAct("equip",modeled),"off mode gate")
AutoGearDB.autoEquip=true; AutoGearDB.autoQuest=true
check(AutoGear.CanAutomaticallyAct("equip",modeled),"modeled bag auto-equip restored")
check(AutoGear.CanAutomaticallyAct("quest",modeled),"modeled quest claim restored")
AutoGearDB.equipMode="recommend"
check(not AutoGear.CanAutomaticallyAct("equip",modeled),"recommend mode gate")
AutoGearDB.equipMode=nil
check(not AutoGear.CanAutomaticallyAct("equip",{source="Pawn comparison: Test",gain=50}),"Pawn remains manual")
modeled.gain=-5
check(not AutoGear.CanAutomaticallyAct("equip",modeled),"downgrade gate")
AutoGearDB.armorPolicy="force"; modeled.note="Armor tier upgrade"
check(AutoGear.CanAutomaticallyAct("equip",modeled),"explicit forced armor transition")
modeled.gain=math.huge
check(not AutoGear.CanAutomaticallyAct("equip",modeled),"invalid gain gate")
-- Exercise the actual bag event -> scan -> client equip -> verification path.
local worn,bag,combat,equipCalls,timers=a,b,false,0,{}
function GetInventoryItemLink(_,slot) if slot==5 then return worn end end
function InCombatLockdown() return combat end
C_Timer={After=function(_,fn) timers[#timers+1]=fn end}
local function drain()
    local runs=0
    while #timers>0 do
        runs=runs+1; assert(runs<20,"unexpected rescan loop")
        table.remove(timers,1)()
    end
end
raw[b]={INTELLECT=20}
C_Item.IsEquippableItem=function() return true end
C_Item.GetItemUniquenessByID=function() return false end
C_Container={GetContainerItemInfo=function() return {isLocked=false,isBound=true,hyperlink=bag} end}
C_Item.EquipItemByName=function(link,slot)
    assert(link==bag and slot==5,"exact item and slot")
    worn,bag=bag,worn; equipCalls=equipCalls+1
end
AutoGear.EachBagSlot=function(fn) if bag then fn(0,1,bag) end end
AutoGear.BagItemLink=function(bagID,slot) if bagID==0 and slot==1 then return bag end end
assert(loadfile("Equip.lua"))("AutoGear",ns)
AutoGearDB={specKey="MAGE_FIRE",autoEquip=true,verbose=false}
ns.PreviewBags(); check(equipCalls==0 and ns.BagRecommendation.link==b,"preview never equips")
AutoGearDB.equipMode="recommend"
ns.OnBagsChanged("BAG_UPDATE_DELAYED"); drain()
check(equipCalls==0 and ns.BagRecommendation.link==b,"event in recommend mode")
AutoGearDB.equipMode=nil; AutoGearDB.autoEquip=false
ns.OnBagsChanged("BAG_UPDATE_DELAYED"); drain()
check(equipCalls==0,"event with automation off")
AutoGearDB.autoEquip=true; combat=true
ns.OnBagsChanged("BAG_UPDATE_DELAYED"); drain()
check(equipCalls==0 and ns.BagStatus=="Paused in combat","event in combat")
combat=false; AutoGearDB.lockedSlots={[5]=true}
ns.OnBagsChanged("PLAYER_REGEN_ENABLED"); drain()
check(equipCalls==0,"event with locked slot")
AutoGearDB.lockedSlots=nil; raw[b]={INTELLECT=20,UNKNOWN_FUTURE_STAT=1}
ns.OnBagsChanged("BAG_UPDATE_DELAYED"); drain()
check(equipCalls==0,"event with unsupported stat")
raw[b]={INTELLECT=20}
ns.OnBagsChanged("BAG_UPDATE_DELAYED"); drain()
check(equipCalls==1 and worn==b and bag==a,"automatic mode equips and verifies upgrade exactly once")
-- Quest choice -> confirmed turn-in -> actual bag acquisition -> equip.
local c="|Hitem:1:0:0:0:0:0:3|h[Test]|h"
raw[c]={INTELLECT=30}
local choices,visible,clock,claims,chosen,deliver={b,c},true,0,0,nil,true
function GetTime() return clock end
C_Timer.After=function(delay,fn)
    timers[#timers+1]=function() clock=clock+delay; fn() end
end
QuestFrameRewardPanel={IsVisible=function() return visible end}
function GetNumQuestChoices() return 2 end
function GetQuestItemLink(_,index) return choices[index] end
function GetQuestID() return 123 end
function GetQuestMoneyToGet() return 0 end
function GetQuestReward(index)
    claims=claims+1; chosen=index
    if deliver then
        bag=choices[index]; visible=false
        ns.OnQuestTurnedIn(123)
    end
end
assert(loadfile("Quest.lua"))("AutoGear",ns)
worn,bag=a,nil
AutoGearDB.autoQuest=true; AutoGearDB.questMode="recommend"
ns.OnQuestComplete(); drain()
check(claims==0 and ns.QuestRecommendation.link==c,"quest recommendation selects highest gain without claiming")
AutoGearDB.questMode=nil; AutoGearDB.autoQuest=false
ns.OnQuestComplete(); drain()
check(claims==0,"quest mode off never claims")
AutoGearDB.autoQuest=true; combat=true
ns.OnQuestComplete(); drain()
check(claims==0 and ns.QuestStatus=="Paused in combat","quest never claims in combat")
combat=false; visible=false
ns.OnQuestComplete(true); drain()
check(claims==0,"closed reward panel never claims")
visible=true; choices[2]=nil
ns.OnQuestComplete(); drain()
check(claims==0 and ns.QuestStatus:find("incomplete",1,true),"missing choice never claims a lesser item")
ns.ResetQuestInteraction(); choices[2]=c; raw[c]={INTELLECT=30,UNKNOWN_FUTURE_STAT=1}
ns.OnQuestComplete(); drain()
check(claims==0 and ns.QuestRecommendation.link==b and ns.QuestStatus:find("incomplete",1,true),"unmodeled eligible choice blocks irreversible claim")
ns.ResetQuestInteraction(); raw[c]={INTELLECT=30}
local oldAvailable,oldScore,oldLabel=ns.Pawn.IsAvailable,ns.Pawn.Score,ns.Pawn.ScaleLabel
ns.Pawn.IsAvailable=function() return true end
ns.Pawn.Score=function(link) return link==c and 30 or link==b and 20 or 10 end
ns.Pawn.ScaleLabel=function() return "Test" end
AutoGearDB.scalePinned=true; AutoGearDB.scaleName="Test"
ns.OnQuestComplete(); drain()
check(claims==0 and ns.QuestRecommendation.link==c,"pinned Pawn quest comparison is manual")
ns.Pawn.IsAvailable,ns.Pawn.Score,ns.Pawn.ScaleLabel=oldAvailable,oldScore,oldLabel
AutoGearDB.scalePinned=false; ns.ResetQuestInteraction()
deliver=false
ns.OnQuestComplete(); drain()
check(claims==1 and ns.QuestStatus:find("unconfirmed",1,true),"unconfirmed claim is never repeated")
ns.ResetQuestInteraction(); claims=0; deliver=true
ns.OnQuestComplete(true); drain()
check(claims==1 and chosen==2,"claims highest ranked eligible quest item once")
check(worn==c and equipCalls==2,"turn-in triggers verified equipping of the actual reward")
-- Claim and equip modes remain independent.
ns.ResetQuestInteraction(); visible=true; worn,bag=a,nil; AutoGearDB.autoEquip=false
ns.OnQuestComplete(); drain()
check(claims==2 and chosen==2 and worn==a and bag==c and equipCalls==2,"quest claim honors independent bag equip mode")
-- Safety regressions: payment, unknown eligibility, secret values, wrong-class spec.
ns.ResetQuestInteraction(); visible=true; worn,bag=a,nil; AutoGearDB.autoQuest=true
local previous=claims
GetQuestMoneyToGet=function() return 5 end
ns.OnQuestComplete(); drain()
check(claims==previous and ns.QuestStatus:find("payment",1,true),"paid quest remains manual")
GetQuestMoneyToGet=function() return 0 end
local oldSpec=AutoGearDB.specKey; AutoGearDB.specKey="WARRIOR_ARMS"
check(not AutoGear.CanAutomaticallyAct("quest",modeled),"cross-class automation blocked")
AutoGearDB.specKey=oldSpec; modeled.gain=5; modeled.eligibility="unknown"
check(not AutoGear.CanAutomaticallyAct("quest",modeled),"unknown eligibility blocked")
modeled.eligibility="confirmed"
local secret={}; issecretvalue=function(v) return v==secret end
check(AutoGear.SafeCall(function() return secret end)==nil,"secret result rejected")
issecretvalue=nil
local oldReady=PawnIsReady; PawnIsReady=function() error("unready") end
check(not ns.Pawn.IsAvailable(),"throwing Pawn readiness is safe"); PawnIsReady=oldReady
-- Unknown bag state cannot authorize automation; bound BoE is eligible.
local oldInfo=C_Item.GetItemInfo
C_Item.GetItemInfo=function(link) return "Item","link",2,10,1,"Armor","Type",1,loc,1,1,itemClass,1,2,0,set end
worn,bag=a,b; AutoGearDB.autoEquip=true
local action=ns.CompareGear(b,AutoGear.NewScorer(),true,0,1)
check(action and action.eligibility=="confirmed","already-bound BoE remains eligible")
C_Container.GetContainerItemInfo=function() return {isLocked=true,isBound=true,hyperlink=bag} end
check(ns.CompareGear(b,AutoGear.NewScorer(),true,0,1)==nil,"locked bag item rejected")
C_Item.GetItemInfo=oldInfo
-- Cross-consumer arithmetic on identical exact links and equivalent profiles.
-- Needs a sibling ForeverAuction checkout; skipped where it is not present (for example CI).
local faPath="../ForeverAuction/ForeverAuction/Scoring.lua"
local faFile=io.open(faPath,"rb")
if faFile then
    faFile:close()
local fa={}
assert(loadfile(faPath))("ForeverAuction",fa)
local S=fa.Scoring
loc,itemClass="INVTYPE_CHEST",4
local hit={weights={INTELLECT=1,HIT_RATING=2},channel="SPELL"}
raw[a]={INTELLECT=10,HIT_MELEE_RATING=8,HIT_SPELL_RATING=3}
check(lib.ScoreLiveItem(a,"CHEST",hit)==16 and S.ScoreItem(lib,a,"CHEST",hit.weights,false,loc,hit.channel)==16,"shared caster split rating")
raw[a]={HIT_MELEE_RATING=8}
check(lib.ScoreLiveItem(a,"CHEST",hit)==nil and S.ScoreItem(lib,a,"CHEST",hit.weights,false,loc,hit.channel)==nil,"irrelevant split is not modeled value")
raw[a]={INTELLECT=10,ITEM_MOD_INTELLECT_SHORT=11}
check(lib.ScoreLiveItem(a,"CHEST",hit)==nil and S.ScoreItem(lib,a,"CHEST",hit.weights,false,loc,hit.channel)==nil,"conflicting same-stat aliases rejected in both consumers")
raw[a]={INTELLECT=10,ITEM_MOD_INTELLECT_SHORT=10,HIT_RATING=5,HIT_SPELL_RATING=5}
check(lib.ScoreLiveItem(a,"CHEST",hit)==20 and S.ScoreItem(lib,a,"CHEST",hit.weights,false,loc,hit.channel)==20,"equivalent aliases counted once")
check(lib.ScoreLiveItem(a,"CHEST",hit,{HIT_RATING=2})==14,"validated cap budget arithmetic")
check(lib.ScoreLiveItem(a,"CHEST",hit,{HIT_RATING=math.huge})==nil,"nonfinite cap budget")
check(lib.ScoreLiveItem(a,"CHEST",hit,{HIT_RATING=-1})==nil,"negative cap budget")
local spellFn=C_Item.GetItemSpell; C_Item.GetItemSpell=nil
check(lib.ScoreLiveItem(a,"CHEST",hit)==nil,"unavailable effect API cannot authorize modeled action")
C_Item.GetItemSpell=spellFn
local infoFn=C_Item.GetItemInfo; C_Item.GetItemInfo=function() end
check(lib.ScoreLiveItem(a,"CHEST",hit)==nil,"uncached item info cannot authorize modeled action")
C_Item.GetItemInfo=infoFn
loc,itemClass="INVTYPE_WEAPON",2
raw[a]={STRENGTH=5,DAMAGE_PER_SECOND=10}
local weaponProfile={weights={STRENGTH=1,WEAPON_DPS=4,OFFHAND_DPS=3},channel="MELEE"}
check(lib.ScoreLiveItem(a,"OFFHAND",weaponProfile)==35 and S.ScoreItem(lib,a,"OFFHAND",weaponProfile.weights,true,loc,"MELEE")==35,"explicit offhand weight is shared")
check(lib.ScoreLiveItem(a,"MAINHAND",weaponProfile)==45 and S.ScoreItem(lib,a,"MAINHAND",weaponProfile.weights,false,loc,"MELEE")==45,"mainhand weight is shared")
raw[a]={INTELLECT=10}
check(lib.ScoreLiveItem(a,"MAINHAND",hit)==10,"unweighted weapon DPS need not block stat-only caster weapon")
local bear=S.GetAdjustedInfo(lib,11,"feral","40-49",nil,"TANK")
local canonical=lib.GetProfile("DRUID","FERAL_BEAR",40)
for key,value in pairs(canonical.weights) do check(bear.weights[key]==value,"canonical bear weight "..key) end
for key,value in pairs(bear.weights) do check(value==(canonical.weights[key] or 0),"no legacy Cat weight leakage "..key) end
else
    print("ForeverAuction sibling checkout not present: skipped cross-consumer checks (checks before skip: "..checks..")")
end
local count=0
for _, classID in ipairs({1,2,3,4,5,7,8,9,11}) do
    for specKey in pairs(lib.GetSpecs(classID)) do
        for _, bracket in ipairs(lib.BRACKETS) do
            local weights=lib.GetWeights(classID,specKey,bracket.key)
            for slot, entries in pairs(lib.GetCandidates(classID,specKey,bracket.key) or {}) do
                for _,entry in ipairs(entries) do
                    assert(math.abs(entry.score-lib.ScoreRecord(entry,weights,slot))<0.00500001,
                        "Offline/live record score mismatch: "..entry.id)
                    count=count+1
                end
            end
        end
    end
end
print("Shared scoring checks passed: "..checks.."; generated record parity: "..count)

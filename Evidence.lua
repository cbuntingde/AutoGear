-- Opt-in evidence capture for the accuracy audit. No background scans.
local _, NS = ...
local AG = AutoGear
local MAX_ITEMS, MAX_SNAPSHOTS, MAX_RECORD = 120, 8, 262144
local PREFIX = "AGE1:"
local function restricted(v) return type(issecretvalue)=="function" and issecretvalue(v) end
local function stringOK(v,max) return not restricted(v) and type(v)=="string" and #v<=max end
local function integer(v,min,max) return not restricted(v) and type(v)=="number" and v%1==0 and v>=min and v<=max end
local function safe(fn,...)
    if type(fn)~="function" then return nil end
    local ok,v=pcall(fn,...)
    if ok and not restricted(v) then return v end
end
local function records()
    local result={}
    local db=AutoGearEvidenceDB
    if not stringOK(db,MAX_RECORD*MAX_SNAPSHOTS+32) or db:sub(1,#PREFIX)~=PREFIX then return result end
    for record in db:sub(#PREFIX+1):gmatch("[^.]+") do
        if #record<=MAX_RECORD and record:match("^[A-Za-z0-9+/=]+$") and #result<MAX_SNAPSHOTS then result[#result+1]=record end
    end
    return result
end
local function store(payload)
    local enc=C_EncodingUtil
    if type(enc)~="table" then return false,"Client encoding API unavailable" end
    local json=safe(enc.SerializeJSON,payload)
    if not stringOK(json,MAX_RECORD) or json=="" then return false,"Evidence JSON unavailable or too large" end
    local encoded=safe(enc.EncodeBase64,json)
    if not stringOK(encoded,MAX_RECORD) or not encoded:match("^[A-Za-z0-9+/=]+$") then return false,"Evidence encoding unavailable or too large" end
    local saved=records()
    if #saved>=MAX_SNAPSHOTS then table.remove(saved,1) end
    saved[#saved+1]=encoded
    AutoGearEvidenceDB=PREFIX..table.concat(saved,".")
    return true,#saved
end
local function buildSnapshot(mode, explicitLink)
    local lib=LibForeverGear
    if not lib or type(lib.CaptureItemEvidence)~="function" or type(lib.CaptureRatingEvidence)~="function" then return nil,"LibForeverGear evidence API unavailable" end
    if type(InCombatLockdown)~="function" or safe(InCombatLockdown)~=false then return nil,"Capture requires an unrestricted out-of-combat state" end
    local ok, version, build, _, interface=pcall(GetBuildInfo)
    if not ok or not stringOK(version,32) or not stringOK(build,16) or not build:match("^%d+$") or not integer(interface,16001,16001) then return nil,"Unsupported client build" end
    local playerOK, _, class=pcall(UnitClass,"player")
    local level=safe(UnitLevel,"player")
    if not playerOK or not stringOK(class,32) or not integer(level,1,60) then return nil,"Character context unavailable" end
    local spec=AG.GetSpec()
    local payload={ schema=1, source="wow-client-observation", build=tonumber(build), version=version, interface=interface,
        capturedAt=safe(GetServerTime), locale=safe(GetLocale), libraryVersion=lib.VERSION, mode=mode, class=class, level=level,
        spec=spec and spec.key or nil, armorTier=safe(AG.BestArmorSubclass), items={}, ratings=lib.CaptureRatingEvidence(), skipped={} }
    local attempted=0
    local function skip(reason) payload.skipped[reason]=(payload.skipped[reason] or 0)+1 end
    local function observe(link, origin, slot, bag)
        if not stringOK(link,2048) then return end
        if attempted>=MAX_ITEMS then skip("capture_limit"); return end
        attempted=attempted+1
        local success,row,reason=pcall(lib.CaptureItemEvidence,link)
        if not success then skip("capture_error"); return end
        if not row then skip(reason or "unknown"); return end
        row.origin=origin; row.slot=slot; row.bag=bag
        payload.items[#payload.items+1]=row
    end
    if mode=="item" then observe(explicitLink,"linked")
    else
        -- Standard equipment slots including offhand/ranged; exclude tabard/shirt.
        for slot=1,18 do if slot~=4 then observe(safe(GetInventoryItemLink,"player",slot),"equipped",slot) end end
        local bags=C_Container
        if bags then
            for bag=0,4 do
                local count=safe(bags.GetContainerNumSlots,bag)
                if integer(count,0,100) then
                    for slot=1,count do
                        if attempted>=MAX_ITEMS then skip("capture_limit"); break end
                        observe(safe(bags.GetContainerItemLink,bag,slot),"bag",slot,bag)
                    end
                else skip("bag_unavailable") end
            end
        else skip("bag_api_unavailable") end
    end
    payload.attempted=attempted
    if mode=="item" and #payload.items==0 then return nil,"Item unavailable or not cached; open its tooltip and retry" end
    if #payload.items==0 and #payload.ratings==0 then return nil,"No evidence available" end
    return payload
end
function NS.EvidenceCommand(rest)
    local sub,arg=(rest or ""):match("^(%S+)%s*(.-)$")
    sub=(sub or "status"):lower()
    if sub=="status" then AG.Reply("Evidence: "..#records().."/"..MAX_SNAPSHOTS.." local captures. /ag evidence capture | item <link> | clear")
    elseif sub=="clear" then AutoGearEvidenceDB=nil; AG.Reply("Local evidence cleared. Save with /reload.")
    elseif sub=="capture" or sub=="item" then
        if sub=="item" and (not arg or arg=="") then AG.Reply("Usage: /ag evidence item <shift-click item link>"); return end
        local payload,err=buildSnapshot(sub,arg)
        if not payload then AG.Reply(err); return end
        local success,count=store(payload)
        if not success then AG.Reply(count); return end
        AG.Reply("Evidence captured: "..#payload.items.." gear observations, "..#payload.ratings.." rating categories ("..count.." saved captures). /reload to flush to disk. No gear changed.")
    else AG.Reply("/ag evidence capture | item <link> | status | clear") end
end

-- Quest recommendations use the same gear rules as bag scans.
local _, NS = ...
local interaction, lastClaim, openingToken
local LOAD_TIMEOUT, CLAIM_TIMEOUT = 8, 4
local AG = AutoGear

function NS.QuestRewardOpen()
    local panel = QuestFrameRewardPanel
    local n=AG.SafeCall(GetNumQuestChoices)
    return panel and panel:IsVisible() and type(n)=="number" and n>0
end

local function QuestKey()
    local id = AG.SafeCall(GetQuestID)
    if type(id) == "number" and id > 0 then return id end
    return nil -- never key an irreversible claim by a localized or empty title
end

local function ScoreChoices()
    local compare, fallback = AutoGear.NewScorer()
    local n = AG.SafeCall(GetNumQuestChoices) or 0
    local function Scan()
        local best, choices, pending, uncertain = nil, {}, false, false
        for index = 1, n do
            local link = AG.SafeCall(GetQuestItemLink,"choice", index)
            if not link and GetQuestItemInfo then
                local id = select(6, AG.SafeCall(GetQuestItemInfo,"choice", index))
                -- Prime the cache, but wait for the exact reward link. A base
                -- item ID can omit variant stats.
                if type(id) == "number" and id > 0 then AutoGear.GetItemInfo(id) end
            end
            local action, reason, _, unresolved = NS.CompareGear(link, compare, false)
            if action then
                action.index = index
                if not best or action.gain > best.gain then best = action end
                if action.eligibility~="confirmed" then uncertain=true end
            end
            if reason == "pending" or reason == "Item stats unavailable" or reason == "Item type unavailable" then
                pending = true
            elseif unresolved then
                uncertain = true
            end
            choices[index] = { action = action, reason = reason, link = link }
        end
        return best, choices, pending, uncertain
    end
    local best, choices, pending, uncertain = Scan()
    if fallback() then return Scan() end
    return best, choices, pending, uncertain
end

local function Publish(action, status)
    local changed = NS.QuestStatus ~= status
    NS.QuestRecommendation, NS.QuestStatus = action, status
    if changed then AutoGear.Log("Quest: " .. status .. (action and (" - " .. action.link) or "")) end
    if NS.UI then NS.UI.Refresh() end
end

function NS.ResetQuestInteraction()
    interaction = nil
    openingToken=nil
    NS.QuestRecommendation, NS.QuestStatus = nil, nil
    if NS.UI then NS.UI.Refresh() end
end

local function Schedule(state, delay)
    if not (C_Timer and C_Timer.After) then return end
    local token = {}
    state.timer = token
    C_Timer.After(delay, function()
        if interaction ~= state or state.timer ~= token then return end
        state.timer = false
        if NS.QuestRewardOpen() and QuestKey() == state.key then NS.OnQuestComplete()
        else NS.ResetQuestInteraction() end
    end)
end

function NS.OnQuestComplete(fromEvent)
    if AG.InCombat() then Publish(nil,"Paused in combat"); return end
    if not NS.QuestRewardOpen() then
        NS.ResetQuestInteraction()
        if fromEvent and C_Timer and C_Timer.After then
            local key=QuestKey()
            local token={}; openingToken=token
            if key then
                local delays={0,0.15,0.4,0.8}
                local function probe(i)
                    if openingToken~=token or QuestKey()~=key or AG.InCombat() then return end
                    if NS.QuestRewardOpen() then openingToken=nil; NS.OnQuestComplete()
                    elseif delays[i+1] then C_Timer.After(delays[i+1],function() probe(i+1) end) end
                end
                C_Timer.After(delays[1],function() probe(1) end)
            end
        end
        return
    end
    local mode = AutoGear.GetMode("quest")
    if mode == "off" then Publish(nil, "Quest automation off") return end
    local key = QuestKey()
    if lastClaim and lastClaim.key==key and GetTime()-lastClaim.time<CLAIM_TIMEOUT and not interaction then
        Publish(nil,"Previous reward claim awaiting confirmation. Choose manually if needed."); return
    end
    if not interaction or interaction.key ~= key then
        interaction = { key = key, started = GetTime() }
    end
    local state = interaction
    if AG.InCombat() then Publish(nil, "Paused in combat") return end
    if state.stopped then return end
    if state.claimed then
        if GetTime() >= state.claimed + CLAIM_TIMEOUT then
            state.stopped=true
            Publish(nil,"Reward claim unconfirmed. Choose it manually.")
        end
        return
    end
    local best, _, pending, uncertain = ScoreChoices()
    state.waiting = pending
    if pending then
        local timeLeft = LOAD_TIMEOUT - (GetTime() - state.started)
        if timeLeft <= 0 then
            state.stopped = true
            Publish(nil, "Item data incomplete. Choose the reward manually.")
        else
            Publish(nil, "Waiting for reward item data")
            if not state.timer then Schedule(state, timeLeft) end
        end
        return
    end
    if uncertain then
        Publish(best, "Eligible reward comparison incomplete. Choose manually.")
        return
    end
    if not best then Publish(nil, "No eligible reward upgrade. Choose a reward manually.") return end
    if mode == "recommend" or not AutoGear.CanAutomaticallyAct("quest", best) then
        if state.recommended ~= best.link then
            state.recommended = best.link
            AutoGear.Say("Recommended reward: " .. best.link)
        end
        Publish(best, mode == "automatic" and "Recommended reward (claim manually)" or "Recommended reward")
        return
    end
    local moneyOK,money=false,nil
    if type(GetQuestMoneyToGet)=="function" then moneyOK,money=pcall(GetQuestMoneyToGet) end
    -- Match Blizzard's handler: a successful nil or nonpositive amount is
    -- no payment; an inaccessible value or failed API call is unknown.
    if not moneyOK or not AG.Accessible(money) or (money~=nil and (type(money)~="number" or money~=money or money>0 or math.abs(money)==math.huge)) then
        Publish(best,"Quest payment/confirmation not verified. Claim manually."); return
    end
    if not key or type(GetQuestReward)~="function" or not (C_Timer and C_Timer.After) then
        Publish(best,"Automatic reward claim unavailable"); return
    end
    if AG.SafeCall(GetQuestItemLink,"choice",best.index)~=best.link then
        Publish(nil,"Reward choices changed. Choose manually."); return
    end
    local baseline=0
    AG.EachBagSlot(function(_,_,link) if link==best.link then baseline=baseline+1 end end)
    state.claimed=GetTime()
    lastClaim={key=key,link=best.link,time=GetTime(),baseline=baseline}
    Publish(best,"Claiming reward")
    local ok,err=pcall(GetQuestReward,best.index)
    if not ok then
        state.stopped=true; lastClaim=nil
        AG.Log("Quest reward error: "..tostring(err)); Publish(best,"Claim unavailable. Choose manually."); return
    end
    -- A successful Lua call is not confirmation; never repeat an irreversible claim.
    if interaction==state then Schedule(state,CLAIM_TIMEOUT) end
end

function NS.OnQuestTurnedIn(id)
    if lastClaim and lastClaim.key==id and GetTime()-lastClaim.time<=CLAIM_TIMEOUT+10 then
        AutoGear.Log("Quest: Turn-in confirmed - "..lastClaim.link)
        NS.ExpectedReward={link=lastClaim.link,baseline=lastClaim.baseline,expires=GetTime()+15}
    end
    lastClaim = nil
    NS.ResetQuestInteraction()
    -- The reward is delivered by the client. Evaluate the real bag item,
    -- not a quest link that may not yet exist in inventory. BAG_UPDATE_DELAYED
    -- also schedules a scan if delivery is later than this event.
    if NS.OnBagsChanged then NS.OnBagsChanged("QUEST_TURNED_IN") end
end

function NS.InvalidateQuest()
    if not NS.QuestRewardOpen() then return end
    if interaction and interaction.claimed then return end
    interaction=nil
    NS.OnQuestComplete()
end

function NS.OnQuestItemData()
    if interaction and interaction.waiting and not interaction.stopped and NS.QuestRewardOpen() then
        NS.OnQuestComplete()
    end
end

function NS.TestQuest()
    if AG.InCombat() then AG.Reply("Quest scoring paused in combat."); return end
    if not NS.QuestRewardOpen() then AutoGear.Reply("No quest reward choices open.") return end
    local best, choices, pending, uncertain = ScoreChoices()
    for index, entry in ipairs(choices) do
        local action = entry.action
        local reason = entry.reason == "pending" and "Waiting for item data" or entry.reason
        local outcome = action and string.format("%+.1f (%s)", action.gain, action.source) or reason
        AutoGear.Reply(string.format("[%d]%s %s - %s", index, not pending and not uncertain and action == best and best and " BEST" or "",
            entry.link or "Unknown reward", outcome))
    end
end

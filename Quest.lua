-- Quest recommendations use the same gear rules as bag scans.
local _, NS = ...
local interaction, lastClaim
local LOAD_TIMEOUT, RETRY_DELAY, MAX_TRIES = 3, 1.2, 3

function NS.QuestRewardOpen()
    local panel = QuestFrameRewardPanel
    return panel and panel:IsVisible() and GetNumQuestChoices and (GetNumQuestChoices() or 0) > 0
end

local function QuestKey()
    local id = GetQuestID and GetQuestID()
    if type(id) == "number" and id > 0 then return id end
    return GetTitleText and GetTitleText() or ""
end

local function ScoreChoices()
    local compare, fallback = AutoGear.NewScorer()
    local n = GetNumQuestChoices()
    local function Scan()
        local best, choices, pending = nil, {}, false
        for index = 1, n do
            local link = GetQuestItemLink("choice", index)
            if not link and GetQuestItemInfo then
                local id = select(6, GetQuestItemInfo("choice", index))
                -- Prime the cache, but wait for the exact reward link. A base
                -- item ID can omit variant stats.
                if type(id) == "number" and id > 0 then AutoGear.GetItemInfo(id) end
            end
            local action, reason = NS.CompareGear(link, compare, false)
            if action then
                action.index = index
                if not best or action.gain > best.gain then best = action end
            end
            if reason == "pending" then pending = true end
            choices[index] = { action = action, reason = reason, link = link }
        end
        return best, choices, pending
    end
    local best, choices, pending = Scan()
    if fallback() then return Scan() end
    return best, choices, pending
end

local function Publish(action, status)
    local changed = NS.QuestStatus ~= status
    NS.QuestRecommendation, NS.QuestStatus = action, status
    if changed then AutoGear.Log("Quest: " .. status .. (action and (" - " .. action.link) or "")) end
    if NS.UI then NS.UI.Refresh() end
end

function NS.ResetQuestInteraction()
    interaction = nil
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
    if not NS.QuestRewardOpen() then
        NS.ResetQuestInteraction()
        if fromEvent and C_Timer and C_Timer.After then
            local key = QuestKey()
            C_Timer.After(0, function()
                if QuestKey() == key and NS.QuestRewardOpen() then NS.OnQuestComplete() end
            end)
        end
        return
    end
    local mode = AutoGear.GetMode("quest")
    if mode == "off" then Publish(nil, "Quest automation off") return end
    local key = QuestKey()
    if not interaction or interaction.key ~= key then
        interaction = { key = key, started = GetTime(), tries = 0, nextTry = 0 }
    end
    local state = interaction
    if InCombatLockdown() then Publish(nil, "Paused in combat") return end
    if state.stopped then return end
    if state.tries > 0 and GetTime() < state.nextTry then return end
    if state.tries >= MAX_TRIES then
        state.stopped = true
        Publish(nil, "Reward unconfirmed after 3 attempts. Choose it manually.")
        return
    end
    local best, _, pending = ScoreChoices()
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
    if not best then Publish(nil, "No eligible reward upgrade. Choose a reward manually.") return end
    if mode == "recommend" then
        if state.recommended ~= best.link then
            state.recommended = best.link
            AutoGear.Say("Recommended reward: " .. best.link)
        end
        Publish(best, "Recommended reward")
        return
    end
    local claim = GetQuestReward or QuestChooseReward
    if not claim or not (C_Timer and C_Timer.After) then
        Publish(best, "Automatic reward claim unavailable")
        return
    end
    state.tries = state.tries + 1
    state.nextTry = GetTime() + RETRY_DELAY
    lastClaim = { key = key, link = best.link, time = GetTime() }
    Publish(best, "Claiming reward")
    local ok, err = pcall(claim, best.index)
    if not ok then AutoGear.Log("Quest reward error: " .. tostring(err)) end
    if interaction == state then Schedule(state, RETRY_DELAY) end
end

function NS.OnQuestTurnedIn(id)
    if lastClaim and lastClaim.key == id and GetTime() - lastClaim.time <= RETRY_DELAY then
        AutoGear.Log("Quest: Turn-in confirmed - " .. lastClaim.link)
    end
    lastClaim = nil
    NS.ResetQuestInteraction()
end

function NS.OnQuestItemData()
    if interaction and interaction.waiting and not interaction.stopped and NS.QuestRewardOpen() then
        NS.OnQuestComplete()
    end
end

function NS.TestQuest()
    if not NS.QuestRewardOpen() then AutoGear.Reply("No quest reward choices open.") return end
    local best, choices, pending = ScoreChoices()
    for index, entry in ipairs(choices) do
        local action = entry.action
        local reason = entry.reason == "pending" and "Waiting for item data" or entry.reason
        local outcome = action and string.format("%+.1f (%s)", action.gain, action.source) or reason
        AutoGear.Reply(string.format("[%d]%s %s - %s", index, not pending and action == best and best and " BEST" or "",
            entry.link or "Unknown reward", outcome))
    end
end

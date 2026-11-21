-- AutoGear Quest.lua: pick the best quest reward for the chosen spec.
local _, NS = ...

local function Now()
    return (GetTime and GetTime()) or 0
end

-- Score every usable reward choice. Unusable choices (wrong armor/weapon
-- proficiency, level requirement) are skipped. Returns (bestIndex, scores, n)
-- or (nil, nil, n, reason).
local function ScoreChoices()
    if not (GetNumQuestChoices and GetQuestItemLink) then return nil, nil, 0, "no quest API" end
    local n = GetNumQuestChoices()
    if not n or n < 1 then return nil, nil, 0, "no choices" end
    local best, bestScore, scores, unscored = nil, nil, {}, 0
    for i = 1, n do
        local link = GetQuestItemLink("choice", i)
        local usable = true
        if GetQuestItemInfo then
            local ok, _, _, _, _, isUsable, itemID = pcall(GetQuestItemInfo, "choice", i)
            if ok then
                if isUsable == false then usable = false end
                if not link and type(itemID) == "number" then link = "item:" .. itemID end
            end
        end
        if usable and link then
            local score, source = AutoGear.Score(link)
            scores[i] = { link = link, score = score, source = source }
            if score and score > 0 then
                if not bestScore or score > bestScore then best, bestScore = i, score end
            else
                unscored = unscored + 1
            end
        end
    end
    if not best then
        return nil, scores, n, (unscored > 0 and "unscored" or "unusable")
    end
    return best, scores, n
end

-- Same-dialog retries: if taking the reward keeps failing (bags full, lag),
-- the dialog stays open and every event would try again forever. After three
-- tries for the same quest we stop and say why. A new quest resets the count.
local lastTitle, lastTime, lastTries = nil, 0, 0
local gaveUpTitle = nil

-- True only while the turn-in reward panel is open. GetQuestReward works in
-- no other state, yet GetNumQuestChoices() keeps returning the last accepted
-- quest's choices after its frame closes — and also answers for the accept
-- dialog. Without this check every combat end tried to take a stale reward.
function NS.QuestRewardOpen()
    if not (GetNumQuestChoices and (GetNumQuestChoices() or 0) > 0) then return false end
    local panel = _G.QuestFrameRewardPanel
    if panel and panel.IsVisible then return panel:IsVisible() end
    local frame = _G.QuestFrame
    return (frame and frame.IsVisible and frame:IsVisible()) or false
end

local function DialogStillOpen(title)
    return NS.QuestRewardOpen() and ((GetTitleText and GetTitleText()) or "?") == title
end

local function ScheduleRetry(title)
    if not (C_Timer and C_Timer.After) then return end
    C_Timer.After(1.2, function()
        if not (AutoGearDB and AutoGearDB.autoQuest) then return end
        if InCombatLockdown() then return end
        if DialogStillOpen(title) then NS.OnQuestComplete() end
    end)
end

function NS.OnQuestComplete(fromEvent)
    if not (AutoGearDB and AutoGearDB.autoQuest) then return end
    if InCombatLockdown() then
        AutoGear.Say("In combat — leaving the quest choice to you.")
        return
    end
    if not NS.QuestRewardOpen() then
        -- QUEST_COMPLETE can arrive before QuestFrame's own handler has shown
        -- the reward panel; check once more after this frame.
        if fromEvent and C_Timer and C_Timer.After then
            C_Timer.After(0, function() NS.OnQuestComplete() end)
        end
        return
    end
    local title = (GetTitleText and GetTitleText()) or ""
    if title == "" then title = "?" end
    if gaveUpTitle == title then return end
    local best, scores, n, reason = ScoreChoices()
    if not best then
        AutoGear.Log("quest: no pick (" .. tostring(reason) .. ")")
        return -- single reward, all unusable, or nothing scorable
    end
    local entry = scores[best]
    local now = Now()
    if title == lastTitle and (now - lastTime) < 120 then
        lastTries = lastTries + 1
        if lastTries > 3 then
            gaveUpTitle = title
            AutoGear.Log("quest: giving up on '" .. title .. "' after 3 tries (bags full?)")
            AutoGear.Say("Still can't take the reward for '" .. title .. "' — bags full? I'll stop trying.")
            return
        end
    else
        lastTitle, lastTime, lastTries = title, now, 1
    end
    AutoGear.Log("quest: pick #" .. best .. "/" .. n .. " '" .. title .. "' score=" .. string.format("%.1f", entry.score or -1) .. " via " .. tostring(entry.source))
    AutoGear.Say("Best reward: " .. entry.link .. " (" .. string.format("%.1f", entry.score) .. " via " .. tostring(entry.source) .. ").")
    if GetQuestReward then
        local ok, err = pcall(GetQuestReward, best)
        if not ok then AutoGear.Log("quest: GetQuestReward error: " .. tostring(err)) end
    elseif QuestChooseReward then -- legacy fallback
        pcall(QuestChooseReward, best)
    end
    ScheduleRetry(title)
end

-- /ag test helper: print scores for the current quest's choices.
function NS.TestQuest()
    local best, scores, n, reason = ScoreChoices()
    if not best then
        AutoGear.Say("No scorable quest choices open. (" .. tostring(reason) .. ")")
    end
    for i = 1, n or 0 do
        local e = scores and scores[i]
        if e then
            AutoGear.Say(string.format("  [%d]%s %s (%.1f)", i, i == best and " BEST" or "", e.link, e.score or -1))
        else
            AutoGear.Say(string.format("  [%d] (unusable or unscored)", i))
        end
    end
end

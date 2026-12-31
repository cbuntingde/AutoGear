-- Standalone options window, shared by the slash command and addon buttons.
local _, NS = ...
local AG = AutoGear
NS.UI = {}
local panel, header, sourceLabel, pages, tabs
local refreshers = {}
local activePage, initialized, buildAttempt = 1, false, 0
local gold, muted = { 0.92, 0.78, 0.49 }, { 0.76, 0.71, 0.62 }

local function Label(parent, text, x, y, font, color, width)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    label:SetPoint("TOPLEFT", x, y)
    label:SetJustifyH("LEFT")
    if width then label:SetWidth(width) end
    if color then label:SetTextColor(unpack(color)) end
    label:SetText(text)
    return label
end

local function Divider(parent, x, y, width)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", x, y)
    line:SetSize(width, 1)
    line:SetColorTexture(0.65, 0.48, 0.24, 0.55)
end

local function Button(parent, text, x, y, width, handler)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetPoint("TOPLEFT", x, y)
    button:SetSize(width, 24)
    button:SetText(text)
    button:SetScript("OnClick", handler)
    return button
end

local function Dropdown(parent, name, x, y, width, selected, choices, apply)
    if not (UIDropDownMenu_Initialize and UIDropDownMenu_CreateInfo) then return end
    local frame = CreateFrame("Frame", "AutoGear" .. name .. (buildAttempt>1 and tostring(buildAttempt) or ""), parent, "UIDropDownMenuTemplate")
    frame:SetPoint("TOPLEFT", x - 16, y)
    UIDropDownMenu_SetWidth(frame, width)
    UIDropDownMenu_Initialize(frame, function(_, level)
        for _, choice in ipairs(choices(level or 1, UIDROPDOWNMENU_MENU_VALUE)) do
            local entry = UIDropDownMenu_CreateInfo()
            entry.text = choice.label
            entry.checked = selected() == choice.value
            if choice.submenu then
                entry.hasArrow, entry.notCheckable, entry.value = true, true, choice.value
            else
                entry.func = function()
                    apply(choice.value)
                    CloseDropDownMenus()
                end
            end
            UIDropDownMenu_AddButton(entry, level)
        end
    end)
    refreshers[#refreshers + 1] = function()
        local current = selected()
        for _, choice in ipairs(choices()) do
            if choice.value == current then UIDropDownMenu_SetText(frame, choice.label) return end
        end
        UIDropDownMenu_SetText(frame, current or "Choose a spec")
    end
end

local slots = {
    { 1, "Head" }, { 2, "Neck" }, { 3, "Shoulders" }, { 5, "Chest" },
    { 6, "Waist" }, { 7, "Legs" }, { 8, "Feet" }, { 9, "Wrists" }, { 10, "Hands" },
    { 11, "Ring 1" }, { 12, "Ring 2" }, { 13, "Trinket 1" }, { 14, "Trinket 2" },
    { 15, "Back" }, { 16, "Main hand" }, { 17, "Off hand" }, { 18, "Ranged / relic" },
}
local slotNames = {}
for _, slot in ipairs(slots) do slotNames[slot[1]] = slot[2] end

local function Checkbox(parent, text, x, y, get, set)
    local checkbox = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    checkbox:SetPoint("TOPLEFT", x, y)
    checkbox:SetSize(26, 26)
    local label = Label(checkbox, text, 28, -6)
    checkbox:SetHitRectInsets(0, -math.ceil(label:GetStringWidth() + 5), 0, 0)
    checkbox:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    refreshers[#refreshers + 1] = function() checkbox:SetChecked(get()) end
end

local function ScrollArea(parent, x, y, width, height, contentHeight)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", x, y)
    scroll:SetSize(width, height)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, contentHeight)
    scroll:SetScrollChild(content)
    return content, scroll
end

local function Tooltip(widget, link)
    widget:SetScript("OnEnter", function(self)
        if not link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(link)
        GameTooltip:Show()
    end)
    widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
    widget:SetScript("OnClick", link and function()
        if HandleModifiedItemClick then HandleModifiedItemClick(link) end
    end or nil)
    widget:SetScript("OnHide", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
end

local function ItemTile(parent, title, x, y)
    Label(parent, title, x, y, "GameFontNormalSmall", gold)
    local tile = CreateFrame("Button", nil, parent)
    tile:SetPoint("TOPLEFT", x, y - 17)
    tile:SetSize(214, 46)
    local border = tile:CreateTexture(nil, "ARTWORK")
    border:SetPoint("LEFT")
    border:SetSize(40, 40)
    local icon = tile:CreateTexture(nil, "OVERLAY")
    icon:SetPoint("CENTER", border)
    icon:SetSize(36, 36)
    local name = Label(tile, "", 48, -4, "GameFontHighlight", nil, 162)
    name:SetMaxLines(2)
    return function(link)
        local itemName, _, quality, _, _, _, _, _, _, texture
        if link then itemName, _, quality, _, _, _, _, _, _, texture = AG.GetItemInfo(link) end
        local colors = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        border:SetColorTexture(colors and colors.r or 0.42, colors and colors.g or 0.36, colors and colors.b or 0.24)
        if texture then
            icon:SetTexture(texture)
        elseif link then
            icon:SetTexture([[Interface\Icons\INV_Misc_QuestionMark]])
        else
            icon:SetTexture(nil)
        end
        name:SetText(itemName or (link and "Item data loading" or "Empty slot"))
        Tooltip(tile, link)
    end
end

local function BuildOverview(page)
    Button(page, "Scan Bags", 344, -1, 116, NS.PreviewBags)
    local status = Label(page, "", 0, -6, "GameFontNormal", gold, 333)
    status:SetMaxLines(2)
    local detail = Label(page, "", 0, -42, "GameFontHighlight", nil, 460)
    detail:SetMaxLines(2)
    Divider(page, 0, -79, 460)

    local items = CreateFrame("Frame", nil, page)
    items:SetAllPoints()
    local candidate = ItemTile(items, "RECOMMENDED", 0, -94)
    local worn = ItemTile(items, "CURRENTLY WORN", 238, -94)
    local comparison = Label(items, "", 0, -166, "GameFontHighlight", nil, 460)
    comparison:SetMaxLines(2)

    Divider(page, 0, -214, 460)
    Label(page, "Quest Rewards", 0, -232, "GameFontNormal", gold)
    local quest = CreateFrame("Button", nil, page)
    quest:SetPoint("TOPLEFT", 0, -254)
    quest:SetSize(460, 44)
    local questText = Label(quest, "", 0, 0, "GameFontHighlight", nil, 460)
    questText:SetMaxLines(2)
    local questDetail = Label(quest, "", 0, -35, "GameFontHighlightSmall", muted, 460)
    questDetail:SetMaxLines(2)
    refreshers[#refreshers + 1] = function()
        local action = NS.BagRecommendation
        status:SetText(NS.BagStatus or "Ready to scan")
        items:SetShown(action ~= nil)
        if action then
            candidate(action.link)
            worn(action.worn)
            detail:SetText(action.note .. " | " .. (slotNames[action.slot] or "Equipment"))
            comparison:SetText(string.format("%+.1f score gain  |  %s", action.gain, action.source or "Scoring unavailable"))
        else
            detail:SetText("Scan your bags to preview the best eligible upgrade.")
        end
        local reward = NS.QuestRecommendation
        local questStatus = NS.QuestStatus or "Open a quest turn-in to see a recommendation here."
        questText:SetText(reward and (questStatus .. "  " .. reward.link .. string.format(" (%+.1f)", reward.gain)) or questStatus)
        questDetail:SetText(reward and ((slotNames[reward.slot] or "Equipment") .. "  |  " .. (reward.source or "Score unavailable")) or "")
        Tooltip(quest, reward and reward.link)
    end
end

local modes = {
    { value = "off", label = "Off" },
    { value = "recommend", label = "Recommend" },
    { value = "automatic", label = "Automatic" },
}

local function BuildSettings(page)
    local content = ScrollArea(page, 0, 0, 442, 320, 624)
    Label(content, "Scoring", 0, 0, "GameFontNormal", gold)
    Divider(content, 0, -18, 437)
    Label(content, "Target spec", 0, -31)
    Label(content, "Comparison provider", 224, -31)
    Dropdown(content, "Spec", 0, -46, 174, function()
        return AutoGearDB and (AutoGearDB.specAuto and "auto" or AutoGearDB.specKey)
    end, function(level, group)
        local class = AG.PlayerClass()
        local choices = { }
        if not level or level==1 then choices[#choices+1]={value="auto",label="Follow active spec"} end
        local seen = {}
        for _, spec in ipairs(NS.SPECS) do
            if not level or (level == 1 and spec.class == class) or (level == 2 and spec.class == group) then
                choices[#choices + 1] = { value = spec.key, label = spec.className .. " " .. spec.name }
            end
        end
        if level == 1 then
            for _, spec in ipairs(NS.SPECS) do
                if spec.class ~= class and not seen[spec.class] then
                    seen[spec.class] = true
                    choices[#choices + 1] = { value = spec.class, label = spec.className, submenu = true }
                end
            end
        end
        return choices
    end, function(key)
        if key=="auto" then AG.FollowSpec()
        else AG.SetSpec(NS.SPEC_BY_KEY[key]) end
    end)
    Dropdown(content, "Scale", 224, -46, 174, function()
        return AutoGearDB and AutoGearDB.scalePinned and AutoGearDB.scaleName or ""
    end, function()
        local choices = { { value = "", label = "LibForeverGear" } }
        for _, name in ipairs(NS.Pawn.GetVisibleScales()) do
            choices[#choices + 1] = { value = name, label = NS.Pawn.ScaleLabel(name) }
        end
        return choices
    end, function(name)
        AutoGearDB.scalePinned = name ~= ""
        AG.SetSetting("scaleName", name ~= "" and name or NS.Pawn.SuggestScale(AG.GetSpec()))
    end)

    Label(content, "Automation", 0, -91, "GameFontNormal", gold)
    Divider(content, 0, -109, 437)
    Label(content, "Quest rewards", 0, -122)
    Label(content, "Bag upgrades", 224, -122)
    Dropdown(content, "QuestMode", 0, -137, 174, function() return AG.GetMode("quest") end,
        function() return modes end, function(mode) AG.SetMode("quest", mode) end)
    Dropdown(content, "EquipMode", 224, -137, 174, function() return AG.GetMode("equip") end,
        function() return modes end, function(mode) AG.SetMode("equip", mode) end)

    local function Setting(key, label, x, y)
        Checkbox(content, label, x, y, function() return AutoGearDB and AutoGearDB[key] end,
            function(value) AG.SetSetting(key, value) end)
    end
    Label(content, "Gear Rules", 0, -180, "GameFontNormal", gold)
    Divider(content, 0, -198, 437)
    Setting("lockWeapons", "Lock weapon setup", 0, -208)
    Setting("skipTools", "Skip profession tools", 224, -208)
    Setting("equipBinds", "Allow Bind-on-Equip items", 0, -239)
    Setting("toolHold", "Keep worn tools equipped", 224, -239)
    Label(content, "Equipping can bind an item to this character.", 28, -267, "GameFontHighlightSmall", muted)
    Label(content, "Armor policy", 0, -287)
    Dropdown(content, "ArmorPolicy", 0, -303, 174, AG.GetArmorPolicy, function()
        return { { value = "preferred", label = "Preferred tier" },
            { value = "usable", label = "Any usable tier" },
            { value = "force", label = "Force preferred tier" } }
    end, function(policy) AG.SetSetting("armorPolicy", policy) end)
    local armor = Label(content, "", 224, -310, "GameFontHighlightSmall", muted, 208)
    refreshers[#refreshers + 1] = function() armor:SetText("Trained tier: " .. AG.ArmorStatus()) end
    Label(content, "Protected slots", 0, -353, "GameFontNormal", gold)
    for i, entry in ipairs(slots) do
        local id, name = entry[1], entry[2]
        Checkbox(content, name, ((i - 1) % 3) * 146, -375 - math.floor((i - 1) / 3) * 26,
            function() return AutoGearDB and type(AutoGearDB.lockedSlots) == "table" and AutoGearDB.lockedSlots[id] end,
            function(value)
                local locks = type(AutoGearDB.lockedSlots) == "table" and AutoGearDB.lockedSlots or {}
                locks[id] = value or nil
                AG.SetSetting("lockedSlots", locks)
            end)
    end

    Label(content, "Display", 0, -546, "GameFontNormal", gold)
    Divider(content, 0, -564, 437)
    Setting("minimapShown", "Show minimap button", 0, -575)
    Setting("verbose", "Show chat messages", 224, -575)
    Label(content, "Settings are saved per character.", 0, -607, "GameFontHighlightSmall", muted)
end

local function BuildActivity(page)
    Label(page, "Recent gear decisions", 0, -4, "GameFontNormal", gold)
    local content, scroll = ScrollArea(page, 0, -28, 442, 226, 226)
    local rows = {}
    local details = Label(page, "", 0, -269, "GameFontHighlightSmall", muted, 460)
    details:SetMaxLines(3)
    local lastLog, lastEntry
    refreshers[#refreshers + 1] = function()
        local summary = NS.ScanSummary()
        details:SetText(summary ~= "" and ("Latest scan  |  " .. summary) or "Scan bags to see skipped items and other details.")
        local log = AutoGearDB and AutoGearDB.log
        if type(log)~="table" then log=nil end
        local newest = log and log[#log]
        if log == lastLog and newest == lastEntry and rows[1] then return end
        lastLog, lastEntry = log, newest
        local count = 0
        for i = log and #log or 0, 1, -1 do
            local entry = log[i]
            if type(entry) == "table" and type(entry.msg) == "string"
                and (entry.msg:match("^Bags:") or entry.msg:match("^Quest:")) then
                count = count + 1
                local row = rows[count]
                if not row then
                    row = CreateFrame("Button", nil, content)
                    row:SetPoint("TOPLEFT", 0, -(count - 1) * 38)
                    row:SetSize(432, 37)
                    row.time = Label(row, "", 0, -5, "GameFontHighlightSmall", muted, 62)
                    row.message = Label(row, "", 66, -4, "GameFontHighlightSmall", nil, 358)
                    row.message:SetMaxLines(2)
                    Divider(row, 0, -36, 432)
                    rows[count] = row
                end
                row.time:SetText(entry.t or "")
                row.message:SetText(entry.msg)
                Tooltip(row, entry.msg:match("(|c%x+|Hitem:.-|h.-|h|r)") or entry.msg:match("(item:%d+)"))
                row:Show()
            end
        end
        for i = count + 1, #rows do rows[i]:Hide() end
        if not content.empty then content.empty = Label(content, "No gear decisions recorded yet.", 0, -5) end
        content.empty:SetShown(count == 0)
        content:SetHeight(math.max(226, count * 38))
        scroll:UpdateScrollChildRect()
        if scroll:GetVerticalScroll() > scroll:GetVerticalScrollRange() then
            scroll:SetVerticalScroll(scroll:GetVerticalScrollRange())
        end
    end
end

function NS.UI.Refresh()
    if not initialized or not panel or not header or not panel:IsShown() then return end
    local spec = AG.GetSpec()
    header:SetText(spec and (spec.className .. "  /  " .. spec.name) or "Choose your target spec")
    local db = AutoGearDB
    sourceLabel:SetText(AG.ScoringSource() .. " / " .. AG.AutomationStatus())
    if AG.InCombat() then return end
    for _, refresh in ipairs(refreshers[activePage] or {}) do refresh() end
end

local function BuildPanel()
    if initialized then return end
    buildAttempt=buildAttempt+1
    local panelName="AutoGearOptions"..(buildAttempt>1 and tostring(buildAttempt) or "")
    panel = CreateFrame("Frame", panelName, UIParent, "BasicFrameTemplateWithInset")
    panel:SetSize(500, 462)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    panel.TitleText:SetText("AutoGear")
    panel:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, panelName) end
    local icon = panel:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 20, -35)
    icon:SetSize(44, 44)
    icon:SetTexture([[Interface\AddOns\AutoGear\Media\AutoGearIcon]])
    header = Label(panel, "", 76, -38, "GameFontNormalLarge", gold, 397)
    sourceLabel = Label(panel, "", 76, -61, "GameFontHighlightSmall", muted, 397)
    sourceLabel:SetMaxLines(1)
    Divider(panel, 20, -87, 460)
    Divider(panel, 20, -123, 460)

    pages, tabs = {}, {}
    local function ShowPage(index)
        activePage=index
        for i, page in ipairs(pages) do
            page:SetShown(i == index)
            tabs[i]:SetEnabled(i ~= index)
            tabs[i].indicator:SetShown(i == index)
        end
        NS.UI.Refresh()
    end
    local builders = { BuildOverview, BuildSettings, BuildActivity }
    for index, title in ipairs({ "Overview", "Settings", "Activity" }) do
        local target = index
        local tab = Button(panel, title, 20 + (index - 1) * 106, -93, 100, function() ShowPage(target) end)
        tab.indicator = tab:CreateTexture(nil, "OVERLAY")
        tab.indicator:SetPoint("BOTTOMLEFT", 8, 0)
        tab.indicator:SetPoint("BOTTOMRIGHT", -8, 0)
        tab.indicator:SetHeight(2)
        tab.indicator:SetColorTexture(unpack(gold))
        tabs[index] = tab
        local page = CreateFrame("Frame", nil, panel)
        page:SetPoint("TOPLEFT", 20, -136)
        page:SetSize(460, 320)
        pages[index] = page
        local all=refreshers
        refreshers={}
        builders[index](page)
        all[index]=refreshers
        refreshers=all
    end
    initialized=true
    ShowPage(1)
    panel:SetScript("OnShow", NS.UI.Refresh)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local canvas = CreateFrame("Frame")
        Label(canvas, "AutoGear", 20, -24, "GameFontNormalLarge", gold)
        Button(canvas, "Open AutoGear", 20, -54, 126, function() panel:Show() end)
        local category = Settings.RegisterCanvasLayoutCategory(canvas, "AutoGear")
        if category then Settings.RegisterAddOnCategory(category) end
    end
end

function NS.UI.Init()
    if initialized then return true end
    local ok,err=pcall(BuildPanel)
    if not ok then
        initialized=false
        if panel then panel:Hide(); panel:SetScript("OnShow",nil) end
        panel,header,sourceLabel,pages,tabs=nil,nil,nil,nil,nil
        refreshers={}
        AG.Log("Options initialization failed: "..tostring(err))
        return false
    end
    return true
end
function AG.ToggleOptions()
    if NS.UI.Init() and panel then panel:SetShown(not panel:IsShown()) end
end

function AutoGear_CompartmentClick()
    AG.ToggleOptions()
end

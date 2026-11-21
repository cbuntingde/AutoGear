-- AutoGear UI.lua: tiny options panel + addon compartment entry.
-- Everything is defensive: if a widget API is missing, the slash commands
-- (/ag ...) still expose every setting.
local _, NS = ...
NS.UI = {}

local panel = nil
local specDD = nil
local scaleDD = nil

-- Keep the two dropdown labels in sync when the spec/scale changes from a
-- slash command or when Pawn connects after us.
function NS.UI.Refresh()
    if not panel then return end
    local spec = AutoGear.GetSpec()
    if specDD and UIDropDownMenu_SetText then
        UIDropDownMenu_SetText(specDD, spec and (spec.className .. " " .. spec.name) or "Choose spec...")
    end
    if scaleDD and UIDropDownMenu_SetText then
        local name = AutoGearDB and AutoGearDB.scaleName
        local label = name and (NS.Pawn and NS.Pawn.ScaleLabel(name) or name)
        UIDropDownMenu_SetText(scaleDD, label or "Auto")
    end
end

local function ToggleButton(parent, y, label, get, set)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(280, 24)
    b:SetPoint("TOPLEFT", 20, y)
    local function refresh()
        b:SetText(label .. ": " .. (get() and "ON" or "OFF"))
    end
    b:SetScript("OnClick", function() set(not get()) refresh() end)
    refresh()
    return b
end

local function BuildSpecMenu(frame, level)
    level = level or 1
    if level == 1 then
        local lastClass = nil
        for _, s in ipairs(NS.SPECS) do
            if s.class ~= lastClass then
                lastClass = s.class
                local info = UIDropDownMenu_CreateInfo()
                info.text = s.className
                info.hasArrow = true
                info.notCheckable = true
                info.value = s.class
                UIDropDownMenu_AddButton(info, level)
            end
        end
    elseif level == 2 then
        for _, s in ipairs(NS.SPECS) do
            if s.class == UIDROPDOWNMENU_MENU_VALUE then
                local info = UIDropDownMenu_CreateInfo()
                info.text = s.name
                info.checked = AutoGearDB and AutoGearDB.specKey == s.key
                info.func = function()
                    AutoGear.SetSpec(s)
                    CloseDropDownMenus()
                    AutoGear.Say("Gearing for " .. s.className .. " " .. s.name .. ".")
                end
                UIDropDownMenu_AddButton(info, level)
            end
        end
    end
end

local function BuildScaleMenu(_, level)
    local info = UIDropDownMenu_CreateInfo()
    info.text = "Auto (follow spec)"
    info.checked = not (AutoGearDB and AutoGearDB.scalePinned)
    info.func = function()
        AutoGearDB.scalePinned = false
        AutoGearDB.scaleName = NS.Pawn.SuggestScale(AutoGear.GetSpec())
        NS.UI.Refresh()
        CloseDropDownMenus()
    end
    UIDropDownMenu_AddButton(info, level)
    for _, name in ipairs(NS.Pawn.GetVisibleScales()) do
        local entry = UIDropDownMenu_CreateInfo()
        entry.text = NS.Pawn.ScaleLabel(name)
        entry.checked = AutoGearDB and AutoGearDB.scaleName == name and AutoGearDB.scalePinned
        entry.func = function()
            AutoGearDB.scaleName = name
            AutoGearDB.scalePinned = true
            NS.UI.Refresh()
            CloseDropDownMenus()
            AutoGear.Say("Pinned Pawn scale: " .. NS.Pawn.ScaleLabel(name))
        end
        UIDropDownMenu_AddButton(entry, level)
    end
end

function NS.UI.Init()
    if panel then return end
    panel = CreateFrame("Frame", "AutoGearOptions", UIParent, "BasicFrameTemplateWithInset")
    panel:SetSize(330, 390)
    panel:SetPoint("CENTER")
    panel.TitleText:SetText("AutoGear " .. (AutoGear.version or ""))
    panel:Hide()
    table.insert(UISpecialFrames, "AutoGearOptions")
    -- Also list the panel under Interface > AddOns when the Settings API exists.
    if Settings and type(Settings.RegisterCanvasLayoutCategory) == "function"
        and type(Settings.RegisterAddOnCategory) == "function" then
        local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, "AutoGear")
        if ok and category then pcall(Settings.RegisterAddOnCategory, category) end
    end

    local hasDropdowns = type(UIDropDownMenu_CreateInfo) == "function"
        and type(UIDropDownMenu_Initialize) == "function"

    local y = -32
    local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", 20, y)
    hint:SetText("Target spec for quest rewards + auto-equip:")
    y = y - 26

    if hasDropdowns then
        specDD = CreateFrame("Frame", "AutoGearSpecDropDown", panel, "UIDropDownMenuTemplate")
        specDD:SetPoint("TOPLEFT", 0, y + 8)
        UIDropDownMenu_SetWidth(specDD, 220)
        UIDropDownMenu_SetText(specDD, (function()
            local s = AutoGear.GetSpec()
            return s and (s.className .. " " .. s.name) or "Choose spec..."
        end)())
        UIDropDownMenu_Initialize(specDD, BuildSpecMenu)
        y = y - 40
        scaleDD = CreateFrame("Frame", "AutoGearScaleDropDown", panel, "UIDropDownMenuTemplate")
        scaleDD:SetPoint("TOPLEFT", 0, y + 8)
        UIDropDownMenu_SetWidth(scaleDD, 220)
        UIDropDownMenu_SetText(scaleDD, (AutoGearDB and AutoGearDB.scaleName) or "Auto")
        UIDropDownMenu_Initialize(scaleDD, BuildScaleMenu)
        y = y - 44
    else
        local note = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        note:SetPoint("TOPLEFT", 20, y)
        note:SetText("Use /ag spec <class> <spec> and /ag scale <name>.")
        y = y - 24
    end

    local function dbGet(k) return function() return AutoGearDB and AutoGearDB[k] end end
    local function dbSet(k) return function(v) if AutoGearDB then AutoGearDB[k] = v end end end
    ToggleButton(panel, y, "Auto-pick quest rewards", dbGet("autoQuest"), dbSet("autoQuest")) y = y - 30
    ToggleButton(panel, y, "Auto-equip bag upgrades", dbGet("autoEquip"), dbSet("autoEquip")) y = y - 30
    ToggleButton(panel, y, "Lock weapon setup (1H+shield vs 2H)", dbGet("lockWeapons"), dbSet("lockWeapons")) y = y - 30
    ToggleButton(panel, y, "Skip skinning/fishing tools", dbGet("skipTools"), dbSet("skipTools")) y = y - 30
    ToggleButton(panel, y, "Auto-equip bind-on-equip", dbGet("equipBinds"), dbSet("equipBinds")) y = y - 30
    ToggleButton(panel, y, "Minimap button", dbGet("minimapShown"), function(v)
        dbSet("minimapShown")(v)
        if NS.Minimap then NS.Minimap.Refresh() end
    end) y = y - 30
    ToggleButton(panel, y, "Chat messages", dbGet("verbose"), dbSet("verbose"))
    local foot = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    foot:SetPoint("TOPLEFT", 20, y - 26)
    foot:SetWidth(290)
    foot:SetJustifyH("LEFT")
    foot:SetText("Settings are saved per character. A new character of the same class starts with these toggles.")
    NS.UI.Refresh()
end

function AutoGear.ToggleOptions()
    if NS.UI.Init then
        local ok = pcall(NS.UI.Init)
        if not ok then return end
    end
    if not panel then return end
    if panel:IsShown() then panel:Hide() else panel:Show() end
end

-- Addon compartment entry (see ## AddonCompartmentFunc in the TOC).
function AutoGear_CompartmentClick()
    AutoGear.ToggleOptions()
end

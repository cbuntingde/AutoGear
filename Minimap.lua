-- AutoGear Minimap.lua: Blizzard-style minimap button.
-- Ring, background and highlight are the same textures the game uses for its
-- own minimap buttons; the layout matches LibDBIcon, so it sits correctly on
-- round and square minimaps. Left-click opens the options, right-click runs
-- the test report. Left-drag moves it around the rim; the angle is saved.
local _, NS = ...
NS.Minimap = {}
local MM = NS.Minimap

local ICON = [[Interface\AddOns\AutoGear\Media\AutoGearIcon]]
local BORDER = [[Interface\Minimap\MiniMap-TrackingBorder]]
local BACKGROUND = [[Interface\Minimap\UI-Minimap-Background]]
local HIGHLIGHT = [[Interface\Minimap\UI-Minimap-ZoomButton-Highlight]]

-- Distance of the button center beyond the minimap radius (LibDBIcon uses 5).
local RADIUS = 5

local btn, icon

-- WoW's Lua has math.atan2; Lua 5.3+ renamed it to the two-argument math.atan.
local atan2 = math.atan2 or math.atan

local SHAPES = {
    ROUND = { true, true, true, true },
    SQUARE = { false, false, false, false },
    ["CORNER-TOPLEFT"] = { false, false, false, true },
    ["CORNER-TOPRIGHT"] = { false, false, true, false },
    ["CORNER-BOTTOMLEFT"] = { false, true, false, false },
    ["CORNER-BOTTOMRIGHT"] = { true, false, false, false },
    ["SIDE-LEFT"] = { false, true, false, true },
    ["SIDE-RIGHT"] = { true, false, true, false },
    ["SIDE-TOP"] = { false, false, true, true },
    ["SIDE-BOTTOM"] = { true, true, false, false },
    ["TRICORNER-TOPLEFT"] = { false, true, true, true },
    ["TRICORNER-TOPRIGHT"] = { true, false, true, true },
    ["TRICORNER-BOTTOMLEFT"] = { true, true, false, true },
    ["TRICORNER-BOTTOMRIGHT"] = { true, true, true, false },
}

local function Angle()
    local angle=AutoGearDB and AutoGearDB.minimapAngle
    return type(angle)=="number" and angle==angle and math.abs(angle)<math.huge and angle or 220
end

local function Place()
    if not (btn and Minimap) then return end
    local angle = math.rad(Angle())
    local x, y = math.cos(angle), math.sin(angle)
    local quadrant = 1
    if x < 0 then quadrant = quadrant + 1 end
    if y > 0 then quadrant = quadrant + 2 end
    local w = (Minimap:GetWidth() or 140) / 2 + RADIUS
    local h = (Minimap:GetHeight() or 140) / 2 + RADIUS
    local shape = (GetMinimapShape and GetMinimapShape()) or "ROUND"
    local corners = SHAPES[shape]
    if corners and corners[quadrant] then
        x, y = x * w, y * h
    else -- square minimap or cornered shape: follow the straight edge
        local dw = math.sqrt(2 * w * w) - 10
        local dh = math.sqrt(2 * h * h) - 10
        x = math.max(-w, math.min(x * dw, w))
        y = math.max(-h, math.min(y * dh, h))
    end
    btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- The icon zooms 5% when the button is not held down, like Blizzard's own
-- minimap buttons; the saved texture has a transparent margin for this.
local function UpdateIconCoord()
    if not icon then return end
    local dx, dy = 0, 0
    if not (btn and btn.isMouseDown) then dx, dy = 0.05, 0.05 end
    icon:SetTexCoord(dx, 1 - dx, dy, 1 - dy)
end

local function CursorAngle()
    if not Minimap then return nil end
    local mx, my = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    if not (mx and my and scale and scale ~= 0) then return nil end
    cx, cy = cx / scale, cy / scale
    return math.deg(atan2(cy - my, cx - mx)) % 360
end

-- Keep the tooltip on screen whichever side of the minimap the button sits on.
local function TooltipAnchor(frame)
    local x, y = frame:GetCenter()
    if not (x and y and UIParent) then return nil end
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local hhalf = (x > w * 2 / 3) and "RIGHT" or (x < w / 3) and "LEFT" or ""
    local vhalf = (y > h / 2) and "TOP" or "BOTTOM"
    return vhalf .. hhalf, frame, (vhalf == "TOP" and "BOTTOM" or "TOP") .. hhalf
end

local function ShowTooltip(self)
    local anchor, _, relative = TooltipAnchor(self)
    if anchor then
        GameTooltip:SetOwner(self, "ANCHOR_NONE")
        GameTooltip:SetPoint(anchor, self, relative)
    else
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    end
    GameTooltip:AddLine("AutoGear", 1, 0.82, 0)
    local spec = AutoGear.GetSpec()
    if spec then
        GameTooltip:AddLine(spec.className .. " " .. spec.name, 1, 1, 1)
    else
        GameTooltip:AddLine("No spec set", 1, 0.4, 0.4)
    end
    if AutoGearDB then
        GameTooltip:AddLine(AutoGear.ScoringSource(), 0.75, 0.75, 0.75)
        GameTooltip:AddLine(string.format("Quest rewards: %s   Bags: %s",
            AutoGear.GetMode("quest"), AutoGear.GetMode("equip")), 0.6, 0.8, 0.6)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Left-click: options", 0.7, 0.7, 0.7)
    GameTooltip:AddLine("Right-click: test current setup", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

local ready,buildAttempt=false,0
local function BuildButton()
    if ready or Minimap == nil then return end
    buildAttempt=buildAttempt+1
    btn = CreateFrame("Button", "AutoGearMinimapButton"..(buildAttempt>1 and tostring(buildAttempt) or ""), Minimap)
    btn:SetSize(31, 31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:RegisterForClicks("anyUp")
    btn:RegisterForDrag("LeftButton")

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", 0, 0)
    border:SetTexture(BORDER)

    local background = btn:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetPoint("TOPLEFT", 7, -5)
    background:SetTexture(BACKGROUND)

    icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", 7, -6)
    icon:SetTexture(ICON)
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)

    btn:SetHighlightTexture(HIGHLIGHT)
    local highlight = btn:GetHighlightTexture()
    if highlight then highlight:SetBlendMode("ADD") end

    btn:SetScript("OnEnter", ShowTooltip)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    btn:SetScript("OnMouseDown", function(self)
        self.isMouseDown = true
        UpdateIconCoord()
    end)
    btn:SetScript("OnMouseUp", function(self)
        self.isMouseDown = false
        UpdateIconCoord()
    end)
    btn:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            NS.Test()
        else
            AutoGear.ToggleOptions()
        end
    end)
    btn:SetScript("OnDragStart", function(self)
        self.isMouseDown = true
        self:LockHighlight()
        UpdateIconCoord()
        GameTooltip:Hide()
        self:SetScript("OnUpdate", function(self)
            local angle = CursorAngle()
            if angle and AutoGearDB then
                AutoGearDB.minimapAngle = angle
                Place()
            end
        end)
    end)
    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self.isMouseDown = false
        self:UnlockHighlight()
        UpdateIconCoord()
        local angle = CursorAngle()
        if angle and AutoGearDB then AutoGearDB.minimapAngle = angle end
        Place()
    end)
    btn:SetScript("OnHide",function(self)
        self:SetScript("OnUpdate",nil); self.isMouseDown=false; self:UnlockHighlight(); UpdateIconCoord()
    end)
    ready=true
    MM.Refresh()
end
function MM.Init()
    if ready then return true end
    local ok,err=pcall(BuildButton)
    if not ok then
        if btn then btn:Hide(); btn:SetScript("OnUpdate",nil) end
        btn,icon=nil,nil; ready=false
        AutoGear.Log("Minimap initialization failed: "..tostring(err))
    end
    return ready
end
function MM.Refresh()
    if not ready then
        MM.Init() -- Minimap may not have existed at ADDON_LOADED
        if not btn then return end
    end
    btn:SetShown(not (AutoGearDB and AutoGearDB.minimapShown == false))
    Place()
end

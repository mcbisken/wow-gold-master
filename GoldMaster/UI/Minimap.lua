-- Minimap button (drag to move around the minimap) and the addon compartment entry.
local _, ns = ...
local W = ns.W

local function tooltip(tip)
    tip:SetText("GoldMaster", 1, 0.82, 0.2)
    local _, total = ns.Ledger.Characters()
    tip:AddDoubleLine("Gold on all characters", ns.money(total), 1, 1, 1, 1, 1, 1)
    local net, rate = ns.Ledger.SessionRate()
    tip:AddDoubleLine("This session", ns.money(net) .. " (" .. ns.moneyShort(rate) .. "/h)", 1, 1, 1, 1, 1, 1)
    tip:AddDoubleLine("Today", ns.money(ns.Ledger.Totals(1).net), 1, 1, 1, 1, 1, 1)
    tip:AddDoubleLine("Last scan", ns.ago(ns.realm.lastScan), 1, 1, 1, 1, 1, 1)
    if ns.Farm.session then
        local s = ns.Farm.Summary()
        tip:AddDoubleLine("Farming", ns.money(s.gph) .. "/h", 0.3, 1, 0.3, 1, 1, 1)
    end
    tip:AddLine("Click: open. Right-click: start/stop farm session.", 0.6, 0.6, 0.6)
end

local function position(b)
    local angle = math.rad(ns.db.settings.minimap.angle or 200)
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * 105, math.sin(angle) * 105)
end

local function create()
    local b = CreateFrame("Button", "GoldMasterMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = b:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then ns.Farm.Toggle() else ns.UI.Toggle() end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        ns.safe(tooltip, GameTooltip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            ns.db.settings.minimap.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
            position(self)
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    position(b)
    return b
end

ns.listen("LOGIN", function()
    ns.minimapButton = create()
    ns.minimapButton:SetShown(not ns.db.settings.minimapHidden)
end)

ns.listen("SETTING", function(key, v)
    if key == "minimapHidden" and ns.minimapButton then ns.minimapButton:SetShown(not v) end
end)

function GoldMaster_OnCompartmentClick(_, button)
    if button == "RightButton" then ns.Farm.Toggle() else ns.UI.Toggle() end
end

function GoldMaster_OnCompartmentEnter(_, frame)
    GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
    ns.safe(tooltip, GameTooltip)
    GameTooltip:Show()
end

function GoldMaster_OnCompartmentLeave()
    GameTooltip:Hide()
end

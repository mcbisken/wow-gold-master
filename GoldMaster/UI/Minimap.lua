-- Minimap button (drag to move around the minimap) and the addon compartment entry. Click opens the
-- window, Shift+click the Prices tab, right-click starts or stops a farm session.
local _, ns = ...
local W = ns.W

local function tooltip(tip)
    tip:SetText("GoldMaster", 1, 0.82, 0.2)
    local _, total = ns.Ledger.Characters()
    tip:AddDoubleLine("Gold on all characters", ns.money(total), 1, 1, 1, 1, 1, 1)
    local net, rate = ns.Ledger.SessionRate()
    tip:AddDoubleLine("This session", ns.money(net) .. " (" .. ns.moneyShort(rate) .. "/h)", 1, 1, 1, 1, 1, 1)
    tip:AddDoubleLine("Today", ns.money(ns.Ledger.Totals(1).net), 1, 1, 1, 1, 1, 1)
    local _, items = ns.Inventory.RealmChars()
    if items > 0 then
        tip:AddDoubleLine("Items, bags + bank", ns.money(items), 1, 1, 1, 1, 1, 1)
    end
    local goal = ns.db.settings.goldGoal or 0
    if goal > 0 then
        tip:AddDoubleLine("Gold goal", ns.pct(math.min(1, total / goal)) .. " of " .. ns.moneyShort(goal), 1, 1, 1, 1, 1, 1)
    end
    tip:AddDoubleLine("Last scan", ns.ago(ns.realm.lastScan), 1, 1, 1, 1, 1, 1)
    if #ns.Deals.list > 0 then
        tip:AddDoubleLine("Deals from the last scan", #ns.Deals.list .. " (best " .. ns.moneyShort(ns.Deals.list[1].profit) .. ")", 1, 1, 1, 1, 1, 1)
    end
    if ns.Sniper.running then tip:AddLine("Sniping", 1, 0.82, 0.2) end
    if ns.Farm.session then
        local s = ns.Farm.Summary()
        tip:AddDoubleLine("Farming", ns.money(s.gph) .. "/h", 0.3, 1, 0.3, 1, 1, 1)
    end
    tip:AddLine(" ")
    tip:AddLine("Click: open.  Shift+click: Prices.", 0.6, 0.6, 0.6)
    tip:AddLine("Right-click: start/stop a farm session.  Drag: move.", 0.6, 0.6, 0.6)
end

-- On the minimap's edge: half its width plus a little (the default minimap is 140 wide).
local function position(b)
    local angle = math.rad(ns.db.settings.minimap.angle or 200)
    local w = Minimap:GetWidth()
    local radius = ((type(w) == "number" and w > 0) and w or 140) / 2 + 10
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function click(button)
    if button == "RightButton" then ns.Farm.Toggle()
    elseif IsShiftKeyDown() then ns.UI.Show("prices")
    else ns.UI.Toggle() end
end

local function create()
    local b = CreateFrame("Button", "GoldMasterMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(24, 24)
    bg:SetPoint("CENTER", 0, 1)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER", 0, 1)
    b.icon = icon
    b:SetScript("OnMouseDown", function() icon:SetPoint("CENTER", 1, 0) icon:SetSize(16, 16) end)
    b:SetScript("OnMouseUp", function() icon:SetPoint("CENTER", 0, 1) icon:SetSize(18, 18) end)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    b:SetScript("OnClick", function(_, button) click(button) end)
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
    click(button)
end

function GoldMaster_OnCompartmentEnter(_, frame)
    GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
    ns.safe(tooltip, GameTooltip)
    GameTooltip:Show()
end

function GoldMaster_OnCompartmentLeave()
    GameTooltip:Hide()
end

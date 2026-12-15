-- A small movable overlay while a farm session runs: time, gold, item value and gold per hour, against
-- what the guides quote for the farm. Shift-drag to move; right-click to stop the session.
local _, ns = ...
local W = ns.W
local HUD = {}
ns.FarmHUD = HUD

local frame

local function build()
    local f = CreateFrame("Button", "GoldMasterFarmHUD", UIParent, "BackdropTemplate")
    f:SetSize(240, 66)
    f:SetFrameStrata("MEDIUM")
    W.Skin(f, W.C.bg)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:RegisterForClicks("RightButtonUp")
    f:SetScript("OnDragStart", function(self) if IsShiftKeyDown() then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint()
        ns.db.settings.farmHudPos = { point, rel, x, y }
    end)
    f:SetScript("OnClick", function() ns.Farm.Stop() end)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("GoldMaster farm session", 1, 0.82, 0.2)
        GameTooltip:AddLine("Shift-drag to move. Right-click to stop the session.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local pos = ns.db.settings.farmHudPos
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("TOP", 0, -120) end
    f.line1 = W.Label(f, "", "small", W.C.gold)
    f.line1:SetPoint("TOPLEFT", 8, -7)
    f.line1:SetWidth(224)
    f.line2 = W.Label(f, "", "small", W.C.text)
    f.line2:SetPoint("TOPLEFT", f.line1, "BOTTOMLEFT", 0, -3)
    f.line2:SetWidth(224)
    f.line3 = W.Label(f, "", nil, W.C.text)
    f.line3:SetPoint("TOPLEFT", f.line2, "BOTTOMLEFT", 0, -3)
    f.line3:SetWidth(224)
    frame = f
    HUD.frame = f
    return f
end

function HUD.Update()
    local s = ns.Farm.Summary()
    if not s or not ns.db.settings.farmHud then
        if frame then frame:Hide() end
        return
    end
    local f = frame or build()
    local farm = s.farm and ns.Farm.Find(s.farm)
    local minutes = math.floor(s.duration / 60)
    f.line1:SetText(string.format("%s  -  %d:%02d", farm and farm.name or s.zone, math.floor(minutes / 60), minutes % 60))
    f.line2:SetText(string.format("Gold %s  +  items %s", ns.moneyShort(s.money), ns.moneyShort(s.itemValue)))
    local guide = farm and ns.Farm.GuideRange(farm)
    local vs = ""
    if guide and not guide.weekly then
        vs = string.format("  |cff9d9d9d(guides %d-%dg)|r", math.floor(guide.lo / 10000), math.floor(guide.hi / 10000))
    end
    f.line3:SetText("|cffffd700" .. ns.moneyShort(s.gph) .. " per hour|r" .. vs)
    f:Show()
end

ns.listen("FARM_STATE", function() HUD.Update() end)
ns.listen("FARM_UPDATE", function() HUD.Update() end)
ns.listen("SETTING", function(key) if key == "farmHud" then HUD.Update() end end)
ns.every(5, function() if ns.Farm.session then HUD.Update() end end)

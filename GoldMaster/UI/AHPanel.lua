-- A panel docked to the right of the auction house: scan, the next action (buy, post, cancel) as big
-- buttons, sniper on/off and the best deals, so the main window isn't needed while at the auction house.
local _, ns = ...
local W, UI = ns.W, ns.UI
local Panel = {}
ns.AHPanel = Panel

local WIDTH = 270

local function build()
    local p = CreateFrame("Frame", "GoldMasterAHPanel", UIParent, "BackdropTemplate")
    p:SetSize(WIDTH, 470)
    W.Skin(p, W.C.bg)
    p:SetFrameStrata("HIGH")
    local title = W.Label(p, "GoldMaster", "big", W.C.gold)
    title:SetPoint("TOPLEFT", 10, -8)
    local open = W.Button(p, "Window", 64, 20, function() ns.UI.Toggle() end)
    open:SetPoint("TOPRIGHT", -8, -8)

    p.scan = W.Button(p, "Scan", WIDTH - 20, 26, function() ns.Scanner.Start() end)
    p.scan:SetPoint("TOPLEFT", 10, -36)
    p.scanStatus = W.Label(p, "", "small", W.C.dim)
    p.scanStatus:SetPoint("TOPLEFT", p.scan, "BOTTOMLEFT", 0, -3)
    p.scanStatus:SetWidth(WIDTH - 20)

    local y = -90
    local bl = W.Label(p, "Buy (deals, snipes, shopping)", "small", W.C.gold)
    bl:SetPoint("TOPLEFT", 10, y)
    p.buy = UI.BuyButton(p, WIDTH - 20, 30)
    p.buy:SetPoint("TOPLEFT", 10, y - 14)
    p.best = W.Button(p, "Best deal", 80, 20, function() ns.Deals.BuyFirst() end)
    p.best:SetPoint("TOPLEFT", 10, y - 64)
    p.snipe = W.Button(p, "Start sniping", 100, 20, function() ns.Sniper.Toggle() end)
    p.snipe:SetPoint("LEFT", p.best, "RIGHT", 6, 0)
    p.shop = W.Button(p, "Shopping", 64, 20, function() ns.Crafting.StartShopping() end)
    p.shop:SetPoint("LEFT", p.snipe, "RIGHT", 6, 0)

    y = y - 96
    local pl = W.Label(p, "Sell", "small", W.C.gold)
    pl:SetPoint("TOPLEFT", 10, y)
    p.post = UI.PostButton(p, WIDTH - 20, 30)
    p.post:SetPoint("TOPLEFT", 10, y - 14)
    p.skip = W.Button(p, "Skip item", 80, 20, function() ns.Post.Skip() end)
    p.skip:SetPoint("TOPLEFT", 10, y - 64)
    p.rebuild = W.Button(p, "Find items", 80, 20, function() ns.Post.Build() ns.Post.Start() end)
    p.rebuild:SetPoint("LEFT", p.skip, "RIGHT", 6, 0)

    y = y - 96
    local cl = W.Label(p, "Cancel undercut auctions", "small", W.C.gold)
    cl:SetPoint("TOPLEFT", 10, y)
    p.cancel = UI.CancelButton(p, WIDTH - 20, 30)
    p.cancel:SetPoint("TOPLEFT", 10, y - 14)

    y = y - 70
    -- the list at the bottom: top deals, or items that might rise (price outlook)
    p.mode = "deals"
    p.modeBtn = W.Button(p, "Top deals (click: might rise)", WIDTH - 20, 18, function()
        p.mode = p.mode == "deals" and "outlook" or "deals"
        Panel.Refresh()
    end)
    p.modeBtn:SetPoint("TOPLEFT", 10, y + 4)
    p.deals = W.Table(p, WIDTH - 20, 120, {
        { title = "Item", width = 150, text = function(d) return UI.ItemText(d.id) end },
        { title = "Profit / why", width = 96, align = "RIGHT", text = function(d)
            if p.mode == "deals" then return ns.moneyShort(d.profit) end
            return d.gain and ns.pct(d.gain) or string.format("score %.1f", d.score)
        end },
    })
    p.deals:SetPoint("TOPLEFT", 10, y - 16)
    p.deals.onClick = function(d, button)
        if p.mode == "deals" then
            if button == "RightButton" then ns.Deals.Skip(d.id) else ns.Buy.Set(ns.Deals.Target(d)) end
        else
            if button == "RightButton" then ns.Outlook.Hide(d.id) else ns.Buy.Set(ns.Outlook.Target(d, 20)) end
        end
    end
    p.deals.onEnter = function(d, tip)
        if p.mode == "deals" then UI.ItemTooltip(d.id, tip) else UI.OutlookTooltip(tip, d) end
    end
    p:Hide()
    Panel.frame = p
    return p
end

function Panel.Refresh()
    local p = Panel.frame
    if not p or not p:IsShown() then return end
    local s = ns.Scanner
    if s.IsScanning() then
        p.scan:SetText(string.format("Stop scan (%d%%)", math.floor(s.Progress() * 100)))
        p.scanStatus:SetText(s.Results() .. " results so far. Don't search while scanning.")
    else
        p.scan:SetText("Scan auction house")
        p.scanStatus:SetText(s.message or ("Last scan " .. ns.ago(ns.realm.lastScan)))
    end
    p.snipe:SetText(ns.Sniper.running and "Stop sniping" or "Start sniping")
    if p.mode == "deals" then
        p.modeBtn:SetText("Top deals (click: might rise)")
        p.deals:SetData(ns.copy(ns.Deals.list, 30), "Scan to find deals.")
    else
        p.modeBtn:SetText("Might rise (click: top deals)")
        p.deals:SetData(ns.copy(ns.Outlook.Build(), 30), "Nothing points up yet.")
    end
end

local refreshSoon = ns.debounce(0.25, Panel.Refresh)
for _, m in ipairs({ "SCAN_STATE", "SCAN_PROGRESS", "DEALS_CHANGED", "SNIPE_STATE", "BUY_STATE", "OUTLOOK_CHANGED" }) do
    ns.listen(m, refreshSoon)
end

ns.listen("AH_OPEN", function()
    if not ns.db.settings.ahPanel then return end
    local p = Panel.frame or build()
    local anchor = AuctionHouseFrame
    p:ClearAllPoints()
    if anchor then
        p:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 4, 0)
    else
        p:SetPoint("LEFT", UIParent, "CENTER", 200, 0)
    end
    p:Show()
    UI.UpdateActions()
    Panel.Refresh()
end)

ns.listen("AH_CLOSED", function()
    if Panel.frame then Panel.frame:Hide() end
end)

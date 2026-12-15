-- Dashboard: gold on all characters, this session, today and this week; the scan's age and best deals;
-- vendor flips at the merchant you have open; your latest sales.
local _, ns = ...
local W, UI = ns.W, ns.UI

local function stat(parent, label, x, y)
    local l = W.Label(parent, label, "small", W.C.dim)
    l:SetPoint("TOPLEFT", x, y)
    local v = W.Label(parent, "", "big", W.C.text)
    v:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -2)
    return v
end

UI.AddTab({
    key = "dashboard", label = "Dashboard",
    build = function(f)
        UI.Header(f, "Dashboard")
        f.total = stat(f, "Gold on all characters", 4, -34)
        f.session = stat(f, "This session", 230, -34)
        f.today = stat(f, "Today (net)", 420, -34)
        f.week = stat(f, "Last 7 days (net)", 580, -34)
        f.scan = W.Label(f, "", nil, W.C.text)
        f.scan:SetPoint("TOPLEFT", 4, -84)

        local dl = W.Label(f, "Best deals from the last scan", nil, W.C.gold)
        dl:SetPoint("TOPLEFT", 4, -110)
        f.deals = W.Table(f, 350, 200, {
            { title = "Item", width = 170, text = function(d) return UI.ItemText(d.id) end },
            { title = "Type", width = 70, text = function(d) return ns.Deals.KIND_LABEL[d.kind] end },
            { title = "Profit", width = 100, align = "RIGHT", text = function(d) return ns.moneyShort(d.profit) end },
        })
        f.deals:SetPoint("TOPLEFT", 4, -128)
        f.deals.onEnter = function(d, tip) UI.ItemTooltip(d.id, tip) end
        f.deals.onClick = function() UI.Select("deals") end

        local sl = W.Label(f, "Latest auction sales (from mail)", nil, W.C.gold)
        sl:SetPoint("TOPLEFT", 370, -110)
        f.sales = W.Table(f, 360, 200, {
            { title = "Item", width = 170, text = function(s) return s.name or "?" end },
            { title = "Gold", width = 100, align = "RIGHT", text = function(s) return ns.moneyShort(s.gold) end },
            { title = "When", width = 80, text = function(s) return ns.ago(s.t) end },
        })
        f.sales:SetPoint("TOPLEFT", 370, -128)

        local vl = W.Label(f, "Vendor flips at this merchant", nil, W.C.gold)
        vl:SetPoint("TOPLEFT", 4, -340)
        f.flips = W.Table(f, 726, 130, {
            { title = "Item", width = 240, text = function(v) return UI.ItemText(v.id) end },
            { title = "Merchant price", width = 120, align = "RIGHT", text = function(v) return ns.money(v.cost) end },
            { title = "AH market", width = 120, align = "RIGHT", text = function(v) return ns.money(v.market) end },
            { title = "Profit each", width = 120, align = "RIGHT", text = function(v) return ns.money(v.profit) end },
            { title = "Stock", width = 60, align = "RIGHT", text = function(v) return (v.available and v.available > 0) and v.available or "-" end },
        })
        f.flips:SetPoint("TOPLEFT", 4, -358)
        f.flips.onEnter = function(v, tip) UI.ItemTooltip(v.id, tip) end
    end,
    refresh = function(f)
        local _, total = ns.Ledger.Characters()
        f.total:SetText(ns.money(total))
        local net, rate = ns.Ledger.SessionRate()
        f.session:SetText(ns.money(net) .. "  |cff9d9d9d(" .. ns.moneyShort(rate) .. "/h)|r")
        f.today:SetText(ns.money(ns.Ledger.Totals(1).net))
        f.week:SetText(ns.money(ns.Ledger.Totals(7).net))
        local r = ns.realm
        f.scan:SetText(string.format("Last scan: %s (%d items, %d prices in the database). %s",
            ns.ago(r.lastScan), r.lastScanItems or 0, ns.Prices.Count(),
            ns.AH.open and "" or "|cff9d9d9dOpen the auction house to scan.|r"))
        f.deals:SetData(ns.copy(ns.Deals.list, 50), "No deals yet. Scan the auction house.")
        local sales = {}
        for i = #r.sales, math.max(1, #r.sales - 40), -1 do
            if r.sales[i].kind == "sold" then sales[#sales + 1] = r.sales[i] end
        end
        f.sales:SetData(sales, "No sales logged yet. Open your mailbox after a sale.")
        f.flips:SetData(ns.Vendor.flips, ns.Vendor.open and "Nothing here sells for more on the auction house."
            or "Open a merchant to see what it sells below auction house prices.")
    end,
})

-- Dashboard: cards for gold on all characters, items in bags and bank, this session, today and this week;
-- the gold goal; the scan's age and best deals; your latest sales; vendor flips at the open merchant; the
-- most valuable things you own.
local _, ns = ...
local W, UI = ns.W, ns.UI

local CARD_W, GAP = 140, 6.5

UI.AddTab({
    key = "dashboard", label = "Dashboard", icon = "Interface\\Icons\\INV_Misc_Coin_02",
    build = function(f)
        UI.Header(f, "Dashboard")
        local function card(i, caption, icon)
            local c = W.Card(f, caption, CARD_W, 58, icon)
            c:SetPoint("TOPLEFT", 4 + (i - 1) * (CARD_W + GAP), -28)
            return c
        end
        f.total = card(1, "Gold, all characters", "Interface\\Icons\\INV_Misc_Coin_01")
        f.items = card(2, "Items, bags + bank", "Interface\\Icons\\INV_Misc_Bag_10")
        f.session = card(3, "This session", "Interface\\Icons\\INV_Misc_PocketWatch_01")
        f.today = card(4, "Today (net)", "Interface\\Icons\\INV_Misc_Coin_03")
        f.week = card(5, "Last 7 days (net)", "Interface\\Icons\\INV_Misc_Coin_05")

        f.goal = W.ProgressBar(f, 722, 16)
        f.goal:SetPoint("TOPLEFT", 4, -94)
        f.goalHint = W.Label(f, "Set a gold goal in Settings (or /gold goal 10000) to see your progress here.", "small", W.C.dim)
        f.goalHint:SetPoint("TOPLEFT", 6, -96)
        f.scan = W.Label(f, "", nil, W.C.text)
        f.scan:SetPoint("TOPLEFT", 4, -120)
        f.scan:SetWidth(720)

        local dl = W.Label(f, "Best deals from the last scan", nil, W.C.gold)
        dl:SetPoint("TOPLEFT", 4, -142)
        f.deals = W.Table(f, 356, 172, {
            { title = "Item", width = 176, text = function(d) return UI.ItemText(d.id) end },
            { title = "Type", width = 70, text = function(d) return ns.Deals.KIND_LABEL[d.kind] end },
            { title = "Profit", width = 100, align = "RIGHT", text = function(d) return ns.moneyShort(d.profit) end },
        })
        f.deals:SetPoint("TOPLEFT", 4, -158)
        f.deals.onEnter = function(d, tip) UI.ItemTooltip(d.id, tip) end
        f.deals.onClick = function() UI.Select("deals") end

        local sl = W.Label(f, "Latest auction sales (from mail)", nil, W.C.gold)
        sl:SetPoint("TOPLEFT", 370, -142)
        f.sales = W.Table(f, 356, 172, {
            { title = "Item", width = 176, text = function(s) return s.id and UI.ItemText(s.id) or s.name or "?" end },
            { title = "Gold", width = 90, align = "RIGHT", text = function(s) return ns.moneyShort(s.gold) end },
            { title = "When", width = 80, text = function(s) return ns.ago(s.t) end },
        })
        f.sales:SetPoint("TOPLEFT", 370, -158)

        local vl = W.Label(f, "Vendor flips at this merchant", nil, W.C.gold)
        vl:SetPoint("TOPLEFT", 4, -340)
        f.flips = W.Table(f, 356, 164, {
            { title = "Item", width = 146, text = function(v) return UI.ItemText(v.id) end },
            { title = "Costs", width = 70, align = "RIGHT", text = function(v) return ns.moneyShort(v.cost) end },
            { title = "Profit", width = 80, align = "RIGHT", text = function(v) return ns.moneyShort(v.profit) end },
            { title = "Stock", width = 50, align = "RIGHT", text = function(v) return (v.available and v.available > 0) and v.available or "-" end },
        })
        f.flips:SetPoint("TOPLEFT", 4, -356)
        f.flips.onEnter = function(v, tip)
            UI.ItemTooltip(v.id, tip)
            tip:AddDoubleLine("Merchant price", ns.money(v.cost), 1, 0.82, 0.2, 1, 1, 1)
            tip:AddDoubleLine("AH market", ns.money(v.market), 1, 0.82, 0.2, 1, 1, 1)
        end

        local il = W.Label(f, "Most valuable things you own", nil, W.C.gold)
        il:SetPoint("TOPLEFT", 370, -340)
        f.owned = W.Table(f, 356, 164, {
            { title = "Item", width = 186, text = function(e) return UI.ItemText(e.id) end },
            { title = "Qty", width = 50, align = "RIGHT", text = function(e) return e.n end },
            { title = "Worth", width = 110, align = "RIGHT", text = function(e) return ns.moneyShort(e.value) end },
        })
        f.owned:SetPoint("TOPLEFT", 370, -356)
        f.owned.onEnter = function(e, tip) UI.ItemTooltip(e.id, tip) end
        f.owned.onClick = function(e) UI.ShowPrice(e.id) end
    end,
    refresh = function(f)
        local _, gold = ns.Ledger.Characters()
        local _, items = ns.Inventory.RealmChars()
        f.total.value:SetText(ns.moneyShort(gold))
        f.total.sub:SetText("Net worth " .. ns.moneyShort(gold + items))
        f.items.value:SetText(ns.moneyShort(items))
        local inv = ns.charInfo.inv
        f.items.sub:SetText(not inv and "Open your bags" or (inv.bankT and ("Bank read " .. ns.ago(inv.bankT)) or "Visit your bank once"))
        local net, rate = ns.Ledger.SessionRate()
        f.session.value:SetText(ns.moneyShort(net))
        f.session.sub:SetText(ns.moneyShort(rate) .. " per hour")
        local t1, t7 = ns.Ledger.Totals(1), ns.Ledger.Totals(7)
        f.today.value:SetText(ns.moneyShort(t1.net))
        f.today.sub:SetText("in " .. ns.moneyShort(t1.income) .. ", out " .. ns.moneyShort(t1.expense))
        f.week.value:SetText(ns.moneyShort(t7.net))
        f.week.sub:SetText(ns.moneyShort(math.floor(t7.net / 7)) .. " a day")

        local goal = ns.db.settings.goldGoal or 0
        f.goal:SetShown(goal > 0)
        f.goalHint:SetShown(goal <= 0)
        if goal > 0 then
            local frac = gold / goal
            f.goal:SetProgress(frac, string.format("Gold goal: %s of %s (%s)%s", ns.moneyShort(gold), ns.moneyShort(goal),
                ns.pct(math.min(frac, 1)), frac >= 1 and "  |cff20ff20reached!|r" or ""))
        end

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
        f.owned:SetData(ns.Inventory.Top(40), "Scan the auction house to value your items.")
    end,
})

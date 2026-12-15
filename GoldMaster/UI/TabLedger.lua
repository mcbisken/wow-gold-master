-- Ledger: income and expenses by source, a 14-day chart, gold per character, sales log, mailbox.
local _, ns = ...
local W, UI = ns.W, ns.UI

local period = 7
local CHART_DAYS = 14

UI.AddTab({
    key = "ledger", label = "Ledger", icon = "Interface\\Icons\\INV_Scroll_03",
    build = function(f)
        UI.Header(f, "Ledger")
        f.period = W.Cycle(f, 130, { { 1, "Today" }, { 7, "Last 7 days" }, { 30, "Last 30 days" }, { 90, "Last 90 days" } },
            function() return period end, function(v) period = v; UI.Refresh("ledger") end)
        f.period:SetPoint("TOPRIGHT", -4, -6)

        f.sources = W.Table(f, 350, 170, {
            { title = "Source", width = 120, text = function(e) return ns.Ledger.LABEL[e.src] end },
            { title = "Income", width = 105, align = "RIGHT", text = function(e) return ns.moneyShort(e.inc) end },
            { title = "Expenses", width = 105, align = "RIGHT", text = function(e) return ns.moneyShort(e.exp) end },
        })
        f.sources:SetPoint("TOPLEFT", 4, -34)
        f.net = W.Label(f, "", nil, W.C.text)
        f.net:SetPoint("TOPLEFT", f.sources, "BOTTOMLEFT", 0, -6)

        -- chart: net per day
        local chart = CreateFrame("Frame", nil, f, "BackdropTemplate")
        chart:SetPoint("TOPLEFT", 370, -34)
        chart:SetSize(356, 170)
        W.Skin(chart, { 0, 0, 0, 0.35 })
        f.chart = chart
        chart.bars = {}
        local bw = (356 - 16) / CHART_DAYS
        for i = 1, CHART_DAYS do
            local bar = chart:CreateTexture(nil, "ARTWORK")
            bar:SetColorTexture(1, 1, 1, 1)
            bar:SetWidth(bw - 4)
            bar.x = 8 + (i - 1) * bw + 2
            chart.bars[i] = bar
        end
        local mid = chart:CreateTexture(nil, "BORDER")
        mid:SetColorTexture(1, 1, 1, 0.2)
        mid:SetHeight(1)
        mid:SetPoint("LEFT", 4, 0)
        mid:SetPoint("RIGHT", -4, 0)
        local cl = W.Label(chart, "Net gold per day, last 14 days", "small", W.C.dim)
        cl:SetPoint("TOPLEFT", 6, -4)
        chart.scale = W.Label(chart, "", "small", W.C.dim, "RIGHT")
        chart.scale:SetPoint("TOPRIGHT", -6, -4)

        f.chars = W.Table(f, 350, 170, {
            { title = "Character", width = 118, text = function(c)
                local color = RAID_CLASS_COLORS and c.class and RAID_CLASS_COLORS[c.class]
                return (color and color:WrapTextInColorCode(c.name or "?")) or (c.name or "?")
            end },
            { title = "Gold", width = 84, align = "RIGHT", text = function(c) return ns.moneyShort(c.money) end, sort = function(c) return c.money end },
            { title = "Items", width = 84, align = "RIGHT", text = function(c)
                if c.realmKey ~= ns.realmKey() then return "|cff9d9d9d-|r" end
                local bags, bank = ns.Inventory.Value(c)
                return bags and ns.moneyShort(bags + bank) or "|cff9d9d9d-|r"
            end },
            { title = "Seen", width = 56, text = function(c) return ns.ago(c.updated) end },
        })
        f.chars.onEnter = function(c, tip)
            tip:SetText(c.name or "?", 1, 0.82, 0.2)
            tip:AddDoubleLine("Realm", (c.realm or "?"), 1, 1, 1, 1, 1, 1)
            tip:AddDoubleLine("Gold", ns.money(c.money), 1, 1, 1, 1, 1, 1)
            if c.realmKey == ns.realmKey() then
                local bags, bank = ns.Inventory.Value(c)
                if bags then
                    tip:AddDoubleLine("Items in bags", ns.money(bags), 1, 1, 1, 1, 1, 1)
                    tip:AddDoubleLine("Items in the bank", c.inv.bankT and ns.money(bank) or "|cff9d9d9dnot read yet|r", 1, 1, 1, 1, 1, 1)
                end
            else
                tip:AddLine("Items are valued with this realm's prices only.", 0.6, 0.6, 0.6, true)
            end
        end
        f.chars:SetPoint("TOPLEFT", 4, -240)

        f.sales = W.Table(f, 356, 170, {
            { title = "Item", width = 140, text = function(s) return s.name or (s.id and ns.Items.Name(s.id)) or "?" end },
            { title = "", width = 60, text = function(s)
                return s.kind == "sold" and "|cff20ff20sold|r" or s.kind == "bought" and "|cffffd700bought|r" or ("|cff9d9d9d" .. s.kind .. "|r")
            end },
            { title = "Gold", width = 80, align = "RIGHT", text = function(s) return ns.moneyShort(s.gold) end },
            { title = "When", width = 60, text = function(s) return ns.ago(s.t) end },
        })
        f.sales:SetPoint("TOPLEFT", 370, -240)

        f.collectGold = W.Button(f, "Collect gold from mail", 170, 26, function() ns.Mail.Collect(true) end)
        f.collectGold:SetPoint("TOPLEFT", f.chars, "BOTTOMLEFT", 0, -12)
        f.collectAll = W.Button(f, "Collect everything", 150, 26, function() ns.Mail.Collect(false) end)
        f.collectAll:SetPoint("LEFT", f.collectGold, "RIGHT", 8, 0)
        f.mailNote = W.Label(f, "", "small", W.C.dim)
        f.mailNote:SetPoint("LEFT", f.collectAll, "RIGHT", 10, 0)
    end,
    refresh = function(f)
        local t = ns.Ledger.Totals(period)
        local rows = {}
        for _, src in ipairs(ns.Ledger.SOURCES) do
            if t.inc[src] or t.exp[src] then rows[#rows + 1] = { src = src, inc = t.inc[src], exp = t.exp[src] } end
        end
        f.sources:SetData(rows, "No gold moved yet.")
        f.net:SetText("Net: " .. ns.money(t.net))

        local daily = ns.Ledger.Daily(CHART_DAYS)
        local max = 1
        for _, d in ipairs(daily) do max = math.max(max, math.abs(d[2])) end
        local half = (170 - 30) / 2
        for i, bar in ipairs(f.chart.bars) do
            local v = daily[i] and daily[i][2] or 0
            local h = math.max(1, math.abs(v) / max * half)
            bar:ClearAllPoints()
            bar:SetHeight(h)
            if v >= 0 then
                bar:SetPoint("BOTTOMLEFT", f.chart, "LEFT", bar.x, 0)
                bar:SetVertexColor(0.3, 0.9, 0.3, 0.9)
            else
                bar:SetPoint("TOPLEFT", f.chart, "LEFT", bar.x, 0)
                bar:SetVertexColor(0.9, 0.3, 0.3, 0.9)
            end
        end
        f.chart.scale:SetText("max " .. ns.moneyShort(max))

        local chars = ns.Ledger.Characters()
        f.chars:SetData(chars)
        local sales = {}
        for i = #ns.realm.sales, math.max(1, #ns.realm.sales - 100), -1 do sales[#sales + 1] = ns.realm.sales[i] end
        f.sales:SetData(sales, "Auction sales are logged from your mailbox.")
        f.collectGold:SetEnabled(ns.Mail.open and not ns.Mail.collecting)
        f.collectAll:SetEnabled(ns.Mail.open and not ns.Mail.collecting)
        f.mailNote:SetText(ns.Mail.collecting and "Collecting..." or (ns.Mail.open and "" or "Open a mailbox to collect."))
    end,
})

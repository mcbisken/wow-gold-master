-- Prices: every item in the price database, searchable and sortable, and a detail view for one item:
-- what it's worth, 30 days of daily lowest prices and how many were on sale, how many you own, and
-- buttons to snipe it or print it in chat.
local _, ns = ...
local W, UI = ns.W, ns.UI

local DAYS = 30
local query = ""
local selected
local cache = { version = -1, query = nil, rows = {} }

-- Rows for the list: { id, market, min, qty, trend, name }. Rebuilt after a scan or a new search only.
local function rows()
    -- names are learnt in the background, so a search is redone when more are known
    local version = (ns.Prices.version or 0) .. ":" .. (query ~= "" and ns.Names.Count() or 0)
    if cache.version == version and cache.query == query and cache.realm == ns.realm then return cache.rows end
    local q = query:lower()
    local names = {}
    if q ~= "" then
        for name, id in pairs(ns.db.itemNames or {}) do names[id] = name end
    end
    local out = {}
    for id in pairs(ns.realm.prices) do
        local name = names[id]
        if q == "" or (name and name:find(q, 1, true)) or tostring(id) == q then
            local p = ns.Prices.Get(id)
            if p then
                out[#out + 1] = { id = id, market = p.market, min = p.min, qty = p.qty, trend = p.trend or 0, name = name }
            end
        end
    end
    cache.version, cache.query, cache.realm, cache.rows = version, query, ns.realm, out
    return out
end

local function trendText(t)
    if not t or math.abs(t) < 0.05 then return "|cff9d9d9d-|r" end
    return t > 0 and string.format("|cff20ff20+%d%%|r", math.floor(t * 100 + 0.5))
        or string.format("|cffff4040%d%%|r", math.floor(t * 100 + 0.5))
end

function UI.ShowPrice(id)
    selected = id
    UI.Show("prices")
    UI.Refresh("prices")
end

local function dayLabel(day)
    return date("%a %d %b", day * 86400 + 43200)
end

UI.AddTab({
    key = "prices", label = "Prices", icon = "Interface\\Icons\\INV_Misc_Note_01",
    build = function(f)
        UI.Header(f, "Prices")
        local sl = W.Label(f, "Search:", nil, W.C.text)
        sl:SetPoint("TOPLEFT", 4, -32)
        f.search = W.Edit(f, 200)
        f.search:SetPoint("LEFT", sl, "RIGHT", 6, 0)
        UI.AcceptLinks(f.search)
        local refreshSoon = ns.debounce(0.3, function() UI.Refresh("prices") end)
        f.search:SetScript("OnTextChanged", function(self)
            local text = self:GetText() or ""
            local id = text:find("|Hitem:") and ns.itemID(text)
            if id then
                self:SetText("")
                selected = id
                query = ""
            else
                query = text
            end
            refreshSoon()
        end)
        f.count = W.Label(f, "", "small", W.C.dim)
        f.count:SetPoint("LEFT", f.search, "RIGHT", 8, 0)

        f.table = W.Table(f, 380, 462, {
            { title = "Item", width = 172, text = function(r) return UI.ItemText(r.id) end, sort = function(r) return r.name or ns.Items.Name(r.id) end },
            { title = "Market", width = 80, align = "RIGHT", text = function(r) return ns.moneyShort(r.market) end, sort = function(r) return r.market end },
            { title = "Trend", width = 56, align = "RIGHT", text = function(r) return trendText(r.trend) end, sort = function(r) return r.trend end },
            { title = "On sale", width = 60, align = "RIGHT", text = function(r) return r.qty end, sort = function(r) return r.qty end },
        })
        f.table:SetPoint("TOPLEFT", 4, -58)
        f.table:SortBy(2)
        f.table.onClick = function(r, button)
            if button == "RightButton" then
                ns.Sniper.Add(r.id, ns.Sniper.Suggest(r.id))
                ns.print("Sniping %s at %s or less.", ns.Items.Name(r.id), ns.money(ns.Sniper.Suggest(r.id)))
                return
            end
            selected = r.id
            UI.Refresh("prices")
        end
        f.table.onEnter = function(r, tip)
            UI.ItemTooltip(r.id, tip)
            tip:AddLine("Click: details. Right-click: add to the sniper at 70% of market.", 0.7, 0.7, 0.7)
        end

        -- detail panel
        local d = CreateFrame("Frame", nil, f, "BackdropTemplate")
        d:SetPoint("TOPLEFT", 392, -30)
        d:SetSize(334, 490)
        W.Skin(d, W.C.card)
        f.detail = d
        local icon = d:CreateTexture(nil, "ARTWORK")
        icon:SetSize(36, 36)
        icon:SetPoint("TOPLEFT", 10, -10)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        d.icon = icon
        local iconHit = CreateFrame("Frame", nil, d)
        iconHit:SetAllPoints(icon)
        iconHit:EnableMouse(true)
        iconHit:SetScript("OnEnter", function(self)
            if not selected then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            UI.ItemTooltip(selected, GameTooltip)
            GameTooltip:Show()
        end)
        iconHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
        d.name = W.Label(d, "", "big", W.C.text)
        d.name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -2)
        d.name:SetPoint("RIGHT", -8, 0)
        d.name:SetWordWrap(false)
        d.sub = W.Label(d, "", "small", W.C.dim)
        d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -3)
        d.sub:SetPoint("RIGHT", -8, 0)
        d.empty = W.Label(d, "Pick an item on the left, or Shift+click an item into the search box.", nil, W.C.dim, "CENTER")
        d.empty:SetPoint("CENTER")
        d.empty:SetWidth(280)
        d.empty:SetWordWrap(true)

        d.lines = {}
        for i = 1, 9 do
            local l = W.Label(d, "", "small", W.C.gold)
            l:SetPoint("TOPLEFT", 10, -54 - (i - 1) * 15)
            l:SetWidth(150)
            l:SetWordWrap(false)
            local r = W.Label(d, "", "small", W.C.text, "RIGHT")
            r:SetPoint("TOPRIGHT", -10, -54 - (i - 1) * 15)
            r:SetWidth(170)
            r:SetWordWrap(false)
            d.lines[i] = { l, r }
        end

        d.price = W.BarChart(d, 314, 120, DAYS, "Lowest price per day, last 30 days")
        d.price:SetPoint("TOPLEFT", 10, -194)
        d.supply = W.BarChart(d, 314, 78, DAYS, "On sale at each day's scan")
        d.supply:SetPoint("TOPLEFT", d.price, "BOTTOMLEFT", 0, -6)
        d.stats = W.Label(d, "", "small", W.C.dim)
        d.stats:SetPoint("TOPLEFT", d.supply, "BOTTOMLEFT", 0, -6)
        d.stats:SetWidth(314)
        d.stats:SetWordWrap(true)

        d.snipe = W.Button(d, "Snipe at 70%", 100, 22, function()
            if not selected then return end
            local max = ns.Sniper.Suggest(selected)
            if ns.Sniper.Add(selected, max) then
                ns.print("Sniping %s at %s or less.", ns.Items.Name(selected), ns.money(max))
            else
                ns.print("No price for %s yet.", ns.Items.Name(selected))
            end
        end)
        d.snipe:SetPoint("BOTTOMLEFT", 10, 10)
        d.snipe.tip = "Adds it to the Sniper's watch list at 70% of market value."
        d.chat = W.Button(d, "Print in chat", 100, 22, function()
            if selected then ns.PriceCheck(selected) end
        end)
        d.chat:SetPoint("LEFT", d.snipe, "RIGHT", 6, 0)
        d.sniper = W.Button(d, "Sniper tab", 100, 22, function() UI.Select("sniper") end)
        d.sniper:SetPoint("LEFT", d.chat, "RIGHT", 6, 0)
    end,
    refresh = function(f)
        local list = rows()
        f.table.selected = nil
        for _, r in ipairs(list) do if r.id == selected then f.table.selected = r end end
        f.table:SetData(list, ns.Prices.Count() == 0 and "No prices yet. Scan the auction house."
            or "Nothing matches. Names are learnt in the background after each scan.")
        f.count:SetText(string.format("%d of %d items", #list, ns.Prices.Count()))

        local d = f.detail
        local id = selected
        local show = id ~= nil
        d.empty:SetShown(not show)
        for _, w in ipairs({ d.icon, d.name, d.sub, d.price, d.supply, d.stats, d.snipe, d.chat, d.sniper }) do w:SetShown(show) end
        for _, l in ipairs(d.lines) do l[1]:SetText("") l[2]:SetText("") end
        if not show then return end

        d.icon:SetTexture(ns.Items.Icon(id) or "Interface\\Icons\\INV_Misc_QuestionMark")
        d.name:SetText(UI.ItemText(id, true))
        local vendor = ns.Items.VendorSell(id)
        local worth, source = ns.Prices.Worth(id)
        d.sub:SetText(string.format("Item %d.  Worth to you: %s%s", id, ns.money(worth),
            source and (" (" .. (source == "ah" and "auction house" or source == "de" and "disenchant" or "vendor") .. ")") or ""))
        local lines = ns.Tooltip.Lines(id)
        if vendor == nil then lines[#lines + 1] = { "Vendor", "|cff9d9d9dloading...|r" } end
        for i, l in ipairs(d.lines) do
            local line = lines[i]
            if line then l[1]:SetText(line[1]) l[2]:SetText(line[2]) end
        end

        -- charts: daily lowest price and units on sale, oldest left
        local e = ns.realm.prices[id]
        local today = ns.today()
        local prices, supply, labels = {}, {}, {}
        local lo, hi, n = nil, nil, 0
        for i = 1, DAYS do
            local day = today - DAYS + i
            labels[i] = dayLabel(day)
            local v = e and e.d and e.d[day]
            prices[i] = v
            supply[i] = e and e.qd and e.qd[day]
            if v then
                n = n + 1
                lo = lo and math.min(lo, v) or v
                hi = hi and math.max(hi, v) or v
            end
        end
        d.price:SetValues(prices, { labels = labels, format = ns.moneyShort, highlight = DAYS })
        d.supply:SetValues(supply, { labels = labels, color = { 0.35, 0.6, 1 }, format = function(v) return tostring(v) .. " on sale" end })
        local long = ns.Prices.LongRun(id)
        d.stats:SetText(n == 0 and "No history yet: scan once a day to build it."
            or string.format("%d days seen. 30-day low %s, high %s, middle %s.", n, ns.moneyShort(lo), ns.moneyShort(hi), ns.moneyShort(long)))
    end,
})

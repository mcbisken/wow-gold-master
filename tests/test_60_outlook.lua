-- Price outlook: reasons, events from the calendar, vendor caps, forecast expiry, investments.
local M = MOCK

M.item(9206, { name = "Elixir of Greater Strength", quality = 1, sell = 500, commodity = true })
M.item(8838, { name = "Sungrass", quality = 1, sell = 60, commodity = true })
M.item(8846, { name = "Gromsblood", quality = 1, sell = 100, commodity = true })
M.item(13466, { name = "Plaguebloom", quality = 1, sell = 100, commodity = true })
M.item(13468, { name = "Black Lotus", quality = 2, sell = 1000, commodity = true })
M.item(5117, { name = "Vibrant Plume", quality = 1, sell = 50, commodity = true })

local DEC15 = 1797336000   -- 15 Dec 2026, 12:00 UTC
local DEC24 = 1798113600

-- runs fn with the clock at `epoch` (a time, not a day)
local function AT(epoch, fn)
    local old = M.epoch
    M.epoch = epoch - math.floor(M.now - 1000)
    local ok, err = pcall(fn)
    M.epoch = old
    if not ok then error(err, 0) end
end

local function fresh()
    GM.db.settings.outlookMinPrice = 0
    GM.Outlook.Invalidate()
    wipe(GM.realm.invest)
    wipe(GM.realm.outlookHide)
    wipe(GM.db.recipes)
    wipe(GM.char.recipes)
    GM.Outlook.calendar = nil
end

local function kinds(id)
    GM.Outlook.Invalidate()
    local r = GM.Outlook.Find(id)
    return r and r.kinds or {}, r
end

-- price history with a value per day back from yesterday: fn(daysAgo) -> price
local function SERIES(id, days, fn, qty)
    local today = math.floor(time() / 86400)
    local e = { d = {} }
    GM.realm.prices[id] = e
    for d = 1, days do e.d[today - d] = fn(d) end
    e.m, e.q, e.t = fn(1), qty or 10, time() - 3600
    return e
end

TEST("craft demand: a reagent of a profitable learned recipe, stronger when the product rises", function()
    AT(DEC15, function()
        fresh()
        M.recipes = { [1] = { name = "Major Mana Potion", out = 13444, mats = { { 13463, 2 }, { 13467, 1 } } } }
        M.fire("TRADE_SKILL_SHOW")
        M.advance(1)
        CHECK(GM.db.recipes[1], "learned recipe stored account-wide")
        HISTORY(13463, 1000, 10)
        HISTORY(13467, 1000, 10)
        SERIES(13444, 10, function(d) return d <= 2 and 13000 or 10000 end)
        local k, row = kinds(13467)
        CHECK(k.craft, "Icecap: craft demand")
        CHECK(row and row.reasons[1].text:find("Major Mana Potion"), "names the craft")
        CHECK(row and row.reasons[1].text:find("hasn't followed"), "product rising, reagent not yet")
        CHECK(row and row.ceiling and row.ceiling > row.now, "crafters' ceiling above today's price")
        local kd = kinds(13463)
        CHECK(kd.craft, "Dreamfoil also used")
        local _, drow = kinds(13463)
        local warned = false
        for _, w in ipairs(drow and drow.warnings or {}) do if w.kind == "forecast" then warned = true end end
        CHECK(warned, "the tracker's expected fall shows as a warning")
        M.recipes = {}
    end)
end)

TEST("listed Forever recipes count before you've learned them", function()
    AT(DEC15, function()
        fresh()
        HISTORY(9206, 20000, 10)
        HISTORY(8846, 1000, 10)
        HISTORY(8838, 1000, 10)
        local k, row = kinds(8838)
        CHECK(k.craft, "Sungrass: Elixir of Greater Strength pays")
        CHECK(row and row.reasons[1].text:find("Elixir of Greater Strength"), "Forever's name for it")
        CHECK(row and row.reasons[1].text:find("Wowhead"), "labelled as a listed recipe")
        EQ(row and row.ceiling, 1000 + 20000 * 0.95 - 2000, "crafters' ceiling: price + margin per unit")
        local kg = kinds(8846)
        CHECK(kg.craft and kg.forecast, "Gromsblood: craft, and the tracker expected a rise (until 11 Jan)")
    end)
end)

TEST("a thin craft margin alone doesn't list an item", function()
    AT(DEC15, function()
        fresh()
        HISTORY(9206, 2150, 10)   -- 2042 after the cut, materials 2000: 42c of room
        HISTORY(8846, 1000, 10)
        HISTORY(8838, 1000, 10)
        CHECK(not kinds(8838).craft, "4% headroom isn't listed on its own")
    end)
end)

TEST("cheap but still falling isn't listed as cheap", function()
    AT(DEC15, function()
        fresh()
        local e = SERIES(4338, 20, function(d) return d <= 2 and 600 or 1000 end)
        e.m = 600
        CHECK(not kinds(4338).cheap, "a sliding price is cheap for a reason")
    end)
end)

TEST("cheap against its 30-day level, supply down, rising", function()
    AT(DEC15, function()
        fresh()
        local today = math.floor(time() / 86400)
        local e = SERIES(4338, 20, function() return 1000 end)
        e.m = 600
        e.d[today] = 600
        e.qd = {}
        for d = 1, 6 do e.qd[today - d] = 100 end
        e.qd[today] = 30
        local k, row = kinds(4338)
        CHECK(k.cheap, "40% under its level")
        CHECK(k.supply, "supply down")
        EQ(row.long, 1000, "30-day level")
        EQ(row.target, 1000, "target back to its level")
        CHECK(math.abs(row.gain - (1000 * 0.95 / 600 - 1)) < 1e-9, "gain after the cut")
        -- a falling item with nothing else going for it isn't listed
        SERIES(2589, 10, function(d) return d <= 2 and 500 or 1000 end)
        local kl = kinds(2589)
        CHECK(not kl.cheap or kl.falling, "falling counts against")
    end)
end)

TEST("weekday rhythm from 14+ days", function()
    AT(DEC15, function()
        fresh()
        local today = math.floor(time() / 86400)
        local w = GM.Prices.Weekday(today)
        local e = SERIES(8831, 28, function(d) return GM.Prices.Weekday(today - d) == w and 800 or 1000 end)
        e.m = 800
        e.d[today] = 800
        local ratio, cheap, dear, spread = GM.Prices.WeekCycle(8831)
        EQ(cheap, w, "today's weekday is the cheapest")
        CHECK(spread > 0.2, "about 25% spread")
        local k = kinds(8831)
        CHECK(k.weekly, "weekday reason")
        EQ(GM.Prices.Weekday(GM.Outlook.EpochDay(2026, 12, 14)), 1, "14 Dec 2026 is a Monday")
    end)
end)

TEST("events: the calendar's dates win, published dates fill in outside its window", function()
    AT(DEC24, function()
        fresh()
        M.holidays = { { "Darkmoon Faire: Elwynn Forest", 2027, 1, 5, 2027, 1, 11 } }
        M.fire("CALENDAR_UPDATE_EVENT_LIST")
        CHECK(GM.Outlook.calendar, "calendar read")
        local dmf = {}
        for _, o in ipairs(GM.Outlook.Events()) do if o.def.key == "dmf" then dmf[#dmf + 1] = o end end
        EQ(dmf[1].start, GM.Outlook.EpochDay(2027, 1, 5), "the calendar's date")
        EQ(dmf[1].source, "calendar", "from the calendar")
        EQ(dmf[2].start, GM.Outlook.EpochDay(2027, 3, 8), "next one from the published dates (Feb is inside the window)")
        HISTORY(5117, 2000, 5)
        local k, row = kinds(5117)
        CHECK(k.event, "Vibrant Plume: Darkmoon Faire turn-in")
        CHECK(row and row.reasons[1].text:find("in 12 days"), "days to go: " .. tostring(row and row.reasons[1].text))
        -- the calendar UI showing another month doesn't confuse the offsets
        M.calendarShown = { 2027, 3 }
        M.fire("CALENDAR_UPDATE_EVENT_LIST")
        local first
        for _, o in ipairs(GM.Outlook.Events()) do if o.def.key == "dmf" then first = first or o end end
        EQ(first.start, GM.Outlook.EpochDay(2027, 1, 5), "same date with March shown")
        M.calendarShown = nil
        -- the calendar answering with no holidays at all isn't trusted over the published dates
        GM.Outlook.calendar = nil
        M.holidays = {}
        M.fire("CALENDAR_UPDATE_EVENT_LIST")
        EQ(GM.Outlook.calendar, nil, "an empty answer is ignored")
        -- no calendar: published dates
        local fb
        for _, o in ipairs(GM.Outlook.Events()) do if o.def.key == "dmf" then fb = fb or o end end
        EQ(fb.start, GM.Outlook.EpochDay(2027, 1, 4), "fallback date")
        EQ(fb.source, "fallback", "marked")
        M.holidays = {}
    end)
end)

TEST("a vendor's fixed price caps the outlook", function()
    AT(DEC15, function()
        fresh()
        HISTORY(13468, 480000, 10)
        local k = kinds(13468)
        CHECK(not k.forecast, "Black Lotus at 48g isn't listed despite the +95% outlook (vendor sells at 50g)")
        local cap, src = GM.Outlook.Cap(13468)
        EQ(cap, 500000, "reported cap")
        CHECK(src:find("confirm"), "reported, to confirm")
        GM.db.vendorBuy[13468] = 400000
        cap, src = GM.Outlook.Cap(13468)
        EQ(cap, 400000, "a price you saw replaces it")
        GM.db.vendorBuy[13468] = nil
        -- cheap Arcane Crystal: listed, target capped at 50g
        SERIES(12363, 10, function() return 600000 end).m = 300000
        local ka, row = kinds(12363)
        CHECK(ka.cheap and ka.forecast, "cheap and forecast up")
        EQ(row.target, 500000, "target capped at the vendor price")
    end)
end)

TEST("the tracker's outlook expires", function()
    AT(DEC15, function()
        fresh()
        SERIES(12363, 10, function() return 100000 end).m = 60000
        CHECK(kinds(12363).forecast, "in December")
    end)
    AT(1801000000, function()   -- 27 Jan 2027
        fresh()
        SERIES(12363, 10, function() return 100000 end).m = 60000
        local k = kinds(12363)
        CHECK(k.cheap and not k.forecast, "gone after 11 Jan")
    end)
end)

TEST("investments: buying from the outlook records the cost, a mail sale closes it", function()
    AT(DEC15, function()
        fresh()
        local e = SERIES(4338, 20, function() return 1000 end)
        e.m = 600
        local _, row = kinds(4338)
        CHECK(row, "Mageweave listed")
        M.list(4338, 600, 30)
        M.openAH()
        GM.Buy.Set(GM.Outlook.Target(row, 20))
        M.advance(0.2)
        EQ(GM.Buy.offer and GM.Buy.offer.qty, 20, "twenty, as asked")
        M.click(GM.AHPanel.frame.buy)
        M.advance(0.2)
        M.click(GM.AHPanel.frame.buy)
        M.advance(0.3)
        local inv = GM.realm.invest[4338]
        CHECK(inv and inv.qty == 20 and inv.cost == 12000, "recorded: " .. tostring(inv and inv.qty) .. " for " .. tostring(inv and inv.cost))
        GM.emit("SALE_LOGGED", { kind = "sold", id = 4338, qty = 10, gold = 15000 })
        EQ(GM.realm.invest[4338].qty, 10, "ten left")
        EQ(GM.realm.investRealized, 9000, "made 90s on the ten sold")
        local list, total = GM.Outlook.Investments()
        EQ(#list, 1, "listed")
        EQ(total.cost, 6000, "open cost")
        GM.realm.investRealized = 0
    end)
end)

TEST("old saved prices without supply history still work", function()
    AT(DEC15, function()
        fresh()
        GM.realm.prices[4338] = { m = 600, q = 10, t = time(), d = { [math.floor(time() / 86400) - 1] = 1000 } }
        EQ(GM.Prices.Supply(4338), nil, "no supply history yet")
        GM.Outlook.Build()
        GM.Prices.CommitScan({ [4338] = { min = 600, qty = 5 } })
        EQ(GM.realm.prices[4338].qd[math.floor(time() / 86400)], 5, "a scan starts it")
    end)
end)

TEST("outlook tab and the auction house panel list", function()
    AT(DEC15, function()
        fresh()
        local e = SERIES(4338, 20, function() return 1000 end)
        e.m = 600
        GM.UI.Show("outlook")
        local f = GM.UI.tabs.outlook.frame
        CHECK(#f.table.data >= 1, "rows shown")
        local tipText = {}
        for _, l in ipairs(GM.Tooltip.Lines(4338)) do tipText[#tipText + 1] = l[1] .. " " .. l[2] end
        CHECK(table.concat(tipText, "\n"):find("Might rise"), "item tooltip mentions the outlook")
        GameTooltip.lines = {}
        GM.UI.OutlookTooltip(GameTooltip, f.table.data[1])
        CHECK(table.concat(GameTooltip.lines, "\n"):find("30%-day level"), "tooltip explains")
        f.table.onClick(f.table.data[1], "RightButton")
        M.advance(1.5)
        EQ(GM.Outlook.Find(4338), nil, "hidden for a week")
        GM.UI.Toggle()
        wipe(GM.realm.outlookHide)
        GM.Outlook.Invalidate()
        M.openAH()
        local p = GM.AHPanel.frame
        M.click(p.tabs.buttons.rise)
        EQ(p.tab, "rise", "panel shows the outlook")
        CHECK(#p.lists.rise.data >= 1, "panel rows")
        M.click(p.tabs.buttons.buy)
        EQ(p.tab, "buy", "back to deals")
    end)
end)

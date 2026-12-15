-- Price outlook: items that might get more expensive, each with the reasons behind it.
--
-- Nothing here is a forecast. Each reason is something the addon can point at:
--   craft     a reagent of a recipe whose product sells for more than its materials (your learned
--             recipes, or classic raid-consumable recipes until you've learned them); stronger when the
--             product's price is rising faster than the reagent's
--   cheap     well under its own 30-day level on your realm
--   supply    far fewer on sale than usual
--   rising    up over the last three days
--   weekly    usually cheapest on today's weekday (14+ days of history)
--   event     a world event with demand for it starts soon (the in-game calendar, or fallback dates)
--   raid      a raid consumable: used up every week
--   forecast  a published price tracker's outlook (one realm, dated, expires)
-- and warnings that count against it: falling, a tracker expecting a fall, or a vendor that sells it at a
-- fixed price (no room to rise past that).
--
-- Investments bought from the outlook are tracked with their cost, and sales logged from mail close
-- them, so the tab shows what each one made.
local _, ns = ...
local Outlook = {}
ns.Outlook = Outlook

local DATA = ns.OUTLOOK
local LEAD_DAYS = 21          -- events this far ahead count
local HIDE_DAYS = 7           -- a right-clicked item stays hidden this long
local MIN_SCORE = 2

Outlook.calendar = nil        -- { from, to, [eventKey] = { {start, stop}, ... } } read from the game

---------------------------------------------------------------------------------------------------
-- Dates
---------------------------------------------------------------------------------------------------
-- Days since 1970-01-01 for a calendar date.
function Outlook.EpochDay(y, m, d)
    y = m <= 2 and y - 1 or y
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local mp = (m + 9) % 12
    local doy = math.floor((153 * mp + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end

local function parseDay(s)
    local y, m, d = tostring(s):match("^(%d+)-(%d+)-(%d+)$")
    if not y then return nil end
    return Outlook.EpochDay(tonumber(y), tonumber(m), tonumber(d))
end
Outlook.ParseDay = parseDay

local function dateText(day)
    return date("!%d %b", day * 86400)
end

---------------------------------------------------------------------------------------------------
-- Calendar: holiday dates from the game, for the next three months
---------------------------------------------------------------------------------------------------
local function secret(v) return issecretvalue and issecretvalue(v) end

local function readCalendar()
    if not (C_Calendar and C_Calendar.GetMonthInfo and C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime) then return end
    local now = C_DateAndTime.GetCurrentCalendarTime()
    local shown = C_Calendar.GetMonthInfo(0)
    if not (now and shown and shown.year) then return end
    -- the calendar UI may be showing another month: offsets are relative to it
    local base = (now.year * 12 + now.month) - (shown.year * 12 + shown.month)
    local cal = { from = Outlook.EpochDay(now.year, now.month, 1) }
    local seen, holidays = {}, 0
    for k = 0, 2 do
        local offset = base + k
        local info = C_Calendar.GetMonthInfo(offset)
        if info and info.numDays then
            cal.to = Outlook.EpochDay(info.year, info.month, info.numDays)
            for day = 1, info.numDays do
                for i = 1, C_Calendar.GetNumDayEvents(offset, day) or 0 do
                    local e = C_Calendar.GetDayEvent(offset, day, i)
                    local title = e and e.title
                    if title and not secret(title) and not secret(e.calendarType) and e.calendarType == "HOLIDAY"
                        and e.startTime and e.endTime then
                        holidays = holidays + 1
                        for _, ev in ipairs(DATA.events) do
                            if title:find(ev.match, 1, true) then
                                local s = Outlook.EpochDay(e.startTime.year, e.startTime.month, e.startTime.monthDay)
                                local t = Outlook.EpochDay(e.endTime.year, e.endTime.month, e.endTime.monthDay)
                                local key = ev.key .. ":" .. s
                                if not seen[key] then
                                    seen[key] = true
                                    cal[ev.key] = cal[ev.key] or {}
                                    table.insert(cal[ev.key], { s, t })
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    -- an answer without any holiday is the calendar not having loaded yet (or not sharing them): keep
    -- the published dates rather than trusting an empty window
    if cal.to and holidays > 0 then
        Outlook.calendar = cal
        ns.realm.calendarRead = time()
        Outlook.Invalidate()
    end
end

function Outlook.ReadCalendar() ns.safe(readCalendar) end

ns.on("CALENDAR_UPDATE_EVENT_LIST", function() Outlook.ReadCalendar() end)
ns.listen("LOGIN", function()
    ns.after(8, function()
        if C_Calendar and C_Calendar.OpenCalendar then C_Calendar.OpenCalendar() end
        Outlook.ReadCalendar()
    end)
end)

-- Every event occurrence that hasn't ended: { def, start, stop, source = "calendar" | "fallback" }.
function Outlook.Events(today)
    today = today or ns.today()
    local cal, out = Outlook.calendar, {}
    for _, ev in ipairs(DATA.events) do
        if cal and cal[ev.key] then
            for _, o in ipairs(cal[ev.key]) do
                if o[2] >= today then out[#out + 1] = { def = ev, start = o[1], stop = o[2], source = "calendar" } end
            end
        end
        for _, d in ipairs(ev.dates or {}) do
            local s = parseDay(d)
            local inWindow = cal and s and s >= cal.from and s <= cal.to
            -- inside the window the calendar read, the calendar is right (also when it has no such event)
            if s and not inWindow and s + ev.days - 1 >= today then
                out[#out + 1] = { def = ev, start = s, stop = s + ev.days - 1, source = "fallback" }
            end
        end
    end
    table.sort(out, function(a, b) return a.start < b.start end)
    return out
end

---------------------------------------------------------------------------------------------------
-- Building the outlook
---------------------------------------------------------------------------------------------------
local function settings() return ns.db.settings end

-- All recipes to consider: learned ones on any character of the account, then the listed ones (Data/
-- Outlook.lua) for products none of them makes. { name, out, q, mats = { [id] = count }, listed }
local function allRecipes()
    local list, outputs = {}, {}
    local function addLearned(r)
        if r and r.o and r.m and not outputs[r.o .. ":" .. (r.n or "")] then
            outputs[r.o .. ":" .. (r.n or "")] = true
            outputs[r.o] = true
            list[#list + 1] = { name = r.n, out = r.o, q = r.q or 1, mats = r.m }
        end
    end
    for _, r in pairs(ns.db.recipes or {}) do addLearned(r) end
    for _, r in pairs(ns.char and ns.char.recipes or {}) do addLearned(r) end
    for _, c in ipairs(DATA.recipes) do
        local out = ns.Names.Resolve(c[1])
        if out and not outputs[out] then
            local mats, ok = {}, true
            for _, m in ipairs(c[3]) do
                local id = ns.Names.Resolve(m[1])
                if not id then ok = false break end
                mats[id] = (mats[id] or 0) + m[2]
            end
            if ok then list[#list + 1] = { name = ns.Names.Label(c[1]), out = out, q = c[2], mats = mats, listed = true } end
        end
    end
    return list
end

-- reagent itemID -> { { recipe, perCraft, margin, outTrend } } for recipes that pay.
local function craftDemand()
    local uses = {}
    for _, r in ipairs(allRecipes()) do
        local cost, priced = 0, true
        for id, n in pairs(r.mats) do
            local unit = ns.Prices.Cost(id)
            if not unit then priced = false break end
            cost = cost + unit * n
        end
        local out = ns.Prices.Get(r.out)
        if priced and out and out.market and (out.days >= 2 or (out.qty or 0) > 0) then
            local value = out.market * (1 - ns.Prices.AH_CUT) * (r.q or 1)
            local margin = value - cost
            if margin > 0 then
                for id, n in pairs(r.mats) do
                    uses[id] = uses[id] or {}
                    table.insert(uses[id], { recipe = r, perCraft = n, margin = margin, outTrend = out.trend })
                end
            end
        end
    end
    return uses
end

local function refMap(list, fn)
    local map = {}
    for _, entry in ipairs(list) do
        local id = ns.Names.Resolve(fn and fn(entry) or entry)
        if id then map[id] = entry end
    end
    return map
end

-- Fixed vendor price for an item: one you've seen at a merchant, else a reported one.
-- Returns price, source text.
function Outlook.Cap(itemID, caps)
    local seen = ns.Items.VendorBuy(itemID)
    if seen then return seen, "you saw it at a merchant" end
    local c = (caps or refMap(DATA.caps, function(e) return e[1] end))[itemID]
    if c then return c[2], "reported by " .. c[3] .. "; visit the vendor to confirm" end
    return nil
end

local function pctText(x) return string.format("%+d%%", math.floor(x * 100 + (x >= 0 and 0.5 or -0.5))) end

-- One item's outlook, or nil when nothing points up. ctx: the shared lookups from Outlook.Build.
function Outlook.Evaluate(id, ctx)
    local p = ns.Prices.Get(id)
    if not p or not p.min or (p.qty or 0) <= 0 then return nil end   -- nothing on sale to buy
    local now = p.min
    local row = { id = id, now = now, qty = p.qty, score = 0, reasons = {}, warnings = {}, kinds = {} }
    local function reason(kind, weight, text)
        row.score = row.score + weight
        row.kinds[kind] = true
        table.insert(weight >= 0 and row.reasons or row.warnings, { kind = kind, text = text, weight = weight })
    end

    local long, longDays = ns.Prices.LongRun(id)
    row.long = longDays >= 3 and long or nil

    -- crafting demand
    local uses = ctx.craft[id]
    if uses then
        table.sort(uses, function(a, b) return a.margin / a.perCraft > b.margin / b.perCraft end)
        local u = uses[1]
        local name = u.recipe.name or ns.Items.Name(u.recipe.out)
        row.ceiling = now + math.floor(u.margin / u.perCraft)
        local headroom = row.ceiling / now - 1
        local text = string.format("Goes into %s (%d per craft), which sells for %s over its materials%s",
            name, u.perCraft, ns.money(math.floor(u.margin)), u.recipe.listed and " (recipe from Wowhead's Forever database)" or "")
        -- a thin margin is a weak reason: crafters can't pay much more than today
        local weight = headroom >= 0.15 and 2 or 1
        if u.outTrend and u.outTrend >= 0.05 and (p.trend or 0) < u.outTrend then
            text = text .. string.format("; %s is up %s in 3 days and this hasn't followed yet", name, pctText(u.outTrend))
            weight = weight + 1
        end
        if #uses > 1 then text = text .. string.format(" (and %d more profitable crafts)", #uses - 1) end
        text = text .. string.format(". Crafters can pay up to %s (%s) before it stops paying.", ns.money(row.ceiling),
            pctText(headroom))
        reason("craft", weight, text)
    end

    -- own history
    -- cheap only counts while it isn't still falling: a sliding price is cheap for a reason
    if row.long and longDays >= 7 and not (p.trend and p.trend <= -0.10) then
        local under = 1 - now / row.long
        if under >= 0.15 then
            reason("cheap", under >= 0.30 and 3 or 2, string.format("%s under its 30-day level (%s, %d days of prices).",
                pctText(-under):sub(2), ns.money(row.long), longDays))
        end
    end
    if p.trend and p.days >= 4 then
        if p.trend >= 0.10 then
            reason("rising", 1, string.format("Rising: %s over the last 3 days.", pctText(p.trend)))
        elseif p.trend <= -0.10 then
            reason("falling", -1, string.format("Falling: %s over the last 3 days.", pctText(p.trend)))
        end
    end
    local supplyNow, supplyUsual = ns.Prices.Supply(id)
    if supplyNow and supplyUsual and supplyUsual >= 5 and supplyNow < supplyUsual * 0.6 then
        reason("supply", 1.5, string.format("Supply down: %d on sale at the last scan, usually %d.", supplyNow, supplyUsual))
    end
    local ratio, cheap, dear, spread = ns.Prices.WeekCycle(id)
    if ratio and spread >= 0.10 then
        local w = ns.Prices.Weekday(ctx.today)
        if ratio[w] and ratio[w] <= ratio[cheap] + 0.02 then
            reason("weekly", 1, string.format("Usually cheapest on %s and %s dearer on %s (your scans, UTC days).",
                ns.Prices.WEEKDAYS[cheap], pctText(spread):sub(2), ns.Prices.WEEKDAYS[dear]))
        end
    end

    -- events
    for _, o in ipairs(ctx.events[id] or {}) do
        local inDays = o.start - ctx.today
        local when = string.format("%s %s-%s", o.def.name, dateText(o.start), dateText(o.stop))
        local src = o.source == "calendar" and "in-game calendar" or "published holiday dates"
        if inDays > 0 then
            reason("event", 2, string.format("%s, in %d days (%s). %s", when, inDays, src, o.def.why))
        else
            reason("event", 1, string.format("%s is on now (%s): sell into it. %s", when, src, o.def.why))
        end
    end

    -- raid consumable (supports other reasons, isn't one by itself)
    if ctx.raid[id] then
        reason("raid", 0.5, "Raid consumable: used up every week since the raids opened (" .. DATA.raidSince .. ").")
    end

    -- published forecast
    local fc = ctx.forecast[id]
    local fcPct
    if fc and ctx.forecastLive then
        local F = DATA.forecasts
        local text = string.format("%s expected %s over the 4 weeks from %s on %s.", F.source,
            pctText(fc[2] / 100), F.date, F.realm)
        if fc[2] > 0 then
            fcPct = fc[2] / 100
            reason("forecast", 1, text)
        else
            reason("forecast", -1, text)
        end
    end

    -- fixed vendor price
    local cap, capSrc = Outlook.Cap(id, ctx.caps)
    if cap then
        if now >= cap * 0.9 then
            reason("cap", -3, string.format("A vendor sells it for %s (%s): little room to rise.", ns.money(cap), capSrc))
        else
            row.warnings[#row.warnings + 1] = { kind = "cap", weight = 0,
                text = string.format("Can't go much past %s: a vendor sells it at that price (%s).", ns.money(cap), capSrc) }
        end
        row.cap = cap
    end

    if row.score < MIN_SCORE or #row.reasons == 0 then return nil end
    -- only the raid note isn't enough
    if #row.reasons == 1 and row.reasons[1].kind == "raid" then return nil end

    -- target: back to its usual level, or the tracker's figure, else what crafters can pay; never past a
    -- vendor's price
    local target = row.long
    if fcPct then target = math.max(target or 0, math.floor(now * (1 + fcPct))) end
    if (not target or target <= now) and row.ceiling then target = row.ceiling end
    if cap and target then target = math.min(target, cap) end
    if target and target > now then
        row.target = target
        row.gain = target * (1 - ns.Prices.AH_CUT) / now - 1
    end
    return row
end

-- All rows, best first. Cached until prices, recipes or the calendar change.
local cache
function Outlook.Invalidate() cache = nil end

function Outlook.Build()
    local today = ns.today()
    local minPrice = settings().outlookMinPrice or 0
    if cache and cache.day == today and cache.minPrice == minPrice then return cache end
    local expires = parseDay(DATA.forecasts.expires)
    local ctx = {
        today = today,
        craft = craftDemand(),
        raid = refMap(DATA.raid),
        forecast = refMap(DATA.forecasts.items, function(e) return e[1] end),
        forecastLive = expires and today <= expires,
        caps = refMap(DATA.caps, function(e) return e[1] end),
        events = {},
    }
    for _, o in ipairs(Outlook.Events(today)) do
        if o.start - today <= LEAD_DAYS then
            for _, ref in ipairs(o.def.items) do
                local id = ns.Names.Resolve(ref)
                if id then
                    ctx.events[id] = ctx.events[id] or {}
                    table.insert(ctx.events[id], o)
                end
            end
        end
    end
    local hidden = ns.realm.outlookHide
    local rows = {}
    -- items with fewer than 3 days of prices can only qualify through the data above: skip the rest
    -- without working out their history (a full price database has thousands of items)
    local function enoughHistory(e)
        local n = 0
        for _ in pairs(e.d or {}) do
            n = n + 1
            if n >= 3 then return true end
        end
        return false
    end
    for id, e in pairs(ns.realm.prices) do
        local mapped = ctx.craft[id] or ctx.events[id] or ctx.forecast[id]
        if not (hidden[id] and hidden[id] > today) and (mapped or enoughHistory(e)) then
            local row = Outlook.Evaluate(id, ctx)
            if row and row.now >= minPrice then rows[#rows + 1] = row end
        end
    end
    table.sort(rows, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return (a.gain or 0) > (b.gain or 0)
    end)
    rows.day, rows.minPrice = today, minPrice
    cache = rows
    return rows
end

function Outlook.Filtered(kind)
    local rows = Outlook.Build()
    if not kind or kind == "all" then return ns.copy(rows) end
    local out = {}
    for _, r in ipairs(rows) do if r.kinds[kind] then out[#out + 1] = r end end
    return out
end

-- The row for an item if the outlook was already built (tooltips: never builds it).
function Outlook.Peek(id)
    if not cache then return nil end
    for _, r in ipairs(cache) do if r.id == id then return r end end
end

function Outlook.Find(id)
    for _, r in ipairs(Outlook.Build()) do if r.id == id then return r end end
end

function Outlook.Hide(id)
    ns.realm.outlookHide[id] = ns.today() + HIDE_DAYS
    Outlook.Invalidate()
    ns.emit("OUTLOOK_CHANGED")
end

local invalidateSoon = ns.debounce(1, function()
    Outlook.Invalidate()
    ns.emit("OUTLOOK_CHANGED")
end)
ns.listen("PRICES_UPDATED", invalidateSoon)
ns.listen("RECIPES_UPDATED", invalidateSoon)
ns.listen("VENDOR_FLIPS", invalidateSoon)

---------------------------------------------------------------------------------------------------
-- Investments
---------------------------------------------------------------------------------------------------
-- A Buy target for an outlook row: at most `qty` units, only near today's cheapest price.
function Outlook.Target(row, qty)
    local maxUnit = math.floor(row.now * 1.05)
    if row.target then maxUnit = math.min(maxUnit, math.floor(row.target * (1 - ns.Prices.AH_CUT))) end
    if row.cap then maxUnit = math.min(maxUnit, row.cap - 1) end
    return {
        itemID = row.id, maxUnit = math.max(1, maxUnit), want = qty, source = "outlook",
        onBought = function(_, n, spent) Outlook.Record(row.id, n, spent) end,
    }
end

function Outlook.Record(itemID, qty, spent)
    if not qty or qty <= 0 then return end
    local inv = ns.realm.invest[itemID] or { qty = 0, cost = 0, t = time() }
    inv.qty = inv.qty + qty
    inv.cost = inv.cost + (spent or 0)
    ns.realm.invest[itemID] = inv
    ns.emit("INVEST_CHANGED")
end

function Outlook.Forget(itemID)
    ns.realm.invest[itemID] = nil
    ns.emit("INVEST_CHANGED")
end

-- { { id, qty, cost, avg, worth (per unit now), value, profit } }, totals { cost, value, profit, realized }
function Outlook.Investments()
    local list, cost, value = {}, 0, 0
    for id, inv in pairs(ns.realm.invest) do
        local worth = ns.Prices.Worth(id)
        local v = worth and worth * inv.qty or nil
        list[#list + 1] = { id = id, qty = inv.qty, cost = inv.cost, avg = inv.cost / math.max(inv.qty, 1),
                            worth = worth, value = v, profit = v and (v - inv.cost) or nil }
        cost = cost + inv.cost
        value = value + (v or inv.cost)
    end
    table.sort(list, function(a, b) return (a.profit or 0) > (b.profit or 0) end)
    return list, { cost = cost, value = value, profit = value - cost, realized = ns.realm.investRealized or 0 }
end

-- A sale logged from mail closes (part of) an investment.
ns.listen("SALE_LOGGED", function(entry)
    if entry.kind ~= "sold" or not entry.id then return end
    local inv = ns.realm.invest[entry.id]
    if not inv or inv.qty <= 0 then return end
    local n = math.min(entry.qty or 1, inv.qty)
    local avg = inv.cost / inv.qty
    local proceeds = (entry.gold or 0) * n / math.max(entry.qty or 1, 1)
    ns.realm.investRealized = (ns.realm.investRealized or 0) + proceeds - avg * n
    inv.qty = inv.qty - n
    inv.cost = inv.cost - avg * n
    if inv.qty <= 0 then ns.realm.invest[entry.id] = nil end
    ns.emit("INVEST_CHANGED")
end)

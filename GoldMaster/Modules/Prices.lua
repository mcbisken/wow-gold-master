-- Price database, per realm and faction.
--   prices[itemID] = { m = cheapest buyout per unit at the last scan, q = units on sale, t = when,
--                      d = { [day] = cheapest price seen that day },
--                      qd = { [day] = units on sale at that day's last full scan } (added in 1.1) }
-- "Market value" is the median of the daily minimums over the last 14 days: one cheap lure listing or
-- one empty day doesn't move it much.
local _, ns = ...
local Prices = {}
ns.Prices = Prices

local KEEP_DAYS = 30
local MARKET_DAYS = 14
local AH_CUT = 0.05
Prices.AH_CUT = AH_CUT

local function db() return ns.realm and ns.realm.prices end

local function median(list)
    local n = #list
    if n == 0 then return nil end
    table.sort(list)
    if n % 2 == 1 then return list[(n + 1) / 2] end
    return math.floor((list[n / 2] + list[n / 2 + 1]) / 2 + 0.5)
end

local function prune(entry, today)
    for _, field in ipairs({ "d", "qd" }) do
        local t = entry[field]
        if t then
            for day in pairs(t) do
                if day < today - KEEP_DAYS then t[day] = nil end
            end
        end
    end
end

local function touch(itemID, minPrice, qty, t)
    local prices = db()
    local e = prices[itemID]
    if not e then
        e = { d = {} }
        prices[itemID] = e
        Prices.version = (Prices.version or 0) + 1   -- a new item: lists built from the database are stale
    end
    e.d = e.d or {}
    e.m, e.q, e.t = minPrice, qty, t
    if minPrice and minPrice > 0 then
        local day = math.floor(t / 86400)
        local old = e.d[day]
        if not old or minPrice < old then e.d[day] = minPrice end
    end
    return e
end

-- A complete scan: seen = itemID -> { min, qty }. Items listed before but missing now are marked as not
-- on sale (their history stays). Returns how many items were stored.
function Prices.CommitScan(seen, t)
    t = t or time()
    local prices, today, n = db(), math.floor(t / 86400), 0
    for itemID, s in pairs(seen) do
        local e = touch(itemID, s.min, s.qty, t)
        e.qd = e.qd or {}
        e.qd[today] = s.qty or 0
        n = n + 1
    end
    for itemID, e in pairs(prices) do
        if not seen[itemID] then
            e.q = 0
            e.qd = e.qd or {}
            e.qd[today] = 0
        end
        prune(e, today)
    end
    ns.realm.lastScan = t
    ns.realm.lastScanItems = n
    ns.realm.scans = (ns.realm.scans or 0) + 1
    Prices.version = (Prices.version or 0) + 1
    ns.emit("PRICES_UPDATED")
    return n
end

-- A live search for one item: the price right now. Doesn't lower the day's minimum for our own listings
-- (callers pass the cheapest price of other sellers).
function Prices.Live(itemID, minPrice, qty)
    if not itemID then return end
    if not minPrice then
        local e = db()[itemID]
        if e then e.q, e.t = 0, time() end
        return
    end
    touch(itemID, minPrice, qty, time())
    ns.emit("PRICE_LIVE", itemID)
end

-- { min, market, qty, t, days, trend } or nil when the item was never seen on the auction house.
function Prices.Get(itemID)
    local e = itemID and db() and db()[itemID]
    if not e then return nil end
    local today = ns.today()
    local values, recent, older = {}, {}, {}
    for day, v in pairs(e.d or {}) do
        if day > today - MARKET_DAYS then
            values[#values + 1] = v
            if day > today - 3 then recent[#recent + 1] = v else older[#older + 1] = v end
        end
    end
    local market = median(values) or e.m
    local trend
    local r, o = median(recent), median(older)
    if r and o and o > 0 then trend = (r - o) / o end
    return { min = e.m, market = market, qty = e.q or 0, t = e.t, days = #values, trend = trend }
end

-- Median of the daily minimums over the last `days` days (default 30): the item's longer-run level.
-- Returns price, number of days.
function Prices.LongRun(itemID, days)
    local e = itemID and db() and db()[itemID]
    if not e or not e.d then return nil, 0 end
    local today, values = ns.today(), {}
    for day, v in pairs(e.d) do
        if day > today - (days or KEEP_DAYS) then values[#values + 1] = v end
    end
    return median(values), #values
end

-- Units on sale at the last full scan against the median of the days before.
-- Returns now, usual, days (nil when there are fewer than 4 earlier days).
function Prices.Supply(itemID)
    local e = itemID and db() and db()[itemID]
    if not e or not e.qd then return nil end
    local last
    for day in pairs(e.qd) do if not last or day > last then last = day end end
    if not last then return nil end
    local before = {}
    for day, q in pairs(e.qd) do
        if day < last and day >= last - 14 then before[#before + 1] = q end
    end
    if #before < 4 then return nil end
    return e.qd[last], median(before), #before
end

-- 1970-01-01 was a Thursday; day 0 -> 4 (1 = Monday ... 7 = Sunday).
function Prices.Weekday(day) return (day + 3) % 7 + 1 end
Prices.WEEKDAYS = { "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" }

-- The item's weekly rhythm from at least 14 days of daily minimums: each weekday's average price against
-- the item's median. Returns { [weekday] = ratio }, cheapest weekday, dearest weekday, spread
-- (dearest / cheapest - 1), or nil.
function Prices.WeekCycle(itemID)
    local e = itemID and db() and db()[itemID]
    if not e or not e.d then return nil end
    local values, n = {}, 0
    for _, v in pairs(e.d) do values[#values + 1] = v; n = n + 1 end
    if n < 14 then return nil end
    local mid = median(values)
    if not mid or mid <= 0 then return nil end
    local sum, count = {}, {}
    for day, v in pairs(e.d) do
        local w = Prices.Weekday(day)
        sum[w] = (sum[w] or 0) + v / mid
        count[w] = (count[w] or 0) + 1
    end
    local ratio, cheap, dear = {}, nil, nil
    for w = 1, 7 do
        if count[w] and count[w] >= 2 then
            ratio[w] = sum[w] / count[w]
            if not cheap or ratio[w] < ratio[cheap] then cheap = w end
            if not dear or ratio[w] > ratio[dear] then dear = w end
        end
    end
    if not cheap or cheap == dear then return nil end
    return ratio, cheap, dear, ratio[dear] / ratio[cheap] - 1
end

function Prices.Market(itemID)
    local p = Prices.Get(itemID)
    return p and p.market
end

function Prices.Min(itemID)
    local p = Prices.Get(itemID)
    return p and p.q and p.q > 0 and p.min or nil
end

-- Average value of disenchanting one item, at market prices after the auction house cut.
-- Returns value, outcomes (nil when it can't be disenchanted or a material has no price).
function Prices.DisenchantValue(itemID)
    local name, _, quality, ilvl, _, classID = ns.Items.Info(itemID)
    if not name then return nil end
    local outcomes = ns.DisenchantOutcomes(quality, ilvl, classID)
    if not outcomes then return nil end
    local total = 0
    for _, o in ipairs(outcomes) do
        local price = Prices.Market(o[1])
        if not price then
            if o[2] >= 0.5 then return nil end  -- the main result has no price: no estimate
            price = 0
        end
        total = total + price * o[2] * o[3]
    end
    return math.floor(total * (1 - AH_CUT) + 0.5), outcomes
end

-- Whether this character can disenchant: knows Enchanting (skill line 333), and the option is on.
function Prices.CanDisenchant()
    if not (ns.db and ns.db.settings.includeDisenchant) then return false end
    if ns.charInfo and ns.charInfo.enchanter ~= nil then return ns.charInfo.enchanter end
    return false
end

local function checkEnchanting()
    local known = false
    for _, index in ipairs({ GetProfessions() }) do
        if index then
            local name, _, _, _, _, _, skillLine = GetProfessionInfo(index)
            if skillLine == 333 or name == "Enchanting" then known = true end
        end
    end
    ns.charInfo.enchanter = known
end
ns.listen("LOGIN", function() ns.safe(checkEnchanting) end)
ns.on("SKILL_LINES_CHANGED", function() if ns.charInfo then ns.safe(checkEnchanting) end end)

-- What one is worth to the player: the best of selling on the auction house (after the cut), selling
-- to a vendor, or disenchanting (enchanters only). Returns value, source ("ah", "vendor", "de").
function Prices.Worth(itemID)
    local best, source = 0, nil
    local market = Prices.Market(itemID)
    if market then best, source = math.floor(market * (1 - AH_CUT)), "ah" end
    local vendor = ns.Items.VendorSell(itemID)
    if vendor and vendor > best then best, source = vendor, "vendor" end
    if Prices.CanDisenchant() then
        local de = Prices.DisenchantValue(itemID)
        if de and de > best then best, source = de, "de" end
    end
    if not source then return nil end
    return best, source
end

-- How much cheaper it is to buy from a vendor than on the auction house, for crafting costs.
-- Returns price per unit, source ("vendor", "ah").
function Prices.Cost(itemID)
    local vendor = ns.Items.VendorBuy(itemID)
    local ah = Prices.Min(itemID) or Prices.Market(itemID)
    if vendor and (not ah or vendor <= ah) then return vendor, "vendor" end
    if ah then return ah, "ah" end
    return nil
end

-- Daily minimums, oldest first, for charts: { { day, price }, ... }
function Prices.History(itemID)
    local e = db() and db()[itemID]
    local out = {}
    if not e or not e.d then return out end
    for day, v in pairs(e.d) do out[#out + 1] = { day, v } end
    table.sort(out, function(a, b) return a[1] < b[1] end)
    return out
end

function Prices.Count()
    local n = 0
    for _ in pairs(db() or {}) do n = n + 1 end
    return n
end

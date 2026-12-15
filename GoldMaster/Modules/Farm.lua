-- Farm tracker: a session counts the gold you loot and the items that land in your bags (from bag
-- counts, so it works in any language), values the items at your realm's prices, and gives the real
-- gold per hour. Sessions are saved per zone, so the Farming tab can rank the farms you actually ran.
-- Items that arrive while a merchant, the mailbox, the auction house, a trade or the bank is open don't
-- count as loot.
local _, ns = ...
local Farm = {}
ns.Farm = Farm

Farm.session = nil
local snapshot
local MAX_SESSIONS = 100

local function excluded()
    local L = ns.Ledger
    return L.IsOpen("ah") or L.IsOpen("merchant") or L.IsOpen("mail") or L.IsOpen("trade") or Farm.bankOpen
end

local function zone()
    return GetRealZoneText() or GetZoneText() or "?"
end

function Farm.Find(key)
    for _, f in ipairs(ns.FARMS) do if f.key == key then return f end end
end

-- The farm a session in this zone most likely is: the only guide farm in the zone, if there's one.
local function guessFarm(z)
    local found
    for _, f in ipairs(ns.FARMS) do
        if f.zone == z and f.kind ~= "weekly" then
            if found then return nil end
            found = f
        end
    end
    return found and found.key
end

-- farmKey (optional): the guide farm this session is for, so its gold per hour is credited to it.
function Farm.Start(farmKey)
    if Farm.session then Farm.Stop() end
    local z = zone()
    if farmKey and not Farm.Find(farmKey) then farmKey = nil end
    Farm.session = { start = time(), zone = z, money = 0, items = {}, zones = {}, farm = farmKey or guessFarm(z) }
    snapshot = ns.Items.BagCounts()
    local f = Farm.session.farm and Farm.Find(Farm.session.farm)
    ns.print("Farm session started%s in %s.", f and (": " .. f.name) or "", z)
    ns.emit("FARM_STATE", true)
end

-- Which guide farm the running session counts for (nil: none, by zone only).
function Farm.SetFarm(farmKey)
    if not Farm.session then return end
    Farm.session.farm = farmKey and Farm.Find(farmKey) and farmKey or nil
    ns.emit("FARM_UPDATE")
end

-- { duration (s), money, itemValue, total, gph, items = { {id, qty, value} } }
function Farm.Summary(s)
    s = s or Farm.session
    if not s then return nil end
    local duration = (s.stop or time()) - s.start
    local itemValue, items = 0, {}
    for id, qty in pairs(s.items) do
        local worth = ns.Prices.Worth(id) or 0
        itemValue = itemValue + worth * qty
        items[#items + 1] = { id = id, qty = qty, value = worth * qty }
    end
    table.sort(items, function(a, b) return a.value > b.value end)
    local total = s.money + itemValue
    local hours = math.max(duration / 3600, 1 / 60)
    return { duration = duration, money = s.money, itemValue = itemValue, total = total,
             gph = total / hours, items = items, zone = s.zone, farm = s.farm }
end

function Farm.Stop()
    local s = Farm.session
    if not s then return end
    s.stop = time()
    local sum = Farm.Summary(s)
    Farm.session = nil
    snapshot = nil
    if sum.duration >= 60 then
        local list = ns.realm.farm.sessions
        list[#list + 1] = { start = s.start, stop = s.stop, zone = s.zone, farm = s.farm, money = s.money,
                            items = s.items, value = math.floor(sum.total), gph = math.floor(sum.gph) }
        while #list > MAX_SESSIONS do table.remove(list, 1) end
    end
    ns.print("Farm session over: %s in %d min (%s per hour).", ns.money(sum.total), math.floor(sum.duration / 60),
        ns.money(sum.gph))
    ns.emit("FARM_STATE", false)
end

function Farm.Toggle()
    if Farm.session then Farm.Stop() else Farm.Start() end
end

local function bagsChanged()
    if not Farm.session then return end
    local now = ns.Items.BagCounts()
    if snapshot and not excluded() then
        for id, n in pairs(now) do
            local gained = n - (snapshot[id] or 0)
            if gained > 0 then
                Farm.session.items[id] = (Farm.session.items[id] or 0) + gained
            end
        end
        ns.emit("FARM_UPDATE")
    end
    snapshot = now
end

ns.on("BAG_UPDATE_DELAYED", bagsChanged)

ns.listen("MONEY", function(delta, src)
    if Farm.session and delta > 0 and (src == "loot" or src == "other") then
        Farm.session.money = Farm.session.money + delta
        ns.emit("FARM_UPDATE")
    end
end)

ns.on("BANKFRAME_OPENED", function() Farm.bankOpen = true end)
ns.on("BANKFRAME_CLOSED", function() Farm.bankOpen = false; if Farm.session then snapshot = ns.Items.BagCounts() end end)

ns.on("ZONE_CHANGED_NEW_AREA", function()
    if Farm.session then Farm.session.zones[zone()] = true end
end)

local function addSession(acc, s)
    acc.sessions = acc.sessions + 1
    acc.seconds = acc.seconds + (s.stop - s.start)
    acc.value = acc.value + s.value
    acc.best = math.max(acc.best, s.gph or 0)
end

local function finish(acc)
    acc.gph = acc.value / math.max(acc.seconds / 3600, 1 / 60)
    return acc
end

-- Measured gold per hour by zone: zone -> { sessions, gph (average weighted by time), best }
function Farm.ByZone()
    local out = {}
    for _, s in ipairs(ns.realm.farm.sessions) do
        out[s.zone] = out[s.zone] or { sessions = 0, seconds = 0, value = 0, best = 0 }
        addSession(out[s.zone], s)
    end
    for _, z in pairs(out) do finish(z) end
    return out
end

-- Measured gold per hour for one guide farm: sessions started for it, or else (marked byZone) sessions
-- in its zone that weren't tied to any farm.
function Farm.Measured(f)
    local own = { sessions = 0, seconds = 0, value = 0, best = 0 }
    local zoneOnly = { sessions = 0, seconds = 0, value = 0, best = 0, byZone = true }
    for _, s in ipairs(ns.realm.farm.sessions) do
        if s.farm == f.key then
            addSession(own, s)
        elseif not s.farm and s.zone == f.zone then
            addSession(zoneOnly, s)
        end
    end
    if own.sessions > 0 then return finish(own) end
    if zoneOnly.sessions > 0 then return finish(zoneOnly) end
    return nil
end

local GOLD = 10000

-- The guide's quoted figures for a farm, summed up: { lo, hi, mid (median of the sources' midpoints, in
-- copper), timed (true if any figure is more than a bare claim: timed, player-reported or modelled), weekly }.
function Farm.GuideRange(f)
    local list = f.gph or f.weekly
    if not list or #list == 0 then return nil end
    local lo, hi, mids, timed = math.huge, 0, {}, false
    for _, g in ipairs(list) do
        lo = math.min(lo, g[1])
        hi = math.max(hi, g[2])
        mids[#mids + 1] = (g[1] + g[2]) / 2
        if g[4] ~= "claim" then timed = true end   -- something more than a bare claim
    end
    table.sort(mids)
    local n = #mids
    local mid = n % 2 == 1 and mids[(n + 1) / 2] or (mids[n / 2] + mids[n / 2 + 1]) / 2
    return { lo = lo * GOLD, hi = hi * GOLD, mid = mid * GOLD, timed = timed, weekly = f.weekly ~= nil }
end

-- Gold per hour from the farm's drop model at your prices (what you'd get selling the named drops),
-- or nil without a model. Returns copper per hour, { {id or ref, per hour, value per hour} }, unpriced.
function Farm.Estimate(f)
    local m = f.model
    if not m then return nil end
    local total, lines, unpriced = 0, {}, 0
    for _, d in ipairs(m.drops) do
        local ref, chance, count = d[1], d[2], d[3] or 1
        local perHour = m.rate * chance * count
        local id = ns.Names.Resolve(ref)
        local worth = id and ns.Prices.Worth(id)
        if worth then
            total = total + perHour * worth
        else
            unpriced = unpriced + 1
        end
        lines[#lines + 1] = { ref = ref, id = id, perHour = perHour, value = worth and perHour * worth or nil }
    end
    if unpriced == #m.drops then return nil, lines, unpriced end
    return math.floor(total), lines, unpriced
end

-- The farm guide's tabs, in order. A farm is in its kind's tab, the tabs in its `also` list, and
-- Levelling when its level starts under 50.
Farm.CATEGORIES = {
    { key = "all", label = "All", tip = "Every farm, the best first." },
    { key = "mobs", label = "Mob kills", tip = "Kill mobs for their drops: cloth, essences, buff parts." },
    { key = "skinning", label = "Skinning", tip = "Skin beasts and dragonkin. Needs Skinning." },
    { key = "gathering", label = "Gathering", tip = "Herbalism, Mining and Fishing routes." },
    { key = "dungeon", label = "Dungeons", tip = "Solo or small-group dungeon runs. Entries are capped at 5 an hour." },
    { key = "levelling", label = "Levelling", tip = "Farms under level 50, to make gold while you level." },
    { key = "weekly", label = "Weekly", tip = "Cooldowns and weekly rewards, in gold per week." },
}

local KIND_LABEL = { mobs = "Mobs", skinning = "Skinning", gathering = "Gathering", dungeon = "Dungeon", weekly = "Weekly" }

-- What kind of farm it is, for lists: the gathering profession, or the kind.
function Farm.KindLabel(f)
    return f.prof or KIND_LABEL[f.kind] or f.kind
end

function Farm.InCategory(f, cat)
    if not cat or cat == "all" then return true end
    if f.kind == cat then return true end
    for _, k in ipairs(f.also or {}) do if k == cat then return true end end
    if cat == "levelling" and f.kind ~= "weekly" then   -- cooldowns aren't farmed while levelling
        local lvl = tonumber(tostring(f.level):match("%d+"))
        return lvl ~= nil and lvl < 50
    end
    return false
end

-- How many farms each tab has: key -> count.
function Farm.Counts()
    local out = {}
    for _, c in ipairs(Farm.CATEGORIES) do
        local n = 0
        for _, f in ipairs(ns.FARMS) do if Farm.InCategory(f, c.key) then n = n + 1 end end
        out[c.key] = n
    end
    return out
end

-- The farm guide, each farm valued at today's prices: { farm, items = { {ref, id, worth, qty} }, best,
-- avg, range (guide), estimate (at your prices), measured }. cat: a Farm.CATEGORIES key (nil: all).
-- Farms you measured rank first, then by the best number known for them; weekly farms go last.
function Farm.Guide(cat)
    local out = {}
    for _, f in ipairs(ns.FARMS) do
        if Farm.InCategory(f, cat) then
            local sum, priced, items, best = 0, 0, {}, 0
            for _, ref in ipairs(f.items or {}) do
                local id = ns.Names.Resolve(ref)
                local worth = id and ns.Prices.Worth(id)
                local p = id and ns.Prices.Get(id)
                items[#items + 1] = { ref = ref, id = id, worth = worth, qty = p and p.qty or 0 }
                if worth then
                    sum, priced = sum + worth, priced + 1
                    best = math.max(best, worth)
                end
            end
            out[#out + 1] = {
                farm = f, items = items, avg = priced > 0 and sum / priced or nil, best = best > 0 and best or nil,
                range = Farm.GuideRange(f), estimate = Farm.Estimate(f), measured = Farm.Measured(f),
            }
        end
    end
    local function score(e)
        if e.farm.kind == "weekly" then return -1 end
        if e.measured then return 1e12 + e.measured.gph end
        return math.max(e.estimate or 0, e.range and e.range.mid or 0)
    end
    table.sort(out, function(a, b)
        local sa, sb = score(a), score(b)
        if sa ~= sb then return sa > sb end
        return a.farm.name < b.farm.name
    end)
    return out
end

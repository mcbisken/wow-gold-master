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

function Farm.Start()
    Farm.session = { start = time(), zone = zone(), money = 0, items = {}, zones = {} }
    snapshot = ns.Items.BagCounts()
    ns.print("Farm session started in %s.", Farm.session.zone)
    ns.emit("FARM_STATE", true)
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
             gph = total / hours, items = items, zone = s.zone }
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
        list[#list + 1] = { start = s.start, stop = s.stop, zone = s.zone, money = s.money, items = s.items,
                            value = math.floor(sum.total), gph = math.floor(sum.gph) }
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

-- Measured gold per hour by zone: zone -> { sessions, gph (average weighted by time), best }
function Farm.ByZone()
    local out = {}
    for _, s in ipairs(ns.realm.farm.sessions) do
        local z = out[s.zone] or { sessions = 0, seconds = 0, value = 0, best = 0 }
        z.sessions = z.sessions + 1
        z.seconds = z.seconds + (s.stop - s.start)
        z.value = z.value + s.value
        z.best = math.max(z.best, s.gph or 0)
        out[s.zone] = z
    end
    for _, z in pairs(out) do
        z.gph = z.value / math.max(z.seconds / 3600, 1 / 60)
    end
    return out
end

-- The farm guide, each farm valued at today's prices: average worth of its listed drops and how many
-- of them are on sale (a hint of demand), plus your measured gold per hour in that zone.
function Farm.Guide()
    local zones = Farm.ByZone()
    local out = {}
    for _, f in ipairs(ns.FARMS) do
        local sum, priced, items = 0, 0, {}
        for _, id in ipairs(f.items) do
            local worth = ns.Prices.Worth(id)
            local p = ns.Prices.Get(id)
            items[#items + 1] = { id = id, worth = worth, qty = p and p.qty or 0 }
            if worth then sum = sum + worth; priced = priced + 1 end
        end
        out[#out + 1] = {
            farm = f, items = items, avg = priced > 0 and sum / priced or nil, best = nil,
            measured = zones[f.zone],
        }
        local best = 0
        for _, it in ipairs(items) do if it.worth and it.worth > best then best = it.worth end end
        out[#out].best = best > 0 and best or nil
    end
    table.sort(out, function(a, b)
        local ma, mb = a.measured and a.measured.gph or -1, b.measured and b.measured.gph or -1
        if ma ~= mb then return ma > mb end
        return (a.avg or 0) > (b.avg or 0)
    end)
    return out
end

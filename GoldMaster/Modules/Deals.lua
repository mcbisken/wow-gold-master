-- Deal finder: after a scan, every item listed below what it is worth.
--   vendor  cheaper than a vendor pays for it: buy, sell to a vendor, guaranteed profit
--   flip    far below its market value (needs a few days of price history): buy and relist
--   de      gear whose disenchant materials are worth more than its price (an average: can lose)
local _, ns = ...
local Deals = {}
ns.Deals = Deals

Deals.list = {}
Deals.skipped = {}         -- itemID -> true for this session
Deals.lastSeen = nil       -- the last scan's itemID -> { min, qty }

local KIND_LABEL = { vendor = "Vendor", flip = "Flip", de = "Disenchant" }
Deals.KIND_LABEL = KIND_LABEL

local function settings() return ns.db.settings end

-- The deal for one item at price `min`, or nil.
function Deals.Evaluate(itemID, min, qty)
    if not min or min <= 0 then return nil end
    local s = settings()
    local best
    local function consider(kind, worth)
        if not worth then return end
        local profit = worth - min
        if profit >= s.minProfit and (not best or profit > best.profit) then
            best = { id = itemID, kind = kind, price = min, worth = worth, profit = profit,
                     roi = profit / min, qty = qty or 0 }
        end
    end
    local vendor = ns.Items.VendorSell(itemID)
    if vendor and vendor > 0 and not ns.db.noVendor[itemID] then consider("vendor", vendor) end
    local p = ns.Prices.Get(itemID)
    if p and p.market and p.days >= s.flipMinDays and min <= p.market * (1 - s.flipDiscount) then
        consider("flip", math.floor(p.market * (1 - ns.Prices.AH_CUT)))
    end
    if ns.Prices.CanDisenchant() then
        local de = ns.Prices.DisenchantValue(itemID)
        if de then consider("de", de) end
    end
    return best
end

local function sortList()
    table.sort(Deals.list, function(a, b)
        if a.profit ~= b.profit then return a.profit > b.profit end
        return a.id < b.id
    end)
end

-- Rebuilds the list from a scan. Items the client hasn't cached are checked once they load.
function Deals.Rebuild(seen)
    seen = seen or Deals.lastSeen
    if not seen then return end
    Deals.lastSeen = seen
    local list = {}
    for itemID, s in pairs(seen) do
        if not Deals.skipped[itemID] then
            if ns.Items.Info(itemID) then
                local d = Deals.Evaluate(itemID, s.min, s.qty)
                if d then list[#list + 1] = d end
            else
                ns.Items.OnLoad(itemID, function()
                    local d = Deals.Evaluate(itemID, s.min, s.qty)
                    if d and not Deals.Find(itemID) then
                        table.insert(Deals.list, d)
                        sortList()
                        ns.emit("DEALS_CHANGED")
                    end
                end)
            end
        end
    end
    Deals.list = list
    sortList()
    ns.emit("DEALS_CHANGED")
    if #list > 0 then
        local total = 0
        for _, d in ipairs(list) do total = total + d.profit end
        ns.Alerts.Notify(string.format("%d deals found (best: %s profit on %s).", #list,
            ns.money(list[1].profit), ns.Items.Name(list[1].id)), "deal")
    end
end

function Deals.Find(itemID)
    for i, d in ipairs(Deals.list) do
        if d.id == itemID then return d, i end
    end
end

function Deals.Remove(itemID)
    local _, i = Deals.Find(itemID)
    if i then
        table.remove(Deals.list, i)
        ns.emit("DEALS_CHANGED")
    end
end

function Deals.Skip(itemID)
    Deals.skipped[itemID] = true
    Deals.Remove(itemID)
end

-- A live search saw a new cheapest price: re-evaluate (or drop) the deal.
function Deals.Update(itemID, min, qty)
    local _, i = Deals.Find(itemID)
    if not i then return end
    local d = Deals.Evaluate(itemID, min, qty)
    if d then Deals.list[i] = d else table.remove(Deals.list, i) end
    sortList()
    ns.emit("DEALS_CHANGED")
end

-- The most worth paying per unit for a deal: its value minus the minimum profit.
function Deals.MaxPrice(d)
    return d.worth - settings().minProfit
end

function Deals.Filtered(kind)
    if not kind or kind == "all" then return Deals.list end
    local out = {}
    for _, d in ipairs(Deals.list) do
        if d.kind == kind then out[#out + 1] = d end
    end
    return out
end

-- A purchase target for a deal. When it's bought out (or turns out to be gone) the next deal in the
-- list is searched, so pressing Buy repeatedly works down the list.
function Deals.Target(d, tried)
    tried = tried or {}
    tried[d.id] = true
    return {
        itemID = d.id, maxUnit = Deals.MaxPrice(d), source = "deal", label = Deals.KIND_LABEL[d.kind],
        deal = d,
        onEmpty = function(_, res)
            if res then
                if res.cheapest then Deals.Update(d.id, res.cheapest, res.qty) else Deals.Remove(d.id) end
            end
        end,
        onBought = function(_, qty, spent, link)
            ns.realm.flips = ns.realm.flips or {}
            table.insert(ns.realm.flips, { t = time(), id = d.id, qty = qty, spent = spent, kind = d.kind,
                worth = d.worth * qty })
            while #ns.realm.flips > 500 do table.remove(ns.realm.flips, 1) end
            if d.kind == "vendor" then
                ns.realm.toVendor = ns.realm.toVendor or {}
                local key = ns.itemString(link, d.id)
                ns.realm.toVendor[key] = (ns.realm.toVendor[key] or 0) + qty
            end
        end,
        next = function()
            for _, other in ipairs(Deals.list) do
                if not tried[other.id] then return Deals.Target(other, tried) end
            end
            return nil
        end,
    }
end

function Deals.BuyFirst()
    local d = Deals.list[1]
    if d then ns.Buy.Set(Deals.Target(d)) end
end

ns.listen("SCAN_DONE", function(seen) Deals.Rebuild(seen) end)

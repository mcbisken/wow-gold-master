-- Sniper: a watch list of items with the most you'll pay per unit. While it runs it searches the
-- ticked items over and over; when one is listed at or under your price it alerts you and the Buy
-- button (or key) buys it. The game needs a press for every purchase, so it never buys on its own.
local _, ns = ...
local Sniper = {}
ns.Sniper = Sniper

Sniper.running = false
Sniper.checks = 0
Sniper.lastHit = nil
Sniper.session = { qty = 0, spent = 0, worth = 0 }

local DELAY = 0.3
local index = 0
local hitActive = false

function Sniper.List() return ns.realm.snipe end

function Sniper.Find(itemID)
    for i, e in ipairs(ns.realm.snipe) do
        if e.id == itemID then return e, i end
    end
end

-- Adds or updates an entry. max = copper per unit; want = units to buy (nil/0 = no limit).
function Sniper.Add(itemID, max, want)
    if not itemID or not max or max <= 0 then return nil end
    local e = Sniper.Find(itemID)
    if e then
        e.max, e.want = max, want
    else
        e = { id = itemID, max = max, want = want, on = true }
        table.insert(ns.realm.snipe, e)
    end
    ns.emit("SNIPE_LIST")
    return e
end

function Sniper.Remove(itemID)
    local _, i = Sniper.Find(itemID)
    if i then table.remove(ns.realm.snipe, i) end
    ns.emit("SNIPE_LIST")
end

-- A suggested max price: 70 % of market (or under the vendor price for vendor-buyable materials).
function Sniper.Suggest(itemID)
    local market = ns.Prices.Market(itemID)
    if market then return math.floor(market * 0.7) end
    local vendor = ns.Items.VendorBuy(itemID)
    if vendor then return math.floor(vendor * 0.9) end
end

local function active()
    local out = {}
    for _, e in ipairs(ns.realm.snipe) do
        if e.on and (not e.want or e.want == 0 or e.want > 0) then out[#out + 1] = e end
    end
    return out
end

local loop

local function resume()
    hitActive = false
    if Sniper.running then ns.after(DELAY, loop) end
end

local function onHit(e, res)
    hitActive = true
    Sniper.lastHit = { id = e.id, price = res.cheapest, t = time() }
    ns.Alerts.Notify(string.format("Snipe: %s at %s (your max %s)", ns.Items.Name(e.id),
        ns.money(res.cheapest), ns.money(e.max)), "deal")
    ns.Buy.Set({
        itemID = e.id, maxUnit = e.max, want = (e.want and e.want > 0) and e.want or nil,
        source = "snipe", label = "Snipe",
        onBought = function(t, qty, spent)
            if e.want and e.want > 0 then
                e.want = math.max(0, e.want - qty)
                if e.want == 0 then e.on = false end
            end
            local s = Sniper.session
            s.qty, s.spent = s.qty + qty, s.spent + spent
            local market = ns.Prices.Market(e.id)
            if market then s.worth = s.worth + math.floor(market * qty * (1 - ns.Prices.AH_CUT)) end
            ns.emit("SNIPE_LIST")
        end,
        -- once nothing is under the price any more, go back to watching
        next = function() resume() return nil end,
        onEmpty = function(_, res2) if not res2 then resume() end end,
    })
    ns.emit("SNIPE_HIT", e.id)
end

loop = function()
    if not Sniper.running or hitActive then return end
    if not ns.AH.open then Sniper.Stop() return end
    local list = active()
    if #list == 0 then
        ns.print("Nothing ticked on the snipe list.")
        Sniper.Stop()
        return
    end
    if ns.Scanner.IsScanning() then ns.after(1, loop) return end
    index = index % #list + 1
    local e = list[index]
    ns.AH.Search(e.id, function(res)
        Sniper.checks = Sniper.checks + 1
        ns.emit("SNIPE_CHECK", e.id, res)
        if not Sniper.running then return end
        if res and res.cheapest and res.cheapest <= e.max then
            onHit(e, res)
        else
            ns.after(DELAY, loop)
        end
    end)
end

function Sniper.Start()
    if not ns.AH.open then ns.print("Open the auction house to snipe.") return false end
    Sniper.running = true
    hitActive = false
    ns.emit("SNIPE_STATE", true)
    loop()
    return true
end

function Sniper.Stop()
    Sniper.running = false
    hitActive = false
    ns.emit("SNIPE_STATE", false)
end

function Sniper.Toggle()
    if Sniper.running then Sniper.Stop() else Sniper.Start() end
end

ns.listen("AH_CLOSED", function() if Sniper.running then Sniper.Stop() end end)

-- Buying, one click (or key press) per purchase. Used by Deals, Sniper, Shopping and Crafting.
--
-- The game only accepts a purchase from a hardware event, so PlaceBid, StartCommoditiesPurchase and
-- ConfirmCommoditiesPurchase are only ever called from Buy.Click, which only the Buy button's OnClick
-- and the Buy key binding call. The purchase call is the first thing Buy.Click does, before any of our
-- own bookkeeping (Forever blocks a purchase that comes after other addon work in the same click).
--
--   searching   live search for the item: the real listings and today's prices
--   ready       the purchase is known; the button says what it buys
--      gear:        click -> PlaceBid(auctionID, buyout)             -> purchasing
--      stackables:  click -> StartCommoditiesPurchase -> quoting -> the server quotes a total ->
--                   confirm (only if still under the limit) -> click -> ConfirmCommoditiesPurchase
--   purchasing  waiting for the result, then searching again (more may be under the limit)
--   none        nothing under the limit is left; failed: the search went unanswered
local _, ns = ...
local Buy = {}
ns.Buy = Buy

Buy.state = "idle"
Buy.target = nil
Buy.offer = nil
Buy.message = nil
Buy.sessionSpent = 0

local PURCHASE_TIMEOUT = 10
local purchaseStarted

local function setState(state, message)
    Buy.state = state
    Buy.message = message
    ns.emit("BUY_STATE", state)
end

local function canSpend()
    local money = GetMoney()
    local cap = ns.db.settings.maxSpend or 0
    if cap > 0 then money = math.min(money, cap - Buy.sessionSpent) end
    return math.max(0, money)
end

local search

-- Turns a search result into the next purchase.
local function buildOffer(res)
    local t = Buy.target
    local offer = { commodity = res.commodity, qty = 0, total = 0 }
    local want = t.want and t.want > 0 and t.want or math.huge
    local budget = canSpend()
    if res.commodity then
        for _, r in ipairs(res.rows) do
            -- our own units are skipped by the server when buying "the cheapest N", so they're
            -- skipped here too, and the other sellers' units after them still count
            if r.own then
                -- (nothing)
            elseif r.unit > t.maxUnit then
                break
            else
                local take = math.min(r.qty, want - offer.qty)
                take = math.min(take, math.floor((budget - offer.total) / r.unit))
                if take <= 0 then break end
                offer.qty = offer.qty + take
                offer.total = offer.total + take * r.unit
                if offer.qty >= want then break end
            end
        end
        if offer.qty > 0 then offer.unit = math.floor(offer.total / offer.qty) end
    else
        for _, r in ipairs(res.rows) do
            if not r.own and r.unit <= t.maxUnit and r.buyout <= budget then
                offer.auctionID, offer.total, offer.qty, offer.unit = r.id, r.buyout, r.perAuction or 1, r.unit
                offer.link = r.link
                break
            end
        end
    end
    if offer.qty <= 0 then return nil end
    return offer
end

local function advance()
    local t = Buy.target
    if t and t.next then
        local nextTarget = t.next(t)
        if nextTarget then
            Buy.Set(nextTarget)
            return
        end
    end
end

local function onSearch(res, target)
    if Buy.target ~= target then return end
    if not res then
        setState("failed", "No answer from the auction house.")
        if target.onEmpty then target.onEmpty(target, nil) end
        return
    end
    local offer = buildOffer(res)
    Buy.offer = offer
    if not offer then
        local why = res.cheapest and ("cheapest is " .. ns.money(res.cheapest)) or "none on sale"
        if res.cheapest and res.cheapest <= target.maxUnit and canSpend() < res.cheapest then
            why = "not enough gold"
        end
        setState("none", "Nothing under " .. ns.money(target.maxUnit) .. " (" .. why .. ").")
        if target.onEmpty then target.onEmpty(target, res) end
        advance()
        return
    end
    setState("ready")
    ns.emit("BUY_READY", target, offer)
end

search = function(target)
    setState("searching", "Checking live prices...")
    Buy.offer = nil
    ns.AH.Search(target.itemID, function(res) onSearch(res, target) end, { front = true })
end

-- target = { itemID, maxUnit (most to pay per unit), want (units, nil = all), source, label,
--            next(target) -> next target, onBought(target, qty, spent), onEmpty(target, res) }
function Buy.Set(target)
    Buy.target = target
    Buy.offer = nil
    if not target then setState("idle") return end
    if not ns.AH.open then
        setState("idle", "Open the auction house.")
        return
    end
    search(target)
end

function Buy.Clear()
    if Buy.state == "quoting" or Buy.state == "confirm" then
        pcall(C_AuctionHouse.CancelCommoditiesPurchase)
    end
    Buy.target, Buy.offer = nil, nil
    setState("idle")
end

-- Text for the Buy button.
function Buy.ButtonText()
    local s, t, o = Buy.state, Buy.target, Buy.offer
    if s == "ready" and o then
        return string.format("Buy %d x %s for %s", o.qty, ns.Items.Name(t.itemID), ns.moneyShort(o.total))
    elseif s == "confirm" and o then
        return string.format("Confirm %d for %s", o.qty, ns.moneyShort(o.total))
    elseif s == "searching" then return "Checking..."
    elseif s == "quoting" then return "Getting price..."
    elseif s == "purchasing" then return "Buying..."
    end
    return "Buy"
end

function Buy.CanClick()
    return Buy.state == "ready" or Buy.state == "confirm"
end

-- ONLY from a click or a key binding.
function Buy.Click()
    local s, t, o = Buy.state, Buy.target, Buy.offer
    if s == "ready" and o then
        if o.commodity then
            C_AuctionHouse.StartCommoditiesPurchase(t.itemID, o.qty)
            purchaseStarted = GetTime()
            setState("quoting")
        else
            C_AuctionHouse.PlaceBid(o.auctionID, o.total)
            purchaseStarted = GetTime()
            setState("purchasing")
        end
        return true
    elseif s == "confirm" and o then
        C_AuctionHouse.ConfirmCommoditiesPurchase(t.itemID, o.qty)
        purchaseStarted = GetTime()
        setState("purchasing")
        return true
    end
    -- nothing to buy right now: the click looks for the next one (a search, which needs no click)
    if t and (s == "none" or s == "failed" or s == "idle") then
        if s == "none" then advance() else search(t) end
    end
    return false
end

local function record(qty, spent)
    local t = Buy.target
    Buy.sessionSpent = Buy.sessionSpent + spent
    local list = ns.realm.purchases
    list[#list + 1] = { t = time(), id = t.itemID, qty = qty, spent = spent, src = t.source }
    while #list > 500 do table.remove(list, 1) end
    if t.want then t.want = t.want - qty end
    ns.emit("BOUGHT", t.itemID, qty, spent, t.source)
    if t.onBought then ns.safe(t.onBought, t, qty, spent, Buy.offer and Buy.offer.link) end
end

local function afterPurchase()
    local t = Buy.target
    if not t then return end
    if t.want and t.want <= 0 then
        setState("none", "Bought everything on the list for this item.")
        advance()
        return
    end
    search(t)
end

ns.on("COMMODITY_PRICE_UPDATED", function(_, unitPrice, totalPrice)
    if Buy.state ~= "quoting" or not Buy.offer then return end
    if unitPrice <= Buy.target.maxUnit then
        Buy.offer.total, Buy.offer.unit = totalPrice, unitPrice
        setState("confirm")
    else
        pcall(C_AuctionHouse.CancelCommoditiesPurchase)
        ns.print("Price went up to %s each (limit %s): checking again.", ns.money(unitPrice), ns.money(Buy.target.maxUnit))
        search(Buy.target)
    end
end)

ns.on("COMMODITY_PRICE_UNAVAILABLE", function()
    if Buy.state == "quoting" and Buy.target then search(Buy.target) end
end)

ns.on("COMMODITY_PURCHASE_SUCCEEDED", function()
    if Buy.state ~= "purchasing" or not Buy.offer or not Buy.offer.commodity then return end
    record(Buy.offer.qty, Buy.offer.total)
    afterPurchase()
end)

ns.on("COMMODITY_PURCHASE_FAILED", function()
    if Buy.state == "purchasing" and Buy.target then
        ns.print("Purchase failed (someone was faster). Checking again.")
        search(Buy.target)
    end
end)

-- A gear purchase is confirmed by AUCTION_HOUSE_PURCHASE_COMPLETED (with the auction) and by
-- ITEM_PURCHASED (with the item); whichever comes first records it.
local function itemBought()
    if Buy.state ~= "purchasing" or not Buy.offer or Buy.offer.commodity then return end
    record(Buy.offer.qty, Buy.offer.total)
    afterPurchase()
end

ns.on("AUCTION_HOUSE_PURCHASE_COMPLETED", function(_, auctionID)
    if Buy.offer and Buy.offer.auctionID == auctionID then itemBought() end
end)

ns.on("ITEM_PURCHASED", function(_, itemID)
    if Buy.target and Buy.target.itemID == itemID then itemBought() end
end)

ns.on("AUCTION_HOUSE_SHOW_ERROR", function(_, err)
    if Buy.state ~= "purchasing" and Buy.state ~= "quoting" then return end
    -- Forever sends DatabaseError (10) while a scan pages and then completes the purchase anyway:
    -- keep waiting for the confirmation (the timeout below catches it if none comes).
    if err == 10 then return end
    ns.print("Purchase: %s.", ns.AH.ERRORS[err] or ("error " .. tostring(err)))
    if Buy.target then search(Buy.target) end
end)

ns.listen("AH_CLOSED", function()
    if Buy.state ~= "idle" then
        Buy.target, Buy.offer = nil, nil
        setState("idle")
    end
end)

-- A purchase that never got an answer: look again.
ns.every(1, function()
    if (Buy.state == "purchasing" or Buy.state == "quoting") and purchaseStarted
        and GetTime() - purchaseStarted > PURCHASE_TIMEOUT and Buy.target then
        if Buy.state == "quoting" then pcall(C_AuctionHouse.CancelCommoditiesPurchase) end
        search(Buy.target)
    end
end)

-- Auction house plumbing: open/closed state, the server's message throttle, and a queue of item
-- searches (one in flight at a time; each one answered, timed out or retried).
--
-- Rules this module follows (from the Forever client and live-tested Forever addons):
--  * Searches and browse queries need no click. Buying, posting and cancelling do (see Buy/Post/Cancel).
--  * The client queues a message sent while throttled and may drop it
--    (AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED): a dropped search is sent again.
--  * Any browse query replaces the browse results a scan is reading, so a browse from the default UI
--    or another addon is reported (FOREIGN_BROWSE) and the scanner stops.
local _, ns = ...
local AH = {}
ns.AH = AH

AH.open = false
AH.ready = true
AH.stats = { searches = 0, retries = 0, timeouts = 0, dropped = 0 }

local SEARCH_TIMEOUT = 6
local MAX_TRIES = 3

local queue = {}
local current
local ourBrowse = false

function AH.IsOpen() return AH.open end

---------------------------------------------------------------------------------------------------
-- Browse queries (the scanner's). Marked as ours so the hook can tell them apart.
---------------------------------------------------------------------------------------------------
function AH.SendBrowse(query)
    ourBrowse = true
    local ok, err = pcall(C_AuctionHouse.SendBrowseQuery, query)
    ourBrowse = false
    if not ok then ns.recordError(err) end
    return ok
end

local function hookBrowse()
    if AH.hooked or not hooksecurefunc then return end
    AH.hooked = true
    local function foreign()
        if not ourBrowse then ns.emit("FOREIGN_BROWSE") end
    end
    -- favourites and item-key searches answer through the browse results too
    for _, name in ipairs({ "SendBrowseQuery", "SearchForFavorites", "SearchForItemKeys" }) do
        if C_AuctionHouse[name] then hooksecurefunc(C_AuctionHouse, name, foreign) end
    end
end

---------------------------------------------------------------------------------------------------
-- Item searches
---------------------------------------------------------------------------------------------------
local SORTS_COMMODITY = { { sortOrder = 0, reverseSort = false } }  -- Enum.AuctionHouseSortOrder.Price

-- The item key to search with: the one a scan saw (it carries the item level of gear), or a plain one.
function AH.KeyFor(itemID)
    local key = ns.Scanner and ns.Scanner.keys[itemID]
    return key or C_AuctionHouse.MakeItemKey(itemID)
end

local function readCommodity(itemID)
    local rows = {}
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0 do
        local r = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
        if r then
            rows[#rows + 1] = {
                unit = r.unitPrice, qty = r.quantity, id = r.auctionID,
                own = r.containsOwnerItem or (r.numOwnerItems or 0) > 0,
            }
        end
    end
    return rows
end

-- An item row's buyoutAmount is the price of one auction. Its quantity can be bigger than a stack: then
-- the row groups identical auctions, and PlaceBid buys one of them (one stack, or one piece of gear).
local function readItem(key)
    local rows = {}
    local _, _, _, _, _, _, _, maxStack = ns.Items.Info(key.itemID)
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(key) or 0 do
        local r = C_AuctionHouse.GetItemSearchResultInfo(key, i)
        if r and r.buyoutAmount and r.buyoutAmount > 0 then
            local qty = r.quantity or 1
            local perAuction = math.max(1, math.min(qty, maxStack or 1))
            rows[#rows + 1] = {
                unit = math.floor(r.buyoutAmount / perAuction), buyout = r.buyoutAmount, qty = qty,
                perAuction = perAuction, id = r.auctionID, own = r.containsOwnerItem, link = r.itemLink,
            }
        end
    end
    return rows
end

-- result = { itemID, commodity, rows (cheapest first), cheapest (other sellers), qty (other sellers),
--            ownCheapest }
local function summarize(itemID, commodity, rows)
    table.sort(rows, function(a, b) return a.unit < b.unit end)
    local res = { itemID = itemID, commodity = commodity, rows = rows, qty = 0 }
    for _, r in ipairs(rows) do
        if r.own then
            res.ownCheapest = res.ownCheapest or r.unit
        else
            res.cheapest = res.cheapest or r.unit
            res.qty = res.qty + r.qty
        end
    end
    return res
end

local pump

local function finish(res)
    local job = current
    current = nil
    if job then
        if res then
            ns.Prices.Live(job.itemID, res.cheapest, res.qty)
        end
        for _, cb in ipairs(job.cbs) do ns.safe(cb, res) end
    end
    pump()
end

local function send(job)
    job.sent = GetTime()
    job.tries = job.tries + 1
    AH.stats.searches = AH.stats.searches + 1
    local ok, err = pcall(C_AuctionHouse.SendSearchQuery, job.key, SORTS_COMMODITY, true)
    if not ok then
        ns.recordError(err)
        finish(nil)
    end
end

pump = function()
    if current or not AH.open then return end
    local job = table.remove(queue, 1)
    if not job then return end
    current = job
    send(job)
end

-- Searches one item. cb(result or nil). Several requests for the same item share one search.
-- opts.front: put it at the front of the queue (a purchase waiting on it).
function AH.Search(itemID, cb, opts)
    opts = opts or {}
    if not AH.open then
        if cb then cb(nil) end
        return
    end
    if current and current.itemID == itemID then
        table.insert(current.cbs, cb)
        return
    end
    for _, job in ipairs(queue) do
        if job.itemID == itemID then
            table.insert(job.cbs, cb)
            return
        end
    end
    local job = { itemID = itemID, key = opts.key or AH.KeyFor(itemID), cbs = { cb }, tries = 0 }
    if opts.front then table.insert(queue, 1, job) else queue[#queue + 1] = job end
    pump()
end

function AH.QueueLength() return #queue + (current and 1 or 0) end

function AH.ClearQueue(tag)
    for i = #queue, 1, -1 do
        if not tag or queue[i].tag == tag then table.remove(queue, i) end
    end
end

function AH.Busy() return current ~= nil end

ns.on("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, itemID)
    if current and current.itemID == itemID then
        finish(summarize(itemID, true, readCommodity(itemID)))
    end
end)

ns.on("ITEM_SEARCH_RESULTS_UPDATED", function(_, itemKey)
    if current and itemKey and itemKey.itemID == current.itemID then
        finish(summarize(current.itemID, false, readItem(current.key)))
    end
end)

-- Nothing on sale comes back as an empty result list through the same events, but a search can also
-- go unanswered: retry, then give up with nil.
local function watchdog()
    if not current or not current.sent then return end
    if GetTime() - current.sent < SEARCH_TIMEOUT then return end
    if current.tries < MAX_TRIES then
        AH.stats.retries = AH.stats.retries + 1
        -- a gear key with an item level may find nothing; the plain key is tried next
        if current.tries == 1 then current.key = C_AuctionHouse.MakeItemKey(current.itemID) end
        send(current)
    else
        AH.stats.timeouts = AH.stats.timeouts + 1
        finish(nil)
    end
end

ns.on("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", function()
    AH.stats.dropped = AH.stats.dropped + 1
    if current then
        ns.after(0.5, function() if current then send(current) end end)
    end
    ns.emit("AH_DROPPED")
end)

ns.on("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
    AH.ready = true
    ns.emit("AH_READY")
end)

ns.on("AUCTION_HOUSE_THROTTLED_MESSAGE_SENT", function()
    AH.ready = false
end)

ns.on("AUCTION_HOUSE_SHOW", function()
    AH.open = true
    AH.ready = C_AuctionHouse.IsThrottledMessageSystemReady()
    hookBrowse()
    if not AH.ticker then AH.ticker = ns.every(0.5, watchdog) end
    ns.emit("AH_OPEN")
end)

ns.on("AUCTION_HOUSE_CLOSED", function()
    AH.open = false
    queue = {}
    current = nil
    if AH.ticker then AH.ticker:Cancel(); AH.ticker = nil end
    ns.emit("AH_CLOSED")
end)

-- Error codes worth telling the player about, by Enum.AuctionHouseError value.
AH.ERRORS = {
    [0] = "Not enough money", [4] = "Item not found (sold or expired)", [6] = "Blocked by the game",
    [7] = "Auction house busy", [8] = "Auction house unavailable", [9] = "Item has a quote",
    [10] = "Database error", [12] = "Not enough items",
}

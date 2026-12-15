-- Full auction house scan.
--
-- An empty browse query, paged until the server has sent everything, lists every item on sale once
-- with its cheapest price per unit and how many units are up. It has no cooldown (the "replicate" scan
-- has one per 15 minutes and on Forever can come back empty when throttled), takes about a minute and
-- needs the auction house to stay open.
--
-- Things that go wrong, and what happens:
--  * another browse query (the default UI's search box, another addon) replaces the results: the scan
--    stops and says so; what arrived is kept;
--  * a page request is dropped or never answered: it's asked again, up to 4 times;
--  * the server sends almost nothing (throttled): the result is thrown away instead of marking the
--    whole market as sold out.
local _, ns = ...
local Scanner = {}
ns.Scanner = Scanner

Scanner.keys = {}        -- itemID -> item key of its cheapest listing (searches use it)
Scanner.state = "idle"   -- idle, paging, done, failed
Scanner.message = nil

local PAGE_TIMEOUT = 8
local MAX_PAGE_RETRIES = 4
local MIN_RESULTS = 20

local seen, results, gotFirst, lastPage, retries, startedAt, ticker
-- True while our query waits in the client's throttle queue: browse results arriving until it goes out
-- are an older search's (the client re-sends them when it refreshes their prices).
local awaitingSend = false

local function setState(state, message)
    Scanner.state = state
    Scanner.message = message
    ns.emit("SCAN_STATE", state, message)
end

local function add(list)
    if not list then return end
    for _, r in ipairs(list) do
        local key = r.itemKey
        if key and (key.battlePetSpeciesID or 0) == 0 and r.minPrice and r.minPrice > 0 then
            local id = key.itemID
            local s = seen[id]
            if not s then
                seen[id] = { min = r.minPrice, qty = r.totalQuantity or 0 }
                Scanner.keys[id] = key
            else
                s.qty = s.qty + (r.totalQuantity or 0)
                if r.minPrice < s.min then
                    s.min = r.minPrice
                    Scanner.keys[id] = key
                end
            end
        end
        results = results + 1
    end
    ns.emit("SCAN_PROGRESS", Scanner.Progress())
end

local function stopTicker()
    if ticker then ticker:Cancel(); ticker = nil end
end

local function commit(partial)
    local n = 0
    if partial then
        -- keep what arrived, but don't mark missing items as sold out
        for itemID, s in pairs(seen) do
            ns.Prices.Live(itemID, s.min, s.qty)
            n = n + 1
        end
    else
        n = ns.Prices.CommitScan(seen)
        ns.realm.lastScanResults = results
    end
    return n
end

local function fail(reason)
    if Scanner.state ~= "paging" then return end
    stopTicker()
    local kept = 0
    if gotFirst and results >= MIN_RESULTS then kept = commit(true) end
    setState("failed", reason .. (kept > 0 and (" (kept prices for " .. kept .. " items)") or ""))
    ns.print("Scan stopped: %s", Scanner.message)
end

local function finish()
    stopTicker()
    if results < MIN_RESULTS then
        setState("failed", "The auction house sent almost nothing back (the server is probably throttling scans). Try again in a minute.")
        ns.print(Scanner.message)
        return
    end
    -- far fewer results than last time: an incomplete answer, so don't mark the rest as sold out
    local last = ns.realm.lastScanResults
    if last and last >= 200 and results < last * 0.4 then
        local n = commit(true)
        setState("failed", string.format("Only %d results (last scan had %d): kept %d prices as a partial scan. Try again.",
            results, last, n))
        ns.print(Scanner.message)
        return
    end
    local n = commit(false)
    Scanner.lastDuration = GetTime() - startedAt
    setState("done", string.format("Scanned %d items in %d s", n, Scanner.lastDuration))
    ns.emit("SCAN_DONE", seen)
end

local function nextPage()
    lastPage = GetTime()
    if C_AuctionHouse.HasFullBrowseResults() then
        finish()
    else
        C_AuctionHouse.RequestMoreBrowseResults()
    end
end

local QUERY = {
    searchString = "",
    sorts = { { sortOrder = 0, reverseSort = false } },
    filters = {},
    itemClassFilters = {},
}

local function watchdog()
    if Scanner.state ~= "paging" then stopTicker() return end
    if GetTime() - lastPage < PAGE_TIMEOUT then return end
    retries = retries + 1
    if retries > MAX_PAGE_RETRIES then
        fail("the auction house stopped answering")
        return
    end
    lastPage = GetTime()
    if gotFirst then
        C_AuctionHouse.RequestMoreBrowseResults()
    else
        awaitingSend = false   -- no "sent" event came: trust the next answer
        ns.AH.SendBrowse(QUERY)
    end
end

function Scanner.Start()
    if Scanner.state == "paging" then
        fail("stopped")
        return false
    end
    if not ns.AH.open then
        ns.print("Open the auction house to scan.")
        return false
    end
    seen, results, gotFirst, retries = {}, 0, false, 0
    startedAt, lastPage = GetTime(), GetTime()
    awaitingSend = not C_AuctionHouse.IsThrottledMessageSystemReady()
    setState("paging", "Waiting for the auction house...")
    if not ns.AH.SendBrowse(QUERY) then
        setState("failed", "The scan could not be started.")
        return false
    end
    stopTicker()
    ticker = ns.every(1, watchdog)
    return true
end

function Scanner.Stop()
    if Scanner.state == "paging" then fail("stopped") end
end

function Scanner.IsScanning() return Scanner.state == "paging" end

-- 0..1, estimated from the size of the previous scan.
function Scanner.Progress()
    if Scanner.state ~= "paging" then return Scanner.state == "done" and 1 or 0 end
    local last = ns.realm and ns.realm.lastScanResults
    if not last or last <= 0 then last = 6000 end
    return math.min(0.99, (results or 0) / last)
end

function Scanner.Results() return results or 0 end

ns.on("AUCTION_HOUSE_THROTTLED_MESSAGE_SENT", function()
    awaitingSend = false
end)

ns.on("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function()
    if Scanner.state ~= "paging" or awaitingSend then return end
    gotFirst = true
    seen, results = {}, 0
    add(C_AuctionHouse.GetBrowseResults())
    nextPage()
end)

ns.on("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function(_, added)
    if Scanner.state ~= "paging" or not gotFirst then return end
    add(added)
    nextPage()
end)

ns.on("AUCTION_HOUSE_BROWSE_FAILURE", function()
    if Scanner.state == "paging" then fail("the auction house refused the search") end
end)

ns.listen("FOREIGN_BROWSE", function()
    if Scanner.state == "paging" then fail("another search replaced the scan (searching while a scan runs stops it)") end
end)

ns.listen("AH_CLOSED", function()
    if Scanner.state == "paging" then fail("the auction house was closed") end
end)

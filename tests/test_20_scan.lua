local M = MOCK

local function market()
    M.list(14047, 1000, 20)
    M.list(14047, 1200, 20)
    M.list(13444, 300, 5)          -- mana potion listed under its 10s vendor price: a vendor deal
    M.list(4500, 10000, 1)         -- backpack at 1g, vendor pays 3g: vendor deal
    M.list(13463, 800, 10)
    M.ah.filler = 1200             -- enough results for three pages
end

TEST("full scan pages through everything and stores prices", function()
    market()
    M.openAH()
    CHECK(GM.Scanner.Start(), "scan starts")
    EQ(GM.Scanner.state, "paging", "paging")
    M.advance(3)
    EQ(GM.Scanner.state, "done", "done: " .. tostring(GM.Scanner.message))
    CHECK(M.ah.pageRequests >= 2, "asked for more pages")
    EQ(GM.Prices.Get(14047).min, 1000, "runecloth min")
    EQ(GM.Prices.Get(14047).qty, 40, "runecloth qty summed")
    EQ(GM.realm.lastScanItems, 4 + 1200, "items stored")
    CHECK(GM.realm.lastScan ~= nil, "scan time")
end)

TEST("scan finds vendor deals and alerts", function()
    market()
    M.openAH()
    M.flashed = false
    GM.Scanner.Start()
    M.advance(3)
    local d = GM.Deals.Find(4500)
    CHECK(d and d.kind == "vendor", "backpack is a vendor deal")
    EQ(d and d.profit, 20000, "profit 2g")
    local p = GM.Deals.Find(13444)
    CHECK(p and p.kind == "vendor", "mana potion vendor deal")
    CHECK(not GM.Deals.Find(14047), "runecloth at 10s isn't a deal (vendor 4s, no history)")
    EQ(GM.Deals.list[1].id, 4500, "sorted by profit")
    CHECK(M.flashed, "taskbar flash")
end)

TEST("resale flips need price history", function()
    HISTORY(14047, 3000, 5)
    M.list(14047, 1000, 20)
    M.ah.filler = 50
    M.openAH()
    GM.Scanner.Start()
    M.advance(3)
    local d = GM.Deals.Find(14047)
    CHECK(d and d.kind == "flip", "runecloth at a third of market is a flip")
    EQ(d and d.worth, math.floor(3000 * 0.95), "worth = market after cut")
end)

TEST("a dropped page request is asked again", function()
    market()
    M.ah.dropPages = 1
    M.openAH()
    GM.Scanner.Start()
    M.advance(5)
    CHECK(GM.Scanner.state ~= "done", "stalls at first")
    M.advance(10)
    EQ(GM.Scanner.state, "done", "finishes after the retry")
end)

TEST("an almost empty answer doesn't wipe the market", function()
    HISTORY(14047, 1000, 3)
    M.ah.empty = true
    M.openAH()
    GM.Scanner.Start()
    M.advance(3)
    EQ(GM.Scanner.state, "failed", "failed")
    EQ(GM.Prices.Get(14047).qty, 10, "old quantity kept")
end)

TEST("another browse query stops the scan", function()
    market()
    M.openAH()
    GM.Scanner.Start()
    M.advance(0.06)
    C_AuctionHouse.SendBrowseQuery({ searchString = "linen", sorts = {} })  -- the default UI's search box
    EQ(GM.Scanner.state, "failed", "stopped")
    CHECK(GM.Scanner.message:find("another search"), "says why")
end)

TEST("closing the auction house stops the scan", function()
    market()
    M.openAH()
    GM.Scanner.Start()
    M.advance(0.06)
    M.closeAH()
    EQ(GM.Scanner.state, "failed", "stopped on close")
end)

TEST("scan needs the auction house open", function()
    CHECK(not GM.Scanner.Start(), "refused")
end)

TEST("scan never runs into a click restriction", function()
    market()
    M.openAH()
    GM.Scanner.Start()
    M.advance(60)
    EQ(#M.restrictedCalls, 0, "no restricted calls from scanning")
end)

TEST("the default UI's favourites search stops the scan too", function()
    market()
    M.openAH()
    GM.Scanner.Start()
    M.advance(0.06)
    C_AuctionHouse.SearchForFavorites({})
    EQ(GM.Scanner.state, "failed", "stopped")
end)

TEST("a scan with far fewer results than the last one is kept as partial", function()
    HISTORY(13463, 800, 3)
    GM.realm.lastScanResults = 5000
    market()
    M.openAH()
    GM.Scanner.Start()
    M.advance(3)
    EQ(GM.Scanner.state, "failed", "not a full scan")
    CHECK(GM.Scanner.message:find("partial"), "says partial")
    EQ(GM.Prices.Get(14047).min, 1000, "prices that arrived are kept")
    EQ(GM.realm.lastScanResults, 5000, "the reference size is unchanged")
end)

TEST("browse results that arrive before our query goes out are ignored", function()
    market()
    M.openAH()
    C_AuctionHouse.IsThrottledMessageSystemReady = function() return false end
    GM.Scanner.Start()
    M.advance(1)
    EQ(GM.Scanner.Results(), 0, "nothing read while waiting in the throttle queue")
    C_AuctionHouse.IsThrottledMessageSystemReady = function() return true end
    M.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_SENT")
    C_AuctionHouse.SendBrowseQuery({ searchString = "", sorts = {} })  -- stands in for the queued query arriving
    GM.Scanner.Stop()
end)

TEST("disenchant deals only for enchanters", function()
    HISTORY(16204, 1000, 5)
    HISTORY(16203, 4000, 5)
    HISTORY(14344, 10000, 5)
    CHECK(GM.Prices.CanDisenchant(), "the test character is an enchanter")
    local d = GM.Deals.Evaluate(15000, 100, 1)
    CHECK(d and d.kind == "de", "cheap green sword is a disenchant deal")
    GM.charInfo.enchanter = false
    d = GM.Deals.Evaluate(15000, 100, 1)
    CHECK(not d or d.kind ~= "de", "not for a non-enchanter")
    GM.charInfo.enchanter = true
end)

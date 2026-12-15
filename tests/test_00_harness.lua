-- Test harness: TEST(name, fn) runs fn in a fresh auction house state; CHECK(cond, msg) records a result.
RESULTS = { passed = 0, failed = 0, current = "" }

function CHECK(cond, msg)
    if cond then
        RESULTS.passed = RESULTS.passed + 1
    else
        RESULTS.failed = RESULTS.failed + 1
        print = print  -- keep the real print for failures
        io.write("FAIL [" .. RESULTS.current .. "] " .. tostring(msg) .. "\n")
    end
    return cond
end

function EQ(a, b, msg)
    return CHECK(a == b, (msg or "") .. ": expected " .. tostring(b) .. ", got " .. tostring(a))
end

-- Resets the simulated world between tests (the addon's saved state is kept unless reset asks).
function RESET()
    local M = MOCK
    M.closeAH()
    if M.merchantOpen then M.closeMerchant() end
    M.closeMail()
    M.advance(3)
    M.ah.listings, M.ah.owned, M.ah.posts = {}, {}, {}
    M.ah.empty, M.ah.ignoreBrowse, M.ah.ignoreSearch, M.ah.ignorePost = nil, nil, nil, nil
    M.ah.noItemPurchased = nil
    M.ah.dropPages, M.ah.priceJump, M.ah.needConfirm, M.ah.filler, M.ah.silverOnly = nil, nil, nil, nil, nil
    M.ah.searches, M.ah.browses, M.ah.pageRequests = 0, 0, 0
    for bag = 0, 5 do M.bags[bag] = {} end
    M.inbox, M.merchant, M.repairCost = {}, {}, 0
    M.restrictedCalls = {}
    M.setMoney(1000000)
    wipe(GM.realm.gold)
    GM.Buy.Clear()
    GM.Buy.sessionSpent = 0
    GM.Sniper.Stop()
    GM.Deals.list, GM.Deals.skipped = {}, {}
    wipe(GM.realm.prices)
    wipe(GM.realm.snipe)
    wipe(GM.realm.shopping)
    GM.realm.lastScan = nil
    GM.realm.lastScanResults = nil
end

function TEST(name, fn)
    RESULTS.current = name
    RESET()
    local ok, err = pcall(fn)
    if not ok then CHECK(false, "error: " .. tostring(err)) end
end

function FINISH()
    io.write(string.format("\n%d passed, %d failed\n", RESULTS.passed, RESULTS.failed))
end

-- Items used across tests
local M = MOCK
M.item(14047, { name = "Runecloth", quality = 1, sell = 400, commodity = true })
M.item(13463, { name = "Dreamfoil", quality = 1, sell = 100, commodity = true })
M.item(12360, { name = "Arcanite Bar", quality = 2, sell = 2500, commodity = true })
M.item(12363, { name = "Arcane Crystal", quality = 2, sell = 0, commodity = true })
M.item(13444, { name = "Major Mana Potion", quality = 1, sell = 1000, commodity = true })
M.item(13467, { name = "Icecap", quality = 1, sell = 100, commodity = true })
M.item(8831, { name = "Purple Lotus", quality = 1, sell = 50, commodity = true })
M.item(3371, { name = "Empty Vial", quality = 1, sell = 1, commodity = true })
M.item(4500, { name = "Traveler's Backpack", quality = 2, sell = 30000, classID = 1, ilvl = 45 })
M.item(15000, { name = "Green Sword", quality = 2, sell = 1500, classID = 2, ilvl = 58 })
M.item(15001, { name = "Blue Helm", quality = 3, sell = 5000, classID = 4, ilvl = 60 })
M.item(16204, { name = "Illusion Dust", quality = 1, sell = 0, commodity = true })
M.item(16203, { name = "Greater Eternal Essence", quality = 2, sell = 0, commodity = true })
M.item(14344, { name = "Large Brilliant Shard", quality = 3, sell = 0, commodity = true })
M.item(20725, { name = "Nexus Crystal", quality = 4, sell = 0, commodity = true })
M.item(2589, { name = "Linen Cloth", quality = 1, sell = 13, commodity = true })
M.item(7073, { name = "Broken Fang", quality = 0, sell = 6, commodity = true })
M.item(4338, { name = "Mageweave Cloth", quality = 1, sell = 250, commodity = true })
M.item(11111, { name = "Soulbound Ring", quality = 3, sell = 800, classID = 4, ilvl = 55, bound = true })

-- Price history: `days` daily minimums at `price` (ending yesterday) so market values are trusted.
function HISTORY(id, price, days)
    local today = math.floor(time() / 86400)
    local e = GM.realm.prices[id] or { d = {} }
    GM.realm.prices[id] = e
    for d = 1, days do e.d[today - d] = price end
    e.m, e.q, e.t = price, 10, time() - 3600
end

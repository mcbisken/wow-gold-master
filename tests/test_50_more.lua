local M = MOCK

TEST("crafting: recipes learned from the profession window, ranked by profit", function()
    M.recipes = {
        [101] = { name = "Major Mana Potion", out = 13444, mats = { { 13463, 3 }, { 13467, 2 }, { 3371, 1 } } },
        [102] = { name = "Arcanite Bar", out = 12360, mats = { { 12363, 1 } } },
        [103] = { name = "Unlearned", out = 13444, mats = { { 13463, 1 } }, learned = false },
    }
    HISTORY(13463, 500, 5)
    HISTORY(13467, 400, 5)
    HISTORY(13444, 5000, 5)
    HISTORY(12360, 60000, 5)
    HISTORY(12363, 50000, 5)
    GM.db.vendorBuy[3371] = 20
    M.fire("TRADE_SKILL_SHOW")
    M.advance(1)
    CHECK(GM.char.recipes[101], "learned recipe stored")
    CHECK(not GM.char.recipes[103], "unlearned recipe not stored")
    local list = GM.Crafting.List()
    EQ(list[1].id, 102, "arcanite (7g profit) first")
    EQ(list[1].profit, math.floor(60000 * 0.95) - 50000, "arcanite profit")
    EQ(list[2].id, 101, "mana potion second")
    EQ(list[2].cost, 3 * 500 + 2 * 400 + 20, "cost uses the vendor price for vials")
    EQ(list[2].value, math.floor(5000 * 0.95), "value after cut")
end)

TEST("crafting: missing materials go on the shopping list and get bought", function()
    M.recipes = { [101] = { name = "Major Mana Potion", out = 13444, mats = { { 13463, 3 }, { 3371, 1 } } } }
    HISTORY(13463, 500, 5)
    GM.db.vendorBuy[3371] = 20
    M.fire("TRADE_SKILL_SHOW")
    M.advance(1)
    M.give(13463, 5, true)
    GM.Crafting.AddMissing(101, 4)
    EQ(GM.realm.shopping[13463], 7, "12 needed, 5 in bags")
    EQ(GM.realm.shopping[3371], nil, "vials are left for the vendor")
    M.list(13463, 550, 10)
    M.openAH()
    GM.Crafting.StartShopping()
    M.advance(0.2)
    EQ(GM.Buy.state, "ready", "shopping ready")
    EQ(GM.Buy.offer.qty, 7, "buys 7")
    M.click(GM.AHPanel.frame.buy)
    M.advance(0.2)
    M.click(GM.AHPanel.frame.buy)
    M.advance(0.3)
    EQ(GM.realm.shopping[13463], nil, "done")
end)

TEST("mail: sale invoices are logged once and gold is collected", function()
    M.inbox = {
        { money = 9500, invoice = { type = "seller", itemName = "Runecloth", player = "Bob", bid = 10000, buyout = 10000, deposit = 0, consignment = 500, count = 20 } },
        { money = 0, items = { { 14047, 5 } }, subject = "Auction expired" },
        { money = 100000, cod = 5000 },
        { money = 50, gm = true },
    }
    local before = #GM.realm.sales
    M.openMail()
    EQ(#GM.realm.sales, before + 1, "one sale logged")
    local s = GM.realm.sales[#GM.realm.sales]
    EQ(s.kind, "sold", "sold")
    EQ(s.gold, 9500, "net gold")
    EQ(s.qty, 20, "count")
    M.fire("MAIL_INBOX_UPDATE")
    EQ(#GM.realm.sales, before + 1, "not logged twice")
    local money = M.money
    GM.Mail.Collect(true)
    M.advance(3)
    EQ(M.money - money, 9500, "collected the sale gold, not COD or GM mail")
    EQ(GM.Ledger.Totals(1).inc.mail, 9500, "ledger: mail income")
    EQ(M.countInBags(14047), 0, "gold only: items left in the mail")
    GM.Mail.Collect(false)
    M.advance(3)
    EQ(M.countInBags(14047), 5, "collect everything takes items")
end)

TEST("merchant: repair, junk, flips, vendor prices, vendor-deal sales", function()
    M.repairCost = 3000
    M.give(7073, 3, true)                       -- junk
    M.give(4500, 1, true)                       -- bought from Vendor Deals
    GM.realm.toVendor = { ["4500:0"] = 1 }
    HISTORY(8831, 5000, 5)
    M.merchant = { { id = 8831, price = 1000, stack = 1, available = 4 }, { id = 3371, price = 100, stack = 5 } }
    local money = M.money
    M.openMerchant()
    M.advance(1)
    EQ(M.countInBags(7073), 0, "junk sold")
    EQ(M.countInBags(4500), 0, "vendor-deal backpack sold")
    EQ(GM.realm.toVendor["4500:0"], nil, "owed list cleared")
    EQ(M.money - money, -3000 + 18 + 30000, "repaired, sold junk and the backpack")
    EQ(GM.db.vendorBuy[3371], 20, "vial price per unit")
    EQ(#GM.Vendor.flips, 1, "purple lotus is a vendor flip")
    EQ(GM.Vendor.flips[1].profit, math.floor(5000 * 0.95) - 1000, "flip profit")
    EQ(GM.Ledger.Totals(1).exp.merchant, 3000, "repair in the ledger")
    M.closeMerchant()
end)

TEST("merchant: items you had before aren't sold as vendor-deal items", function()
    M.give(4500, 1, true)
    GM.realm.toVendor = {}
    M.openMerchant()
    M.advance(1)
    EQ(M.countInBags(4500), 1, "kept")
    M.closeMerchant()
end)

TEST("ledger: money changes are sorted by where they happened", function()
    M.openAH()
    M.setMoney(M.money - 5000)
    M.closeAH()
    M.advance(2)
    M.fire("LOOT_READY")
    M.setMoney(M.money + 1234)
    M.fire("LOOT_CLOSED")
    M.advance(1)
    local t = GM.Ledger.Totals(1)
    CHECK((t.exp.ah or 0) >= 5000, "auction house expense")
    CHECK((t.inc.loot or 0) >= 1234, "loot income")
    local daily = GM.Ledger.Daily(14)
    EQ(#daily, 14, "14 days")
end)

TEST("farm session: loot and gold count, merchant purchases don't", function()
    HISTORY(14047, 1000, 5)
    GM.Farm.Start()
    M.give(14047, 10)
    M.fire("LOOT_READY")
    M.setMoney(M.money + 5000)
    M.fire("LOOT_CLOSED")
    M.advance(1)
    M.openMerchant()
    M.give(3371, 5)
    M.closeMerchant()
    M.advance(2)
    M.give(13463, 1)   -- loot after the merchant: counted, the vials aren't
    local s = GM.Farm.Summary()
    EQ(GM.Farm.session.items[14047], 10, "runecloth counted")
    EQ(GM.Farm.session.items[3371], nil, "vials bought at a merchant don't count")
    EQ(GM.Farm.session.items[13463], 1, "later loot counted")
    EQ(s.money, 5000, "looted gold")
    CHECK(s.itemValue >= 9500, "items valued")
    M.advance(1800)
    GM.Farm.Stop()
    local last = GM.realm.farm.sessions[#GM.realm.farm.sessions]
    CHECK(last and last.zone == "Felwood", "session saved with its zone")
    CHECK(last.gph > 20000, "gold per hour: " .. tostring(last and last.gph))
    local guide = GM.Farm.Guide()
    local felwood
    for _, g in ipairs(guide) do if g.measured and g.farm.zone == "Felwood" then felwood = g end end
    CHECK(felwood, "the guide shows your Felwood gold per hour")
    EQ(guide[1].farm.zone, "Felwood", "measured farms rank first")
end)

TEST("tooltip lines", function()
    HISTORY(14047, 1000, 5)
    local fn = TooltipDataProcessor.calls[0]
    CHECK(fn, "tooltip hook registered")
    GameTooltip.lines = {}
    fn(GameTooltip, { id = 14047 })
    local text = table.concat(GameTooltip.lines, "\n")
    CHECK(text:find("Market value"), "market line")
    CHECK(text:find("Vendor"), "vendor line")
    GameTooltip.lines = {}
    fn(GameTooltip, { id = 999999 })
    EQ(#GameTooltip.lines, 0, "nothing for unknown items")
end)

TEST("every tab builds and refreshes", function()
    HISTORY(14047, 1000, 5)
    M.openAH()
    for _, key in ipairs(GM.UI.order) do
        GM.UI.Show(key)
        EQ(GM.UI.current, key, "tab " .. key)
    end
    GM.UI.Toggle()
    CHECK(not GM.UI.frame:IsShown(), "toggle closes")
end)

TEST("deals table click selects and right click skips", function()
    M.list(4500, 10000, 1)
    M.ah.filler = 30
    M.openAH()
    GM.Scanner.Start()
    M.advance(3)
    GM.UI.Show("deals")
    local tab = GM.UI.tabs.deals.frame
    local row = tab.table.rows[1]
    CHECK(row.data and row.data.id == 4500, "first row is the backpack")
    M.click(row, "LeftButton")
    M.advance(0.2)
    EQ(GM.Buy.target and GM.Buy.target.itemID, 4500, "row click sets the buy target")
    EQ(#M.restrictedCalls, 0, "a row click doesn't buy")
    M.click(row, "RightButton")
    CHECK(not GM.Deals.Find(4500), "skipped")
end)

TEST("slash commands", function()
    GM.UI.frame:Hide()
    SlashCmdList.GOLDMASTER("")
    CHECK(GM.UI.frame:IsShown(), "/gold opens")
    SlashCmdList.GOLDMASTER("ledger")
    EQ(GM.UI.current, "ledger", "/gold ledger")
    HISTORY(14047, 1000, 5)
    M.printed = {}
    SlashCmdList.GOLDMASTER("price 14047")
    CHECK(table.concat(M.printed, "\n"):find("Market value"), "/gold price")
    SlashCmdList.GOLDMASTER("report")
    CHECK(GM.W.copy and GM.W.copy.edit:GetText():find("GoldMaster"), "/gold report")
    SlashCmdList.GOLDMASTER("help")
end)

TEST("sniper tab adds items from the input", function()
    HISTORY(14047, 1000, 5)
    GM.UI.Show("sniper")
    local tab = GM.UI.tabs.sniper.frame
    tab.max:SetText("6s")
    tab.input:SetText("14047")
    tab.input.scripts.OnEnterPressed(tab.input)
    local e = GM.Sniper.Find(14047)
    EQ(e and e.max, 600, "added at 6s")
    tab.max:SetText("")
    M.cursor = 13463
    HISTORY(13463, 1000, 3)
    tab.input.drop.scripts.OnReceiveDrag(tab.input.drop)
    EQ(GM.Sniper.Find(13463) and GM.Sniper.Find(13463).max, 700, "dropped item at 70% of market")
end)

TEST("settings check boxes write settings", function()
    GM.UI.Show("settings")
    CHECK(GM.minimapButton:IsShown(), "button shown")
    GM.emit("SETTING", "minimapHidden", true)
    CHECK(not GM.minimapButton:IsShown(), "hidden")
    GM.emit("SETTING", "minimapHidden", false)
end)

-- 1.2: bag and bank value, "you own" on tooltips, the Prices tab, gold goal, window scale, minimap button,
-- table scrolling.
local M = MOCK

local function clearBank()
    M.bags[-1] = nil
    for bag = 6, 12 do M.bags[bag] = nil end
end

TEST("inventory: bags are read and valued at what items are worth", function()
    clearBank()
    HISTORY(14047, 1000, 5)          -- Runecloth: market 10s, worth 9.5s after the cut
    M.give(14047, 30)
    M.give(11111, 1)                 -- soulbound ring: only its vendor price (8s) counts
    M.advance(2)
    local inv = GM.charInfo.inv
    EQ(inv.bags[14047], 30, "runecloth counted")
    EQ(inv.bags[11111], nil, "soulbound ring isn't an AH item")
    EQ(inv.bound, 800, "soulbound ring at vendor price")
    local bags, bank = GM.Inventory.Value(GM.charInfo)
    EQ(bags, 30 * 950 + 800, "bags value")
    EQ(bank, 0, "bank not read yet")
    local top = GM.Inventory.Top(5)
    EQ(top[1] and top[1].id, 14047, "runecloth is the most valuable stack")
end)

TEST("inventory: the bank is read when opened and counts for tooltips", function()
    clearBank()
    HISTORY(14047, 1000, 5)
    M.give(14047, 5)
    M.bags[-1] = { [1] = { id = 14047, count = 20 } }
    M.bags[6] = { [1] = { id = 13463, count = 4 } }
    M.fire("BANKFRAME_OPENED")
    M.advance(2)
    local inv = GM.charInfo.inv
    EQ(inv.bank[14047], 20, "bank slot read")
    EQ(inv.bank[13463], 4, "bank bag read")
    CHECK(inv.bankT, "bank read time stored")
    local bags, bank, alts = GM.Inventory.Count(14047)
    EQ(bags, 5, "bags count")
    EQ(bank, 20, "bank count")
    EQ(alts, 0, "no alts")
    local lines = GM.Tooltip.Lines(14047)
    local found
    for _, l in ipairs(lines) do if l[1] == "You own" then found = l[2] end end
    CHECK(found and found:find("^25"), "tooltip shows 25 owned: " .. tostring(found))
    GM.db.settings.tooltipOwned = false
    found = nil
    for _, l in ipairs(GM.Tooltip.Lines(14047)) do if l[1] == "You own" then found = true end end
    CHECK(not found, "owned line can be turned off")
    GM.db.settings.tooltipOwned = true
    M.fire("BANKFRAME_CLOSED")
    CHECK(not GM.Inventory.bankOpen, "bank closed")
    clearBank()
end)

TEST("inventory: alts on this realm count, other realms don't", function()
    HISTORY(14047, 1000, 5)
    GM.db.chars["alt-1"] = { name = "Alt", realmKey = GM.realmKey(), money = 50000,
        inv = { bags = { [14047] = 10 }, bank = {}, bound = 0, bankBound = 0 } }
    GM.db.chars["far-1"] = { name = "Far", realmKey = "Elsewhere-Horde", money = 1,
        inv = { bags = { [14047] = 99 }, bank = {}, bound = 0, bankBound = 0 } }
    local _, _, alts = GM.Inventory.Count(14047)
    EQ(alts, 10, "alt's runecloth counts, the other realm's doesn't")
    local chars, total = GM.Inventory.RealmChars()
    local names = {}
    for _, c in ipairs(chars) do names[c.name] = true end
    CHECK(names.Alt and not names.Far, "only this realm's characters")
    CHECK(total >= 10 * 950, "alt's items in the total")
    GM.db.chars["alt-1"], GM.db.chars["far-1"] = nil, nil
end)

TEST("inventory: bank IDs come from Enum.BagIndex when the client has it", function()
    local old = Enum.BagIndex
    Enum.BagIndex = { Backpack = 0, Bank = -1, BankBag_1 = 6, CharacterBankTab_1 = 12, Reagentbank = -3, Bag_1 = 1 }
    local ids = GM.Inventory.BankIDs()
    EQ(table.concat(ids, ","), "-3,-1,6,12", "bank, reagent bank, bank bags and tabs, no player bags")
    Enum.BagIndex = old
    EQ(table.concat(GM.Inventory.BankIDs(), ","), "-1,6,7,8,9,10,11,12", "classic layout without Enum.BagIndex")
end)

TEST("tooltip: Shift stack price follows the setting", function()
    HISTORY(14047, 1000, 5)
    M.shift = true
    local lines = GM.Tooltip.Lines(14047, 20)
    CHECK(lines[1][1]:find("x20"), "stack price with Shift")
    GM.db.settings.tooltipShiftStack = false
    lines = GM.Tooltip.Lines(14047, 20)
    CHECK(not lines[1][1]:find("x20"), "single price when turned off")
    GM.db.settings.tooltipShiftStack = true
    M.shift = false
end)

TEST("prices tab: search, select, charts", function()
    HISTORY(14047, 1000, 10)
    HISTORY(13463, 500, 3)
    GM.realm.prices[14047].qd = { [GM.today() - 1] = 40, [GM.today() - 2] = 55 }
    GM.db.itemNames["runecloth"] = 14047
    GM.db.itemNames["dreamfoil"] = 13463
    GM.Prices.version = (GM.Prices.version or 0) + 1
    GM.UI.Show("prices")
    local f = GM.UI.tabs.prices.frame
    EQ(#f.table.data, 2, "both items listed")
    EQ(f.table.data[1].id, 14047, "sorted by market, highest first")
    f.search:SetText("dream")
    f.search.scripts.OnTextChanged(f.search, true)
    M.advance(0.5)
    EQ(#f.table.data, 1, "search filters by name")
    EQ(f.table.data[1].id, 13463, "dreamfoil found")
    M.click(f.table.rows[1], "LeftButton")
    EQ(f.table.selected and f.table.selected.id, 13463, "click selects")
    CHECK(f.detail.stats:GetText():find("3 days seen"), "history summary: " .. tostring(f.detail.stats:GetText()))
    -- a link put in the search box selects that item
    f.search:SetText("|cffffffff|Hitem:14047::::|h[Runecloth]|h|r")
    f.search.scripts.OnTextChanged(f.search, true)
    M.advance(0.5)
    EQ(#f.table.data, 2, "link clears the search")
    CHECK(f.detail.stats:GetText():find("10 days seen"), "runecloth selected by link")
    CHECK(f.detail.supply.tips[29] and f.detail.supply.tips[29]:find("40 on sale"), "supply chart has yesterday")
    -- right click snipes at 70 %
    local row
    for _, r in ipairs(f.table.rows) do if r.data and r.data.id == 13463 then row = r end end
    M.click(row, "RightButton")
    EQ(GM.Sniper.Find(13463) and GM.Sniper.Find(13463).max, 350, "right click adds a snipe at 70%")
    f.search:SetText("")
    f.search.scripts.OnTextChanged(f.search, true)
    M.advance(0.5)
    GM.UI.frame:Hide()
end)

TEST("slash: prices and goal", function()
    HISTORY(14047, 1000, 5)
    SlashCmdList.GOLDMASTER("prices 14047")
    EQ(GM.UI.current, "prices", "/gold prices <item> opens the tab")
    SlashCmdList.GOLDMASTER("goal 10,000")
    EQ(GM.db.settings.goldGoal, 10000 * 10000, "/gold goal sets the goal in copper")
    GM.UI.Show("dashboard")
    local f = GM.UI.tabs.dashboard.frame
    CHECK(f.goal:IsShown() and not f.goalHint:IsShown(), "goal bar shown")
    CHECK(f.goal.text:GetText():find("Gold goal"), "goal text")
    SlashCmdList.GOLDMASTER("goal 0")
    EQ(GM.db.settings.goldGoal, 0, "goal cleared")
    GM.UI.Refresh("dashboard")
    CHECK(not f.goal:IsShown() and f.goalHint:IsShown(), "hint instead of the bar")
    M.printed = {}
    SlashCmdList.GOLDMASTER("goal abc")
    CHECK(table.concat(M.printed, "\n"):find("Usage"), "bad goal shows usage")
    GM.UI.frame:Hide()
end)

TEST("window scale is clamped", function()
    GM.UI.Show("settings")
    GM.db.settings.uiScale = 3
    GM.emit("SETTING", "uiScale", 3)
    EQ(GM.db.settings.uiScale, 1.5, "clamped to 150%")
    GM.db.settings.uiScale = 1
    GM.emit("SETTING", "uiScale", 1)
    GM.UI.frame:Hide()
end)

TEST("minimap button: tooltip and clicks", function()
    HISTORY(14047, 1000, 5)
    GM.db.settings.goldGoal = 100000000
    local b = GM.minimapButton
    b.scripts.OnEnter(b)
    local text = table.concat(GameTooltip.lines, "\n")
    CHECK(text:find("Gold goal"), "goal in the tooltip")
    CHECK(text:find("Shift%+click"), "click hints")
    GM.db.settings.goldGoal = 0
    GM.UI.frame:Hide()
    M.shift = true
    b.scripts.OnClick(b, "LeftButton")
    M.shift = false
    EQ(GM.UI.current, "prices", "Shift+click opens Prices")
    b.scripts.OnClick(b, "LeftButton")
    CHECK(not GM.UI.frame:IsShown(), "click toggles the window")
end)

TEST("tables: scrollbar and sort arrows", function()
    for i = 1, 60 do
        M.item(30000 + i, { name = "Thing " .. i, quality = 1, sell = 1, commodity = true })
        HISTORY(30000 + i, 1000 + i, 3)
    end
    GM.Prices.version = (GM.Prices.version or 0) + 1
    GM.UI.Show("prices")
    local t = GM.UI.tabs.prices.frame.table
    CHECK(#t.data >= 60, "many rows")
    CHECK(t.track:IsShown(), "scrollbar shown when rows overflow")
    t.scripts.OnMouseWheel(t, -1)
    EQ(t.offset, 3, "wheel scrolls three rows")
    t.track.scripts.OnClick(t.track)
    CHECK(t.offset ~= 3, "track click pages")
    CHECK(t.columns[2].header.arrow:IsShown(), "arrow on the sorted column")
    t.columns[1].header.scripts.OnClick(t.columns[1].header)
    CHECK(t.columns[1].header.arrow:IsShown() and not t.columns[2].header.arrow:IsShown(), "arrow moves with the sort")
    for i = 1, 60 do GM.realm.prices[30000 + i] = nil end
    GM.UI.frame:Hide()
end)

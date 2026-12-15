-- /gold report: what this client supports and how the addon is doing, in a box to copy and paste back
-- to the developer after testing.
local _, ns = ...
local Report = {}
ns.Report = Report

-- Things only the live client can confirm. Shown in the report with what the addon has seen so far.
Report.CHECKS = {
    { key = "scan", text = "A full scan finishes (Deals tab > Scan) and stores prices" },
    { key = "buy", text = "Buying a deal or a snipe works with one click (gear) / two clicks (stackables)" },
    { key = "post", text = "Posting from the Sell tab works with one click per item" },
    { key = "cancel", text = "Cancel scan finds undercut auctions and cancelling works" },
    { key = "tooltip", text = "Prices show on item tooltips" },
    { key = "mail", text = "Auction sale mails are logged (Ledger tab) and Collect gold works" },
    { key = "junk", text = "Junk is sold and gear repaired at a merchant" },
    { key = "craft", text = "Opening a profession window fills the Crafting tab" },
    { key = "farm", text = "A farm session counts looted gold and items" },
    { key = "calendar", text = "The in-game calendar gave holiday dates for the price outlook" },
    { key = "bank", text = "Opening the bank reads its items (Dashboard > Items, bags + bank)" },
}

local seen = {}
local function mark(key) return function() seen[key] = true end end
ns.listen("SCAN_DONE", mark("scan"))
ns.listen("BOUGHT", mark("buy"))
ns.listen("POSTED", mark("post"))
ns.on("AUCTION_CANCELED", mark("cancel"))
ns.listen("SALE_LOGGED", mark("mail"))
ns.listen("RECIPES_UPDATED", mark("craft"))
ns.listen("FARM_UPDATE", mark("farm"))
ns.listen("REPAIRED", mark("junk"))
Report.seen = seen

local function has(tbl, name)
    return tbl and type(tbl[name]) == "function" and "yes" or "NO"
end

function Report.Text()
    local out = {}
    local function add(fmt, ...) out[#out + 1] = select("#", ...) > 0 and string.format(fmt, ...) or fmt end
    local version, build, _, iface = GetBuildInfo()
    add("GoldMaster %s report", ns.version)
    add("Client %s (%s), interface %s, project %s", tostring(version), tostring(build), tostring(iface), tostring(WOW_PROJECT_ID))
    add("Realm key: %s", ns.realmKey())
    add("")
    add("Prices: %d items, last scan %s (%d items, %s results), %d scans",
        ns.Prices.Count(), ns.ago(ns.realm.lastScan), ns.realm.lastScanItems or 0,
        tostring(ns.realm.lastScanResults or "?"), ns.realm.scans or 0)
    if ns.Scanner.lastDuration then add("Last scan took %d s", ns.Scanner.lastDuration) end
    add("Scanner state: %s %s", ns.Scanner.state, ns.Scanner.message or "")
    local st = ns.AH.stats
    add("Searches %d, retries %d, timeouts %d, dropped by throttle %d", st.searches, st.retries, st.timeouts, st.dropped)
    add("Buy: %s %s | Post: %s %s | Cancel: %s", ns.Buy.state, ns.Buy.message or "", ns.Post.state,
        ns.Post.message or "", ns.Cancel.state)
    add("Deals %d, snipe list %d, recipes %d, farm sessions %d, sales logged %d", #ns.Deals.list,
        #ns.realm.snipe, (function() local n = 0 for _ in pairs(ns.char.recipes) do n = n + 1 end return n end)(),
        #ns.realm.farm.sessions, #ns.realm.sales)
    add("")
    add("API: TooltipDataProcessor %s, ItemLocation %s, SellAllJunkItems %s, GetRecipeSchematic %s, ReplicateItems %s",
        TooltipDataProcessor and "yes" or "NO", ItemLocation and "yes" or "NO",
        has(C_MerchantFrame, "SellAllJunkItems"), has(C_TradeSkillUI, "GetRecipeSchematic"),
        has(C_AuctionHouse, "ReplicateItems"))
    add("Tooltip hook: %s", tostring(ns.Tooltip.hooked))
    local inv = ns.charInfo.inv
    local bankItems = 0
    for _ in pairs(inv and inv.bank or {}) do bankItems = bankItems + 1 end
    if inv and inv.bankT and bankItems > 0 then seen.bank = true end
    add("Bank containers tried: %s (Enum.BagIndex %s). Bank read %s, %d kinds of item",
        table.concat(ns.Inventory.BankIDs(), ","), (Enum and Enum.BagIndex) and "yes" or "NO",
        ns.ago(inv and inv.bankT), bankItems)
    if ns.Outlook.calendar then seen.calendar = true end
    add("Item names indexed: %d. Calendar read: %s. Outlook rows: %d, investments: %d",
        ns.Names.Count(), ns.ago(ns.realm.calendarRead), #ns.Outlook.Build(),
        (function() local n = 0 for _ in pairs(ns.realm.invest) do n = n + 1 end return n end)())
    -- items whose classic ID is a different item on Forever (guide and outlook data)
    local mism = {}
    for id, m in pairs(ns.Names.mismatch) do
        mism[#mism + 1] = string.format("%d is \"%s\" here, expected \"%s\"", id, m.actual, m.expected)
    end
    table.sort(mism)
    add("Item IDs that differ on Forever: %s", #mism == 0 and "none seen" or table.concat(mism, "; "))
    local unresolved = {}
    local function check(ref)
        if type(ref) == "table" and not ref[1] and not ns.Names.Find(ref[2]) then unresolved[ref[2]] = true end
    end
    for _, f in ipairs(ns.FARMS) do for _, r in ipairs(f.items or {}) do check(r) end end
    for _, e in ipairs(ns.OUTLOOK.events) do for _, r in ipairs(e.items) do check(r) end end
    local names = {}
    for n in pairs(unresolved) do names[#names + 1] = n end
    table.sort(names)
    add("Forever-only items not seen in a scan yet: %s", #names == 0 and "none" or table.concat(names, ", "))
    add("")
    add("Seen working this session:")
    for _, c in ipairs(Report.CHECKS) do
        add("  [%s] %s", seen[c.key] and "x" or " ", c.text)
    end
    add("")
    add("Last errors:")
    if #ns.errors == 0 then add("  none") end
    for _, e in ipairs(ns.errors) do add("  " .. e) end
    return table.concat(out, "\n")
end

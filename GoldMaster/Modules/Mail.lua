-- Mail: logs auction sales and purchases from the auction house's invoice mails (each mail once), and
-- collects gold (and items) from the inbox in one go, with a short pause between mails like the game's
-- own Open All. COD mail and GM mail are never touched.
local _, ns = ...
local Mail = {}
ns.Mail = Mail

Mail.open = false
Mail.collecting = false

local DELAY = 0.35

local function seenSet()
    ns.realm.mailSeen = ns.realm.mailSeen or {}
    return ns.realm.mailSeen
end

-- Item name -> itemID (sale mails only carry the name): the shared name index, or a walk over the price
-- database when the name isn't indexed yet.
local misses = {}   -- names not found during this mailbox visit (random-suffix gear never is)
local function idFromName(name)
    if not name then return nil end
    local id = ns.Names.Find(name)
    if id or misses[name] then return id end
    for itemID in pairs(ns.realm.prices) do
        if ns.Names.Learn(itemID) == name then return itemID end
    end
    misses[name] = true
    return nil
end

local function logInbox()
    if not ns.db.settings.logMail then return end
    local seen = seenSet()
    local now = time()
    for i = 1, GetInboxNumItems() do
        local _, _, sender, subject, money, _, daysLeft = GetInboxHeaderInfo(i)
        local invoiceType, itemName, playerName, bid, _, deposit, consignment, _, _, _, count = GetInboxInvoiceInfo(i)
        if invoiceType == "seller" or invoiceType == "buyer" then
            -- when the mail was sent, to the hour: stays the same while daysLeft counts down
            local sent = math.floor((now - (30 - (daysLeft or 30)) * 86400) / 3600)
            local key = table.concat({ invoiceType, itemName or "", playerName or "", tostring(bid or 0), tostring(money or 0), sent }, "|")
            -- the same mail seen an hour later rounds to a neighbouring hour: check both
            local key2 = table.concat({ invoiceType, itemName or "", playerName or "", tostring(bid or 0), tostring(money or 0), sent - 1 }, "|")
            if not seen[key] and not seen[key2] then
                seen[key] = now
                local entry = {
                    t = now, name = itemName, id = idFromName(itemName), qty = count or 1,
                    kind = invoiceType == "seller" and "sold" or "bought",
                    gold = invoiceType == "seller" and (money or ((bid or 0) - (consignment or 0) + (deposit or 0))) or (bid or 0),
                    who = playerName,
                }
                table.insert(ns.realm.sales, entry)
                ns.emit("SALE_LOGGED", entry)
            end
        end
    end
    -- forget mails older than 35 days, and keep the log to 2000 entries
    for k, t in pairs(seen) do
        if now - t > 35 * 86400 then seen[k] = nil end
    end
    local sales = ns.realm.sales
    while #sales > 2000 do table.remove(sales, 1) end
end
Mail.LogInbox = logInbox

local function skip(i)
    local _, _, _, _, _, cod, _, _, _, _, _, _, isGM = GetInboxHeaderInfo(i)
    return isGM or (cod and cod > 0)
end

-- Collects from the last mail to the first (taking mail doesn't shift the ones before it).
-- goldOnly: leave items in the mail (no bag space needed).
function Mail.Collect(goldOnly)
    if not Mail.open or Mail.collecting then return end
    logInbox()
    Mail.collecting = true
    local before = GetMoney()
    local i = GetInboxNumItems()
    local function step()
        if not Mail.open or not Mail.collecting then Mail.collecting = false ns.emit("MAIL_COLLECT", false) return end
        while i >= 1 do
            if not skip(i) then
                local _, _, _, _, money, _, _, itemCount = GetInboxHeaderInfo(i)
                if money and money > 0 then
                    TakeInboxMoney(i)
                    ns.after(DELAY, step)
                    return
                end
                if not goldOnly and itemCount and itemCount > 0 then
                    if (C_Container.CalculateTotalNumberOfFreeBagSlots() or 0) <= 0 then
                        ns.print("Bags are full.")
                        break
                    end
                    AutoLootMailItem(i)
                    ns.after(DELAY, step)
                    return
                end
            end
            i = i - 1
        end
        Mail.collecting = false
        ns.print("Collected %s from the mailbox.", ns.money(GetMoney() - before))
        ns.emit("MAIL_COLLECT", false)
    end
    ns.emit("MAIL_COLLECT", true)
    step()
end

function Mail.Stop() Mail.collecting = false end

ns.on("MAIL_SHOW", function()
    Mail.open = true
    wipe(misses)
    ns.emit("MAIL_OPEN", true)
end)

ns.on("MAIL_CLOSED", function()
    Mail.open = false
    Mail.collecting = false
    ns.emit("MAIL_OPEN", false)
end)

ns.on("MAIL_INBOX_UPDATE", function()
    if Mail.open then logInbox() end
end)

-- Sales in the last `days` days: { count, gold, byItem = { name -> { qty, gold } } }
function Mail.SalesSummary(days)
    local since = time() - days * 86400
    local out = { count = 0, gold = 0, byItem = {} }
    for _, s in ipairs(ns.realm.sales) do
        if s.kind == "sold" and s.t >= since then
            out.count = out.count + 1
            out.gold = out.gold + (s.gold or 0)
            local k = s.name or "?"
            local b = out.byItem[k] or { qty = 0, gold = 0 }
            b.qty, b.gold = b.qty + (s.qty or 1), b.gold + (s.gold or 0)
            out.byItem[k] = b
        end
    end
    return out
end

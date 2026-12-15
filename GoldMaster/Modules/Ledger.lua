-- Gold ledger: every change in your gold, sorted by where it happened (auction house, merchant, mail,
-- trade, loot, quests, other), per day; gold on every character; this session's gold per hour.
local _, ns = ...
local Ledger = {}
ns.Ledger = Ledger

local KEEP_DAYS = 90
local context = {}      -- open windows: ah, merchant, mail, trade, loot
local questUntil = 0
local lastMoney
Ledger.session = { start = nil, money = 0, gained = 0, spent = 0 }

Ledger.SOURCES = { "ah", "mail", "merchant", "loot", "quest", "trade", "other" }
Ledger.LABEL = { ah = "Auction house", mail = "Mail", merchant = "Merchants", loot = "Loot",
                 quest = "Quests", trade = "Trade", other = "Other" }

-- Where a money change right now comes from.
function Ledger.Source()
    if context.ah then return "ah" end
    if context.mail then return "mail" end
    if context.merchant then return "merchant" end
    if context.trade then return "trade" end
    if context.loot then return "loot" end
    if GetTime() < questUntil then return "quest" end
    return "other"
end

local function day(d)
    local g = ns.realm.gold
    local key = d or ns.today()
    local e = g[key]
    if not e then
        e = { inc = {}, exp = {} }
        g[key] = e
        for k in pairs(g) do
            if k < key - KEEP_DAYS then g[k] = nil end
        end
    end
    return e
end

local function onMoney()
    local now = GetMoney()
    ns.charInfo.money = now
    ns.charInfo.updated = time()
    if not lastMoney then lastMoney = now return end
    local delta = now - lastMoney
    lastMoney = now
    if delta == 0 then return end
    local src = Ledger.Source()
    local e = day()
    if delta > 0 then
        e.inc[src] = (e.inc[src] or 0) + delta
        Ledger.session.gained = Ledger.session.gained + delta
    else
        e.exp[src] = (e.exp[src] or 0) - delta
        Ledger.session.spent = Ledger.session.spent - delta
    end
    ns.emit("MONEY", delta, src)
end

local function set(key, value)
    return function() context[key] = value end
end

ns.on("AUCTION_HOUSE_SHOW", set("ah", true))
ns.on("AUCTION_HOUSE_CLOSED", function() ns.after(1, function() context.ah = nil end) end)
ns.on("MERCHANT_SHOW", set("merchant", true))
ns.on("MERCHANT_CLOSED", function() ns.after(1, function() context.merchant = nil end) end)
ns.on("MAIL_SHOW", set("mail", true))
ns.on("MAIL_CLOSED", function() ns.after(1, function() context.mail = nil end) end)
ns.on("TRADE_SHOW", set("trade", true))
ns.on("TRADE_CLOSED", function() ns.after(2, function() context.trade = nil end) end)
ns.on("LOOT_READY", set("loot", true))
ns.on("LOOT_CLOSED", function() ns.after(0.5, function() context.loot = nil end) end)
ns.on("QUEST_TURNED_IN", function() questUntil = GetTime() + 2 end)
ns.on("PLAYER_MONEY", onMoney)

ns.listen("LOGIN", function()
    lastMoney = GetMoney()
    ns.charInfo.money = lastMoney
    ns.charInfo.updated = time()
    Ledger.session.start = time()
    Ledger.session.money = lastMoney
end)

function Ledger.IsOpen(key) return context[key] end

-- Income and expenses over the last `days` days (1 = today): inc[src], exp[src], totals.
function Ledger.Totals(days)
    local today = ns.today()
    local inc, exp, ti, te = {}, {}, 0, 0
    for d = today - days + 1, today do
        local e = ns.realm.gold[d]
        if e then
            for k, v in pairs(e.inc) do inc[k] = (inc[k] or 0) + v; ti = ti + v end
            for k, v in pairs(e.exp) do exp[k] = (exp[k] or 0) + v; te = te + v end
        end
    end
    return { inc = inc, exp = exp, income = ti, expense = te, net = ti - te }
end

-- Net per day for the last `days` days, oldest first: { { day, net }, ... }
function Ledger.Daily(days)
    local today, out = ns.today(), {}
    for d = today - days + 1, today do
        local e = ns.realm.gold[d]
        local net = 0
        if e then
            for _, v in pairs(e.inc) do net = net + v end
            for _, v in pairs(e.exp) do net = net - v end
        end
        out[#out + 1] = { d, net }
    end
    return out
end

-- Every character this addon has seen, richest first: { name, realm, class, money, updated }
function Ledger.Characters()
    local out, total = {}, 0
    for _, c in pairs(ns.db.chars) do
        if c.money then
            out[#out + 1] = c
            total = total + c.money
        end
    end
    table.sort(out, function(a, b) return a.money > b.money end)
    return out, total
end

function Ledger.SessionRate()
    local s = Ledger.session
    if not s.start then return 0, 0 end
    local hours = math.max((time() - s.start) / 3600, 1 / 60)
    local net = s.gained - s.spent
    return net, net / hours
end

-- GoldMaster: core. Events, message bus, timers, saved variables, money and item helpers.
local ADDON, ns = ...
ns.name = ADDON
ns.version = "1.3.0"

local floor, format, tonumber, type, pairs, ipairs = math.floor, string.format, tonumber, type, pairs, ipairs

---------------------------------------------------------------------------------------------------
-- Errors: every handler runs through ns.safe so one broken module can't take the others down.
-- The last errors are kept for /gold report.
---------------------------------------------------------------------------------------------------
ns.errors = {}
local function record(err)
    local list = ns.errors
    list[#list + 1] = format("%s %s", date and date("%H:%M:%S") or "", tostring(err))
    if #list > 20 then table.remove(list, 1) end
end
ns.recordError = record

function ns.safe(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then record(err) end
    return ok, err
end

---------------------------------------------------------------------------------------------------
-- Game events (several handlers per event) and the internal message bus.
---------------------------------------------------------------------------------------------------
local frame = CreateFrame("Frame")
ns.frame = frame
local handlers = {}

function ns.on(event, fn)
    local list = handlers[event]
    if not list then
        list = {}
        handlers[event] = list
        frame:RegisterEvent(event)
    end
    list[#list + 1] = fn
end

frame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        ns.safe(list[i], event, ...)
    end
end)

local listeners = {}
function ns.listen(msg, fn)
    listeners[msg] = listeners[msg] or {}
    table.insert(listeners[msg], fn)
end

function ns.emit(msg, ...)
    local list = listeners[msg]
    if not list then return end
    for i = 1, #list do
        ns.safe(list[i], ...)
    end
end

---------------------------------------------------------------------------------------------------
-- Timers
---------------------------------------------------------------------------------------------------
function ns.after(seconds, fn)
    C_Timer.After(seconds, function() ns.safe(fn) end)
end

function ns.every(seconds, fn)
    return C_Timer.NewTicker(seconds, function() ns.safe(fn) end)
end

-- Runs fn at most once per `seconds`, the last call wins (UI refreshes).
function ns.debounce(seconds, fn)
    local pending = false
    return function()
        if pending then return end
        pending = true
        ns.after(seconds, function()
            pending = false
            fn()
        end)
    end
end

---------------------------------------------------------------------------------------------------
-- Output
---------------------------------------------------------------------------------------------------
ns.COLOR = "ffd700"
function ns.print(fmt, ...)
    local msg = select("#", ...) > 0 and format(fmt, ...) or tostring(fmt)
    print("|cff" .. ns.COLOR .. "GoldMaster|r: " .. msg)
end

function ns.debug(fmt, ...)
    if ns.db and ns.db.settings.debug then
        ns.print("|cff888888" .. format(fmt, ...) .. "|r")
    end
end

---------------------------------------------------------------------------------------------------
-- Money
---------------------------------------------------------------------------------------------------
local GOLD, SILVER, COPPER = "|cffffd700", "|cffc7c7cf", "|cffeda55f"

-- 123456 -> "12g 34s 56c" with coloured letters. Zero parts are left out ("5g", "3s 20c").
function ns.money(copper, plain)
    if not copper then return plain and "-" or "|cff808080-|r" end
    copper = floor(copper + 0.5)
    local neg = copper < 0
    if neg then copper = -copper end
    local g, s, c = floor(copper / 10000), floor(copper / 100) % 100, copper % 100
    local parts = {}
    if plain then
        if g > 0 then parts[#parts + 1] = g .. "g" end
        if s > 0 then parts[#parts + 1] = s .. "s" end
        if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
    else
        if g > 0 then parts[#parts + 1] = ns.bigNumber(g) .. GOLD .. "g|r" end
        if s > 0 then parts[#parts + 1] = s .. SILVER .. "s|r" end
        if c > 0 or #parts == 0 then parts[#parts + 1] = c .. COPPER .. "c|r" end
    end
    return (neg and "-" or "") .. table.concat(parts, " ")
end

-- Short form for lists: gold only above 10g ("1,234g"), otherwise the full form.
function ns.moneyShort(copper)
    if not copper then return "|cff808080-|r" end
    if math.abs(copper) >= 100000 then
        local neg = copper < 0 and "-" or ""
        return neg .. ns.bigNumber(floor(math.abs(copper) / 10000)) .. GOLD .. "g|r"
    end
    return ns.money(copper)
end

function ns.bigNumber(n)
    local s = tostring(floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

-- "1g 20s", "1.5g", "120s", "35c", "250" (copper) -> copper. nil when it isn't a price.
function ns.parseMoney(text)
    if type(text) == "number" then return floor(text) end
    if type(text) ~= "string" then return nil end
    text = text:lower():gsub("%s+", "")
    if text == "" then return nil end
    if text:match("^%d+$") then return tonumber(text) end
    local total, found = 0, false
    for num, unit in text:gmatch("([%d%.]+)([gsc])") do
        local n = tonumber(num)
        if not n then return nil end
        found = true
        total = total + n * (unit == "g" and 10000 or unit == "s" and 100 or 1)
    end
    if not found then return nil end
    local leftover = text:gsub("[%d%.]+[gsc]", "")
    if leftover ~= "" then return nil end
    return floor(total + 0.5)
end

---------------------------------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------------------------------
function ns.itemID(link)
    if type(link) == "number" then return link end
    if type(link) ~= "string" then return nil end
    local id = link:match("item:(%d+)")
    return id and tonumber(id) or tonumber(link)
end

function ns.round(x) return floor(x + 0.5) end

-- "itemID:suffixID" from a link: tells random-suffix versions ("of the Eagle") apart.
function ns.itemString(link, fallbackID)
    if type(link) == "string" then
        local id, rest = link:match("item:(%d+)([:%-%d]*)")
        if id then
            local parts = {}
            for p in (rest .. ":"):gmatch("([^:]*):") do parts[#parts + 1] = p end
            -- item:id:enchant:gem1:gem2:gem3:gem4:suffix; rest starts with ":", so parts[1] is "",
            -- parts[2] the enchant, parts[3..6] the gems and parts[7] the suffix
            local suffix = tonumber(parts[7] or "") or 0
            return id .. ":" .. suffix
        end
    end
    return fallbackID and (fallbackID .. ":0") or nil
end

-- A shallow copy of the first `max` entries of a list (unpack() fails on very long lists).
function ns.copy(list, max)
    local out = {}
    for i = 1, math.min(#list, max or #list) do out[i] = list[i] end
    return out
end

function ns.pct(x) return format("%d%%", floor(x * 100 + 0.5)) end

function ns.today() return floor(time() / 86400) end

function ns.ago(t)
    if not t then return "never" end
    local d = time() - t
    if d < 60 then return "just now" end
    if d < 3600 then return floor(d / 60) .. " min ago" end
    if d < 86400 then return floor(d / 3600) .. " h ago" end
    return floor(d / 86400) .. " d ago"
end

---------------------------------------------------------------------------------------------------
-- Saved variables
---------------------------------------------------------------------------------------------------
ns.DEFAULTS = {
    settings = {
        debug = false,
        tooltip = true,
        tooltipShiftStack = true,  -- hold Shift on a stack for the whole stack's price
        tooltipOwned = true,       -- how many you own (bags, bank, alts) on item tooltips
        sound = true,
        flash = true,
        -- deals
        minProfit = 500,           -- copper per item
        flipDiscount = 0.30,       -- 30 % under market counts as a resale deal
        flipMinDays = 3,           -- days of price history needed before a resale deal is trusted
        includeDisenchant = true,
        maxSpend = 0,              -- per session, 0 = no cap
        -- posting
        duration = 2,              -- 1 = 12 h, 2 = 24 h, 3 = 48 h
        undercut = 1,              -- copper
        undercutPct = 0,           -- or a fraction of the price, whichever is bigger
        minPricePct = 0.70,        -- never post below 70 % of market
        noCompetitionPct = 1.25,   -- price when nobody else sells it: market x 1.25
        vendorMargin = 1.15,       -- an item is worth listing when AH (after 5 % cut) pays 15 % over vendor
        -- merchant
        autoRepair = true,
        autoSellJunk = true,
        sellDeals = true,          -- sell what Vendor Deals bought at the next merchant
        -- mail
        logMail = true,
        -- farming
        farmHud = true,            -- gold-per-hour overlay during farm sessions
        farmTab = "all",           -- the farm guide's open tab
        -- price outlook
        outlookMinPrice = 500,     -- ignore items cheaper than this (copper)
        -- minimap
        minimap = { angle = 200 },
        minimapHidden = false,
        -- window
        uiScale = 1,
        goldGoal = 0,              -- copper on all characters; 0 = no goal
        window = {},
        ahPanel = true,
        ahPanelTab = "buy",        -- the auction house panel's open tab
        ahPanelCollapsed = false,
        lastTab = "dashboard",
    },
    realms = {},
    chars = {},
    vendorBuy = {},      -- itemID -> cheapest merchant price seen (per unit)
    noVendor = {},       -- itemID -> true when a merchant refused to buy it
    recipes = {},        -- recipeID -> recipe, from every character (for the price outlook)
    itemNames = {},      -- lower-case item name -> itemID
}

ns.REALM_DEFAULTS = {
    prices = {},         -- itemID -> { m = min, q = qty, t = time, d = { [day] = daily min } }
    lastScan = nil,
    lastScanItems = 0,
    scans = 0,
    snipe = {},          -- list of { id, max, want, on }
    noSell = {},         -- itemID -> true: never offered for posting
    sales = {},          -- list of { t, id, name, qty, gold, kind } (kind: sold, bought, expired, cancelled)
    purchases = {},
    gold = {},           -- [day] = { inc = {}, exp = {} } by source
    farm = { sessions = {} },
    shopping = {},       -- itemID -> qty to buy
    invest = {},         -- itemID -> { qty, cost, t }: bought from the price outlook
    investRealized = 0,  -- profit from investments sold
    outlookHide = {},    -- itemID -> day it shows again
}

local function merge(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            merge(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end
ns.merge = merge

function ns.realmKey()
    local realm = GetRealmName() or "?"
    local faction = UnitFactionGroup("player") or "Neutral"
    return realm .. "-" .. faction
end

function ns.charKey()
    return UnitGUID("player") or ((UnitName("player") or "?") .. "-" .. (GetRealmName() or "?"))
end

local function initDB()
    GoldMasterDB = GoldMasterDB or {}
    GoldMasterCharDB = GoldMasterCharDB or {}
    local db = merge(GoldMasterDB, ns.DEFAULTS)
    ns.db = db
    local rk = ns.realmKey()
    db.realms[rk] = merge(db.realms[rk] or {}, ns.REALM_DEFAULTS)
    ns.realm = db.realms[rk]
    local ck = ns.charKey()
    db.chars[ck] = db.chars[ck] or {}
    ns.charInfo = db.chars[ck]
    ns.charInfo.name = UnitName("player")
    ns.charInfo.realm = GetRealmName()
    ns.charInfo.realmKey = rk
    local _, class = UnitClass("player")
    ns.charInfo.class = class
    ns.char = merge(GoldMasterCharDB, { recipes = {}, professions = {} })
end

-- Saved variables are loaded by ADDON_LOADED, but the character's GUID, realm and faction are only
-- dependable from PLAYER_LOGIN, so everything starts there.
ns.on("PLAYER_LOGIN", function()
    initDB()
    ns.loaded = true
    ns.emit("DB_READY")
    ns.emit("LOGIN")
end)

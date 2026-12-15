-- A small WoW: Forever client for tests: frames, events, timers, and a simulated auction house, bags,
-- mailbox, merchant and profession window.
--
-- Strict where it matters:
--  * restricted auction house calls (buy, post, cancel) raise unless made inside MOCK.click(), only one
--    per click, and only as the first game API call of the click (Forever blocks a purchase that comes
--    after other addon work in the same click);
--  * every C_ namespace access is logged so the runner can check it exists on the Forever client.
MOCK = { errors = {}, printed = {}, now = 1000, epoch = 1765800000, timers = {}, frames = {}, nsAccess = {} }
local M = MOCK

---------------------------------------------------------------------------------------------------
-- Clock and timers
---------------------------------------------------------------------------------------------------
function GetTime() return M.now end
function time() return M.epoch + math.floor(M.now - 1000) end
date = os.date
function debugprofilestop() return M.now * 1000 end

local function addTimer(delay, fn, ticker)
    local t = { at = M.now + delay, fn = fn, ticker = ticker, interval = delay, cancelled = false }
    function t:Cancel() self.cancelled = true end
    function t:IsCancelled() return self.cancelled end
    table.insert(M.timers, t)
    return t
end

C_Timer = {
    After = function(d, fn) addTimer(d, fn) end,
    NewTimer = function(d, fn) return addTimer(d, fn) end,
    NewTicker = function(d, fn) return addTimer(d, fn, true) end,
}

local function protect(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then table.insert(M.errors, tostring(err)) end
end

-- Runs everything due within `seconds`, in time order.
function M.advance(seconds)
    local target = M.now + (seconds or 0)
    for _ = 1, 100000 do
        local nextT
        for _, t in ipairs(M.timers) do
            if not t.cancelled and t.at <= target and (not nextT or t.at < nextT.at) then nextT = t end
        end
        if not nextT then break end
        M.now = math.max(M.now, nextT.at)
        if nextT.ticker then nextT.at = nextT.at + nextT.interval else nextT.cancelled = true end
        protect(nextT.fn, nextT)
    end
    M.now = target
    for i = #M.timers, 1, -1 do if M.timers[i].cancelled then table.remove(M.timers, i) end end
end

---------------------------------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------------------------------
local eventFrames = {}
M.noopMethods = {}   -- widget methods the mock doesn't implement (listed with GM_DUMP_METHODS=1)
local Frame = {}
Frame.__index = function(self, k)
    local v = rawget(Frame, k)
    if v ~= nil then return v end
    -- any other widget method is a no-op returning nothing (fields stay nil)
    if type(k) == "string" and k:match("^%u") then
        M.noopMethods[k] = true
        return function() end
    end
    return nil
end

function Frame:SetScript(name, fn) self.scripts[name] = fn end
function Frame:GetScript(name) return self.scripts[name] end
function Frame:HookScript(name, fn)
    local old = self.scripts[name]
    self.scripts[name] = function(...) if old then old(...) end fn(...) end
end
function Frame:RegisterEvent(e)
    M.registered[e] = true
    eventFrames[e] = eventFrames[e] or {}
    table.insert(eventFrames[e], self)
end
function Frame:UnregisterEvent(e)
    local list = eventFrames[e] or {}
    for i = #list, 1, -1 do if list[i] == self then table.remove(list, i) end end
end
function Frame:Show()
    local was = self.shown
    self.shown = true
    if not was and self.scripts.OnShow then protect(self.scripts.OnShow, self) end
end
function Frame:Hide()
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then protect(self.scripts.OnHide, self) end
end
function Frame:IsShown() return self.shown end
function Frame:IsVisible() return self.shown end
function Frame:SetShown(v) if v then self:Show() else self:Hide() end end
function Frame:SetText(t) self.text = t end
function Frame:GetText() return self.text or "" end
function Frame:SetEnabled(v) self.enabled = v and true or false end
function Frame:Enable() self.enabled = true end
function Frame:Disable() self.enabled = false end
function Frame:IsEnabled() return self.enabled ~= false end
function Frame:SetChecked(v) self.checked = v end
function Frame:GetChecked() return self.checked end
function Frame:HasFocus() return self.focus end
function Frame:SetFocus() self.focus = true end
function Frame:ClearFocus() self.focus = false end
function Frame:GetName() return self.name end
function Frame:GetParent() return self.parent end
function Frame:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
function Frame:GetCenter() return 100, 100 end
function Frame:GetEffectiveScale() return 1 end
function Frame:GetOwner() return self.owner end
function Frame:SetOwner(o) self.owner = o; self.lines = {} end
function Frame:AddLine(t) self.lines = self.lines or {}; table.insert(self.lines, tostring(t)) end
function Frame:AddDoubleLine(a, b) self.lines = self.lines or {}; table.insert(self.lines, tostring(a) .. " = " .. tostring(b)) end
function Frame:SetItemByID(id) self.lines = { "item " .. tostring(id) } end
function Frame:GetHighlightTexture() return M.newRegion() end
function Frame:SetBackdrop() end
function Frame:IsForbidden() return false end
function Frame:CreateFontString() return M.newRegion() end
function Frame:CreateTexture() return M.newRegion() end
function Frame:Click(button) if self.scripts.OnClick then M.click(self, button) end end

function M.newRegion()
    return setmetatable({ scripts = {}, shown = true, kind = "region" }, Frame)
end

function CreateFrame(kind, name, parent, template)
    local f = setmetatable({ scripts = {}, shown = true, kind = kind, name = name, parent = parent, template = template }, Frame)
    if name then _G[name] = f end
    table.insert(M.frames, f)
    return f
end

M.registered = {}
function M.fire(event, ...)
    for _, f in ipairs(eventFrames[event] or {}) do
        if f.scripts.OnEvent then protect(f.scripts.OnEvent, f, event, ...) end
    end
end

UIParent = CreateFrame("Frame", "UIParent")
Minimap = CreateFrame("Frame", "Minimap")
GameTooltip = CreateFrame("GameTooltip", "GameTooltip")
ItemRefTooltip = CreateFrame("GameTooltip", "ItemRefTooltip")
RaidWarningFrame = CreateFrame("Frame", "RaidWarningFrame")
UISpecialFrames = {}
SlashCmdList = {}
StaticPopupDialogs = {}
function StaticPopup_Show(which) M.popup = which end
YES, NO = "Yes", "No"
BackdropTemplateMixin = { SetBackdrop = function() end, SetBackdropColor = function() end, SetBackdropBorderColor = function() end }
function Mixin(obj, ...) for _, m in ipairs({ ... }) do for k, v in pairs(m) do obj[k] = v end end return obj end
ChatTypeInfo = { RAID_WARNING = { r = 1, g = 0.3, b = 0 } }
SOUNDKIT = { RAID_WARNING = 8959, READY_CHECK = 8960 }
function PlaySound(id) M.sound = id end
function FlashClientIcon() M.flashed = true end
function RaidNotice_AddMessage(_, msg) M.raidNotice = msg end


RAID_CLASS_COLORS = {}
NUM_BAG_SLOTS = 4
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
WOW_PROJECT_ID = 1

local hooks = {}
function hooksecurefunc(tbl, name, fn)
    if type(tbl) == "string" then tbl, name, fn = _G, tbl, name end
    local orig = tbl[name]
    tbl[name] = function(...)
        local r = { orig(...) }
        fn(...)
        return unpack(r)
    end
end

function print(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
    table.insert(M.printed, table.concat(parts, " "))
end

function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function tContains(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
function issecretvalue() return false end
function InCombatLockdown() return false end
function IsShiftKeyDown() return M.shift or false end
function GetCursorInfo() return M.cursor and "item", M.cursor end
function ClearCursor() M.cursor = nil end
function GetCursorPosition() return 0, 0 end
function ChatEdit_InsertLink() return false end
function GetBuildInfo() return "1.60.1", "69893", "Dec 1 2026", 16001 end

Enum = {
    TooltipDataType = { Item = 0 },
    AuctionHouseSortOrder = { Price = 0 },
}
TooltipDataProcessor = { calls = {} }
function TooltipDataProcessor.AddTooltipPostCall(kind, fn) TooltipDataProcessor.calls[kind] = fn end

---------------------------------------------------------------------------------------------------
-- Player
---------------------------------------------------------------------------------------------------
M.money = 1000000   -- 100g
M.zone = "Felwood"
function GetRealmName() return "Testrealm" end
function UnitFactionGroup() return "Horde" end
function UnitGUID() return "Player-1-00000001" end
function UnitName() return "Tester" end
function UnitClass() return "Shaman", "SHAMAN" end
function GetRealZoneText() return M.zone end
function GetZoneText() return M.zone end
function GetMoney() return M.money end
function M.setMoney(v)
    M.money = v
    M.fire("PLAYER_MONEY")
end

---------------------------------------------------------------------------------------------------
-- Items and bags
---------------------------------------------------------------------------------------------------
-- id -> { name, quality, ilvl, sell, classID, subclassID, maxStack, commodity, bound }
M.items = {}
M.bags = { [0] = {}, {}, {}, {}, {}, {} }
M.bagSize = 16

function M.item(id, t)
    t.maxStack = t.maxStack or (t.commodity and 20 or 1)
    M.items[id] = t
end

C_Item = {}
function C_Item.GetItemInfo(id)
    local item
    if type(id) == "string" then
        for k, v in pairs(M.items) do if v.name == id then item, id = v, k end end
        if not item then
            local n = tonumber(id:match("item:(%d+)"))
            item, id = n and M.items[n], n
        end
    else
        item = M.items[id]
    end
    if not item or item.uncached then return nil end
    return item.name, "|cffffffff|Hitem:" .. id .. "::::::::60:::::|h[" .. item.name .. "]|h|r", item.quality or 1,
        item.ilvl or 1, 1, "Type", "Sub", item.maxStack, item.equip or "", 1234, item.sell or 0,
        item.classID or 7, item.subclassID or 0
end
function C_Item.GetItemNameByID(id) return M.items[id] and M.items[id].name end
function C_Item.GetItemIconByID() return 1234 end
function C_Item.RequestLoadItemDataByID(id)
    local item = M.items[id]
    if item and item.uncached then
        C_Timer.After(0.1, function()
            item.uncached = nil
            M.fire("GET_ITEM_INFO_RECEIVED", id, true)
        end)
    end
end

C_Container = {}
function C_Container.GetContainerNumSlots(bag) return M.bags[bag] and M.bagSize or 0 end
function C_Container.GetContainerItemInfo(bag, slot)
    local s = M.bags[bag] and M.bags[bag][slot]
    if not s then return nil end
    local item = M.items[s.id] or {}
    return { itemID = s.id, stackCount = s.count, isBound = item.bound or false, isLocked = false,
             quality = item.quality or 1, hyperlink = "|Hitem:" .. s.id .. "|h[" .. (item.name or "?") .. "]|h" }
end
function C_Container.CalculateTotalNumberOfFreeBagSlots()
    local free = 0
    for bag = 0, 5 do for slot = 1, M.bagSize do if not M.bags[bag][slot] then free = free + 1 end end end
    return free
end
function C_Container.UseContainerItem(bag, slot)
    local s = M.bags[bag][slot]
    if M.merchantOpen and s then
        local item = M.items[s.id]
        M.bags[bag][slot] = nil
        M.setMoney(M.money + (item.sell or 0) * s.count)
        M.sold = (M.sold or 0) + s.count
        M.fire("BAG_UPDATE_DELAYED")
    end
end

-- Puts count of id in the bags (fills stacks, then free slots). Fires BAG_UPDATE_DELAYED.
function M.give(id, count, silent)
    local item = M.items[id]
    local max = item.maxStack or 1
    for bag = 0, 5 do
        for slot = 1, M.bagSize do
            local s = M.bags[bag][slot]
            if count > 0 and s and s.id == id and s.count < max then
                local add = math.min(max - s.count, count)
                s.count, count = s.count + add, count - add
            end
        end
    end
    for bag = 0, 5 do
        for slot = 1, M.bagSize do
            if count > 0 and not M.bags[bag][slot] then
                local add = math.min(max, count)
                M.bags[bag][slot] = { id = id, count = add }
                count = count - add
            end
        end
    end
    if not silent then M.fire("BAG_UPDATE_DELAYED") end
end

function M.take(id, count)
    for bag = 0, 5 do
        for slot = 1, M.bagSize do
            local s = M.bags[bag][slot]
            if count > 0 and s and s.id == id then
                local t = math.min(s.count, count)
                s.count, count = s.count - t, count - t
                if s.count == 0 then M.bags[bag][slot] = nil end
            end
        end
    end
end

function M.countInBags(id)
    local n = 0
    for bag = 0, 5 do for slot = 1, M.bagSize do
        local s = M.bags[bag][slot]
        if s and s.id == id then n = n + s.count end
    end end
    return n
end

ItemLocation = {}
function ItemLocation:CreateFromBagAndSlot(bag, slot) return { bagID = bag, slotIndex = slot } end

---------------------------------------------------------------------------------------------------
-- Hardware events
---------------------------------------------------------------------------------------------------
M.hw = false
M.restrictedCalls = {}
M.blocked = {}

-- Simulates a click on a button (or a key binding: pass a function).
function M.click(target, button)
    M.hw = true
    M.apiBeforeRestricted = 0
    M.restrictedInClick = 0
    if type(target) == "function" then
        protect(target)
    else
        protect(target.scripts.OnClick, target, button or "LeftButton")
    end
    M.hw = false
end

local function restricted(name)
    if not M.hw then
        table.insert(M.blocked, name .. " outside a hardware event")
        error("ADDON_ACTION_BLOCKED: " .. name .. " needs a hardware event")
    end
    M.restrictedInClick = M.restrictedInClick + 1
    if M.restrictedInClick > 1 then
        table.insert(M.blocked, name .. " second restricted call in one click")
        error("ADDON_ACTION_BLOCKED: one " .. name .. " per click")
    end
    if M.apiBeforeRestricted > 0 then
        table.insert(M.blocked, name .. " after " .. M.apiBeforeRestricted .. " other game calls in the click")
    end
    table.insert(M.restrictedCalls, name)
end

---------------------------------------------------------------------------------------------------
-- Auction house
---------------------------------------------------------------------------------------------------
-- M.ah.listings[itemID] = { { id = auctionID, unit = price per unit, qty, own } }
M.ah = { listings = {}, nextID = 1, pageSize = 500, reply = 0.05, owned = {} }

function M.list(itemID, unit, qty, own)
    local l = M.ah.listings[itemID] or {}
    M.ah.listings[itemID] = l
    local row = { id = M.ah.nextID, unit = unit, qty = qty or 1, own = own }
    M.ah.nextID = M.ah.nextID + 1
    table.insert(l, row)
    table.sort(l, function(a, b) return a.unit < b.unit end)
    return row
end

local function isCommodity(id) return M.items[id] and M.items[id].commodity end
local function later(fn) C_Timer.After(M.ah.reply, fn) end

local browse = {}

local function browseList()
    local out = {}
    local ids = {}
    for id, rows in pairs(M.ah.listings) do if #rows > 0 then ids[#ids + 1] = id end end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local min, qty = nil, 0
        for _, r in ipairs(M.ah.listings[id]) do
            qty = qty + r.qty
            if not min or r.unit < min then min = r.unit end
        end
        out[#out + 1] = { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 },
                          minPrice = min, totalQuantity = qty, containsOwnerItem = false }
    end
    -- extra filler items so a scan has enough results
    for i = 1, (M.ah.filler or 0) do
        out[#out + 1] = { itemKey = { itemID = 900000 + i, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 },
                          minPrice = 100, totalQuantity = 1, containsOwnerItem = false }
    end
    return out
end

local AH = {}
C_AuctionHouse = AH
function AH.IsThrottledMessageSystemReady() return true end
function AH.SupportsCopperValues() return not M.ah.silverOnly end
function AH.SearchForFavorites(sorts) M.ah.browses = (M.ah.browses or 0) + 1 end
function AH.SearchForItemKeys(keys, sorts) M.ah.browses = (M.ah.browses or 0) + 1 end
function AH.SendBrowseQuery(query)
    assert(type(query) == "table" and type(query.searchString) == "string" and type(query.sorts) == "table", "bad browse query")
    M.ah.browses = (M.ah.browses or 0) + 1
    browse = { all = M.ah.empty and {} or browseList(), sent = 0 }
    if M.ah.ignoreBrowse then return end
    later(function()
        browse.sent = math.min(M.ah.pageSize, #browse.all)
        M.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    end)
end
function AH.GetBrowseResults()
    local out = {}
    for i = 1, browse.sent or 0 do out[i] = browse.all[i] end
    return out
end
function AH.HasFullBrowseResults() return (browse.sent or 0) >= #(browse.all or {}) end
function AH.RequestMoreBrowseResults()
    M.ah.pageRequests = (M.ah.pageRequests or 0) + 1
    if M.ah.dropPages and M.ah.dropPages > 0 then
        M.ah.dropPages = M.ah.dropPages - 1
        return
    end
    later(function()
        local from = browse.sent + 1
        local to = math.min(#browse.all, browse.sent + M.ah.pageSize)
        local added = {}
        for i = from, to do added[#added + 1] = browse.all[i] end
        browse.sent = to
        M.fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", added)
    end)
end

function AH.MakeItemKey(id, lvl, suffix, pet) return { itemID = id, itemLevel = lvl or 0, itemSuffix = suffix or 0, battlePetSpeciesID = pet or 0 } end

function AH.SendSearchQuery(key, sorts, separateOwner)
    assert(type(key) == "table" and key.itemID, "bad item key")
    assert(type(sorts) == "table", "sorts required")
    M.ah.searches = (M.ah.searches or 0) + 1
    if M.ah.ignoreSearch then return end
    local id = key.itemID
    later(function()
        if isCommodity(id) then M.fire("COMMODITY_SEARCH_RESULTS_UPDATED", id)
        else M.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }) end
    end)
end
function AH.GetNumCommoditySearchResults(id) return #(M.ah.listings[id] or {}) end
function AH.GetCommoditySearchResultInfo(id, i)
    local r = (M.ah.listings[id] or {})[i]
    if not r then return nil end
    return { itemID = id, quantity = r.qty, unitPrice = r.unit, auctionID = r.id, owners = {}, totalNumberOfOwners = 1,
             numOwnerItems = r.own and r.qty or 0, containsOwnerItem = r.own or false, containsAccountItem = false }
end
function AH.GetNumItemSearchResults(key) return #(M.ah.listings[key.itemID] or {}) end
-- An item row groups identical auctions: quantity is all of them, buyoutAmount one auction (one stack).
local function perAuction(id, qty) return math.min(qty, (M.items[id] or {}).maxStack or 1) end
function AH.GetItemSearchResultInfo(key, i)
    local r = (M.ah.listings[key.itemID] or {})[i]
    if not r then return nil end
    return { itemKey = key, owners = {}, totalNumberOfOwners = 1, timeLeft = 2, auctionID = r.id, quantity = r.qty,
             itemLink = r.link or ("|Hitem:" .. key.itemID .. "|h"), containsOwnerItem = r.own or false,
             containsAccountItem = false, containsSocketedItem = false, buyoutAmount = r.unit * perAuction(key.itemID, r.qty) }
end

local quote
function AH.StartCommoditiesPurchase(id, qty)
    restricted("StartCommoditiesPurchase")
    local total, left = 0, qty
    for _, r in ipairs(M.ah.listings[id] or {}) do
        if not r.own and left > 0 then
            local t = math.min(r.qty, left)
            total, left = total + t * r.unit, left - t
        end
    end
    if M.ah.priceJump then total = total + M.ah.priceJump * qty end
    quote = { id = id, qty = qty, total = total }
    later(function()
        if left > 0 then M.fire("COMMODITY_PRICE_UNAVAILABLE") return end
        M.fire("COMMODITY_PRICE_UPDATED", math.floor(total / qty), total)
    end)
end
function AH.ConfirmCommoditiesPurchase(id, qty)
    -- not marked HasRestrictions in the docs, but the addon only calls it from a click; checked anyway
    restricted("ConfirmCommoditiesPurchase")
    assert(quote and quote.id == id and quote.qty == qty, "confirm without a matching quote")
    local left = qty
    local rows = M.ah.listings[id]
    for i = 1, #rows do
        local r = rows[i]
        if not r.own and left > 0 then
            local t = math.min(r.qty, left)
            r.qty, left = r.qty - t, left - t
        end
    end
    for i = #rows, 1, -1 do if rows[i].qty <= 0 then table.remove(rows, i) end end
    local total = quote.total
    quote = nil
    later(function()
        M.setMoney(M.money - total)
        M.give(id, qty)
        M.fire("COMMODITY_PURCHASE_SUCCEEDED")
    end)
end
function AH.CancelCommoditiesPurchase() quote = nil end

function AH.PlaceBid(auctionID, amount)
    restricted("PlaceBid")
    for id, rows in pairs(M.ah.listings) do
        for i, r in ipairs(rows) do
            if r.id == auctionID then
                local n = perAuction(id, r.qty)
                assert(amount == r.unit * n, "PlaceBid amount is not one auction's buyout")
                r.qty = r.qty - n
                if r.qty <= 0 then table.remove(rows, i) end
                later(function()
                    M.setMoney(M.money - amount)
                    M.give(id, n)
                    M.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", auctionID)
                    if not M.ah.noItemPurchased then M.fire("ITEM_PURCHASED", id) end
                end)
                return
            end
        end
    end
    later(function() M.fire("AUCTION_HOUSE_SHOW_ERROR", 4) end)
end

function AH.IsSellItemValid(loc)
    local s = M.bags[loc.bagID][loc.slotIndex]
    return s and not (M.items[s.id] or {}).bound and not (M.items[s.id] or {}).noAH or false
end
function AH.GetItemCommodityStatus(loc)
    local s = M.bags[loc.bagID][loc.slotIndex]
    return s and (isCommodity(s.id) and 2 or 1) or 0
end
function AH.GetItemKeyFromItem(loc)
    local s = M.bags[loc.bagID][loc.slotIndex]
    return AH.MakeItemKey(s.id)
end
function AH.GetAvailablePostCount(loc)
    local s = M.bags[loc.bagID][loc.slotIndex]
    return s and M.countInBags(s.id) or 0
end

local function post(loc, qty, unit, name, duration)
    restricted(name)
    local s = M.bags[loc.bagID][loc.slotIndex]
    assert(s, "post from an empty slot")
    local id = s.id
    M.ah.posts = (M.ah.posts or {})
    table.insert(M.ah.posts, { id = id, qty = qty, unit = unit, duration = duration })
    if M.ah.ignorePost then return false end
    M.take(id, qty)
    local row = M.list(id, unit, qty, true)
    table.insert(M.ah.owned, { id = id, row = row })
    later(function()
        M.fire("BAG_UPDATE_DELAYED")
        M.fire("AUCTION_HOUSE_AUCTION_CREATED", row.id)
    end)
    return M.ah.needConfirm or false
end
function AH.PostCommodity(loc, duration, qty, unit)
    assert(duration >= 1 and duration <= 3, "bad duration")
    return post(loc, qty, unit, "PostCommodity", duration)
end
function AH.PostItem(loc, duration, qty, bid, buyout)
    assert(duration >= 1 and duration <= 3, "bad duration")
    assert(qty == 1, "item posts are one at a time")
    return post(loc, qty, buyout, "PostItem", duration)
end
function AH.ConfirmPostCommodity() restricted("ConfirmPostCommodity") end
function AH.ConfirmPostItem() restricted("ConfirmPostItem") end

function AH.QueryOwnedAuctions(sorts)
    assert(type(sorts) == "table")
    later(function() M.fire("OWNED_AUCTIONS_UPDATED") end)
end
function AH.GetOwnedAuctions()
    local out = {}
    for _, o in ipairs(M.ah.owned) do
        if o.row.qty > 0 then
            out[#out + 1] = { auctionID = o.row.id, itemKey = AH.MakeItemKey(o.id), status = 0, quantity = o.row.qty,
                              buyoutAmount = o.row.unit, itemLink = "|Hitem:" .. o.id .. "|h" }
        end
    end
    return out
end
function AH.CancelAuction(auctionID)
    restricted("CancelAuction")
    for i, o in ipairs(M.ah.owned) do
        if o.row.id == auctionID then
            table.remove(M.ah.owned, i)
            local rows = M.ah.listings[o.id]
            for j, r in ipairs(rows) do if r == o.row then table.remove(rows, j) end end
            later(function() M.fire("AUCTION_CANCELED", auctionID) end)
            return
        end
    end
end

function M.openAH()
    AuctionHouseFrame = CreateFrame("Frame", "AuctionHouseFrame")
    M.fire("AUCTION_HOUSE_SHOW")
end
function M.closeAH() M.fire("AUCTION_HOUSE_CLOSED") end

---------------------------------------------------------------------------------------------------
-- Merchant
---------------------------------------------------------------------------------------------------
M.merchant = {}   -- { id, price, stack, available }
M.repairCost = 0
function GetMerchantNumItems() return #M.merchant end
function GetMerchantItemID(i) return M.merchant[i] and M.merchant[i].id end
C_MerchantFrame = {}
function C_MerchantFrame.GetItemInfo(i)
    local m = M.merchant[i]
    if not m then return nil end
    return { name = M.items[m.id] and M.items[m.id].name, texture = 1, price = m.price, stackCount = m.stack or 1,
             numAvailable = m.available or -1, isPurchasable = true, isUsable = true, hasExtendedCost = false,
             isQuestStartItem = false }
end
function C_MerchantFrame.IsSellAllJunkEnabled() return true end
function C_MerchantFrame.GetNumJunkItems()
    local n = 0
    for bag = 0, 5 do for slot = 1, M.bagSize do
        local s = M.bags[bag][slot]
        if s and M.items[s.id] and M.items[s.id].quality == 0 then n = n + 1 end
    end end
    return n
end
function C_MerchantFrame.SellAllJunkItems()
    for bag = 0, 5 do for slot = 1, M.bagSize do
        local s = M.bags[bag][slot]
        if s and M.items[s.id] and M.items[s.id].quality == 0 then C_Container.UseContainerItem(bag, slot) end
    end end
end
function CanMerchantRepair() return true end
function GetRepairAllCost() return M.repairCost, M.repairCost > 0 end
function RepairAllItems() M.setMoney(M.money - M.repairCost); M.repairCost = 0 end
function M.openMerchant() M.merchantOpen = true; M.fire("MERCHANT_SHOW") end
function M.closeMerchant() M.merchantOpen = false; M.fire("MERCHANT_CLOSED") end

---------------------------------------------------------------------------------------------------
-- Mail
---------------------------------------------------------------------------------------------------
-- { money, cod, daysLeft, items = { {id, count} }, invoice = { type, itemName, player, bid, buyout, deposit, consignment, count }, gm }
M.inbox = {}
function GetInboxNumItems() return #M.inbox, #M.inbox end
function GetInboxHeaderInfo(i)
    local m = M.inbox[i]
    if not m then return nil end
    return nil, nil, m.sender or "Auction House", m.subject or "Auction successful", m.money or 0, m.cod or 0,
        m.daysLeft or 30, #(m.items or {}), false, false, false, false, m.gm or false
end
function GetInboxInvoiceInfo(i)
    local inv = M.inbox[i] and M.inbox[i].invoice
    if not inv then return nil end
    return inv.type, inv.itemName, inv.player, inv.bid, inv.buyout, inv.deposit, inv.consignment, 0, nil, nil, inv.count
end
function TakeInboxMoney(i)
    local m = M.inbox[i]
    if m and (m.money or 0) > 0 then
        local v = m.money
        m.money = 0
        M.setMoney(M.money + v)
        if #(m.items or {}) == 0 then table.remove(M.inbox, i) end
        M.fire("MAIL_INBOX_UPDATE")
    end
end
function AutoLootMailItem(i)
    local m = M.inbox[i]
    if m then
        for _, it in ipairs(m.items or {}) do M.give(it[1], it[2]) end
        m.items = {}
        if (m.money or 0) == 0 then table.remove(M.inbox, i) end
        M.fire("MAIL_INBOX_UPDATE")
    end
end
function M.openMail() M.fire("MAIL_SHOW"); M.fire("MAIL_INBOX_UPDATE") end
function M.closeMail() M.fire("MAIL_CLOSED") end

---------------------------------------------------------------------------------------------------
-- Professions
---------------------------------------------------------------------------------------------------
M.professions = { { "Enchanting", 333 }, { "Tailoring", 197 } }
function GetProfessions()
    return M.professions[1] and 1 or nil, M.professions[2] and 2 or nil, nil, nil, nil
end
function GetProfessionInfo(i)
    local p = M.professions[i]
    if not p then return nil end
    return p[1], 1, 300, 300, 0, 0, p[2]
end

-- Calendar: M.holidays = { { title, startY, startM, startD, endY, endM, endD } }; the shown month is the
-- current one unless M.calendarShown = { year, month }.
M.holidays = {}
C_DateAndTime = {}
function C_DateAndTime.GetCurrentCalendarTime()
    local t = os.date("!*t", time())
    return { year = t.year, month = t.month, monthDay = t.day, weekday = t.wday, hour = t.hour, minute = t.min }
end
C_Calendar = {}
M.calendarOpened = 0
function C_Calendar.OpenCalendar() M.calendarOpened = M.calendarOpened + 1 end
local function shownMonth(offset)
    local now = C_DateAndTime.GetCurrentCalendarTime()
    local y, m = now.year, now.month
    if M.calendarShown then y, m = M.calendarShown[1], M.calendarShown[2] end
    local idx = y * 12 + (m - 1) + offset
    return math.floor(idx / 12), idx % 12 + 1
end
local DAYS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
local function numDays(y, m)
    if m == 2 and (y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)) then return 29 end
    return DAYS[m]
end
function C_Calendar.GetMonthInfo(offset)
    local y, m = shownMonth(offset or 0)
    return { year = y, month = m, numDays = numDays(y, m), firstWeekday = 1 }
end
local function dayEvents(offset, day)
    local y, m = shownMonth(offset)
    local key = y * 10000 + m * 100 + day
    local out = {}
    for _, h in ipairs(M.holidays) do
        local s = h[2] * 10000 + h[3] * 100 + h[4]
        local e = h[5] * 10000 + h[6] * 100 + h[7]
        if key >= s and key <= e then
            out[#out + 1] = { title = h[1], calendarType = "HOLIDAY", eventType = 0,
                startTime = { year = h[2], month = h[3], monthDay = h[4], hour = 4, minute = 0 },
                endTime = { year = h[5], month = h[6], monthDay = h[7], hour = 4, minute = 0 } }
        end
    end
    return out
end
function C_Calendar.GetNumDayEvents(offset, day) return #dayEvents(offset, day) end
function C_Calendar.GetDayEvent(offset, day, i) return dayEvents(offset, day)[i] end

M.recipes = {}   -- recipeID -> { name, out, min, max, mats = { {id, qty} }, learned }
M.profession = "Alchemy"
C_TradeSkillUI = {}
function C_TradeSkillUI.IsTradeSkillReady() return true end
function C_TradeSkillUI.IsTradeSkillLinked() return false end
function C_TradeSkillUI.IsNPCCrafting() return false end
function C_TradeSkillUI.GetBaseProfessionInfo() return { professionName = M.profession } end
function C_TradeSkillUI.GetAllRecipeIDs()
    local out = {}
    for id in pairs(M.recipes) do out[#out + 1] = id end
    table.sort(out)
    return out
end
function C_TradeSkillUI.GetRecipeInfo(id)
    local r = M.recipes[id]
    return r and { recipeID = id, name = r.name, learned = r.learned ~= false, craftable = true }
end
function C_TradeSkillUI.GetRecipeSchematic(id)
    local r = M.recipes[id]
    if not r then return nil end
    local slots = {}
    for i, m in ipairs(r.mats) do
        slots[i] = { reagents = { { itemID = m[1] } }, reagentType = 1, quantityRequired = m[2], required = true,
                     dataSlotIndex = i, slotIndex = i }
    end
    return { recipeID = id, icon = 1, quantityMin = r.min or 1, quantityMax = r.max or r.min or 1, name = r.name,
             outputItemID = r.out, reagentSlotSchematics = slots, isRecraft = false, hasCraftingOperationInfo = false }
end

---------------------------------------------------------------------------------------------------
-- Namespace access log: wraps every C_ table so the runner can check names against the Forever client.
---------------------------------------------------------------------------------------------------
function M.wrapNamespaces()
    for name, tbl in pairs(_G) do
        if type(name) == "string" and name:match("^C_") and type(tbl) == "table" and not getmetatable(tbl) then
            local real = tbl
            local proxy = setmetatable({}, {
                __index = function(_, k)
                    M.nsAccess[name .. "." .. tostring(k)] = true
                    return real[k]
                end,
                __newindex = function(_, k, v) real[k] = v end,
            })
            _G[name] = proxy
        end
    end
end

-- Count game API calls made in a click before the restricted one (C_ namespaces, except the
-- restricted ones themselves, which do their own bookkeeping).
local RESTRICTED = { PlaceBid = true, StartCommoditiesPurchase = true, ConfirmCommoditiesPurchase = true,
    PostItem = true, PostCommodity = true, ConfirmPostItem = true, ConfirmPostCommodity = true, CancelAuction = true }
function M.trackClickCalls()
    for name, tbl in pairs(_G) do
        if type(name) == "string" and name:match("^C_") and name ~= "C_Timer" and type(tbl) == "table" and not getmetatable(tbl) then
            for k, v in pairs(tbl) do
                if type(v) == "function" and not RESTRICTED[k] then
                    tbl[k] = function(...)
                        if M.hw and M.restrictedInClick == 0 then M.apiBeforeRestricted = M.apiBeforeRestricted + 1 end
                        return v(...)
                    end
                end
            end
        end
    end
end

function C_Item.GetItemQualityColor(q) return 1, 1, 1, "ffffffff" end

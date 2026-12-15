-- Posting: finds what in your bags is worth listing, checks the live price of each, and posts it one
-- click (or key press) at a time, undercutting the cheapest other seller but never going under your
-- floor. Posting needs a hardware event, so PostItem/PostCommodity only run from Post.Click.
--
-- Forever bug (forever-bugs #610): the server sometimes never answers a post, and the auction house
-- then hangs on "Searching..." until you log out. A post with no answer after 10 s is reported.
local _, ns = ...
local Post = {}
ns.Post = Post

Post.queue = {}
Post.index = 0
Post.state = "idle"   -- idle, pricing, ready, confirm, posting, stuck, done
Post.message = nil
Post.posted = { count = 0, value = 0 }

local POST_TIMEOUT = 10
local postStarted, pendingArgs

local function S() return ns.db.settings end

local function setState(state, message)
    Post.state = state
    Post.message = message
    ns.emit("POST_STATE", state)
end

-- Lowest price we'll accept for one: a share of market value, and enough over the vendor price that
-- listing beats vendoring after the 5 % cut.
function Post.Floor(itemID)
    local floor = 0
    local market = ns.Prices.Market(itemID)
    if market then floor = market * S().minPricePct end
    local vendor = ns.Items.VendorSell(itemID)
    if vendor and vendor > 0 then
        floor = math.max(floor, vendor * S().vendorMargin / (1 - ns.Prices.AH_CUT))
    end
    return math.floor(floor + 0.5)
end

-- Retail's auction house takes whole silver only; C_AuctionHouse.SupportsCopperValues says whether
-- this one takes copper. Prices are rounded down to what it accepts.
function Post.Round(price)
    if C_AuctionHouse.SupportsCopperValues() then return math.max(1, math.floor(price)) end
    return math.max(100, math.floor(price / 100) * 100)
end

-- Price per unit to post at, given a live search result. Returns price or nil, reason.
function Post.PriceFor(itemID, res)
    local s = S()
    local floor = Post.Floor(itemID)
    local market = ns.Prices.Market(itemID)
    if res and res.cheapest then
        local cut = math.max(s.undercut, math.floor(res.cheapest * (s.undercutPct or 0)))
        local price = Post.Round(res.cheapest - cut)
        if res.ownCheapest and res.ownCheapest <= res.cheapest then
            price = res.ownCheapest   -- we're already the cheapest: match ourselves, don't undercut
        end
        if price < floor then
            return nil, "cheapest is " .. ns.money(res.cheapest) .. ", under your floor " .. ns.money(floor)
        end
        return price, "undercut"
    end
    if market then
        return Post.Round(math.max(floor, market * s.noCompetitionPct)), "no competition"
    end
    local vendor = ns.Items.VendorSell(itemID)
    if vendor and vendor > 0 then
        return Post.Round(vendor * 3), "no data: 3x vendor"
    end
    return nil, "no price data (scan first)"
end

local function location(bag, slot)
    return ItemLocation:CreateFromBagAndSlot(bag, slot)
end

-- Bag slots holding itemID that the auction house accepts.
local function findSlots(itemID)
    local out = {}
    for _, bag in ipairs(ns.Items.BagIDs()) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == itemID and not info.isLocked and not info.isBound then
                local loc = location(bag, slot)
                if C_AuctionHouse.IsSellItemValid(loc, false) then
                    out[#out + 1] = { bag = bag, slot = slot, loc = loc, count = info.stackCount or 1, link = info.hyperlink }
                end
            end
        end
    end
    return out
end
Post.FindSlots = findSlots

-- What in the bags is worth listing: the AH pays more than a vendor (by the vendor margin).
function Post.Build()
    local groups, order = {}, {}
    for _, bag in ipairs(ns.Items.BagIDs()) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and not info.isBound and not ns.realm.noSell[id] and (info.quality or 1) >= 1 then
                local g = groups[id]
                if not g then
                    local loc = location(bag, slot)
                    if C_AuctionHouse.IsSellItemValid(loc, false) then
                        local market = ns.Prices.Market(id)
                        local vendor = ns.Items.VendorSell(id) or 0
                        if market and market * (1 - ns.Prices.AH_CUT) >= vendor * S().vendorMargin then
                            g = { id = id, count = 0, market = market, link = info.hyperlink,
                                  commodity = C_AuctionHouse.GetItemCommodityStatus(loc) == 2 }
                            groups[id] = g
                            order[#order + 1] = g
                        end
                    end
                end
                if g then g.count = g.count + (info.stackCount or 1) end
            end
        end
    end
    table.sort(order, function(a, b) return a.market * a.count > b.market * b.count end)
    Post.queue = order
    Post.index = 0
    ns.emit("POST_QUEUE")
    return order
end

local function current() return Post.queue[Post.index] end

-- The post's arguments are worked out before the click, so the click's first call is the post itself.
local function prepare(e)
    local slot = findSlots(e.id)[1]
    if not slot then return false end
    local duration = S().duration
    if e.commodity then
        local qty = C_AuctionHouse.GetAvailablePostCount(slot.loc)
        e.args = { true, slot.loc, duration, qty, e.price }
        e.postQty = qty
    else
        e.args = { false, slot.loc, duration, 1, nil, e.price }
        e.postQty = 1
    end
    return true
end

local function ready(e)
    if prepare(e) then
        setState("ready")
    else
        e.skip = "no longer in bags"
        Post.Next()
    end
end


local function priceCurrent()
    local e = current()
    if not e then
        setState("done", "Nothing left to post.")
        return
    end
    setState("pricing", "Checking " .. ns.Items.Name(e.id) .. "...")
    local slots = findSlots(e.id)
    if #slots == 0 then
        e.skip = "no longer in bags"
        Post.Next()
        return
    end
    local key = C_AuctionHouse.GetItemKeyFromItem(slots[1].loc)
    ns.AH.Search(e.id, function(res)
        if current() ~= e then return end
        local price, reason = Post.PriceFor(e.id, res)
        e.price, e.reason = price, reason
        if not price then
            e.skip = reason
            ns.print("Skipping %s: %s.", ns.Items.Name(e.id), reason)
            Post.Next()
            return
        end
        ready(e)
    end, { key = key, front = true })
end

function Post.Start()
    if not ns.AH.open then ns.print("Open the auction house to post.") return end
    if #Post.queue == 0 then Post.Build() end
    Post.index = 0
    Post.Next()
end

local function open(e) return e and not e.done and not e.skip end

-- Moves to the next entry still to post: after the current one, then from the top (a row click can
-- jump ahead of entries that are still waiting). Past the end when none is left.
function Post.Next()
    local n = #Post.queue
    local nextIndex, from = n + 1, Post.index
    if from < 0 or from > n then from = 0 end
    for step = 1, n do
        local i = (from + step - 1) % n + 1
        if open(Post.queue[i]) then
            nextIndex = i
            break
        end
    end
    Post.index = nextIndex
    priceCurrent()
end

-- Sets the auction duration (1 = 12 h, 2 = 24 h, 3 = 48 h). An item already priced and waiting for
-- its click gets it too, so the next post uses what the button shows.
function Post.SetDuration(v)
    if v ~= 1 and v ~= 2 and v ~= 3 then return end
    S().duration = v
    local e = current()
    if Post.state == "ready" and e and e.args then e.args[3] = v end
    ns.emit("SETTING", "duration", v)
end

-- Entries still to post.
function Post.Left()
    local n = 0
    for _, e in ipairs(Post.queue) do if open(e) then n = n + 1 end end
    return n
end

-- Makes entry the next item to post (a row click), skipped or not. Not while a post is under way.
function Post.JumpTo(entry)
    if not ns.AH.open or Post.state == "posting" or Post.state == "confirm" then return false end
    for i, e in ipairs(Post.queue) do
        if e == entry and not e.done then
            e.skip = nil
            Post.index = i
            priceCurrent()
            return true
        end
    end
    return false
end

function Post.Skip()
    local e = current()
    if e then e.skip = "skipped" end
    Post.Next()
end

function Post.ButtonText()
    local e = current()
    if Post.state == "ready" and e then
        local qty = e.commodity and e.count or 1
        return string.format("Post %s%s at %s", qty > 1 and (qty .. " x ") or "", ns.Items.Name(e.id), ns.moneyShort(e.price))
    elseif Post.state == "confirm" then return "Confirm post"
    elseif Post.state == "pricing" then return "Checking price..."
    elseif Post.state == "posting" then return "Posting..."
    end
    return "Post"
end

-- ONLY from a click or a key binding.
function Post.Click()
    local e = current()
    if Post.state == "ready" and e and e.args then
        local a = e.args
        local needsConfirm
        if a[1] then
            needsConfirm = C_AuctionHouse.PostCommodity(a[2], a[3], a[4], a[5])
        else
            needsConfirm = C_AuctionHouse.PostItem(a[2], a[3], a[4], a[5], a[6])
        end
        pendingArgs = a
        postStarted = GetTime()
        if needsConfirm then
            setState("confirm", "The game asks to confirm this post (price warning). Click again to post.")
        else
            setState("posting")
        end
        return true
    elseif Post.state == "confirm" and pendingArgs then
        local a = pendingArgs
        if a[1] then
            C_AuctionHouse.ConfirmPostCommodity(a[2], a[3], a[4], a[5])
        else
            C_AuctionHouse.ConfirmPostItem(a[2], a[3], a[4], a[5], a[6])
        end
        postStarted = GetTime()
        setState("posting")
        return true
    elseif Post.state == "idle" or Post.state == "done" then
        Post.Start()
    elseif Post.state == "stuck" then
        if e then e.skip = "no answer" end   -- so the queue doesn't come back round to it
        Post.Next()
    end
    return false
end

ns.on("AUCTION_HOUSE_AUCTION_CREATED", function()
    if Post.state ~= "posting" then return end
    local e = current()
    pendingArgs = nil
    if e then
        local qty = e.postQty or 1
        Post.posted.count = Post.posted.count + qty
        Post.posted.value = Post.posted.value + qty * (e.price or 0)
        e.count = e.count - qty
        ns.emit("POSTED", e.id, qty, e.price)
        -- more copies of a non-stacking item: post the next one at the same price
        if e.count > 0 and not e.commodity and #findSlots(e.id) > 0 then
            ready(e)
            return
        end
        e.done = true
    end
    Post.Next()
end)

ns.on("AUCTION_HOUSE_POST_ERROR", function()
    if Post.state == "posting" or Post.state == "confirm" then
        pendingArgs = nil
        ns.print("The post failed. Moving on.")
        local e = current()
        if e then e.skip = "post failed" end
        Post.Next()
    end
end)

ns.on("AUCTION_HOUSE_POST_WARNING", function()
    if Post.state == "posting" and pendingArgs then
        setState("confirm", "The game asks to confirm this post (price warning). Click again to post.")
    end
end)

ns.every(1, function()
    if Post.state == "posting" and postStarted and GetTime() - postStarted > POST_TIMEOUT then
        setState("stuck", "No answer to the post after 10 s. Forever sometimes stops answering posts until "
            .. "you log out to the character screen and back (known Forever bug). Click to try the next item.")
        ns.print(Post.message)
    end
end)

ns.listen("AH_CLOSED", function()
    Post.queue, Post.index, pendingArgs = {}, 0, nil
    setState("idle")
end)

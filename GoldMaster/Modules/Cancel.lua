-- Cancel scan: checks your auctions against the live market and lists the ones someone undercut, when
-- reposting would still be over your floor. Each cancel is one click (CancelAuction needs a hardware
-- event and runs only from Cancel.Click).
local _, ns = ...
local Cancel = {}
ns.Cancel = Cancel

Cancel.owned = {}       -- active auctions: { auctionID, id, qty, unit, link }
Cancel.list = {}        -- to cancel: { auctionID, id, qty, unit, cheapest }
Cancel.state = "idle"   -- idle, loading, checking, ready, cancelling, done
Cancel.message = nil
Cancel.cancelled = 0

local pendingID

local function setState(state, message)
    Cancel.state = state
    Cancel.message = message
    ns.emit("CANCEL_STATE", state)
end

function Cancel.Scan()
    if not ns.AH.open then ns.print("Open the auction house first.") return end
    Cancel.list = {}
    setState("loading", "Loading your auctions...")
    C_AuctionHouse.QueryOwnedAuctions({ { sortOrder = 0, reverseSort = false } })
end

local function readOwned()
    local owned = {}
    for _, a in ipairs(C_AuctionHouse.GetOwnedAuctions() or {}) do
        if a.status == 0 and a.buyoutAmount and a.buyoutAmount > 0 and a.itemKey then
            local qty = a.quantity or 1
            -- treated as the price per unit, like the default UI's Auctions tab (unverified in Forever)
            owned[#owned + 1] = { auctionID = a.auctionID, id = a.itemKey.itemID, qty = qty,
                                  unit = a.buyoutAmount, link = a.itemLink, key = a.itemKey }
        end
    end
    return owned
end

local function check()
    local byItem, items = {}, {}
    for _, a in ipairs(Cancel.owned) do
        if not byItem[a.id] then
            byItem[a.id] = {}
            items[#items + 1] = a.id
        end
        table.insert(byItem[a.id], a)
    end
    if #items == 0 then
        setState("done", "You have no active auctions.")
        return
    end
    setState("checking", "Checking " .. #items .. " items...")
    local left = #items
    for _, id in ipairs(items) do
        ns.AH.Search(id, function(res)
            left = left - 1
            if res and res.cheapest then
                for _, a in ipairs(byItem[id]) do
                    if res.cheapest < a.unit then
                        local repost = ns.Post.PriceFor(id, res)
                        if repost then
                            Cancel.list[#Cancel.list + 1] = { auctionID = a.auctionID, id = id, qty = a.qty,
                                unit = a.unit, cheapest = res.cheapest, repost = repost }
                        end
                    end
                end
            end
            if left == 0 then
                table.sort(Cancel.list, function(x, y) return x.unit * x.qty > y.unit * y.qty end)
                if #Cancel.list > 0 then
                    setState("ready", #Cancel.list .. " undercut auctions to cancel.")
                else
                    setState("done", "None of your auctions are undercut (or reposting would go under your floor).")
                end
            end
            ns.emit("CANCEL_LIST")
        end, { key = byItem[id][1].key })
    end
end

ns.on("OWNED_AUCTIONS_UPDATED", function()
    if Cancel.state ~= "loading" then return end
    Cancel.owned = readOwned()
    check()
end)

function Cancel.ButtonText()
    local c = Cancel.list[1]
    if Cancel.state == "ready" and c then
        return string.format("Cancel %s (%s, cheapest %s)", ns.Items.Name(c.id), ns.moneyShort(c.unit), ns.moneyShort(c.cheapest))
    elseif Cancel.state == "cancelling" then return "Cancelling..."
    elseif Cancel.state == "loading" or Cancel.state == "checking" then return "Checking..."
    end
    return "Cancel scan"
end

-- ONLY from a click or a key binding.
function Cancel.Click()
    local c = Cancel.list[1]
    if Cancel.state == "ready" and c then
        C_AuctionHouse.CancelAuction(c.auctionID)
        pendingID = c.auctionID
        setState("cancelling")
        return true
    elseif Cancel.state == "idle" or Cancel.state == "done" then
        Cancel.Scan()
    end
    return false
end

-- Makes c the next auction to cancel (a row click). Only between cancels.
function Cancel.MoveFirst(c)
    if Cancel.state ~= "ready" then return false end
    for i, x in ipairs(Cancel.list) do
        if x == c then
            table.remove(Cancel.list, i)
            table.insert(Cancel.list, 1, c)
            ns.emit("CANCEL_LIST")
            setState("ready", Cancel.message)
            return true
        end
    end
    return false
end

local function advance()
    table.remove(Cancel.list, 1)
    pendingID = nil
    ns.emit("CANCEL_LIST")
    if #Cancel.list > 0 then setState("ready") else setState("done", "All undercut auctions cancelled. Post them again from the Sell tab.") end
end

ns.on("AUCTION_CANCELED", function(_, auctionID)
    if Cancel.state ~= "cancelling" then return end
    if auctionID and pendingID and auctionID ~= pendingID then return end
    Cancel.cancelled = Cancel.cancelled + 1
    local c = Cancel.list[1]
    if c then
        local list = ns.realm.sales
        list[#list + 1] = { t = time(), id = c.id, qty = c.qty, gold = 0, kind = "cancelled" }
    end
    advance()
end)

ns.on("AUCTION_HOUSE_SHOW_ERROR", function(_, err)
    if Cancel.state == "cancelling" then
        ns.print("Cancel failed: %s.", ns.AH.ERRORS[err] or tostring(err))
        advance()
    end
end)

ns.listen("AH_CLOSED", function()
    Cancel.list, Cancel.owned, pendingID = {}, {}, nil
    setState("idle")
end)

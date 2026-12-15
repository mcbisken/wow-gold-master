-- Merchants: auto repair, sell junk, remember what merchants charge (for crafting costs and "cheaper
-- at a vendor"), and list vendor flips: items this merchant sells for less than the auction house pays.
local _, ns = ...
local Vendor = {}
ns.Vendor = Vendor

Vendor.open = false
Vendor.flips = {}   -- at the open merchant: { id, cost, market, profit, available }

local function repair()
    if not ns.db.settings.autoRepair or not CanMerchantRepair() then return end
    local cost, canRepair = GetRepairAllCost()
    if canRepair and cost and cost > 0 and GetMoney() >= cost then
        RepairAllItems(false)
        ns.print("Repaired for %s.", ns.money(cost))
        ns.emit("REPAIRED", cost)
    end
end

local function sellJunk()
    if not ns.db.settings.autoSellJunk then return end
    local mf = C_MerchantFrame
    if mf.IsSellAllJunkEnabled and mf.IsSellAllJunkEnabled() and (mf.GetNumJunkItems() or 0) > 0 then
        local before = GetMoney()
        local ok, err = pcall(mf.SellAllJunkItems)
        if ok then
            ns.after(1, function()
                local got = GetMoney() - before
                if got > 0 then ns.print("Sold junk for %s.", ns.money(got)) end
            end)
        else
            ns.recordError(err)
        end
    end
end

local function readMerchant()
    local flips = {}
    for i = 1, GetMerchantNumItems() or 0 do
        local info = C_MerchantFrame.GetItemInfo(i)
        local id = GetMerchantItemID(i)
        if info and id and not info.hasExtendedCost and not info.currencyID and (info.price or 0) > 0 then
            local unit = info.price / math.max(1, info.stackCount or 1)
            local known = ns.db.vendorBuy[id]
            if not known or unit < known then ns.db.vendorBuy[id] = math.floor(unit + 0.5) end
            local market = ns.Prices.Market(id)
            if market then
                local net = market * (1 - ns.Prices.AH_CUT)
                local profit = net - unit
                if profit >= ns.db.settings.minProfit and profit / unit >= 0.25 then
                    flips[#flips + 1] = { id = id, cost = unit, market = market, profit = math.floor(profit),
                                          available = info.numAvailable }
                end
            end
        end
    end
    table.sort(flips, function(a, b) return a.profit > b.profit end)
    Vendor.flips = flips
    ns.emit("VENDOR_FLIPS", flips)
    if #flips > 0 then
        local f = flips[1]
        ns.print("%d vendor flip(s) here. Best: %s costs %s, sells for about %s on the auction house%s.",
            #flips, ns.Items.Link(f.id), ns.money(f.cost), ns.money(f.market),
            (f.available and f.available > 0) and (" (" .. f.available .. " in stock)") or "")
    end
end

-- Sells what Vendor Deals bought, and only that: whole stacks no bigger than what is still owed to
-- the vendor (a bought stack that merged with one you had is left for you to sell by hand).
local function sellBought()
    local owed = ns.realm.toVendor
    if not owed or not next(owed) then return end
    local sold, money = 0, 0
    for _, bag in ipairs(ns.Items.BagIDs()) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            local key = id and ns.itemString(info.hyperlink, id)
            local left = key and owed[key]
            if left and left > 0 and not info.isLocked and not info.isBound and (info.stackCount or 1) <= left then
                C_Container.UseContainerItem(bag, slot)
                owed[key] = left - (info.stackCount or 1)
                if owed[key] <= 0 then owed[key] = nil end
                sold = sold + (info.stackCount or 1)
                money = money + (ns.Items.VendorSell(id) or 0) * (info.stackCount or 1)
            end
        end
    end
    if sold > 0 then ns.print("Sold %d vendor-deal items for about %s.", sold, ns.money(money)) end
end
Vendor.SellBought = sellBought

ns.on("MERCHANT_SHOW", function()
    Vendor.open = true
    ns.safe(repair)
    ns.safe(sellJunk)
    if ns.db.settings.sellDeals then ns.safe(sellBought) end
    -- the merchant's list can arrive a moment after the window opens
    ns.after(0.3, function() if Vendor.open then readMerchant() end end)
end)

ns.on("MERCHANT_UPDATE", function()
    if Vendor.open then readMerchant() end
end)

ns.on("MERCHANT_CLOSED", function()
    Vendor.open = false
    Vendor.flips = {}
    ns.emit("VENDOR_FLIPS", Vendor.flips)
end)

-- Item info: names, vendor prices, quality and class, with the client's item cache loaded on demand.
local _, ns = ...
local Items = {}
ns.Items = Items

local waiting = {}   -- itemID -> list of callbacks

-- name, link, quality, ilvl, sellPrice, classID, subclassID, maxStack, icon (or nil while not cached)
function Items.Info(itemID)
    if not itemID then return nil end
    local name, link, quality, ilvl, _, _, _, maxStack, _, icon, sellPrice, classID, subclassID =
        C_Item.GetItemInfo(itemID)
    if not name then
        C_Item.RequestLoadItemDataByID(itemID)
        return nil
    end
    return name, link, quality, ilvl, sellPrice, classID, subclassID, maxStack, icon
end

function Items.Name(itemID)
    local name = Items.Info(itemID)
    return name or ("item:" .. tostring(itemID))
end

function Items.Link(itemID)
    local _, link = Items.Info(itemID)
    return link or ("[" .. Items.Name(itemID) .. "]")
end

function Items.Icon(itemID)
    return C_Item.GetItemIconByID(itemID)
end

-- What a vendor pays for one; 0 when it can't be sold to a vendor, nil when the item isn't cached yet.
function Items.VendorSell(itemID)
    if ns.db and ns.db.noVendor[itemID] then return 0 end
    local name, _, _, _, sellPrice = Items.Info(itemID)
    if not name then return nil end
    return sellPrice or 0
end

-- Cheapest price a merchant asked for one (seen by this addon), or nil.
function Items.VendorBuy(itemID)
    return ns.db and ns.db.vendorBuy[itemID]
end

-- Calls fn(itemID) once the item is cached (right away if it already is).
function Items.OnLoad(itemID, fn)
    if C_Item.GetItemInfo(itemID) then fn(itemID) return end
    waiting[itemID] = waiting[itemID] or {}
    table.insert(waiting[itemID], fn)
    C_Item.RequestLoadItemDataByID(itemID)
end

ns.on("GET_ITEM_INFO_RECEIVED", function(_, itemID, success)
    local list = waiting[itemID]
    if not list then return end
    waiting[itemID] = nil
    if success == false then return end
    for _, fn in ipairs(list) do ns.safe(fn, itemID) end
end)

-- Bags the player carries: backpack, four bags and the reagent bag when the client has one.
function Items.BagIDs()
    local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or ((NUM_BAG_SLOTS or 4) + 1)
    local ids = {}
    for bag = 0, last do ids[#ids + 1] = bag end
    return ids
end

-- itemID -> count in bags.
function Items.BagCounts()
    local counts = {}
    for _, bag in ipairs(Items.BagIDs()) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 1)
            end
        end
    end
    return counts
end

function Items.CountInBags(itemID)
    return Items.BagCounts()[itemID] or 0
end

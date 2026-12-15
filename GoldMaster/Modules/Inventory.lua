-- What each character owns: bag contents (read whenever the bags change) and bank contents (read while
-- the bank is open), valued at what the items are worth to you (best of AH after the cut, vendor,
-- disenchant). Stored per character so the value of alts on this realm counts too.
--   chars[key].inv = { bags = { [itemID] = n }, bank = { [itemID] = n }, bound = copper, bankBound = copper,
--                      t = when the bags were read, bankT = when the bank was read }
-- Soulbound items can't be sold on the auction house, so they only count their vendor price.
local _, ns = ...
local Inventory = {}
ns.Inventory = Inventory

Inventory.bankOpen = false

local function inv()
    local c = ns.charInfo
    c.inv = c.inv or { bags = {}, bank = {}, bound = 0, bankBound = 0 }
    return c.inv
end

-- Bank container IDs. The client's Enum.BagIndex names them when it has it (Bank, BankBag_n,
-- CharacterBankTab_n, Reagentbank); otherwise the classic layout: -1 and the seven bags after the player's.
function Inventory.BankIDs()
    local ids, seen = {}, {}
    local function add(id)
        if type(id) == "number" and not seen[id] then
            seen[id] = true
            ids[#ids + 1] = id
        end
    end
    local bi = Enum and Enum.BagIndex
    if type(bi) == "table" then
        for name, id in pairs(bi) do
            if name == "Bank" or name == "Reagentbank" or name:match("^BankBag_%d+$") or name:match("^CharacterBankTab_%d+$") then
                add(id)
            end
        end
    end
    if #ids == 0 then
        add(-1)
        local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or ((NUM_BAG_SLOTS or 4) + 1)
        for i = 1, 7 do add(last + i) end
    end
    table.sort(ids)
    return ids
end

local function read(bagIDs)
    local counts, bound = {}, 0
    for _, bag in ipairs(bagIDs) do
        local ok, slots = pcall(C_Container.GetContainerNumSlots, bag)
        for slot = 1, (ok and slots) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and not (issecretvalue and issecretvalue(id)) then
                local n = info.stackCount or 1
                if info.isBound then
                    bound = bound + (ns.Items.VendorSell(id) or 0) * n
                else
                    counts[id] = (counts[id] or 0) + n
                end
            end
        end
    end
    return counts, bound
end

function Inventory.ReadBags()
    local e = inv()
    e.bags, e.bound = read(ns.Items.BagIDs())
    e.t = time()
    ns.emit("INVENTORY_CHANGED")
end

function Inventory.ReadBank()
    local e = inv()
    e.bank, e.bankBound = read(Inventory.BankIDs())
    e.bankT = time()
    ns.emit("INVENTORY_CHANGED")
end

local readBagsSoon = ns.debounce(1, function()
    Inventory.ReadBags()
    if Inventory.bankOpen then Inventory.ReadBank() end
end)

ns.listen("LOGIN", function() ns.after(5, Inventory.ReadBags) end)
ns.on("BAG_UPDATE_DELAYED", function() readBagsSoon() end)
ns.on("PLAYERBANKSLOTS_CHANGED", function() if Inventory.bankOpen then readBagsSoon() end end)
ns.on("BANKFRAME_OPENED", function()
    Inventory.bankOpen = true
    ns.after(0.5, Inventory.ReadBank)
end)
ns.on("BANKFRAME_CLOSED", function() Inventory.bankOpen = false end)

local function valueOf(counts)
    local total = 0
    for id, n in pairs(counts or {}) do
        local v = ns.Prices.Worth(id)
        if v then total = total + v * n end
    end
    return total
end

-- Value of one character's items: bags, bank (copper). nil for a character never read.
function Inventory.Value(c)
    local e = c and c.inv
    if not e then return nil end
    return valueOf(e.bags) + (e.bound or 0), valueOf(e.bank) + (e.bankBound or 0)
end

-- Characters on this realm and faction (prices are per realm). Returns list, total items value.
function Inventory.RealmChars()
    local out, total = {}, 0
    local rk = ns.realm and ns.realmKey()
    for _, c in pairs(ns.db.chars) do
        if c.realmKey == rk and c.inv then
            local bags, bank = Inventory.Value(c)
            out[#out + 1] = c
            total = total + bags + bank
        end
    end
    return out, total
end

-- How many of an item: this character (bags, bank) and the other characters on this realm.
function Inventory.Count(itemID)
    local e = ns.charInfo and ns.charInfo.inv
    local bags = e and e.bags[itemID] or 0
    local bank = e and e.bank[itemID] or 0
    local alts = 0
    local rk = ns.realmKey()
    for _, c in pairs(ns.db.chars) do
        if c ~= ns.charInfo and c.realmKey == rk and c.inv then
            alts = alts + (c.inv.bags[itemID] or 0) + (c.inv.bank[itemID] or 0)
        end
    end
    return bags, bank, alts
end

-- The most valuable stacks this character carries: { { id, n, value } }, best first.
function Inventory.Top(max)
    local e = ns.charInfo and ns.charInfo.inv
    local out = {}
    if not e then return out end
    local merged = {}
    for id, n in pairs(e.bags) do merged[id] = (merged[id] or 0) + n end
    for id, n in pairs(e.bank) do merged[id] = (merged[id] or 0) + n end
    for id, n in pairs(merged) do
        local v = ns.Prices.Worth(id)
        if v and v > 0 then out[#out + 1] = { id = id, n = n, value = v * n } end
    end
    table.sort(out, function(a, b) return a.value > b.value end)
    while max and #out > max do table.remove(out) end
    return out
end

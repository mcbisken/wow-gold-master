-- Item names <-> item IDs. The farm guide and the price outlook name their items as { id, "Name" }: the
-- ID is the classic one, the name is what the item should be called. Forever has its own items (Fel
-- Hide, ...) whose IDs aren't published, and it may have changed classic ones, so:
--   * an entry whose ID turns out to be another item in game is looked up by its name instead, and the
--     mismatch is listed in /gold report;
--   * an entry with no ID is looked up by name among the items your scans have seen.
-- The name index is account-wide (item names don't change) and is filled in the background after each
-- scan, a few hundred items at a time.
local _, ns = ...
local Names = {}
ns.Names = Names

Names.mismatch = {}   -- itemID -> { expected, actual }
local pending = {}    -- itemIDs waiting for item data from the server

local function index() return ns.db and ns.db.itemNames end

local function lower(s) return type(s) == "string" and s:lower() or nil end

-- Records the name of itemID if the client knows it. Returns the name.
function Names.Learn(itemID)
    if not itemID then return nil end
    local name = C_Item.GetItemNameByID(itemID)
    if name and index() then
        index()[name:lower()] = itemID
    end
    return name
end

-- itemID for a name, or nil.
function Names.Find(name)
    local idx = index()
    return idx and name and idx[name:lower()] or nil
end

-- A reference is an itemID, a name, or { id, "Name" }. Returns the itemID to use (or nil while unknown).
function Names.Resolve(ref)
    if type(ref) == "number" then return ref end
    if type(ref) == "string" then return Names.Find(ref) end
    if type(ref) ~= "table" then return nil end
    local id, expected = ref[1], ref[2]
    if not id then return Names.Find(expected) end
    if not expected then return id end
    local actual = Names.Learn(id)
    if not actual then
        -- not cached yet: trust the ID for now and ask for the item
        if not pending[id] then
            pending[id] = true
            C_Item.RequestLoadItemDataByID(id)
        end
        return id
    end
    if lower(actual) == lower(expected) then return id end
    Names.mismatch[id] = { expected = expected, actual = actual }
    return Names.Find(expected)
end

-- Display name for a reference, even before it resolves.
function Names.Label(ref)
    if type(ref) == "table" then
        local id = Names.Resolve(ref)
        return id and ns.Items.Name(id) or ref[2] or ("item:" .. tostring(ref[1]))
    end
    if type(ref) == "string" then return ref end
    return ns.Items.Name(ref)
end

-- Walks the price database and learns every item name, in small batches.
local walking
function Names.IndexAll()
    if walking or not ns.realm then return end
    local ids = {}
    for itemID in pairs(ns.realm.prices) do ids[#ids + 1] = itemID end
    local i = 0
    walking = true
    local function step()
        local stop = math.min(i + 100, #ids)
        for k = i + 1, stop do
            local id = ids[k]
            if not Names.Learn(id) and not pending[id] then
                pending[id] = true
                C_Item.RequestLoadItemDataByID(id)
            end
        end
        i = stop
        if i < #ids then ns.after(0.5, step) else walking = false end
    end
    step()
end

function Names.Count()
    local n = 0
    for _ in pairs(index() or {}) do n = n + 1 end
    return n
end

ns.on("GET_ITEM_INFO_RECEIVED", function(_, itemID, ok)
    if itemID and pending[itemID] then
        pending[itemID] = nil
        if ok ~= false then Names.Learn(itemID) end
    end
end)

ns.listen("SCAN_DONE", function() ns.after(2, Names.IndexAll) end)
ns.listen("LOGIN", function() ns.after(10, Names.IndexAll) end)

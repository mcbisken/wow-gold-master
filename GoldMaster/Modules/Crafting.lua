-- Crafting profits. Recipes are learned when you open a profession window; each one is priced at the
-- cheaper of auction house and vendor for its materials, against what the product sells for after the
-- auction house cut. "Buy missing" puts the shortfall on the shopping list, bought one click at a time.
local _, ns = ...
local Crafting = {}
ns.Crafting = Crafting

local BASIC = 1   -- Enum.CraftingReagentType.Basic

local function learn()
    if not C_TradeSkillUI.IsTradeSkillReady() then return end
    if C_TradeSkillUI.IsTradeSkillLinked() or C_TradeSkillUI.IsNPCCrafting() then return end
    local prof = C_TradeSkillUI.GetBaseProfessionInfo()
    local profName = prof and prof.professionName or "?"
    local recipes = ns.char.recipes
    local n = 0
    for _, recipeID in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
        local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
        if info and info.learned then
            local sch = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
            if sch then
                local mats = {}
                for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
                    local r = slot.reagents and slot.reagents[1]
                    if r and r.itemID and (slot.reagentType == BASIC or slot.required) then
                        mats[r.itemID] = (mats[r.itemID] or 0) + (slot.quantityRequired or 1)
                    end
                end
                recipes[recipeID] = {
                    n = info.name or sch.name, p = profName, o = sch.outputItemID,
                    q = ((sch.quantityMin or 1) + (sch.quantityMax or sch.quantityMin or 1)) / 2, m = mats,
                }
                ns.db.recipes[recipeID] = recipes[recipeID]   -- the price outlook uses every character's
                n = n + 1
            end
        end
    end
    ns.char.professions[profName] = time()
    ns.emit("RECIPES_UPDATED", profName, n)
end

local learnSoon = ns.debounce(0.5, function() ns.safe(learn) end)
ns.on("TRADE_SKILL_SHOW", learnSoon)
ns.on("TRADE_SKILL_LIST_UPDATE", learnSoon)

-- { id, name, prof, out, qty, cost, value, profit, missing (materials without a price), mats }
function Crafting.Evaluate(recipeID, r)
    r = r or ns.char.recipes[recipeID]
    if not r then return nil end
    local cost, missing = 0, {}
    for itemID, qty in pairs(r.m) do
        local unit = ns.Prices.Cost(itemID)
        if unit then cost = cost + unit * qty else missing[#missing + 1] = itemID end
    end
    local value
    if r.o then
        local market = ns.Prices.Market(r.o)
        local vendor = ns.Items.VendorSell(r.o) or 0
        local ah = market and market * (1 - ns.Prices.AH_CUT) or 0
        value = math.max(ah, vendor) * (r.q or 1)
        if value <= 0 then value = nil end
    end
    local profit = (value and #missing == 0) and (value - cost) or nil
    return { id = recipeID, name = r.n, prof = r.p, out = r.o, qty = r.q, cost = cost, value = value,
             profit = profit, missing = missing, mats = r.m }
end

-- All known recipes, most profitable first. prof: filter by profession name.
function Crafting.List(prof)
    local out = {}
    for id, r in pairs(ns.char.recipes) do
        if not prof or r.p == prof then
            local e = Crafting.Evaluate(id, r)
            if e then out[#out + 1] = e end
        end
    end
    table.sort(out, function(a, b)
        local pa, pb = a.profit or -math.huge, b.profit or -math.huge
        if pa ~= pb then return pa > pb end
        return (a.name or "") < (b.name or "")
    end)
    return out
end

function Crafting.Professions()
    local out = {}
    for name in pairs(ns.char.professions) do out[#out + 1] = name end
    table.sort(out)
    return out
end

-- Recipes that make itemID (for tooltips): list of evaluations.
function Crafting.ForOutput(itemID)
    local out = {}
    for id, r in pairs(ns.char.recipes) do
        if r.o == itemID then out[#out + 1] = Crafting.Evaluate(id, r) end
    end
    return out
end

-- Adds what `crafts` crafts of a recipe need, minus what's in the bags, to the shopping list.
function Crafting.AddMissing(recipeID, crafts)
    local r = ns.char.recipes[recipeID]
    if not r then return 0 end
    local bags = ns.Items.BagCounts()
    local added = 0
    for itemID, qty in pairs(r.m) do
        local need = qty * crafts - (bags[itemID] or 0)
        local vendor = ns.Items.VendorBuy(itemID)
        local ah = ns.Prices.Market(itemID)
        -- vendor materials are left for a vendor
        if need > 0 and not (vendor and (not ah or vendor <= ah)) then
            ns.realm.shopping[itemID] = (ns.realm.shopping[itemID] or 0) + need
            added = added + 1
        end
    end
    ns.emit("SHOPPING_CHANGED")
    return added
end

---------------------------------------------------------------------------------------------------
-- Shopping list: buy each item up to 20 % over its market value, one click per purchase.
---------------------------------------------------------------------------------------------------
Crafting.SHOP_MARGIN = 1.2

local function shopTargets()
    local ids = {}
    for itemID, qty in pairs(ns.realm.shopping) do
        if qty > 0 then ids[#ids + 1] = itemID end
    end
    table.sort(ids)
    return ids
end

local function shopTarget(itemID, skip)
    local market = ns.Prices.Market(itemID)
    if not market then return nil end
    return {
        itemID = itemID, maxUnit = math.floor(market * Crafting.SHOP_MARGIN),
        want = ns.realm.shopping[itemID], source = "shop", label = "Shopping",
        onBought = function(t, qty)
            local left = (ns.realm.shopping[itemID] or 0) - qty
            ns.realm.shopping[itemID] = left > 0 and left or nil
            ns.emit("SHOPPING_CHANGED")
        end,
        next = function()
            skip[itemID] = true
            for _, id in ipairs(shopTargets()) do
                if not skip[id] then
                    local t = shopTarget(id, skip)
                    if t then return t end
                    skip[id] = true
                end
            end
            ns.print("Shopping list done (what's left was not on sale under its limit).")
            return nil
        end,
    }
end

function Crafting.StartShopping()
    if not ns.AH.open then ns.print("Open the auction house to shop.") return end
    local skip = {}
    for _, id in ipairs(shopTargets()) do
        local t = shopTarget(id, skip)
        if t then ns.Buy.Set(t) return end
        skip[id] = true
    end
    ns.print("Nothing on the shopping list has a known price (scan first).")
end

function Crafting.ClearShopping()
    wipe(ns.realm.shopping)
    ns.emit("SHOPPING_CHANGED")
end

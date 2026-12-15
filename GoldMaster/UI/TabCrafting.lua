-- Crafting: your recipes by profit, and a shopping list for the materials you're missing.
local _, ns = ...
local W, UI = ns.W, ns.UI

local prof = nil

UI.AddTab({
    key = "crafting", label = "Crafting", icon = "Interface\\Icons\\Trade_BlackSmithing",
    build = function(f)
        UI.Header(f, "Crafting profits")
        f.prof = W.Button(f, "All professions", 160, 22, function(self)
            local list = ns.Crafting.Professions()
            local idx = 0
            for i, p in ipairs(list) do if p == prof then idx = i end end
            prof = list[idx + 1]
            self:SetText(prof or "All professions")
            UI.Refresh("crafting")
        end)
        f.prof:SetPoint("TOPRIGHT", -4, -6)

        f.table = W.Table(f, 726, 240, {
            { title = "Recipe", width = 230, text = function(r) return r.out and UI.ItemText(r.out) or (r.name or "?") end, sort = function(r) return r.name end },
            { title = "Profession", width = 100, text = function(r) return r.prof end, sort = function(r) return r.prof end },
            { title = "Materials", width = 100, align = "RIGHT", text = function(r) return #r.missing > 0 and "|cff9d9d9dno price|r" or ns.moneyShort(r.cost) end, sort = function(r) return r.cost end },
            { title = "Sells for", width = 100, align = "RIGHT", text = function(r) return ns.moneyShort(r.value) end, sort = function(r) return r.value end },
            { title = "Profit", width = 100, align = "RIGHT", text = function(r)
                if not r.profit then return "" end
                return (r.profit >= 0 and "|cff20ff20" or "|cffff4040") .. ns.money(r.profit, true) .. "|r"
            end, sort = function(r) return r.profit end },
            { title = "Margin", width = 70, align = "RIGHT", text = function(r)
                return (r.profit and r.cost > 0) and ns.pct(r.profit / r.cost) or ""
            end, sort = function(r) return r.profit and r.cost > 0 and r.profit / r.cost end },
        })
        f.table:SetPoint("TOPLEFT", 4, -34)
        f.table.onClick = function(r)
            f.table.selected = r
            f.table:Refresh()
        end
        f.table.onEnter = function(r, tip)
            if r.out then UI.ItemTooltip(r.out, tip) else tip:SetText(r.name or "?") end
            tip:AddLine(" ")
            tip:AddLine("Materials (cheaper of AH and vendor):", 1, 0.82, 0.2)
            for id, qty in pairs(r.mats) do
                local unit, src = ns.Prices.Cost(id)
                tip:AddDoubleLine(qty .. " x " .. ns.Items.Name(id), unit and (ns.money(unit * qty) .. " (" .. src .. ")") or "no price", 1, 1, 1, 1, 1, 1)
            end
            if r.value then tip:AddDoubleLine("Sells for (after 5% cut)", ns.money(r.value), 1, 0.82, 0.2, 1, 1, 1) end
        end

        local cl = W.Label(f, "Crafts:", nil, W.C.text)
        cl:SetPoint("TOPLEFT", f.table, "BOTTOMLEFT", 0, -12)
        f.crafts = W.Edit(f, 50)
        f.crafts:SetText("5")
        f.crafts:SetPoint("LEFT", cl, "RIGHT", 6, 0)
        f.add = W.Button(f, "Add missing materials to shopping list", 260, 24, function()
            local r = f.table.selected
            if not r then ns.print("Select a recipe first.") return end
            local n = ns.Crafting.AddMissing(r.id, tonumber(f.crafts:GetText()) or 1)
            ns.print("%d materials added to the shopping list.", n)
        end)
        f.add:SetPoint("LEFT", f.crafts, "RIGHT", 8, 0)

        local sl = W.Label(f, "Shopping list (bought up to 20% over market)", nil, W.C.gold)
        sl:SetPoint("TOPLEFT", cl, "BOTTOMLEFT", 0, -16)
        f.shop = W.Table(f, 360, 120, {
            { title = "Item", width = 190, text = function(e) return UI.ItemText(e.id) end },
            { title = "Qty", width = 50, align = "RIGHT", text = function(e) return e.qty end },
            { title = "Market", width = 100, align = "RIGHT", text = function(e) return ns.moneyShort(ns.Prices.Market(e.id)) end },
        })
        f.shop:SetPoint("TOPLEFT", sl, "BOTTOMLEFT", 0, -6)
        f.shop.onClick = function(e, button)
            if button == "RightButton" then ns.realm.shopping[e.id] = nil; ns.emit("SHOPPING_CHANGED") end
        end
        f.go = W.Button(f, "Buy shopping list", 160, 24, function() ns.Crafting.StartShopping() end)
        f.go:SetPoint("TOPLEFT", f.shop, "TOPRIGHT", 10, 0)
        f.clear = W.Button(f, "Clear list", 100, 24, function() ns.Crafting.ClearShopping() end)
        f.clear:SetPoint("LEFT", f.go, "RIGHT", 6, 0)
        f.buy = UI.BuyButton(f, 350, 30)
        f.buy:SetPoint("TOPLEFT", f.go, "BOTTOMLEFT", 0, -10)
    end,
    refresh = function(f)
        f.table:SetData(ns.Crafting.List(prof), "Open a profession window once so its recipes are known.")
        local shop = {}
        for id, qty in pairs(ns.realm.shopping) do shop[#shop + 1] = { id = id, qty = qty } end
        table.sort(shop, function(a, b) return a.id < b.id end)
        f.shop:SetData(shop, "Empty")
        f.go:SetEnabled(ns.AH.open)
    end,
})

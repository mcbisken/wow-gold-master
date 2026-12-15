-- Sniper: a watch list with a max price each, searched over and over while it runs.
local _, ns = ...
local W, UI = ns.W, ns.UI

local lastCheck = {}   -- itemID -> cheapest seen by the sniper

ns.listen("SNIPE_CHECK", function(id, res) lastCheck[id] = res and (res.cheapest or false) end)

UI.AddTab({
    key = "sniper", label = "Sniper", icon = "Interface\\Icons\\Ability_Marksmanship",
    build = function(f)
        UI.Header(f, "Sniper")
        UI.Note(f, "Add items with the most you'll pay per unit. While sniping, the ticked items are searched over and over; "
            .. "when one is listed at or under your price you get an alert and the Buy button (or your Buy key) buys it. "
            .. "The game needs one press per purchase.", nil, 4, -26, 720)

        local l = W.Label(f, "Item:", nil, W.C.text)
        l:SetPoint("TOPLEFT", 4, -66)
        f.input = UI.ItemInput(f, 200, function(id)
            local max = ns.parseMoney(f.max:GetText()) or ns.Sniper.Suggest(id)
            if not max then
                ns.print("Set a max price (no price data for %s yet).", ns.Items.Name(id))
                return
            end
            ns.Sniper.Add(id, max, tonumber(f.want:GetText()))
            ns.print("Sniping %s at %s or less.", ns.Items.Name(id), ns.money(max))
        end)
        f.input:SetPoint("LEFT", l, "RIGHT", 6, 0)
        local ml = W.Label(f, "Max each:", nil, W.C.text)
        ml:SetPoint("LEFT", f.input.drop, "RIGHT", 12, 0)
        f.max = W.Edit(f, 90)
        f.max:SetPoint("LEFT", ml, "RIGHT", 6, 0)
        f.max:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("e.g. 4s, 1g 50s, 2.5g. Empty = 70% of market value.", 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        f.max:SetScript("OnLeave", function() GameTooltip:Hide() end)
        local wl = W.Label(f, "To buy:", nil, W.C.text)
        wl:SetPoint("LEFT", f.max, "RIGHT", 12, 0)
        f.want = W.Edit(f, 50)
        f.want:SetPoint("LEFT", wl, "RIGHT", 6, 0)

        f.table = W.Table(f, 726, 280, {
            { title = "On", width = 34, text = function(e) return e.on and "|cff20ff20yes|r" or "|cff9d9d9dno|r" end },
            { title = "Item", width = 220, text = function(e) return UI.ItemText(e.id) end, sort = function(e) return ns.Items.Name(e.id) end },
            { title = "Max each", width = 100, align = "RIGHT", text = function(e) return ns.moneyShort(e.max) end, sort = function(e) return e.max end },
            { title = "To buy", width = 60, align = "RIGHT", text = function(e) return (e.want and e.want > 0) and e.want or "all" end },
            { title = "Market", width = 100, align = "RIGHT", text = function(e) return ns.moneyShort(ns.Prices.Market(e.id)) end },
            { title = "Last seen", width = 100, align = "RIGHT", text = function(e)
                local v = lastCheck[e.id]
                if v == nil then return "-" elseif v == false then return "none" end
                return ns.moneyShort(v)
            end },
            { title = "vs max", width = 90, align = "RIGHT", text = function(e)
                local v = lastCheck[e.id]
                if not v then return "" end
                return v <= e.max and "|cff20ff20under|r" or ns.pct(v / e.max - 1) .. " over"
            end },
        })
        f.table:SetPoint("TOPLEFT", 4, -96)
        f.table.onClick = function(e, button)
            if button == "RightButton" then ns.Sniper.Remove(e.id) else e.on = not e.on; ns.emit("SNIPE_LIST") end
        end
        f.table.onEnter = function(e, tip)
            UI.ItemTooltip(e.id, tip)
            tip:AddLine("Click: tick/untick. Right-click: remove.", 0.7, 0.7, 0.7)
        end

        f.toggle = W.Button(f, "Start sniping", 150, 32, function() ns.Sniper.Toggle() end)
        f.toggle:SetPoint("TOPLEFT", f.table, "BOTTOMLEFT", 0, -10)
        f.buy = UI.BuyButton(f, 400, 32)
        f.buy:SetPoint("LEFT", f.toggle, "RIGHT", 8, 0)
        f.stats = W.Label(f, "", "small", W.C.dim)
        f.stats:SetPoint("TOPLEFT", f.toggle, "BOTTOMLEFT", 0, -24)
        f.stats:SetWidth(720)
    end,
    refresh = function(f)
        f.table:SetData(ns.copy(ns.Sniper.List()), "Nothing on the list. Add materials you buy for crafting, or anything you flip.")
        f.toggle:SetText(ns.Sniper.running and "Stop sniping" or "Start sniping")
        f.toggle:SetEnabled(ns.AH.open)
        local s = ns.Sniper.session
        local profit = s.worth - s.spent
        f.stats:SetText(string.format("Checks: %d. Sniped this session: %d units for %s, worth about %s at market (after the cut): %s.",
            ns.Sniper.checks, s.qty, ns.money(s.spent), ns.money(s.worth), ns.money(profit)))
    end,
})

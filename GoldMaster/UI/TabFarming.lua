-- Farming: a session tracker with real gold per hour, and the farm guide valued at your prices.
local _, ns = ...
local W, UI = ns.W, ns.UI

local KIND = { mobs = "Mobs", gathering = "Gathering", dungeon = "Dungeon" }

UI.AddTab({
    key = "farming", label = "Farming",
    build = function(f)
        UI.Header(f, "Farm session")
        f.toggle = W.Button(f, "Start session", 140, 26, function() ns.Farm.Toggle() end)
        f.toggle:SetPoint("TOPLEFT", 4, -30)
        f.stats = W.Label(f, "", nil, W.C.text)
        f.stats:SetPoint("LEFT", f.toggle, "RIGHT", 12, 0)
        f.stats:SetWidth(560)
        f.items = W.Table(f, 726, 130, {
            { title = "Looted", width = 260, text = function(e) return UI.ItemText(e.id) end },
            { title = "Qty", width = 60, align = "RIGHT", text = function(e) return e.qty end },
            { title = "Value", width = 110, align = "RIGHT", text = function(e) return ns.moneyShort(e.value) end },
            { title = "Best sold at", width = 120, text = function(e)
                local _, src = ns.Prices.Worth(e.id)
                return src == "ah" and "Auction house" or src == "vendor" and "Vendor" or src == "de" and "Disenchant" or "-"
            end },
        })
        f.items:SetPoint("TOPLEFT", 4, -62)
        f.items.onEnter = function(e, tip) UI.ItemTooltip(e.id, tip) end

        local g = W.Label(f, "Farm guide", "big", W.C.gold)
        g:SetPoint("TOPLEFT", f.items, "BOTTOMLEFT", 0, -14)
        UI.Note(f, "Valued at your realm's scanned prices. \"Your gph\" is what your own sessions in that zone made. "
            .. "The routes are classic knowledge; Forever may differ, so trust your measured numbers.", g, 0, -4, 720)
        f.guide = W.Table(f, 726, 200, {
            { title = "Farm", width = 220, text = function(e) return e.farm.name end },
            { title = "Zone", width = 120, text = function(e) return e.farm.zone end },
            { title = "Level", width = 50, text = function(e) return e.farm.level end },
            { title = "Type", width = 70, text = function(e) return KIND[e.farm.kind] or e.farm.kind end },
            { title = "Best drop", width = 90, align = "RIGHT", text = function(e) return ns.moneyShort(e.best) end },
            { title = "Avg drop", width = 80, align = "RIGHT", text = function(e) return ns.moneyShort(e.avg) end },
            { title = "Your gph", width = 90, align = "RIGHT", text = function(e)
                return e.measured and ns.moneyShort(e.measured.gph) or "|cff9d9d9d-|r"
            end },
        })
        f.guide:SetPoint("TOPLEFT", g, "BOTTOMLEFT", 0, -34)
        f.guide.onEnter = function(e, tip)
            tip:SetText(e.farm.name, 1, 0.82, 0.2)
            tip:AddLine(e.farm.zone .. ", level " .. e.farm.level, 1, 1, 1)
            if e.farm.needs then tip:AddLine("Needs: " .. e.farm.needs, 1, 0.5, 0.5, true) end
            tip:AddLine(e.farm.note, 0.9, 0.9, 0.9, true)
            tip:AddLine(" ")
            for _, it in ipairs(e.items) do
                tip:AddDoubleLine(ns.Items.Name(it.id), (it.worth and ns.money(it.worth) or "no price") ..
                    "  |cff9d9d9d" .. it.qty .. " on AH|r", 1, 1, 1, 1, 1, 1)
            end
            if e.measured then
                tip:AddLine(" ")
                tip:AddLine(string.format("Your %d session(s) here: %s per hour on average, best %s.", e.measured.sessions,
                    ns.money(e.measured.gph), ns.money(e.measured.best)), 0.3, 1, 0.3, true)
            end
        end
    end,
    refresh = function(f)
        local sum = ns.Farm.Summary()
        if sum then
            f.toggle:SetText("Stop session")
            f.stats:SetText(string.format("%s  |  %d min  |  gold %s + items %s = %s  |  |cffffd700%s per hour|r",
                sum.zone, math.floor(sum.duration / 60), ns.money(sum.money), ns.money(sum.itemValue),
                ns.money(sum.total), ns.money(sum.gph)))
            f.items:SetData(sum.items)
        else
            f.toggle:SetText("Start session")
            f.stats:SetText("Start a session when you begin farming; loot, gold and gold per hour are counted.")
            f.items:SetData({}, "No session running.")
        end
        f.guide:SetData(ns.Farm.Guide())
    end,
})

-- the session timer ticks while the tab is open
ns.every(5, function()
    if ns.Farm.session and ns.UI.current == "farming" then ns.UI.Refresh("farming") end
end)

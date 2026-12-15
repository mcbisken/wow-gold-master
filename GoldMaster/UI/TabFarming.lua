-- Farming: a session tracker with real gold per hour, and the farm guide in tabs (mob kills, skinning,
-- gathering, dungeons, levelling, weekly): what each guide says a farm makes (quoted with source and
-- date), what its drops are worth at your prices, and what you measured.
local _, ns = ...
local W, UI = ns.W, ns.UI

local BASIS = { timed = "timed", reported = "player-reported", model = "modelled", claim = "no method given" }
local selectedKey

local function category()
    local key = ns.db.settings.farmTab
    for _, c in ipairs(ns.Farm.CATEGORIES) do if c.key == key then return key end end
    return "all"
end

local function gold(copper)
    if not copper then return "-" end
    return math.floor(copper / 10000 + 0.5) .. "g"
end

local function rangeText(r)
    if not r then return "|cff9d9d9d-|r" end
    local lo, hi = math.floor(r.lo / 10000 + 0.5), math.floor(r.hi / 10000 + 0.5)
    local text = lo == hi and (lo .. "g") or (lo .. "-" .. hi .. "g")
    if r.weekly then text = text .. "/wk" end
    return r.timed and text or ("|cffb0b0b0" .. text .. "|r")
end

function UI.FarmTooltip(tip, e)
    local f = e.farm
    tip:SetText(f.name, 1, 0.82, 0.2)
    tip:AddLine(f.zone .. (f.where and (" - " .. f.where) or "") .. ", level " .. f.level, 1, 1, 1, true)
    if f.needs then tip:AddLine("Needs: " .. f.needs, 1, 0.6, 0.4, true) end
    if f.note then tip:AddLine(f.note, 0.9, 0.9, 0.9, true) end
    local list = f.gph or f.weekly
    if list and #list > 0 then
        tip:AddLine(" ")
        tip:AddLine(f.weekly and "What the guides say (gold per week):" or "What the guides say (gold per hour):", 1, 0.82, 0.2)
        for _, g in ipairs(list) do
            local src = ns.FARM_SOURCES[g[3]] or { name = g[3], date = "" }
            local range = g[1] == g[2] and tostring(g[1]) or (g[1] .. "-" .. g[2])
            tip:AddDoubleLine(range .. "g  " .. (BASIS[g[4]] or g[4]) .. (g[5] and (": " .. g[5]) or ""),
                src.name .. ", " .. src.date, 1, 1, 1, 0.6, 0.6, 0.6)
        end
    end
    if f.model then
        tip:AddLine(" ")
        local est, lines = ns.Farm.Estimate(f)
        tip:AddLine(string.format("At your prices (model: %d %s an hour, named drops only):", f.model.rate, f.model.per), 1, 0.82, 0.2, true)
        for _, l in ipairs(lines or {}) do
            tip:AddDoubleLine(string.format("%.1f x %s", l.perHour, ns.Names.Label(l.ref)),
                l.value and ns.money(l.value) or "no price", 1, 1, 1, 1, 1, 1)
        end
        if est then tip:AddDoubleLine("Total", ns.money(est) .. " per hour", 1, 0.82, 0.2, 1, 0.82, 0.2) end
        tip:AddLine("Coin, greys and random greens come on top.", 0.6, 0.6, 0.6, true)
    end
    if #e.items > 0 then
        tip:AddLine(" ")
        tip:AddLine("Drops at your prices:", 1, 0.82, 0.2)
        for _, it in ipairs(e.items) do
            tip:AddDoubleLine(ns.Names.Label(it.ref), (it.worth and ns.money(it.worth) or "no price") ..
                "  |cff9d9d9d" .. it.qty .. " on AH|r", 1, 1, 1, 1, 1, 1)
        end
    end
    tip:AddLine(" ")
    if e.measured then
        tip:AddLine(string.format("You: %d session(s)%s, %s per hour on average, best %s.", e.measured.sessions,
            e.measured.byZone and (" in " .. f.zone .. " (not tied to a farm)") or "",
            ns.money(e.measured.gph), ns.money(e.measured.best)), 0.3, 1, 0.3, true)
    else
        tip:AddLine("Click to select, then Start session to measure it yourself.", 0.7, 0.7, 0.7, true)
    end
end

UI.AddTab({
    key = "farming", label = "Farming", icon = "Interface\\Icons\\Trade_Herbalism",
    build = function(f)
        UI.Header(f, "Farm session")
        f.toggle = W.Button(f, "Start session", 160, 26, function()
            if ns.Farm.session then ns.Farm.Stop() else ns.Farm.Start(selectedKey) end
        end)
        f.toggle:SetPoint("TOPLEFT", 4, -30)
        f.toggle.tip = "Counts looted gold and items until you stop. Select a farm below first to credit the session to it."
        f.stats = W.Label(f, "", nil, W.C.text)
        f.stats:SetPoint("LEFT", f.toggle, "RIGHT", 12, 0)
        f.stats:SetWidth(550)
        f.items = W.Table(f, 726, 96, {
            { title = "Looted", width = 260, text = function(e) return UI.ItemText(e.id) end },
            { title = "Qty", width = 60, align = "RIGHT", text = function(e) return e.qty end },
            { title = "Value", width = 110, align = "RIGHT", text = function(e) return ns.moneyShort(e.value) end },
            { title = "Per hour", width = 110, align = "RIGHT", text = function(e)
                local s = ns.Farm.Summary()
                return s and ns.moneyShort(e.value / math.max(s.duration / 3600, 1 / 60)) or "-"
            end },
            { title = "Best sold at", width = 120, text = function(e)
                local _, src = ns.Prices.Worth(e.id)
                return src == "ah" and "Auction house" or src == "vendor" and "Vendor" or src == "de" and "Disenchant" or "-"
            end },
        })
        f.items:SetPoint("TOPLEFT", 4, -62)
        f.items.onEnter = function(e, tip) UI.ItemTooltip(e.id, tip) end

        local g = W.Label(f, "Farm guide", "big", W.C.gold)
        g:SetPoint("TOPLEFT", f.items, "BOTTOMLEFT", 0, -10)
        UI.Note(f, "\"Guides\" quotes public guides (grey: only bare claims; the tooltip has every figure with its source "
            .. "and date). \"Your prices\" values the named drops at your realm's prices. \"You\" is what your own "
            .. "sessions made. Trust your own number over the guides.", g, 0, -4, 726)
        -- one tab per kind of farm
        local cats = ns.Farm.CATEGORIES
        local tabs, gap = {}, 3
        local tw = math.floor((726 - gap * (#cats - 1)) / #cats)
        for _, c in ipairs(cats) do
            tabs[#tabs + 1] = { key = c.key, label = c.label, width = tw, tip = c.tip }
        end
        f.tabs = W.TabStrip(f, tabs, function(key)
            ns.db.settings.farmTab = key
            UI.Refresh("farming")
        end, 22)
        f.tabs:SetPoint("TOPLEFT", g, "BOTTOMLEFT", 0, -40)
        f.tabs:Select(category(), true)
        f.guide = W.Table(f, 726, 260, {
            { title = "Farm", width = 196, text = function(e) return e.farm.name end, sort = function(e) return e.farm.name end },
            { title = "Zone", width = 118, text = function(e) return e.farm.zone end, sort = function(e) return e.farm.zone end },
            { title = "Level", width = 62, text = function(e) return e.farm.level end },
            { title = "Type", width = 64, text = function(e) return ns.Farm.KindLabel(e.farm) end,
              sort = function(e) return ns.Farm.KindLabel(e.farm) end },
            { title = "Guides", width = 86, align = "RIGHT", text = function(e) return rangeText(e.range) end,
              sort = function(e) return e.range and e.range.mid end },
            { title = "Your prices", width = 86, align = "RIGHT", text = function(e)
                return e.estimate and gold(e.estimate) or "|cff9d9d9d-|r"
            end, sort = function(e) return e.estimate end },
            { title = "You", width = 86, align = "RIGHT", text = function(e)
                if not e.measured then return "|cff9d9d9d-|r" end
                return (e.measured.byZone and "|cffb0ffb0~" or "|cff4dff4d") .. gold(e.measured.gph) .. "|r"
            end, sort = function(e) return e.measured and e.measured.gph end },
        })
        f.guide:SetPoint("TOPLEFT", f.tabs, "BOTTOMLEFT", 0, -4)
        f.guide.onEnter = function(e, tip) UI.FarmTooltip(tip, e) end
        f.guide.onClick = function(e)
            selectedKey = (selectedKey ~= e.farm.key) and e.farm.key or nil
            if ns.Farm.session then ns.Farm.SetFarm(selectedKey) end
            UI.Refresh("farming")
        end
    end,
    refresh = function(f)
        local sum = ns.Farm.Summary()
        local sel = selectedKey and ns.Farm.Find(selectedKey)
        if sum then
            local farm = sum.farm and ns.Farm.Find(sum.farm)
            f.toggle:SetText("Stop session")
            f.stats:SetText(string.format("%s  |  %d min  |  gold %s + items %s = %s  |  |cffffd700%s per hour|r",
                farm and farm.name or sum.zone, math.floor(sum.duration / 60), ns.money(sum.money),
                ns.money(sum.itemValue), ns.money(sum.total), ns.money(sum.gph)))
            f.items:SetData(sum.items)
        else
            f.toggle:SetText(sel and "Start: " .. sel.name or "Start session")
            f.stats:SetText(sel and ("Selected: " .. sel.name .. ". Start when you begin farming.")
                or "Start a session when you begin farming; loot, gold and gold per hour are counted.")
            f.items:SetData({}, "No session running.")
        end
        local cat = category()
        f.tabs:Select(cat, true)
        local counts = ns.Farm.Counts()
        for _, c in ipairs(ns.Farm.CATEGORIES) do
            f.tabs:SetLabel(c.key, c.label .. " |cff9d9d9d" .. (counts[c.key] or 0) .. "|r")
        end
        local rows = ns.Farm.Guide(cat)
        f.guide.selected = nil
        for _, e in ipairs(rows) do
            if e.farm.key == selectedKey then f.guide.selected = e end
        end
        f.guide:SetData(rows)
    end,
})

-- the session timer ticks while the tab is open
ns.every(5, function()
    if ns.Farm.session and ns.UI.current == "farming" then ns.UI.Refresh("farming") end
end)

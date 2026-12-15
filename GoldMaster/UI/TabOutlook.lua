-- Price outlook: items that might get more expensive, with the reasons, and the investments you made.
local _, ns = ...
local W, UI = ns.W, ns.UI

local filter = "all"
local KIND_TAG = {
    craft = "Craft", cheap = "Cheap", supply = "Supply", rising = "Rising", weekly = "Weekday",
    event = "Event", raid = "Raid", forecast = "Tracker", falling = "Falling", cap = "Vendor cap",
}
local ORDER = { "craft", "event", "cheap", "supply", "rising", "weekly", "forecast", "raid" }

local function tags(row)
    local out = {}
    for _, k in ipairs(ORDER) do
        if row.kinds[k] then
            local negative = false
            for _, w in ipairs(row.warnings) do if w.kind == k then negative = true end end
            if not negative then out[#out + 1] = KIND_TAG[k] end
        end
    end
    for _, w in ipairs(row.warnings) do
        out[#out + 1] = "|cffff6060" .. (KIND_TAG[w.kind] or w.kind) .. "|r"
    end
    return table.concat(out, ", ")
end

function UI.OutlookTooltip(tip, row)
    UI.ItemTooltip(row.id, tip)
    tip:AddLine(" ")
    tip:AddLine("Might get more expensive because:", 1, 0.82, 0.2)
    for _, r in ipairs(row.reasons) do tip:AddLine("+ " .. r.text, 0.4, 1, 0.4, true) end
    for _, w in ipairs(row.warnings) do tip:AddLine("- " .. w.text, 1, 0.45, 0.45, true) end
    tip:AddLine(" ")
    tip:AddDoubleLine("Cheapest now", ns.money(row.now) .. "  |cff9d9d9d(" .. row.qty .. " on sale)|r", 1, 1, 1, 1, 1, 1)
    if row.long then tip:AddDoubleLine("30-day level", ns.money(row.long), 1, 1, 1, 1, 1, 1) end
    if row.target then
        tip:AddDoubleLine("Target", ns.money(row.target) .. string.format("  (%+d%% after the cut)",
            math.floor(row.gain * 100 + 0.5)), 1, 1, 1, 1, 1, 1)
    end
    if row.ceiling then
        tip:AddDoubleLine("Crafters can pay up to", ns.money(row.ceiling), 1, 1, 1, 1, 1, 1)
    end
    tip:AddLine(string.format("Reselling has to beat +%.1f%% to cover the 5%% auction cut.", (1 / 0.95 - 1) * 100),
        0.6, 0.6, 0.6, true)
    tip:AddLine("Click: get ready to buy (up to the quantity box). Right-click: hide for a week.", 0.7, 0.7, 0.7, true)
end

UI.AddTab({
    key = "outlook", label = "Price outlook", icon = "Interface\\Icons\\Spell_Holy_MindVision",
    build = function(f)
        UI.Header(f, "Price outlook")
        f.filter = W.Cycle(f, 160, { { "all", "Show: all reasons" }, { "craft", "Show: craft demand" },
            { "cheap", "Show: cheap now" }, { "supply", "Show: supply down" }, { "event", "Show: events" },
            { "weekly", "Show: weekday dips" }, { "forecast", "Show: tracker outlook" } },
            function() return filter end, function(v) filter = v; UI.Refresh("outlook") end)
        f.filter:SetPoint("TOPRIGHT", -4, -2)
        local note = UI.Note(f, "Items that might get more expensive, and why. These are reasons, not promises: a price "
            .. "can keep falling. The strongest reasons come from your own scans and recipes, so scan often (daily "
            .. "history makes \"cheap\", \"supply\" and \"weekday\" work).", nil, 4, -28, 718)
        f.table = W.Table(f, 726, 238, {
            { title = "Item", width = 170, text = function(r) return UI.ItemText(r.id) end,
              sort = function(r) return ns.Items.Name(r.id) end },
            { title = "Now", width = 74, align = "RIGHT", text = function(r) return ns.moneyShort(r.now) end,
              sort = function(r) return r.now end },
            { title = "30-day", width = 74, align = "RIGHT", text = function(r) return r.long and ns.moneyShort(r.long) or "-" end,
              sort = function(r) return r.long end },
            { title = "Target", width = 74, align = "RIGHT", text = function(r) return r.target and ns.moneyShort(r.target) or "-" end,
              sort = function(r) return r.target end },
            { title = "Gain", width = 52, align = "RIGHT", text = function(r)
                if not r.gain then return "-" end
                return (r.gain > 0 and "|cff4dff4d" or "|cffff6060") .. ns.pct(r.gain) .. "|r"
            end, sort = function(r) return r.gain end },
            { title = "Why", width = 230, text = tags },
            { title = "Score", width = 44, align = "RIGHT", text = function(r) return string.format("%.1f", r.score) end,
              sort = function(r) return r.score end },
        })
        f.table:SetPoint("TOPLEFT", 4, -58)
        f.table.onEnter = function(r, tip) UI.OutlookTooltip(tip, r) end
        f.table.onClick = function(r, button)
            if button == "RightButton" then
                ns.Outlook.Hide(r.id)
                return
            end
            f.table.selected = r
            local qty = tonumber(f.qty:GetText()) or 20
            ns.Buy.Set(ns.Outlook.Target(r, qty))
            f.table:Refresh()
        end

        f.buy = UI.BuyButton(f, 380, 30)
        f.buy:SetPoint("TOPLEFT", f.table, "BOTTOMLEFT", 0, -8)
        local ql = W.Label(f, "Buy up to", nil, W.C.text)
        ql:SetPoint("LEFT", f.buy, "RIGHT", 12, 0)
        f.qty = W.Edit(f, 50)
        f.qty:SetPoint("LEFT", ql, "RIGHT", 6, 0)
        f.qty:SetText("20")
        f.qty:SetNumeric(true)
        local qn = W.Label(f, "units, near today's cheapest price", "small", W.C.dim)
        qn:SetPoint("LEFT", f.qty, "RIGHT", 6, 0)

        local h = W.Label(f, "Your investments", nil, W.C.gold)
        h:SetPoint("TOPLEFT", f.buy, "BOTTOMLEFT", 0, -12)
        f.investSummary = W.Label(f, "", "small", W.C.text)
        f.investSummary:SetPoint("LEFT", h, "RIGHT", 12, 0)
        f.investSummary:SetWidth(560)
        f.invest = W.Table(f, 726, 112, {
            { title = "Item", width = 200, text = function(e) return UI.ItemText(e.id) end },
            { title = "Qty", width = 60, align = "RIGHT", text = function(e) return e.qty end },
            { title = "Paid each", width = 100, align = "RIGHT", text = function(e) return ns.moneyShort(e.avg) end },
            { title = "Worth each", width = 100, align = "RIGHT", text = function(e) return e.worth and ns.moneyShort(e.worth) or "-" end },
            { title = "Value", width = 110, align = "RIGHT", text = function(e) return e.value and ns.moneyShort(e.value) or "-" end },
            { title = "Profit", width = 110, align = "RIGHT", text = function(e)
                if not e.profit then return "-" end
                return (e.profit >= 0 and "|cff4dff4d" or "|cffff6060") .. ns.moneyShort(e.profit) .. "|r"
            end },
        })
        f.invest:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -6)
        f.invest.onEnter = function(e, tip)
            UI.ItemTooltip(e.id, tip)
            tip:AddLine(" ")
            tip:AddLine("Worth each: what it sells for now after the auction cut. Sales logged from mail close the investment.", 0.7, 0.7, 0.7, true)
            tip:AddLine("Right-click: stop tracking.", 0.7, 0.7, 0.7, true)
        end
        f.invest.onClick = function(e, button)
            if button == "RightButton" then ns.Outlook.Forget(e.id) end
        end
    end,
    refresh = function(f)
        local rows = ns.Outlook.Filtered(filter)
        local sel = f.table.selected
        f.table.selected = nil
        for _, r in ipairs(rows) do if sel and r.id == sel.id then f.table.selected = r end end
        f.table:SetData(ns.copy(rows), ns.realm.lastScan and "Nothing points up right now. More days of scans give more to go on."
            or "Scan the auction house (and keep scanning daily) to build the outlook.")
        local list, total = ns.Outlook.Investments()
        f.invest:SetData(list, "Buy from the list above to track an investment.")
        f.investSummary:SetText(string.format("Paid %s  |  worth %s  |  %s open  |  %s made on sold ones",
            ns.moneyShort(total.cost), ns.moneyShort(total.value),
            (total.profit >= 0 and "|cff4dff4d+" or "|cffff6060") .. ns.moneyShort(total.profit) .. "|r",
            ns.moneyShort(total.realized)))
    end,
})

for _, m in ipairs({ "OUTLOOK_CHANGED", "INVEST_CHANGED" }) do
    ns.listen(m, function() if ns.UI.current == "outlook" then ns.UI.Refresh("outlook") end end)
end

-- Deals: scan the whole auction house, list everything below what it's worth, buy with one press each.
local _, ns = ...
local W, UI = ns.W, ns.UI

local filter = "all"

UI.AddTab({
    key = "deals", label = "Scan & Deals", icon = "Interface\\Icons\\INV_Misc_Spyglass_02",
    build = function(f)
        UI.Header(f, "Scan & Deals")
        f.scanBtn = W.Button(f, "Scan auction house", 170, 26, function() ns.Scanner.Start() end)
        f.scanBtn:SetPoint("TOPLEFT", 4, -32)
        f.scanBtn.tip = "Reads every item on sale (about a minute; keep the auction house open and don't search meanwhile). No cooldown."
        f.status = W.Label(f, "", nil, W.C.text)
        f.status:SetPoint("LEFT", f.scanBtn, "RIGHT", 10, 0)
        f.status:SetWidth(380)
        f.filter = W.Cycle(f, 150, { { "all", "Show: all deals" }, { "vendor", "Show: vendor flips" },
            { "flip", "Show: resale flips" }, { "de", "Show: disenchant" } },
            function() return filter end, function(v) filter = v; UI.Refresh("deals") end)
        f.filter:SetPoint("TOPRIGHT", -4, -32)

        f.table = W.Table(f, 726, 330, {
            { title = "Item", width = 210, text = function(d) return UI.ItemText(d.id) end, sort = function(d) return ns.Items.Name(d.id) end },
            { title = "Type", width = 80, text = function(d) return ns.Deals.KIND_LABEL[d.kind] end, sort = function(d) return d.kind end },
            { title = "Price", width = 95, align = "RIGHT", text = function(d) return ns.moneyShort(d.price) end, sort = function(d) return d.price end },
            { title = "Worth", width = 95, align = "RIGHT", text = function(d) return ns.moneyShort(d.worth) end, sort = function(d) return d.worth end },
            { title = "Profit", width = 95, align = "RIGHT", text = function(d) return ns.moneyShort(d.profit) end, sort = function(d) return d.profit end },
            { title = "ROI", width = 70, align = "RIGHT", text = function(d) return ns.pct(d.roi) end, sort = function(d) return d.roi end },
            { title = "On sale", width = 70, align = "RIGHT", text = function(d) return d.qty end, sort = function(d) return d.qty end },
        })
        f.table:SetPoint("TOPLEFT", 4, -66)
        f.table.onClick = function(d, button)
            if button == "RightButton" then
                ns.Deals.Skip(d.id)
            else
                f.table.selected = d
                ns.Buy.Set(ns.Deals.Target(d))
                f.table:Refresh()
            end
        end
        f.table.onEnter = function(d, tip)
            UI.ItemTooltip(d.id, tip)
            tip:AddLine(" ")
            if d.kind == "vendor" then
                tip:AddLine("A vendor pays more than this costs: a sure profit. Bought units are sold at your next merchant visit (Settings).", 0.3, 1, 0.3, true)
            elseif d.kind == "flip" then
                tip:AddLine("Far below its usual price. Relisting at market value isn't guaranteed to sell.", 1, 0.82, 0.2, true)
            else
                tip:AddLine("Its disenchant materials are worth more on average. A single disenchant can come out lower.", 1, 0.82, 0.2, true)
            end
            tip:AddLine("Click: check live price and get ready to buy. Right-click: skip.", 0.7, 0.7, 0.7, true)
        end

        f.buy = UI.BuyButton(f, 420, 32)
        f.buy:SetPoint("TOPLEFT", f.table, "BOTTOMLEFT", 0, -10)
        f.first = W.Button(f, "Start from best deal", 150, 32, function() ns.Deals.BuyFirst() end)
        f.first:SetPoint("LEFT", f.buy, "RIGHT", 8, 0)
        f.skip = W.Button(f, "Skip", 70, 32, function()
            local t = ns.Buy.target
            if t and t.deal then
                ns.Deals.Skip(t.itemID)
                ns.Deals.BuyFirst()
            end
        end)
        f.skip:SetPoint("LEFT", f.first, "RIGHT", 8, 0)
        f.summary = W.Label(f, "", "small", W.C.dim)
        f.summary:SetPoint("TOPLEFT", f.buy, "BOTTOMLEFT", 0, -20)
    end,
    refresh = function(f)
        local s = ns.Scanner
        if s.IsScanning() then
            f.scanBtn:SetText("Stop scan")
            f.status:SetText(string.format("Scanning... %d%% (%d results)", math.floor(s.Progress() * 100), s.Results()))
        else
            f.scanBtn:SetText("Scan auction house")
            f.status:SetText(s.message or ("Last scan " .. ns.ago(ns.realm.lastScan)))
        end
        f.scanBtn:SetEnabled(ns.AH.open)
        local list = ns.Deals.Filtered(filter)
        f.table:SetData(ns.copy(list), ns.realm.lastScan and "No deals at your minimum profit." or "Scan the auction house to find deals.")
        local total = 0
        for _, d in ipairs(list) do total = total + d.profit end
        f.summary:SetText(string.format("%d deals, %s profit if you bought one of each. Spent this session: %s. Keybind Buy under Key Bindings > GoldMaster.",
            #list, ns.money(total), ns.money(ns.Buy.sessionSpent)))
    end,
})

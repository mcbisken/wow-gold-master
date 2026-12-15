-- Sell & Cancel: post what's worth listing with one press per item, and cancel undercut auctions.
local _, ns = ...
local W, UI = ns.W, ns.UI

UI.AddTab({
    key = "selling", label = "Sell & Cancel", icon = "Interface\\Icons\\INV_Misc_Bag_07",
    build = function(f)
        UI.Header(f, "Sell")
        f.build = W.Button(f, "Find items to sell", 150, 24, function() ns.Post.Build() end)
        f.build:SetPoint("TOPLEFT", 4, -30)
        f.build.tip = "Lists bag items the auction house pays more for than a vendor (needs prices from a scan)."
        f.start = W.Button(f, "Start posting", 120, 24, function() ns.Post.Start() end)
        f.start:SetPoint("LEFT", f.build, "RIGHT", 6, 0)
        f.skip = W.Button(f, "Skip item", 90, 24, function() ns.Post.Skip() end)
        f.skip:SetPoint("LEFT", f.start, "RIGHT", 6, 0)
        f.dur = W.Cycle(f, 120, { { 1, "Duration: 12 h" }, { 2, "Duration: 24 h" }, { 3, "Duration: 48 h" } },
            function() return ns.db.settings.duration end, function(v) ns.db.settings.duration = v end)
        f.dur:SetPoint("LEFT", f.skip, "RIGHT", 6, 0)

        f.queue = W.Table(f, 726, 190, {
            { title = "Item", width = 230, text = function(e) return UI.ItemText(e.id) end },
            { title = "Count", width = 60, align = "RIGHT", text = function(e) return e.count end },
            { title = "Market", width = 100, align = "RIGHT", text = function(e) return ns.moneyShort(e.market) end },
            { title = "Post at", width = 100, align = "RIGHT", text = function(e) return e.price and ns.moneyShort(e.price) or "" end },
            { title = "Status", width = 230, text = function(e)
                if e.done then return "|cff20ff20posted|r" end
                if e.skip then return "|cff9d9d9d" .. e.skip .. "|r" end
                if ns.Post.queue[ns.Post.index] == e then return "|cffffd700next|r " .. (e.reason or "") end
                return ""
            end },
        })
        f.queue:SetPoint("TOPLEFT", 4, -60)
        f.queue.onEnter = function(e, tip)
            UI.ItemTooltip(e.id, tip)
            tip:AddLine("Right-click: never offer this item for posting.", 0.7, 0.7, 0.7)
        end
        f.queue.onClick = function(e, button)
            if button == "RightButton" then
                ns.realm.noSell[e.id] = true
                ns.print("%s won't be offered for posting (Settings > clear list to undo).", ns.Items.Name(e.id))
                ns.Post.Build()
            end
        end
        f.post = UI.PostButton(f, 420, 30)
        f.post:SetPoint("TOPLEFT", f.queue, "BOTTOMLEFT", 0, -6)
        f.posted = W.Label(f, "", "small", W.C.dim)
        f.posted:SetPoint("LEFT", f.post, "RIGHT", 10, 0)

        local h = W.Label(f, "Cancel undercut auctions", "big", W.C.gold)
        h:SetPoint("TOPLEFT", f.post, "BOTTOMLEFT", 0, -30)
        f.scan = W.Button(f, "Check my auctions", 150, 24, function() ns.Cancel.Scan() end)
        f.scan:SetPoint("LEFT", h, "RIGHT", 16, 0)
        f.cancels = W.Table(f, 726, 120, {
            { title = "Item", width = 230, text = function(c) return UI.ItemText(c.id) end },
            { title = "Qty", width = 50, align = "RIGHT", text = function(c) return c.qty end },
            { title = "Your price", width = 110, align = "RIGHT", text = function(c) return ns.moneyShort(c.unit) end },
            { title = "Cheapest now", width = 110, align = "RIGHT", text = function(c) return ns.moneyShort(c.cheapest) end },
            { title = "Repost at", width = 110, align = "RIGHT", text = function(c) return ns.moneyShort(c.repost) end },
        })
        f.cancels:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -8)
        f.cancel = UI.CancelButton(f, 420, 30)
        f.cancel:SetPoint("TOPLEFT", f.cancels, "BOTTOMLEFT", 0, -6)
    end,
    refresh = function(f)
        local open = ns.AH.open
        f.start:SetEnabled(open)
        f.scan:SetEnabled(open)
        f.queue:SetData(ns.copy(ns.Post.queue), open and "Click \"Find items to sell\"." or "Open the auction house.")
        f.posted:SetText(string.format("Posted this session: %d for %s", ns.Post.posted.count, ns.money(ns.Post.posted.value)))
        f.cancels:SetData(ns.copy(ns.Cancel.list), ns.Cancel.message or "")
    end,
})

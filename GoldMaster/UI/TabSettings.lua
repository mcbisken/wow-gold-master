-- Settings.
local _, ns = ...
local W, UI = ns.W, ns.UI

local function S() return ns.db.settings end

UI.AddTab({
    key = "settings", label = "Settings", icon = "Interface\\Icons\\INV_Misc_Gear_01",
    build = function(f)
        UI.Header(f, "Settings")
        local y = -34
        local function check(label, key, tip, x)
            local c = W.Check(f, label, function() return S()[key] end, function(v) S()[key] = v end, tip)
            c:SetPoint("TOPLEFT", x or 4, y)
            if not x or x > 300 then y = y - 26 end
            return c
        end
        local function row(widget, x)
            widget:SetPoint("TOPLEFT", x or 4, y)
            y = y - 28
        end

        local h1 = W.Label(f, "Deals", nil, W.C.gold) h1:SetPoint("TOPLEFT", 4, y) y = y - 22
        row(W.MoneySetting(f, "Minimum profit per item", "minProfit", "Deals and vendor flips below this profit per item are not listed."))
        row(W.NumberSetting(f, "Resale flip: % under market", "flipDiscount", 100))
        row(W.NumberSetting(f, "Resale flip: days of history", "flipMinDays", 1))
        row(W.MoneySetting(f, "Spending cap per session (0 = none)", "maxSpend"))
        check("Count disenchant value", "includeDisenchant", "Gear counts as a deal when its average disenchant materials are worth more.")
        check("Sell vendor-deal purchases at the next merchant", "sellDeals")

        local h2 = W.Label(f, "Posting", nil, W.C.gold) h2:SetPoint("TOPLEFT", 4, y) y = y - 22
        row(W.MoneySetting(f, "Undercut by", "undercut", "The least to undercut the cheapest other seller by."))
        row(W.NumberSetting(f, "...or by % of the price", "undercutPct", 100, "Undercut by this share of the price when it's more than the amount above (0 = off)."))
        row(W.NumberSetting(f, "Never post under (% of market)", "minPricePct", 100))
        row(W.NumberSetting(f, "No competition: % of market", "noCompetitionPct", 100))
        row(W.NumberSetting(f, "Listing must beat vendor by (x)", "vendorMargin", 1))

        local h4 = W.Label(f, "Price outlook", nil, W.C.gold) h4:SetPoint("TOPLEFT", 4, y) y = y - 22
        row(W.MoneySetting(f, "Ignore items cheaper than", "outlookMinPrice", "Items under this price are left out of the price outlook."))

        local h5 = W.Label(f, "Window", nil, W.C.gold) h5:SetPoint("TOPLEFT", 4, y) y = y - 22
        row(W.NumberSetting(f, "Window size (%)", "uiScale", 100, "60 to 150. Applies right away."))
        row(W.MoneySetting(f, "Gold goal, all characters", "goldGoal", "Shown as a progress bar on the Dashboard. 0 = none. Also: /gold goal 10000"))

        -- right column
        local ry = -34
        local function rcheck(label, key, tip)
            local c = W.Check(f, label, function() return S()[key] end, function(v)
                S()[key] = v
                ns.emit("SETTING", key, v)
            end, tip)
            c:SetPoint("TOPLEFT", 380, ry)
            ry = ry - 26
        end
        local h3 = W.Label(f, "General", nil, W.C.gold) h3:SetPoint("TOPLEFT", 380, ry) ry = ry - 22
        rcheck("Prices on item tooltips", "tooltip")
        rcheck("Shift on a stack: price of the whole stack", "tooltipShiftStack")
        rcheck("How many you own on tooltips", "tooltipOwned", "Bags, bank and your other characters on this realm. The bank is read when you open it.")
        rcheck("Sound on deals and snipes", "sound")
        rcheck("Flash the taskbar on deals and snipes", "flash")
        rcheck("Show the panel next to the auction house", "ahPanel")
        rcheck("Auto repair at merchants", "autoRepair")
        rcheck("Sell junk at merchants", "autoSellJunk")
        rcheck("Log auction sales from mail", "logMail")
        rcheck("Minimap button hidden", "minimapHidden", "Use /gold to open the window.")
        rcheck("Gold-per-hour overlay while farming", "farmHud", "A small box with your gold per hour during a farm session.")
        rcheck("Debug messages", "debug")

        ry = ry - 10
        local report = W.Button(f, "Report (copy after testing)", 220, 24, function() ns.W.CopyBox("GoldMaster report", ns.Report.Text()) end)
        report:SetPoint("TOPLEFT", 380, ry) ry = ry - 30
        local noSell = W.Button(f, "Clear the never-sell list", 220, 24, function()
            wipe(ns.realm.noSell)
            ns.print("Never-sell list cleared.")
        end)
        noSell:SetPoint("TOPLEFT", 380, ry) ry = ry - 30
        local reset = W.Button(f, "Forget this realm's prices", 220, 24, function()
            StaticPopup_Show("GOLDMASTER_RESET_PRICES")
        end)
        reset:SetPoint("TOPLEFT", 380, ry)
        StaticPopupDialogs["GOLDMASTER_RESET_PRICES"] = {
            text = "Forget every price GoldMaster stored for this realm?", button1 = YES, button2 = NO,
            OnAccept = function()
                wipe(ns.realm.prices)
                ns.Prices.version = (ns.Prices.version or 0) + 1
                ns.realm.lastScan = nil
                ns.Deals.list = {}
                ns.emit("PRICES_UPDATED")
                ns.print("Prices cleared.")
            end,
            timeout = 0, whileDead = true, hideOnEscape = true,
        }
    end,
})

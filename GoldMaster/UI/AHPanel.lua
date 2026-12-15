-- A panel docked to the right of the auction house, laid out like the AH tools people know (TSM's
-- one big action button, Auctionator's Buy / Sell / Cancel tabs):
--   * a title bar (your gold, collapse, open the main window),
--   * Scan with a progress bar, and a line with this session's buying, posting and sniping,
--   * tabs: Buy (deals from the last scan), Sell (the post queue), Cancel (your undercut auctions) and
--     Rise (the price outlook), each with its list and its tools,
--   * one big action button for the open tab, saying exactly what the next press does, with the item's
--     icon. A tab turns green when its action is ready while you're on another tab.
-- The action buttons call the module's Click directly, as the game requires (see UI.BuyButton).
local _, ns = ...
local W, UI = ns.W, ns.UI
local Panel = {}
ns.AHPanel = Panel

local WIDTH, HEIGHT, PAD = 300, 520, 10
local INNER = WIDTH - 2 * PAD          -- 280
local COLS = INNER - 14                 -- what table columns may use: row insets and the scrollbar
local ACTION = { buy = "buy", rise = "buy", sell = "post", cancel = "cancel" }
local ACCENT = { buy = { 1, 0.82, 0.2, 1 }, post = { 0.3, 0.9, 0.3, 1 }, cancel = { 1, 0.4, 0.35, 1 } }
local KIND_SHORT = { vendor = "Vendor", flip = "Flip", de = "DE" }

local function settings() return ns.db.settings end

-- The item the action button would act on, for its icon.
local function actionItem(kind)
    if kind == "buy" then return ns.Buy.target and ns.Buy.target.itemID end
    if kind == "post" then
        local e = ns.Post.queue[ns.Post.index]
        return e and e.id
    end
    local c = ns.Cancel.list[1]
    return c and c.id
end

local function ready(kind)
    if kind == "buy" then return ns.Buy.CanClick() and true or false end
    if kind == "post" then return ns.Post.state == "ready" or ns.Post.state == "confirm" end
    return ns.Cancel.state == "ready" and #ns.Cancel.list > 0
end

local function message(kind)
    if kind == "buy" then return ns.Buy.message end
    if kind == "post" then return ns.Post.message end
    return ns.Cancel.message
end

-- columns and behaviour of each tab's list (column widths add up to COLS)
local LISTS = {
    buy = {
        columns = {
            { title = "Item", width = 150, text = function(d) return UI.ItemText(d.id) end, sort = function(d) return ns.Items.Name(d.id) end },
            { title = "Type", width = 44, text = function(d) return KIND_SHORT[d.kind] or d.kind end },
            { title = "Profit", width = 72, align = "RIGHT", text = function(d) return ns.moneyShort(d.profit) end, sort = function(d) return d.profit end },
        },
        data = function() return ns.copy(ns.Deals.list, 100), ns.realm.lastScan and "No deals in the last scan." or "Scan to find deals." end,
        click = function(d, button)
            if button == "RightButton" then ns.Deals.Skip(d.id) else ns.Buy.Set(ns.Deals.Target(d)) end
        end,
        tip = function(d, tip)
            UI.ItemTooltip(d.id, tip)
            tip:AddLine(ns.Deals.KIND_LABEL[d.kind] or d.kind, 1, 0.82, 0.2)
            tip:AddLine("Click: buy this one next. Right-click: skip it.", 0.7, 0.7, 0.7)
        end,
    },
    sell = {
        columns = {
            { title = "Item", width = 140, text = function(e) return UI.ItemText(e.id) end },
            { title = "#", width = 30, align = "RIGHT", text = function(e) return e.done and "" or e.count end },
            { title = "Price", width = 96, align = "RIGHT", text = function(e)
                if e.done then return "|cff20ff20posted|r" end
                if e.skip then return "|cff9d9d9d" .. e.skip .. "|r" end
                if ns.Post.queue[ns.Post.index] == e then
                    return "|cffffd700> |r" .. (e.price and ns.moneyShort(e.price) or "...")
                end
                return ns.moneyShort(e.price or e.market)
            end },
        },
        data = function()
            return ns.copy(ns.Post.queue), "Press \"Find items\" to list what's worth selling from your bags."
        end,
        click = function(e) ns.Post.JumpTo(e) end,
        tip = function(e, tip)
            UI.ItemTooltip(e.id, tip)
            if e.reason then tip:AddLine("Price: " .. e.reason, 0.9, 0.9, 0.9, true) end
            if not e.done then tip:AddLine("Click: post this one next.", 0.7, 0.7, 0.7) end
        end,
    },
    cancel = {
        columns = {
            { title = "Item", width = 122, text = function(c) return UI.ItemText(c.id) end },
            { title = "Yours", width = 70, align = "RIGHT", text = function(c) return ns.moneyShort(c.unit) end },
            { title = "Cheapest", width = 74, align = "RIGHT", text = function(c) return ns.moneyShort(c.cheapest) end },
        },
        data = function()
            return ns.copy(ns.Cancel.list), "Press \"Check my auctions\" to find the ones someone undercut."
        end,
        click = function(c) ns.Cancel.MoveFirst(c) end,
        tip = function(c, tip)
            UI.ItemTooltip(c.id, tip)
            tip:AddDoubleLine("Repost at", ns.money(c.repost), 1, 0.82, 0.2, 1, 1, 1)
            tip:AddLine("Click: cancel this one next.", 0.7, 0.7, 0.7)
        end,
    },
    rise = {
        columns = {
            { title = "Item", width = 136, text = function(d) return UI.ItemText(d.id) end },
            { title = "Now", width = 62, align = "RIGHT", text = function(d) return ns.moneyShort(d.now) end },
            { title = "Gain", width = 68, align = "RIGHT", text = function(d)
                if not d.gain then return string.format("|cff9d9d9dscore %.1f|r", d.score or 0) end
                return (d.gain > 0 and "|cff4dff4d" or "|cffff6060") .. ns.pct(d.gain) .. "|r"
            end },
        },
        data = function() return ns.copy(ns.Outlook.Build(), 100), "Nothing points up yet. Scan daily to build history." end,
        click = function(d, button)
            if button == "RightButton" then ns.Outlook.Hide(d.id) else ns.Buy.Set(ns.Outlook.Target(d, 20)) end
        end,
        tip = function(d, tip)
            UI.OutlookTooltip(tip, d)
            tip:AddLine("Click: buy up to 20 near today's cheapest. Right-click: hide for a week.", 0.7, 0.7, 0.7, true)
        end,
    },
}

-- The row of tools under each tab's list; buttons = { { text, width, onClick, tip } or a widget }.
-- Widths in a row add up to at most INNER.
local function toolRow(p, tab, y, buttons)
    p.tools[tab] = {}
    local x = PAD
    for _, def in ipairs(buttons) do
        local b = def
        if type(def[1]) == "string" then
            b = W.Button(p.body, def[1], def[2], 20, def[3])
            b.tip = def[4]
            b.width = def[2]
        end
        b:SetPoint("TOPLEFT", x, y)
        x = x + b.width + 4
        table.insert(p.tools[tab], b)
    end
    return p.tools[tab]
end

local function actionButton(p, kind)
    local make = kind == "buy" and UI.BuyButton or kind == "post" and UI.PostButton or UI.CancelButton
    local b = make(p.body, INNER, 38)
    b:SetPoint("BOTTOMLEFT", PAD, 38)
    b:SetBackdropBorderColor(unpack(ACCENT[kind]))
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("LEFT", 5, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.icon = icon
    -- the text gets the space right of the icon, in up to two lines (item names can be long)
    b.label:ClearAllPoints()
    b.label:SetPoint("TOPLEFT", 38, -2)
    b.label:SetPoint("BOTTOMRIGHT", -6, 2)
    b.label:SetJustifyH("LEFT")
    b.label:SetJustifyV("MIDDLE")
    b.label:SetWordWrap(true)
    -- the module's message under it: as much as fits; the whole of it is in the button's tooltip
    b.status:ClearAllPoints()
    b.status:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 2, -3)
    b.status:SetPoint("BOTTOMRIGHT", p.body, "BOTTOMRIGHT", -PAD, 4)
    b.status:SetJustifyV("TOP")
    b.status:SetWordWrap(true)
    b.kind = kind
    return b
end

local function build()
    local p = CreateFrame("Frame", "GoldMasterAHPanel", UIParent, "BackdropTemplate")
    p:SetSize(WIDTH, HEIGHT)
    W.Skin(p, W.C.bg)
    p:SetFrameStrata("HIGH")
    p:EnableMouse(true)
    p.tools = {}

    -- title bar
    local bar = CreateFrame("Frame", nil, p, "BackdropTemplate")
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(28)
    W.Skin(bar, W.C.header, W.C.header)
    local line = bar:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(W.C.gold[1], W.C.gold[2], W.C.gold[3], 0.5)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    local logo = bar:CreateTexture(nil, "OVERLAY")
    logo:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    logo:SetSize(18, 18)
    logo:SetPoint("LEFT", 7, 0)
    local title = W.Label(bar, "GoldMaster", nil, W.C.gold)
    title:SetPoint("LEFT", logo, "RIGHT", 6, 0)
    p.collapse = W.Button(bar, "-", 20, 18, function() Panel.SetCollapsed(not settings().ahPanelCollapsed) end)
    p.collapse:SetPoint("RIGHT", -4, 0)
    p.collapse.tip = "Fold the panel up (or out again)."
    p.open = W.Button(bar, "Window", 52, 18, function() ns.UI.Toggle() end)
    p.open:SetPoint("RIGHT", p.collapse, "LEFT", -4, 0)
    p.open.tip = "Open the GoldMaster window."
    p.gold = W.Label(bar, "", "small", W.C.text, "RIGHT")
    p.gold:SetPoint("RIGHT", p.open, "LEFT", -6, 0)

    local body = CreateFrame("Frame", nil, p)
    body:SetAllPoints()
    p.body = body

    -- scan and the session line
    p.scan = W.Button(body, "Scan auction house", INNER, 26, function() ns.Scanner.Start() end)
    p.scan:SetPoint("TOPLEFT", PAD, -38)
    p.scan.tip = "Reads every item on sale (about a minute). Don't search the auction house meanwhile. Click again to stop."
    p.progress = W.ProgressBar(body, INNER, 16)
    p.progress:SetPoint("TOPLEFT", p.scan, "BOTTOMLEFT", 0, -4)
    p.session = W.Label(body, "", "small", W.C.dim)
    p.session:SetPoint("TOPLEFT", p.progress, "BOTTOMLEFT", 0, -6)
    p.session:SetWidth(INNER)
    p.session:SetWordWrap(false)

    -- tabs
    local tw = math.floor((INNER - 9) / 4)
    p.tabs = W.TabStrip(body, {
        { key = "buy", label = "Buy", width = tw, tip = "Deals from the last scan." },
        { key = "sell", label = "Sell", width = tw, tip = "Post what sells for more here than at a vendor." },
        { key = "cancel", label = "Cancel", width = tw, tip = "Your auctions someone undercut." },
        { key = "rise", label = "Rise", width = tw, tip = "Price outlook: items that might get more expensive." },
    }, function(key) Panel.SelectTab(key) end, 22)
    p.tabs:SetPoint("TOPLEFT", PAD, -112)

    -- one list per tab, only the open tab's shown
    p.lists = {}
    for key, def in pairs(LISTS) do
        local t = W.Table(body, INNER, 256, def.columns)
        t:SetPoint("TOPLEFT", PAD, -138)
        t.onClick = def.click
        t.onEnter = def.tip
        t:Hide()
        p.lists[key] = t
    end

    -- each tab's tools, in a row under the list
    local y = -400
    toolRow(p, "buy", y, {
        { "Best deal", 72, function() ns.Deals.BuyFirst() end, "Make the most profitable deal the next buy." },
        { "Start sniping", 108, function() ns.Sniper.Toggle() end, "Search your Sniper list over and over (Sniper tab in the window)." },
        { "Shopping", 92, function() ns.Crafting.StartShopping() end, "Buy what's on the crafting shopping list." },
    })
    p.best, p.snipe, p.shop = unpack(p.tools.buy)
    p.duration = W.Cycle(body, 142, { { 1, "Duration: 12 h" }, { 2, "Duration: 24 h" }, { 3, "Duration: 48 h" } },
        function() return settings().duration end, function(v) ns.Post.SetDuration(v) end)
    p.duration:SetHeight(20)
    p.duration.width = 142
    p.duration.tip = "How long new auctions last."
    toolRow(p, "sell", y, {
        { "Find items", 80, function() ns.Post.Build() ns.Post.Start() end, "List what in your bags is worth selling and price the first one." },
        { "Skip", 50, function() ns.Post.Skip() end, "Leave this item and go to the next." },
        p.duration,
    })
    p.find, p.skip = p.tools.sell[1], p.tools.sell[2]
    toolRow(p, "cancel", y, {
        { "Check my auctions", 140, function() ns.Cancel.Scan() end, "Compare your auctions with the cheapest price now." },
    })
    p.check = p.tools.cancel[1]
    toolRow(p, "rise", y, {
        { "Open price outlook", 140, function() ns.UI.Show("outlook") end, "The full list, with every reason." },
    })
    p.outlook = p.tools.rise[1]

    -- the action buttons, one shown at a time
    p.buy = actionButton(p, "buy")
    p.post = actionButton(p, "post")
    p.cancel = actionButton(p, "cancel")

    p:Hide()
    Panel.frame = p
    Panel.SelectTab(LISTS[settings().ahPanelTab] and settings().ahPanelTab or "buy")
    Panel.SetCollapsed(settings().ahPanelCollapsed, true)
    return p
end

function Panel.SelectTab(key)
    local p = Panel.frame
    if not p or not LISTS[key] then return end
    p.tab = key
    settings().ahPanelTab = key
    p.tabs:Select(key, true)
    for k, t in pairs(p.lists) do t:SetShown(k == key) end
    for k, buttons in pairs(p.tools) do
        for _, b in ipairs(buttons) do b:SetShown(k == key) end
    end
    local action = ACTION[key]
    for _, kind in ipairs({ "buy", "post", "cancel" }) do
        p[kind]:SetShown(kind == action)
        p[kind].status:SetShown(kind == action)
    end
    Panel.Refresh()
end

function Panel.SetCollapsed(collapsed, quiet)
    settings().ahPanelCollapsed = collapsed and true or false
    local p = Panel.frame
    if not p then return end
    p.body:SetShown(not collapsed)
    p:SetHeight(collapsed and 30 or HEIGHT)
    p.collapse:SetText(collapsed and "+" or "-")
    if not quiet then Panel.Refresh() end
end

function Panel.Refresh()
    local p = Panel.frame
    if not p or not p:IsShown() then return end
    p.gold:SetText(ns.moneyShort(GetMoney()))
    -- scan
    local s = ns.Scanner
    if s.IsScanning() then
        local frac = s.Progress()
        p.scan:SetText("Stop scan")
        p.progress:SetProgress(frac, string.format("Scanning %d%%, %d results", math.floor(frac * 100), s.Results()))
    else
        p.scan:SetText("Scan auction house")
        local deals = #ns.Deals.list
        p.progress:SetProgress(ns.realm.lastScan and 1 or 0, s.message or (ns.realm.lastScan
            and string.format("Last scan %s, %d deal%s", ns.ago(ns.realm.lastScan), deals, deals == 1 and "" or "s")
            or "Not scanned yet"))
    end
    -- session line
    p.session:SetText(string.format("Spent %s    Posted %d (%s)%s", ns.moneyShort(ns.Buy.sessionSpent),
        ns.Post.posted.count, ns.moneyShort(ns.Post.posted.value), ns.Sniper.running and "    |cffffd700Sniping|r" or ""))
    -- tabs: counts, and green when their action is ready while another tab is open
    local postLeft = ns.Post.Left()
    p.tabs:SetLabel("buy", #ns.Deals.list > 0 and ("Buy " .. #ns.Deals.list) or "Buy")
    p.tabs:SetLabel("sell", postLeft > 0 and ("Sell " .. postLeft) or "Sell")
    p.tabs:SetLabel("cancel", #ns.Cancel.list > 0 and ("Cancel " .. #ns.Cancel.list) or "Cancel")
    local action = ACTION[p.tab]
    p.tabs:SetAlert("buy", action ~= "buy" and ready("buy"))
    p.tabs:SetAlert("sell", action ~= "post" and ready("post"))
    p.tabs:SetAlert("cancel", action ~= "cancel" and ready("cancel"))
    -- tools
    p.snipe:SetText(ns.Sniper.running and "Stop sniping" or "Start sniping")
    p.skip:SetEnabled(ns.Post.queue[ns.Post.index] ~= nil)
    p.duration:Refresh()
    -- list, with the row the action button acts on marked
    local def, t = LISTS[p.tab], p.lists[p.tab]
    local data, empty = def.data()
    t.selected = nil
    t:SetData(data, empty)
    local current
    if p.tab == "sell" then current = ns.Post.queue[ns.Post.index]
    elseif p.tab == "cancel" then current = ns.Cancel.list[1]
    else
        local target = ns.Buy.target and ns.Buy.target.itemID
        for _, d in ipairs(t.data) do if d.id == target then current = d break end end
    end
    t.selected = current
    t:Refresh()
    -- action buttons: the item's icon (grey when there's nothing to press), the message in the tooltip
    for _, kind in ipairs({ "buy", "post", "cancel" }) do
        local id = actionItem(kind)
        local b = p[kind]
        b.icon:SetTexture(id and ns.Items.Icon(id) or "Interface\\Icons\\INV_Misc_Coin_01")
        b.icon:SetDesaturated(not ready(kind))
        b.tip = message(kind)
    end
end

local function show()
    local p = Panel.frame or build()
    local anchor = AuctionHouseFrame
    p:ClearAllPoints()
    if anchor then
        p:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 4, 0)
    else
        p:SetPoint("LEFT", UIParent, "CENTER", 200, 0)
    end
    p:Show()
    UI.UpdateActions()
    Panel.Refresh()
end

local refreshSoon = ns.debounce(0.2, Panel.Refresh)
for _, m in ipairs({ "SCAN_STATE", "SCAN_PROGRESS", "DEALS_CHANGED", "SNIPE_STATE", "SNIPE_CHECK", "BUY_STATE",
    "BOUGHT", "OUTLOOK_CHANGED", "POST_STATE", "POST_QUEUE", "POSTED", "CANCEL_STATE", "CANCEL_LIST", "MONEY",
    "PRICES_UPDATED" }) do
    ns.listen(m, refreshSoon)
end

ns.listen("AH_OPEN", function()
    if settings().ahPanel then show() end
end)

ns.listen("AH_CLOSED", function()
    if Panel.frame then Panel.frame:Hide() end
end)

ns.listen("SETTING", function(key, v)
    if key ~= "ahPanel" then return end
    if not v then
        if Panel.frame then Panel.frame:Hide() end
    elseif ns.AH.open then
        show()
    end
end)

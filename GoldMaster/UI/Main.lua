-- Main window: a sidebar of tabs, each tab a frame built the first time it's shown.
local _, ns = ...
local W = ns.W
local UI = { tabs = {}, order = {} }
ns.UI = UI

local WIDTH, HEIGHT, SIDEBAR = 900, 568, 150

-- def = { key, label, build(frame), refresh(frame), events = { "MSG", ... } }
function UI.AddTab(def)
    UI.tabs[def.key] = def
    table.insert(UI.order, def.key)
end

local function body() return UI.frame.body end

local function styleTab(def, selected)
    local btn = def.button
    if not btn then return end
    btn.selected = selected
    btn:SetBackdropColor(unpack(selected and W.C.buttonHover or W.C.panel))
    btn:SetBackdropBorderColor(unpack(selected and W.C.gold or W.C.panel))
    btn.accent:SetShown(selected)
    btn.label:SetTextColor(unpack(selected and W.C.gold or W.C.text))
end

function UI.Select(key)
    local def = UI.tabs[key] or UI.tabs[UI.order[1]]
    if not def then return end
    for k, d in pairs(UI.tabs) do
        if d.frame then d.frame:SetShown(k == def.key) end
        styleTab(d, k == def.key)
    end
    if not def.frame then
        local f = CreateFrame("Frame", nil, body())
        f:SetAllPoints()
        def.frame = f
        ns.safe(def.build, f)
    end
    def.frame:Show()
    UI.current = def.key
    ns.db.settings.lastTab = def.key
    if def.refresh then ns.safe(def.refresh, def.frame) end
end

function UI.Refresh(key)
    local def = UI.tabs[key or UI.current]
    if def and def.frame and def.frame:IsShown() and def.refresh and UI.frame:IsShown() then
        ns.safe(def.refresh, def.frame)
    end
end

-- A sidebar entry: icon, label, a gold bar on the left when selected.
local function tabButton(parent, def)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(SIDEBAR - 12, 28)
    W.Skin(b, W.C.panel, W.C.panel)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(def.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", 8, 0)
    local fs = W.Label(b, def.label, nil, W.C.text)
    fs:SetPoint("LEFT", icon, "RIGHT", 7, 0)
    fs:SetPoint("RIGHT", -4, 0)
    b.label = fs
    local accent = b:CreateTexture(nil, "OVERLAY")
    accent:SetColorTexture(unpack(W.C.gold))
    accent:SetPoint("TOPLEFT", 0, 0)
    accent:SetPoint("BOTTOMLEFT", 0, 0)
    accent:SetWidth(3)
    accent:Hide()
    b.accent = accent
    b:SetScript("OnEnter", function(self) if not self.selected then self:SetBackdropColor(unpack(W.C.button)) end end)
    b:SetScript("OnLeave", function(self) if not self.selected then self:SetBackdropColor(unpack(W.C.panel)) end end)
    b:SetScript("OnClick", function() UI.Select(def.key) end)
    return b
end

-- Status lines under the tabs: scan age, auction house, sniper, farm session.
local function statusText()
    local lines = {}
    local scan = ns.Scanner and ns.Scanner.IsScanning and ns.Scanner.IsScanning()
    if scan then
        lines[#lines + 1] = string.format("|cff20ff20Scanning %d%%|r", math.floor(ns.Scanner.Progress() * 100))
    else
        lines[#lines + 1] = "Scan: " .. ns.ago(ns.realm.lastScan)
    end
    lines[#lines + 1] = (ns.AH and ns.AH.open) and "|cff20ff20Auction house open|r" or "|cff9d9d9dAuction house closed|r"
    if ns.Sniper and ns.Sniper.running then lines[#lines + 1] = "|cffffd700Sniping|r" end
    if ns.Farm and ns.Farm.session then
        local ok, s = pcall(ns.Farm.Summary)
        if ok and s then lines[#lines + 1] = "|cff20ff20Farming " .. ns.moneyShort(s.gph) .. "/h|r" end
    end
    return table.concat(lines, "\n")
end

function UI.ApplyScale()
    local s = ns.db.settings
    s.uiScale = math.max(0.6, math.min(1.5, type(s.uiScale) == "number" and s.uiScale or 1))
    if UI.frame then UI.frame:SetScale(s.uiScale) end
end

local function build()
    local f = W.Window("GoldMasterFrame", "", WIDTH, HEIGHT)
    UI.frame = f
    -- title bar
    local bar = CreateFrame("Frame", nil, f, "BackdropTemplate")
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(30)
    W.Skin(bar, W.C.header, W.C.header)
    bar:EnableMouse(false)
    local line = bar:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(W.C.gold[1], W.C.gold[2], W.C.gold[3], 0.5)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    local logo = bar:CreateTexture(nil, "OVERLAY")
    logo:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    logo:SetSize(20, 20)
    logo:SetPoint("LEFT", 8, 0)
    f.title:Hide()   -- the bar draws over the window's own title, so it gets its own
    local title = W.Label(bar, "GoldMaster", "big", W.C.gold)
    title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
    local ver = W.Label(bar, "v" .. ns.version .. "  |cff6f6f6f- WoW: Forever|r", "small", W.C.dim)
    ver:SetPoint("LEFT", title, "RIGHT", 8, -1)
    f.close:SetFrameLevel((bar:GetFrameLevel() or 1) + 2)
    local gold = W.Label(bar, "", nil, W.C.text, "RIGHT")
    gold:SetPoint("RIGHT", -34, 0)
    f.gold = gold
    -- sidebar
    local side = CreateFrame("Frame", nil, f, "BackdropTemplate")
    side:SetPoint("TOPLEFT", 8, -38)
    side:SetSize(SIDEBAR, HEIGHT - 46)
    W.Skin(side)
    local b = CreateFrame("Frame", nil, f)
    b:SetPoint("TOPLEFT", side, "TOPRIGHT", 8, 0)
    b:SetPoint("BOTTOMRIGHT", -8, 8)
    f.body = b
    for i, key in ipairs(UI.order) do
        local def = UI.tabs[key]
        local btn = tabButton(side, def)
        btn:SetPoint("TOP", 0, -6 - (i - 1) * 31)
        def.button = btn
    end
    local sep = side:CreateTexture(nil, "ARTWORK")
    sep:SetColorTexture(unpack(W.C.border))
    sep:SetHeight(1)
    sep:SetPoint("BOTTOMLEFT", 6, 66)
    sep:SetPoint("BOTTOMRIGHT", -6, 66)
    local status = W.Label(side, "", "small", W.C.dim)
    status:SetPoint("TOPLEFT", sep, "BOTTOMLEFT", 2, -6)
    status:SetWidth(SIDEBAR - 16)
    status:SetJustifyV("TOP")
    f.status = status
    f:SetScript("OnShow", function()
        f.gold:SetText(ns.money(GetMoney()))
        f.status:SetText(statusText())
        UI.Select(UI.current or ns.db.settings.lastTab)
    end)
    UI.ApplyScale()
end

function UI.Show(key)
    if not UI.frame then build() end
    UI.frame:Show()
    if key then UI.Select(key) end
end

function UI.Toggle(key)
    if UI.frame and UI.frame:IsShown() and (not key or UI.current == key) then
        UI.frame:Hide()
    else
        UI.Show(key)
    end
end

-- Refresh the open tab when its data changes (at most 4 times a second).
local refreshSoon = ns.debounce(0.25, function() UI.Refresh() end)
local MESSAGES = { "PRICES_UPDATED", "DEALS_CHANGED", "SCAN_STATE", "SCAN_PROGRESS", "BUY_STATE", "SNIPE_LIST",
    "SNIPE_STATE", "SNIPE_CHECK", "POST_STATE", "POST_QUEUE", "CANCEL_STATE", "CANCEL_LIST", "RECIPES_UPDATED",
    "SHOPPING_CHANGED", "SALE_LOGGED", "MONEY", "FARM_STATE", "FARM_UPDATE", "VENDOR_FLIPS", "MAIL_OPEN",
    "MAIL_COLLECT", "AH_OPEN", "AH_CLOSED", "INVENTORY_CHANGED", "SETTING" }
for _, m in ipairs(MESSAGES) do
    ns.listen(m, function()
        if UI.frame and UI.frame:IsShown() then
            UI.frame.gold:SetText(ns.money(GetMoney()))
            UI.frame.status:SetText(statusText())
            refreshSoon()
        end
    end)
end

ns.listen("SETTING", function(key) if key == "uiScale" then UI.ApplyScale() end end)

-- Shared helpers for tabs
-- An item's name in its quality colour, with its icon in front (noIcon leaves the icon out).
function UI.ItemText(id, noIcon)
    local name, _, quality, _, _, _, _, _, icon = ns.Items.Info(id)
    if not name then return "item:" .. tostring(id) end
    local _, _, _, hex = C_Item.GetItemQualityColor(quality or 1)
    local text = (hex and ("|c" .. hex) or "|cffffffff") .. name .. "|r"
    if noIcon or not icon then return text end
    return "|T" .. tostring(icon) .. ":14:14:0:0:64:64:5:59:5:59|t " .. text
end

function UI.ItemTooltip(id, tip)
    tip:SetItemByID(id)
end

function UI.Header(parent, text, x, y)
    local fs = W.Label(parent, text, "big", W.C.gold)
    fs:SetPoint("TOPLEFT", x or 4, y or -4)
    return fs
end

function UI.Note(parent, text, anchor, x, y, width)
    local fs = W.Label(parent, text, "small", W.C.dim)
    fs:SetPoint("TOPLEFT", anchor or parent, anchor and "BOTTOMLEFT" or "TOPLEFT", x or 0, y or -4)
    fs:SetWidth(width or 700)
    fs:SetWordWrap(true)
    return fs
end

-- Action buttons. Their OnClick calls the module's Click directly: the purchase/post/cancel is the first
-- thing that runs in the click, as the game requires.
local actionButtons = { buy = {}, post = {}, cancel = {} }

local function updateActions()
    for _, b in ipairs(actionButtons.buy) do
        b:SetText(ns.Buy.ButtonText())
        b.status:SetText(ns.Buy.message or "")
    end
    for _, b in ipairs(actionButtons.post) do
        b:SetText(ns.Post.ButtonText())
        b.status:SetText(ns.Post.message or "")
    end
    for _, b in ipairs(actionButtons.cancel) do
        b:SetText(ns.Cancel.ButtonText())
        b.status:SetText(ns.Cancel.message or "")
    end
end
UI.UpdateActions = updateActions

local function actionButton(kind, parent, width, height)
    local b = W.ActionButton(parent, "", width, height or 30, function()
        if kind == "buy" then ns.Buy.Click()
        elseif kind == "post" then ns.Post.Click()
        else ns.Cancel.Click() end
    end)
    local status = W.Label(parent, "", "small", W.C.dim)
    status:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
    status:SetWidth(width)
    b.status = status
    table.insert(actionButtons[kind], b)
    updateActions()
    return b
end

function UI.BuyButton(parent, width, height) return actionButton("buy", parent, width, height) end
function UI.PostButton(parent, width, height) return actionButton("post", parent, width, height) end
function UI.CancelButton(parent, width, height) return actionButton("cancel", parent, width, height) end

for _, m in ipairs({ "BUY_STATE", "POST_STATE", "POST_QUEUE", "CANCEL_STATE", "CANCEL_LIST", "AH_OPEN", "AH_CLOSED" }) do
    ns.listen(m, updateActions)
end

-- Item input: type an item ID or a name the client knows, Shift+click an item into it, or drop an item
-- from your bags on the [+] button. onItem(itemID).
local focusedItemInput
hooksecurefunc("ChatEdit_InsertLink", function(link)
    if focusedItemInput and focusedItemInput:HasFocus() and type(link) == "string" then
        local id = ns.itemID(link)
        if id then
            focusedItemInput:SetText(link)
            focusedItemInput.itemID = id
        end
    end
end)

function UI.ResolveItem(text)
    if not text or text == "" then return nil end
    local id = ns.itemID(text)
    if id then return id end
    local _, link = C_Item.GetItemInfo(text)
    return link and ns.itemID(link)
end

-- Lets Shift+click put item links into an edit box while it has focus.
function UI.AcceptLinks(e)
    e:HookScript("OnEditFocusGained", function(self) focusedItemInput = self end)
    e:HookScript("OnEditFocusLost", function(self) if focusedItemInput == self then focusedItemInput = nil end end)
end

function UI.ItemInput(parent, width, onItem)
    local e = W.Edit(parent, width, function(self, text)
        local id = self.itemID or UI.ResolveItem(text)
        self.itemID = nil
        if id then
            self:SetText("")
            onItem(id)
        else
            ns.print("Unknown item. Use an item ID, Shift+click an item, or drop one on the + button.")
        end
    end)
    e:SetScript("OnEditFocusGained", function(self) focusedItemInput = self end)
    e:SetScript("OnEditFocusLost", function(self) if focusedItemInput == self then focusedItemInput = nil end end)
    e:SetScript("OnTextChanged", function(self, user) if user then self.itemID = nil end end)
    local drop = W.Button(parent, "+", 24, 22)
    drop:SetPoint("LEFT", e, "RIGHT", 4, 0)
    drop.tip = "Drop an item here (or click while holding one)."
    local function take()
        local kind, id = GetCursorInfo()
        if kind == "item" and id then
            ClearCursor()
            onItem(id)
        end
    end
    drop:SetScript("OnReceiveDrag", take)
    drop:SetScript("OnClick", take)
    e.drop = drop
    return e
end

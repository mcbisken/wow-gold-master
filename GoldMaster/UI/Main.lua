-- Main window: a sidebar of tabs, each tab a frame built the first time it's shown.
local _, ns = ...
local W = ns.W
local UI = { tabs = {}, order = {} }
ns.UI = UI

local WIDTH, HEIGHT, SIDEBAR = 900, 560, 150

-- def = { key, label, build(frame), refresh(frame), events = { "MSG", ... } }
function UI.AddTab(def)
    UI.tabs[def.key] = def
    table.insert(UI.order, def.key)
end

local function body() return UI.frame.body end

function UI.Select(key)
    local def = UI.tabs[key] or UI.tabs[UI.order[1]]
    if not def then return end
    for k, d in pairs(UI.tabs) do
        if d.frame then d.frame:SetShown(k == def.key) end
        if d.button then d.button:SetBackdropBorderColor(unpack(k == def.key and W.C.gold or W.C.border)) end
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

local function build()
    local f = W.Window("GoldMasterFrame", "GoldMaster", WIDTH, HEIGHT)
    UI.frame = f
    local gold = W.Label(f, "", nil, W.C.text, "RIGHT")
    gold:SetPoint("TOPRIGHT", -36, -12)
    f.gold = gold
    local side = CreateFrame("Frame", nil, f, "BackdropTemplate")
    side:SetPoint("TOPLEFT", 8, -36)
    side:SetSize(SIDEBAR, HEIGHT - 44)
    W.Skin(side)
    local b = CreateFrame("Frame", nil, f)
    b:SetPoint("TOPLEFT", side, "TOPRIGHT", 8, 0)
    b:SetPoint("BOTTOMRIGHT", -8, 8)
    f.body = b
    for i, key in ipairs(UI.order) do
        local def = UI.tabs[key]
        local btn = W.Button(side, def.label, SIDEBAR - 12, 26, function() UI.Select(key) end)
        btn:SetPoint("TOP", 0, -6 - (i - 1) * 30)
        def.button = btn
    end
    f:SetScript("OnShow", function()
        f.gold:SetText(ns.money(GetMoney()))
        UI.Select(UI.current or ns.db.settings.lastTab)
    end)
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
    "MAIL_COLLECT", "AH_OPEN", "AH_CLOSED" }
for _, m in ipairs(MESSAGES) do
    ns.listen(m, function()
        if UI.frame and UI.frame:IsShown() then
            UI.frame.gold:SetText(ns.money(GetMoney()))
            refreshSoon()
        end
    end)
end

-- Shared helpers for tabs
function UI.ItemText(id)
    local name, _, quality = ns.Items.Info(id)
    if not name then return "item:" .. tostring(id) end
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
    return (color and color.hex or "|cffffffff") .. name .. "|r"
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

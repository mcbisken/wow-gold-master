-- Small flat widget set: windows, buttons, labels, check boxes, edit boxes, a sortable scrolling table,
-- a copy box. Dark panels with a gold accent.
local _, ns = ...
local W = {}
ns.W = W

W.C = {
    bg = { 0.06, 0.06, 0.08, 0.95 }, panel = { 0.11, 0.11, 0.14, 1 }, border = { 0.25, 0.22, 0.12, 1 },
    gold = { 1, 0.82, 0.2, 1 }, text = { 0.92, 0.92, 0.92, 1 }, dim = { 0.6, 0.6, 0.6, 1 },
    button = { 0.18, 0.16, 0.10, 1 }, buttonHover = { 0.30, 0.25, 0.12, 1 }, row = { 1, 1, 1, 0.04 },
    select = { 1, 0.82, 0.2, 0.18 }, green = { 0.3, 1, 0.3, 1 }, red = { 1, 0.35, 0.35, 1 },
}
local C = W.C
local BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1,
}

function W.Skin(frame, bg, border)
    if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
    frame:SetBackdrop(BACKDROP)
    frame:SetBackdropColor(unpack(bg or C.panel))
    frame:SetBackdropBorderColor(unpack(border or C.border))
end

function W.Label(parent, text, size, color, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", size == "big" and "GameFontNormalLarge"
        or size == "small" and "GameFontHighlightSmall" or "GameFontHighlight")
    fs:SetText(text or "")
    if color then fs:SetTextColor(unpack(color)) end
    fs:SetJustifyH(justify or "LEFT")
    return fs
end

-- A movable window with a title and a close button. Position is saved under settings.window[name].
function W.Window(name, title, width, height)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(width, height)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    W.Skin(f, C.bg)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint()
        ns.db.settings.window[name] = { point, rel, x, y }
    end)
    local pos = ns.db.settings.window[name]
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER") end
    local t = W.Label(f, title, "big", C.gold)
    t:SetPoint("TOPLEFT", 12, -10)
    f.title = t
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    f.close = close
    f:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, name) end
    return f
end

function W.Button(parent, text, width, height, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width or 100, height or 22)
    W.Skin(b, C.button)
    local fs = W.Label(b, text, nil, C.text, "CENTER")
    fs:SetPoint("LEFT", 4, 0)
    fs:SetPoint("RIGHT", -4, 0)
    b.label = fs
    b:SetFontString(fs)
    b:SetScript("OnEnter", function(self)
        if self:IsEnabled() then self:SetBackdropColor(unpack(C.buttonHover)) end
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        self:SetBackdropColor(unpack(C.button))
        GameTooltip:Hide()
    end)
    b:SetScript("OnDisable", function(self) self.label:SetTextColor(unpack(C.dim)) end)
    b:SetScript("OnEnable", function(self) self.label:SetTextColor(unpack(C.text)) end)
    if onClick then b:SetScript("OnClick", function(self, button) ns.safe(onClick, self, button) end) end
    return b
end

-- A button whose OnClick handler runs the protected action directly (no pcall around it, so nothing
-- of ours runs before the action, and the game sees the click).
function W.ActionButton(parent, text, width, height, onClick)
    local b = W.Button(parent, text, width, height)
    b:SetScript("OnClick", onClick)
    return b
end

function W.Check(parent, text, get, set, tip)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(22, 22)
    local fs = W.Label(c, text)
    fs:SetPoint("LEFT", c, "RIGHT", 2, 0)
    c.label = fs
    c.tip = tip
    c:SetScript("OnShow", function(self) self:SetChecked(get() and true or false) end)
    c:SetScript("OnClick", function(self) ns.safe(set, self:GetChecked() and true or false) end)
    c:SetScript("OnEnter", function(self)
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    c:SetChecked(get() and true or false)
    return c
end

function W.Edit(parent, width, onEnter)
    local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    e:SetSize(width or 120, 22)
    W.Skin(e, { 0, 0, 0, 0.6 })
    e:SetFontObject("ChatFontNormal")
    e:SetTextInsets(6, 6, 0, 0)
    e:SetAutoFocus(false)
    e:SetScript("OnEscapePressed", e.ClearFocus)
    e:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if onEnter then ns.safe(onEnter, self, self:GetText()) end
    end)
    return e
end

-- A labelled setting edit box for money values (settings[key] in copper).
function W.MoneySetting(parent, label, key, tip)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(320, 24)
    local fs = W.Label(holder, label)
    fs:SetPoint("LEFT")
    local e = W.Edit(holder, 110, function(self, text)
        local v = ns.parseMoney(text)
        if v then ns.db.settings[key] = v end
        self:SetText(ns.money(ns.db.settings[key], true))
    end)
    e:SetPoint("LEFT", 190, 0)
    e:SetScript("OnShow", function(self) self:SetText(ns.money(ns.db.settings[key], true)) end)
    e:SetText(ns.money(ns.db.settings[key], true))
    holder.edit = e
    if tip then
        e:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        e:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return holder
end

-- A labelled number setting; scale = 100 shows fractions as percentages.
function W.NumberSetting(parent, label, key, scale, tip)
    scale = scale or 1
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(320, 24)
    local fs = W.Label(holder, label)
    fs:SetPoint("LEFT")
    local e = W.Edit(holder, 70, function(self, text)
        local v = tonumber((text:gsub("%%", "")))
        if v then ns.db.settings[key] = v / scale end
        self:SetText(tostring(math.floor(ns.db.settings[key] * scale * 100 + 0.5) / 100))
    end)
    e:SetPoint("LEFT", 190, 0)
    local function fill(self) self:SetText(tostring(math.floor(ns.db.settings[key] * scale * 100 + 0.5) / 100)) end
    e:SetScript("OnShow", fill)
    fill(e)
    holder.edit = e
    if tip then holder.tip = tip end
    return holder
end

-- A button that cycles through options: options = { { value, label }, ... }
function W.Cycle(parent, width, options, get, set)
    local b = W.Button(parent, "", width, 22)
    local function label()
        local v = get()
        for _, o in ipairs(options) do if o[1] == v then return o[2] end end
        return options[1][2]
    end
    b:SetText(label())
    b:SetScript("OnClick", function(self)
        local v, idx = get(), 1
        for i, o in ipairs(options) do if o[1] == v then idx = i end end
        local nextOpt = options[idx % #options + 1]
        ns.safe(set, nextOpt[1])
        self:SetText(label())
    end)
    b.Refresh = function(self) self:SetText(label()) end
    return b
end

---------------------------------------------------------------------------------------------------
-- Table: columns = { { title, width, text = fn(row) -> string, align, sort = fn(row) -> value } }
---------------------------------------------------------------------------------------------------
function W.Table(parent, width, height, columns, rowHeight)
    rowHeight = rowHeight or 18
    local t = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    t:SetSize(width, height)
    W.Skin(t, { 0, 0, 0, 0.35 })
    t.columns, t.data, t.offset, t.rows = columns, {}, 0, {}
    local header = CreateFrame("Frame", nil, t)
    header:SetPoint("TOPLEFT", 4, -2)
    header:SetSize(width - 8, rowHeight)
    local x = 0
    for i, col in ipairs(columns) do
        local h = CreateFrame("Button", nil, header)
        h:SetPoint("LEFT", x, 0)
        h:SetSize(col.width, rowHeight)
        local fs = W.Label(h, col.title, "small", C.gold, col.align or "LEFT")
        fs:SetAllPoints()
        h:SetScript("OnClick", function()
            if not col.sort then return end
            if t.sortCol == i then t.sortDesc = not t.sortDesc else t.sortCol, t.sortDesc = i, true end
            t:Sort()
            t:Refresh()
        end)
        x = x + col.width
    end
    local visible = math.floor((height - rowHeight - 6) / rowHeight)
    t.visible = visible
    for r = 1, visible do
        local row = CreateFrame("Button", nil, t)
        row:SetPoint("TOPLEFT", 4, -2 - r * rowHeight)
        row:SetSize(width - 8, rowHeight)
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(unpack(r % 2 == 0 and C.row or { 0, 0, 0, 0 }))
        row.bg = bg
        local sel = row:CreateTexture(nil, "ARTWORK")
        sel:SetAllPoints()
        sel:SetColorTexture(unpack(C.select))
        sel:Hide()
        row.sel = sel
        row:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
        row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
        row.cells = {}
        local cx = 0
        for i, col in ipairs(columns) do
            local fs = W.Label(row, "", "small", C.text, col.align or "LEFT")
            fs:SetPoint("LEFT", cx + 2, 0)
            fs:SetWidth(col.width - 4)
            fs:SetWordWrap(false)
            row.cells[i] = fs
            cx = cx + col.width
        end
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, button)
            if self.data and t.onClick then ns.safe(t.onClick, self.data, button) end
        end)
        row:SetScript("OnEnter", function(self)
            if self.data and t.onEnter then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                ns.safe(t.onEnter, self.data, GameTooltip)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        t.rows[r] = row
    end
    t:EnableMouseWheel(true)
    t:SetScript("OnMouseWheel", function(self, delta)
        local maxOffset = math.max(0, #self.data - self.visible)
        self.offset = math.max(0, math.min(maxOffset, self.offset - delta * 3))
        self:Refresh()
    end)
    local empty = W.Label(t, "", nil, C.dim, "CENTER")
    empty:SetPoint("CENTER")
    t.emptyLabel = empty

    function t:Sort()
        local col = self.columns[self.sortCol or 0]
        if not col or not col.sort then return end
        local desc = self.sortDesc
        table.sort(self.data, function(a, b)
            local va, vb = col.sort(a), col.sort(b)
            if va == vb then return false end
            if va == nil then return false end
            if vb == nil then return true end
            if desc then return va > vb end
            return va < vb
        end)
    end

    function t:SetData(data, emptyText)
        self.data = data or {}
        self.emptyText = emptyText
        self:Sort()
        local maxOffset = math.max(0, #self.data - self.visible)
        if self.offset > maxOffset then self.offset = maxOffset end
        self:Refresh()
    end

    function t:Refresh()
        for r, row in ipairs(self.rows) do
            local d = self.data[r + self.offset]
            row.data = d
            if d then
                for i, col in ipairs(self.columns) do
                    local ok, text = pcall(col.text, d)
                    row.cells[i]:SetText(ok and text or "?")
                end
                row.sel:SetShown(self.selected ~= nil and self.selected == d)
                row:Show()
            else
                row:Hide()
            end
        end
        self.emptyLabel:SetText(#self.data == 0 and (self.emptyText or "") or "")
    end

    return t
end

-- A window with a scrolling, selectable text box (Ctrl+C to copy).
function W.CopyBox(title, text)
    local f = W.copy
    if not f then
        f = W.Window("GoldMasterCopy", title, 620, 440)
        local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 12, -36)
        scroll:SetPoint("BOTTOMRIGHT", -32, 12)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetFontObject("ChatFontNormal")
        edit:SetWidth(560)
        edit:SetAutoFocus(false)
        edit:SetScript("OnEscapePressed", function() f:Hide() end)
        scroll:SetScrollChild(edit)
        f.edit = edit
        W.copy = f
    end
    f.title:SetText(title)
    f.edit:SetText(text)
    f:Show()
    f.edit:SetFocus()
    f.edit:HighlightText()
end

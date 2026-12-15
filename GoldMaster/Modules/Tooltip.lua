-- Item tooltips: auction price and market value (with trend and age), vendor price, disenchant value,
-- crafting cost. Hold Shift to see the price of the whole stack you're pointing at.
local _, ns = ...
local Tooltip = {}
ns.Tooltip = Tooltip

local GREY = "|cff9d9d9d"

local function trendText(trend)
    if not trend or math.abs(trend) < 0.05 then return "" end
    if trend > 0 then return string.format(" |cff20ff20+%d%%|r", math.floor(trend * 100 + 0.5)) end
    return string.format(" |cffff4040%d%%|r", math.floor(trend * 100 + 0.5))
end

-- Lines for an item: { { left, right }, ... }
function Tooltip.Lines(itemID, count)
    local lines = {}
    count = (count and count > 1 and ns.db.settings.tooltipShiftStack and IsShiftKeyDown()) and count or 1
    local mult = count > 1 and (" x" .. count) or ""
    local p = ns.Prices.Get(itemID)
    if p then
        if p.qty and p.qty > 0 then
            lines[#lines + 1] = { "AH cheapest" .. mult, ns.money(p.min * count) .. GREY .. " (" .. p.qty .. " up)|r" }
        else
            lines[#lines + 1] = { "AH cheapest", GREY .. "none on sale|r" }
        end
        lines[#lines + 1] = { "Market value" .. mult, ns.money(p.market * count) .. trendText(p.trend) }
        lines[#lines + 1] = { GREY .. "Seen " .. ns.ago(p.t) .. ", " .. p.days .. " days of history|r", "" }
    end
    local vendor = ns.Items.VendorSell(itemID)
    if vendor and vendor > 0 then
        lines[#lines + 1] = { "Vendor" .. mult, ns.money(vendor * count) }
    end
    local de = ns.Prices.DisenchantValue(itemID)
    if de then lines[#lines + 1] = { "Disenchant (avg)" .. mult, ns.money(de * count) } end
    local buy = ns.Items.VendorBuy(itemID)
    if buy and p and p.market and buy < p.market then
        lines[#lines + 1] = { "|cff20ff20Cheaper at a vendor|r", ns.money(buy) }
    end
    local outlook = ns.Outlook.Peek(itemID)
    if outlook then
        local why = {}
        for _, r in ipairs(outlook.reasons) do why[#why + 1] = r.kind end
        lines[#lines + 1] = { "|cff20ff20Might rise|r", GREY .. table.concat(why, ", ") .. " (Price outlook tab)|r" }
    end
    if ns.db.settings.tooltipOwned and ns.Inventory then
        local bags, bank, alts = ns.Inventory.Count(itemID)
        if bags + bank + alts > 0 then
            lines[#lines + 1] = { "You own", tostring(bags + bank + alts) .. GREY .. string.format(" (bags %d, bank %d, alts %d)|r", bags, bank, alts) }
        end
    end
    for _, r in ipairs(ns.Crafting.ForOutput(itemID)) do
        if r.cost and #r.missing == 0 then
            local per = r.cost / math.max(1, r.qty or 1)
            lines[#lines + 1] = { "Craft cost (" .. (r.prof or "?") .. ")", ns.money(per) }
            break
        end
    end
    return lines
end

local function add(tooltip, data)
    if not ns.loaded or not ns.db.settings.tooltip then return end
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    local itemID = data and data.id
    if issecretvalue and issecretvalue(itemID) then return end
    if type(itemID) ~= "number" then return end
    local count
    local owner = tooltip.GetOwner and tooltip:GetOwner()
    if type(owner) == "table" and type(owner.count) == "number" then count = owner.count end
    local lines = Tooltip.Lines(itemID, count)
    if #lines == 0 then return end
    if ns.Report then ns.Report.seen.tooltip = true end
    tooltip:AddLine(" ")
    for _, l in ipairs(lines) do
        tooltip:AddDoubleLine("|cffffd700" .. l[1] .. "|r", l[2], 1, 1, 1, 1, 1, 1)
    end
end

ns.listen("DB_READY", function()
    if TooltipDataProcessor and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            ns.safe(add, tooltip, data)
        end)
        Tooltip.hooked = "TooltipDataProcessor"
    end
end)

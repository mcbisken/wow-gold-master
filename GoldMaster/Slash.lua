-- Slash commands and key binding entry points.
local _, ns = ...

local HELP = {
    "/gold - open the window",
    "/gold scan - scan the auction house",
    "/gold deals | snipe | sell | craft | outlook | farm | ledger | prices | settings - open a tab",
    "/gold farm start|stop - farm session",
    "/gold price <item> - price check (and /gold prices <item> opens it in the Prices tab)",
    "/gold goal <gold> - set a gold goal for all characters (0 = none)",
    "/gold collect - collect gold from the open mailbox",
    "/gold report - diagnostics to copy after testing",
}

local TABS = { deals = "deals", snipe = "sniper", sniper = "sniper", sell = "selling", post = "selling",
    cancel = "selling", craft = "crafting", crafting = "crafting", ledger = "ledger", settings = "settings",
    dashboard = "dashboard", outlook = "outlook", invest = "outlook", prices = "prices", lookup = "prices" }

function ns.PriceCheck(id)
    ns.print("%s:", ns.Items.Link(id))
    local lines = ns.Tooltip.Lines(id)
    if #lines == 0 then print("   no price data yet") end
    for _, l in ipairs(lines) do print("   " .. l[1] .. ": " .. l[2]) end
end

local function priceCheck(text)
    local id = ns.UI.ResolveItem(text)
    if not id then ns.print("Unknown item: %s", text) return end
    ns.PriceCheck(id)
end

SLASH_GOLDMASTER1 = "/gold"
SLASH_GOLDMASTER2 = "/goldmaster"
SlashCmdList.GOLDMASTER = function(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "" then
        ns.UI.Toggle()
    elseif cmd == "scan" then
        ns.Scanner.Start()
    elseif cmd == "farm" then
        if rest == "start" then ns.Farm.Start()
        elseif rest == "stop" then ns.Farm.Stop()
        else ns.UI.Show("farming") end
    elseif cmd == "price" or cmd == "pc" then
        priceCheck(rest)
    elseif cmd == "prices" and rest ~= "" then
        local id = ns.UI.ResolveItem(rest)
        if id then ns.UI.ShowPrice(id) else ns.print("Unknown item: %s", rest) end
    elseif cmd == "goal" then
        local g = tonumber((rest:gsub("[gG,%s]", "")))
        if not g or g < 0 then
            ns.print("Usage: /gold goal 10000 (gold, 0 = no goal). Now: %s.", ns.money(ns.db.settings.goldGoal))
        else
            ns.db.settings.goldGoal = math.floor(g * 10000)
            ns.emit("SETTING", "goldGoal", ns.db.settings.goldGoal)
            ns.print(g > 0 and "Gold goal set to %s." or "Gold goal cleared.", ns.money(ns.db.settings.goldGoal))
        end
    elseif cmd == "collect" then
        ns.Mail.Collect(true)
    elseif cmd == "report" then
        ns.W.CopyBox("GoldMaster report", ns.Report.Text())
    elseif TABS[cmd] then
        ns.UI.Show(TABS[cmd])
    else
        for _, line in ipairs(HELP) do ns.print(line) end
    end
end

-- Key bindings (Bindings.xml). A key press counts as a hardware event, like a click.
BINDING_HEADER_GOLDMASTER = "GoldMaster"
BINDING_NAME_GOLDMASTER_BUY = "Buy (deal, snipe or shopping)"
BINDING_NAME_GOLDMASTER_POST = "Post next item"
BINDING_NAME_GOLDMASTER_CANCEL = "Cancel next undercut auction"
BINDING_NAME_GOLDMASTER_SCAN = "Scan the auction house"
BINDING_NAME_GOLDMASTER_SNIPE = "Start/stop sniping"
BINDING_NAME_GOLDMASTER_TOGGLE = "Open/close GoldMaster"

function GoldMaster_Binding(action)
    if action == "BUY" then ns.Buy.Click()
    elseif action == "POST" then ns.Post.Click()
    elseif action == "CANCEL" then ns.Cancel.Click()
    elseif action == "SCAN" then ns.Scanner.Start()
    elseif action == "SNIPE" then ns.Sniper.Toggle()
    elseif action == "TOGGLE" then ns.UI.Toggle()
    end
end

-- Farm guide data, gold-per-hour estimates, sessions credited to a farm, item names, the overlay.
local M = MOCK

M.item(990001, { name = "Fel Hide", quality = 1, sell = 500, commodity = true })
M.item(990002, { name = "Scorpok Pincer", quality = 1, sell = 50, commodity = true })

local function farm(key)
    for _, f in ipairs(GM.FARMS) do if f.key == key then return f end end
end

TEST("farm guide data: every figure has a known source, sane ranges and named items", function()
    local keys, n = {}, 0
    local kinds = { mobs = true, gathering = true, dungeon = true, weekly = true }
    for _, f in ipairs(GM.FARMS) do
        n = n + 1
        CHECK(not keys[f.key], "unique key " .. f.key)
        keys[f.key] = true
        CHECK(kinds[f.kind], f.key .. " kind")
        CHECK(f.name and f.zone and f.level, f.key .. " has name, zone, level")
        local list = f.gph or f.weekly
        CHECK(list and #list > 0, f.key .. " has figures")
        for _, g in ipairs(list or {}) do
            CHECK(GM.FARM_SOURCES[g[3]], f.key .. " source " .. tostring(g[3]))
            CHECK(type(g[1]) == "number" and type(g[2]) == "number" and g[1] <= g[2], f.key .. " range")
            CHECK(g[4] == "timed" or g[4] == "reported" or g[4] == "model" or g[4] == "claim", f.key .. " basis")
        end
        for _, ref in ipairs(f.items or {}) do
            CHECK(type(ref) == "table" and type(ref[2]) == "string", f.key .. " item has a name")
        end
        if f.model then
            CHECK(f.model.rate > 0 and #f.model.drops > 0, f.key .. " model")
            for _, d in ipairs(f.model.drops) do CHECK(d[2] > 0 and d[2] <= 1, f.key .. " drop chance") end
        end
    end
    CHECK(n >= 40, "at least 40 farms, got " .. n)
    CHECK(not keys.blackmawdevotees, "hotfixed-dead farm left out")
end)

TEST("estimate at your prices: rate x chance x worth", function()
    HISTORY(13463, 5000, 5)
    local est, lines = GM.Farm.Estimate(farm("dreamfoil"))
    EQ(est, 75 * 4750, "75 Dreamfoil an hour at 47s 50c after the cut")
    EQ(#lines, 1, "one line")
    local none = GM.Farm.Estimate(farm("toxichorrors"))
    EQ(none, nil, "no price, no estimate")
    local r = GM.Farm.GuideRange(farm("zulmashar"))
    EQ(r.lo, 50 * 10000, "lowest quoted")
    EQ(r.hi, 95 * 10000, "highest quoted")
    CHECK(r.timed, "a timed source exists")
end)

TEST("Forever-only items resolve by name after a scan has seen them", function()
    HISTORY(990001, 100000, 5)
    EQ(GM.Names.Resolve({ nil, "Fel Hide" }), nil, "unknown before indexing")
    GM.Names.IndexAll()
    M.advance(1)
    EQ(GM.Names.Resolve({ nil, "Fel Hide" }), 990001, "found by name")
    local est = GM.Farm.Estimate(farm("hyjalstags"))
    EQ(est, math.floor(180 * 0.024 * 95000), "Fel Hide valued in the stag model")
end)

TEST("a classic ID that is another item here is looked up by name and reported", function()
    local old = M.items[8393]
    M.item(8393, { name = "Something Else", quality = 1, sell = 1, commodity = true })
    HISTORY(990002, 3000, 5)
    GM.Names.IndexAll()
    M.advance(1)
    EQ(GM.Names.Resolve({ 8393, "Scorpok Pincer" }), 990002, "the item called Scorpok Pincer")
    CHECK(GM.Names.mismatch[8393], "mismatch noted")
    CHECK(GM.Report.Text():find("8393 is \"Something Else\""), "and reported")
    M.items[8393] = old
    GM.Names.mismatch[8393] = nil
end)

TEST("sessions are credited to the farm you picked, others fall back to the zone", function()
    wipe(GM.realm.farm.sessions)
    HISTORY(14047, 1000, 5)
    M.zone = "Eastern Plaguelands"
    GM.Farm.Start("zulmashar")
    M.give(14047, 30)
    M.advance(1800)
    GM.Farm.Stop()
    local z = GM.Farm.Measured(farm("zulmashar"))
    CHECK(z and z.sessions == 1 and not z.byZone, "credited to Zul'Mashar")
    EQ(GM.Farm.Measured(farm("fungalvale")), nil, "not to the other farm in the zone")
    GM.Farm.Start()   -- several farms in this zone: none guessed
    EQ(GM.Farm.session.farm, nil, "no guess")
    M.give(14047, 10)
    M.advance(900)
    GM.Farm.Stop()
    local fv = GM.Farm.Measured(farm("fungalvale"))
    CHECK(fv and fv.byZone, "a zone-only session shows for the zone's farms, marked")
    M.zone = "Un'Goro Crater"
    GM.Farm.Start()
    EQ(GM.Farm.session.farm, "devilsaur", "the zone's only farm is guessed")
    GM.Farm.Stop()
    M.zone = "Felwood"
    local guide = GM.Farm.Guide()
    EQ(guide[1].farm.key, "zulmashar", "measured farms rank first")
    for _, e in ipairs(GM.Farm.Guide("dungeon")) do CHECK(e.farm.kind == "dungeon", "dungeon filter") end
    for _, e in ipairs(GM.Farm.Guide("levelling")) do
        CHECK(tonumber(e.farm.level:match("%d+")) < 50, "levelling filter: " .. e.farm.key)
    end
    local all = GM.Farm.Guide()
    EQ(all[#all].farm.kind, "weekly", "weekly farms last")
end)

TEST("the gold-per-hour overlay follows the session", function()
    GM.db.settings.farmHud = true
    HISTORY(14047, 1000, 5)
    GM.Farm.Start("zulmashar")
    M.give(14047, 10)
    M.advance(600)
    local hud = GM.FarmHUD.frame
    CHECK(hud and hud:IsShown(), "shown")
    CHECK(hud.line3:GetText():find("per hour"), "gold per hour")
    CHECK(hud.line3:GetText():find("guides 50%-95g"), "against the guides")
    GM.db.settings.farmHud = false
    GM.FarmHUD.Update()
    CHECK(not hud:IsShown(), "setting off hides it")
    GM.db.settings.farmHud = true
    GM.Farm.Stop()
    CHECK(not hud:IsShown(), "hidden after the session")
end)

TEST("farming tab: select a farm, start, tooltip", function()
    GM.UI.Show("farming")
    local f = GM.UI.tabs.farming.frame
    local row
    for _, e in ipairs(f.guide.data) do if e.farm.key == "dreamfoil" then row = e end end
    CHECK(row, "dreamfoil listed")
    f.guide.onClick(row, "LeftButton")
    M.advance(0.3)
    CHECK(f.toggle:GetText():find("Dreamfoil"), "start button names the farm")
    GameTooltip.lines = {}
    GM.UI.FarmTooltip(GameTooltip, row)
    local text = table.concat(GameTooltip.lines, "\n")
    CHECK(text:find("wowbis.app"), "source in the tooltip")
    CHECK(text:find("modelled"), "basis in the tooltip")
    M.click(f.toggle)
    EQ(GM.Farm.session and GM.Farm.session.farm, "dreamfoil", "session for the selected farm")
    GM.Farm.Stop()
    f.guide.onClick(row, "LeftButton")   -- deselect
    GM.UI.Toggle()
end)

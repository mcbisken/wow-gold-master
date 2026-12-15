-- Farm guide data, gold-per-hour estimates, sessions credited to a farm, item names, the overlay.
local M = MOCK

M.item(990001, { name = "Fel Hide", quality = 1, sell = 500, commodity = true })
M.item(990002, { name = "Scorpok Pincer", quality = 1, sell = 50, commodity = true })

local function farm(key)
    for _, f in ipairs(GM.FARMS) do if f.key == key then return f end end
end

TEST("farm guide data: every figure has a known source, sane ranges and named items", function()
    local keys, n = {}, 0
    local kinds = { mobs = true, skinning = true, gathering = true, dungeon = true, weekly = true }
    local profs = { Herbalism = true, Mining = true, Fishing = true, ["Herb/Mining"] = true }
    for _, f in ipairs(GM.FARMS) do
        n = n + 1
        CHECK(not keys[f.key], "unique key " .. f.key)
        keys[f.key] = true
        CHECK(kinds[f.kind], f.key .. " kind")
        CHECK((f.kind == "gathering") == (f.prof ~= nil), f.key .. ": gathering farms say which profession")
        if f.prof then CHECK(profs[f.prof], f.key .. " profession " .. tostring(f.prof)) end
        for _, k in ipairs(f.also or {}) do CHECK(kinds[k] and k ~= f.kind, f.key .. " also " .. tostring(k)) end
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

TEST("farm guide tabs: every farm has a tab, no tab is empty, the filters hold", function()
    local counts = GM.Farm.Counts()
    EQ(counts.all, #GM.FARMS, "All has every farm")
    for _, c in ipairs(GM.Farm.CATEGORIES) do
        CHECK((counts[c.key] or 0) > 0, "tab " .. c.key .. " has farms")
        EQ(#GM.Farm.Guide(c.key), counts[c.key], "guide matches the count for " .. c.key)
    end
    for _, f in ipairs(GM.FARMS) do
        local tabs = 0
        for _, c in ipairs(GM.Farm.CATEGORIES) do
            if c.key ~= "all" and GM.Farm.InCategory(f, c.key) then tabs = tabs + 1 end
        end
        CHECK(tabs >= 1, f.key .. " is in a tab besides All")
    end
    local function keys(cat)
        local out = {}
        for _, e in ipairs(GM.Farm.Guide(cat)) do out[e.farm.key] = true end
        return out
    end
    local skin, mobs, gather, lvl = keys("skinning"), keys("mobs"), keys("gathering"), keys("levelling")
    for _, k in ipairs({ "hyjalstags", "blackdragonkin", "devilsaur", "frostsabers", "tanaristurtles" }) do
        CHECK(skin[k], "skinning has " .. k)
    end
    CHECK(mobs.tanaristurtles, "the turtles are mob kills too")
    CHECK(not mobs.devilsaur and not gather.devilsaur, "devilsaurs only under skinning")
    for _, k in ipairs({ "dreamfoil", "eplthorium", "hyjalfishing", "highloops" }) do CHECK(gather[k], "gathering has " .. k) end
    CHECK(not skin.dreamfoil, "no herbs under skinning")
    CHECK(not lvl.cooldownalts, "cooldowns aren't a levelling farm")
    CHECK(lvl.owlbeasts, "owlbeasts are a levelling farm")
    EQ(GM.Farm.KindLabel(farm("dreamfoil")), "Herbalism", "gathering shows its profession")
    EQ(GM.Farm.KindLabel(farm("devilsaur")), "Skinning", "skinning label")
end)

TEST("farming tab: the tabs filter the guide and are remembered", function()
    GM.UI.Show("farming")
    local f = GM.UI.tabs.farming.frame
    M.click(f.tabs.buttons.skinning)
    M.advance(0.3)
    EQ(GM.db.settings.farmTab, "skinning", "remembered")
    CHECK(#f.guide.data > 0, "skinning farms listed")
    for _, e in ipairs(f.guide.data) do CHECK(GM.Farm.InCategory(e.farm, "skinning"), "only skinning: " .. e.farm.key) end
    CHECK(f.tabs.buttons.skinning.label:GetText():find("Skinning"), "tab label")
    M.click(f.tabs.buttons.dungeon)
    M.advance(0.3)
    for _, e in ipairs(f.guide.data) do EQ(e.farm.kind, "dungeon", "only dungeons") end
    GM.UI.Toggle()
    GM.UI.Show("farming")
    EQ(f.tabs.selected, "dungeon", "still on dungeons when opened again")
    M.click(f.tabs.buttons.all)
    M.advance(0.3)
    EQ(#f.guide.data, #GM.FARMS, "all farms")
    GM.UI.Toggle()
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

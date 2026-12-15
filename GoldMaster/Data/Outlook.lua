-- Data for the price outlook ("what might get more expensive, and why"). The outlook's main reasons come
-- from your own scans and recipes (Modules/Outlook.lua); this file adds what a scan can't see:
--   recipes      raid-consumable recipes as Wowhead's Forever database lists them (Dec 2026), so craft
--                demand works before you've learned them. Forever changed several from classic (flasks
--                take 20 + 6 herbs, Major Mana 2 + 1). Vials are left out (cheap vendor items). A recipe
--                you've learned (opened in your profession window) replaces the listed one.
--   raid         consumables raiders use up every week (the raids opened 9 Dec 2026)
--   events       world events with item demand, and their dates as a fallback when the in-game
--                calendar hasn't answered
--   forecasts    a price tracker's published outlook: one realm, dated, and it expires
--   caps         items a vendor reportedly sells at a fixed price, which caps what they sell for
-- Items are { itemID, "Name" } (IDs and names checked on Wowhead's Forever database, Dec 2026, and again
-- in game) or { nil, "Name" } when the Forever ID isn't known.
local _, ns = ...

local I = {
    lotus = { 13468, "Black Lotus" }, gromsblood = { 8846, "Gromsblood" }, dreamfoil = { 13463, "Dreamfoil" },
    silversage = { 13465, "Mountain Silversage" }, plaguebloom = { 13466, "Plaguebloom" }, icecap = { 13467, "Icecap" },
    sansam = { 13464, "Golden Sansam" }, sungrass = { 8838, "Sungrass" }, blindweed = { 8839, "Blindweed" },
    ghostmush = { 8845, "Ghost Mushroom" }, stranglekelp = { 3820, "Stranglekelp" },
    stonescale = { 13423, "Stonescale Oil" }, blackmouth = { 6370, "Blackmouth Oil" },
    elemfire = { 7068, "Elemental Fire" }, living = { 12803, "Living Essence" }, eundeath = { 12808, "Essence of Undeath" },
    eearth = { 7076, "Essence of Earth" }, elemearth = { 7067, "Elemental Earth" },
    thoriumore = { 10620, "Thorium Ore" }, thoriumbar = { 12359, "Thorium Bar" }, arcane = { 12363, "Arcane Crystal" },
    arcanite = { 12360, "Arcanite Bar" }, ironore = { 2772, "Iron Ore" }, mithril = { 3858, "Mithril Ore" },
    runecloth = { 14047, "Runecloth" }, mooncloth = { 14342, "Mooncloth" }, silk = { 4306, "Silk Cloth" },
    linen = { 2589, "Linen Cloth" },
    devilsaur = { 15417, "Devilsaur Leather" }, blackscale = { 15416, "Black Dragonscale" },
    thick = { 4304, "Thick Leather" }, rugged = { 8170, "Rugged Leather" },
    peacebloom = { 2447, "Peacebloom" }, silverleaf = { 765, "Silverleaf" },
    brilliant = { 14344, "Large Brilliant Shard" }, illusion = { 16204, "Illusion Dust" },
    titans = { 13510, "Flask of the Titans" }, wisdom = { 13511, "Flask of Distilled Wisdom" },
    supreme = { 13512, "Flask of Supreme Power" }, chromatic = { 13513, "Flask of Chromatic Resistance" },
    mongoose = { 13452, "Elixir of the Mongoose" }, giants = { 9206, "Elixir of Greater Strength" },
    gae = { 13454, "Greater Arcane Elixir" }, majormana = { 13444, "Major Mana Potion" },
    majorheal = { 13446, "Major Healing Potion" }, gfpp = { 13457, "Greater Fire Protection Potion" },
    gnpp = { 13458, "Greater Nature Protection Potion" }, freeaction = { 5634, "Free Action Potion" },
    stoneshield = { 13455, "Greater Stoneshield Potion" }, superiordef = { 13445, "Elixir of Greater Defense" },
    mightyrage = { 13442, "Mighty Rage Potion" }, lip = { 3387, "Limited Invulnerability Potion" },
    shadowpower = { 9264, "Elixir of Shadow Power" },
    pincer = { 8393, "Scorpok Pincer" }, boarlung = { 8392, "Blasted Boar Lung" }, basilisk = { 8394, "Basilisk Brain" },
    gizzard = { 8396, "Vulture Gizzard" }, jowl = { 8391, "Snickerfang Jowl" },
    smallegg = { 6889, "Small Egg" }, plume = { 5117, "Vibrant Plume" },
    furrypaw = { nil, "Small Furry Paw" }, bearpelt = { nil, "Torn Bear Pelt" }, bushytail = { nil, "Soft Bushy Tail" },
    bateye = { nil, "Evil Bat Eye" }, scorpidblood = { nil, "Glowing Scorpid Blood" },
}

ns.OUTLOOK = {}

-- { output, quantity made, { { reagent, count }, ... }, recipe spell ID }
-- From the recipe spell pages on wowhead.com/forever (Dec 2026); Major Healing Potion has no Forever page
-- and is the classic recipe.
ns.OUTLOOK.recipes = {
    { I.titans, 1, { { I.gromsblood, 20 }, { I.stonescale, 6 }, { I.lotus, 1 } }, 17635 },
    { I.wisdom, 1, { { I.dreamfoil, 20 }, { I.icecap, 6 }, { I.lotus, 1 } }, 17636 },
    { I.supreme, 1, { { I.dreamfoil, 20 }, { I.silversage, 6 }, { I.lotus, 1 } }, 17637 },
    { I.chromatic, 1, { { I.icecap, 20 }, { I.silversage, 6 }, { I.lotus, 1 } }, 17638 },
    { I.mongoose, 1, { { I.silversage, 2 }, { I.plaguebloom, 2 } }, 17571 },
    { I.giants, 1, { { I.sungrass, 1 }, { I.gromsblood, 1 } }, 11472 },
    { I.gae, 1, { { I.dreamfoil, 2 }, { I.silversage, 1 } }, 17573 },
    { I.majormana, 1, { { I.dreamfoil, 2 }, { I.icecap, 1 } }, 17580 },
    { I.majorheal, 1, { { I.sansam, 2 }, { I.silversage, 1 } }, 17556 },
    { I.gfpp, 1, { { I.elemfire, 1 }, { I.dreamfoil, 1 } }, 17574 },
    { I.gnpp, 1, { { I.elemearth, 1 }, { I.dreamfoil, 1 } }, 17576 },
    { I.freeaction, 1, { { I.blackmouth, 2 }, { I.stranglekelp, 1 } }, 6624 },
    { I.stoneshield, 1, { { I.stonescale, 3 }, { I.thoriumore, 1 } }, 17570 },
    { I.superiordef, 1, { { I.stonescale, 2 }, { I.sungrass, 1 } }, 17554 },
    { I.mightyrage, 1, { { I.gromsblood, 2 } }, 17552 },
    { I.lip, 1, { { I.blindweed, 2 }, { I.ghostmush, 1 } }, 3175 },
    { I.shadowpower, 1, { { I.ghostmush, 2 } }, 11476 },
    { I.arcanite, 1, { { I.thoriumbar, 1 }, { I.arcane, 1 } }, 17187 },
    { I.thoriumbar, 1, { { I.thoriumore, 1 } }, 16153 },
}

-- Used up by raiders every week.
ns.OUTLOOK.raid = {
    I.titans, I.wisdom, I.supreme, I.chromatic, I.mongoose, I.giants, I.gae, I.majormana, I.majorheal, I.gfpp,
    I.gnpp, I.freeaction, I.stoneshield, I.superiordef, I.mightyrage, I.lip, I.shadowpower,
    -- Blasted Lands buff turn-ins (classic quests: R.O.I.D.S., Ground Scorpok Assay, Lung Juice Cocktail,
    -- Cerebral Cortex Compound, Gizzard Gum)
    I.pincer, I.boarlung, I.basilisk, I.gizzard, I.jowl,
}
ns.OUTLOOK.raidSince = "2026-12-09"

-- match: text in the calendar's holiday title. dates: fallback start dates (and length in days), from
-- the game's holiday table in build 1.60.1.70938 as published by talentsforever.com (checked Dec 2026).
-- The items are classic: check they still apply on Forever before stocking up.
ns.OUTLOOK.events = {
    {
        key = "dmf", name = "Darkmoon Faire", match = "Darkmoon",
        why = "Darkmoon Faire ticket turn-ins (classic): people buy these the week before and during the Faire.",
        days = 7,
        dates = { "2027-01-04", "2027-02-08", "2027-03-08", "2027-04-05", "2027-05-03", "2027-06-07", "2027-07-05",
                  "2027-08-09", "2027-09-06", "2027-10-04", "2027-11-08", "2027-12-06" },
        items = { I.plume, I.furrypaw, I.bearpelt, I.bushytail, I.bateye, I.scorpidblood, I.rugged, I.thoriumbar },
    },
    {
        key = "winterveil", name = "Feast of Winter Veil", match = "Winter Veil",
        why = "Gingerbread Cookies for the Winter Veil cooking quest need a Small Egg (classic).",
        days = 19,
        dates = { "2026-12-15", "2027-12-15" },
        items = { I.smallegg },
    },
}

-- warcraftmaps.com price outlook, EU PvP Horde realm, 14 Dec 2026, for the following four weeks.
-- Its method: Classic's price path from the same day after launch, the gap to Classic prices and its
-- own trend. One realm, so treat it as a hint for yours.
ns.OUTLOOK.forecasts = {
    source = "warcraftmaps.com", url = "https://warcraftmaps.com/auction-house/price-outlook",
    date = "14 Dec 2026", expires = "2027-01-11", realm = "an EU PvP Horde realm",
    items = {
        { I.lotus, 95 }, { I.devilsaur, 83 }, { I.elemfire, 75 }, { I.silversage, 57 }, { I.arcane, 45 },
        { I.supreme, 22 }, { I.freeaction, 21 }, { I.titans, 20 }, { I.mongoose, 19 }, { I.ironore, 17 },
        { I.plaguebloom, 16 }, { I.gfpp, 15 }, { I.eundeath, 14 }, { I.gromsblood, 12 }, { I.thoriumbar, 12 },
        { I.mithril, 11 },
        { I.mooncloth, -37 }, { I.blackscale, -32 }, { I.dreamfoil, -25 }, { I.peacebloom, -23 }, { I.runecloth, -21 },
        { I.silverleaf, -20 }, { I.brilliant, -16 }, { I.thick, -14 }, { I.rugged, -12 }, { I.silk, -9 },
        { I.illusion, -9 }, { I.eearth, -8 }, { I.linen, -7 }, { I.arcanite, -4 }, { I.thoriumore, -4 },
    },
}

-- Reported fixed vendor prices (per unit, copper). A price you've seen at a merchant yourself replaces these.
ns.OUTLOOK.caps = {
    { I.lotus, 500000, "lfcarry.com (Mister Graphed); conquestcapped.com mentions a Riverglades vendor" },
    { I.arcane, 500000, "lfcarry.com (Mister Graphed)" },
}

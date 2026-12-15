-- Farm guide data for WoW: Forever, collected from public gold guides in December 2026.
--
-- Gold per hour: every figure is quoted with its source, date and basis, never as fact.
--   timed     the source says it was played and timed (one hour or more)
--   reported  a named player's result with a date, as the source credits it (not necessarily timed)
--   model     drop chance x kills (or nodes) per hour x auction prices, not played
--   claim     a range the page gives without saying how it was measured
-- Several of these sites sell gold or boosts; their ranges run high and often disagree with each other.
-- Figures are in gold per hour (weekly farms: gold per week). Prices move every day; your own sessions
-- (Farming tab) and the "at your prices" estimate are the numbers to trust on your realm.
--
-- Items are { itemID, "Name" }: every ID and name here was checked on Wowhead's Forever database
-- (Dec 2026) and is checked again in game. Items without a known Forever ID are { nil, "Name" } and are
-- looked up by name among the items your scans have seen (see Modules/Names.lua).
--
-- kind: the farm's tab in the Farming tab: mobs, skinning, gathering (prof: Herbalism, Mining or Fishing),
-- dungeon or weekly; also = { kind, ... } lists it under more tabs (turtles are killed and skinned).
-- Levelling (under level 50) is worked out from the level.
--
-- model = { rate, per, drops = { { item, chance, count } } }: only where a guide gives a drop chance and
-- a kill/node rate. It covers the named drops only: coin, greys and random greens come on top.
local _, ns = ...

ns.FARM_SOURCES = {
    wb = { name = "wowbis.app", url = "https://wowbis.app/guides/wow-forever-gold-farming/", date = "14 Dec 2026",
           note = "labels every figure timed or modelled; prices checked 14 Dec" },
    vk = { name = "wowforever.vi.ki", url = "https://wowforever.vi.ki/gold-guide", date = "13 Dec 2026",
           note = "credits each figure to a named player and date" },
    gc = { name = "gamingcy.com", url = "https://gamingcy.com/blog/wow-forever-gold-per-hour", date = "9 Dec 2026",
           note = "ranges collected from published guides, geared level 60; the site sells gold" },
    cc = { name = "conquestcapped.com", url = "https://conquestcapped.com/guides/wow-forever/wow-forever-gold-farming/",
           date = "7 Dec 2026", note = "per-kill values from its 15 Nov EU scan; the site sells gold" },
    lf = { name = "lfcarry.com", url = "https://lfcarry.com/guides/wow-forever-gold-economy", date = "7 Dec 2026",
           note = "no measurement method given; the site sells gold and boosts" },
    bq = { name = "boostingqu.com", url = "https://boostingqu.com/blog/wow-forever-gold-farming-guide", date = "23 Nov 2026",
           note = "highest figures of all sources, no method or dates; the site sells boosts" },
}

local I = {
    runecloth = { 14047, "Runecloth" }, felcloth = { 14256, "Felcloth" }, mageweave = { 4338, "Mageweave Cloth" },
    silk = { 4306, "Silk Cloth" },
    thorium = { 10620, "Thorium Ore" }, arcane = { 12363, "Arcane Crystal" }, mithril = { 3858, "Mithril Ore" },
    truesilver = { 7911, "Truesilver Ore" },
    rugged = { 8170, "Rugged Leather" }, thick = { 4304, "Thick Leather" }, devilsaur = { 15417, "Devilsaur Leather" },
    blackscale = { 15416, "Black Dragonscale" }, turtlescale = { 8167, "Turtle Scale" },
    felhide = { nil, "Fel Hide" }, frostsaber = { nil, "Frostsaber Leather" },
    lotus = { 13468, "Black Lotus" }, plaguebloom = { 13466, "Plaguebloom" }, dreamfoil = { 13463, "Dreamfoil" },
    silversage = { 13465, "Mountain Silversage" }, sansam = { 13464, "Golden Sansam" }, icecap = { 13467, "Icecap" },
    gromsblood = { 8846, "Gromsblood" }, blindweed = { 8839, "Blindweed" }, sungrass = { 8838, "Sungrass" },
    firebloom = { 4625, "Firebloom" }, goldthorn = { 3821, "Goldthorn" }, fadeleaf = { 3818, "Fadeleaf" },
    efire = { 7078, "Essence of Fire" }, ewater = { 7080, "Essence of Water" }, eearth = { 7076, "Essence of Earth" },
    eair = { 7082, "Essence of Air" }, eundeath = { 12808, "Essence of Undeath" }, living = { 12803, "Living Essence" },
    elemfire = { 7068, "Elemental Fire" }, elemearth = { 7067, "Elemental Earth" }, elemwater = { 7070, "Elemental Water" },
    elemair = { 7069, "Elemental Air" }, globewater = { 7079, "Globe of Water" },
    righteous = { 12811, "Righteous Orb" }, mojo = { 12804, "Powerful Mojo" }, radiant = { 11178, "Large Radiant Shard" },
    brilliant = { 14344, "Large Brilliant Shard" }, larval = { 18512, "Larval Acid" },
    boarlung = { 8392, "Blasted Boar Lung" }, pincer = { 8393, "Scorpok Pincer" }, basilisk = { 8394, "Basilisk Brain" },
    gizzard = { 8396, "Vulture Gizzard" }, jowl = { 8391, "Snickerfang Jowl" },
    bigclam = { 7973, "Big-mouth Clam" }, turtlemeat = { 3712, "Turtle Meat" }, shell = { nil, "Speckled Shell Fragment" },
    giantegg = { 12207, "Giant Egg" }, plume = { 5117, "Vibrant Plume" }, hamsteak = { nil, "Cured Ham Steak" },
    buzzwing = { nil, "Buzzard Wing" },
    burningcharm = { nil, "Burning Charm" }, thunderingcharm = { nil, "Thundering Charm" }, coal = { nil, "Coal" },
    jagged = { nil, "Jagged Piece of Stone" }, lifeless = { nil, "Lifeless Stone" },
    firewater = { nil, "Winterfall Firewater" },
}
ns.FARM_ITEMS = I

ns.FARMS = {
    ---------------------------------------------------------------------------------------- level 60, open world
    {
        key = "zulmashar", name = "Zul'Mashar trolls", zone = "Eastern Plaguelands", where = "Zul'Mashar, north-east",
        level = "57-59", kind = "mobs", needs = nil,
        note = "Any class. Powerful Mojo fell from 1-3g (2 Dec) to well under 1g by mid-December (wowbis), so newer hours make less.",
        items = { I.runecloth, I.mojo },
        gph = {
            { 94, 94, "vk", "reported", "Frostadamus, 2 Dec, with world buffs" },
            { 50, 94, "wb", "timed", "about 50 while learning; 94 in one buffed hour (2 Dec)" },
            { 50, 95, "gc", "claim", "first try a little over 50, buffed almost 100" },
        },
        model = { rate = 120, per = "kills", src = "wb", drops = { { I.mojo, 0.055, 1 }, { I.runecloth, 0.33, 1 } } },
    },
    {
        key = "fungalvale", name = "Fungal Vale and Noxious Glade", zone = "Eastern Plaguelands", where = "Fungal Vale, Noxious Glade",
        level = "57-60", kind = "gathering", prof = "Mining", needs = "Mining (adds the most)",
        note = "Ore, herbs and Runecloth mobs; the Greater Shadow Protection recipe drops here. Black Lotus spawns.",
        items = { I.arcane, I.thorium, I.lotus, I.runecloth },
        gph = {
            { 86, 86, "vk", "reported", "28 Nov" },
            { 67, 86, "wb", "timed", "86 over two hours with Mining (28 Nov); retests 67-75; about 40 without Mining" },
        },
    },
    {
        key = "toxichorrors", name = "Toxic Horrors", zone = "Felwood", where = "Irontree Woods",
        level = "53-54", kind = "mobs",
        note = "Any class. Essence of Water about 15-16% per kill, plus Elemental Water and Globes of Water.",
        items = { I.ewater, I.elemwater, I.globewater },
        gph = {
            { 70, 70, "wb", "reported", "about 70 on an empty spot; 75-100 claims untimed" },
            { 55, 55, "wb", "model", "90 kills an hour" },
        },
        model = { rate = 90, per = "kills", src = "wb", drops = { { I.ewater, 0.155, 1 } } },
    },
    {
        key = "hyjalstags", name = "Hyjal stags (skinning)", zone = "Mount Hyjal", where = "Cradle of Tranquility",
        level = "57-58", kind = "skinning", needs = "Skinning",
        note = "Fel Hide about 2.4% per skin; the rest is Rugged Leather and Fel Leather.",
        items = { I.felhide, I.rugged },
        gph = {
            { 48, 60, "wb", "timed", "about 48 in an ordinary hour, about 60 with seven hides" },
            { 60, 63, "vk", "reported", "NickTew, 2 Dec" },
            { 30, 60, "gc", "claim", nil },
        },
        model = { rate = 180, per = "skins", src = "wb", drops = { { I.felhide, 0.024, 1 } } },
    },
    {
        key = "blackdragonkin", name = "Black dragonkin (skinning)", zone = "Burning Steppes", where = "eastern loop",
        level = "50-54 elites", kind = "skinning", needs = "Skinning 270+",
        note = "Black Dragonscale about 15% per skin, plus Rugged Leather. A price tracker expected Black Dragonscale to fall from 14 Dec (warcraftmaps).",
        items = { I.blackscale, I.rugged },
        gph = {
            { 40, 51, "wb", "timed", "40-45 timed, about 51 in one detailed hour" },
            { 40, 55, "gc", "claim", nil },
        },
        model = { rate = 90, per = "skins", src = "wb", drops = { { I.blackscale, 0.15, 1 } } },
    },
    {
        key = "devilsaur", name = "Devilsaurs (skinning)", zone = "Un'Goro Crater", where = "whole crater",
        level = "54-56 elites", kind = "skinning", needs = "Skinning 270-280",
        note = "1-3 Devilsaur Leather per skin. Much worse when other players camp them (10-16 g/h, wowbis).",
        items = { I.devilsaur, I.thick, I.rugged },
        gph = {
            { 24, 40, "wb", "model", "uncontested; 10-16 when busy" },
            { 24, 40, "gc", "claim", nil },
        },
        model = { rate = 18, per = "kills", src = "wb", drops = { { I.devilsaur, 1, 2 } } },
    },
    {
        key = "frostsabers", name = "Frostsabers (skinning)", zone = "Winterspring", where = nil,
        level = "60", kind = "skinning", needs = "Skinning",
        note = "Rugged Leather and Frostsaber Leather.",
        items = { I.rugged, I.frostsaber },
        gph = {
            { 60, 63, "vk", "reported", "Frostadamus, 26 Nov" },
            { 27, 40, "gc", "claim", nil },
        },
    },
    {
        key = "blastedbeasts", name = "Blasted Lands buff beasts", zone = "Blasted Lands", where = "Scorpoks, boars, basilisks, vultures, snickerfangs",
        level = "45-53", kind = "mobs", needs = "Skinning optional",
        note = "The parts for the Blasted Lands buff turn-ins; raiders buy them every week.",
        items = { I.pincer, I.boarlung, I.basilisk, I.gizzard, I.jowl },
        gph = {
            { 43, 75, "wb", "timed", "long levelling sample about 43; creator average about 75" },
            { 43, 65, "gc", "claim", "Scorpok Stingers" },
            { 43, 65, "cc", "claim", "Scorpok Stingers" },
        },
    },
    {
        key = "felguards", name = "Felguard Sentries", zone = "Blasted Lands", where = "around the Dark Portal",
        level = "54-55", kind = "mobs",
        note = "Felcloth and Runecloth. Demonic Runes are Bind on Pickup on Forever: worth nothing.",
        items = { I.felcloth, I.runecloth },
        gph = {
            { 20, 33, "wb", "model", "140 kills an hour" },
            { 20, 33, "gc", "claim", nil },
        },
    },
    {
        key = "azsharasatyrs", name = "Azshara satyrs", zone = "Azshara", where = "satyr camps",
        level = "51-55", kind = "mobs",
        note = "Felcloth and Runecloth. Demonic Runes are Bind on Pickup on Forever.",
        items = { I.felcloth, I.runecloth },
        gph = { { 26, 63, "wb", "timed", "before valuing Demonic Runes (unsellable)" } },
    },
    {
        key = "airelementals", name = "Air elementals", zone = "Silithus", where = "Dust Stormers (the guide doesn't name the spot)",
        level = "55+", kind = "mobs",
        note = "Essence of Air. The source doesn't say where; Silithus is the classic spot.",
        items = { I.eair, I.elemair },
        gph = { { 60, 70, "vk", "reported", "Civerste, 20 Nov, a good hour" } },
    },
    {
        key = "elementalloops", name = "Winterspring and Silithus elemental loops", zone = "Winterspring", where = "elementals and furbolgs",
        level = "58-60", kind = "mobs", needs = "Herbalism or Mining on the way",
        note = "Elemental Fire, Essences of Air and Earth, Winterfall Firewater.",
        items = { I.elemfire, I.eair, I.eearth, I.firewater },
        gph = { { 60, 95, "bq", "claim", "Hunter, Rogue, Fury Warrior, Feral Druid" } },
    },
    {
        key = "eplwater", name = "Water elementals", zone = "Eastern Plaguelands", where = nil,
        level = "60", kind = "mobs",
        note = "Essence of Water and Elemental Water.",
        items = { I.ewater, I.elemwater },
        gph = { { 25, 60, "cc", "claim", "added 28 Nov" } },
    },
    {
        key = "eplgrubs", name = "Grubs and herbs", zone = "Eastern Plaguelands", where = "grub caves",
        level = "54-57", kind = "mobs", needs = "Herbalism helps",
        note = "Larval Acid plus herbs on the way.",
        items = { I.larval, I.plaguebloom },
        gph = { { 33, 33, "wb", "model", "100 kills an hour, with herbs" } },
    },
    ---------------------------------------------------------------------------------------- gathering routes
    {
        key = "dreamfoil", name = "Dreamfoil route", zone = "Burning Steppes", where = "Burning Steppes or Azshara",
        level = "50+", kind = "gathering", prof = "Herbalism", needs = "Herbalism 270",
        note = "A price tracker expected Dreamfoil to fall about 25% in the four weeks from 14 Dec (warcraftmaps, one EU realm).",
        items = { I.dreamfoil, I.lotus },
        gph = {
            { 81, 81, "wb", "model", "75 herbs an hour" },
            { 107, 112, "wb", "model", "optimistic, 12 Dec" },
        },
        model = { rate = 75, per = "herbs", src = "wb", drops = { { I.dreamfoil, 1, 1 } } },
    },
    {
        key = "blindweed", name = "Blindweed route", zone = "Swamp of Sorrows", where = "whole zone",
        level = "35+", kind = "gathering", prof = "Herbalism", needs = "Herbalism 235",
        items = { I.blindweed },
        gph = {
            { 74, 74, "wb", "model", "90 herbs an hour" },
            { 99, 102, "wb", "model", "optimistic" },
        },
        model = { rate = 90, per = "herbs", src = "wb", drops = { { I.blindweed, 1, 1 } } },
    },
    {
        key = "blacklotus", name = "Black Lotus routes", zone = "Burning Steppes", where = "Burning Steppes, Winterspring, Eastern Plaguelands, Silithus",
        level = "55+", kind = "gathering", prof = "Herbalism", needs = "Herbalism 300",
        note = "Two guides report a vendor (Mister Graphed, in Riverglades) selling Black Lotus at a fixed price, 50g by one account: that caps what it sells for.",
        items = { I.lotus },
        gph = { { 73, 101, "wb", "model", "depending on zone" } },
    },
    {
        key = "felwoodherbs", name = "Felwood herb loop", zone = "Felwood", where = "whole zone",
        level = "50-60", kind = "gathering", prof = "Herbalism", needs = "Herbalism 270+",
        items = { I.gromsblood, I.plaguebloom, I.dreamfoil, I.sansam, I.lotus },
        gph = { { 59, 59, "vk", "claim", "Felwood Gromsblood (link summary)" } },
    },
    {
        key = "eplthorium", name = "Rich Thorium route", zone = "Eastern Plaguelands", where = "Eastern Plaguelands and other level 55+ zones",
        level = "55+", kind = "gathering", prof = "Mining", needs = "Mining 275",
        note = "About two Arcane Crystals an hour when uncontested (wowbis).",
        items = { I.thorium, I.arcane },
        gph = {
            { 79, 79, "vk", "claim", "Eastern Plaguelands Thorium (link summary)" },
            { 56, 56, "wb", "model", "36 veins an hour" },
        },
    },
    {
        key = "felwoodthorium", name = "Felwood Thorium", zone = "Felwood", where = "whole zone",
        level = "50+", kind = "gathering", prof = "Mining", needs = "Mining 245+",
        items = { I.thorium, I.arcane },
        gph = { { 43, 43, "vk", "claim", "link summary" } },
    },
    {
        key = "highloops", name = "Azshara, Felwood and Winterspring loops", zone = "Azshara", where = "three-zone gathering loop",
        level = "50+", kind = "gathering", prof = "Herb/Mining", needs = "Herbalism 285+ / Mining 275+",
        note = "lfcarry assumes the Bountiful Harvest Legacy perk.",
        items = { I.plaguebloom, I.silversage, I.thorium },
        gph = { { 35, 60, "lf", "claim", nil } },
    },
    {
        key = "hyjalfishing", name = "Hyjal elemental water pools", zone = "Mount Hyjal", where = "elemental water pools",
        level = "60", kind = "gathering", prof = "Fishing", needs = "Fishing, Luremaster",
        items = {},
        gph = { { 50, 50, "vk", "reported", "Kaghoegaming, 29 Nov" } },
    },
    ---------------------------------------------------------------------------------------- dungeons, solo
    {
        key = "brdrogue", name = "Blackrock Depths bosses + pickpocketing", zone = "Blackrock Depths", where = "boss route",
        level = "60", kind = "dungeon", needs = "Rogue",
        note = "Dungeon entries are capped at 5 an hour (since 20 Nov).",
        items = { I.brilliant },
        gph = {
            { 112, 112, "wb", "timed", "one timed hour, 7 Dec; 106 disenchanting (9 Dec); pickpocket only 45-55" },
            { 88, 88, "vk", "reported", "with Relic Coffer keys, Sqwurrelly, 4 Dec" },
            { 70, 100, "cc", "claim", "two-boss route, 7 Dec" },
            { 45, 65, "gc", "claim", "pickpocketing" },
        },
    },
    {
        key = "zfbosses", name = "Zul'Farrak bosses", zone = "Zul'Farrak", where = "boss clear",
        level = "60", kind = "dungeon", needs = "Warrior, Feral Druid or Rogue; Enchanting helps",
        note = "Disenchant the boss blues. The graveyard zombie farm was dead by mid-November.",
        items = { I.radiant },
        gph = {
            { 95, 105, "vk", "reported", "Feral Druid with Enchanting, Spottman, 4 Dec; 65-75 without" },
            { 89, 89, "vk", "reported", "Rogue with Enchanting, Atixus, 3 Dec" },
            { 85, 85, "wb", "timed", "Warrior, averaged over eight hours" },
        },
    },
    {
        key = "dmntribute", name = "Dire Maul North tribute", zone = "Dire Maul", where = "Dire Maul North",
        level = "60", kind = "dungeon", needs = "Hunter, Engineering 200, Crescent Key",
        note = "Since 7 Dec the tribute chest only rewards players present at the kill.",
        items = {},
        gph = {
            { 85, 85, "wb", "timed", "beginners nearer 75" },
            { 55, 90, "wb", "claim", "range" },
            { 55, 90, "gc", "claim", nil },
            { 55, 90, "cc", "claim", nil },
            { 50, 75, "lf", "claim", nil },
        },
    },
    {
        key = "dme", name = "Dire Maul East bosses, books and herbs", zone = "Dire Maul", where = "Dire Maul East",
        level = "60", kind = "dungeon", needs = "Shadow Priest (or lasher runs with Herbalism + Mining)",
        note = "The sources disagree by 2x on this one; wowbis says the 60 floor is the best supported number.",
        items = { I.felcloth, I.thorium, I.dreamfoil, I.gromsblood, I.arcane, I.ewater },
        gph = {
            { 60, 90, "wb", "claim", "Shadow Priest bosses and books; the 60 floor is better supported" },
            { 55, 85, "lf", "claim", "lasher and jump runs" },
            { 95, 145, "bq", "claim", "jump runs" },
        },
    },
    {
        key = "maraudon", name = "Maraudon, Princess route", zone = "Maraudon", where = "Princess and last bosses",
        level = "60", kind = "dungeon", needs = "Scepter of Celebras; Priest, Warlock, Hunter or Warrior",
        items = { I.elemearth, I.blindweed },
        gph = {
            { 45, 55, "wb", "reported", "about 45 Priest, Warlock, Hunter; 50-55 Warrior" },
            { 45, 55, "gc", "claim", nil },
            { 70, 105, "bq", "claim", "four-boss loop" },
        },
    },
    {
        key = "shapers", name = "Shaper's Terrace full pull", zone = "Shaper's Terrace", where = "full pull",
        level = "60", kind = "dungeon", needs = "Mage",
        items = {},
        gph = { { 100, 100, "vk", "reported", "Solheim Gaming, 29 Nov" } },
    },
    {
        key = "blackmaw", name = "Blackmaw Hold elites", zone = "Azshara", where = "Blackmaw Hold",
        level = "55-60", kind = "dungeon", needs = "Warrior solo, or a group of five",
        note = "The non-elite Devotee pulls were hotfixed to 0 gold on 16 Nov: kill the elites.",
        items = {},
        gph = {
            { 80, 90, "vk", "reported", "Warrior, Hardaek, 2 Dec" },
            { 35, 50, "lf", "claim", "7-boss group runs" },
        },
    },
    {
        key = "stratholme", name = "Stratholme Live", zone = "Stratholme", where = "Live side",
        level = "60", kind = "dungeon", needs = "Group of 2-5",
        items = { I.righteous, I.runecloth, I.brilliant },
        gph = {
            { 50, 80, "lf", "claim", nil },
            { 75, 115, "bq", "claim", nil },
        },
    },
    {
        key = "brddruid", name = "Blackrock Depths boss route", zone = "Blackrock Depths", where = "5-7 bosses",
        level = "60", kind = "dungeon", needs = "Feral Druid; Enchanting helps",
        items = { I.brilliant },
        gph = {
            { 86, 86, "vk", "claim", "7 bosses (link summary)" },
            { 35, 40, "gc", "claim", "50-60 with Enchanting" },
        },
    },
    {
        key = "smarmory", name = "Scarlet Monastery Armory and Cathedral", zone = "Scarlet Monastery", where = "Armory, Cathedral",
        level = "60", kind = "dungeon", needs = "Protection Paladin, Scarlet Key",
        items = { I.mageweave, I.silk },
        gph = { { 35, 70, "wb", "claim", "gear-dependent; 80-100 claims uncorroborated" } },
    },
    {
        key = "dmnhyenas", name = "Dire Maul North hyena pulls", zone = "Dire Maul", where = "Dire Maul North",
        level = "60", kind = "dungeon", needs = "Frost Mage",
        items = {},
        gph = { { 35, 50, "gc", "claim", nil } },
    },
    {
        key = "uldaman", name = "Uldaman AoE", zone = "Uldaman", where = "AoE pulls",
        level = "60", kind = "dungeon", needs = "Hunter",
        note = "Measured before the 4 Dec Hunter nerfs: expect less now.",
        items = {},
        gph = { { 52, 52, "vk", "reported", "Topfrag, 30 Nov, before the Hunter nerfs" } },
    },
    ---------------------------------------------------------------------------------------- levelling
    {
        key = "tanaristurtles", name = "Surf Glider turtles", zone = "Tanaris", where = "south shore; east coast later",
        level = "40-50", kind = "mobs", also = { "skinning" }, needs = "Skinning + Mining",
        note = "About a third of the gold comes from grey items.",
        items = { I.turtlescale, I.thick, I.rugged, I.turtlemeat, I.bigclam, I.shell },
        gph = {
            { 41, 41, "vk", "timed", "55g in 80 min, Frostadamus, 14 Nov" },
            { 42, 42, "cc", "claim", "at level 47" },
            { 53, 65, "cc", "claim", "east coast" },
        },
    },
    {
        key = "arathiexiles", name = "Burning Exiles", zone = "Arathi Highlands", where = "the Burning Exile camp",
        level = "38-39", kind = "mobs",
        note = "Burning Charm prices tripled in the November update (conquestcapped). Thundering and Cresting Exiles nearby make less.",
        items = { I.burningcharm, I.elemfire, I.coal, I.thunderingcharm, I.elemair },
        gph = { { 14, 14, "cc", "model", "14s 34c a kill x about 100 kills an hour" } },
        model = { rate = 100, per = "kills", src = "cc",
                  drops = { { I.burningcharm, 0.34, 1 }, { I.elemfire, 0.11, 1 }, { I.coal, 0.12, 1 } } },
    },
    {
        key = "owlbeasts", name = "Owlbeasts", zone = "The Hinterlands", where = "Primitive and Savage Owlbeasts",
        level = "42-47", kind = "mobs",
        items = { I.giantegg, I.plume, I.hamsteak },
        gph = { { 12, 12, "cc", "model", "11s 64c a kill x about 100 kills an hour" } },
        model = { rate = 100, per = "kills", src = "cc",
                  drops = { { I.giantegg, 0.50, 1 }, { I.hamsteak, 0.07, 1 }, { I.plume, 0.08, 1 } } },
    },
    {
        key = "tanarisrocs", name = "Rocs", zone = "Tanaris", where = "Roc and Fire Roc",
        level = "41-45", kind = "mobs",
        items = { I.giantegg, I.buzzwing, I.plume },
        gph = { { 10, 10, "cc", "model", "10s 49c a kill x about 100 kills an hour" } },
        model = { rate = 100, per = "kills", src = "cc",
                  drops = { { I.giantegg, 0.33, 1 }, { I.buzzwing, 0.38, 1 }, { I.plume, 0.05, 1 } } },
    },
    {
        key = "rockelementals", name = "Rock elementals", zone = "Badlands", where = "Rock Elementals",
        level = "37-40", kind = "mobs",
        items = { I.elemearth, I.jagged, I.lifeless },
        gph = { { 7, 7, "cc", "model", "7s 19c a kill x about 100 kills an hour" } },
        model = { rate = 100, per = "kills", src = "cc",
                  drops = { { I.jagged, 0.35, 1 }, { I.lifeless, 0.48, 1 }, { I.elemearth, 0.10, 1 } } },
    },
    {
        key = "riverglades", name = "Riverglades coyotes", zone = "Riverglades", where = "south of Wheeler's Grange",
        level = "30-39", kind = "mobs",
        items = {},
        gph = {
            { 13, 14, "vk", "reported", "zezsigaming, 20 Nov" },
            { 12, 13, "wb", "claim", "Hillsbrad coast, same level" },
        },
    },
    {
        key = "zoram", name = "Zoram Strand clams and crates", zone = "Ashenvale", where = "Zoram Strand (or the Wetlands west coast)",
        level = "20-29", kind = "mobs",
        items = {},
        gph = {
            { 8, 10, "vk", "reported", "RageGamingVideos, 29 Nov" },
            { 8, 10, "wb", "claim", nil },
        },
    },
    ---------------------------------------------------------------------------------------- weekly
    {
        key = "lwsalt", name = "Leatherworking salt cooldown", zone = "-", where = "craft every 71 hours",
        level = "60", kind = "weekly", needs = "Leatherworking",
        items = {},
        weekly = { { 118, 118, "vk", "reported", "per character, four creators, 23-26 Nov" } },
    },
    {
        key = "bootybayweekly", name = "Booty Bay weekly satchel", zone = "Stranglethorn Vale", where = "Pix Xizzix, Booty Bay docks",
        level = "60", kind = "weekly",
        note = "Clear the three Dire Maul wings' last bosses for Ancient Elven Curiosities.",
        items = {},
        weekly = {
            { 31, 31, "vk", "reported", "average of 15-22 Nov readings" },
            { 24, 24, "lf", "claim", "about 24 per character a reset" },
        },
    },
    {
        key = "cooldownalts", name = "Transmute and Mooncloth cooldowns", zone = "-", where = "profession alts",
        level = "35+", kind = "weekly", needs = "Alchemy 300 / Tailoring 300",
        note = "Transmute: Arcanite, Undeath to Water, Mooncloth. Mooncloth was expected to fall from 14 Dec (warcraftmaps).",
        items = {},
        weekly = { { 150, 300, "bq", "claim", "per week" } },
    },
}

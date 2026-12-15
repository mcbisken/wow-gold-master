-- Farm guide. Where to go and what drops there, from classic knowledge. Forever has changed some
-- things, so no gold-per-hour figures are given here: the Farming tab values each farm's drops at your
-- realm's scanned prices, and your own sessions measure the real gold per hour.
local _, ns = ...

-- Items used below (classic item IDs)
local I = {
    runecloth = 14047, mageweave = 4338, silk = 4306, wool = 2592, felcloth = 14256,
    thorium = 10620, arcane = 12363, darkiron = 11370, mithril = 3858, truesilver = 7911, gold = 2776,
    iron = 2772,
    rugged = 8170, thick = 4304, devilsaur = 15417, blackscale = 15416, worndragon = 8165, turtle = 8167,
    lotus = 13468, plaguebloom = 13466, dreamfoil = 13463, silversage = 13465, sansam = 13464,
    icecap = 13467, gromsblood = 8846, sungrass = 8838, ghostmush = 8845, arthas = 8836, firebloom = 4625,
    khadgar = 3358, purplelotus = 8831,
    efire = 7078, ewater = 7080, eearth = 7076, eair = 7082, eundeath = 12808, living = 12803,
    elemfire = 7068, elemearth = 7067, elemwater = 7070, elemair = 7069,
    heartfire = 7077, coreearth = 7075, globewater = 7079, breathwind = 7081, ichor = 7972,
    righteous = 12811, demonic = 12662, bloodmtn = 11382, eel = 13422,
    starruby = 7910, hugeemerald = 12364, opal = 12799, diamond = 12800, sapphire = 12361,
    dense = 12365,
}
ns.FARM_ITEMS = I

ns.FARMS = {
    {
        key = "winterfall", name = "Winterfall furbolgs", zone = "Winterspring", level = "55-58", kind = "mobs",
        note = "Timbermaw Hold side of Winterspring. Runecloth, Winterfall reputation items and green drops.",
        items = { I.runecloth, I.icecap, I.thorium },
    },
    {
        key = "ws_elementals", name = "Winterspring water elementals", zone = "Winterspring", level = "58-60", kind = "mobs",
        note = "Water elementals in Winterspring. Essence of Water and Globes of Water.",
        items = { I.ewater, I.globewater, I.icecap },
    },
    {
        key = "jaedenar", name = "Jaedenar satyrs (Felcloth)", zone = "Felwood", level = "52-56", kind = "mobs",
        note = "Shadow Hold and Jaedenar satyrs drop Felcloth and Runecloth. Herbs on the way: Gromsblood, Dreamfoil, Plaguebloom.",
        items = { I.felcloth, I.runecloth, I.gromsblood, I.dreamfoil, I.plaguebloom },
    },
    {
        key = "felwood_herbs", name = "Felwood herb loop", zone = "Felwood", level = "50-60", kind = "gathering",
        needs = "Herbalism 270+",
        note = "Loop the whole zone. Plaguebloom, Dreamfoil, Gromsblood, with a chance of Black Lotus near the Irontree Woods.",
        items = { I.plaguebloom, I.dreamfoil, I.gromsblood, I.sansam, I.lotus },
    },
    {
        key = "devilsaur", name = "Devilsaur skinning", zone = "Un'Goro Crater", level = "54-58", kind = "gathering",
        needs = "Skinning 300 (a hunter or a stealthy class helps)",
        note = "Devilsaurs and Tyrant Devilsaurs patrol the zone. Devilsaur Leather is wanted for the leatherworking set.",
        items = { I.devilsaur, I.thick, I.rugged },
    },
    {
        key = "ungoro_ore", name = "Un'Goro mining and elementals", zone = "Un'Goro Crater", level = "50-56", kind = "gathering",
        needs = "Mining 245+",
        note = "Thorium and Truesilver veins around the crater walls, Living Essence from the bloodpetals and elementals at Fire Plume Ridge.",
        items = { I.thorium, I.truesilver, I.arcane, I.living, I.efire },
    },
    {
        key = "epl", name = "Eastern Plaguelands undead", zone = "Eastern Plaguelands", level = "55-60", kind = "mobs",
        note = "Scourge mobs drop Runecloth and Essence of Undeath. Plaguebloom grows here too.",
        items = { I.runecloth, I.eundeath, I.ichor, I.plaguebloom },
    },
    {
        key = "burning_steppes", name = "Burning Steppes dragonkin and elementals", zone = "Burning Steppes", level = "52-58", kind = "mobs",
        note = "Black dragonkin give Black Dragonscale (skinning), fire elementals give Essence of Fire.",
        items = { I.blackscale, I.efire, I.heartfire, I.runecloth, I.thorium },
    },
    {
        key = "searing_gorge", name = "Searing Gorge fire elementals", zone = "Searing Gorge", level = "45-50", kind = "mobs",
        note = "Elementals in the Cauldron and around Thorium Point. Heart of Fire and Elemental Fire. Dark Iron ore needs Mining 230 and the BRD quest chain.",
        items = { I.heartfire, I.elemfire, I.efire, I.darkiron },
    },
    {
        key = "silithus", name = "Silithus mining", zone = "Silithus", level = "55-60", kind = "gathering",
        needs = "Mining 245+",
        note = "Rich Thorium and Small Thorium veins all over the zone, plus Arcane Crystals from thorium.",
        items = { I.thorium, I.arcane, I.dense, I.starruby, I.hugeemerald },
    },
    {
        key = "dme_lashers", name = "Dire Maul East lashers", zone = "Dire Maul", level = "58-60", kind = "dungeon",
        needs = "Herbalism 300 helps a lot",
        note = "The lasher packs in the east wing can be pulled together by an AoE class. Every lasher can be herbed.",
        items = { I.dreamfoil, I.silversage, I.sansam, I.gromsblood, I.lotus },
    },
    {
        key = "stratholme", name = "Stratholme undead side", zone = "Stratholme", level = "58-60", kind = "dungeon",
        note = "Runecloth, Righteous Orbs, Essence of Undeath and green/blue gear to disenchant or vendor.",
        items = { I.runecloth, I.righteous, I.eundeath },
    },
    {
        key = "stv_pirates", name = "Stranglethorn pirates and trolls", zone = "Stranglethorn Vale", level = "40-48", kind = "mobs",
        note = "Bloodsail pirates and the trolls near Zul'Gurub. Mageweave and Silk, Mithril veins in the hills.",
        items = { I.mageweave, I.silk, I.mithril, I.iron },
    },
    {
        key = "tanaris_pirates", name = "Tanaris pirates", zone = "Tanaris", level = "43-48", kind = "mobs",
        note = "Southmoon/Lost Rigger Cove pirates drop Mageweave; Firebloom grows in the desert.",
        items = { I.mageweave, I.silk, I.firebloom, I.thick },
    },
    {
        key = "swamp_elementals", name = "Azshara water elementals", zone = "Azshara", level = "45-55", kind = "mobs",
        note = "Water elementals drop Elemental Water and Globes of Water.",
        items = { I.elemwater, I.globewater, I.ewater },
    },
    {
        key = "fishing_eel", name = "Stonescale Eel fishing", zone = "Many coasts", level = "any", kind = "gathering",
        needs = "Fishing 225+",
        note = "Stonescale Eel schools along the coasts of Feralas, Tanaris and Azshara. Used for Elixir of the Mongoose / Superior Defense.",
        items = { I.eel },
    },
}

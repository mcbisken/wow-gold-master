-- Disenchant outcomes (1.12 tables). Forever's differences that are known: epics above item level 60
-- give one Nexus Crystal. Everything else is the classic table and may be off by a little: the value it
-- gives is an average, and the UI calls it an estimate.
local _, ns = ...

local STRANGE, LESSER_MAGIC, GREATER_MAGIC = 10940, 10938, 10939
local SOUL, LESSER_ASTRAL, GREATER_ASTRAL = 11083, 10998, 11082
local VISION, LESSER_MYSTIC, GREATER_MYSTIC = 11137, 11134, 11135
local DREAM, LESSER_NETHER, GREATER_NETHER = 11176, 11174, 11175
local ILLUSION, LESSER_ETERNAL, GREATER_ETERNAL = 16204, 16202, 16203
local SMALL_GLIMMERING, LARGE_GLIMMERING = 10978, 11084
local SMALL_GLOWING, LARGE_GLOWING = 11138, 11139
local SMALL_RADIANT, LARGE_RADIANT = 11177, 11178
local SMALL_BRILLIANT, LARGE_BRILLIANT = 14343, 14344
local NEXUS = 20725

ns.DE_MATS = {
    STRANGE, LESSER_MAGIC, GREATER_MAGIC, SOUL, LESSER_ASTRAL, GREATER_ASTRAL, VISION, LESSER_MYSTIC,
    GREATER_MYSTIC, DREAM, LESSER_NETHER, GREATER_NETHER, ILLUSION, LESSER_ETERNAL, GREATER_ETERNAL,
    SMALL_GLIMMERING, LARGE_GLIMMERING, SMALL_GLOWING, LARGE_GLOWING, SMALL_RADIANT, LARGE_RADIANT,
    SMALL_BRILLIANT, LARGE_BRILLIANT, NEXUS,
}

-- Uncommon (green) items: { maxIlvl, dust, dustQty, essence, essenceQty, shard }
-- Armor: 75 % dust, 20 % essence, 5 % shard (the lowest band: 80 % dust, 20 % essence).
-- Weapons swap the dust and essence chances.
local GREEN = {
    { 15, STRANGE, 1.5, LESSER_MAGIC, 1.5, nil },
    { 20, STRANGE, 2.5, GREATER_MAGIC, 1.5, SMALL_GLIMMERING },
    { 25, STRANGE, 5, LESSER_ASTRAL, 1.5, SMALL_GLIMMERING },
    { 30, SOUL, 1.5, GREATER_ASTRAL, 1.5, LARGE_GLIMMERING },
    { 35, SOUL, 3.5, LESSER_MYSTIC, 1.5, SMALL_GLOWING },
    { 40, VISION, 1.5, GREATER_MYSTIC, 1.5, LARGE_GLOWING },
    { 45, VISION, 3.5, LESSER_NETHER, 1.5, SMALL_RADIANT },
    { 50, DREAM, 1.5, GREATER_NETHER, 1.5, LARGE_RADIANT },
    { 55, DREAM, 3.5, LESSER_ETERNAL, 1.5, SMALL_BRILLIANT },
    { 60, ILLUSION, 1.5, GREATER_ETERNAL, 1.5, LARGE_BRILLIANT },
    { 999, ILLUSION, 3.5, GREATER_ETERNAL, 2.5, LARGE_BRILLIANT },
}

-- Rare (blue) items: one shard.
local BLUE = {
    { 25, SMALL_GLIMMERING }, { 30, LARGE_GLIMMERING }, { 35, SMALL_GLOWING }, { 40, LARGE_GLOWING },
    { 45, SMALL_RADIANT }, { 50, LARGE_RADIANT }, { 55, SMALL_BRILLIANT }, { 999, LARGE_BRILLIANT },
}

-- Epic items: { maxIlvl, item, qty }
local EPIC = {
    { 45, SMALL_RADIANT, 3 }, { 50, LARGE_RADIANT, 3 }, { 55, SMALL_BRILLIANT, 3 }, { 999, NEXUS, 1 },
}

local function band(tbl, ilvl)
    for _, row in ipairs(tbl) do
        if ilvl <= row[1] then return row end
    end
end

-- The possible results of disenchanting one item: { { itemID, chance, quantity }, ... }, or nil when the
-- item can't be disenchanted (wrong quality, not armor or a weapon, too low).
-- quality: 2 uncommon, 3 rare, 4 epic. classID: 2 weapon, 4 armor.
function ns.DisenchantOutcomes(quality, ilvl, classID)
    if not quality or not ilvl or ilvl < 5 then return nil end
    if classID ~= 2 and classID ~= 4 then return nil end
    if quality == 2 then
        local row = band(GREEN, ilvl)
        local dust, ess, shard = 0.75, 0.20, 0.05
        if not row[6] then dust, ess, shard = 0.80, 0.20, 0 end
        if classID == 2 then dust, ess = ess, dust end
        local out = { { row[2], dust, row[3] }, { row[4], ess, row[5] } }
        if row[6] and shard > 0 then out[#out + 1] = { row[6], shard, 1 } end
        return out
    elseif quality == 3 then
        if ilvl < 11 then return nil end
        local row = band(BLUE, ilvl)
        if row[2] == LARGE_BRILLIANT then
            return { { LARGE_BRILLIANT, 0.995, 1 }, { NEXUS, 0.005, 1 } }
        end
        return { { row[2], 1, 1 } }
    elseif quality == 4 then
        if ilvl < 40 then return nil end
        local row = band(EPIC, ilvl)
        return { { row[2], 1, row[3] } }
    end
    return nil
end

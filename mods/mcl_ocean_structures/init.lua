-- Shipwrecks, ocean ruins and buried treasure (1.13, Update Aquatic).
local ST = mcl.structures
local floor, random = math.floor, math.random

local function e(item, weight, lo, hi) return { item = item, weight = weight, count = lo and { lo, hi or lo } or nil } end
local function ocean(b) return b:find("ocean$") ~= nil end
local function beach(b) return b:find("beach$") ~= nil end
local function height(x, z) return mcl.terrain.height(x, z) end
local function sea() return world_tuning and world_tuning().sea or 62 end

-- ---- what is in the chests ----
ST.marks("ship_supply", { { rolls = { 3, 10 }, entries = { e("paper", 8, 1, 12), e("potato", 7, 2, 6), e("poisonous_potato", 7, 2, 6),
    e("carrot", 7, 4, 8), e("wheat", 7, 8, 21), e("coal", 6, 2, 8), e("rotten_flesh", 5, 5, 24), e("pumpkin", 2, 1, 3),
    e("gunpowder", 3, 1, 5), e("tnt", 1, 1, 2), e("leather_helmet", 3), e("leather_chestplate", 3), e("leather_leggings", 3),
    e("leather_boots", 3) } } })
ST.marks("ship_treasure", {
    { rolls = { 3, 6 }, entries = { e("iron_ingot", 90, 1, 5), e("gold_ingot", 10, 1, 5), e("emerald", 40, 1, 5),
        e("diamond", 5) } },
    { rolls = { 2, 5 }, entries = { e("iron_nugget", 50, 1, 10), e("gold_nugget", 10, 1, 10), e("lapis_lazuli", 20, 1, 10) } } })
ST.marks("ship_map", {
    { rolls = 1, entries = { e("buried_treasure_map", 1) } },
    { rolls = 3, entries = { e("compass", 1), e("map_empty", 1), e("clock", 1), e("paper", 20, 1, 10), e("feather", 10, 1, 5),
        e("book", 5, 1, 5) } } })
ST.marks("ocean_ruin", {
    { rolls = { 2, 8 }, entries = { e("coal", 10, 1, 4), e("wheat", 10, 2, 3), e("gold_nugget", 10, 1, 3), e("emerald", 5),
        e("golden_apple", 1), e("enchanted_book", 5), e("leather_chestplate", 5), e("golden_helmet", 5), e("fishing_rod", 5) } },
    { rolls = 1, entries = { e("buried_treasure_map", 2), { empty = true, weight = 8 } } } })
ST.marks("buried_treasure", {
    { rolls = 1, entries = { e("heart_of_the_sea", 1) } },
    { rolls = { 5, 8 }, entries = { e("iron_ingot", 20, 1, 4), e("gold_ingot", 10, 1, 4), e("tnt", 5, 1, 2) } },
    { rolls = { 1, 3 }, entries = { e("emerald", 5, 4, 8), e("diamond", 5, 1, 2), e("prismarine_crystals", 5, 1, 5) } },
    { rolls = { 1, 2 }, entries = { e("leather_chestplate", 1), e("iron_sword", 1) } },
    { rolls = 2, entries = { e("cooked_fish", 1, 2, 4), e("cooked_salmon", 1, 2, 4) } } })

-- a treasure map in a chest points at the hoard nearest that chest
mcl.loot_meta = mcl.loot_meta or {}
mcl.loot_meta.buried_treasure_map = function(x, z)
    local _, meta = mcl.make_explorer_map("treasure", x, z)
    return meta
end

-- ---- shipwrecks ----
local SHIP = 176
local WOODS = { "planks", "spruce_planks", "birch_planks", "jungle_planks", "dark_oak_planks", "acacia_planks" }
local LOGS = { "tree", "spruce_tree", "birch_tree", "jungle_tree", "dark_oak_tree", "acacia_tree" }

local function ship(rx, rz)
    local r = ST.stream(rx, rz, 1130)
    if r() > 0.62 then return nil end                 -- (1.16: fewer of them)
    local x, z = rx * SHIP + 24 + r(0, SHIP - 48), rz * SHIP + 24 + r(0, SHIP - 48)
    local b = mcl.terrain.biome(x, z)
    if not (ocean(b) or beach(b)) then return nil end
    local y = height(x, z)
    if y > sea() + 1 then return nil end
    local P = ST.plan()
    local north = r() < 0.5                             -- which way she lies
    local w = r(1, 3)
    local wood, trim, log = WOODS[w], WOODS[r(1, #WOODS)], LOGS[w]
    local part = r()                                    -- whole, the bow half or the stern half
    local from, to = -9, 9
    if part > 0.7 then from = 0 elseif part > 0.5 then to = 0 end
    -- u runs along the ship, v across, h up from the sea bed
    local function box(u1, h1, v1, u2, h2, v2, block, opt)
        u1, u2 = math.max(u1, from), math.min(u2, to)
        if u1 > u2 then return end
        if north then P.box(x + v1, y + h1, z + u1, x + v2, y + h2, z + u2, block, opt)
        else P.box(x + u1, y + h1, z + v1, x + u2, y + h2, z + v2, block, opt) end
    end
    local function fill(h1, h2) return (y + h2 <= sea()) and "water" or "air" end
    local rot = { chance = 0.93, salt = 61 }            -- (planks rotted through here and there)
    box(-7, 0, -1, 7, 0, 1, wood)                       -- keel
    box(-8, 1, -3, 8, 1, 3, wood, rot)                  -- the bottom boards
    for h = 2, 4 do
        box(-8, h, -4, 8, h, -4, wood, rot)             -- the sides
        box(-8, h, 4, 8, h, 4, wood, rot)
        box(-9, h, -3, -9, h, 3, wood, rot)             -- stern
        box(9, h, -2, 9, h, 2, wood, rot)               -- bow
        box(-8, h, -3, 8, h, 3, (y + h <= sea()) and "water" or "air")
    end
    box(-8, 4, -4, 8, 4, -4, log)
    box(-8, 4, 4, 8, 4, 4, log)
    box(-8, 5, -3, -3, 5, 3, trim, rot)                 -- the after deck and its cabin
    box(-8, 6, -3, -4, 7, -3, wood, rot)
    box(-8, 6, 3, -4, 7, 3, wood, rot)
    box(-8, 6, -2, -8, 7, 2, wood, rot)
    box(-8, 8, -3, -4, 8, 3, trim, rot)
    box(3, 5, -3, 8, 5, 3, trim, rot)                   -- fore deck
    for _, u in ipairs({ -1, 6 }) do                    -- what is left of the masts
        box(u, 1, 0, u, 5 + r(1, 6), 0, log)
    end
    if from <= -6 then P.chest(x + (north and 0 or -6), y + 2, z + (north and -6 or 0), r(0, 3), "ship_supply") end
    if from <= -6 and r() < 0.7 then P.chest(x + (north and 2 or -6), y + 6, z + (north and -6 or 2), r(0, 3), "ship_map") end
    if to >= 5 then P.chest(x + (north and 0 or 5), y + 2, z + (north and 5 or 0), r(0, 3), "ship_treasure") end
    if from > -6 then P.chest(x + (north and 0 or 2), y + 2, z + (north and 2 or 0), r(0, 3), "ship_supply") end
    P.centre = { x, y + 2, z }
    return P
end
ST.add({ key = "sw", size = SHIP, reach = 16, make = ship, names = { "shipwreck" } })

-- ---- ocean ruins ----
local RUIN = 128
engine.register_block("drowned_mark", 1, 1, 1, "mcl_stone_bricks.png", nil,
    { description = "Drowned Mark", hardness = 2, drops = "", in_creative = false })
engine.register_abm({ label = "ocean ruins get their drowned", nodenames = { "drowned_mark" }, interval = 1, chance = 1,
    action = function(x, y, z)
        engine.set_block(x, y, z, "water")
        entities.spawn("mcl:drowned", x + 0.5, y, z + 0.5)
    end })

local function ruin(rx, rz)
    local r = ST.stream(rx, rz, 1131)
    if r() > 0.56 then return nil end                 -- (1.16)
    local x, z = rx * RUIN + 20 + r(0, RUIN - 40), rz * RUIN + 20 + r(0, RUIN - 40)
    local b = mcl.terrain.biome(x, z)
    if not ocean(b) or height(x, z) > sea() - 5 then return nil end
    local P = ST.plan()
    local warm = b:find("warm") ~= nil
    local main = warm and "sandstone" or "stone_bricks"
    local other = warm and "smooth_sandstone" or "mossy_stone_bricks"
    local third = warm and "sand" or "cracked_stone_bricks"
    local function mix(bx, by, bz)
        local h = ST.hash(bx, by, bz, 62)
        return h < 0.55 and main or h < 0.82 and other or third
    end
    local rooms = r() < 0.35 and r(3, 4) or 1           -- (some are little villages of ruins)
    local first
    for n = 1, rooms do
        local cx, cz = x, z
        if n > 1 then cx, cz = x + r(-12, 12), z + r(-12, 12) end
        local y, half = height(cx, cz), r(2, 3)
        P.box(cx - half, y, cz - half, cx + half, y, cz + half, mix, { chance = 0.85, salt = 63 })
        for _, side in ipairs({ { -half, -half, -half, half }, { half, -half, half, half },
                                { -half, -half, half, -half }, { -half, half, half, half } }) do
            P.box(cx + side[1], y + 1, cz + side[2], cx + side[3], y + 2, cz + side[4], mix, { chance = 0.6, salt = 64 })
            P.box(cx + side[1], y + 3, cz + side[2], cx + side[3], y + 3, cz + side[4], mix, { chance = 0.2, salt = 65 })
        end
        for _, o in ipairs({ { -half, -half }, { half, -half }, { -half, half }, { half, half } }) do
            P.box(cx + o[1], y + 1, cz + o[2], cx + o[1], y + r(2, 4), cz + o[2], other)
        end
        if not warm and r() < 0.4 then P.set(cx + 1, y, cz - 1, "magma_block") end
        if n == 1 or r() < 0.4 then P.chest(cx, y + 1, cz, r(0, 3), "ocean_ruin") end
        P.set(cx - 1, y + 1, cz + 1, "drowned_mark")
        first = first or { cx, y + 1, cz }
    end
    P.centre = first
    return P
end
ST.add({ key = "or", size = RUIN, reach = 24, make = ruin, names = { "ocean_ruin" } })

-- ---- buried treasure ----
local HOARD = 144
local function hoard(rx, rz)
    local r = ST.stream(rx, rz, 1132)
    for _ = 1, 40 do
        local x, z = rx * HOARD + r(2, HOARD - 3), rz * HOARD + r(2, HOARD - 3)
        if beach(mcl.terrain.biome(x, z)) then
            local y = height(x, z) - 2
            local P = ST.plan()
            P.chest(x, y, z, r(0, 3), "buried_treasure")
            P.box(x, y + 1, z, x, y + 2, z, "sand")
            P.centre = { x, y, z }
            return P
        end
    end
    return nil
end
ST.add({ key = "bt", size = HOARD, reach = 2, make = hoard, names = { "buried_treasure", "treasure" } })

mcl.structure_names = mcl.structure_names or {}
mcl.structure_names.shipwreck, mcl.structure_names.ocean_ruin, mcl.structure_names.buried_treasure = true, true, true

-- where a dolphin leads someone who feeds it: the nearer of a wreck and a ruin
function mcl.find_treasure(x, z)
    x, z = floor(x), floor(z)
    local best, out = math.huge, nil
    for _, what in ipairs({ "shipwreck", "ocean_ruin" }) do
        local tx, tz = mcl.locate_structure(what, x, z)
        local d = tx and (tx - x) ^ 2 + (tz - z) ^ 2
        if d and d < best then best, out = d, { tx, tz } end
    end
    return out
end

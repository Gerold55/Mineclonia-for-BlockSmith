-- 1.11: woodland mansions, in roofed forests. Three floors on a grid of rooms along a hallway: the layouts are this
-- game's own (after the kinds of room Minecraft has), picked and arranged differently for every mansion.
local containers = require("containers")
local S, terrain = mcl.structures, mcl.terrain
local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local SEA = 62
local CELL, COLS, ROWS, H = 8, 5, 5, 6              -- a cell is 7 inside and a wall; a storey is its floor and 5 of air
local W, D = COLS * CELL + 1, ROWS * CELL + 1
local SPACING, BIOMES = 640, { roofed_forest = true, roofed_forest_m = true }

-- ---- the chests ----
local function e(item, weight, lo, hi) return { item = item, weight = weight, count = lo and { lo, hi or lo } or nil } end
S.marks("mansion", {
    { rolls = { 1, 3 }, entries = { e("lead", 20), e("golden_apple", 15), e("enchanted_golden_apple", 2), e("disc_1", 15),
        e("disc_2", 15), e("name_tag", 20), e("chainmail_chestplate", 10), e("diamond_hoe", 15), e("diamond_chestplate", 5),
        e("enchanted_book", 10) } },
    { rolls = { 1, 4 }, entries = { e("iron_ingot", 10, 1, 4), e("gold_ingot", 5, 1, 4), e("bread", 20), e("wheat", 20, 1, 4),
        e("bucket", 10), e("redstone", 15, 1, 4), e("coal", 15, 1, 4), e("melon_seeds", 10, 2, 4),
        e("pumpkin_seeds", 10, 2, 4), e("beetroot_seeds", 10, 2, 4) } },
    { rolls = 3, entries = { e("bone", 10, 1, 8), e("gunpowder", 10, 1, 8), e("rotten_flesh", 10, 1, 8), e("string", 10, 1, 8) } },
})
-- the chests that always hold the same thing
local function fixed(name, block, fill)
    engine.register_block(name, 1, 1, 1, "mcl_planks.png", nil,
        { description = "Chest Mark", hardness = 2, drops = "", in_creative = false })
    engine.register_abm({ label = name, nodenames = { name }, interval = 1, chance = 1,
        action = function(x, y, z, _, meta)
            engine.set_block(x, y, z, block)
            engine.set_block_meta(x, y, z, block, (tonumber(meta) or 0) % 4)
            local c = containers.at(x, y, z)
            c:resize("main", 27)
            fill(c)
        end })
end
fixed("mansion_alliums", "chest", function(c) c:set_stack("main", 14, "allium", 8) end)
fixed("mansion_saplings", "chest", function(c) c:set_stack("main", 14, "dark_oak_sapling", 28) end)
fixed("mansion_pearls", "trapped_chest", function(c) c:set_stack("main", 14, "ender_pearl", 2) end)
fixed("mansion_axe", "chest", function(c)
    c:set_stack("main", 14, "iron_axe", 1, enchantments.with("", "efficiency", 1))
end)

-- ---- drawing a room ----
-- A room is drawn as if its door were in the wall at its far x (x = w + 1), and mirrored for the other side of the
-- hallway. x, z count from 1 inside; y = 0 is the floor and 1..5 the air. Facings are local: 0 north (front), 1 +x, 2, 3.
local DIR = { [0] = { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }

local rooms = { small = {}, secret = {}, wide = {}, big = {} }
local function room(kind, name, draw) rooms[kind][#rooms[kind] + 1] = { name = name, draw = draw } end

local function table_at(R, x, z, top) R.set(x, 1, z, "dark_oak_fence") R.set(x, 2, z, top or "carpet_brown") end
local function chair(R, x, z, f, wood) R.set(x, 1, z, wood or "stairs_wood", f) end
local function pot(R, x, y, z, plant) R.set(x, y, z, "flower_pot_" .. plant) end
local function tree(R, x, z)
    R.box(x, 0, z, x, 0, z, "dirt")
    R.box(x, 1, z, x, 3, z, "dark_oak_log")
    R.box(x - 1, 3, z - 1, x + 1, 4, z + 1, "dark_oak_leaves", nil, "air")
end
local function jail(R, x1, z1, x2, z2)            -- walls of cobble with bars toward the door
    R.box(x1, 1, z1, x2, 4, z1, "cobble")
    R.box(x1, 1, z2, x2, 4, z2, "cobble")
    R.box(x1, 1, z1, x1, 4, z2, "cobble")
    R.box(x2, 1, z1, x2, 4, z2, "cobble")
    R.box(x2, 1, z1 + 1, x2, 3, z2 - 1, "iron_bars")
    R.set(x2, 1, (z1 + z2) // 2, "air") R.set(x2, 2, (z1 + z2) // 2, "air")
    R.box(x1, 5, z1, x2, 5, z2, "cobble_slab")
end
local function shelves(R, x1, z1, x2, z2) R.box(x1, 1, z1, x2, 3, z2, "bookshelf") end
local function statue_head(R, x, y, z, skin)        -- an illager's face in wool
    R.box(x - 2, y, z, x + 2, y + 2, z, skin or "wool_gray")
    R.set(x - 1, y + 1, z, "wool_green") R.set(x + 1, y + 1, z, "wool_green")
    R.box(x - 1, y + 2, z, x + 1, y + 2, z, "wool_black")
    R.box(x, y, z + 1, x, y + 1, z + 1, "wool_light_gray")
end
local function bed(R, x, z) R.set(x, 1, z, "bed_head", 3) R.set(x + 1, 1, z, "bed", 3) end

-- 7 x 7, with a door
room("small", "flower room", function(R)
    R.box(2, 1, 1, 6, 1, 1, "cobble")
    for i, p in ipairs({ "poppy", "dandelion", "poppy", "dandelion", "poppy" }) do pot(R, i + 1, 2, 1, p) end
    R.box(2, 1, 7, 6, 1, 7, "stairs_cobble", 2)
end)
room("small", "pumpkin ring", function(R)
    for x = 1, 7 do for z = 1, 7 do
        if x == 1 or z == 1 or z == 7 then R.set(x, 1, z, "cobble") R.set(x, 2, z, "rail") end
    end end
    R.set(1, 2, 4, "jack_o_lantern", 1)
end)
room("small", "office", function(R)
    R.box(2, 1, 2, 2, 1, 3, "cobble") R.set(2, 2, 2, "carpet_light_gray") pot(R, 2, 2, 3, "poppy")
    chair(R, 3, 2, 1, "stairs_cobble")
    R.set(2, 1, 6, "planks") pot(R, 2, 2, 6, "poppy") chair(R, 3, 6, 1)
end)
room("small", "checkerboard", function(R)
    for x = 1, 7 do for z = 1, 7 do R.set(x, 1, z, (x + z) % 2 == 0 and "carpet_gray" or "carpet_light_gray") end end
    R.box(1, 1, 1, 1, 4, 7, "oak_fence")
    R.set(7, 4, 4, "birch_planks") R.chest(7, 5, 4, 3)
end)
room("small", "white tulips", function(R)
    R.box(1, 1, 2, 2, 4, 6, "cobble")
    R.box(1, 2, 3, 2, 3, 5, "air")
    pot(R, 1, 2, 4, "dandelion")
    R.box(3, 1, 2, 3, 1, 6, "stairs_dark_oak", 3)
end)
room("small", "birch arch", function(R)
    R.box(4, 1, 1, 4, 3, 1, "birch_fence") R.box(4, 1, 7, 4, 3, 7, "birch_fence")
    R.box(4, 4, 1, 4, 4, 7, "birch_slab")
    R.set(2, 1, 4, "birch_planks") pot(R, 2, 2, 4, "poppy") chair(R, 3, 4, 3, "stairs_birch")
    R.set(1, 1, 1, "carpet_pink")
end)
room("small", "dining", function(R)
    for z = 3, 5 do table_at(R, 3, z, "carpet_light_gray") chair(R, 2, z, 3) chair(R, 4, z, 1) end
    R.box(1, 4, 1, 1, 5, 1, "dark_oak_planks") R.box(1, 4, 7, 1, 5, 7, "dark_oak_planks")
end)
room("small", "bedroom", function(R)
    bed(R, 1, 2)
    R.box(1, 1, 5, 1, 4, 7, "cobble") R.set(1, 1, 6, "air") R.set(1, 2, 6, "cobble_slab")
    table_at(R, 4, 1, "dark_oak_leaves")
end)
room("small", "study", function(R)
    shelves(R, 1, 1, 2, 1) shelves(R, 1, 7, 2, 7) shelves(R, 1, 1, 1, 2) shelves(R, 1, 6, 1, 7)
    table_at(R, 3, 4, "carpet_red") chair(R, 2, 4, 3, "stairs_dark_oak")
end)
room("small", "allium room", function(R)
    R.box(1, 1, 2, 2, 1, 6, "planks")
    for z = 2, 6, 2 do pot(R, 1, 2, z, "poppy") end
    R.box(2, 2, 2, 2, 4, 2, "vine", 1)
    R.set(1, 1, 1, "cauldron_3")
    R.mark(1, 1, 7, "mansion_alliums", 1)
    R.box(1, 5, 1, 7, 5, 1, "oak_fence")
end)

-- 7 x 7, no way in
room("secret", "X room", function(R)
    R.box(1, 1, 1, 7, 5, 7, "cobble") R.box(2, 1, 2, 6, 5, 6, "air")
    for y = 1, 5 do local i = y + 1 R.set(i, y, 1, "mossy_cobble") R.set(8 - i, y, 7, "mossy_cobble") end
    R.chest(2, 1, 2, 2)
end)
room("secret", "spider room", function(R)
    R.box(1, 1, 1, 7, 5, 7, "cobweb", { meta = 0 }, "air", 0.55)
    R.set(4, 1, 4, "spawner", 2)
end)
room("secret", "obsidian room", function(R)
    for y = 1, 5 do
        local r = 2 - abs(y - 3)
        for x = 4 - r, 4 + r do for z = 4 - r, 4 + r do
            if abs(x - 4) + abs(z - 4) <= r then R.set(x, y, z, "obsidian") end
        end end
    end
    R.set(4, 3, 4, "diamond_block")
end)
room("secret", "birch pillars", function(R)
    for _, x in ipairs({ 2, 6 }) do for _, z in ipairs({ 2, 6 }) do R.box(x, 1, z, x, 5, z, "birch_planks") end end
end)

-- 15 x 7, with a door
room("wide", "grey banner", function(R)
    R.box(1, 1, 2, 1, 4, 6, "cobble") R.box(2, 1, 3, 2, 1, 5, "stairs_cobble", 3)
    R.set(2, 3, 4, "banner_gray", 1)
    R.box(3, 1, 4, 13, 1, 4, "carpet_red")
end)
room("wide", "wheat farm", function(R)
    R.box(2, 0, 2, 9, 0, 6, "farmland_wet")
    R.box(2, 1, 2, 9, 1, 6, "wheat_7")
    R.box(2, 0, 4, 9, 0, 4, "water") R.box(2, 1, 4, 9, 1, 4, "air")
    table_at(R, 13, 2) chair(R, 12, 2, 3)
    R.torches()
end)
room("wide", "forge", function(R)
    for _, x in ipairs({ 4, 8, 12 }) do
        R.box(x, 1, 1, x, 4, 1, "polished_andesite") R.box(x, 1, 7, x, 4, 7, "polished_andesite")
        R.box(x, 5, 1, x, 5, 7, "polished_andesite")
    end
    R.set(2, 1, 3, "anvil")
    R.box(1, 1, 5, 2, 1, 7, "cobble") R.set(1, 1, 6, "lava") R.box(3, 1, 5, 3, 1, 7, "iron_bars")
end)
room("wide", "sapling farm", function(R)
    for _, z in ipairs({ 1, 7 }) do
        R.box(1, 0, z, 12, 0, z, "dirt") R.box(1, 1, z, 12, 1, z, "dark_oak_sapling")
        R.box(1, 3, z, 12, 3, z, "dirt") R.box(1, 4, z, 12, 4, z, "dark_oak_sapling")
    end
    R.mark(1, 1, 4, "mansion_saplings", 1)
    R.torches()
end)
room("wide", "wool room", function(R)
    for x = 1, 10 do for z = 1, 7 do
        local h = R.roll(x, z, 4) - 1
        if h > 0 then R.box(x, 1, z, x, h, z, ({ "wool_blue", "wool_light_blue", "wool_cyan" })[R.roll(z, x, 3)]) end
    end end
    R.guard(12, 4)
end)
room("wide", "tree chopping", function(R)
    tree(R, 5, 4)
    R.mark(1, 1, 1, "mansion_axe", 1)
    R.set(8, 1, 3, "dark_oak_log", 1) R.set(9, 1, 3, "dark_oak_log", 1)
end)
room("wide", "mushroom farm", function(R)
    R.box(2, 0, 2, 9, 0, 6, "dirt")
    for x = 2, 9 do for z = 2, 6, 2 do R.set(x, 1, z, (x % 2 == 0) and "mushroom_brown" or "mushroom_red") end end
    table_at(R, 13, 6) chair(R, 12, 6, 3) R.chest(1, 1, 1, 2, "empty")
end)
room("wide", "two-storey farm", function(R)
    R.box(2, 0, 2, 9, 0, 6, "farmland_wet") R.box(2, 0, 4, 9, 0, 4, "water")
    for x = 2, 9, 2 do R.set(x, 1, 2, "pumpkin") R.set(x, 1, 6, "pumpkin") end
    R.box(2, 3, 1, 9, 3, 2, "planks") for x = 3, 9, 2 do R.set(x, 4, 1, "melon") end
    R.guard(12, 4) R.torches()
end)
room("wide", "storage", function(R)
    for x = 2, 11, 3 do R.chest(x, 1, 1, 2, "empty") R.chest(x, 1, 7, 0, "empty")
        R.box(x + 1, 1, 1, x + 1, 3, 1, "dark_oak_planks") R.box(x + 1, 1, 7, x + 1, 3, 7, "dark_oak_planks") end
    R.guard(7, 4)
end)
room("wide", "lever jail", function(R)
    jail(R, 1, 1, 7, 7)
    R.box(7, 1, 4, 7, 2, 4, "iron_bars") R.set(7, 1, 4, "iron_door_bottom", 3) R.set(7, 2, 4, "iron_door_top", 11)
    R.set(8, 1, 3, "cobble") R.set(8, 2, 3, "lever_off")
    R.set(3, 1, 3, "carpet_brown")
end)
room("wide", "small jail", function(R)
    jail(R, 1, 2, 6, 6)
    R.set(2, 1, 3, "cauldron") R.set(3, 1, 4, "carpet_brown")
    chair(R, 9, 2, 3) table_at(R, 10, 2)
    R.guard(11, 5)
end)
room("wide", "winding stair", function(R)
    R.box(2, 1, 2, 6, 5, 6, "cobble") R.box(3, 1, 3, 5, 5, 5, "air")
    R.set(4, 1, 4, "cobble") R.box(4, 2, 4, 4, 4, 4, "cobble")
    R.box(6, 1, 4, 6, 2, 4, "air")
    R.chest(3, 4, 3, 2)
    R.box(3, 3, 3, 3, 3, 3, "cobble_slab") R.set(3, 1, 5, "stairs_cobble", 0) R.set(3, 2, 4, "stairs_cobble", 0)
end)
room("wide", "illager head", function(R) R.turned_head(1, 2, 4) end)
room("wide", "medium dining", function(R)
    for x = 4, 10 do table_at(R, x, 4, "carpet_red") if x % 2 == 0 then chair(R, x, 3, 0) chair(R, x, 5, 2) end end
    pot(R, 1, 1, 1, "poppy")
end)
room("wide", "double bedroom", function(R)
    bed(R, 1, 2) bed(R, 1, 6)
    table_at(R, 6, 4) pot(R, 1, 1, 4, "dandelion")
end)
room("wide", "triple bedroom", function(R)
    for _, z in ipairs({ 1, 4, 7 }) do bed(R, 1, z) end
    table_at(R, 9, 1) chair(R, 8, 1, 3)
    R.guard(5, 2) R.guard(5, 4) R.guard(5, 6)
end)
room("wide", "library", function(R)
    shelves(R, 1, 1, 12, 1) shelves(R, 1, 7, 12, 7)
    table_at(R, 7, 4, "carpet_green") chair(R, 6, 4, 3, "stairs_dark_oak") chair(R, 8, 4, 1, "stairs_dark_oak")
end)
room("wide", "master bedroom", function(R)
    bed(R, 2, 3) bed(R, 2, 4)
    for _, x in ipairs({ 1, 4 }) do for _, z in ipairs({ 2, 5 }) do R.box(x, 1, z, x, 3, z, "dark_oak_fence") end end
    R.box(1, 4, 2, 4, 4, 5, "dark_oak_slab")
    R.set(14, 3, 2, "banner_gray", 3) R.set(14, 3, 6, "banner_gray", 3)
    R.chest(1, 1, 7, 0)
end)
room("wide", "loft bedroom", function(R)
    R.box(1, 3, 1, 5, 3, 7, "planks")
    R.box(6, 1, 1, 6, 3, 1, "ladder", 1)
    bed(R, 1, 2)
    R.box(1, 4, 6, 2, 5, 6, "planks") R.chest(1, 4, 7, 0)
    R.set(4, 1, 6, "dark_oak_door_bottom", 0) R.set(4, 2, 6, "dark_oak_door_top", 8)
end)
room("wide", "ritual", function(R)
    R.box(4, 1, 2, 8, 1, 6, "cobble") R.box(5, 2, 3, 7, 2, 5, "cobble_slab")
    R.box(6, 2, 4, 6, 3, 4, "cobble") R.set(6, 4, 4, "carpet_black")
    for _, x in ipairs({ 4, 8 }) do for _, z in ipairs({ 2, 6 }) do R.set(x, 2, z, "torch") end end
    R.summoner(11, 4)
end)
room("wide", "cat statue", function(R)
    R.box(4, 1, 3, 6, 2, 5, "wool_black") R.box(7, 2, 3, 8, 3, 5, "wool_black")
    R.set(7, 4, 3, "wool_black") R.set(7, 4, 5, "wool_black")
    R.set(8, 3, 3, "wool_lime") R.set(8, 3, 5, "wool_lime") R.box(2, 1, 4, 3, 1, 4, "wool_black")
end)
room("wide", "chicken statue", function(R)
    R.set(5, 1, 3, "wool_yellow") R.set(5, 1, 5, "wool_yellow")
    R.box(4, 2, 3, 6, 3, 5, "wool_white") R.box(7, 3, 4, 7, 5, 4, "wool_white")
    R.set(8, 4, 4, "wool_orange") R.set(8, 3, 4, "wool_red")
end)

-- 15 x 7, no way in
room("secret", "clean chest", function(R)
    for _, x in ipairs({ 2, 6 }) do for _, z in ipairs({ 2, 6 }) do R.set(x, 1, z, "dark_oak_fence") R.set(x, 2, z, "torch") end end
    R.chest(4, 1, 4, 2)
end)
room("secret", "false portal", function(R)
    R.box(2, 1, 2, 6, 1, 6, "wool_orange")
    for x = 2, 6 do R.set(x, 3, 2, "wool_green") R.set(x, 3, 6, "wool_green") end
    for z = 3, 5 do R.set(2, 3, z, "wool_green") R.set(6, 3, z, "wool_green") end
    R.mark(1, 1, 1, "mansion_pearls", 1)
end)
room("secret", "attic", function(R)
    R.box(1, 3, 1, 7, 3, 7, "dark_oak_planks")
    R.set(1, 3, 1, "air") R.box(1, 1, 1, 1, 2, 1, "ladder", 1)
    R.chest(7, 4, 7, 3) R.box(6, 4, 1, 7, 5, 2, "cobweb")
end)

-- 15 x 15
room("big", "great jail", function(R)
    jail(R, 1, 1, 5, 7) jail(R, 1, 9, 6, 15) jail(R, 8, 1, 12, 5) jail(R, 8, 11, 11, 15)
    R.guard(9, 8)
    R.torches()
end)
room("big", "great storage", function(R)
    for z = 2, 14, 4 do for x = 2, 12, 2 do R.chest(x, 1, z, 2, "empty") R.chest(x + 1, 1, z, 2, "empty") end
        R.box(2, 2, z, 13, 2, z, "dark_oak_slab") end
    R.guard(14, 8)
    R.torches()
end)
room("big", "illager statue", function(R)
    R.box(3, 1, 5, 5, 4, 11, "wool_black")
    R.box(3, 5, 6, 5, 5, 10, "wool_gray")
    R.box(6, 2, 4, 7, 3, 5, "wool_black") R.box(6, 2, 11, 7, 3, 12, "wool_black")
    R.box(8, 2, 4, 8, 3, 5, "wool_light_gray") R.box(8, 2, 11, 8, 3, 12, "wool_light_gray")
    R.set(8, 4, 4, "diamond_block")
    R.summoner(11, 8)
    R.torches()
end)
room("big", "nature room", function(R)
    R.box(1, 1, 1, 5, 1, 5, "andesite") R.box(2, 1, 2, 4, 1, 4, "water")
    tree(R, 11, 11)
    R.box(8, 0, 2, 12, 0, 4, "dirt")
    for x = 8, 12 do R.set(x, 1, 3, x % 2 == 0 and "poppy" or "dandelion") end
    R.torches()
end)
room("big", "great dining hall", function(R)
    for _, z in ipairs({ 3, 8, 13 }) do
        for x = 4, 6 do table_at(R, x, z, "carpet_red") chair(R, x, z - 1, 0) chair(R, x, z + 1, 2) end
    end
    R.box(9, 4, 7, 9, 5, 9, "dark_oak_fence") R.set(9, 3, 8, "torch")
    R.chest(1, 1, 1, 2) R.guard(11, 4) R.summoner(11, 12)
    R.torches()
end)
room("big", "conference", function(R)
    R.box(3, 1, 3, 3, 1, 13, "dark_oak_slab") R.box(4, 1, 3, 9, 1, 3, "dark_oak_slab") R.box(4, 1, 13, 9, 1, 13, "dark_oak_slab")
    for z = 4, 12, 2 do chair(R, 2, z, 3) end
    for x = 4, 8, 2 do chair(R, x, 2, 0) chair(R, x, 14, 2) end
    pot(R, 3, 2, 8, "poppy")
    for _, z in ipairs({ 5, 11 }) do R.set(7, 5, z, "dark_oak_fence") R.set(7, 4, z, "torch") end
    R.summoner(7, 8) R.guard(11, 8)
    R.torches()
end)
room("big", "great library", function(R)
    for _, z in ipairs({ 2, 8, 14 }) do shelves(R, 1, z, 9, z) end
    for _, z in ipairs({ 4, 8, 12 }) do chair(R, 13, z, 1, "stairs_dark_oak") end
    R.chest(1, 1, 1, 2) R.summoner(5, 5) R.guard(5, 11)
    R.torches()
end)
room("big", "map room", function(R)
    R.box(4, 1, 4, 11, 1, 12, "dark_oak_planks")
    for x = 4, 11 do for z = 4, 12 do
        R.set(x, 2, z, ({ "carpet_green", "carpet_lime", "carpet_green", "carpet_blue" })[R.roll(x, z, 4)])
    end end
    R.guard(13, 8)
    R.torches()
end)
room("big", "arena", function(R)
    R.box(3, 1, 3, 13, 1, 13, "stone_slab")
    for i = 3, 13 do R.set(i, 2, 3, "dark_oak_fence") R.set(i, 2, 13, "dark_oak_fence") R.set(3, 2, i, "dark_oak_fence")
        if i < 7 or i > 9 then R.set(13, 2, i, "dark_oak_fence") end end
    R.guard(8, 6) R.guard(8, 10)
    R.torches()
end)
room("big", "lava room", function(R)
    R.box(5, 1, 5, 11, 1, 11, "obsidian") R.box(5, 5, 5, 11, 5, 11, "obsidian")
    R.box(6, 2, 6, 10, 4, 10, "glass") R.box(7, 2, 7, 9, 3, 9, "lava")
end)

mcl.mansion_rooms = rooms

-- ---- where one stands ----
local sites, seed = {}, nil
local function site(rx, rz)
    if seed ~= terrain.seed() then sites, seed = {}, terrain.seed() end
    local key = rx .. "," .. rz
    local s = sites[key]
    if s ~= nil then return s or nil end
    sites[key] = false
    local r = S.stream(rx, rz, 1111)
    local edge = W // 2 + 16
    for _ = 1, 40 do
        local x = rx * SPACING + edge + r(0, SPACING - 2 * edge)
        local z = rz * SPACING + edge + r(0, SPACING - 2 * edge)
        local here = BIOMES[terrain.biome(x, z)]
        for _, d in ipairs({ { -16, -16 }, { 16, -16 }, { -16, 16 }, { 16, 16 } }) do
            here = here and BIOMES[terrain.biome(x + d[1], z + d[2])]
        end
        if here then
            local sum, n, low = 0, 0, 999
            for dx = -20, 20, 10 do
                for dz = -20, 20, 10 do
                    local y = terrain.height(x + dx, z + dz)
                    sum, n, low = sum + y, n + 1, min(low, y)
                end
            end
            if low > SEA - 4 then
                sites[key] = { x, z, max(SEA + 1, floor(sum / n + 0.5)), r(0, 3) }
                return sites[key]
            end
        end
    end
end

local function turned(du, dv, r)
    if r == 0 then return du, dv elseif r == 1 then return -dv, du elseif r == 2 then return -du, -dv end
    return dv, -du
end
local DOORS_TURN = { door = true, bed = true }

local function make_at(x0, z0, y0, r, rnd)
    local P = S.plan()
    P.centre = { x0, y0, z0 }
    local function world(u, v)
        local du, dv = turned(u - W // 2, v - D // 2, r)
        return x0 + du, z0 + dv
    end
    -- meta of a block turned with the building
    local function meta_for(block, meta)
        if not meta then return nil end
        if block:find("_log$") then if r % 2 == 1 and (meta == 1 or meta == 2) then return 3 - meta end return meta end
        if block == "spawner" or block:find("wheat") then return meta end
        if block:find("door_") then return (meta + r) % 4 + (meta & 8) end
        if block:find("stairs") then return (meta + r) % 4 + (meta & 4) end
        return (meta + r) % 4 + meta - meta % 4
    end
    -- a box in the building's own coordinates; y counts from the ground floor
    local function box(u1, y1, v1, u2, y2, v2, block, meta, where, chance)
        local x1, z1 = world(u1, v1)
        local x2, z2 = world(u2, v2)
        meta = meta_for(block, meta)
        P.box(x1, y0 + y1, z1, x2, y0 + y2, z2, block,
              (meta or where or chance) and { meta = meta, where = where, chance = chance, salt = 1117 } or nil)
    end
    local function set(u, y, v, block, meta) box(u, y, v, u, y, v, block, meta) end

    -- the foundation, and the hill taken away from inside it
    box(0, -6, 0, W - 1, -1, D - 1, "cobble", nil, "air")
    box(0, 0, 0, W - 1, 3 * H + 6, D - 1, "air")
    -- storeys: rows of cells the floor covers
    local STOREY = { { 0, ROWS - 1 }, { 0, ROWS - 1 }, { 1, ROWS - 2 } }
    for level, rows in ipairs(STOREY) do
        local y = (level - 1) * H
        local v1, v2 = rows[1] * CELL, (rows[2] + 1) * CELL
        box(0, y, v1, W - 1, y, v2, "birch_planks")
        box(0, y + H, v1, W - 1, y + H, v2, "dark_oak_planks")
        -- outer walls: planks between log posts, a window in each cell
        for _, u in ipairs({ 0, W - 1 }) do
            box(u, y, v1, u, y + H - 1, v2, "dark_oak_planks")
            for v = v1, v2, CELL do box(u, y, v, u, y + H, v, "dark_oak_log") end
            for v = v1, v2 - CELL, CELL do box(u, y + 2, v + 3, u, y + 3, v + 5, "glass_pane") end
        end
        for _, v in ipairs({ v1, v2 }) do
            box(0, y, v, W - 1, y + H - 1, v, "dark_oak_planks")
            for u = 0, W - 1, CELL do box(u, y, v, u, y + H, v, "dark_oak_log") end
            for u = 0, W - 1 - CELL, CELL do box(u + 3, y + 2, v, u + 5, y + 3, v, "glass_pane") end
        end
        box(0, y + H, v1, W - 1, y + H, v1, "dark_oak_log", 1)
        box(0, y + H, v2, W - 1, y + H, v2, "dark_oak_log", 1)
    end
    box(1, -1, 1, W - 2, -1, D - 2, "cobble")

    -- the hallway down the middle: its walls, a red runner, light
    local hall1, hall2 = 2 * CELL, 3 * CELL
    for level, rows in ipairs(STOREY) do
        local y = (level - 1) * H
        local v1, v2 = rows[1] * CELL, (rows[2] + 1) * CELL
        box(hall1, y + 1, v1 + 1, hall1, y + H - 1, v2 - 1, "dark_oak_planks")
        box(hall2, y + 1, v1 + 1, hall2, y + H - 1, v2 - 1, "dark_oak_planks")
        box(hall1 + 4, y + 1, v1 + 1, hall1 + 4, y + 1, v2 - 1, "carpet_red")
        for v = v1 + 4, v2, CELL do
            set(hall1 + 1, y + 3, v, "torch_wall", 1)
            set(hall2 - 1, y + 3, v, "torch_wall", 3)
        end
    end

    -- ---- the rooms ----
    local used = {}
    local function level_of(y) return y // H end
    local function pick(kind)
        local list, best = rooms[kind], nil
        for _ = 1, 8 do                                      -- (seldom the same room twice)
            local c = list[rnd(1, #list)]
            if not best or (used[c] or 0) < (used[best] or 0) then best = c end
        end
        used[best] = (used[best] or 0) + 1
        return best
    end
    local function draw(def, u0, y, v0, w, d, mirror)
        local R = { w = w, d = d }
        local function mx(x) return mirror and (w + 1 - x) or x end
        local function mf(block, f)
            if f and mirror and (f % 4 == 1 or f % 4 == 3) and not block:find("_log$") and block ~= "spawner" then
                return f - f % 4 + (f % 4 + 2) % 4
            end
            return f
        end
        function R.box(x1, y1, z1, x2, y2, z2, block, meta, where, chance)
            if type(meta) == "table" then meta = meta.meta end
            box(u0 + mx(x1), y + y1, v0 + z1, u0 + mx(x2), y + y2, v0 + z2, block, mf(block, meta), where, chance)
        end
        function R.set(x, ry, z, block, meta) R.box(x, ry, z, x, ry, z, block, meta) end
        function R.chest(x, ry, z, f, kind) R.set(x, ry, z, kind == "empty" and "chest" or "loot_mansion", f) end
        function R.mark(x, ry, z, name, f) R.set(x, ry, z, name, f) end
        function R.guard(x, z) R.set(x, 1, z, "vindicator_mark") end
        function R.summoner(x, z) R.set(x, 1, z, level_of(y) > 0 and "evoker_mark" or "vindicator_mark") end
        function R.roll(a, b, n) return 1 + (a * 7 + b * 13 + u0 + v0) % n end
        function R.torches()
            for _, x in ipairs({ 1, w }) do for _, z in ipairs({ 2, d - 1 }) do R.set(x, 4, z, "torch_wall", x == 1 and 1 or 3) end end
        end
        function R.turned_head(x, ry, z)                     -- a face on the far wall, seen from the door
            R.box(x, ry, z - 2, x, ry + 2, z + 2, "wool_gray")
            R.set(x, ry + 1, z - 1, "wool_green") R.set(x, ry + 1, z + 1, "wool_green")
            R.box(x, ry + 2, z - 1, x, ry + 2, z + 1, "wool_black")
            R.box(x + 1, ry, z, x + 1, ry + 1, z, "wool_light_gray")
        end
        def.draw(R)
    end
    local function door(u, y, v, f)
        set(u, y + 1, v, "dark_oak_door_bottom", f)
        set(u, y + 2, v, "dark_oak_door_top", f + 8)
    end
    for level, rows in ipairs(STOREY) do
        local y = (level - 1) * H
        for _, side in ipairs({ { u = 0, door = hall1, mirror = false, f = 1 }, { u = 3 * CELL, door = hall2, mirror = true, f = 3 } }) do
            local row = rows[1]
            while row <= rows[2] do
                local v0 = row * CELL
                local roll = rnd(1, 10)
                if roll <= 3 and row < rows[2] then                      -- two cells by two
                    draw(pick("big"), side.u, y, v0, 15, 15, side.mirror)
                    door(side.door, y, v0 + 4, side.f) door(side.door, y, v0 + 12, side.f)
                    if row + 2 <= rows[2] then box(side.u + 1, y + 1, v0 + 2 * CELL, side.u + 2 * CELL - 1, y + H - 1, v0 + 2 * CELL, "dark_oak_planks") end
                    row = row + 2
                else
                    if row < rows[2] then
                        box(side.u + 1, y + 1, v0 + CELL, side.u + 2 * CELL - 1, y + H - 1, v0 + CELL, "dark_oak_planks")
                    end
                    if roll <= 7 then                                     -- two cells wide
                        draw(pick("wide"), side.u, y, v0, 15, 7, side.mirror)
                    else                                                  -- one with a door, one with none behind it
                        box(side.u + CELL, y + 1, v0 + 1, side.u + CELL, y + H - 1, v0 + 7, "dark_oak_planks")
                        local near, far = side.mirror and side.u or side.u + CELL, side.mirror and side.u + CELL or side.u
                        draw(pick("small"), near, y, v0, 7, 7, side.mirror)
                        draw(pick("secret"), far, y, v0, 7, 7, side.mirror)
                    end
                    door(side.door, y, v0 + 4, side.f)
                    row = row + 1
                end
            end
        end
    end

    -- ---- the stairs: in the entrance hall up to the second floor, further along up to the third ----
    local function flight(u1, u2, y, v1)
        box(u1, y + H, v1, u2, y + H, v1 + H - 2, "air")
        for i = 0, H - 1 do
            box(u1, y + 1 + i, v1 + i, u2, y + 1 + i, v1 + i, "stairs_dark_oak", 2)
            if i > 0 then box(u1, y + 1, v1 + i, u2, y + i, v1 + i, "dark_oak_planks") end
        end
    end
    flight(hall1 + 1, hall1 + 2, 0, 3)
    flight(hall2 - 2, hall2 - 1, H, 2 * CELL + 1)

    -- ---- Mineclonia: an illusioner keeps the top floor's hallway ----
    set(hall1 + 4, 2 * H + 1, 2 * CELL + 4, "illusioner_mark")

    -- ---- the front door and the steps up to it ----
    local mid = hall1 + 4
    box(mid - 1, 1, 0, mid + 1, 3, 0, "air")
    set(mid - 1, 1, 0, "dark_oak_log") set(mid - 1, 2, 0, "dark_oak_log") set(mid - 1, 3, 0, "dark_oak_log")
    door(mid, 0, 0, 2)
    door(mid + 1, 0, 0, 18)
    box(mid - 1, 4, 0, mid + 1, 4, 0, "dark_oak_log", 1)
    box(mid + 2, 1, 0, mid + 2, 3, 0, "dark_oak_log")
    for i = 1, 6 do
        box(mid - 1, 1 - i, -i, mid + 2, 1 - i, -i, "stairs_cobble", 2)
        box(mid - 1, 1 - i + 1, -i, mid + 2, 4, -i, "air")
        box(mid - 1, -6, -i, mid + 2, -i, -i, "cobble", nil, "air")
    end

    -- ---- the roofs: over the two ends of the second floor, and over the third ----
    local function roof(v1, v2, y)
        for i = 0, 2 do
            local u1, u2, a, b = i, W - 1 - i, v1 + i, v2 - i
            box(u1, y + i, a, u2, y + i, a, "stairs_dark_oak", 2)
            box(u1, y + i, b, u2, y + i, b, "stairs_dark_oak", 0)
            box(u1, y + i, a + 1, u1, y + i, b - 1, "stairs_dark_oak", 1)
            box(u2, y + i, a + 1, u2, y + i, b - 1, "stairs_dark_oak", 3)
            box(u1 + 1, y + i, a + 1, u2 - 1, y + i, b - 1, i == 2 and "dark_oak_planks" or "air")
        end
    end
    roof(0, CELL - 1, 2 * H + 1)
    roof(D - CELL, D - 1, 2 * H + 1)
    roof(CELL, D - CELL - 1, 3 * H + 1)
    return P
end
mcl.make_mansion = make_at

local function make(rx, rz)
    local s = site(rx, rz)
    if not s then return false end
    local x, z, y0, r = table.unpack(s)
    return make_at(x, z, y0, r, S.stream(rx, rz, 1113))
end

mcl.structure_names = mcl.structure_names or {}
mcl.structure_names.mansion = true
S.add({ key = "mansion@", size = SPACING, reach = D // 2 + 8, make = make, names = { "mansion" },
    clearing = function(x, z)
        local s = site(x // SPACING, z // SPACING)
        return s ~= nil and abs(x - s[1]) <= W // 2 + 8 and abs(z - s[2]) <= D // 2 + 8
    end })

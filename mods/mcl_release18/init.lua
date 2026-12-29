-- 1.8: granite, diorite and andesite, slime blocks, barriers, prismarine, sea lanterns, sponges that fill, red
-- sandstone, and the new food and drops. (Doors and fences of every wood are with the doors and fences; banners,
-- armor stands and the new creatures have mods of their own.)
local furnaces = require("furnaces")
local loot = loot or require("loot")

local function block(name, texture, def) engine.register_block(name, 1, 1, 1, texture, nil, def) end
local function stone(description, hardness, extra)
    local def = { description = description, hardness = hardness or 1.5, tool = "pickaxe", needs_tool = true, groups = { stone = 1 } }
    for k, v in pairs(extra or {}) do def[k] = v end
    return def
end

-- ---- three more stones ----
local building = {}
for _, s in ipairs({ { "granite", "Granite" }, { "diorite", "Diorite" }, { "andesite", "Andesite" } }) do
    local name, polished = s[1], "polished_" .. s[1]
    block(name, "mcl_" .. name .. ".png", stone(s[2]))
    block(polished, "mcl_" .. polished .. ".png", stone("Polished " .. s[2]))
    mcl.shaped(polished, 4, { "ss", "ss" }, { s = name })
    building[#building + 1], building[#building + 2] = name, polished
end
mcl.shaped("diorite", 2, { "cq", "qc" }, { c = "cobble", q = "quartz" })
mcl.shapeless("granite", 1, { "diorite", "quartz" })
mcl.shapeless("andesite", 2, { "diorite", "cobble" })

-- ---- older blocks: new ways to make them ----
mcl.shaped("chiseled_stone_bricks", 1, { "s", "s" }, { s = "stone_brick_slab" })
mcl.shapeless("mossy_cobble", 1, { "cobble", "vine" })
mcl.shapeless("mossy_stone_bricks", 1, { "stone_bricks", "vine" })
mcl.shaped("coarse_dirt", 4, { "dg", "gd" }, { d = "dirt", g = "gravel" })

-- ---- slime block: things bounce on it (the engine's `bounce`), and walking on it is slow ----
block("slime_block", "mcl_slime_block.png", { description = "Slime Block", hardness = 0, transparent = true,
    bounce = 0.8 })
mcl.shaped("slime_block", 1, { "sss", "sss", "sss" }, { s = "slime_ball" })
mcl.shaped("slime_ball", 9, { "b" }, { b = "slime_block" })

-- ---- barrier: solid and unseen; only for creative players, who see it while holding one ----
block("barrier", "mcl_barrier_block.png", { description = "Barrier", hardness = -1, transparent = true, cutout = true,
    drops = "", inventory_image = "mcl_barrier.png", placeable = true })
local look_again = 0
local previous_update = on_update
function on_update(dt, ...)
    look_again = look_again - dt
    if look_again <= 0 and mcl.playing() and not (engine.is_server and engine.is_server()) then
        look_again = 0.9
        if engine.is_creative() and hotbar.get_slot(hotbar.get_active_slot()) == "barrier" and particles and particles.spawn then
            local px, py, pz = engine.get_player_position()
            px, py, pz = math.floor(px), math.floor(py) + 1, math.floor(pz)
            for dx = -7, 7 do for dy = -4, 4 do for dz = -7, 7 do
                if engine.get_block_name(px + dx, py + dy, pz + dz) == "barrier" then
                    particles.spawn({ pos = { px + dx + 0.5, py + dy + 0.5, pz + dz + 0.5 }, texture = "mcl_barrier.png",
                        amount = 1, velocity = { 0, 0, 0 }, gravity = 0, life = 1.0, size = 0.55, collide = false })
                end
            end end end
        end
    end
    if previous_update then return previous_update(dt, ...) end
end

-- ---- prismarine and the sea lantern ----
mcl.item("prismarine_shard", "Prismarine Shard", "mcl_prismarine_shard.png")
mcl.item("prismarine_crystals", "Prismarine Crystals", "mcl_prismarine_crystals.png")
block("prismarine", "mcl_prismarine.png", stone("Prismarine", 1.5, { animation = { frame_time = 5 } }))
block("prismarine_bricks", "mcl_prismarine_bricks.png", stone("Prismarine Bricks"))
block("dark_prismarine", "mcl_dark_prismarine.png", stone("Dark Prismarine"))
block("sea_lantern", "mcl_sea_lantern.png", { description = "Sea Lantern", hardness = 0.3, light = 15,
    light_color = "#cfeee6", animation = { frame_time = 0.5 }, drops = { { "prismarine_crystals", 2, 3 } } })
mcl.shaped("prismarine", 1, { "ss", "ss" }, { s = "prismarine_shard" })
mcl.shaped("prismarine_bricks", 1, { "sss", "sss", "sss" }, { s = "prismarine_shard" })
mcl.shaped("dark_prismarine", 1, { "sss", "sks", "sss" }, { s = "prismarine_shard", k = "black_dye" })
mcl.shaped("sea_lantern", 1, { "scs", "ccc", "scs" }, { s = "prismarine_shard", c = "prismarine_crystals" })

-- ---- sponges drink, and are then wet until smelted ----
block("wet_sponge", "mcl_wet_sponge.png", { description = "Wet Sponge", hardness = 0.6 })
furnaces.register_recipe({ input = "wet_sponge", output = "sponge", time = 10 })
local function water(n) return n == "water" or n == "flowing_water" end
local SIDES = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
-- drinks the water that touches it, and the water joined to that: up to 65 blocks, no more than 6 steps away
function mcl.soak_sponge(x, y, z)
    if engine.get_block_name(x, y, z) ~= "sponge" then return end
    local queue, seen, drunk = { { x, y, z, 0 } }, {}, 0
    local i = 1
    while i <= #queue and drunk < 65 do
        local c = queue[i]
        i = i + 1
        for _, s in ipairs(SIDES) do
            local nx, ny, nz = c[1] + s[1], c[2] + s[2], c[3] + s[3]
            local k = nx .. "," .. ny .. "," .. nz
            if not seen[k] and drunk < 65 and water(engine.get_block_name(nx, ny, nz)) then
                seen[k] = true
                engine.set_block(nx, ny, nz, "air")
                drunk = drunk + 1
                if c[4] < 6 then queue[#queue + 1] = { nx, ny, nz, c[4] + 1 } end
            end
        end
    end
    if drunk > 0 then engine.set_block(x, y, z, "wet_sponge") end
    return drunk
end

-- ---- red sandstone ----
local red = { top = "mcl_red_sandstone_top.png", bottom = "mcl_red_sandstone_bottom.png", sides = "mcl_red_sandstone.png" }
local function banded(side) return { top = "mcl_red_sandstone_top.png", bottom = "mcl_red_sandstone_top.png", sides = side } end
block("red_sandstone", red, stone("Red Sandstone", 0.8))
block("chiseled_red_sandstone", banded("mcl_chiseled_red_sandstone.png"), stone("Chiseled Red Sandstone", 0.8))
block("smooth_red_sandstone", banded("mcl_cut_red_sandstone.png"), stone("Smooth Red Sandstone", 0.8))
block("red_sandstone_slab", red, stone("Red Sandstone Slab", 2, { pattern = "slab", transparent = true, groups = {} }))
mcl.slabs.red_sandstone_slab = true
block("stairs_red_sandstone", red, stone("Red Sandstone Stairs", 0.8, { pattern = "stairs", groups = {} }))
mcl.shaped("red_sandstone", 1, { "ss", "ss" }, { s = "red_sand" })
mcl.shaped("smooth_red_sandstone", 4, { "ss", "ss" }, { s = "red_sandstone" })
mcl.shaped("chiseled_red_sandstone", 1, { "s", "s" }, { s = "red_sandstone_slab" })
mcl.shaped("red_sandstone_slab", 6, { "sss" }, { s = "red_sandstone" })
mcl.shaped("stairs_red_sandstone", 4, { "x  ", "xx ", "xxx" }, { x = "red_sandstone" })

-- ---- mutton, rabbit and stew ----
for _, f in ipairs({ { "mutton", "Raw Mutton" }, { "cooked_mutton", "Cooked Mutton" }, { "rabbit", "Raw Rabbit" },
                     { "cooked_rabbit", "Cooked Rabbit" }, { "rabbit_foot", "Rabbit's Foot" }, { "rabbit_hide", "Rabbit Hide" },
                     { "rabbit_stew", "Rabbit Stew" } }) do
    mcl.item(f[1], f[2], "mcl_" .. f[1] .. ".png")
end
mcl.stack_size.rabbit_stew = 1
furnaces.register_recipe({ input = "mutton", output = "cooked_mutton", time = 10 })
furnaces.register_recipe({ input = "rabbit", output = "cooked_rabbit", time = 10 })
mcl.shaped("leather", 1, { "hh", "hh" }, { h = "rabbit_hide" })
for _, m in ipairs({ "mushroom_brown", "mushroom_red" }) do
    mcl.shaped("rabbit_stew", 1, { " r ", "cpm", " b " },
        { r = "cooked_rabbit", c = "carrot", p = "baked_potato", m = m, b = "bowl" })
end

registry.on_mods_loaded(function()
    for _, n in ipairs({ "chiseled_red_sandstone", "red_sandstone", "smooth_red_sandstone", "red_sandstone_slab",
                         "stairs_red_sandstone", "prismarine", "prismarine_bricks", "dark_prismarine", "sea_lantern",
                         "slime_block" }) do building[#building + 1] = n end
    for _, w in ipairs({ "birch", "spruce", "jungle", "acacia", "dark_oak" }) do building[#building + 1] = w .. "_door" end
    for _, w in ipairs({ "jungle", "acacia", "dark_oak" }) do
        building[#building + 1], building[#building + 2] = w .. "_fence", w .. "_fence_gate"
    end
    building[#building + 1], building[#building + 2] = "iron_trapdoor", "wet_sponge"
    mcl.creative_add("Building Blocks", building)
    mcl.creative_add("Natural Blocks", { "granite", "diorite", "andesite" })
    mcl.creative_add("Functional Blocks", { "barrier" })
    mcl.creative_add("Ingredients", { "prismarine_shard", "prismarine_crystals", "rabbit_foot", "rabbit_hide" })
    mcl.creative_add("Food & Drinks", { "mutton", "cooked_mutton", "rabbit", "cooked_rabbit", "rabbit_stew" })
end)

-- a wet sponge dried over a fire with an empty bucket waiting in the fuel slot leaves its water in it
require("furnaces").on_smelt(function(x, y, z, input)
    if input ~= "wet_sponge" then return end
    local box = require("containers").at(x, y, z)
    local item, count = box:stack("fuel", 1)
    if item == "bucket" and count == 1 then box:set_stack("fuel", 1, "water_bucket", 1) end
end)

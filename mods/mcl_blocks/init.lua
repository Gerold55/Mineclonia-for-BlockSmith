local furnaces = require("furnaces")

local function block(name, texture, def) engine.register_block(name, 1, 1, 1, texture, nil, def) end

-- ---- Classic: sponge and gold block ----
block("sponge", "mcl_sponge.png", { description = "Sponge", hardness = 0.6 })

-- (1.8) a sponge that touches water drinks it and turns wet (mcl_release18 says how)
local previous_placed = on_block_placed
function on_block_placed(x, y, z, name, ...)
    if name == "sponge" and mcl.soak_sponge then mcl.soak_sponge(x, y, z) end
    if previous_placed then return previous_placed(x, y, z, name, ...) end
end
engine.register_abm({ label = "sponges soak up water", nodenames = { "sponge" },
    neighbors = { "water", "flowing_water" }, interval = 1, chance = 1,
    action = function(x, y, z) if mcl.soak_sponge then mcl.soak_sponge(x, y, z) end end })

-- ---- metal blocks: nine of a thing, and back ----
for _, m in ipairs({ { "gold_block", "gold_ingot", "Block of Gold", 2 },
                     { "iron_block", "iron_ingot", "Block of Iron", 1 },
                     { "diamond_block", "diamond", "Block of Diamond", 2 } }) do
    block(m[1], "mcl_" .. m[1] .. ".png", { description = m[3], hardness = 5, tool = "pickaxe",
        needs_tool = true, harvest_level = m[4] })
    mcl.shaped(m[1], 1, { "xxx", "xxx", "xxx" }, { x = m[2] })
    mcl.shaped(m[2], 9, { "b" }, { b = m[1] })
end

-- ---- Infdev: bricks, clay, sandstone ----
mcl.item("clay_ball", "Clay Ball")
mcl.item("brick_item", "Brick", "mcl_brick.png")
block("bricks", "mcl_bricks.png", { description = "Bricks", hardness = 2, tool = "pickaxe", needs_tool = true })
block("clay", "mcl_clay.png", { description = "Clay", hardness = 0.6, tool = "shovel", drops = "" })
loot.add_entry("block:clay", { item = "clay_ball", count = 4 })
block("sandstone", { top = "mcl_sandstone_top.png", bottom = "mcl_sandstone_bottom.png", sides = "mcl_sandstone.png" },
    { description = "Sandstone", hardness = 0.8, tool = "pickaxe", needs_tool = true })
furnaces.register_recipe({ input = "clay_ball", output = "brick_item", time = 10 })
mcl.shaped("bricks", 1, { "bb", "bb" }, { b = "brick_item" })
mcl.shaped("clay", 1, { "cc", "cc" }, { c = "clay_ball" })
mcl.shaped("sandstone", 1, { "ss", "ss" }, { s = "sand" })

-- ---- stone bricks. (Mossy ones are made with vines, which come with glass panes and fence gates.) ----
for _, b in ipairs({ { "stone_bricks", "Stone Bricks" }, { "mossy_stone_bricks", "Mossy Stone Bricks" },
                     { "cracked_stone_bricks", "Cracked Stone Bricks" } }) do
    block(b[1], "mcl_" .. b[1] .. ".png", { description = b[2], hardness = 1.5, tool = "pickaxe", needs_tool = true,
        texture_variants = { "mcl_" .. b[1] .. "_2.png", "mcl_" .. b[1] .. "_3.png", "mcl_" .. b[1] .. "_4.png" } })
end
mcl.shaped("stone_bricks", 4, { "ss", "ss" }, { s = "stone" })
furnaces.register_recipe({ input = "stone_bricks", output = "cracked_stone_bricks", time = 10 })

-- ---- stairs ----
for _, s in ipairs({ { "stairs_wood", "planks", "Oak Stairs", "mcl_planks.png", "axe", 2 },
                     { "stairs_cobble", "cobble", "Cobblestone Stairs", "mcl_cobble.png", "pickaxe", 2 },
                     { "stairs_brick", "bricks", "Brick Stairs", "mcl_bricks.png", "pickaxe", 2 },
                     { "stairs_stone_brick", "stone_bricks", "Stone Brick Stairs", "mcl_stone_bricks.png", "pickaxe", 1.5 } }) do
    block(s[1], s[4], { description = s[3], pattern = "stairs", hardness = s[6], tool = s[5],
        needs_tool = s[5] == "pickaxe" })
    mcl.shaped(s[1], 4, { "x  ", "xx ", "xxx" }, { x = s[2] })
end

-- ---- slabs: half blocks; a second one on the same spot makes a whole block (the engine does that) ----
mcl.slabs = {}
local function sides(top, side) return { top = top, bottom = top, sides = side } end
for _, s in ipairs({
    { "stone_slab", "stone", "Smooth Stone Slab", sides("mcl_smooth_stone.png", "mcl_smooth_stone_side.png"), "pickaxe" },
    { "sandstone_slab", "sandstone", "Sandstone Slab",
      { top = "mcl_sandstone_top.png", bottom = "mcl_sandstone_bottom.png", sides = "mcl_sandstone.png" }, "pickaxe" },
    { "cobble_slab", "cobble", "Cobblestone Slab", "mcl_cobble.png", "pickaxe" },
    { "brick_slab", "bricks", "Brick Slab", "mcl_bricks.png", "pickaxe" },
    { "stone_brick_slab", "stone_bricks", "Stone Brick Slab", "mcl_stone_bricks.png", "pickaxe" },
    { "oak_slab", "planks", "Oak Slab", "mcl_planks.png", "axe" },
    { "birch_slab", "birch_planks", "Birch Slab", "mcl_birch_planks.png", "axe" },
    { "spruce_slab", "spruce_planks", "Spruce Slab", "mcl_spruce_planks.png", "axe" } }) do
    local name, from = s[1], s[2]
    block(name, s[4], { description = s[3], pattern = "slab", transparent = true, hardness = 2, tool = s[5],
        needs_tool = s[5] == "pickaxe" })
    mcl.slabs[name] = true
    mcl.shaped(name, 6, { "xxx" }, { x = from })
    if s[5] == "axe" then furnaces.register_fuel(name, 7.5) end
end

-- ---- cactus and sugar cane: they grow up to three high ----
block("cactus", { top = "mcl_cactus_top.png", bottom = "mcl_cactus_bottom.png", sides = "mcl_cactus_side.png" },
    { description = "Cactus", hardness = 0.4, transparent = true, cutout = true, hazard = true,
      -- Minecraft's cactus: the sides sit one pixel in, so the spines stick out instead of leaving slits
      model = "models/mcl_cactus.json", selection_box = { 0.0625, 0, 0.0625, 0.9375, 1, 0.9375 },
      collision_box = true })
engine.register_block("sugar_cane", 134, 190, 80, "mcl_sugar_cane_tinted.png", nil, {
    description = "Sugar Cane", inventory_image = "mcl_sugar_cane.png",
    tint = true, biome_tint = "grass",                     -- (1.7: the colour of its biome's grass)
    pattern = "plantlike", walkable = false, transparent = true, cutout = true, hardness = 0 })
for _, p in ipairs({ "cactus", "sugar_cane" }) do
    engine.register_random_tick({ label = p .. " grows", nodenames = { p }, action = function(x, y, z)
        if engine.get_block_name(x, y + 1, z) ~= "air" then return end
        if engine.get_block_name(x, y - 1, z) == p and engine.get_block_name(x, y - 2, z) == p then return end
        engine.set_block(x, y + 1, z, p)
    end })
    -- cut the bottom and the rest comes down with it
    engine.register_abm({ label = p .. " needs ground", nodenames = { p }, interval = 0.5, chance = 1,
        action = function(x, y, z)
            if engine.get_block_name(x, y - 1, z) == "air" then
                engine.set_block(x, y, z, "air")
                engine.drop_item(p, 1, x + 0.5, y + 0.3, z + 0.5)
            end
        end })
end

-- (1.9) lava beside a cactus, or water or lava on it, and it breaks
local function liquid(n) return n == "water" or n == "flowing_water" or n == "lava" or n == "flowing_lava" end
engine.register_abm({ label = "cactus and liquids", nodenames = { "cactus" }, interval = 0.5, chance = 1,
    action = function(x, y, z)
        local hit = liquid(engine.get_block_name(x, y + 1, z))
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local n = engine.get_block_name(x + d[1], y, z + d[2])
            hit = hit or n == "lava" or n == "flowing_lava"
        end
        if hit then
            engine.set_block(x, y, z, "air")
            engine.drop_item("cactus", 1, x + 0.5, y + 0.3, z + 0.5)
        end
    end })

-- ---- gravel sometimes holds flint ----
mcl.item("flint", "Flint")
loot.add_entry("block:gravel", { item = "flint", chance = 0.1 })

-- ---- buckets ----
mcl.item("bucket", "Bucket")
mcl.item("water_bucket", "Water Bucket")
mcl.item("lava_bucket", "Lava Bucket")
mcl.stack_size.bucket = 16
mcl.stack_size.water_bucket, mcl.stack_size.lava_bucket = 1, 1
mcl.shaped("bucket", 1, { "i i", " i " }, { i = "iron_ingot" })
-- (the engine guesses that anything with "lava" in its name glows: a bucket of it in your hand mustn't light the ground)
engine.override_block("lava_bucket", { light = 0 })
furnaces.register_fuel("lava_bucket", 1000, "bucket")          -- (1.3: the bucket stays)

-- swap one of the held item for another
local function swap_held(new)
    if engine.is_creative() then
        -- (1.16) scooping water in creative gives a bucket of it, if there is none about
        if new == "water_bucket" then
            for i = 1, 36 do if hotbar.get_slot(i) == new then return end end
            mcl.give(new, 1)
        end
        return
    end
    local slot = hotbar.get_active_slot()
    local name, count = hotbar.get_slot(slot)
    if count <= 1 then
        hotbar.set_slot(slot, new, 1)
    else
        hotbar.set_slot(slot, name, count - 1)
        if mcl.give(new, 1) > 0 then
            local x, y, z = engine.get_player_position()
            engine.drop_item(new, 1, x, y + 1, z)
        end
    end
end

function mcl.game_cmd.stewed()
    local name = hotbar.get_slot(hotbar.get_active_slot())
    if name == "bowl" then swap_held("mushroom_stew") end
end

function mcl.game_cmd.milked()
    local name = hotbar.get_slot(hotbar.get_active_slot())
    if name ~= "bucket" then return end
    if engine.is_creative() then                                -- (1.16)
        for i = 1, 36 do if hotbar.get_slot(i) == "milk_bucket" then return end end
        mcl.give("milk_bucket", 1)
    else swap_held("milk_bucket") end
end

engine.register_item_use("bucket", function(pointed)
    if mcl.cauldron_use and mcl.cauldron_use(pointed, "bucket") then return true end
    local f = pointed.fluid
    if not f or pointed.repeat_click then return false end
    local n = engine.get_block_name(f.x, f.y, f.z)
    if (n ~= "water" and n ~= "lava") or not engine.is_fluid_source(f.x, f.y, f.z) then return false end
    engine.set_block(f.x, f.y, f.z, "air")
    mcl.sound(n == "water" and "mcl_sounds_dug_water" or "default_place_node_lava", { f.x + 0.5, f.y + 0.5, f.z + 0.5 }, 0.8)
    swap_held(n .. "_bucket")
    engine.swing_hand()
    return true
end)
for _, liquid in ipairs({ "water", "lava" }) do
    engine.register_item_use(liquid .. "_bucket", function(pointed)
        if liquid == "water" and mcl.cauldron_use and mcl.cauldron_use(pointed, "water_bucket") then return true end
        local a, u = pointed.above, pointed.under
        if u and engine.get_block_name(u.x, u.y, u.z) == "snow_layer" then a = u end        -- (1.9)
        if not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
        if liquid == "water" and mcl.in_nether and mcl.in_nether() then      -- it boils away
            mcl.sound("fire_fire", { a.x + 0.5, a.y + 0.5, a.z + 0.5 }, 0.8)
        else
            engine.set_block(a.x, a.y, a.z, liquid)
            mcl.sound(liquid == "water" and "mcl_sounds_place_node_water" or "default_place_node_lava",
                      { a.x + 0.5, a.y + 0.5, a.z + 0.5 }, 0.8)
        end
        swap_held("bucket")
        engine.swing_hand()
        return true
    end)
end

-- 1.2: carved blocks (chiseled stone bricks are creative only, as then)
engine.register_block("chiseled_stone_bricks", 1, 1, 1, "mcl_chiseled_stone_bricks.png", nil,
    { description = "Chiseled Stone Bricks", hardness = 1.5, tool = "pickaxe", needs_tool = true })
engine.register_block("chiseled_sandstone", 1, 1, 1, "mcl_chiseled_sandstone.png", nil,
    { description = "Chiseled Sandstone", hardness = 0.8, tool = "pickaxe", needs_tool = true })
mcl.shaped("chiseled_sandstone", 1, { "s", "s" }, { s = "sandstone_slab" })

-- 1.2: smooth sandstone, four from four
engine.register_block("smooth_sandstone", 1, 1, 1, "mcl_smooth_sandstone.png", nil,
    { description = "Smooth Sandstone", hardness = 0.8, tool = "pickaxe", needs_tool = true })
mcl.shaped("smooth_sandstone", 4, { "ss", "ss" }, { s = "sandstone" })
registry.on_mods_loaded(function() mcl.creative_add("Building Blocks", { "smooth_sandstone" }) end)

-- ---- 1.3: sandstone stairs ----
block("stairs_sandstone", { top = "mcl_sandstone_top.png", bottom = "mcl_sandstone_bottom.png", sides = "mcl_sandstone.png" },
    { description = "Sandstone Stairs", pattern = "stairs", hardness = 0.8, tool = "pickaxe", needs_tool = true })
mcl.shaped("stairs_sandstone", 4, { "x  ", "xx ", "xxx" }, { x = "sandstone" })
registry.on_mods_loaded(function() mcl.creative_add("Building Blocks", { "stairs_sandstone" }) end)

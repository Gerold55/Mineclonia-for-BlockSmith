-- Birch, spruce, jungle, acacia and dark oak: log, planks, leaves and sapling, and the trees they grow into.
local furnaces = require("furnaces")
local loot = loot or require("loot")

-- (1.7: acacia and dark oak)
local KINDS = { { "birch", "Birch" }, { "spruce", "Spruce" }, { "jungle", "Jungle" }, { "acacia", "Acacia" },
                { "dark_oak", "Dark Oak" } }
for _, w in ipairs(KINDS) do
    local id, label = w[1], w[2]
    local log, planks, leaves, sapling = id .. "_log", id .. "_planks", id .. "_leaves", id .. "_sapling"
    engine.register_block(log, 1, 1, 1,
        { top = "mcl_" .. log .. "_top.png", bottom = "mcl_" .. log .. "_top.png", sides = "mcl_" .. log .. ".png" }, nil,
        { description = label .. " Log", hardness = 2.0, tool = "axe", rotation = "axis", groups = { tree = 1 } })
    engine.register_block(planks, 1, 1, 1, "mcl_" .. planks .. ".png", nil,
        { description = label .. " Planks", hardness = 2.0, tool = "axe", groups = { wood = 1 } })
    engine.register_block(leaves, 1, 1, 1, "mcl_" .. leaves .. ".png", nil,
        { description = label .. " Leaves", hardness = 0.2, transparent = true, cutout = true, groups = { leaves = 1 },
          tint = id == "jungle" or nil })                       -- (grey in the pack: the biome colours it)
    mcl.plant(sapling, "mcl_" .. sapling .. ".png", label .. " Sapling", true)
    loot.set("block:" .. leaves, { { sapling, 1, 1, chance = id == "jungle" and 0.025 or 0.06 }, { "stick", 1, 2, chance = 0.02 } })

    mcl.shaped(planks, 4, { "l" }, { l = log })
    mcl.alias[planks] = "planks"                     -- good for anything oak planks are
    furnaces.register_recipe({ input = log, output = "charcoal", time = 10 })
    furnaces.register_fuel(log, 15)
    furnaces.register_fuel(planks, 15)
end

-- ---- tree shapes the map generator and saplings share (1.7) ----
-- mcl.tree_shape(kind, x, y, z, rnd, put): y is the ground block; rnd(i) gives a number from 0 to 1 (the same one
-- for the same i); put(x, y, z, is_log) places a block.
local function pad(put, cx, y, cz, r, wide)
    for dx = -r, r + wide do
        for dz = -r, r + wide do
            local ax, az = math.abs(dx - wide / 2), math.abs(dz - wide / 2)
            if ax * ax + az * az <= (r + wide / 2) ^ 2 + 0.5 then put(cx + dx, y, cz + dz, false) end
        end
    end
end
local SHAPES = {}
function SHAPES.acacia(x, y, z, rnd, put)
    local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
    local first = 1 + math.floor(rnd(1) * 4)
    local straight = 3 + math.floor(rnd(2) * 2)
    local function arm(d, from, long)                  -- a leaning limb with a flat crown on top
        local px, pz = x, z
        local top = from
        for i = 1, long do
            px, pz, top = px + d[1], pz + d[2], from + i
            put(px, y + top, pz, true)
        end
        pad(put, px, y + top, pz, 3, 0)
        pad(put, px, y + top + 1, pz, 1, 0)
        put(px, y + top, pz, true)
    end
    for i = 1, straight do put(x, y + i, z, true) end
    arm(dirs[first], straight, 2 + math.floor(rnd(3) * 2))
    if rnd(4) < 0.7 then arm(dirs[first % 4 + 1], straight - 1, 2 + math.floor(rnd(5) * 2)) end
    return straight + 4
end
function SHAPES.dark_oak(x, y, z, rnd, put)              -- short, very thick, a broad dark crown
    local tall = 6 + math.floor(rnd(1) * 3)
    for i = 1, tall do for dx = 0, 1 do for dz = 0, 1 do put(x + dx, y + i, z + dz, true) end end end
    pad(put, x, y + tall - 1, z, 3, 1)
    pad(put, x, y + tall, z, 3, 1)
    pad(put, x, y + tall + 1, z, 2, 1)
    for i, o in ipairs({ { -1, 0 }, { 2, 1 }, { 0, -1 }, { 1, 2 } }) do     -- stubby branches
        if rnd(1 + i) < 0.6 then
            put(x + o[1], y + tall - 1, z + o[2], true)
            put(x + o[1], y + tall - 2, z + o[2], true)
        end
    end
    return tall + 2
end
function SHAPES.mega_spruce(x, y, z, rnd, put)
    local tall = 14 + math.floor(rnd(1) * 10)
    local bare = math.floor(tall * (0.35 + rnd(2) * 0.3))        -- how much trunk shows
    for i = tall + 1, bare, -1 do
        local down = tall + 1 - i
        local r = math.min(4, math.floor(down / 3) + (down % 2))
        pad(put, x, y + i, z, r, 1)
    end
    pad(put, x, y + tall + 2, z, 0, 0)
    for i = 1, tall do for dx = 0, 1 do for dz = 0, 1 do put(x + dx, y + i, z + dz, true) end end end
    return tall + 3
end
local WOOD_OF = { acacia = "acacia", dark_oak = "dark_oak", mega_spruce = "spruce" }
mcl.tree_wood = WOOD_OF
function mcl.tree_shape(kind, x, y, z, rnd, put) return SHAPES[kind](x, y, z, rnd, put) end

-- grow one in the world: false if there is no room
local function soft(n)
    return n == "air" or n:find("leaves$") ~= nil or n:find("sapling$") ~= nil or n == "vine" or n == "tall_grass" or n == "fern"
end
local GROUND = { grass = true, dirt = true, snowy_grass = true, podzol = true, coarse_dirt = true }
function mcl.grow_shape(kind, x, y, z)                   -- x, y, z: where the (north-west) sapling stands
    if not GROUND[engine.get_block_name(x, y - 1, z)] then return false end
    local seed = math.random(1, 100000)
    local function rnd(i) return ((seed * 73 + i * 37) % 101) / 101 end
    local list, blocked = {}, false
    SHAPES[kind](x, y - 1, z, rnd, function(px, py, pz, log)
        if log and not soft(engine.get_block_name(px, py, pz)) then blocked = true end
        list[#list + 1] = { px, py, pz, log }
    end)
    if blocked then return false end
    local wood = WOOD_OF[kind]
    local log, leaves = wood .. "_log", wood .. "_leaves"
    for _, b in ipairs(list) do
        if b[4] then engine.set_block(b[1], b[2], b[3], log)
        elseif engine.get_block_name(b[1], b[2], b[3]) == "air" then engine.set_block(b[1], b[2], b[3], leaves) end
    end
    return true
end

-- the north-west corner of a two by two of this sapling that (x, y, z) is part of (the one at x, y, z counts already)
local function square(x, y, z, sapling)
    for _, o in ipairs({ { 0, 0 }, { -1, 0 }, { 0, -1 }, { -1, -1 } }) do
        local ok = true
        for dx = 0, 1 do for dz = 0, 1 do
            local px, pz = x + o[1] + dx, z + o[2] + dz
            if not (px == x and pz == z) and engine.get_block_name(px, y, pz) ~= sapling then ok = false end
        end end
        if ok then return x + o[1], z + o[2] end
    end
end
local function grow_square(kind, x, y, z, sapling)
    local ox, oz = square(x, y, z, sapling)
    if not ox then return false end
    local had = {}
    for dx = 0, 1 do for dz = 0, 1 do
        if engine.get_block_name(ox + dx, y, oz + dz) == sapling then
            had[#had + 1] = { ox + dx, oz + dz }
            engine.set_block(ox + dx, y, oz + dz, "air")
        end
    end end
    if mcl.grow_shape(kind, ox, y, oz) then return true end
    for _, p in ipairs(had) do engine.set_block(p[1], y, p[2], sapling) end
    return false
end

-- (the sapling has already made room for the trunk when this is asked)
local grow = trees.grow
function trees.grow(name, x, y, z, ...)
    if name == "mcl_acacia" then return mcl.grow_shape("acacia", x, y, z) end
    if name == "mcl_dark_oak" then return grow_square("dark_oak", x, y, z, "dark_oak_sapling") end   -- (only in a square)
    if name == "mcl_spruce" and grow_square("mega_spruce", x, y, z, "spruce_sapling") then return true end
    return grow(name, x, y, z, ...)
end
trees.register_sapling("acacia_sapling", { tree = "mcl_acacia", register = false, growth_chance = 0.2, min_light = 9 })
trees.register_sapling("dark_oak_sapling", { tree = "mcl_dark_oak", register = false, growth_chance = 0.2, min_light = 9 })

trees.register("mcl_birch", {
    trunk_provider = "birch_log", foliage_provider = "birch_leaves", dirt_provider = "dirt",
    trunk_placer = { type = "straight", base_height = 5, height_rand_a = 2 },
    foliage_placer = { type = "blob", radius = 2, height = 4 },
    can_grow_on = { "grass", "snowy_grass", "dirt" },
})
trees.register("mcl_spruce", {
    trunk_provider = "spruce_log", foliage_provider = "spruce_leaves", dirt_provider = "dirt",
    trunk_placer = { type = "straight", base_height = 6, height_rand_a = 2 },
    foliage_placer = { type = "spruce", radius = 2, height = 6 },
    can_grow_on = { "grass", "snowy_grass", "dirt" },
})
trees.set_soft({ "tall_grass", "fern", "dandelion", "poppy", "mushroom_brown", "mushroom_red", "leaves", "birch_leaves",
    "spruce_leaves", "acacia_leaves", "dark_oak_leaves" })
trees.register_sapling("birch_sapling", { tree = "mcl_birch", register = false, growth_chance = 0.2, min_light = 9 })
trees.register_sapling("spruce_sapling", { tree = "mcl_spruce", register = false, growth_chance = 0.2, min_light = 9 })

trees.register("mcl_jungle", {
    trunk_provider = "jungle_log", foliage_provider = "jungle_leaves", dirt_provider = "dirt",
    trunk_placer = { type = "straight", base_height = 7, height_rand_a = 4 },
    foliage_placer = { type = "blob", radius = 2, height = 4 },
    can_grow_on = { "grass", "snowy_grass", "dirt" },
})
trees.register_sapling("jungle_sapling", { tree = "mcl_jungle", register = false, growth_chance = 0.2, min_light = 9 })

-- four jungle saplings in a square make a giant: bone meal on one of them (mcl_dyes asks)
function mcl.grow_giant_jungle(x, y, z)
    local ox, oz
    for _, o in ipairs({ { 0, 0 }, { -1, 0 }, { 0, -1 }, { -1, -1 } }) do
        local ok = true
        for dx = 0, 1 do for dz = 0, 1 do
            if engine.get_block_name(x + o[1] + dx, y, z + o[2] + dz) ~= "jungle_sapling" then ok = false end
        end end
        if ok then ox, oz = x + o[1], z + o[2] break end
    end
    if not ox then return false end
    local tall = math.random(15, 29)
    local function soft(px, py, pz)
        local n = engine.get_block_name(px, py, pz)
        return n == "air" or n == "jungle_sapling" or n:find("leaves$") or n == "vine" or n == "tall_grass" or n == "fern"
    end
    for dy = 0, tall do
        for dx = 0, 1 do for dz = 0, 1 do if not soft(ox + dx, y + dy, oz + dz) then return false end end end
    end
    for _, ring in ipairs({ { -2, 3 }, { -1, 4 }, { 0, 4 }, { 1, 2 } }) do
        local dy, r = tall + ring[1], ring[2]
        for dx = -r, r + 1 do for dz = -r, r + 1 do
            local far = (dx - 0.5) ^ 2 + (dz - 0.5) ^ 2
            if far <= (r + 0.7) ^ 2 and engine.get_block_name(ox + dx, y + dy, oz + dz) == "air" then
                engine.set_block(ox + dx, y + dy, oz + dz, "jungle_leaves")
            end
        end end
    end
    for dy = 0, tall - 1 do
        for dx = 0, 1 do for dz = 0, 1 do engine.set_block(ox + dx, y + dy, oz + dz, "jungle_log") end end
    end
    return true
end

-- ---- 1.3: a slab and stairs for every wood, and "wood" (bark all round; creative only, as it was) ----
for _, w in ipairs({ { "jungle", "Jungle" }, { "acacia", "Acacia" }, { "dark_oak", "Dark Oak" } }) do
    local name = w[1] .. "_slab"
    mcl.slabs[name] = true
    engine.register_block(name, 1, 1, 1, "mcl_" .. w[1] .. "_planks.png", nil,
        { description = w[2] .. " Slab", pattern = "slab", transparent = true, hardness = 2, tool = "axe", groups = { wood = 1 } })
    mcl.shaped(name, 6, { "xxx" }, { x = w[1] .. "_planks" })
    furnaces.register_fuel(name, 7.5)          -- (1.7: a wooden slab burns half as long as a plank block)
end
furnaces.register_fuel("stairs_wood", 15)
local woods = {}
for _, w in ipairs(KINDS) do
    local name = "stairs_" .. w[1]
    engine.register_block(name, 1, 1, 1, "mcl_" .. w[1] .. "_planks.png", nil,
        { description = w[2] .. " Stairs", pattern = "stairs", hardness = 2, tool = "axe", groups = { wood = 1 } })
    mcl.shaped(name, 4, { "x  ", "xx ", "xxx" }, { x = w[1] .. "_planks" })
    furnaces.register_fuel(name, 15)
    woods[#woods + 1] = name
end
for _, w in ipairs({ { "oak", "Oak", "mcl_log.png" }, { "birch", "Birch", "mcl_birch_log.png" },
                     { "spruce", "Spruce", "mcl_spruce_log.png" }, { "jungle", "Jungle", "mcl_jungle_log.png" },
                     { "acacia", "Acacia", "mcl_acacia_log.png" }, { "dark_oak", "Dark Oak", "mcl_dark_oak_log.png" } }) do
    local name = w[1] .. "_wood"
    engine.register_block(name, 1, 1, 1, w[3], nil,
        { description = w[2] .. " Wood", hardness = 2, tool = "axe", rotation = "axis", groups = { tree = 1 } })
    furnaces.register_fuel(name, 15)
    woods[#woods + 1] = name
end
for _, n in ipairs({ "jungle_slab", "acacia_slab", "dark_oak_slab" }) do woods[#woods + 1] = n end
registry.on_mods_loaded(function()
    mcl.creative_add("Building Blocks", woods)
    local more = {}
    for _, w in ipairs({ "acacia", "dark_oak" }) do
        for _, n in ipairs({ "_log", "_planks" }) do more[#more + 1] = w .. n end
    end
    mcl.creative_add("Building Blocks", more)
    mcl.creative_add("Natural Blocks", { "acacia_log", "acacia_leaves", "acacia_sapling", "dark_oak_log",
        "dark_oak_leaves", "dark_oak_sapling" })
end)

-- (1.4) saplings are aimed at by a smaller box than the whole block
for _, name in ipairs({ "sapling", "birch_sapling", "spruce_sapling", "jungle_sapling", "acacia_sapling", "dark_oak_sapling" }) do
    engine.override_block(name, { selection_box = { 0.1, 0.0, 0.1, 0.9, 0.8, 0.9 } })
end

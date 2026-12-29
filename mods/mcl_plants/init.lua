-- Wool in sixteen colours, the oak sapling, two flowers and two mushrooms.

-- ---- wool ----
local COLOURS = {
    { "white", "White" }, { "orange", "Orange" }, { "magenta", "Magenta" }, { "light_blue", "Light Blue" },
    { "yellow", "Yellow" }, { "lime", "Lime" }, { "pink", "Pink" }, { "gray", "Gray" }, { "light_gray", "Light Gray" },
    { "cyan", "Cyan" }, { "purple", "Purple" }, { "blue", "Blue" }, { "brown", "Brown" }, { "green", "Green" },
    { "red", "Red" }, { "black", "Black" },
}
for _, c in ipairs(COLOURS) do
    engine.register_block("wool_" .. c[1], 1, 1, 1, "mcl_wool_" .. c[1] .. ".png", nil,
        { description = c[2] .. " Wool", hardness = 0.8, groups = { wool = 1 } })
end

-- ---- small plants ----
local SOIL = { grass = true, dirt = true, farmland = true, farmland_wet = true, podzol = true, coarse_dirt = true }
local plants = {}                               -- name -> true if it needs soil (else any solid block)

local function plant(name, texture, description, needs_soil, light)
    plants[name] = needs_soil
    engine.register_block(name, 1, 1, 1, texture, nil, {
        description = description, pattern = "plantlike", walkable = false, transparent = true,
        cutout = true, hardness = 0, light = light,
    })
end
mcl.plant = plant
plant("sapling", "mcl_sapling.png", "Oak Sapling", true)
plant("dandelion", "mcl_dandelion.png", "Dandelion", true)
plant("poppy", "mcl_poppy.png", "Poppy", true)
plant("mushroom_brown", "mcl_mushroom_brown.png", "Brown Mushroom", false, 1)
plant("mushroom_red", "mcl_mushroom_red.png", "Red Mushroom", false)
plant("dead_bush", "mcl_dead_bush.png", "Dead Bush", false)
engine.override_block("dead_bush", { drops = "" })
local function sticks(x, y, z)                  -- a dead bush comes apart into a stick or two, or nothing
    local n = math.random(0, 2)
    if n > 0 then engine.drop_item("stick", n, x + 0.5, y + 0.3, z + 0.5) end
end

local function can_stand(name, below)
    -- (1.7) a dead bush also grows out of sand, red sand and baked clay
    if name == "dead_bush" and (below == "sand" or below == "red_sand" or below == "hardened_clay"
                                or below:find("^stained_clay_")) then return true end
    if plants[name] then return SOIL[below] == true end
    local def = below ~= "air" and engine.get_block_def(below)
    return def ~= nil and def ~= false and def.solid ~= false and plants[below] == nil
end

-- placed somewhere it can't grow: it comes straight back
local previous_placed = on_block_placed
function on_block_placed(x, y, z, block, player, ...)
    if plants[block] ~= nil and not can_stand(block, engine.get_block_name(x, y - 1, z)) then
        engine.set_block(x, y, z, "air")
        if not mcl.player_creative(player) then mcl.tell(player, "give", block, 1) end
        return
    end
    if previous_placed then return previous_placed(x, y, z, block, player, ...) end
end

-- the block under a plant was broken: the plant drops
local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    local above = engine.get_block_name(x, y + 1, z)
    if mcl.authority() and plants[above] ~= nil then
        engine.set_block(x, y + 1, z, "air")
        if not mcl.player_creative(player) then
            if above == "dead_bush" then sticks(x, y + 1, z) else engine.drop_item(above, 1, x + 0.5, y + 1.2, z + 0.5) end
        end
    end
    if block == "dead_bush" and mcl.authority() and not mcl.player_creative(player)
        and not (mcl.holds_shears and mcl.holds_shears(player)) then sticks(x, y, z) end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end

-- ...or went without being broken (sand or gravel falling out from under it): the same
local names = {}
for name in pairs(plants) do names[#names + 1] = name end
engine.register_abm({ label = "plants need ground", nodenames = names, interval = 0.5, chance = 1,
    action = function(x, y, z, name)
        if engine.get_block_name(x, y - 1, z) ~= "air" then return end
        engine.set_block(x, y, z, "air")
        if name == "dead_bush" then sticks(x, y, z) else engine.drop_item(name, 1, x + 0.5, y + 0.3, z + 0.5) end
    end })

-- ---- the oak tree a sapling grows into ----
trees.register("mcl_oak", {
    trunk_provider = "log", foliage_provider = "leaves", dirt_provider = "dirt",
    trunk_placer = { type = "straight", base_height = 4, height_rand_a = 2 },
    foliage_placer = { type = "blob", radius = 2, height = 4 },
    can_grow_on = { "grass", "snowy_grass", "dirt" },
})
trees.set_soft({ "tall_grass", "fern", "dandelion", "poppy", "mushroom_brown", "mushroom_red", "leaves" })
trees.register_sapling("sapling", { tree = "mcl_oak", register = false, growth_chance = 0.2, min_light = 9 })

-- leaves give saplings and sticks now and then, not themselves
local loot = loot or require("loot")
loot.set("block:leaves", { { "sapling", 1, 1, chance = 0.06 }, { "stick", 1, 2, chance = 0.02 },
    { "apple", 1, 1, chance = 0.005 } })

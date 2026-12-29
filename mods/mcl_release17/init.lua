-- 1.7: the new flowers and two-block plants, packed ice, podzol, coarse dirt, red sand and stained glass.
-- (Acacia and dark oak are with the other woods; the fish with fishing; the new land with the map generator.)

local furnaces = require("furnaces")
local loot = loot or require("loot")

-- ---- small flowers, and what each is dyed into ----
local FLOWERS = {
    { "allium", "Allium", "magenta" }, { "azure_bluet", "Azure Bluet", "light_gray" },
    { "blue_orchid", "Blue Orchid", "light_blue" }, { "oxeye_daisy", "Oxeye Daisy", "light_gray" },
    { "red_tulip", "Red Tulip", "red" }, { "orange_tulip", "Orange Tulip", "orange" },
    { "white_tulip", "White Tulip", "light_gray" }, { "pink_tulip", "Pink Tulip", "pink" },
}
local small = {}
for _, f in ipairs(FLOWERS) do
    mcl.plant(f[1], "mcl_" .. f[1] .. ".png", f[2], true)
    engine.override_block(f[1], { selection_box = { 0.25, 0.0, 0.25, 0.75, 0.65, 0.75 } })
    mcl.shapeless(f[3] .. "_dye", 1, { f[1] })
    small[#small + 1] = f[1]
end
-- (1.7) bone meal on grass brings up the flowers that grow in that land
local TULIPS = { "red_tulip", "orange_tulip", "white_tulip", "pink_tulip" }
function mcl.bonemeal_flower(x, z)
    local b = biome_at and biome_at(x, z) or ""
    local list
    if b:find("^swamp") then list = { "blue_orchid" }
    elseif b == "flower_forest" then
        list = { "dandelion", "poppy", "allium", "azure_bluet", "oxeye_daisy", table.unpack(TULIPS) }
    elseif b == "plains" or b == "sunflower_plains" then
        list = { "dandelion", "poppy", "azure_bluet", "oxeye_daisy", table.unpack(TULIPS) }
    else list = { "dandelion", "poppy" } end
    return list[math.random(#list)]
end

-- (1.7) grass, ferns, flowers and dead bushes stand a little off the middle of their block
for _, name in ipairs({ "tall_grass", "fern", "dandelion", "poppy", "dead_bush", table.unpack(small) }) do
    engine.override_block(name, { random_offset = true })
end
engine.override_block("tall_grass", { description = "Grass" })

-- ---- plants two blocks tall ----
-- The block placed is the lower half; "<name>_upper" is put on top of it.
local SOIL = { grass = true, dirt = true, farmland = true, farmland_wet = true, snowy_grass = true, podzol = true, coarse_dirt = true }
local TALL, UPPER = {}, {}
mcl.tall_plants = TALL

local function plane(tex, from, to, faces)
    local f = {}
    for _, dir in ipairs(faces) do f[dir] = { texture = tex, uv = { 0, 0, 16, 16 } } end
    return { from = from, to = to, faces = f }
end

local function tall(name, description, bottom, top, item_picture, def)
    TALL[name] = { dye = def.dye, grass = def.grass }
    UPPER[name .. "_upper"] = name
    local common = { description = description, walkable = false, transparent = true, cutout = true, hardness = 0,
                     random_offset = true, waterloggable = false, selection_box = { 0.1, 0, 0.1, 0.9, 1, 0.9 } }
    local lower, upper = { pattern = "plantlike", inventory_image = item_picture, placeable = true, drops = def.grass and "" or nil,
                           tint = def.grass, biome_tint = def.grass and "grass" or nil },
                         { pattern = "plantlike", drops = "", pick = name, in_creative = false,
                           tint = def.grass, biome_tint = def.grass and "grass" or nil }
    if def.head then            -- the sunflower: a stalk with a flower head that always looks east
        upper.pattern, upper.model = nil, { textures = { s = top, f = "mcl_sunflower_front", b = "mcl_sunflower_back" },
            elements = { plane("#s", { 0, 0, 7.9 }, { 16, 16, 8.1 }, { "north", "south" }),
                         plane("#s", { 7.9, 0, 0 }, { 8.1, 16, 16 }, { "east", "west" }),
                         { from = { 9.6, -1, 0 }, to = { 9.8, 15, 16 }, faces = {
                             east = { texture = "#f", uv = { 0, 0, 16, 16 } }, west = { texture = "#b", uv = { 0, 0, 16, 16 } } } } } }
    end
    for k, v in pairs(common) do lower[k], upper[k] = lower[k] or v, upper[k] or v end
    local r, g, b = 1, 1, 1
    if def.grass then r, g, b = 120, 190, 80 end
    engine.register_block(name, r, g, b, bottom .. ".png", nil, lower)
    engine.register_block(name .. "_upper", r, g, b, top .. ".png", nil, upper)
    if def.dye then mcl.shapeless(def.dye .. "_dye", 2, { name }) end
end

tall("lilac", "Lilac", "mcl_lilac_bottom", "mcl_lilac_top", "mcl_lilac_top.png", { dye = "magenta" })
tall("peony", "Peony", "mcl_peony_bottom", "mcl_peony_top", "mcl_peony_top.png", { dye = "pink" })
tall("rose_bush", "Rose Bush", "mcl_rose_bush_bottom", "mcl_rose_bush_top", "mcl_rose_bush_top.png", { dye = "red" })
tall("sunflower", "Sunflower", "mcl_sunflower_bottom", "mcl_sunflower_top", "mcl_sunflower_front.png", { dye = "yellow", head = true })
tall("double_grass", "Tall Grass", "mcl_tall_grass_bottom", "mcl_tall_grass_top", "mcl_tall_grass_item.png", { grass = true })
tall("large_fern", "Large Fern", "mcl_large_fern_bottom", "mcl_large_fern_top", "mcl_large_fern_item.png", { grass = true })

local function refund(player, name)
    if not mcl.player_creative(player) then mcl.tell(player, "give", name, 1) end
end

local previous_placed = on_block_placed
function on_block_placed(x, y, z, block, player, ...)
    if TALL[block] then
        if not SOIL[engine.get_block_name(x, y - 1, z)] or engine.get_block_name(x, y + 1, z) ~= "air" then
            engine.set_block(x, y, z, "air")
            refund(player, block)
            return
        end
        engine.set_block(x, y + 1, z, block .. "_upper")
    end
    if previous_placed then return previous_placed(x, y, z, block, player, ...) end
end

-- what a two-block plant leaves when it goes (the lower half's own drop is the engine's doing)
local function grassy_drop(name, x, y, z, player)
    if player and mcl.holds_shears and mcl.holds_shears(player) then
        engine.drop_item(name == "large_fern" and "fern" or "tall_grass", 2, x + 0.5, y + 0.3, z + 0.5)
    elseif math.random(4) == 1 then
        engine.drop_item("wheat_seeds", 1, x + 0.5, y + 0.3, z + 0.5)
    end
end

local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    if mcl.authority() then
        local creative = mcl.player_creative(player)
        if TALL[block] then
            if engine.get_block_name(x, y + 1, z) == block .. "_upper" then engine.set_block(x, y + 1, z, "air") end
            if TALL[block].grass and not creative then grassy_drop(block, x, y, z, player) end
        elseif UPPER[block] then
            local lower = UPPER[block]
            if engine.get_block_name(x, y - 1, z) == lower then
                engine.set_block(x, y - 1, z, "air")
                if not creative then
                    if TALL[lower].grass then grassy_drop(lower, x, y - 1, z, player)
                    else engine.drop_item(lower, 1, x + 0.5, y - 0.7, z + 0.5) end
                end
            end
        elseif SOIL[block] then                             -- the ground under one went
            local above = engine.get_block_name(x, y + 1, z)
            if TALL[above] then
                engine.set_block(x, y + 1, z, "air")
                engine.set_block(x, y + 2, z, "air")
                if not creative then
                    if TALL[above].grass then grassy_drop(above, x, y + 1, z) else engine.drop_item(above, 1, x + 0.5, y + 1.3, z + 0.5) end
                end
            end
        end
    end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end

-- a half left without its other half (water, a piston, an explosion): it goes
local halves = {}
for name in pairs(TALL) do halves[#halves + 1] = name; halves[#halves + 1] = name .. "_upper" end
engine.register_abm({ label = "two-block plants keep together", nodenames = halves, interval = 1, chance = 1,
    action = function(x, y, z, name)
        if TALL[name] then
            local under = engine.get_block_name(x, y - 1, z)
            if engine.get_block_name(x, y + 1, z) == name .. "_upper" and SOIL[under] then return end
            engine.set_block(x, y, z, "air")
            if not TALL[name].grass and under == "air" then engine.drop_item(name, 1, x + 0.5, y + 0.3, z + 0.5) end
        elseif engine.get_block_name(x, y - 1, z) ~= UPPER[name] then
            engine.set_block(x, y, z, "air")
        end
    end })

-- ---- bone meal ----
-- a two-block flower gives another of itself; grass and ferns grow tall
for name, p in pairs(TALL) do
    if not p.grass then
        mcl.fertile[name] = function(x, y, z) engine.drop_item(name, 1, x + 0.5, y + 0.8, z + 0.5) end
        mcl.fertile[name .. "_upper"] = function(x, y, z) engine.drop_item(name, 1, x + 0.5, y + 0.3, z + 0.5) end
    end
end
for from, to in pairs({ tall_grass = "double_grass", fern = "large_fern" }) do
    mcl.fertile[from] = function(x, y, z)
        if engine.get_block_name(x, y + 1, z) ~= "air" then return end
        engine.set_block(x, y, z, to)
        engine.set_block(x, y + 1, z, to .. "_upper")
    end
end

-- ---- new ground and stone ----
engine.register_block("packed_ice", 1, 1, 1, "mcl_packed_ice.png", nil,
    { description = "Packed Ice", hardness = 0.5, tool = "pickaxe", drops = "", slipperiness = 0.98 })
engine.register_block("podzol", 1, 1, 1,
    { top = "mcl_podzol_top.png", bottom = "mcl_dirt.png", sides = "mcl_podzol_side.png" }, nil,
    { description = "Podzol", hardness = 0.5, tool = "shovel", drops = "dirt", groups = { dirt = 1, soil = 1 } })
engine.register_block("coarse_dirt", 1, 1, 1, "mcl_coarse_dirt.png", nil,
    { description = "Coarse Dirt", hardness = 0.5, tool = "shovel", groups = { dirt = 1 } })
engine.register_block("red_sand", 1, 1, 1, "mcl_red_sand.png", nil,
    { description = "Red Sand", hardness = 0.5, tool = "shovel", gravity = true })
furnaces.register_recipe({ input = "red_sand", output = "glass", time = 10 })
mcl.shaped("tnt", 1, { "gsg", "sgs", "gsg" }, { g = "gunpowder", s = "red_sand" })

-- ---- stained glass, and its panes ----
-- The colour each glass lets through. The strongest part passes whole, so a lamp behind it stays bright.
local RGB = {
    white = { 1, 1, 1 }, orange = { 1, 0.55, 0.15 }, magenta = { 1, 0.25, 1 }, light_blue = { 0.45, 0.7, 1 },
    yellow = { 1, 0.95, 0.2 }, lime = { 0.6, 1, 0.15 }, pink = { 1, 0.45, 0.65 }, gray = { 0.4, 0.4, 0.4 },
    light_gray = { 0.7, 0.7, 0.7 }, cyan = { 0.2, 0.8, 1 }, purple = { 0.65, 0.25, 1 }, blue = { 0.2, 0.35, 1 },
    brown = { 0.65, 0.45, 0.25 }, green = { 0.25, 1, 0.2 }, red = { 1, 0.15, 0.15 }, black = { 0.15, 0.15, 0.15 },
}
local glasses, panes = {}, {}
for _, c in ipairs(mcl.colours) do
    local words = c:gsub("_", " "):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end)
    local block, pane = "glass_" .. c, "glass_pane_" .. c
    engine.register_block(block, 1, 1, 1, "mcl_glass_" .. c .. ".png", nil, {
        description = words .. " Stained Glass", hardness = 0.3, drops = "", transparent = true,
        light_filter = RGB[c], light_absorb = 0, filter_sunlight = true, connected_texture = false,
        joins = "pane" })
    mcl.pane(pane, "mcl_glass_" .. c, "mcl_glass_pane_top_" .. c,
        { description = words .. " Stained Glass Pane", hardness = 0.3, drops = "", cutout = false, blend = true,
          light_filter = RGB[c], light_absorb = 0, filter_sunlight = true })
    mcl.shaped(block, 8, { "ggg", "gdg", "ggg" }, { g = "glass", d = c .. "_dye" })
    mcl.shaped(pane, 16, { "ggg", "ggg" }, { g = block })
    glasses[#glasses + 1], panes[#panes + 1] = block, pane
end

registry.on_mods_loaded(function()
    local plants = { table.unpack(small) }
    for _, n in ipairs({ "lilac", "peony", "rose_bush", "sunflower", "double_grass", "large_fern" }) do plants[#plants + 1] = n end
    mcl.creative_add("Natural Blocks", plants)
    mcl.creative_add("Natural Blocks", { "packed_ice", "podzol", "coarse_dirt", "red_sand" })
    mcl.creative_add("Colored Blocks", glasses)
    mcl.creative_add("Colored Blocks", panes)
end)

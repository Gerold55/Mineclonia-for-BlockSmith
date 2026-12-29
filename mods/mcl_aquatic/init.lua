-- 1.13, Update Aquatic: the plants and coral of the sea, sea pickles, bubble columns, blue ice and dried kelp,
-- stripped logs, prismarine stairs and slabs, and the blocks that can now hold water.
local furnaces = require("furnaces")
local loot = loot or require("loot")
local floor = math.floor

local function words(c) return (c:gsub("_", " "):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end)) end
local function get(x, y, z) return engine.get_block_name(x, y, z) end
local function sea(x, y, z) return get(x, y, z) == "water" end                        -- a water source
local function wet_at(x, y, z) local n = get(x, y, z) return n == "water" or n == "flowing_water" end
local function solid(x, y, z) return engine.is_opaque(x, y, z) end
local function drop(item, n, x, y, z) entities.drop_item(item, n or 1, x + 0.5, y + 0.3, z + 0.5) end
local function use_up()
    if engine.is_creative() then return end
    local slot = hotbar.get_active_slot()
    local name, count = hotbar.get_slot(slot)
    if count > 1 then hotbar.set_slot(slot, name, count - 1) else hotbar.set_slot(slot, "air", 0) end
end
local function plant(name, def)
    local d = { pattern = "plantlike", walkable = false, transparent = true, cutout = true, hardness = 0 }
    for k, v in pairs(def) do d[k] = v end
    engine.register_block(name, 1, 1, 1, d.texture or ("mcl_" .. name .. ".png"), nil, d)
end

-- ---------------------------------------------------------------------------
-- Kelp and seagrass: they live in water sources
-- ---------------------------------------------------------------------------
mcl.item("kelp", "Kelp", "mcl_kelp_item.png")
mcl.item("seagrass", "Seagrass", "mcl_seagrass_item.png")
plant("kelp_top", { description = "Kelp", texture = "mcl_kelp.png", animation = 0.15, always_wet = true,
    drops = "kelp", pick = "kelp", in_creative = false })
plant("kelp_plant", { description = "Kelp", animation = 0.15, always_wet = true, drops = "kelp", pick = "kelp",
    in_creative = false })
plant("seagrass_plant", { description = "Seagrass", texture = "mcl_seagrass.png", animation = 0.15, always_wet = true,
    drops = "", pick = "seagrass", in_creative = false })
for _, half in ipairs({ "bottom", "top" }) do
    plant("tall_seagrass_" .. half, { description = "Tall Seagrass", animation = 0.15, always_wet = true, drops = "",
        pick = "seagrass", in_creative = false })
end
mcl.kelp_blocks = { kelp_top = true, kelp_plant = true }
mcl.sea_plants = { kelp_top = true, kelp_plant = true, seagrass_plant = true, tall_seagrass_bottom = true,
    tall_seagrass_top = true }

local function place_on_bed(item, block, extra_ok)
    engine.register_item_use(item, function(pointed)
        local u, a = pointed.under, pointed.above
        if not u or not a or pointed.repeat_click or not sea(a.x, a.y, a.z) then return false end
        if not (solid(a.x, a.y - 1, a.z) or (extra_ok and extra_ok(get(a.x, a.y - 1, a.z)))) then return false end
        if get(a.x, a.y - 1, a.z) == "magma_block" then return false end
        engine.set_block(a.x, a.y, a.z, block)
        if extra_ok and get(a.x, a.y - 1, a.z) == "kelp_top" then engine.set_block(a.x, a.y - 1, a.z, "kelp_plant") end
        mcl.sound("mcl_sounds_place_grass", { a.x + 0.5, a.y + 0.5, a.z + 0.5 }, 0.8)
        use_up()
        return true
    end)
end
place_on_bed("kelp", "kelp_top", function(below) return below == "kelp_top" or below == "kelp_plant" end)
place_on_bed("seagrass", "seagrass_plant")

-- what loses its footing comes loose, leaving the water
local function held(name, x, y, z)
    local below = get(x, y - 1, z)
    if name == "tall_seagrass_top" then return below == "tall_seagrass_bottom" end
    if name == "tall_seagrass_bottom" and get(x, y + 1, z) ~= "tall_seagrass_top" then return false end
    if name:find("^kelp") then return below == "kelp_plant" or solid(x, y - 1, z) end
    return solid(x, y - 1, z)
end
engine.register_abm({ label = "sea plants need a bed", interval = 0.5, chance = 1,
    nodenames = { "kelp_top", "kelp_plant", "seagrass_plant", "tall_seagrass_bottom", "tall_seagrass_top" },
    action = function(x, y, z)
        local name = get(x, y, z)
        if held(name, x, y, z) then
            if name == "kelp_plant" and not mcl.kelp_blocks[get(x, y + 1, z)] then engine.set_block(x, y, z, "kelp_top") end
            return
        end
        engine.set_block(x, y, z, "water")
        if name:find("^kelp") then drop("kelp", 1, x, y, z) end
    end })
engine.register_random_tick({ label = "kelp grows", nodenames = { "kelp_top" }, action = function(x, y, z)
    if not sea(x, y + 1, z) or not sea(x, y + 2, z) or math.random() > 0.14 then return end
    local tall = 1
    while mcl.kelp_blocks[get(x, y - tall, z)] do tall = tall + 1 end
    if tall >= 3 + (x * 7 + z * 13) % 20 then return end
    engine.set_block(x, y, z, "kelp_plant")
    engine.set_block(x, y + 1, z, "kelp_top")
end })
-- bone meal: seagrass grows tall, kelp shoots up, and under water plants come up around
mcl.fertile.seagrass_plant = function(x, y, z)
    if not sea(x, y + 1, z) then return end
    engine.set_block(x, y, z, "tall_seagrass_bottom")
    engine.set_block(x, y + 1, z, "tall_seagrass_top")
end
mcl.fertile.kelp_top = function(x, y, z)
    if not sea(x, y + 1, z) then return end
    engine.set_block(x, y, z, "kelp_plant")
    engine.set_block(x, y + 1, z, "kelp_top")
end

-- ---- dried kelp ----
mcl.item("dried_kelp", "Dried Kelp", "mcl_dried_kelp.png")
engine.register_block("dried_kelp_block", 1, 1, 1,
    { top = "mcl_dried_kelp_top.png", bottom = "mcl_dried_kelp_bottom.png", sides = "mcl_dried_kelp_side.png" }, nil,
    { description = "Dried Kelp Block", hardness = 0.5, tool = "hoe" })
furnaces.register_recipe({ input = "kelp", output = "dried_kelp", time = 10 })
furnaces.register_fuel("dried_kelp_block", 200)
mcl.shaped("dried_kelp_block", 1, { "kkk", "kkk", "kkk" }, { k = "dried_kelp" })
mcl.shapeless("dried_kelp", 9, { "dried_kelp_block" })

-- ---------------------------------------------------------------------------
-- Coral: five kinds, each dead without water
-- ---------------------------------------------------------------------------
local CORALS = { "tube", "brain", "bubble", "fire", "horn" }
mcl.corals = CORALS
local living, coral_list, dead_list = {}, {}, {}
local FACING = { ["0,-1"] = 0, ["1,0"] = 1, ["0,1"] = 2, ["-1,0"] = 3 }
local BEHIND = { [0] = { 0, 1 }, [1] = { -1, 0 }, [2] = { 0, -1 }, [3] = { 1, 0 } }
for _, k in ipairs(CORALS) do
    for _, dead in ipairs({ false, true }) do
        local d = dead and "dead_" or ""
        local label = (dead and "Dead " or "") .. words(k) .. " Coral"
        local cube, coral, fan, wall = d .. k .. "_coral_block", d .. k .. "_coral", d .. k .. "_coral_fan", d .. k .. "_coral_wall_fan"
        engine.register_block(cube, 1, 1, 1, "mcl_" .. cube .. ".png", nil, { description = label .. " Block",
            hardness = 1.5, tool = "pickaxe", needs_tool = true, drops = "dead_" .. k .. "_coral_block", groups = { stone = 1 } })
        plant(coral, { description = label, waterlog = true, drops = "" })
        plant(fan, { description = label .. " Fan", waterlog = true, drops = "" })
        engine.register_block(wall, 1, 1, 1, "mcl_" .. fan .. ".png", nil, { description = label .. " Fan",
            model = "models/mcl_" .. wall .. ".json", rotation = "facing", walkable = false, transparent = true,
            cutout = true, hardness = 0, waterlog = true, drops = "", pick = fan, in_creative = false,
            selection_box = { 0.1, 0.3, 0.3, 0.9, 0.7, 1 } })
        if dead then
            dead_list[#dead_list + 1], dead_list[#dead_list + 2], dead_list[#dead_list + 3] = cube, coral, fan
        else
            living[cube], living[coral], living[fan], living[wall] =
                "dead_" .. cube, "dead_" .. coral, "dead_" .. fan, "dead_" .. wall
            coral_list[#coral_list + 1], coral_list[#coral_list + 2], coral_list[#coral_list + 3] = cube, coral, fan
        end
    end
end
mcl.coral_names = living
local SIDES = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
local names = {}
for n in pairs(living) do names[#names + 1] = n end
table.sort(names)
local function watered(x, y, z)
    if engine.is_waterlogged(x, y, z) then return true end
    for _, o in ipairs(SIDES) do
        if wet_at(x + o[1], y + o[2], z + o[3]) or engine.is_waterlogged(x + o[1], y + o[2], z + o[3]) then return true end
    end
    return false
end
engine.register_abm({ label = "coral dies out of water", nodenames = names, interval = 3, chance = 2,
    action = function(x, y, z)
        local name = get(x, y, z)
        local to = living[name]
        if not to or watered(x, y, z) then return end
        if name:find("_block$") then       -- (one buried inside a reef lives on until the air reaches it)
            local bare = false
            for _, o in ipairs(SIDES) do bare = bare or get(x + o[1], y + o[2], z + o[3]) == "air" end
            if not bare then return end
        end
        engine.set_block_meta(x, y, z, to, tonumber(engine.get_metadata(x, y, z)) or 0)
    end })
-- a fan clicked onto the side of a block hangs there
for _, k in ipairs(CORALS) do
    for _, d in ipairs({ "", "dead_" }) do
        local fan, wall = d .. k .. "_coral_fan", d .. k .. "_coral_wall_fan"
        engine.register_item_use(fan, function(pointed)
            local u, a = pointed.under, pointed.above
            if not u or not a or pointed.repeat_click or u.y ~= a.y or not solid(u.x, u.y, u.z) then return false end
            if not engine.is_replaceable(a.x, a.y, a.z) then return false end
            local wet = sea(a.x, a.y, a.z)
            engine.set_block_meta(a.x, a.y, a.z, wall, FACING[(a.x - u.x) .. "," .. (a.z - u.z)] or 0)
            if wet then engine.set_waterlogged(a.x, a.y, a.z, true) end
            use_up()
            return true
        end)
    end
end

-- ---------------------------------------------------------------------------
-- Sea pickles: up to four on a block; they glow under water
-- ---------------------------------------------------------------------------
mcl.item("sea_pickle", "Sea Pickle", "mcl_sea_pickle_item.png")
local pickles, pickle_blocks = {}, {}
for n = 1, 4 do
    for _, dry in ipairs({ false, true }) do
        local name = "sea_pickle_" .. n .. (dry and "_dry" or "")
        engine.register_block(name, 1, 1, 1, "mcl_sea_pickle.png", nil, {
            description = "Sea Pickle", model = "models/mcl_sea_pickle_" .. n .. ".json", walkable = false,
            transparent = true, cutout = true, hardness = 0, waterlog = true, drops = "sea_pickle", pick = "sea_pickle",
            in_creative = false, light = (not dry) and (3 + 3 * n) or nil, light_color = "#c0ffc0",
            selection_box = { 0.125, 0, 0.125, 0.875, 0.45, 0.875 } })
        loot.set("block:" .. name, { { "sea_pickle", n, n } })
        pickles[name] = { n = n, dry = dry }
        pickle_blocks[#pickle_blocks + 1] = name
    end
end
local function put_pickle(x, y, z, n, wet)
    engine.set_block(x, y, z, "sea_pickle_" .. n .. (wet and "" or "_dry"))
    if wet then engine.set_waterlogged(x, y, z, true) end
    mcl.sound("mcl_sounds_place_grass", { x + 0.5, y + 0.3, z + 0.5 }, 0.8, 1.2)
end
mcl.put_pickle = put_pickle
engine.register_item_use("sea_pickle", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click then return false end
    local on = pickles[get(u.x, u.y, u.z)]
    if on and on.n < 4 then
        put_pickle(u.x, u.y, u.z, on.n + 1, not on.dry)
    elseif a.y == u.y + 1 and solid(u.x, u.y, u.z) and engine.is_replaceable(a.x, a.y, a.z) then
        put_pickle(a.x, a.y, a.z, 1, sea(a.x, a.y, a.z))
    else
        return false
    end
    use_up()
    return true
end)
engine.register_abm({ label = "sea pickles glow in water", nodenames = pickle_blocks, interval = 1, chance = 1,
    action = function(x, y, z)
        local p = pickles[get(x, y, z)]
        if not p then return end
        if not solid(x, y - 1, z) then
            local wet = engine.is_waterlogged(x, y, z)
            engine.set_block(x, y, z, wet and "water" or "air")
            drop("sea_pickle", p.n, x, y, z)
        elseif engine.is_waterlogged(x, y, z) == p.dry then put_pickle(x, y, z, p.n, p.dry) end
    end })
furnaces.register_recipe({ input = "sea_pickle", output = "lime_dye", time = 10 })

-- ---------------------------------------------------------------------------
-- Bubble columns: soul sand lifts, magma drags down
-- ---------------------------------------------------------------------------
for _, way in ipairs({ "up", "down" }) do
    plant("bubble_column_" .. way, { description = "Bubble Column", texture = "mcl_bubbles_" .. way .. ".png",
        animation = 0.08, always_wet = true, current = way == "up" and 7 or -3, selectable = false,
        drops = "", in_creative = false })
end
local COLUMN = { soul_sand = "bubble_column_up", magma_block = "bubble_column_down" }
engine.register_abm({ label = "bubbles start", nodenames = { "soul_sand", "magma_block" }, interval = 0.5, chance = 1,
    action = function(x, y, z)
        local to = COLUMN[get(x, y, z)]
        if to and sea(x, y + 1, z) then engine.set_block(x, y + 1, z, to) end
    end })
engine.register_abm({ label = "bubbles rise", nodenames = { "bubble_column_up", "bubble_column_down" },
    interval = 0.25, chance = 1, action = function(x, y, z)
        local name, below = get(x, y, z), get(x, y - 1, z)
        if below ~= name and COLUMN[below] ~= name then engine.set_block(x, y, z, "water") return end
        if sea(x, y + 1, z) then engine.set_block(x, y + 1, z, name) end
    end })

-- ---------------------------------------------------------------------------
-- Ice: packed ice from ice, blue ice from packed ice
-- ---------------------------------------------------------------------------
engine.register_block("blue_ice", 1, 1, 1, "mcl_blue_ice.png", nil, {
    description = "Blue Ice", hardness = 2.8, tool = "pickaxe", slipperiness = 0.989, drops = "" })
mcl.shaped("packed_ice", 1, { "iii", "iii", "iii" }, { i = "ice" })
mcl.shaped("blue_ice", 1, { "iii", "iii", "iii" }, { i = "packed_ice" })

-- ---------------------------------------------------------------------------
-- Stripped logs and wood (an axe takes the bark off), wood that can be crafted, smooth stones
-- ---------------------------------------------------------------------------
local STRIP = {}
local stripped = {}
for _, w in ipairs({ { "oak", "log" }, { "spruce" }, { "birch" }, { "jungle" }, { "acacia" }, { "dark_oak" } }) do
    local kind = w[1]
    local log, wood = w[2] or (kind .. "_log"), kind .. "_wood"
    local s_log, s_wood = "stripped_" .. kind .. "_log", "stripped_" .. kind .. "_wood"
    local side, top = "mcl_stripped_" .. kind .. "_log.png", "mcl_stripped_" .. kind .. "_log_top.png"
    engine.register_block(s_log, 1, 1, 1, { top = top, bottom = top, sides = side }, nil,
        { description = "Stripped " .. words(kind) .. " Log", hardness = 2.0, tool = "axe", rotation = "axis", groups = { tree = 1 } })
    engine.register_block(s_wood, 1, 1, 1, side, nil,
        { description = "Stripped " .. words(kind) .. " Wood", hardness = 2.0, tool = "axe", rotation = "axis", groups = { tree = 1 } })
    STRIP[log], STRIP[wood] = s_log, s_wood
    local planks = kind == "oak" and "planks" or (kind .. "_planks")
    for _, from in ipairs({ s_log, s_wood }) do
        mcl.shaped(planks, 4, { "l" }, { l = from })
        furnaces.register_recipe({ input = from, output = "charcoal", time = 10 })
        furnaces.register_fuel(from, 15)
    end
    mcl.shaped(wood, 3, { "ll", "ll" }, { l = log })
    mcl.shaped(s_wood, 3, { "ll", "ll" }, { l = s_log })
    stripped[#stripped + 1], stripped[#stripped + 2] = s_log, s_wood
end

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    local to = STRIP[block]
    if to and held:find("_axe$") and not sneaking then
        if not repeat_click then
            engine.set_block_meta(x, y, z, to, tonumber(engine.get_metadata(x, y, z)) or 0)
            mcl.sound("mcl_sounds_dug_wood", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
            if not engine.is_creative() then mcl.game_cmd.wear_held(1) end
        end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

engine.register_block("smooth_red_sandstone", 1, 1, 1, "mcl_red_sandstone_top.png", nil,
    { description = "Smooth Red Sandstone", hardness = 2, tool = "pickaxe", needs_tool = true, groups = { stone = 1 } })
engine.register_block("smooth_quartz", 1, 1, 1, "mcl_quartz_bottom.png", nil,
    { description = "Smooth Quartz Block", hardness = 2, tool = "pickaxe", needs_tool = true, groups = { stone = 1 } })
furnaces.register_recipe({ input = "red_sandstone", output = "smooth_red_sandstone", time = 10 })
furnaces.register_recipe({ input = "quartz_block", output = "smooth_quartz", time = 10 })
furnaces.register_recipe({ input = "stone", output = "smooth_stone", time = 10 })

-- the old oak slab that digs like stone: creative only
engine.register_block("petrified_oak_slab", 1, 1, 1, "mcl_planks.png", nil, { description = "Petrified Oak Slab",
    pattern = "slab", transparent = true, hardness = 2, tool = "pickaxe", needs_tool = true })
mcl.slabs.petrified_oak_slab = true

-- ---------------------------------------------------------------------------
-- Prismarine stairs and slabs
-- ---------------------------------------------------------------------------
local cut = {}
for _, p in ipairs({ { "prismarine", "prismarine", "Prismarine" }, { "prismarine_brick", "prismarine_bricks", "Prismarine Brick" },
                     { "dark_prismarine", "dark_prismarine", "Dark Prismarine" } }) do
    local kind, from, label = p[1], p[2], p[3]
    local stairs, slab = "stairs_" .. kind, kind .. "_slab"
    engine.register_block(stairs, 1, 1, 1, "mcl_" .. from .. ".png", nil,
        { description = label .. " Stairs", pattern = "stairs", hardness = 1.5, tool = "pickaxe", needs_tool = true })
    engine.register_block(slab, 1, 1, 1, "mcl_" .. from .. ".png", nil, { description = label .. " Slab",
        pattern = "slab", transparent = true, hardness = 1.5, tool = "pickaxe", needs_tool = true })
    mcl.slabs[slab] = true
    mcl.shaped(stairs, 4, { "x  ", "xx ", "xxx" }, { x = from })
    mcl.shaped(slab, 6, { "xxx" }, { x = from })
    cut[#cut + 1], cut[#cut + 2] = stairs, slab
end

-- ---------------------------------------------------------------------------
-- water in a block is bit 7 of its metadata here (engine.is_waterlogged); bit 0 is left for whatever a block keeps there
if engine.set_plant_waterlogging then engine.set_plant_waterlogging(false) end

registry.on_mods_loaded(function()
    -- the blocks that can now hold water
    for _, name in ipairs(engine.list_blocks()) do
        if name == "chest" or name == "trapped_chest" or name == "ender_chest" or name == "ladder" or name == "iron_bars"
           or name:find("_fence$") or name:find("_wall$") and name:find("cobble") or name:find("glass_pane")
           or name:find("trapdoor_") or name:find("_sign$") or name:find("_sign_") then
            engine.override_block(name, { waterlog = true })
        end
    end
    mcl.creative_add("Natural Blocks", { "kelp", "seagrass", "sea_pickle", "blue_ice" })
    mcl.creative_add("Natural Blocks", coral_list)
    mcl.creative_add("Natural Blocks", dead_list)
    mcl.creative_add("Food & Drinks", { "dried_kelp" })
    mcl.creative_add("Building Blocks", { "dried_kelp_block", "smooth_red_sandstone", "smooth_quartz", "petrified_oak_slab" })
    mcl.creative_add("Building Blocks", stripped)
    mcl.creative_add("Building Blocks", cut)
end)

-- ---------------------------------------------------------------------------
-- Swimming: Sprint and Forward under water swim where you look, through gaps a block high
-- ---------------------------------------------------------------------------
if engine.set_player_params then engine.set_player_params({ swim_sprint = 5.6, swim_height = 0.6 }) end

-- the reefs the world grows are under water: their corals and pickles take it in when the chunk is first seen
local soak = {}
for _, k in ipairs(CORALS) do soak[#soak + 1] = k .. "_coral"; soak[#soak + 1] = k .. "_coral_fan" end
for n = 1, 4 do soak[#soak + 1] = "sea_pickle_" .. n end
engine.register_lbm({ name = "mcl_aquatic:reefs_stand_in_water", nodenames = soak, run_on_generate = true,
    action = function(x, y, z)
        if engine.get_block_name(x, y + 1, z) == "water" and not engine.is_waterlogged(x, y, z) then
            engine.set_waterlogged(x, y, z, true)
        end
    end })

-- Blocks from the 1.0 Adventure Update: nether brick (with stairs and fence), end stone, mycelium, lily pad,
-- cauldron and the dragon egg. (The brewing stand, enchantment table and End portal come with what they do.)

local furnaces = require("furnaces")
local floor, random = math.floor, math.random

local function sides(arm) return { north = arm, east = arm, south = arm, west = arm } end

-- ---- nether brick ----
engine.register_block("nether_bricks", 1, 1, 1, "mcl_nether_bricks.png", nil,
    { description = "Nether Bricks", hardness = 2, tool = "pickaxe", needs_tool = true })
engine.register_block("stairs_nether_brick", 1, 1, 1, "mcl_nether_bricks.png", nil,
    { description = "Nether Brick Stairs", pattern = "stairs", hardness = 2, tool = "pickaxe", needs_tool = true })
mcl.shaped("stairs_nether_brick", 4, { "x  ", "xx ", "xxx" }, { x = "nether_bricks" })
engine.register_block("nether_brick_slab", 1, 1, 1, "mcl_nether_bricks.png", nil, { description = "Nether Brick Slab",
    pattern = "slab", transparent = true, hardness = 2, tool = "pickaxe", needs_tool = true })      -- (1.4.6)
mcl.slabs.nether_brick_slab = true
mcl.shaped("nether_brick_slab", 6, { "xxx" }, { x = "nether_bricks" })
engine.register_block("nether_brick_fence", 1, 1, 1, "mcl_nether_bricks.png", nil, {
    description = "Nether Brick Fence", hardness = 2, tool = "pickaxe", needs_tool = true,
    model = "models/mcl_nether_fence_post.json", connect_models = sides("models/mcl_nether_fence_arm.json"),
    item_model = "models/mcl_nether_fence_item.json",
    connects_to = { "solid", "nether_fence" }, joins = "nether_fence", transparent = true, waterloggable = false,
    selection_box = { 0.375, 0, 0.375, 0.625, 1, 0.625 }, collision_box = true, collision_height = 1.5, selection_arms = true,
})
mcl.shaped("nether_brick_fence", 6, { "nnn", "nnn" }, { n = "nether_bricks" })

engine.register_block("end_stone", 1, 1, 1, "mcl_end_stone.png", nil,
    { description = "End Stone", hardness = 3, tool = "pickaxe", needs_tool = true })

-- ---- mycelium: creeps over dirt as grass does ----
engine.register_block("mycelium", 1, 1, 1, "mcl_mycelium_top.png", nil, {
    description = "Mycelium", hardness = 0.6, tool = "shovel", drops = "dirt",
    textures = { top = "mcl_mycelium_top.png", bottom = "mcl_dirt.png", sides = "mcl_mycelium_side.png" },
})
engine.register_random_tick({ label = "mycelium spreads", nodenames = { "mycelium" }, action = function(x, y, z)
    if engine.is_opaque(x, y + 1, z) then engine.set_block(x, y, z, "dirt") return end
    if engine.get_light_level(x, y + 1, z) < 9 then return end
    for _ = 1, 4 do
        local a, b, c = x + random(-1, 1), y + random(-3, 1), z + random(-1, 1)
        if engine.get_block_name(a, b, c) == "dirt" and not engine.is_opaque(a, b + 1, c)
            and engine.get_block_name(a, b + 1, c) ~= "water" and engine.get_light_level(a, b + 1, c) >= 4 then
            engine.set_block(a, b, c, "mycelium")
        end
    end
end })
if particles and particles.register_ambient then          -- the spores that drift off it
    particles.register_ambient({ nodenames = { "mycelium" }, action = function(x, y, z)
        if random() < 0.25 then
            particles.spawn({ pos = { x + random(), y + 1.1, z + random() }, block = "mycelium", life = 1.6, size = 0.025,
                              velocity = { (random() - 0.5) * 0.1, 0.05, (random() - 0.5) * 0.1 }, gravity = 0 })
        end
    end })
end

-- ---- lily pad: only on still water ----
engine.register_block("lily_pad", 1, 1, 1, "mcl_lily_pad.png", nil, {
    description = "Lily Pad", model = "models/mcl_lily_pad.json", inventory_image = "mcl_lily_pad.png",
    hardness = 0, transparent = true, cutout = true, waterloggable = false,
    selection_box = { 0.05, 0, 0.05, 0.95, 0.1, 0.95 }, collision_box = true, collision_height = 0.09,
})
local function still_water(x, y, z) return engine.get_block_name(x, y, z) == "water" and engine.is_fluid_source(x, y, z) end

engine.register_item_use("lily_pad", function(pointed)
    local f, a = pointed.fluid, nil
    local u = pointed.under
    local function icy(n) return n == "ice" or n:find("^frosted_ice") ~= nil end
    if u and icy(u.name) and engine.get_block_name(u.x, u.y + 1, u.z) == "air" then
        a = { x = u.x, y = u.y + 1, z = u.z }
    elseif f and still_water(f.x, f.y, f.z) and engine.get_block_name(f.x, f.y + 1, f.z) == "air" then
        a = { x = f.x, y = f.y + 1, z = f.z }
    elseif pointed.above and still_water(pointed.above.x, pointed.above.y - 1, pointed.above.z)
        and engine.get_block_name(pointed.above.x, pointed.above.y, pointed.above.z) == "air" then
        a = pointed.above
    end
    if not a or pointed.repeat_click then return true end       -- nowhere else takes one
    engine.set_block(a.x, a.y, a.z, "lily_pad")
    mcl.sound("default_place_node", { a.x + 0.5, a.y, a.z + 0.5 }, 0.7)
    if not engine.is_creative() then
        local slot = hotbar.get_active_slot()
        local _, count = hotbar.get_slot(slot)
        if count > 1 then hotbar.set_slot(slot, "lily_pad", count - 1) else hotbar.set_slot(slot, "air", 0) end
    end
    engine.swing_hand()
    return true
end)
local function pad_off(x, y, z)
    engine.set_block(x, y, z, "air")
    engine.drop_item("lily_pad", 1, x + 0.5, y + 0.2, z + 0.5)
end
engine.register_abm({ label = "lily pads need water", nodenames = { "lily_pad" }, interval = 0.5, chance = 1,
    action = function(x, y, z)
        local under = engine.get_block_name(x, y - 1, z)
        if not still_water(x, y - 1, z) and under ~= "ice" and not under:find("^frosted_ice") then pad_off(x, y, z) end
    end })

-- ---- cauldron: holds a bucket of water (three levels: bottles will take a third each) ----
local LEVELS = { [0] = "cauldron", "cauldron_1", "cauldron_2", "cauldron_3" }
for level, name in pairs(LEVELS) do
    engine.register_block(name, 1, 1, 1, "mcl_cauldron_side.png", nil, {
        description = "Cauldron", model = "models/mcl_cauldron" .. (level > 0 and "_" .. level or "") .. ".json",
        hardness = 2, tool = "pickaxe", needs_tool = true, transparent = true, cutout = true, waterloggable = false,
        drops = "cauldron", pick = "cauldron", in_creative = level == 0,
    })
end
mcl.shaped("cauldron", 1, { "i i", "i i", "iii" }, { i = "iron_ingot" })

-- (1.7) stepping into water in a cauldron puts you out, and takes a third of the water
function mcl.douse_cauldron(x, y, z)
    local level = tonumber((engine.get_block_name(x, y, z) or ""):match("^cauldron_(%d)$"))
    if not level then return false end
    engine.set_block(x, y, z, LEVELS[level - 1])
    mcl.sound("watersplash", { x + 0.5, y + 0.8, z + 0.5 }, 0.5)
    return true
end
function mcl.world_cmd.douse(who, x, y, z)
    if mcl.near(who, x + 0.5, y + 0.5, z + 0.5, 3) then mcl.douse_cauldron(x, y, z) end
end

-- the bucket items ask here first (mcl_blocks); true = the cauldron took the click
function mcl.cauldron_use(pointed, held)
    local u = pointed.under
    if not u or pointed.sneaking or not (u.name == "cauldron" or u.name:match("^cauldron_%d$")) then return false end
    if pointed.repeat_click then return true end
    local to, give
    if held == "water_bucket" then to, give = "cauldron_3", "bucket"
    elseif held == "bucket" and u.name == "cauldron_3" then to, give = "cauldron", "water_bucket"
    elseif held == "glass_bottle" then                        -- a bottle takes a third
        local level = tonumber(u.name:match("(%d)$"))
        if level then to, give = LEVELS[level - 1], "water_bottle" end
    elseif held == "water_bottle" then                        -- (1.11) and gives a third back
        local level = tonumber(u.name:match("(%d)$")) or 0
        if level < 3 then to, give = LEVELS[level + 1], "glass_bottle" end
    end
    if not to then return true end
    engine.set_block(u.x, u.y, u.z, to)
    local noise = held == "glass_bottle" and "mcl_potions_bottle_fill" or held == "water_bottle" and "mcl_potions_bottle_pour"
                  or "watersplash"
    mcl.sound(noise, { u.x + 0.5, u.y + 0.8, u.z + 0.5 }, 0.5)
    if not engine.is_creative() then
        local slot = hotbar.get_active_slot()
        local _, count = hotbar.get_slot(slot)
        if count <= 1 then hotbar.set_slot(slot, give, 1)
        else
            hotbar.set_slot(slot, held, count - 1)
            if mcl.give(give, 1) > 0 then local x, y, z = engine.get_player_position() engine.drop_item(give, 1, x, y + 1, z) end
        end
    end
    engine.swing_hand()
    return true
end

-- (1.4) dyed leather used on water in a cauldron comes out its own colour again, for a third of the water
function mcl.cauldron_wash(pointed, held)
    local u = pointed.under
    local level = u and tonumber(u.name:match("^cauldron_(%d)$"))
    if not level or pointed.sneaking or not held:match("^leather_") then return false end
    local slot = hotbar.get_active_slot()
    local name, _, meta = hotbar.get_slot(slot)
    if name ~= held or not mcl.armor.colour(meta) then return false end
    if pointed.repeat_click then return true end
    hotbar.set_slot(slot, name, 1, tools.with_data(meta, "color", nil))
    engine.set_block(u.x, u.y, u.z, LEVELS[level - 1])
    mcl.sound("watersplash", { u.x + 0.5, u.y + 0.8, u.z + 0.5 }, 0.5)
    engine.swing_hand()
    return true
end

-- ---- dragon egg: falls like sand, and jumps away when touched ----
engine.register_block("dragon_egg", 1, 1, 1, "mcl_dragon_egg.png", nil, {
    description = "Dragon Egg", model = "models/mcl_dragon_egg.json", hardness = 60, gravity = true, light = 1,
    transparent = true, waterloggable = false, selection_box = { 0.0625, 0, 0.0625, 0.9375, 1, 0.9375 },
})

function mcl.world_cmd.egg(who, x, y, z)
    x, y, z = tonumber(x), tonumber(y), tonumber(z)
    if not (x and y and z) or not mcl.near(who, x, y, z) or engine.get_block_name(x, y, z) ~= "dragon_egg" then return end
    for _ = 1, 100 do
        local a, b, c = x + random(-15, 15), y + random(-7, 7), z + random(-15, 15)
        if b > 1 and engine.get_block_name(a, b, c) == "air" then
            engine.set_block(x, y, z, "air")
            engine.set_block(a, b, c, "dragon_egg")
            mcl.sound("mobs_mc_enderman_teleport_dst", { a + 0.5, b + 0.5, c + 0.5 }, 0.7)
            return
        end
    end
end

local last_egg = 0
local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if block == "dragon_egg" and not sneaking then
        if not repeat_click then mcl.ask_world("egg", x, y, z) end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

local since = 0
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not mcl.playing() then return end
    since = since + (dt or 0)
    -- hitting the egg (digging it, in survival) sends it off too
    if engine.get_dig_progress and not (engine.is_server and engine.is_server()) then
        local p, x, y, z = engine.get_dig_progress()
        if p and since - last_egg > 0.5 and engine.get_block_name(x, y, z) == "dragon_egg" then
            last_egg = since
            mcl.ask_world("egg", x, y, z)
        end
    end
    -- boats plough through lily pads
    if mcl.authority() then
        for _, boat in ipairs(entities.get_all("mcl:boat")) do
            local bx, by, bz = boat:get_pos()           -- (nil: it has just broken up)
            for _, d in ipairs(bx and { { -0.8, 0 }, { 0.8, 0 }, { 0, -0.8 }, { 0, 0.8 }, { 0, 0 } } or {}) do
                for dy = 0, 1 do
                    local x, y, z = floor(bx + d[1]), floor(by + dy * 0.6), floor(bz + d[2])
                    if engine.get_block_name(x, y, z) == "lily_pad" then pad_off(x, y, z) end
                end
            end
        end
    end
end

-- ---- lily pads grow on swamp water ----
local SEA = 62
local previous_generate = generate_chunk
function generate_chunk(chunk, cx, cz, ...)
    if previous_generate then previous_generate(chunk, cx, cz, ...) end
    local water, air, pad = engine.get_block_id("water"), engine.get_block_id("air"), engine.get_block_id("lily_pad")
    local seed = mcl.terrain.seed()
    for x = 0, 15 do
        for z = 0, 15 do
            local wx, wz = cx * 16 + x, cz * 16 + z
            local n = (wx * 374761393 + wz * 668265263 + seed * 2246822519) % 4294967296
            n = ((n ~ (n >> 13)) * 1274126177) % 4294967296
            if (n >> 8) % 100 < 6 and chunk:get_block(x, SEA, z) == water and chunk:get_block(x, SEA + 1, z) == air
                and mcl.terrain.biome(wx, wz):find("^swamp") then
                chunk:set_block(x, SEA + 1, z, pad)
            end
        end
    end
end

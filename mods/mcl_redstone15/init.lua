-- 1.5 redstone: the block of redstone, comparator, daylight sensor, weighted pressure plates and trapped chest.
-- Signal strength (0-15) itself is in mcl_redstone.
local containers = require("containers")
local floor, ceil, min, max, sin, pi = math.floor, math.ceil, math.min, math.max, math.sin, math.pi
local get = engine.get_block_name
local add, mark = mcl.redstone_add, mcl.redstone_update
local OUT = { [0] = { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }
local function meta_of(x, y, z) return tonumber(engine.get_metadata(x, y, z)) or 0 end
local function set(x, y, z, name, meta)
    if get(x, y, z) ~= name then engine.set_block(x, y, z, name) end
    engine.set_block_meta(x, y, z, name, meta)
    mark(x, y, z)
end

-- ---- block of redstone ----
engine.register_block("redstone_block", 1, 1, 1, "mcl_redstone_block.png", nil, {
    description = "Block of Redstone", hardness = 5, tool = "pickaxe", needs_tool = true, joins = "mcl_redstone" })
add("redstone_block", { kind = "block", on = true })
mcl.shaped("redstone_block", 1, { "rrr", "rrr", "rrr" }, { r = "redstone" })
mcl.shaped("redstone", 9, { "b" }, { b = "redstone_block" })

-- ---- what a comparator reads out of containers ----
-- 0 when empty; otherwise 1 to 15 by how full it is
local function fullness(stacks, slots)
    local sum, any = 0, false
    for _, s in ipairs(stacks) do any = true; sum = sum + s[2] / max(1, mcl.max_stack(s[1])) end
    if not any or slots < 1 then return 0 end
    return floor(1 + min(1, sum / slots) * 14)
end
mcl.fullness = fullness

mcl.analog_blocks = mcl.analog_blocks or {}       -- block -> fn(x, y, z): what a comparator reads from it
local function container_signal(x, y, z)
    local name = get(x, y, z)
    if mcl.analog_blocks[name] then return mcl.analog_blocks[name](x, y, z) end
    if name == "jukebox" then
        local disc = tonumber((engine.get_storage("mcl:juke:" .. x .. "," .. y .. "," .. z) or ""):match("^disc_(%d+)$")) or 0
        return disc == 9 and 13 or disc                              -- (1.16: the bastion disc reads 13)
    end
    if name == "cake" then return 14 end                    -- (1.8) two for each slice left
    local eaten = name:match("^cake_(%d)$")
    if eaten then return 14 - 2 * tonumber(eaten) end
    if mcl.is_frame and mcl.is_frame(name) then             -- (1.8) by how its item is turned
        local d = engine.get_block_data(x, y, z)
        local v = type(d) == "table" and d.values or {}
        return v.item and (tonumber(v.turn) or 0) + 1 or 0
    end
    if name == "cauldron" then return 0 end                  -- (1.6) a cauldron by how much water, a frame by its eye
    if name:find("^cauldron_") then return tonumber(name:sub(-1)) or 0 end
    if name == "end_portal_frame" then return 0 end
    if name == "end_portal_frame_eye" then return 15 end
    if mcl.command_blocks and mcl.command_blocks[name] then                          -- 1 when its last command worked
        return tonumber(containers.at(x, y, z):get("success", 0)) or 0
    end
    if name:find("^detector_rail") then                     -- the cart standing on it
        for _, e in ipairs(entities.in_radius(x + 0.5, y + 0.3, z + 0.5, 0.8)) do
            local items = e.data and (e.data.items or e.data.hopper)
            if items then
                local stacks, slots = {}, 0
                for _, s in pairs(items) do
                    slots = slots + 1
                    if s ~= 0 then stacks[#stacks + 1] = s end
                end
                return fullness(stacks, slots)
            end
        end
        return nil
    end
    local def = containers.defs[name]
    if not def then return nil end
    local slots = 0
    for _, n in pairs(def.lists) do slots = slots + n end
    if slots == 0 then return nil end
    local stacks = {}
    for _, s in ipairs(containers.at(x, y, z):contents()) do stacks[#stacks + 1] = { s.item, s.count } end
    return fullness(stacks, slots)
end

-- ---- comparator ----
mcl.item("comparator", "Redstone Comparator", "mcl_comparator.png")
mcl.shaped("comparator", 1, { " t ", "tqt", "sss" }, { t = "redstone_torch", q = "quartz", s = "stone" })
local comparators, info_of = {}, mcl.redstone_info
local parts = {}
local function comp_name(on, sub) return "comparator_" .. (on and "on" or "off") .. (sub and "_sub" or "_cmp") end
for _, on in ipairs({ false, true }) do
    for _, sub in ipairs({ false, true }) do
        local name = comp_name(on, sub)
        engine.register_block(name, 1, 1, 1, "mcl_redstone.png", nil, {
            description = "Redstone Comparator", model = "models/mcl_" .. name .. ".json", walkable = false,
            transparent = true, cutout = true, hardness = 0, drops = "comparator", pick = "comparator", in_creative = false,
            waterloggable = false, joins = "mcl_redstone", rotation = "facing", selection_box = { 0, 0, 0, 1, 0.125, 1 } })
        add(name, { kind = "comparator", on = on, item = "comparator", attach = "floor", analog = 2, sub = sub })
        parts[#parts + 1] = name
    end
end

-- the strength a part or powered block at bx, by, bz gives to the comparator at x, y, z
local function from_part(bx, by, bz, x, y, z)
    local i = info_of(get(bx, by, bz))
    if not i then return nil end
    if (i.kind == "repeater" or i.kind == "comparator") and not mcl.redstone_into(bx, by, bz, x, y, z) then return 0 end
    return mcl.redstone_level(bx, by, bz)
end

local function output(x, y, z, i)
    local o = OUT[meta_of(x, y, z) & 3]
    local bx, bz = x - o[1], z - o[2]
    local back = container_signal(bx, y, bz) or from_part(bx, y, bz, x, y, z)
    if not back then
        back = mcl.redstone_block_level(bx, y, bz)
        if mcl.redstone_solid(bx, y, bz) then                 -- a container the other side of a block
            local through = container_signal(bx - o[1], y, bz - o[2])
            if through then back = through end
        end
    end
    local side = 0
    for _, s in ipairs({ 1, -1 }) do
        local sx, sz = x + o[2] * s, z + o[1] * s
        local n = get(sx, y, sz)
        local k = info_of(n)
        if k and (k.kind == "wire" or k.kind == "block" or k.kind == "repeater" or k.kind == "comparator") then
            side = max(side, from_part(sx, y, sz, x, y, z) or 0)
        end
    end
    if i.sub then return max(0, back - side) end
    return back >= side and back or 0
end

local waiting = {}      -- "x,y,z" -> the strength it is about to put out
mcl.redstone_kinds.comparator = function(x, y, z) comparators[x .. "," .. y .. "," .. z] = { x, y, z } end
local function comparator_tick(key, c)
    local x, y, z = c[1], c[2], c[3]
    local i = info_of(get(x, y, z))
    if not i or i.kind ~= "comparator" then comparators[key], waiting[key] = nil, nil return end
    local meta = meta_of(x, y, z)
    local want = output(x, y, z, i)
    if waiting[key] then                                     -- (one tick after its input changed)
        local now = waiting[key]
        waiting[key] = nil
        if now ~= meta >> 2 or (now > 0) ~= i.on then set(x, y, z, comp_name(now > 0, i.sub), (meta & 3) | (now << 2)) end
    elseif want ~= meta >> 2 then waiting[key] = want end
end

-- right-click: compare <-> subtract
function mcl.world_cmd.comparator(who, x, y, z)
    local i = info_of(get(x, y, z))
    if not i or i.kind ~= "comparator" or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    set(x, y, z, comp_name(i.on, not i.sub), meta_of(x, y, z))
    mcl.sound("mesecons_button_push", { x + 0.5, y + 0.5, z + 0.5 }, 0.5, i.sub and 0.8 or 1.1)
end

local function use_up()
    engine.swing_hand()
    if engine.is_creative() then return end
    local slot = hotbar.get_active_slot()
    local name, count = hotbar.get_slot(slot)
    if count > 1 then hotbar.set_slot(slot, name, count - 1) else hotbar.set_slot(slot, "air", 0) end
end
engine.register_item_use("comparator", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
    if not mcl.redstone_can_stand(a.x, a.y - 1, a.z) then return false end
    local px, _, pz = engine.get_player_position()
    local dx, dz = a.x + 0.5 - px, a.z + 0.5 - pz
    local f = math.abs(dx) > math.abs(dz) and (dx > 0 and 1 or 3) or (dz > 0 and 2 or 0)
    engine.set_block_meta(a.x, a.y, a.z, "comparator_off_cmp", f)
    mark(a.x, a.y, a.z)
    use_up()
    return true
end)

-- ---- daylight sensor ----
engine.register_block("daylight_sensor", 1, 1, 1, "mcl_daylight_top.png", nil, {
    description = "Daylight Sensor", model = "models/mcl_daylight.json", transparent = true, cutout = true,
    hardness = 0.2, tool = "axe", joins = "mcl_redstone", waterloggable = false,
    selection_box = { 0, 0, 0, 1, 0.375, 1 }, collision_box = true })
add("daylight_sensor", { kind = "sensor", on = true, analog = 0 })
-- (1.8) clicked, it turns over to give the dark instead of the light
engine.register_block("daylight_sensor_inverted", 1, 1, 1, "mcl_daylight_inverted_top.png", nil, {
    description = "Daylight Sensor (inverted)", model = "models/mcl_daylight_inverted.json", transparent = true,
    cutout = true, hardness = 0.2, tool = "axe", joins = "mcl_redstone", waterloggable = false, in_creative = false,
    drops = "daylight_sensor", pick = "daylight_sensor", selection_box = { 0, 0, 0, 1, 0.375, 1 }, collision_box = true })
add("daylight_sensor_inverted", { kind = "sensor", on = true, analog = 0, item = "daylight_sensor" })
function mcl.world_cmd.sensor(who, x, y, z)
    local n = engine.get_block_name(x, y, z)
    if not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    if n == "daylight_sensor" then engine.set_block(x, y, z, "daylight_sensor_inverted")
    elseif n == "daylight_sensor_inverted" then engine.set_block(x, y, z, "daylight_sensor") end
    mcl.sound("default_place_node_hard", { x + 0.5, y + 0.3, z + 0.5 }, 0.5, 1.4)
end
local before_sensor = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if (block == "daylight_sensor" or block == "daylight_sensor_inverted") and not sneaking then
        if not repeat_click then mcl.ask_world("sensor", x, y, z) end
        return true
    end
    if before_sensor then return before_sensor(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end
mcl.shaped("daylight_sensor", 1, { "ggg", "qqq", "www" }, { g = "glass", q = "quartz", w = "oak_slab" })
for _, w in ipairs({ "birch_slab", "spruce_slab" }) do
    mcl.shaped("daylight_sensor", 1, { "ggg", "qqq", "www" }, { g = "glass", q = "quartz", w = w })
end

-- the sun's strength here: the time of day, the sky it can see, and the weather
local function sunlight(x, y, z)
    local sky_seen = min(15, engine.get_light(x, y, z) or 0)
    local high = max(0, -sin(2 * pi * sky.get_time()))        -- (0.75 is noon)
    local level = sky_seen * high ^ 0.5
    local w = engine.get_shared("mcl_weather")
    if w == "rain" then level = max(0, level - 3) elseif w == "thunder" then level = max(0, level - 5) end   -- (as Minecraft)
    return floor(level + 0.5)
end
engine.register_abm({ label = "daylight sensors", interval = 1, chance = 1,
    nodenames = { "daylight_sensor", "daylight_sensor_inverted" },
    action = function(x, y, z, name)
        local level = sunlight(x, y, z)                                  -- (nothing at night, whatever the sky)
        if name == "daylight_sensor_inverted" then level = 15 - level end
        if level ~= meta_of(x, y, z) then set(x, y, z, name, level) end
    end })

-- ---- weighted pressure plates: the more lying on them, the stronger ----
local plates, weighted = {}, {}
for _, p in ipairs({ { "gold", "Weighted Pressure Plate (Light)", "gold_ingot", 15 },
                     { "iron", "Weighted Pressure Plate (Heavy)", "iron_ingot", 150 } }) do
    local metal, item = p[1], "plate_" .. p[1]
    local craft = metal == "gold" and "light_weighted_pressure_plate" or "heavy_weighted_pressure_plate"
    mcl.item(craft, p[2], "mcl_" .. metal .. "_block.png", { item_model = "models/mcl_plate_" .. metal .. "_item.json" })
    mcl.shaped(craft, 1, { "mm" }, { m = p[3] })
    for _, st in ipairs({ "off", "on" }) do
        local name = item .. "_" .. st
        engine.register_block(name, 1, 1, 1, "mcl_" .. metal .. "_block.png", nil, {
            description = p[2], model = "models/mcl_plate_" .. metal .. "_" .. st .. ".json", walkable = false,
            transparent = true, cutout = true, hardness = 0.5, tool = "pickaxe", drops = craft, pick = craft,
            in_creative = false, waterloggable = false, joins = "mcl_redstone",
            selection_box = { 0.05, 0, 0.05, 0.95, 0.07, 0.95 } })
        add(name, { kind = "weighted", on = st == "on", analog = 0, attach = "floor", item = craft })
        weighted[name] = { metal = metal, full = p[4] }
        parts[#parts + 1] = name
    end
    engine.register_item_use(craft, function(pointed)
        local u, a = pointed.under, pointed.above
        if not u or not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
        if a.y ~= u.y + 1 or not mcl.redstone_can_stand(u.x, u.y, u.z) then return false end
        engine.set_block(a.x, a.y, a.z, item .. "_off")
        mark(a.x, a.y, a.z)
        use_up()
        return true
    end)
end
mcl.redstone_kinds.weighted = function(x, y, z) plates[x .. "," .. y .. "," .. z] = { x, y, z } end

local function on_it(x, y, z)
    local n = 0
    local function there(px, py, pz) return px > x - 0.1 and px < x + 1.1 and pz > z - 0.1 and pz < z + 1.1 and py > y - 0.2 and py < y + 0.6 end
    for _, it in ipairs(entities.items_near(x + 0.5, y + 0.3, z + 0.5, 1)) do
        if there(it.x, it.y, it.z) then n = n + 1 end      -- (1.7) a dropped stack is one thing
    end
    for _, p in ipairs(entities.get_players()) do if there(p.x, p.y, p.z) then n = n + 1 end end
    for _, e in ipairs(entities.in_radius(x + 0.5, y + 0.3, z + 0.5, 1.2)) do
        local ex, ey, ez = e:get_pos()
        if ex and there(ex, ey, ez) then n = n + 1 end
    end
    return n
end
local function plate_tick(key, c)
    local x, y, z = c[1], c[2], c[3]
    local p = weighted[get(x, y, z)]
    if not p then plates[key] = nil return end
    local n = on_it(x, y, z)
    local level = n > 0 and ceil(15 * min(n, p.full) / p.full) or 0
    if level ~= meta_of(x, y, z) then
        if (level > 0) ~= (meta_of(x, y, z) > 0) then
            mcl.sound("mesecons_button_push", { x + 0.5, y + 0.2, z + 0.5 }, 0.5, level > 0 and 1 or 0.8)
        end
        set(x, y, z, "plate_" .. p.metal .. (level > 0 and "_on" or "_off"), level)
    end
end

-- (what was running when the world was closed)
engine.register_abm({ label = "comparators and weighted plates", interval = 1, chance = 1, nodenames = parts,
    action = function(x, y, z, name)
        local key = x .. "," .. y .. "," .. z
        if weighted[name] then plates[key] = { x, y, z } else comparators[key] = { x, y, z } end
    end })

local since = 0
local previous_update = on_update
function on_update(dt, ...)
    if mcl.playing() and engine.is_authority() and not (engine.is_paused and engine.is_paused()) then
        since = since + min(dt, 0.25)
        if since >= 0.1 then
            since = 0
            for key, c in pairs(comparators) do comparator_tick(key, c) end
            for key, c in pairs(plates) do plate_tick(key, c) end
        end
    end
    if previous_update then return previous_update(dt, ...) end
end

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if not sneaking and block:find("^comparator_") then
        if not repeat_click then mcl.ask_world("comparator", x, y, z) end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

-- ---- trapped chest: gives out as much as there are players looking into it ----
local today = engine.get_date and engine.get_date()
local gift = today and today.month == 12 and today.day == 25
local PICTURE = gift and "mcl_trapped_gift.png" or "mcl_chest_model_trapped.png"
for _, c in ipairs({ { "trapped_chest", "mcl_trapped_chest" }, { "trapped_chest_open", "mcl_trapped_chest_base", false } }) do
    containers.register(c[1], {
        description = "Trapped Chest", lists = { main = 27 }, texture = PICTURE, in_creative = c[3], drops = "trapped_chest",
        props = { model = "models/" .. c[2] .. ".geo.json", model_texture = PICTURE, rotation = "facing",
                  transparent = true, joins = "mcl_redstone" },
    })
    add(c[1], { kind = "trapped", on = true, analog = 2 })
end
mcl.register_lid_chest("trapped_chest", "trapped_chest_open", PICTURE)
mcl.shapeless("trapped_chest", 1, { "chest", "tripwire_hook" })
-- (mcl_crafting, where the world runs: how many have this chest open now)
function mcl.chest_viewers(x, y, z, n)
    local name = get(x, y, z)
    if name ~= "trapped_chest" and name ~= "trapped_chest_open" then return end
    engine.set_block_meta(x, y, z, name, (meta_of(x, y, z) & 3) | (min(15, n) << 2))
    mark(x, y, z)
end

mcl.creative_add("Functional Blocks", { "redstone_block", "comparator", "daylight_sensor", "light_weighted_pressure_plate",
    "heavy_weighted_pressure_plate", "trapped_chest" })

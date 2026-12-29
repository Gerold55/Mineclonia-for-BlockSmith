-- 1.5: the hopper, which moves things along from container to container, and the dropper. Also what the dispenser
-- and dropper share: facing any of six ways, and putting things into containers.
local containers = require("containers")
local floor, abs, random, min = math.floor, math.abs, math.random, math.min
local get = engine.get_block_name
local H = {}
mcl.hopper = H

local function split(s)
    local name, meta = s:match("^([^|]+)|(.*)$")
    return name or s, meta or ""
end

-- ---- "boxes": a container block, or a cart that carries things ----
local function block_box(x, y, z)
    local def = containers.defs[get(x, y, z)]
    if not def or not next(def.lists) then return nil end
    local h = containers.at(x, y, z)
    for list, n in pairs(def.lists) do if h:size(list) < n then h:resize(list, n) end end
    local kind = get(x, y, z)
    if kind:find("^furnace") then kind = "furnace" end
    return { kind = kind, size = function(list) return h:size(list) end,
             get = function(list, i) return h:stack(list, i) end,
             set = function(list, i, name, count, meta)
                 if name then h:set_stack(list, i, name, count, meta) else h:set_stack(list, i) end
             end }
end

local function cart_box(e)
    local items = e.data and (e.name == "mcl:chest_minecart" and e.data.items or e.name == "mcl:hopper_minecart" and e.data.hopper)
    local slots = e.name == "mcl:chest_minecart" and 27 or e.name == "mcl:hopper_minecart" and 5
    if not slots then return nil end
    if not items then
        items = {}
        for i = 1, slots do items[i] = 0 end
        if slots == 27 then e.data.items = items else e.data.hopper = items end
    end
    return { kind = "cart", cart = e, size = function() return slots end,
             get = function(_, i) local s = items[i] if s and s ~= 0 then return s[1], s[2], s[3] end end,
             set = function(_, i, name, count, meta) items[i] = name and { name, count, meta or "" } or 0 end }
end
H.cart_box = cart_box

local function cart_at(x, y, z, except)
    for _, e in ipairs(entities.in_radius(x + 0.5, y + 0.4, z + 0.5, 0.9)) do
        if e.id ~= except then
            local ex, ey, ez = e:get_pos()
            if ex and floor(ex) == x and floor(ez) == z and ey >= y - 0.2 and ey < y + 1 then
                local box = cart_box(e)
                if box then return box end
            end
        end
    end
end
local function any_box(x, y, z) return block_box(x, y, z) or cart_at(x, y, z) end

-- which slots of `box` take `item`, coming from "above" or the "side"
local function inlets(box, item, from)
    local k = box.kind
    if k == "furnace" then
        if from == "above" then return { { "input", 1 } } end
        return require("furnaces").fuel_time(item) > 0 and { { "fuel", 1 } } or {}
    elseif k == "brewing_stand" then
        if from == "above" then return { { "input", 1 } } end
        if item:find("potion") or item:find("_bottle") then return { { "bottles", 1, 1 }, { "bottles", 2, 1 }, { "bottles", 3, 1 } } end
        return {}
    end
    local out = {}
    for i = 1, box.size("main") do out[#out + 1] = { "main", i } end
    return out
end
-- ...and which of its slots can be taken from underneath
local function outlets(box)
    local k = box.kind
    local out = {}
    if k == "furnace" then return { { "output", 1 } } end
    if k == "brewing_stand" then return { { "bottles", 1 }, { "bottles", 2 }, { "bottles", 3 } } end
    for i = 1, box.size("main") do out[#out + 1] = { "main", i } end
    return out
end

-- one of `item` into the box; false when there is no room for it
local function insert(box, item, meta, from)
    local places = inlets(box, item, from)
    for pass = 1, 2 do
        for _, p in ipairs(places) do
            local name, count, m = box.get(p[1], p[2])
            local top = p[3] or mcl.max_stack(item)
            if pass == 1 and name == item and (m or "") == (meta or "") and count < top then
                box.set(p[1], p[2], name, count + 1, m)
                return true
            elseif pass == 2 and not name then
                box.set(p[1], p[2], item, 1, meta)
                return true
            end
        end
    end
    return false
end
H.insert, H.any_box = insert, any_box

-- one thing from the first of those slots into `to`
local function move_one(from_box, places, to_box, from)
    for _, p in ipairs(places) do
        local name, count, meta = from_box.get(p[1], p[2])
        if name and insert(to_box, name, meta, from) then
            if count > 1 then from_box.set(p[1], p[2], name, count - 1, meta) else from_box.set(p[1], p[2]) end
            return true
        end
    end
    return false
end

-- loose items in the block above (or in the bowl)
local function swallow(box, x, y, z)
    for _, it in ipairs(entities.items_near(x + 0.5, y + 1.1, z + 0.5, 1)) do
        if it.x >= x and it.x < x + 1 and it.z >= z and it.z < z + 1 and it.y >= y + 0.5 and it.y < y + 2 then
            local name, meta = split(it.item)
            local took = false
            for _ = 1, it.count do
                if not insert(box, name, meta, "above") then break end
                entities.take_item(it.id)
                took = true
            end
            if took then return true end
        end
    end
    return false
end

-- ---- the hopper ----
mcl.item("hopper", "Hopper", "mcl_hopper.png")
mcl.shaped("hopper", 1, { "i i", "ici", " i " }, { i = "iron_ingot", c = "chest" })
local OUT = { [0] = { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }
local hoppers = {}
for _, name in ipairs({ "hopper", "hopper_down" }) do
    containers.register(name, { description = "Hopper", lists = { main = 5 }, texture = "mcl_hopper_outside.png",
        tool = "pickaxe", drops = "hopper", in_creative = false,
        props = { model = "models/mcl_" .. name .. ".json", transparent = true, cutout = true, hardness = 3, needs_tool = true,
                  rotation = name == "hopper" and "facing" or nil, joins = "mcl_redstone" } })
    mcl.register_screen(name, { title = "Hopper", image = "mcl_gui_hopper.png", tx = 8, ty = 6, h = 133, inv_y = 51,
        lists = { main = 5 }, slots = { { "main", 1, 44, 20 }, { "main", 2, 62, 20 }, { "main", 3, 80, 20 },
                                        { "main", 4, 98, 20 }, { "main", 5, 116, 20 } } })
end

engine.register_item_use("hopper", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
    local dx, dz = u.x - a.x, u.z - a.z
    if u.y == a.y and (dx ~= 0 or dz ~= 0) then                -- against a side: its spout goes into that block
        engine.set_block_meta(a.x, a.y, a.z, "hopper", dz < 0 and 0 or dx > 0 and 1 or dz > 0 and 2 or 3)
    else
        engine.set_block(a.x, a.y, a.z, "hopper_down")
    end
    if on_block_placed then on_block_placed(a.x, a.y, a.z, get(a.x, a.y, a.z)) end
    engine.swing_hand()
    if not engine.is_creative() then
        local slot = hotbar.get_active_slot()
        local name, count = hotbar.get_slot(slot)
        if count > 1 then hotbar.set_slot(slot, name, count - 1) else hotbar.set_slot(slot, "air", 0) end
    end
    return true
end)

local function work(x, y, z, name)
    if mcl.redstone_powered(x, y, z) then return end            -- (power locks it)
    local me = block_box(x, y, z)
    if not me then return end
    local d, from = { 0, -1, 0 }, "above"
    if name == "hopper" then
        local o = OUT[(tonumber(engine.get_metadata(x, y, z)) or 0) % 4]
        d, from = { o[1], 0, o[2] }, "side"
    end
    local target = any_box(x + d[1], y + d[2], z + d[3])
    if target then move_one(me, outlets({ kind = "x", size = me.size }), target, from) end
    local above = any_box(x, y + 1, z)
    if above then move_one(above, outlets(above), me, "above")
    else swallow(me, x, y, z) end
end

engine.register_abm({ label = "hoppers", interval = 1, chance = 1, nodenames = { "hopper", "hopper_down" },
    action = function(x, y, z, name) hoppers[x .. "," .. y .. "," .. z] = { x, y, z } end })

local since = 0
local previous_update = on_update
function on_update(dt, ...)
    if mcl.playing() and engine.is_authority() and not (engine.is_paused and engine.is_paused()) then
        since = since + min(dt, 0.4)
        if since >= 0.4 then                                    -- (eight ticks a move, as in Minecraft)
            since = 0
            for key, c in pairs(hoppers) do
                local name = get(c[1], c[2], c[3])
                if name == "hopper" or name == "hopper_down" then work(c[1], c[2], c[3], name) else hoppers[key] = nil end
            end
        end
    end
    if previous_update then return previous_update(dt, ...) end
end
local previous_placed = on_block_placed
function on_block_placed(x, y, z, block, ...)
    if block == "hopper" or block == "hopper_down" then hoppers[x .. "," .. y .. "," .. z] = { x, y, z } end
    if previous_placed then return previous_placed(x, y, z, block, ...) end
end

-- ---- dropper and dispenser: six ways to face ----
local DIR = { [0] = { 0, 0, -1 }, { 1, 0, 0 }, { 0, 0, 1 }, { -1, 0, 0 } }
function mcl.mouth(x, y, z)                    -- the way the front of the dropper or dispenser there looks
    local name = get(x, y, z)
    if name:find("_up$") then return { 0, 1, 0 } end
    if name:find("_down$") then return { 0, -1, 0 } end
    return DIR[(tonumber(engine.get_metadata(x, y, z)) or 0) % 4]
end

local SLOTS9 = {}
for i = 1, 9 do SLOTS9[i] = { "main", i, 62 + ((i - 1) % 3) * 18, 17 + (i - 1) // 3 * 18 } end
local function six_screen(name, title)
    mcl.register_screen(name, { title = title, image = "mcl_gui_dispenser.png", tx = 8, ty = 5, h = 166, inv_y = 84,
        lists = { main = 9 }, slots = SLOTS9 })
end
local sides = { top = "mcl_furnace_top.png", bottom = "mcl_furnace_top.png", sides = "mcl_furnace_side.png" }
containers.register("dropper", { description = "Dropper", lists = { main = 9 }, tool = "pickaxe",
    texture = { top = sides.top, bottom = sides.bottom, sides = sides.sides, front = "mcl_dropper_front.png" },
    props = { rotation = "facing", hardness = 3.5, needs_tool = true } })
for _, b in ipairs({ { "dropper", "Dropper", "mcl_dropper_vertical.png" }, { "dispenser", "Dispenser", "mcl_dispenser_vertical.png" } }) do
    for _, way in ipairs({ "up", "down" }) do
        containers.register(b[1] .. "_" .. way, { description = b[2], lists = { main = 9 }, tool = "pickaxe", drops = b[1],
            in_creative = false,
            texture = { top = way == "up" and b[3] or sides.top, bottom = way == "down" and b[3] or sides.bottom,
                        sides = sides.sides },
            props = { hardness = 3.5, needs_tool = true } })
        six_screen(b[1] .. "_" .. way, b[2])
    end
end
six_screen("dropper", "Dropper")
mcl.shaped("dropper", 1, { "ccc", "c c", "crc" }, { c = "cobble", r = "redstone" })

-- set down looking steeply up or down, it faces you from above or below
for _, item in ipairs({ "dropper", "dispenser" }) do
    engine.register_item_use(item, function(pointed)
        local u, a = pointed.under, pointed.above
        if not u or not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
        local _, pitch = engine.get_player_look()
        local px, _, pz = engine.get_player_position()
        if pitch < -48 then engine.set_block(a.x, a.y, a.z, item .. "_up")
        elseif pitch > 48 then engine.set_block(a.x, a.y, a.z, item .. "_down")
        else
            local dx, dz = px - (a.x + 0.5), pz - (a.z + 0.5)
            engine.set_block_meta(a.x, a.y, a.z, item, abs(dx) > abs(dz) and (dx > 0 and 1 or 3) or (dz > 0 and 2 or 0))
        end
        if on_block_placed then on_block_placed(a.x, a.y, a.z, get(a.x, a.y, a.z)) end
        engine.swing_hand()
        if not engine.is_creative() then
            local slot = hotbar.get_active_slot()
            local name, count = hotbar.get_slot(slot)
            if count > 1 then hotbar.set_slot(slot, name, count - 1) else hotbar.set_slot(slot, "air", 0) end
        end
        return true
    end)
end

-- one thing at random goes into the container in front, or is thrown out
local function drop(x, y, z)
    local c = containers.at(x, y, z)
    local full = {}
    for i = 1, c:size("main") do if c:stack("main", i) then full[#full + 1] = i end end
    local mid = { x + 0.5, y + 0.5, z + 0.5 }
    if #full == 0 then mcl.sound("default_place_node_metal", mid, 0.6, 1.8) return end
    local i = full[random(#full)]
    local item, count, meta = c:stack("main", i)
    local d = mcl.mouth(x, y, z)
    local box = any_box(x + d[1], y + d[2], z + d[3])
    if box then
        if not insert(box, item, meta, d[2] < 0 and "above" or "side") then return end
    else
        engine.drop_item((meta or "") ~= "" and item .. "|" .. meta or item, 1,
            x + 0.5 + d[1] * 0.75, y + 0.45 + d[2] * 0.75, z + 0.5 + d[3] * 0.75, d[1] * 4, d[2] * 4 + 1, d[3] * 4, 0.6)
        mcl.sound("default_place_node_metal", mid, 0.7, 1.2)
    end
    if count > 1 then c:set_stack("main", i, item, count - 1, meta) else c:set_stack("main", i) end
end
for _, n in ipairs({ "dropper", "dropper_up", "dropper_down" }) do mcl.redstone_triggers[n] = drop end

mcl.creative_add("Functional Blocks", { "hopper", "dropper" })

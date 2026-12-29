-- Redstone, as it arrived in Alpha: dust, torches, levers, buttons, pressure plates, the iron door (and TNT).
--
-- How power works (Minecraft's rules, kept simple):
--   * a lever, button, pressure plate or torch that is on powers what is next to it
--   * a solid block is powered by a lever or button fixed to it, a plate on it, a torch under it, or dust
--     on it or running into it
--   * dust next to a source (or a block powered by one) carries 15, losing 1 for each block along
--   * a torch goes out while the block it is fixed to is powered
-- Changes are worked out ten times a second, so a torch adds a tenth of a second.

local floor = math.floor
local TICK = 0.1

-- ---- items and the ore ----
mcl.item("redstone", "Redstone Dust")
mcl.item("redstone_torch", "Redstone Torch", "mcl_rtorch_on.png")
mcl.item("lever", "Lever", "mcl_lever.png")
-- (buttons and plates show as their 3D shapes in the inventory, the hand and lying about)
local function shaped_item(name, description, image, shape)
    mcl.item(name, description, image, { item_model = "models/mcl_" .. shape .. "_item.json" })
end
shaped_item("stone_button", "Stone Button", "mcl_stone.png", "button_stone")
shaped_item("wooden_button", "Oak Button", "mcl_planks.png", "button_wood")          -- (1.4)
shaped_item("stone_pressure_plate", "Stone Pressure Plate", "mcl_stone.png", "plate_stone")
shaped_item("wooden_pressure_plate", "Oak Pressure Plate", "mcl_planks.png", "plate_wood")
-- (1.13) every wood has its own button and plate
local MORE_WOODS = { spruce = "Spruce", birch = "Birch", jungle = "Jungle", acacia = "Acacia", dark_oak = "Dark Oak", crimson = "Crimson", warped = "Warped" }
local WOOD_ORDER = { "spruce", "birch", "jungle", "acacia", "dark_oak", "crimson", "warped" }
for _, w in ipairs(WOOD_ORDER) do
    local tex = "mcl_" .. w .. "_planks.png"
    shaped_item(w .. "_button", MORE_WOODS[w] .. " Button", tex, "button_wood_" .. w)
    shaped_item(w .. "_pressure_plate", MORE_WOODS[w] .. " Pressure Plate", tex, "plate_wood_" .. w)
    mcl.shaped(w .. "_button", 1, { "p" }, { p = w .. "_planks" })
    mcl.shaped(w .. "_pressure_plate", 1, { "pp" }, { p = w .. "_planks" })
end
mcl.item("iron_door", "Iron Door")
mcl.item("repeater", "Redstone Repeater")

engine.register_block("redstone_ore", 1, 1, 1, "mcl_redstone_ore.png", nil, {
    description = "Redstone Ore", hardness = 3, tool = "pickaxe", needs_tool = true, harvest_level = 2,
    drops = "redstone", groups = { stone = 1, ore = 1 },
})

mcl.shaped("redstone_torch", 1, { "r", "s" }, { r = "redstone", s = "stick" })
mcl.shaped("lever", 1, { "s", "c" }, { s = "stick", c = "cobble" })
mcl.shaped("stone_button", 1, { "s" }, { s = "stone" })            -- (1.4: one stone)
mcl.shaped("wooden_button", 1, { "p" }, { p = "planks" })
mcl.shaped("stone_pressure_plate", 1, { "ss" }, { s = "stone" })
mcl.shaped("wooden_pressure_plate", 1, { "pp" }, { p = "planks" })
mcl.shaped("iron_door", 3, { "ii", "ii", "ii" }, { i = "iron_ingot" })      -- (1.8: three)
mcl.shaped("repeater", 1, { "trt", "sss" }, { t = "redstone_torch", r = "redstone", s = "stone" })

-- ---- blocks ----
local info = {}     -- block name -> { kind, on, item, attach = "floor" | "wall" }

local function part(name, kind, on, item, attach, model, extra)
    local def = { description = name, model = model, walkable = false, transparent = true, cutout = true,
        hardness = 0.2, drops = item, pick = item, in_creative = false, waterloggable = false,
        joins = "mcl_redstone", rotation = attach == "wall" and "facing" or nil }
    for k, v in pairs(extra or {}) do def[k] = v end
    engine.register_block(name, 1, 1, 1, "mcl_redstone.png", nil, def)
    info[name] = { kind = kind, on = on, item = item, attach = attach }
end

for _, st in ipairs({ "off", "on" }) do
    local on = st == "on"
    -- (1.16) dust by itself shows as a cross, and can be clicked into a dot that powers nothing
    for _, dotted in ipairs({ false, true }) do
        local name = (dotted and "wire_dot_" or "wire_") .. st
        part(name, "wire", on, "redstone", "floor", "models/mcl_wire_dot_" .. st .. ".json", {
            hardness = 0, connects_to = { "mcl_redstone" }, connect_model = "models/mcl_wire_arm_" .. st .. ".json",
            connect_steps = true, update_diagonals = true, selection_arms = true, connect_step_model = "models/mcl_wire_rise_" .. st .. ".json",
            connect_center_models = not dotted and { [0] = "models/mcl_wire_cross_" .. st .. ".json" } or nil,
            selection_box = { 0.3125, 0, 0.3125, 0.6875, 0.1, 0.6875 } })      -- (1.9: it grows with the connections)
        info[name].dot = dotted
    end
    local glow = on and { light = 7, light_color = "#ff4020", hardness = 0 } or { hardness = 0 }
    glow.selection_box = { 0.4, 0, 0.4, 0.6, 0.65, 0.6 }
    part("rtorch_" .. st, "torch", on, "redstone_torch", "floor", "models/mcl_rtorch_" .. st .. ".json", glow)
    local wall = on and { light = 7, light_color = "#ff4020", hardness = 0 } or { hardness = 0 }
    wall.selection_box = { 0.35, 0.2, 0.6, 0.65, 0.85, 1 }
    part("rtorch_wall_" .. st, "torch", on, "redstone_torch", "wall", "models/mcl_rtorch_wall_" .. st .. ".json", wall)
    part("lever_floor_" .. st, "lever", on, "lever", "floor", "models/mcl_lever_floor_" .. st .. ".json",
        { rotation = "facing", selection_box = { 0.25, 0, 0.25, 0.75, 0.6, 0.75 } })
    part("lever_ceiling_" .. st, "lever", on, "lever", "ceiling", "models/mcl_lever_ceiling_" .. st .. ".json",
        { rotation = "facing", selection_box = { 0.25, 0.4, 0.25, 0.75, 1, 0.75 } })            -- (1.3)
    part("lever_" .. st, "lever", on, "lever", "wall", "models/mcl_lever_" .. st .. ".json",
        { selection_box = { 0.3, 0.1, 0.45, 0.7, 0.9, 1 } })
    part("button_" .. st, "button", on, "stone_button", "wall", "models/mcl_button_" .. st .. ".json",
        { selection_box = { 0.3, 0.35, on and 0.9 or 0.85, 0.7, 0.65, 1 }, tool = "pickaxe", hardness = 0.5 })
    part("wood_button_" .. st, "button", on, "wooden_button", "wall", "models/mcl_wood_button_" .. st .. ".json",
        { selection_box = { 0.3, 0.35, on and 0.9 or 0.85, 0.7, 0.65, 1 }, tool = "axe", hardness = 0.5 })
    -- (1.8) buttons go on floors and ceilings too
    for kind, item in pairs({ button = "stone_button", wood_button = "wooden_button" }) do
        for where, box in pairs({ floor = { 0.3, 0, 0.35, 0.7, 0.15, 0.65 }, ceiling = { 0.3, 0.85, 0.35, 0.7, 1, 0.65 } }) do
            part(kind .. "_" .. where .. "_" .. st, "button", on, item, where,
                 "models/mcl_" .. kind .. "_" .. where .. "_" .. st .. ".json", { rotation = "facing", selection_box = box,
                   tool = kind == "button" and "pickaxe" or "axe", hardness = 0.5 })
        end
    end
    for kind, item in pairs({ stone = "stone_pressure_plate", wood = "wooden_pressure_plate" }) do
        part("plate_" .. kind .. "_" .. st, "plate", on, item, "floor", "models/mcl_plate_" .. kind .. "_" .. st .. ".json",
            { selection_box = { 0.05, 0, 0.05, 0.95, 0.07, 0.95 } })
    end
    -- (1.16) polished blackstone's button and plate, which work as stone's do
    part("button_blackstone_" .. st, "button", on, "polished_blackstone_button", "wall", "models/mcl_button_blackstone_" .. st .. ".json",
        { selection_box = { 0.3, 0.35, on and 0.9 or 0.85, 0.7, 0.65, 1 }, tool = "pickaxe", hardness = 0.5 })
    for where, box in pairs({ floor = { 0.3, 0, 0.35, 0.7, 0.15, 0.65 }, ceiling = { 0.3, 0.85, 0.35, 0.7, 1, 0.65 } }) do
        part("button_blackstone_" .. where .. "_" .. st, "button", on, "polished_blackstone_button", where,
             "models/mcl_button_blackstone_" .. where .. "_" .. st .. ".json",
             { rotation = "facing", selection_box = box, tool = "pickaxe", hardness = 0.5 })
    end
    part("plate_blackstone_" .. st, "plate", on, "polished_blackstone_pressure_plate", "floor",
        "models/mcl_plate_blackstone_" .. st .. ".json", { selection_box = { 0.05, 0, 0.05, 0.95, 0.07, 0.95 } })
    for _, w in ipairs(WOOD_ORDER) do                                    -- (1.13)
        local item = w .. "_button"
        part("wood_button_" .. w .. "_" .. st, "button", on, item, "wall", "models/mcl_wood_button_" .. w .. "_" .. st .. ".json",
            { selection_box = { 0.3, 0.35, on and 0.9 or 0.85, 0.7, 0.65, 1 }, tool = "axe", hardness = 0.5 })
        for where, box in pairs({ floor = { 0.3, 0, 0.35, 0.7, 0.15, 0.65 }, ceiling = { 0.3, 0.85, 0.35, 0.7, 1, 0.65 } }) do
            part("wood_button_" .. w .. "_" .. where .. "_" .. st, "button", on, item, where,
                 "models/mcl_wood_button_" .. w .. "_" .. where .. "_" .. st .. ".json",
                 { rotation = "facing", selection_box = box, tool = "axe", hardness = 0.5 })
        end
        part("plate_wood_" .. w .. "_" .. st, "plate", on, w .. "_pressure_plate", "floor",
            "models/mcl_plate_wood_" .. w .. "_" .. st .. ".json", { selection_box = { 0.05, 0, 0.05, 0.95, 0.07, 0.95 } })
    end
end
-- Repeaters: a block for each delay (1-4 redstone ticks), on or off, locked or not. Metadata: which way the
-- output looks (0 north, 1 east, 2 south, 3 west).
local repeaters = {}
for delay = 1, 4 do
    for _, st in ipairs({ "off", "on" }) do
        for _, lock in ipairs({ "", "_locked" }) do
            local name = "repeater_" .. delay .. "_" .. st .. lock
            part(name, "repeater", st == "on", "repeater", "floor", "models/mcl_" .. name .. ".json",
                { rotation = "facing", selection_box = { 0, 0, 0, 1, 0.125, 1 } })
            info[name].delay, info[name].locked = delay, lock ~= ""
            repeaters[#repeaters + 1] = name
        end
    end
end

for _, half in ipairs({ "bottom", "top" }) do
    engine.register_block("iron_door_" .. half, 1, 1, 1, "mcl_iron_door_" .. half .. ".png", nil, {
        description = "Iron Door", pattern = "door", hardness = 5, tool = "pickaxe", drops = "",
        pick = "iron_door", in_creative = false,
    })
end

-- ---- looking around ----
local NEAR = { { 0, 0, -1 }, { 1, 0, 0 }, { 0, 0, 1 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 } }
local BEHIND = { [0] = { 0, 1 }, [1] = { -1, 0 }, [2] = { 0, -1 }, [3] = { 1, 0 } }     -- wall parts: facing -> wall

local function get(x, y, z) return engine.get_block_name(x, y, z) end

-- a whole block that power goes through (a double slab is one, a single slab isn't)
local function solid(x, y, z)
    local name = get(x, y, z)
    if mcl.slabs and mcl.slabs[name] then return (tonumber(engine.get_metadata(x, y, z)) or 0) & 3 == 2 end
    return engine.is_opaque(x, y, z)
end
-- (1.14) redstone dust can also lie on glass
local function glassy(x, y, z) local n = get(x, y, z) return n == "glass" or n:find("stained_glass$") ~= nil end
-- something a part can stand on: a whole block, or a slab in the upper half
local function can_stand(x, y, z)
    if mcl.slabs and mcl.slabs[get(x, y, z)] then return (tonumber(engine.get_metadata(x, y, z)) or 0) & 3 ~= 0 end
    return solid(x, y, z)
end

-- (1.3) a top slab or upside-down stairs: things stand on it and dust climbs onto it, but power doesn't go through
-- it, or back down off it
local function half(x, y, z)
    local name = get(x, y, z)
    local meta = function() return tonumber(engine.get_metadata(x, y, z)) or 0 end
    if mcl.slabs and mcl.slabs[name] then return meta() & 3 == 1 end
    return name:find("stairs", 1, true) ~= nil and meta() & 4 ~= 0
end

local OUT = { [0] = { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }     -- a repeater's output, by its metadata
local function facing(x, y, z) return (tonumber(engine.get_metadata(x, y, z)) or 0) % 4 end
-- does the repeater at rx, ry, rz put its output into x, y, z?
local function into(rx, ry, rz, x, y, z)
    local i = info[get(rx, ry, rz)]
    if i and i.out then return rx + i.out[1] == x and ry + i.out[2] == y and rz + i.out[3] == z end       -- (1.11: any of six)
    local o = OUT[facing(rx, ry, rz)]
    return ry == y and rx + o[1] == x and rz + o[2] == z
end

-- the block a part is fixed to
local function support(x, y, z, i)
    if i.attach == "floor" then return x, y - 1, z end
    if i.attach == "ceiling" then return x, y + 1, z end
    local b = BEHIND[(tonumber(engine.get_metadata(x, y, z)) or 0) % 4]
    return x + b[1], y, z + b[2]
end

-- where wire goes from x, y, z in horizontal direction d: the same height, one up or one down
local function wire_next(x, y, z, d)
    local nx, nz = x + d[1], z + d[3]
    local i = info[get(nx, y, nz)]
    if i and i.kind == "wire" then return nx, y, nz end
    if not solid(x, y + 1, z) then
        i = info[get(nx, y + 1, nz)]
        if i and i.kind == "wire" and (can_stand(nx, y, nz) or glassy(nx, y, nz)) then return nx, y + 1, nz end
    end
    if not solid(nx, y, nz) then
        i = info[get(nx, y - 1, nz)]
        if i and i.kind == "wire" then return nx, y - 1, nz end
    end
end

local function dotted(x, y, z) local i = info[get(x, y, z)] return i ~= nil and i.dot == true end

-- does the wire at x, y, z run into its neighbour in direction d?
local function points(x, y, z, d)
    local joins, n = {}, 0
    for k = 1, 4 do
        local e = NEAR[k]
        local i = info[get(x + e[1], y, z + e[3])]
        local part_there = i and i.kind ~= "wire"
        if part_there and i.kind == "repeater" then          -- only its two ends take dust
            local o = OUT[facing(x + e[1], y, z + e[3])]
            part_there = (o[1] ~= 0) == (e[1] ~= 0)
        elseif part_there and i.out then                     -- only an observer's back
            part_there = i.out[1] == -e[1] and i.out[3] == -e[3]
        end
        if wire_next(x, y, z, e) or part_there then joins[k] = true; n = n + 1 end
    end
    if n == 0 then return not dotted(x, y, z) end
    local back = (d + 1) % 4 + 1
    if n == 1 then return joins[d] or joins[back] or false end
    return joins[d] or false
end

-- how much a part gives out: 0 (off) to 15. A part with `analog` keeps its strength in its metadata, above the
-- `analog` lowest bits (which way it faces); dust keeps the whole number.
local function level(x, y, z, i)
    if not i.on then return 0 end
    if i.analog then return (tonumber(engine.get_metadata(x, y, z)) or 0) >> i.analog end
    if i.kind == "wire" then
        local m = tonumber(engine.get_metadata(x, y, z)) or 0
        return m > 0 and m or 15
    end
    return 15
end
-- parts that only put out into the block in front of them
local ONE_WAY = { repeater = true, comparator = true, observer = true }

-- the strength the solid block at x, y, z is powered with (false: not at all). strong: only by things that also feed dust
local function block_powered(x, y, z, strong)
    if not solid(x, y, z) or half(x, y, z) then return false end
    local best = 0
    for k, d in ipairs(NEAR) do
        local nx, ny, nz = x + d[1], y + d[2], z + d[3]
        local i = info[get(nx, ny, nz)]
        if i and i.on then
            local given = false
            if i.kind == "lever" or i.kind == "button" or i.kind == "plate" or i.kind == "weighted" then
                local sx, sy, sz = support(nx, ny, nz, i)
                given = sx == x and sy == y and sz == z
            elseif ONE_WAY[i.kind] then
                given = into(nx, ny, nz, x, y, z)
            elseif (i.kind == "detector" or i.kind == "trapped") and k == 5 then
                given = true                                  -- a detector rail or trapped chest powers what is under it
            elseif i.kind == "torch" and k == 6 then
                given = true                                  -- a torch powers the block above it
            elseif i.kind == "wire" and not strong then
                given = (k == 5 and not i.dot) or (k <= 4 and points(nx, ny, nz, (k + 1) % 4 + 1))   -- dust on it, or into it
            end
            if given then best = math.max(best, level(nx, ny, nz, i)) end
        end
    end
    return best > 0 and best or false
end

-- is something that uses power (a door, TNT) at x, y, z being given any?
-- `skip` = { dx, dy, dz }: a side that doesn't count (a piston's own face)
local function powered(x, y, z, skip)
    for k, d in ipairs(NEAR) do repeat
        if skip and d[1] == skip[1] and d[2] == skip[2] and d[3] == skip[3] then break end
        local nx, ny, nz = x + d[1], y + d[2], z + d[3]
        local i = info[get(nx, ny, nz)]
        if i then
            if level(nx, ny, nz, i) > 0 then
                if ONE_WAY[i.kind] then
                    if into(nx, ny, nz, x, y, z) then return true end
                elseif i.kind ~= "wire" then return true end
                if i.kind == "wire" and ((k == 5 and not i.dot) or (k <= 4 and points(nx, ny, nz, (k + 1) % 4 + 1))) then return true end
            end
        elseif block_powered(nx, ny, nz) then
            return true
        end
    until true end
    return false
end

-- ---- what needs looking at ----
local dirty = {}        -- "x,y,z" -> { x, y, z }
local urgent = false    -- something was just flicked, pressed or placed: work it out this frame, not at the next tick
local function mark(x, y, z) dirty[x .. "," .. y .. "," .. z] = { x, y, z } end
mcl.redstone_update = mark
--- the same, worked out this frame instead of at the next redstone tick
function mcl.redstone_now(x, y, z) mark(x, y, z) urgent = true end

local function swap(x, y, z, name)
    local i = info[name]
    if i and (i.attach == "wall" or i.kind == "repeater" or i.kind == "lever" or i.kind == "button") then
        engine.set_block_meta(x, y, z, name, (tonumber(engine.get_metadata(x, y, z)) or 0) % 4)
    else
        engine.set_block(x, y, z, name)
    end
    mark(x, y, z)
    local k = i and i.kind                       -- what a player works acts at once, as in Minecraft
    if k == "lever" or k == "button" or k == "plate" or k == "weighted" then urgent = true end
end

local function click(x, y, z, on)
    local wood = engine.get_block_name(x, y, z):find("wood", 1, true)       -- (1.9: wood clicks like wood)
    mcl.sound(wood and "mesecons_button_push_wood" or "mesecons_button_push", { x + 0.5, y + 0.5, z + 0.5 }, 0.5, on and 1 or 0.8)
end

-- ---- dust: the whole connected line at once ----
local function fed(x, y, z)          -- the strength a piece of dust gets straight from a source (0: none)
    local best = 0
    for _, d in ipairs(NEAR) do
        local nx, ny, nz = x + d[1], y + d[2], z + d[3]
        local i = info[get(nx, ny, nz)]
        if i then
            if i.kind ~= "wire" and (not ONE_WAY[i.kind] or into(nx, ny, nz, x, y, z)) then
                best = math.max(best, level(nx, ny, nz, i))
            end
        else
            best = math.max(best, block_powered(nx, ny, nz, true) or 0)
        end
    end
    return best
end

local function solve_wire(x, y, z, done)
    local list, index = { { x, y, z } }, { [x .. "," .. y .. "," .. z] = true }
    local at = 1
    while at <= #list and #list < 1024 do
        local c = list[at]
        at = at + 1
        for k = 1, 4 do
            local nx, ny, nz = wire_next(c[1], c[2], c[3], NEAR[k])
            if nx and not index[nx .. "," .. ny .. "," .. nz] then
                index[nx .. "," .. ny .. "," .. nz] = true
                list[#list + 1] = { nx, ny, nz }
            end
        end
    end
    -- spread the power out from the sources, strongest first
    local levels, queue = {}, {}
    for _, c in ipairs(list) do
        local key = c[1] .. "," .. c[2] .. "," .. c[3]
        done[key] = true
        local from = fed(c[1], c[2], c[3])
        if from > 0 then levels[key] = from; queue[#queue + 1] = c end
    end
    table.sort(queue, function(a, b) return levels[a[1] .. "," .. a[2] .. "," .. a[3]] > levels[b[1] .. "," .. b[2] .. "," .. b[3]] end)
    local q = 1
    while q <= #queue do
        local c = queue[q]
        q = q + 1
        local l = levels[c[1] .. "," .. c[2] .. "," .. c[3]]
        if l > 1 then
            for k = 1, 4 do
                local nx, ny, nz = wire_next(c[1], c[2], c[3], NEAR[k])
                local key = nx and (nx .. "," .. ny .. "," .. nz)
                local downhill = key and ny < c[2] and half(c[1], c[2] - 1, c[3])
                if key and not downhill and (levels[key] or 0) < l - 1 then levels[key] = l - 1; queue[#queue + 1] = { nx, ny, nz } end
            end
        end
    end
    local changed = {}
    for _, c in ipairs(list) do
        local power = levels[c[1] .. "," .. c[2] .. "," .. c[3]] or 0
        local keep = dotted(c[1], c[2], c[3])
        if keep then                                  -- (a dot that something has joined is ordinary dust again)
            for k = 1, 4 do
                local e = NEAR[k]
                if wire_next(c[1], c[2], c[3], e) or info[get(c[1] + e[1], c[2], c[3] + e[3])] then keep = false end
            end
        end
        local want = (keep and "wire_dot_" or "wire_") .. (power > 0 and "on" or "off")
        local differs = get(c[1], c[2], c[3]) ~= want
        if differs or (tonumber(engine.get_metadata(c[1], c[2], c[3])) or 0) ~= power then
            if differs then engine.set_block(c[1], c[2], c[3], want) end
            engine.set_block_meta(c[1], c[2], c[3], want, power)
            changed[#changed + 1] = c
        end
    end
    return changed
end

-- ---- everything else ----
local toggles = {}      -- torch position -> times it changed lately (a torch in a loop burns out)
local clock = 0

local function pop(x, y, z, i)
    engine.set_block(x, y, z, "air")
    if not engine.is_creative() then engine.drop_item(i.item, 1, x + 0.5, y + 0.3, z + 0.5) end
    mark(x, y, z)
end

-- a torch turns a tenth of a second after what it stands on changes
local torches = {}      -- "x,y,z" -> { x, y, z, left = ticks }
local function torch(x, y, z, i, name)
    local sx, sy, sz = support(x, y, z, i)
    local want = not (block_powered(sx, sy, sz) or get(sx, sy, sz) == "redstone_block")
    local key = x .. "," .. y .. "," .. z
    if want == i.on then torches[key] = nil return end
    if not torches[key] then torches[key] = { x, y, z, left = 1 } end
end
local function turn_torch(x, y, z, i, name)
    local sx, sy, sz = support(x, y, z, i)
    local want = not (block_powered(sx, sy, sz) or get(sx, sy, sz) == "redstone_block")
    if want == i.on then return end
    local key = x .. "," .. y .. "," .. z
    local t = toggles[key] or {}
    toggles[key] = t
    while t[1] and clock - t[1] > 3 do table.remove(t, 1) end
    if want and #t >= 8 then return end                        -- burnt out for a few seconds
    t[#t + 1] = clock
    swap(x, y, z, (name:gsub(want and "_off$" or "_on$", want and "_on" or "_off")))
end

-- Doors and fence gates. An iron door is simply open while it has power. The others can be worked by hand too,
-- so they only move when the power changes.
local IRON = { half = { iron_door_bottom = "bottom", iron_door_top = "top" }, bottom = "iron_door_bottom", top = "iron_door_top" }
local door_power = {}
local function door_of(name)
    if IRON.half[name] then return { half = IRON.half[name], bottom = IRON.bottom, top = IRON.top, iron = true } end
    return mcl.DOORS and mcl.DOORS[name]
end
local function door(x, y, z, name)
    local d = door_of(name)
    local by = d.half == "top" and y - 1 or y
    if get(x, by, z) ~= d.bottom or get(x, by + 1, z) ~= d.top then return end
    local want = powered(x, by, z) or powered(x, by + 1, z)
    if not d.iron then
        local key = x .. "," .. by .. "," .. z
        if want == (door_power[key] or false) then return end
        door_power[key] = want or nil
    end
    local meta = tonumber(engine.get_metadata(x, by, z)) or 0
    if (meta & 4 ~= 0) == want then return end
    for dy, half in ipairs({ d.bottom, d.top }) do
        local m = tonumber(engine.get_metadata(x, by + dy - 1, z)) or 0
        engine.set_block_meta(x, by + dy - 1, z, half, want and (m | 4) or (m & ~4))
    end
    local kind = d.iron and "doors_steel_door" or "doors_door"
    mcl.sound(want and kind .. "_open" or kind .. "_close", { x + 0.5, by + 0.5, z + 0.5 }, 0.8)
end
local gate_power = {}
local function gate(x, y, z, name)
    local key, want = x .. "," .. y .. "," .. z, powered(x, y, z)
    if want == (gate_power[key] or false) then return end
    gate_power[key] = want or nil
    local open = name:sub(-5) == "_open"
    if open == want then return end
    engine.set_block_meta(x, y, z, want and name .. "_open" or name:sub(1, -6), (tonumber(engine.get_metadata(x, y, z)) or 0) % 4)
    mcl.sound(want and "doors_door_open" or "doors_door_close", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
end

-- ---- repeaters ----
local pending = {}      -- "x,y,z" -> { x, y, z, left = ticks, on = what it will become }

-- is anything going into the back of the repeater at x, y, z?
local function input(x, y, z)
    local o = OUT[facing(x, y, z)]
    local bx, bz = x - o[1], z - o[2]
    local i = info[get(bx, y, bz)]
    if i then
        if level(bx, y, bz, i) == 0 then return false end
        if ONE_WAY[i.kind] then return into(bx, y, bz, x, y, z) end
        return true
    end
    return block_powered(bx, y, bz) ~= false
end

-- a repeater that is on, feeding this one from the side, holds it as it is
local function held_by_side(x, y, z)
    local o = OUT[facing(x, y, z)]
    for _, side in ipairs({ 1, -1 }) do
        local sx, sz = x + o[2] * side, z + o[1] * side
        local i = info[get(sx, y, sz)]
        if i and ONE_WAY[i.kind] and i.on and into(sx, y, sz, x, y, z) then return true end
    end
    return false
end

local function repeater_name(delay, on, locked)
    return "repeater_" .. delay .. (on and "_on" or "_off") .. (locked and "_locked" or "")
end

local function repeater(x, y, z, i)
    local key = x .. "," .. y .. "," .. z
    local locked = held_by_side(x, y, z)
    if locked ~= i.locked then swap(x, y, z, repeater_name(i.delay, i.on, locked)) end
    if locked then pending[key] = nil
    elseif not pending[key] and input(x, y, z) ~= i.on then
        pending[key] = { x, y, z, left = i.delay, on = not i.on }      -- (a short pulse still gets through)
    end
end

local function repeaters_tick()
    for key, p in pairs(torches) do                  -- (torches due this tick)
        p.left = p.left - 1
        if p.left <= 0 then
            torches[key] = nil
            local name = get(p[1], p[2], p[3])
            local i = info[name]
            if i and i.kind == "torch" then turn_torch(p[1], p[2], p[3], i, name) end
        end
    end
    local due = {}
    for key, p in pairs(pending) do
        p.left = p.left - 1
        if p.left <= 0 then due[#due + 1] = key end
    end
    for _, key in ipairs(due) do
        local p = pending[key]
        pending[key] = nil
        local i = info[get(p[1], p[2], p[3])]
        if i and i.kind == "repeater" and not i.locked then swap(p[1], p[2], p[3], repeater_name(i.delay, p.on, false)) end
    end
end

-- a block that does something as power arrives: mcl.redstone_triggers[name] = function(x, y, z)
mcl.redstone_triggers = {}
-- a block that is looked at whenever something changes beside it: mcl.redstone_watch[name] = function(x, y, z)
mcl.redstone_watch = {}
mcl.redstone_powered = powered
-- a kind of part another mod looks after: mcl.redstone_kinds[kind] = function(x, y, z, info, name)
mcl.redstone_kinds = {}
-- what the parts and powered blocks give out
function mcl.redstone_info(name) return info[name] end
function mcl.redstone_level(x, y, z) local i = info[get(x, y, z)] return i and level(x, y, z, i) or 0 end
function mcl.redstone_block_level(x, y, z) return block_powered(x, y, z) or 0 end
mcl.redstone_solid, mcl.redstone_can_stand, mcl.redstone_into = solid, can_stand, into
-- another mod's block as a source of power while `on` (the detector rail): it powers what is beside and under it
function mcl.redstone_source(name, on) info[name] = { kind = "detector", on = on, attach = "floor" } end
-- another mod's part that behaves as one of these: { kind = "lever", on = , item = , attach = "wall" | "floor" }
function mcl.redstone_add(name, part_info) info[name] = part_info end
local was_powered = {}

local function look(x, y, z)
    local name = get(x, y, z)
    local i = info[name]
    if mcl.redstone_watch[name] then
        mcl.redstone_watch[name](x, y, z)
    elseif i then
        if i.attach then
            local sx, sy, sz = support(x, y, z, i)
            local held
            if i.attach == "floor" then held = can_stand(sx, sy, sz) or (i.kind == "wire" and glassy(sx, sy, sz)) else held = solid(sx, sy, sz) end
            if not held and i.attach == "wall" and get(sx, sy, sz):find("stairs", 1, true) then   -- (1.12: a stair's back is solid)
                local back = ({ [0] = { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } })[(tonumber(engine.get_metadata(sx, sy, sz)) or 0) & 3]
                held = back[1] == x - sx and back[2] == z - sz
            end
            if not held then pop(x, y, z, i) return end
        end
        if i.kind == "torch" then torch(x, y, z, i, name) end
        if i.kind == "repeater" then repeater(x, y, z, i) end
        if mcl.redstone_kinds[i.kind] then mcl.redstone_kinds[i.kind](x, y, z, i, name) end
    elseif mcl.redstone_triggers[name] then
        local key, on = x .. "," .. y .. "," .. z, powered(x, y, z)
        local fresh = on and not was_powered[key]
        was_powered[key] = on or nil                 -- (first: what it does may look at it again)
        if fresh then mcl.redstone_triggers[name](x, y, z) end
    elseif door_of(name) then
        door(x, y, z, name)
    elseif name:find("_fence_gate", 1, true) then
        gate(x, y, z, name)
    elseif name == "tnt" and powered(x, y, z) then
        engine.set_block(x, y, z, "air")
        explosions.prime(x, y, z, { power = 4, breaks_blocks = true, fuse = 4, block = "tnt", drops = 1 })
        mark(x, y, z)
    end
end

local function update()
    if next(dirty) == nil then return end
    local now, cells = dirty, {}
    dirty = {}
    -- everything within two steps of a change (a change can reach through one solid block)
    for _, p in pairs(now) do
        for dx = -2, 2 do
            for dy = -2, 2 do
                for dz = -2, 2 do
                    if math.abs(dx) + math.abs(dy) + math.abs(dz) <= 2 then
                        local x, y, z = p[1] + dx, p[2] + dy, p[3] + dz
                        cells[x .. "," .. y .. "," .. z] = { x, y, z }
                    end
                end
            end
        end
    end
    local done, more = {}, {}
    for key, c in pairs(cells) do
        local i = info[get(c[1], c[2], c[3])]
        if i and i.kind == "wire" and not done[key] then
            for _, w in ipairs(solve_wire(c[1], c[2], c[3], done)) do more[#more + 1] = w end
        end
    end
    -- dust far along the line changed too: look around each of those
    for _, w in ipairs(more) do
        for dx = -2, 2 do
            for dy = -2, 2 do
                for dz = -2, 2 do
                    if math.abs(dx) + math.abs(dy) + math.abs(dz) <= 2 then
                        local x, y, z = w[1] + dx, w[2] + dy, w[3] + dz
                        cells[x .. "," .. y .. "," .. z] = { x, y, z }
                    end
                end
            end
        end
    end
    for _, c in pairs(cells) do look(c[1], c[2], c[3]) end
end

-- ---- buttons and plates ----
local buttons, plates = {}, {}       -- "x,y,z" -> { x, y, z, left }
local plates_now                     -- (below)

local function standing_on(x, y, z)
    local function on(px, py, pz)
        return px > x - 0.25 and px < x + 1.25 and pz > z - 0.25 and pz < z + 1.25 and py > y - 0.2 and py < y + 0.6
    end
    for _, p in ipairs(entities.get_players()) do if on(p.x, p.y, p.z) then return true end end
    for _, e in ipairs(entities.in_radius(x + 0.5, y + 0.3, z + 0.5, 1.2)) do
        local ex, ey, ez = e:get_pos()
        if ex and on(ex, ey, ez) then return true end
    end
    return false
end

local function press_plate(x, y, z)
    local name = get(x, y, z)
    local i = info[name]
    if not i or i.kind ~= "plate" then return end
    local key = x .. "," .. y .. "," .. z
    if not i.on then
        swap(x, y, z, (name:gsub("_off$", "_on")))
        click(x, y, z, true)
    end
    plates[key] = { x, y, z, left = 0.5 }
end

function plates_now()
    for _, p in ipairs(entities.get_players()) do
        local x, y, z = floor(p.x), floor(p.y + 0.2), floor(p.z)
        local i = info[get(x, y, z)]
        if i and i.kind == "plate" then press_plate(x, y, z) end
    end
end

local function step(dt)
    clock = clock + dt
    repeaters_tick()
    -- who has stepped on a plate
    local function check(px, py, pz)
        if not px then return end                  -- (something that has just been removed)
        local x, y, z = floor(px), floor(py + 0.2), floor(pz)
        local i = info[get(x, y, z)]
        if i and i.kind == "plate" then press_plate(x, y, z) end
    end
    for _, p in ipairs(entities.get_players()) do check(p.x, p.y, p.z) end
    for _, e in ipairs(entities.get_all()) do
        -- (1.3) arrows press wooden plates, not stone ones
        if not (e.name or ""):find("arrow", 1, true) then check(e:get_pos())
        else
            local px, py, pz = e:get_pos()
            if px and get(floor(px), floor(py + 0.2), floor(pz)):find("plate_wood", 1, true) then check(px, py, pz) end
            if px then                                   -- (1.4) ...and hit wooden buttons
                for _, d in ipairs({ { 0, 0 }, { 0.2, 0 }, { -0.2, 0 }, { 0, 0.2 }, { 0, -0.2 } }) do
                    local bx, by, bz = floor(px + d[1]), floor(py), floor(pz + d[2])
                    local n = get(bx, by, bz)
                    if info[n] and info[n].kind == "button" and info[n].item ~= "stone_button" and info[n].item ~= "polished_blackstone_button" and not info[n].on then
                        swap(bx, by, bz, (n:gsub("_off$", "_on")))
                        buttons[bx .. "," .. by .. "," .. bz] = { bx, by, bz, left = 1.5 }
                        click(bx, by, bz, true)
                    end
                end
            end
        end
    end
    for key, p in pairs(plates) do
        p.left = p.left - dt
        if p.left <= 0 then
            local name = get(p[1], p[2], p[3])
            local i = info[name]
            if not i or i.kind ~= "plate" or not i.on then plates[key] = nil
            elseif not standing_on(p[1], p[2], p[3]) then
                swap(p[1], p[2], p[3], (name:gsub("_on$", "_off")))
                click(p[1], p[2], p[3], false)
                plates[key] = nil
            end
        end
    end
    for key, b in pairs(buttons) do
        b.left = b.left - dt
        if b.left <= 0 then
            buttons[key] = nil
            local name = get(b[1], b[2], b[3])
            if info[name] and info[name].kind == "button" and info[name].on then
                swap(b[1], b[2], b[3], (name:gsub("_on$", "_off")))
                click(b[1], b[2], b[3], false)
            end
        end
    end
end

local since = 0
local previous_update = on_update
function on_update(dt, ...)
    if mcl.playing() and engine.is_authority() and not (engine.is_paused and engine.is_paused()) then
        since = since + math.min(dt, 0.25)
        if since >= TICK then
            step(since)
            update()
            since = 0
            urgent = false
        else
            plates_now()                        -- a plate answers the moment it is stepped on
            if urgent then urgent = false update() end
        end
    end
    if previous_update then return previous_update(dt, ...) end
end

-- a button or plate left down when the world was closed has no timer: give it one
local pressed = { "button_on", "wood_button_on", "button_floor_on", "wood_button_floor_on", "button_ceiling_on",
                  "wood_button_ceiling_on", "plate_stone_on", "plate_wood_on",
                  "button_blackstone_on", "button_blackstone_floor_on", "button_blackstone_ceiling_on", "plate_blackstone_on" }
for _, w in ipairs(WOOD_ORDER) do
    for _, n in ipairs({ "wood_button_" .. w .. "_on", "wood_button_" .. w .. "_floor_on", "wood_button_" .. w .. "_ceiling_on",
                         "plate_wood_" .. w .. "_on" }) do pressed[#pressed + 1] = n end
end
engine.register_abm({ label = "release buttons and plates", interval = 1, chance = 1,
    nodenames = pressed,
    action = function(x, y, z, name)
        local key = x .. "," .. y .. "," .. z
        if name:find("button", 1, true) then buttons[key] = buttons[key] or { x, y, z, left = 1 }
        else plates[key] = plates[key] or { x, y, z, left = 0 } end
    end })

-- (what was on its way is forgotten when the world closes: look at them again)
engine.register_abm({ label = "repeaters", interval = 1, chance = 1, nodenames = repeaters,
    action = function(x, y, z) mark(x, y, z) end })

-- right-click: one tick longer, round from 4 to 1
function mcl.world_cmd.repeater(who, x, y, z)
    local i = info[get(x, y, z)]
    if not i or i.kind ~= "repeater" or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    pending[x .. "," .. y .. "," .. z] = nil
    swap(x, y, z, repeater_name(i.delay % 4 + 1, i.on, i.locked))
    click(x, y, z, true)
end

-- ---- right-clicking ----
function mcl.world_cmd.wire_shape(who, x, y, z)
    local name = get(x, y, z)
    local i = info[name]
    if not i or i.kind ~= "wire" or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    for k = 1, 4 do
        local e = NEAR[k]
        if wire_next(x, y, z, e) or info[get(x + e[1], y, z + e[3])] then return end    -- (only dust on its own)
    end
    local other = (i.dot and "wire_" or "wire_dot_") .. (i.on and "on" or "off")
    local power = tonumber(engine.get_metadata(x, y, z)) or 0
    engine.set_block(x, y, z, other)
    engine.set_block_meta(x, y, z, other, power)
    mark(x, y, z)
    for _, d in ipairs(NEAR) do mark(x + d[1], y + d[2], z + d[3]) mark(x + d[1] * 2, y + d[2] * 2, z + d[3] * 2) end
    urgent = true
end
local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if block:find("^wire_") and not sneaking and (held == "" or held == "air" or held == "redstone") then
        if not repeat_click then mcl.ask_world("wire_shape", x, y, z) end
        return true
    end
    local i = info[block]
    if not sneaking and i and i.kind == "repeater" then
        if not repeat_click then mcl.ask_world("repeater", x, y, z) end
        return true
    end
    if not sneaking and i and (i.kind == "lever" or i.kind == "button") then
        if not repeat_click then
            engine.swing_hand()
            if i.kind == "lever" then
                swap(x, y, z, (block:gsub(i.on and "_on$" or "_off$", i.on and "_off" or "_on")))
                click(x, y, z, not i.on)
            elseif not i.on then
                swap(x, y, z, (block:gsub("_off$", "_on")))
                buttons[x .. "," .. y .. "," .. z] = { x, y, z, left = 1.2 }      -- (1.4: 0.2 s longer)
                click(x, y, z, true)
            end
        end
        return true
    end
    if not sneaking and (block == "iron_door_bottom" or block == "iron_door_top") then return true end   -- power only
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

-- ---- placing ----
local function use_up()
    engine.swing_hand()
    if engine.is_creative() then return end
    local slot = hotbar.get_active_slot()
    local name, count = hotbar.get_slot(slot)
    if count > 1 then hotbar.set_slot(slot, name, count - 1) else hotbar.set_slot(slot, "air", 0) end
end

local FACING = { ["0,-1"] = 0, ["1,0"] = 1, ["0,1"] = 2, ["-1,0"] = 3 }     -- the wall's outward side

-- floor_name / wall_name: what the item becomes on top of a block / on its side (nil: not allowed there)
local function placer(item, floor_name, wall_name, ceiling_name)
    engine.register_item_use(item, function(pointed)
        local u, a = pointed.under, pointed.above
        if not u or not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
        if floor_name and a.y == u.y + 1 and (can_stand(u.x, u.y, u.z) or (item == "redstone" and glassy(u.x, u.y, u.z))) then
            if item == "lever" or item:find("button") then      -- along the way you are looking
                local px, _, pz = engine.get_player_position()
                local dx, dz = a.x + 0.5 - px, a.z + 0.5 - pz
                local f = math.abs(dx) > math.abs(dz) and (dx > 0 and 1 or 3) or (dz > 0 and 2 or 0)
                engine.set_block_meta(a.x, a.y, a.z, floor_name, f)
            else
                engine.set_block(a.x, a.y, a.z, floor_name)
            end
        elseif ceiling_name and a.y == u.y - 1 and solid(u.x, u.y, u.z) then
            local px, _, pz = engine.get_player_position()
            local dx, dz = a.x + 0.5 - px, a.z + 0.5 - pz
            engine.set_block_meta(a.x, a.y, a.z, ceiling_name, math.abs(dx) > math.abs(dz) and (dx > 0 and 1 or 3) or (dz > 0 and 2 or 0))
        elseif wall_name and a.y == u.y and solid(u.x, u.y, u.z) then
            engine.set_block_meta(a.x, a.y, a.z, wall_name, FACING[(a.x - u.x) .. "," .. (a.z - u.z)] or 0)
        else
            return false
        end
        mark(a.x, a.y, a.z)
        use_up()
        return true
    end)
end
placer("redstone", "wire_off", nil)
placer("redstone_torch", "rtorch_on", "rtorch_wall_on")
placer("lever", "lever_floor_off", "lever_off", "lever_ceiling_off")
placer("stone_button", "button_floor_off", "button_off", "button_ceiling_off")
shaped_item("polished_blackstone_button", "Polished Blackstone Button", "mcl_polished_blackstone.png", "button_blackstone")
shaped_item("polished_blackstone_pressure_plate", "Polished Blackstone Pressure Plate", "mcl_polished_blackstone.png", "plate_blackstone")
placer("polished_blackstone_button", "button_blackstone_floor_off", "button_blackstone_off", "button_blackstone_ceiling_off")
placer("polished_blackstone_pressure_plate", "plate_blackstone_off", nil)
placer("wooden_button", "wood_button_floor_off", "wood_button_off", "wood_button_ceiling_off")
placer("stone_pressure_plate", "plate_stone_off", nil)
placer("wooden_pressure_plate", "plate_wood_off", nil)
for _, w in ipairs(WOOD_ORDER) do
    placer(w .. "_button", "wood_button_" .. w .. "_floor_off", "wood_button_" .. w .. "_off", "wood_button_" .. w .. "_ceiling_off")
    placer(w .. "_pressure_plate", "plate_wood_" .. w .. "_off", nil)
end
registry.on_mods_loaded(function()
    local list = {}
    for _, w in ipairs(WOOD_ORDER) do list[#list + 1], list[#list + 2] = w .. "_button", w .. "_pressure_plate" end
    mcl.creative_add("Functional Blocks", list)
end)

-- a repeater's output goes the way you are looking
engine.register_item_use("repeater", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
    if not can_stand(a.x, a.y - 1, a.z) then return false end
    local px, _, pz = engine.get_player_position()
    local dx, dz = a.x + 0.5 - px, a.z + 0.5 - pz
    local f = math.abs(dx) > math.abs(dz) and (dx > 0 and 1 or 3) or (dz > 0 and 2 or 0)
    engine.set_block_meta(a.x, a.y, a.z, "repeater_1_off", f)
    mark(a.x, a.y, a.z)
    use_up()
    return true
end)

engine.register_item_use("iron_door", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or not can_stand(a.x, a.y - 1, a.z) then return false end
    if not engine.is_replaceable(a.x, a.y, a.z) or not engine.is_replaceable(a.x, a.y + 1, a.z) then return false end
    local px, _, pz = engine.get_player_position()
    local dx, dz = a.x + 0.5 - px, a.z + 0.5 - pz
    local f = math.abs(dx) > math.abs(dz) and (dx > 0 and 1 or 3) or (dz > 0 and 2 or 0)
    f = f + mcl.door_hinge(a, f, pointed)
    engine.set_block_meta(a.x, a.y, a.z, "iron_door_bottom", f)
    engine.set_block_meta(a.x, a.y + 1, a.z, "iron_door_top", f + 8)
    mcl.sound("default_place_node_metal", { a.x + 0.5, a.y + 0.5, a.z + 0.5 }, 0.8)
    mark(a.x, a.y, a.z)
    use_up()
    return true
end)

-- ---- blocks coming and going ----
local previous_placed = on_block_placed
function on_block_placed(x, y, z, ...)
    mark(x, y, z)
    urgent = true
    if previous_placed then return previous_placed(x, y, z, ...) end
end

local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    mark(x, y, z)
    urgent = true
    if mcl.authority() and (block == "iron_door_bottom" or block == "iron_door_top") then
        local other = block == "iron_door_bottom" and y + 1 or y - 1
        local name = get(x, other, z)
        if name == "iron_door_bottom" or name == "iron_door_top" then engine.set_block(x, other, z, "air") end
        local who = (player and player ~= "") and player or engine.get_player_name()
        local held = mcl.held_of and mcl.held_of(who) or ""
        if not mcl.player_creative(player) and held:find("_pickaxe$") then engine.drop_item("iron_door", 1, x + 0.5, y + 0.3, z + 0.5) end   -- (1.15)
    elseif block == "redstone_ore" and mcl.mine(player) and not engine.is_creative() then   -- (the digger's pickaxe)
        local held = hotbar.get_slot(hotbar.get_active_slot())
        if held == "iron_pickaxe" or held == "diamond_pickaxe" or held == "netherite_pickaxe" then       -- 4 or 5 in all
            engine.drop_item("redstone", math.random(3, 4), x + 0.5, y + 0.4, z + 0.5)
        end
    end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end

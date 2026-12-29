-- Pistons, as in Beta 1.7. Given power, one pushes the line of blocks in front of it (up to 12) a block along;
-- a sticky piston pulls the nearest one back again. The world's host does all the moving.
local floor = math.floor
local DIRS = { up = { 0, 1, 0 }, down = { 0, -1, 0 }, north = { 0, 0, -1 }, south = { 0, 0, 1 },
               west = { -1, 0, 0 }, east = { 1, 0, 0 } }
local REACH = 12
local PARTS = {}        -- block name -> { kind = "piston" | "base" | "head", dir, sticky, item }

mcl.item("piston", "Piston", "mcl_piston_item.png")
mcl.item("sticky_piston", "Sticky Piston", "mcl_sticky_piston_item.png")
mcl.shaped("piston", 1, { "ppp", "cic", "crc" }, { p = "planks", c = "cobble", i = "iron_ingot", r = "redstone" })
mcl.shaped("sticky_piston", 1, { "s", "p" }, { s = "slime_ball", p = "piston" })

-- the part of a block `from`..`to` along the direction it faces
local function box(d, from, to)
    local b = { 0, 0, 0, 1, 1, 1 }
    for a = 1, 3 do
        if d[a] > 0 then b[a], b[a + 3] = from, to
        elseif d[a] < 0 then b[a], b[a + 3] = 1 - to, 1 - from end
    end
    return b
end
local function register(name, kind, dir, sticky, model, selection)
    local item = sticky and "sticky_piston" or "piston"
    PARTS[name] = { kind = kind, dir = dir, sticky = sticky, item = item }
    engine.register_block(name, 1, 1, 1, "mcl_piston_side.png", nil, {
        description = sticky and "Sticky Piston" or "Piston", model = model, transparent = true, cutout = true,
        hardness = 1.5, tool = "pickaxe", drops = kind == "head" and "" or item, pick = item,
        in_creative = false, waterloggable = false, selection_box = selection, collision_box = true,
    })
end
for dir, d in pairs(DIRS) do
    for _, sticky in ipairs({ false, true }) do
        local p = sticky and "sticky_piston" or "piston"
        register(p .. "_" .. dir, "piston", dir, sticky, "models/mcl_" .. p .. "_" .. dir .. ".json", { 0, 0, 0, 1, 1, 1 })
        register(p .. "_base_" .. dir, "base", dir, sticky, "models/mcl_piston_base_" .. dir .. ".json", box(d, 0, 0.75))
        register(p .. "_head_" .. dir, "head", dir, sticky, "models/mcl_" .. p .. "_head_" .. dir .. ".json", box(d, 0.75, 1))
    end
end

-- ---- what moves, what breaks, what stays put ----
local get = engine.get_block_name
local function fixed(name)
    local p = PARTS[name]
    if p then return p.kind ~= "piston" end
    return name == "bedrock" or name == "obsidian" or name == "spawner" or name == "jukebox" or name:find("^dispenser") or name:find("^dropper") or name:find("^hopper")
        or name:find("chest") or name:find("furnace") or name:find("^bee_nest") or name:find("^beehive") or name:find("portal") or name:find("sign")
        or name:find("^door_") or name:find("^iron_door") or name == "bed" or name:find("^bed_") or name:find("painting")
end
local BREAKS = { vine = true, torch = true, ladder = true, tall_grass = true, fern = true, dead_bush = true, sapling = true, birch_sapling = true, jungle_sapling = true,
    spruce_sapling = true, dandelion = true, poppy = true, mushroom_brown = true, mushroom_red = true, sugar_cane = true,
    cactus = true, cobweb = true, snow_layer = true, cake = true, pumpkin = true, carved_pumpkin = true, jack_o_lantern = true, melon = true,
    lily_pad = true, dragon_egg = true }
local function breaks(name)
    return mcl.piston_breaks and mcl.piston_breaks[name] or BREAKS[name] or name:find("_stem_") or name:find("^wheat_") or name:find("^wire_") or name:find("^rtorch") or name:find("^lever")
        or name:find("^button_") or name:find("^plate_") or name:find("^repeater_") or name:find("rail")
        or name:find("^cake")
end
local function free(name, x, y, z)
    return name == "air" or name == "water" or name == "flowing_water" or name == "lava" or name == "flowing_lava"
end

local function drop_of(name)
    if name == "tall_grass" or name == "fern" or name == "dead_bush" or name == "snow_layer" then return nil end
    if name == "cobweb" then return "string" end
    if name:find("^wheat_") then return "wheat_seeds" end
    local def = engine.get_block_def(name)
    local d = def and def.drops
    if d == "" then return nil end
    return d or name
end
local function smash(x, y, z)
    local own = mcl.piston_breaks and mcl.piston_breaks[get(x, y, z)]
    if own then own(x, y, z) mcl.redstone_update(x, y, z) return end
    local item = drop_of(get(x, y, z))
    engine.set_block(x, y, z, "air")
    if item then engine.drop_item(item, 1, x + 0.5, y + 0.3, z + 0.5) end
    mcl.redstone_update(x, y, z)
end

-- anyone standing where something has just arrived is carried along with it
local function shove(cells, d)
    local function hit(x, y, z, half, tall)
        for _, c in ipairs(cells) do
            if x + half > c[1] and x - half < c[1] + 1 and z + half > c[3] and z - half < c[3] + 1
                and y + tall > c[2] and y < c[2] + 1 then
                if d[2] > 0 then return x, c[2] + 1.02, z end
                return x + d[1], y + d[2], z + d[3]
            end
        end
    end
    for _, p in ipairs(entities.get_players()) do
        local x, y, z = hit(p.x, p.y, p.z, 0.3, 1.8)
        if x then mcl.move_player(p.name, x, y, z) end
    end
    for _, e in ipairs(entities.get_all()) do
        local px, py, pz = e:get_pos()
        if px then
            local x, y, z = hit(px, py, pz, 0.35, 0.9)
            if x then e:set_pos(x, y, z) end
        end
    end
end

-- (1.15) what stands on a honey block goes along when it is moved sideways. `list` is where the blocks were.
local function carry(list, d)
    if d[2] ~= 0 then return end
    local done = {}
    for _, c in ipairs(list) do
        if c[4] == "honey_block" then
            local function on(x, y, z) return x >= c[1] and x < c[1] + 1 and z >= c[3] and z < c[3] + 1 and y > c[2] + 0.8 and y < c[2] + 1.3 end
            for _, pl in ipairs(entities.get_players()) do
                if not done[pl.name] and on(pl.x, pl.y, pl.z) then
                    done[pl.name] = true
                    mcl.move_player(pl.name, pl.x + d[1], pl.y, pl.z + d[3])
                end
            end
            for _, e in ipairs(entities.get_all()) do
                local x, y, z = e:get_pos()
                if x and not done[e.id] and on(x, y, z) then done[e.id] = true e:set_pos(x + d[1], y, z + d[3]) end
            end
        end
    end
end

-- things that stood on a block that has gone
local function unseat(x, y, z)
    local above = get(x, y + 1, z)
    if BREAKS[above] and above ~= "pumpkin" and above ~= "carved_pumpkin" and above ~= "jack_o_lantern" and above ~= "cobweb" and above ~= "ladder"
        and free(get(x, y, z)) then smash(x, y + 1, z) end
end

local function sound(name, x, y, z) mcl.sound(name, { x + 0.5, y + 0.5, z + 0.5 }, 0.6) end

-- What moves when the block at (sx, sy, sz) is moved one step along d: itself, whatever is in its way, and (1.8)
-- everything stuck to a slime block among them. nil if something cannot go, or there is too much of it. The second
-- list is what gets broken to make room. `piston` is the cell of the piston itself, which never moves.
local SIDES = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
local function gather(sx, sy, sz, d, px, py, pz)
    local list, broken, seen = {}, {}, {}
    local function key(x, y, z) return x .. "," .. y .. "," .. z end
    seen[key(px, py, pz)] = "piston"
    local function add(x, y, z)
        if #list >= REACH then return false end
        seen[key(x, y, z)] = true
        list[#list + 1] = { x, y, z, get(x, y, z), tonumber(engine.get_metadata(x, y, z)) or 0 }
        return true
    end
    if not add(sx, sy, sz) then return nil end
    local at = 1
    while at <= #list do
        local c = list[at]
        at = at + 1
        local ax, ay, az = c[1] + d[1], c[2] + d[2], c[3] + d[3]         -- what is in its way
        local k = key(ax, ay, az)
        if ay < 0 or seen[k] == "piston" then return nil end
        if not seen[k] then
            local name = get(ax, ay, az)
            if breaks(name) then broken[#broken + 1] = { ax, ay, az }; seen[k] = "broken"
            elseif not free(name) then
                if fixed(name) or not add(ax, ay, az) then return nil end
            end
        end
        if c[4] == "slime_block" or c[4] == "honey_block" then            -- what it holds on to (1.15: honey too)
            for _, o in ipairs(SIDES) do
                local nx, ny, nz = c[1] + o[1], c[2] + o[2], c[3] + o[3]
                local name = not seen[key(nx, ny, nz)] and ny >= 0 and get(nx, ny, nz)
                -- (1.12) slime slides past glazed terracotta beside it; only in line with the push does it hold
                local slides = name and name:find("^glazed_terracotta") and (o[1] * d[1] + o[2] * d[2] + o[3] * d[3]) == 0
                -- (1.15) slime and honey slide past each other
                if name and (c[4] == "slime_block" and name == "honey_block" or c[4] == "honey_block" and name == "slime_block") then slides = true end
                if name and not slides and not free(name) and not fixed(name) and not breaks(name)
                   and not add(nx, ny, nz) then return nil end
            end
        end
    end
    return list, broken
end

-- move them all a step: lifted first, then set down, so none overwrites another
mcl.piston_breaks = mcl.piston_breaks or {}      -- name -> fn(x, y, z): a piston breaks it rather than moving it
local function move(list, d)
    local arrived = {}
    for _, c in ipairs(list) do engine.set_block(c[1], c[2], c[3], "air") end
    for _, c in ipairs(list) do
        local nx, ny, nz = c[1] + d[1], c[2] + d[2], c[3] + d[3]
        engine.set_block_meta(nx, ny, nz, c[4], c[5])
        arrived[#arrived + 1] = { nx, ny, nz }
    end
    for _, c in ipairs(arrived) do
        mcl.redstone_update(c[1], c[2], c[3])
        if get(c[1], c[2], c[3]):find("^observer") then engine.schedule_tick(c[1], c[2], c[3], 2) end   -- (1.11: moved, it pulses)
    end
    return arrived
end

local function extend(x, y, z, p)
    local d = DIRS[p.dir]
    local hx, hy, hz = x + d[1], y + d[2], z + d[3]
    if hy < 0 then return end
    local first = get(hx, hy, hz)
    local list, broken = {}, {}
    if breaks(first) then broken = { { hx, hy, hz } }
    elseif not free(first) then
        if fixed(first) then return end
        list, broken = gather(hx, hy, hz, d, x, y, z)
        if not list then return end
    end
    for _, b in ipairs(broken) do smash(b[1], b[2], b[3]) end
    local arrived = move(list, d)
    arrived[#arrived + 1] = { hx, hy, hz }
    local side = p.sticky and "sticky_piston" or "piston"
    engine.set_block(x, y, z, side .. "_base_" .. p.dir)
    engine.set_block(hx, hy, hz, side .. "_head_" .. p.dir)
    for _, c in ipairs(list) do mcl.redstone_update(c[1], c[2], c[3]); unseat(c[1], c[2], c[3]) end
    carry(list, d)
    shove(arrived, d)
    sound("piston_extend", x, y, z)
end

local function retract(x, y, z, p)
    local d = DIRS[p.dir]
    local hx, hy, hz = x + d[1], y + d[2], z + d[3]
    local side = p.sticky and "sticky_piston" or "piston"
    engine.set_block(x, y, z, side .. "_" .. p.dir)
    if get(hx, hy, hz) == side .. "_head_" .. p.dir then
        engine.set_block(hx, hy, hz, "air")
        if p.sticky then
            local tx, ty, tz = hx + d[1], hy + d[2], hz + d[3]
            local name = get(tx, ty, tz)
            if not free(name) and not fixed(name) and not breaks(name) then
                local back = { -d[1], -d[2], -d[3] }
                local list, broken = gather(tx, ty, tz, back, x, y, z)
                if list then
                    for _, b in ipairs(broken) do smash(b[1], b[2], b[3]) end
                    local arrived = move(list, back)
                    for _, c in ipairs(list) do mcl.redstone_update(c[1], c[2], c[3]); unseat(c[1], c[2], c[3]) end
                    carry(list, back)
                    shove(arrived, back)
                end
            end
        end
    end
    mcl.redstone_update(hx, hy, hz)
    mcl.redstone_update(x, y, z)
    sound("piston_retract", x, y, z)
end

-- (1.3) a piston takes two redstone ticks to push out
local pending = {}          -- "x,y,z" -> { x, y, z, name, part, seconds left }
local previous_update = on_update
function on_update(dt, ...)
    if mcl.authority() and next(pending) then
        local due = {}
        for key, w in pairs(pending) do
            w[6] = w[6] - (dt or 0)
            if w[6] <= 0 then due[key] = w end
        end
        for key, w in pairs(due) do
            pending[key] = nil
            local x, y, z = w[1], w[2], w[3]
            if get(x, y, z) == w[4] and mcl.redstone_powered(x, y, z, DIRS[w[5].dir]) then extend(x, y, z, w[5]) end
        end
    end
    if previous_update then return previous_update(dt, ...) end
end

for name, p in pairs(PARTS) do
    local d = DIRS[p.dir]
    if p.kind == "head" then
        mcl.redstone_watch[name] = function(x, y, z)             -- a head with nothing behind it goes
            local base = PARTS[get(x - d[1], y - d[2], z - d[3])]
            if not base or base.kind ~= "base" or base.dir ~= p.dir then engine.set_block(x, y, z, "air") end
        end
    else
        mcl.redstone_watch[name] = function(x, y, z)
            local on = mcl.redstone_powered(x, y, z, d)          -- (not through its own face)
            if on and p.kind == "piston" then pending[x .. "," .. y .. "," .. z] = pending[x .. "," .. y .. "," .. z] or { x, y, z, name, p, 0.2 }
            elseif not on and p.kind == "base" then retract(x, y, z, p) end
        end
    end
end

-- breaking one half of an extended piston takes the other with it
local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    local p = PARTS[block]
    if p and mcl.authority() then
        local d = DIRS[p.dir]
        if p.kind == "base" then
            local hx, hy, hz = x + d[1], y + d[2], z + d[3]
            local h = PARTS[get(hx, hy, hz)]
            if h and h.kind == "head" then engine.set_block(hx, hy, hz, "air"); mcl.redstone_update(hx, hy, hz) end
        elseif p.kind == "head" then
            local bx, by, bz = x - d[1], y - d[2], z - d[3]
            local b = PARTS[get(bx, by, bz)]
            if b and b.kind == "base" then
                engine.set_block(bx, by, bz, "air")
                mcl.redstone_update(bx, by, bz)
                if not mcl.player_creative(player) then engine.drop_item(p.item, 1, bx + 0.5, by + 0.3, bz + 0.5) end
            end
        end
    end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end

-- ---- putting one down: it faces you ----
function mcl.world_cmd.piston_place(who, x, y, z, dir, item)
    if not DIRS[dir] or (item ~= "piston" and item ~= "sticky_piston") then return end
    x, y, z = floor(x), floor(y), floor(z)
    if not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) or not engine.is_replaceable(x, y, z) then return end
    engine.set_block(x, y, z, item .. "_" .. dir)
    mcl.redstone_update(x, y, z)
    sound("default_place_node_hard", x, y, z)
    mcl.tell(who, "piston_placed", item)
end
function mcl.game_cmd.piston_placed(item)
    local slot = hotbar.get_active_slot()
    local name, count = hotbar.get_slot(slot)
    if engine.is_creative() or name ~= item then return end
    if count > 1 then hotbar.set_slot(slot, name, count - 1) else hotbar.set_slot(slot, "air", 0) end
end

for _, item in ipairs({ "piston", "sticky_piston" }) do
    engine.register_item_use(item, function(pointed)
        local a = pointed.above
        if not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
        local px, py, pz = engine.get_player_position()
        if px + 0.3 > a.x and px - 0.3 < a.x + 1 and pz + 0.3 > a.z and pz - 0.3 < a.z + 1
            and py + 1.8 > a.y and py < a.y + 1 then return false end      -- not inside yourself
        local yaw, pitch = engine.get_player_look()
        local dir
        if pitch < -45 then dir = "up"
        elseif pitch > 45 then dir = "down"
        else
            local dx, dz = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
            if math.abs(dx) > math.abs(dz) then dir = dx > 0 and "west" or "east" else dir = dz > 0 and "north" or "south" end
        end
        mcl.ask_world("piston_place", a.x, a.y, a.z, dir, item)
        engine.swing_hand()
        return true
    end)
end

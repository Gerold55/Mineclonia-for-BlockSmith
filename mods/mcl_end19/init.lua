-- The End, the 1.9 way: beyond the void, more islands, with chorus forests and end cities (some with a ship);
-- the end gateways that lead there; end crystals you can make, and calling the dragon back with four of them.

local END = "mcl:end"
local floor, sqrt, abs, max, min = math.floor, math.sqrt, math.abs, math.max, math.min
local OUTER = 900                   -- the outer islands begin this far out
local CELL = 64                     -- one island at most in each square this big
local REGION = 384                  -- one city at most in each square this big
local SURFACE = mcl.end_surface

local function now_dimension() return dimensions.current and dimensions.current() or "overworld" end

-- ---- dice that fall the same way in every game ----
local function world_seed()
    return (mcl.terrain and mcl.terrain.seed and floor(tonumber(mcl.terrain.seed()) or 0)) or 0
end
local function hash(a, b, salt)
    local h = (a * 374761393 + b * 668265263 + (salt + world_seed()) * 2246822519) & 0xffffffff
    h = ((h ~ (h >> 13)) * 1274126177) & 0xffffffff
    return ((h ~ (h >> 16)) & 0xffffff) / 0x1000000
end
local function smooth(x, z, size, salt)
    local fx, fz = x / size, z / size
    local ix, iz = floor(fx), floor(fz)
    local tx, tz = fx - ix, fz - iz
    tx, tz = tx * tx * (3 - 2 * tx), tz * tz * (3 - 2 * tz)
    local a, b = hash(ix, iz, salt), hash(ix + 1, iz, salt)
    local c, d = hash(ix, iz + 1, salt), hash(ix + 1, iz + 1, salt)
    return (a + (b - a) * tx) * (1 - tz) + (c + (d - c) * tx) * tz
end

-- ---- where the cities and islands are ----
local function city_of(rx, rz)
    if hash(rx, rz, 901) > 0.55 then return end
    local x = rx * REGION + 100 + floor(hash(rx, rz, 902) * (REGION - 200))
    local z = rz * REGION + 100 + floor(hash(rx, rz, 903) * (REGION - 200))
    if x * x + z * z < (OUTER + 150) ^ 2 then return end
    return { x = x, z = z, ship = hash(rx, rz, 904) < 0.6, key = rx * 1000 + rz }
end

local function island_of(ix, iz)
    if hash(ix, iz, 911) > 0.62 then return end
    local x = ix * CELL + 32 + floor((hash(ix, iz, 912) - 0.5) * 24)
    local z = iz * CELL + 32 + floor((hash(ix, iz, 913) - 0.5) * 24)
    if x * x + z * z < OUTER * OUTER then return end
    return x, z, 11 + floor(hash(ix, iz, 914) * 24), SURFACE - 6 + floor(hash(ix, iz, 915) * 10)
end

-- the column of end stone at wx, wz out there: its top and bottom (nothing: void)
local function column(wx, wz)
    if wx * wx + wz * wz < (OUTER - 40) ^ 2 then return end
    local top, depth
    local function island(x, z, r, height, flat)
        local d = sqrt((wx - x) ^ 2 + (wz - z) ^ 2)
        local edge = r + (smooth(wx, wz, 9, 921) - 0.5) * 9
        if d >= edge then return end
        local t = height + (flat and 0 or floor(smooth(wx, wz, 13, 922) * 2.6))
        if not top or t > top then
            top = t
            depth = min(22, floor((edge - d) * 0.5) + 2) + floor(smooth(wx, wz, 7, 923) * 4)
        end
    end
    local ix, iz = floor(wx / CELL), floor(wz / CELL)
    for a = -1, 1 do
        for b = -1, 1 do
            local x, z, r, height = island_of(ix + a, iz + b)
            if x then island(x, z, r, height) end
        end
    end
    local city = city_of(floor(wx / REGION), floor(wz / REGION))
    if city and abs(wx - city.x) < 40 and abs(wz - city.z) < 40 then
        island(city.x, city.z, 30, SURFACE + 2, true)
    end
    if not top then return end
    return top, top - depth
end

-- (1.13) the End's five biomes, by where you are: the island in the middle, then the middle, the edge and the
-- hollow rim of the outer islands, and the little ones and the void between them
function mcl.end_biome_at(wx, wz)
    if wx * wx + wz * wz < (OUTER - 40) ^ 2 then return "the_end", "The End" end
    local best                                               -- how far in from the middle (0) to the edge (1)
    local function island(x, z, r)
        local edge = r + (smooth(wx, wz, 9, 921) - 0.5) * 9
        local t = sqrt((wx - x) ^ 2 + (wz - z) ^ 2) / edge
        if t < 1 and (not best or t < best) then best = t end
    end
    local ix, iz = floor(wx / CELL), floor(wz / CELL)
    for a = -1, 1 do for b = -1, 1 do
        local x, z, r = island_of(ix + a, iz + b)
        if x and r >= 16 then island(x, z, r) end
    end end
    local city = city_of(floor(wx / REGION), floor(wz / REGION))
    if city and abs(wx - city.x) < 40 and abs(wz - city.z) < 40 then island(city.x, city.z, 30) end
    if not best then return "small_end_islands", "Small End Islands" end
    if best < 0.55 then return "end_highlands", "End Highlands" end
    if best < 0.82 then return "end_midlands", "End Midlands" end
    return "end_barrens", "End Barrens"
end

-- ---- chorus forests ----
local GRID = 6
local function chorus_root(gx, gz)
    if hash(gx, gz, 931) > 0.5 then return end
    local x = gx * GRID + floor(hash(gx, gz, 932) * GRID)
    local z = gz * GRID + floor(hash(gx, gz, 933) * GRID)
    if smooth(x, z, 40, 934) < 0.4 then return end               -- in groves, with bare ground between
    local top = column(x, z)
    if not top then return end
    local city = city_of(floor(x / REGION), floor(z / REGION))
    if city and abs(x - city.x) < 36 and abs(z - city.z) < 36 then return end
    return x, z, top
end

local function grow_plant(chunk, ox, oz, x, z, top)
    local cells, order, flowers = {}, {}, {}
    local function k(a, b, c) return a .. "," .. b .. "," .. c end
    local function get(a, b, c)
        local cell = cells[k(a, b, c)]
        if cell then return cell[4] end
        local t = column(a, c)
        return t and b <= t and "end_stone" or "air"
    end
    local function set(a, b, c, name)
        local id = k(a, b, c)
        if not cells[id] then cells[id] = { a, b, c, name }; order[#order + 1] = cells[id] end
        cells[id][4] = name
    end
    -- its own dice (the same plant whichever chunk asks)
    local state = floor(hash(x, z, 935) * 0x7fffffff)
    local function rng(a, b)
        state = (state * 1103515245 + 12345) & 0x7fffffff
        local r = (state >> 8) / 0x800000
        if not a then return r end
        if not b then a, b = 1, a end
        return a + floor(r * (b - a + 1))
    end
    set(x, top + 1, z, "chorus_flower")
    flowers[1] = { x, top + 1, z, 0 }
    local i = 1
    while i <= #flowers and i < 80 do
        local f = flowers[i]
        local ok, grown = mcl.chorus_grow(f[1], f[2], f[3], f[4], get, set, rng)
        if ok then for _, g in ipairs(grown) do flowers[#flowers + 1] = g end end
        i = i + 1
    end
    local id = engine.get_block_id
    for _, c in ipairs(order) do
        local lx, lz = c[1] - ox, c[3] - oz
        if lx >= 0 and lx < 16 and lz >= 0 and lz < 16 then
            local name = c[4] == "chorus_flower" and "chorus_flower_dead" or c[4]
            chunk:set_block(lx, c[2], lz, id(name))
        end
    end
end

-- ---- end cities: a tower of purpur on a flat island, and often a ship moored beside it ----
-- Drawn as boxes into whatever chunk is being made. put(x, y, z, block, meta) is relative to the city.
local function draw_city(put, city)
    local function box(x1, y1, z1, x2, y2, z2, name)
        for x = x1, x2 do for y = y1, y2 do for z = z1, z2 do put(x, y, z, name) end end end
    end
    -- a room: brick floor, purpur walls with pillars at the corners, two windows a side
    local function room(r, y, h)
        box(-r, y, -r, r, y, r, "end_stone_bricks")
        for dy = 1, h do
            for a = -r, r do
                local corner = abs(a) == r
                local window = dy >= 2 and dy <= 3 and abs(a) == floor(r / 2)
                local block = corner and "purpur_pillar" or window and "air" or "purpur_block"
                put(a, y + dy, -r, block); put(a, y + dy, r, block)
                put(-r, y + dy, a, block); put(r, y + dy, a, block)
            end
            box(-r + 1, y + dy, -r + 1, r - 1, y + dy, r - 1, "air")
        end
        for _, s in ipairs({ { -r + 1, -r + 1 }, { r - 1, -r + 1 }, { -r + 1, r - 1 }, { r - 1, r - 1 } }) do
            put(s[1], y + h - 1, s[2], "end_rod")
        end
    end
    local base = SURFACE + 3                                   -- the first floor's blocks (the ground is below)
    box(-5, base - 1, -5, 5, base - 1, 5, "end_stone_bricks")
    room(4, base, 5)
    room(4, base + 6, 5)
    room(3, base + 12, 5)
    room(3, base + 18, 5)
    box(-6, base + 24, -6, 6, base + 24, 6, "purpur_block")    -- the top: a wide floor
    room(6, base + 24, 6)
    box(-7, base + 31, -7, 7, base + 31, 7, "purpur_slab")
    box(-6, base + 31, -6, 6, base + 31, 6, "purpur_block")
    for _, c in ipairs({ { -6, -6 }, { 6, -6 }, { -6, 6 }, { 6, 6 } }) do put(c[1], base + 32, c[2], "end_rod") end
    -- the way in, and a ladder all the way up
    box(4, base + 1, -1, 4, base + 3, 1, "air")
    box(-3, base + 1, 0, -3, base + 25, 0, "purpur_pillar")    -- the ladder's own post
    for y = base + 1, base + 25 do put(-2, y, 0, "ladder", 3) end
    put(0, base + 1, 3, "shulker_mark"); put(2, base + 7, -3, "shulker_mark")
    put(0, base + 13, 2, "shulker_mark"); put(1, base + 19, -2, "shulker_mark")
    put(5, base + 25, 3, "shulker_mark"); put(-4, base + 25, -5, "shulker_mark")
    put(-5, base + 25, 5, "loot_end_city"); put(5, base + 25, -5, "loot_end_city")
    put(3, base + 13, 0, "loot_end_city")

    -- (1.11) the way home: a gateway in the air beside the tower, back to the spawn platform
    local gy = base + 4
    for _, dy in ipairs({ -1, 1 }) do
        put(-10, gy + dy, 0, "bedrock")
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do put(-10 + d[1], gy + dy, d[2], "bedrock") end
    end
    put(-10, gy - 2, 0, "bedrock"); put(-10, gy + 2, 0, "bedrock")
    put(-10, gy, 0, "end_gateway")

    if not city.ship then return end
    -- a door on the ship's side of the top room, and a pier out to the deck
    box(6, base + 25, -1, 6, base + 27, 1, "air")
    box(7, base + 24, -1, 12, base + 24, 1, "end_stone_bricks")
    local y, sx = base + 24, 13                                -- the deck, and the stern's x
    for i = 0, 18 do                                           -- the hull narrows to the keel and to the bow
        local w = i < 3 and 3 or i < 12 and 4 or max(0, 4 - floor((i - 11) / 2))
        local x = sx + i
        for z = -w, w do
            put(x, y, z, abs(z) == w and "purpur_pillar" or "end_stone_bricks")
            if abs(z) < w then put(x, y - 1, z, "purpur_block") end
            if abs(z) < w - 1 then put(x, y - 2, z, "purpur_block") end
            if abs(z) < w - 2 then put(x, y - 3, z, "purpur_slab") end
        end
        if w > 0 and i > 6 then put(x, y + 1, -w, "purpur_slab"); put(x, y + 1, w, "purpur_slab") end
    end
    -- the cabin at the stern
    for i = 0, 6 do
        for z = -3, 3 do
            local wall = abs(z) == 3 or i == 0 or i == 6
            for dy = 1, 4 do put(sx + i, y + dy, z, wall and "purpur_block" or "air") end
            put(sx + i, y + 5, z, "purpur_slab")
        end
    end
    box(sx, y + 1, 0, sx, y + 2, 0, "air")                     -- the door from the pier
    box(sx + 6, y + 1, 0, sx + 6, y + 2, 0, "air")             -- and out onto the deck
    put(sx + 1, y + 3, -2, "end_rod"); put(sx + 1, y + 3, 2, "end_rod")
    put(sx + 2, y + 1, -2, "loot_end_ship"); put(sx + 3, y + 1, -2, "loot_end_ship")
    put(sx + 1, y + 2, 1, "elytra_mark", 1)                    -- the wings, framed on the stern wall
    put(sx + 4, y + 1, 1, "shulker_mark"); put(sx + 10, y + 1, 0, "shulker_mark")
    box(sx + 8, y + 1, 0, sx + 8, y + 9, 0, "end_stone_bricks")           -- mast and yard
    box(sx + 8, y + 9, -3, sx + 8, y + 9, 3, "purpur_pillar")
    put(sx + 8, y + 10, 0, "end_rod")
    put(sx + 18, y + 1, 0, "purpur_pillar")
    put(sx + 19, y + 1, 0, "dragon_head", 1)                   -- the figurehead
end
mcl.end_city = { draw = draw_city, of = city_of, region = REGION, column = column }

mcl.end_generators[#mcl.end_generators + 1] = function(chunk, cx, cz)
    local ox, oz = cx * 16, cz * 16
    local far = max(abs(ox + 8), abs(oz + 8))
    if far < (OUTER - 80) * 0.7 then return end
    local id = engine.get_block_id
    local stone = id("end_stone")
    for x = 0, 15 do
        for z = 0, 15 do
            local top, bottom = column(ox + x, oz + z)
            if top then for y = max(1, bottom), top do chunk:set_block(x, y, z, stone) end end
        end
    end
    for gx = floor((ox - 10) / GRID), floor((ox + 25) / GRID) do
        for gz = floor((oz - 10) / GRID), floor((oz + 25) / GRID) do
            local x, z, top = chorus_root(gx, gz)
            if x then grow_plant(chunk, ox, oz, x, z, top) end
        end
    end
    for rx = floor((ox - 48) / REGION), floor((ox + 56) / REGION) do
        for rz = floor((oz - 48) / REGION), floor((oz + 56) / REGION) do
            local city = city_of(rx, rz)
            if city then
                draw_city(function(x, y, z, name, meta)
                    local lx, lz = city.x + x - ox, city.z + z - oz
                    if lx < 0 or lx > 15 or lz < 0 or lz > 15 then return end
                    if meta then chunk:set_block_with_meta(lx, y, lz, id(name), meta)
                    else chunk:set_block(lx, y, lz, id(name)) end
                end, city)
            end
        end
    end
end

-- ---- what the marks in a city turn into ----
local function e(item, weight, lo, hi) return { item = item, weight = weight, count = lo and { lo, hi or lo } or nil } end
local treasure = { e("diamond", 5, 2, 7), e("iron_ingot", 10, 4, 8), e("gold_ingot", 15, 2, 7), e("emerald", 2, 2, 6),
    e("beetroot_seeds", 5, 1, 10), e("saddle", 3), 
    e("diamond_sword", 3), e("diamond_boots", 3), e("diamond_chestplate", 3),
    e("diamond_leggings", 3), e("diamond_helmet", 3), e("diamond_pickaxe", 3), e("diamond_shovel", 3),
    e("iron_sword", 3), e("iron_boots", 3), e("iron_chestplate", 3), e("iron_helmet", 3), e("enchanted_book", 4) }
mcl.structures.mark_chests("end_city", { { rolls = { 2, 6 }, entries = treasure } })
mcl.structures.mark_chests("end_ship", { { rolls = { 2, 6 }, entries = treasure },
    { rolls = 1, entries = { e("potion_healing", 1, 2) } }, { rolls = 1, entries = { e("diamond", 1, 2, 7) } } })

-- the elytra in its frame
engine.register_block("elytra_mark", 1, 1, 1, "mcl_planks.png", nil,
    { description = "Elytra Mark", hardness = 1, drops = "", in_creative = false })
engine.register_abm({ label = "the ship's wings are hung up", nodenames = { "elytra_mark" }, interval = 1, chance = 1,
    action = function(x, y, z, _, meta)
        engine.set_block_meta(x, y, z, "item_frame", (tonumber(meta) or 1) % 4)
        engine.set_block_data(x, y, z, { values = { item = "elytra" }, lists = {} })
    end })

-- =========================================================================================================
-- END GATEWAYS
-- =========================================================================================================
engine.register_block("end_gateway", 1, 1, 1, "mcl_end_portal.png", nil, {
    description = "End Gateway", hardness = -1, drops = "", light = 15, light_color = "#e0c0ff", animation = 0.06,
})
if mcl.creative_add then mcl.creative_add("Building Blocks", { "end_gateway" }) end
particles.register("mcl:gateway", { texture = "mcl_portal_particle_3.png", life = 1.2, size = 0.16, size_end = 0.02,
    glow = true, collide = false, gravity = 0, color = { 0.8, 0.45, 1.0 } })

-- a gateway in its bedrock setting
local function build_gateway(x, y, z)
    for _, dy in ipairs({ -1, 1 }) do
        engine.set_block(x, y + dy, z, "bedrock")
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do engine.set_block(x + d[1], y + dy, z + d[2], "bedrock") end
    end
    engine.set_block(x, y - 2, z, "bedrock"); engine.set_block(x, y + 2, z, "bedrock")
    engine.set_block(x, y, z, "end_gateway")
end

local RING, COUNT = 96, 20
local function ring_at(i)               -- the i-th gateway round the main island
    local a = (i * 7 % COUNT) * math.pi * 2 / COUNT
    return floor(math.cos(a) * RING + 0.5), SURFACE + 13, floor(math.sin(a) * RING + 0.5)
end

-- one more gateway appears (the dragon's death)
function mcl.end_new_gateway()
    local n = tonumber(mcl.load("mcl:gateways")) or 0
    if n >= COUNT then return end
    local x, y, z = ring_at(n)
    dimensions.load_area(END, x, z, 8)
    dimensions.run_in(END, function() build_gateway(x, y, z) end)
    mcl.save("mcl:gateways", tostring(n + 1))
    mcl.sound("mobs_mc_ender_dragon_shoot", { x, y, z }, 1.0, 1.4)
end
mcl.on_dragon_slain = mcl.on_dragon_slain or {}
mcl.on_dragon_slain[#mcl.on_dragon_slain + 1] = function() mcl.end_new_gateway() end

-- where the gateway at this angle leads: the first island outwards
local function far_side(x, z)
    local len = sqrt(x * x + z * z)
    local ux, uz = x / len, z / len
    for d = OUTER + 30, OUTER + 900, 8 do
        local wx, wz = floor(ux * d), floor(uz * d)
        local top = column(wx, wz)
        if top and column(wx + 6, wz) and column(wx - 6, wz) then return wx, top, wz end
    end
    local wx, wz = floor(ux * (OUTER + 60)), floor(uz * (OUTER + 60))
    return wx, SURFACE, wz, true                    -- (no island: a little one is made)
end

local went, clock = {}, 0
-- takes somebody through the gateway at gx, gy, gz
local function through(who, gx, gy, gz)
    if went[who] and clock - went[who] < 2 then return true end
    went[who] = clock
    if gx * gx + gz * gz > (OUTER / 2) ^ 2 then                 -- from out there: home to the main island
        dimensions.load_area(END, 100, 0, 16)
        engine.set_player_dimension(who, END, 100.5, 64.1, 0.5)
        return true
    end
    local x, top, z, empty = far_side(gx + 0.5, gz + 0.5)
    dimensions.load_area(END, x, z, 24)
    local y = top + 1
    dimensions.run_in(END, function()
        if empty then
            for dx = -3, 3 do for dz = -3, 3 do engine.set_block(x + dx, top, z + dz, "end_stone") end end
        end
        for dx = -2, 2 do                                     -- clear of chorus where you land
            for dz = -2, 2 do
                for dy = 1, 3 do engine.set_block(x + dx, top + dy, z + dz, "air") end
                if engine.get_block_name(x + dx, top, z + dz) == "air" then engine.set_block(x + dx, top, z + dz, "end_stone") end
            end
        end
        build_gateway(x, top + 12, z)                         -- the way back, overhead
    end)
    engine.set_player_dimension(who, END, x + 2.5, y + 0.1, z + 0.5)
    mcl.sound("mobs_mc_enderman_teleport_dst", { x, y, z }, 0.8)
    return true
end

-- an ender pearl thrown into one takes its thrower through
function mcl.pearl_gateway(who, at)
    if type(who) ~= "string" or who == "" then return false end
    local x, y, z = floor(at.x), floor(at.y), floor(at.z)
    if engine.get_block_name(x, y, z) ~= "end_gateway" then return false end
    return through(who, x, y, z)
end

-- or walking up to one (each player's own game notices; the world checks)
local function touching(x, y, z)
    for _, o in ipairs({ { 0, 0 }, { 0.4, 0 }, { -0.4, 0 }, { 0, 0.4 }, { 0, -0.4 } }) do
        for _, dy in ipairs({ -0.1, 0.9, 1.9 }) do
            local bx, by, bz = floor(x + o[1]), floor(y + dy), floor(z + o[2])
            if engine.get_block_name(bx, by, bz) == "end_gateway" then return bx, by, bz end
        end
    end
end
function mcl.world_cmd.gateway(who)
    if (engine.get_player_dimension(who) or "overworld") ~= END then return end
    dimensions.run_in(END, function()
        local x, y, z = mcl.player_pos(who)
        if not x then return end
        local bx, by, bz = touching(x, y, z)
        if bx then through(who, bx, by, bz) end
    end)
end

-- =========================================================================================================
-- END CRYSTALS IN THE HAND
-- =========================================================================================================
mcl.item("end_crystal_item", "End Crystal", "mcl_end_crystal_item.png")
mcl.shaped("end_crystal_item", 1, { "ggg", "geg", "gtg" }, { g = "glass", e = "ender_eye", t = "ghast_tear" })
if mcl.creative_add then mcl.creative_add("Miscellaneous", { "end_crystal_item" }) end

function mcl.world_cmd.place_crystal(who, x, y, z)
    local under = engine.get_block_name(x, y, z)
    if under ~= "obsidian" and under ~= "bedrock" then return end
    for dy = 1, 2 do if engine.get_block_name(x, y + dy, z) ~= "air" then return end end
    if #entities.in_radius(x + 0.5, y + 1, z + 0.5, 0.9, "mcl:end_crystal") > 0 then return end
    if not entities.spawn("mcl:end_crystal", x + 0.5, y + 1, z + 0.5) then return end
    if not mcl.player_creative(who) then mcl.tell(who, "use_held", "end_crystal_item") end
    if now_dimension() == END then mcl.end_respawn() end
end
engine.register_item_use("end_crystal_item", function(pointed)
    local u = pointed.under
    if not u or pointed.repeat_click or (u.name ~= "obsidian" and u.name ~= "bedrock") then return false end
    mcl.ask_world("place_crystal", u.x, u.y, u.z)
    engine.swing_hand()
    return true
end)

-- =========================================================================================================
-- WHILE PLAYING
-- =========================================================================================================
local asked, glitter, looked = 0, 0, 0
local previous = on_update
function on_update(dt, ...)
    dt = dt or 0
    clock = clock + dt
    if mcl.playing() and engine.is_in_game() and now_dimension() == END then
        local x, y, z = engine.get_player_position()
        if x then
            asked = asked - dt
            if asked <= 0 then
                asked = 0.2
                if touching(x, y, z) then asked = 1.5; mcl.ask_world("gateway") end
            end
        end
    end
    if mcl.playing() and mcl.authority() then
        glitter = glitter - dt
        if glitter <= 0 then
            glitter = 0.15
            local n = tonumber(mcl.load("mcl:gateways")) or 0
            for i = 0, n - 1 do                               -- the pale beam over each gateway on the ring
                local gx, gy, gz = ring_at(i)
                particles.emit("mcl:gateway", { pos = { gx + 0.5, gy + 3 + math.random() * 8, gz + 0.5 },
                    amount = 2, spread = 0.12, velocity_spread = 0.15, dimension = END })
            end
        end
        looked = looked - dt
        if looked <= 0 then
            looked = 3
            -- a world whose dragon fell before 1.9 gets its first gateway when somebody is there
            if mcl.load("mcl:dragon") == "dead" and mcl.load("mcl:gateways") == "" then
                for _, p in ipairs(entities.get_players()) do
                    if (engine.get_player_dimension(p.name) or "overworld") == END then mcl.end_new_gateway() break end
                end
            end
        end
    end
    if previous then return previous(dt, ...) end
end

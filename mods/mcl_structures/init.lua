-- Villages, strongholds and abandoned mineshafts (Beta 1.8). Each one is worked out from the seed and the place
-- alone, as a list of boxes of blocks; every chunk paints the part that falls in it, so they join up whatever
-- order chunks are made in. Chests are left as marks and filled when a player comes near.

local loot = require("loot")
local terrain = mcl.terrain
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

-- ---- repeatable chance ----
local function hash3(x, y, z, salt)
    local n = (x * 374761393 + y * 1103515245 + z * 668265263 + (terrain.seed() + salt) * 2246822519) % 4294967296
    n = ((n ~ (n >> 13)) * 1274126177) % 4294967296
    return (n ~ (n >> 16)) / 4294967296
end
local function stream(a, b, salt)                -- r() is 0..1, r(lo, hi) a whole number
    local n = 0
    return function(lo, hi)
        n = n + 1
        local v = hash3(a, n, b, salt)
        if not lo then return v end
        return lo + floor(v * (hi - lo + 1))
    end
end

-- 0 north (-z), 1 east, 2 south, 3 west
local DIR = { [0] = { 0, -1 }, [1] = { 1, 0 }, [2] = { 0, 1 }, [3] = { -1, 0 } }
local function dir_of(dx, dz) return dz < 0 and 0 or dx > 0 and 1 or dz > 0 and 2 or 3 end

-- ---- a plan: boxes of blocks, painted in the order they were added ----
local function new_plan()
    local P = { ops = {}, x1 = 1e9, z1 = 1e9, x2 = -1e9, z2 = -1e9 }
    -- opt: meta, where ("air": only into empty space, "solid": only into ground), chance, salt, loose (caves may
    -- cut it). block may be a function(x, y, z) for mixtures.
    function P.box(x1, y1, z1, x2, y2, z2, block, opt)
        x1, x2 = min(x1, x2), max(x1, x2)
        y1, y2 = min(y1, y2), max(y1, y2)
        z1, z2 = min(z1, z2), max(z1, z2)
        P.ops[#P.ops + 1] = { x1, y1, z1, x2, y2, z2, block, opt }
        P.x1, P.z1 = min(P.x1, x1), min(P.z1, z1)
        P.x2, P.z2 = max(P.x2, x2), max(P.z2, z2)
    end
    function P.set(x, y, z, block, opt) P.box(x, y, z, x, y, z, block, opt) end
    function P.chest(x, y, z, facing, kind) P.set(x, y, z, "loot_" .. kind, { meta = facing }) end
    return P
end

local ids = {}
local function id(name)
    local v = ids[name]
    if not v then v = engine.get_block_id(name); ids[name] = v end
    return v
end

local function paint(chunk, cx, cz, P)
    local ox, oz = cx * 16, cz * 16
    if P.x2 < ox or P.x1 > ox + 15 or P.z2 < oz or P.z1 > oz + 15 then return end
    local air, water = id("air"), id("water")
    for _, o in ipairs(P.ops) do
        local x1, z1 = max(o[1] - ox, 0), max(o[3] - oz, 0)
        local x2, z2 = min(o[4] - ox, 15), min(o[6] - oz, 15)
        if x1 <= x2 and z1 <= z2 then
            local block, opt = o[7], o[8]
            local mix = type(block) == "function"
            local b = not mix and id(block)
            local meta = opt and opt.meta
            local where, chance, salt = opt and opt.where, opt and opt.chance, opt and opt.salt or 7
            for x = x1, x2 do
                for z = z1, z2 do
                    for y = max(o[2], 1), min(o[5], 250) do
                        local ok = true
                        if chance then ok = hash3(ox + x, y, oz + z, salt) < chance end
                        if ok and where then
                            local at = chunk:get_block(x, y, z)
                            if where == "air" then ok = at == air else ok = at ~= air and at ~= water end
                        end
                        if ok then
                            local put = mix and id(block(ox + x, y, oz + z)) or b
                            if meta then chunk:set_block_with_meta(x, y, z, put, meta)
                            else chunk:set_block(x, y, z, put) end
                        end
                    end
                end
            end
            if not (opt and opt.loose) and chunk.keep_caves_out then
                chunk:keep_caves_out(x1, o[2], z1, x2, o[5], z2)
            end
        end
    end
end

-- =========================================================================================================
-- MINESHAFTS: a dirt-floored hall with tunnels running off it, propped with fence posts and planks
-- =========================================================================================================
local SHAFT = 160
local SEA = 62
local function plan_mineshaft(rx, rz)
    local r = stream(rx, rz, 300)
    if r() > 0.75 then return false end
    local cx, cz = rx * SHAFT + 40 + r(0, 80), rz * SHAFT + 40 + r(0, 80)
    local cy = 16 + r(0, 18)
    -- (1.10) a mesa's shafts are of dark oak and run about sea level, out through its hills
    local mesa = terrain.biome(cx, cz):find("^mesa") ~= nil
    if mesa then cy = SEA - 4 + (cy % 9) end
    if not mesa and terrain.height(cx, cz) < cy + 14 then return false end
    local plank, post = mesa and "dark_oak_planks" or "planks", mesa and "dark_oak_fence" or "oak_fence"
    local function open_sky(x, y, z) return y + 2 >= terrain.height(x, z) - 6 end      -- (1.10: no spiders or props there)
    local P = new_plan()
    P.centre = { cx, cy, cz }
    local loose = { loose = true }
    P.box(cx - 5, cy - 1, cz - 5, cx + 5, cy - 1, cz + 5, "dirt")
    P.box(cx - 4, cy, cz - 4, cx + 4, cy + 3, cz + 4, "air", loose)

    local queue, made = {}, 0
    for d = 0, 3 do queue[#queue + 1] = { cx + DIR[d][1] * 5, cy, cz + DIR[d][2] * 5, d, 1 } end
    local at = 1
    while queue[at] and made < 44 do
        local x, y, z, d, depth = table.unpack(queue[at])
        at = at + 1
        local len = 4 * r(3, 6)
        local dx, dz = DIR[d][1], DIR[d][2]
        local sx, sz = -dz, dx                                  -- across the tunnel
        local ex, ez = x + dx * len, z + dz * len
        if abs(ex - cx) < 72 and abs(ez - cz) < 72 then
            made = made + 1
            local rise = r() < 0.18 and (r() < 0.5 and -4 or 4) or 0
            if y + rise < 12 or y + rise > 40 then rise = 0 end
            local spider = r() < 0.10 and rise == 0 and made > 3
                           and not open_sky(x + dx * (len // 2), y, z + dz * (len // 2))
            local function at_(i, side) return x + dx * i + sx * side, z + dz * i + sz * side end
            local function height(i) return y + (rise == 0 and 0 or (rise > 0 and min(rise, max(0, i - 2) // 1) or max(rise, -max(0, i - 2)))) end
            for i = 0, len do
                local h = height(i)
                local ax, az = at_(i, -1)
                local bx, bz = at_(i, 1)
                P.box(ax, h, az, bx, h + 2 + (rise ~= 0 and 1 or 0), bz, "air", loose)
                P.box(ax, h - 1, az, bx, h - 1, bz, plank, { where = "air" })       -- a bridge over gaps
            end
            for i = 2, len - 1, 4 do
                local h = height(i)
                local above = open_sky(at_(i, 0), h, select(2, at_(i, 0)))
                for _, side in ipairs(above and {} or { -1, 1 }) do
                    local px, pz = at_(i, side)
                    P.box(px, h, pz, px, h + 1, pz, post)
                    local wx, wz = at_(i + 1, side)
                    P.set(wx, h + 2, wz, "cobweb", { where = "air", chance = 0.14, salt = 301 })
                end
                local ax, az = at_(i, -1)
                local bx, bz = at_(i, 1)
                if not above then P.box(ax, h + 2, az, bx, h + 2, bz, plank, { chance = 0.85, salt = 302 }) end
                if r() < 0.3 then
                    local tx, tz = at_(i + 2, r() < 0.5 and -1 or 1)
                    P.set(tx, height(i + 2), tz, "torch", { where = "air" })
                end
            end
            if rise == 0 and r() < 0.3 then                        -- what is left of the track
                local rail = dz ~= 0 and "rail_ns" or "rail_ew"
                for i = 1, len - 1 do
                    local px, pz = at_(i, 0)
                    P.set(px, y - 1, pz, plank, { where = "air" })
                    P.set(px, y, pz, rail, { chance = open_sky(px, y, pz) and 0.7 or 0.9, salt = 303 })
                end
            end
            if spider then
                local ax, az = at_(2, -1)
                local bx, bz = at_(len - 2, 1)
                P.box(ax, y, az, bx, y + 2, bz, "cobweb", { where = "air", chance = 0.28, salt = 304 })
                local px, pz = at_(len // 2, 0)
                P.set(px, y - 1, pz, plank)
                P.set(px, y, pz, "spawner", { meta = 3 })
            elseif r() < 0.22 then
                local side = r() < 0.5 and -1 or 1
                local px, pz = at_(r(3, len - 3), side)
                local h = height(abs(px - x) + abs(pz - z) - 1)
                P.set(px, h - 1, pz, plank)
                if r() < 0.6 then                           -- (1.5) mostly left in a minecart now
                    P.set(px, h, pz, "cart_mineshaft", { meta = dz ~= 0 and 1 or 2 })
                else
                    P.chest(px, h, pz, dir_of(-sx * side, -sz * side), "mineshaft")
                end
            end
            if depth < 6 then
                local nx, ny, nz = ex + dx, y + rise, ez + dz
                if r() < 0.7 then queue[#queue + 1] = { nx, ny, nz, d, depth + 1 } end
                for _, turn in ipairs({ 1, 3 }) do
                    local t = (d + turn) % 4
                    if r() < 0.42 then queue[#queue + 1] = { ex + DIR[t][1] * 2, ny, ez + DIR[t][2] * 2, t, depth + 1 } end
                end
            end
        end
    end
    return P
end

-- =========================================================================================================
-- STRONGHOLDS: rooms on a grid, joined by stone brick corridors. Three to a world, far from the start.
-- =========================================================================================================
local CELLS, PITCH = 5, 13

local function bricks(x, y, z)
    local h = hash3(x, y, z, 320)
    if h < 0.18 then return "mossy_stone_bricks" end
    if h < 0.34 then return "cracked_stone_bricks" end
    if h < 0.37 then return "infested_stone_bricks" end
    return "stone_bricks"
end

local function stronghold_places()
    -- (1.9) 128 in eight rings, each ring further out than the last
    local out, r = {}, stream(0, 0, 310)
    for ring, count in ipairs({ 3, 6, 10, 15, 21, 28, 36, 9 }) do
        local turn = r() * math.pi * 2
        for i = 0, count - 1 do
            local a, d = turn + i * math.pi * 2 / count, 1408 + (ring - 1) * 3072 + r(0, 1280)
            out[#out + 1] = { floor(math.cos(a) * d), floor(math.sin(a) * d) }
        end
    end
    return out
end

local function plan_stronghold(n, sx, sz)
    local r = stream(sx, sz, 311)
    local base = max(12, min(32, terrain.height(sx, sz) - 24))
    local P = new_plan()
    P.centre = { sx, base, sz }
    local x0, z0 = sx - (CELLS - 1) * PITCH // 2, sz - (CELLS - 1) * PITCH // 2
    local function centre(i, j) return x0 + i * PITCH, z0 + j * PITCH end

    -- which cells join: a random tree over the grid (so every room can be reached), and a few more
    local links, seen, stack = {}, { [2 + 2 * CELLS] = true }, { { 2, 2 } }
    local function link(i, j, d) links[#links + 1] = { i, j, d } end
    while #stack > 0 do
        local i, j = table.unpack(stack[#stack])
        local open = {}
        for d = 0, 3 do
            local a, b = i + DIR[d][1], j + DIR[d][2]
            if a >= 0 and a < CELLS and b >= 0 and b < CELLS and not seen[a + b * CELLS] then open[#open + 1] = { a, b, d } end
        end
        if #open == 0 then stack[#stack] = nil
        else
            local a, b, d = table.unpack(open[r(1, #open)])
            seen[a + b * CELLS] = true
            link(i, j, d)
            stack[#stack + 1] = { a, b }
        end
    end
    for _ = 1, 4 do
        local i, j = r(0, CELLS - 2), r(0, CELLS - 2)
        link(i, j, r() < 0.5 and 1 or 2)
    end

    -- what each room is: the hall in the middle, the portal room in a corner, the rest shuffled
    local kinds = {}
    local portal = ({ { 0, 0 }, { CELLS - 1, 0 }, { 0, CELLS - 1 }, { CELLS - 1, CELLS - 1 } })[r(1, 4)]
    kinds[2 + 2 * CELLS], kinds[portal[1] + portal[2] * CELLS] = "hall", "portal"
    local wanted = { "library", "library", "store", "store", "prison", "prison", "fountain", "fountain" }
    for c = 0, CELLS * CELLS - 1 do
        if not kinds[c] and #wanted > 0 and r() < (#wanted) / (CELLS * CELLS - c) + 0.1 then
            kinds[c] = table.remove(wanted, r(1, #wanted))
        end
    end
    local function half(kind) return (kind and kind ~= "hall") and 4 or kind == "hall" and 4 or 2 end
    local function tall(kind) return kind == "library" and 8 or kind == "portal" and 7 or kind and 5 or 4 end

    -- shells first, then the empty space, so that no wall is built across a way through
    for j = 0, CELLS - 1 do for i = 0, CELLS - 1 do
        local k = kinds[i + j * CELLS]
        local x, z = centre(i, j)
        local h, t = half(k), tall(k)
        P.box(x - h - 1, base - 1, z - h - 1, x + h + 1, base + t, z + h + 1, bricks)
    end end
    local ways = {}
    for _, l in ipairs(links) do
        local i, j, d = l[1], l[2], l[3]
        local a, b = i + DIR[d][1], j + DIR[d][2]
        local x, z = centre(i, j)
        local h1, h2 = half(kinds[i + j * CELLS]), half(kinds[a + b * CELLS])
        local dx, dz = DIR[d][1], DIR[d][2]
        local ax, az = x + dx * (h1 + 1), z + dz * (h1 + 1)           -- in this room's wall
        local bx, bz = x + dx * (PITCH - h2 - 1), z + dz * (PITCH - h2 - 1)
        P.box(ax - abs(dz) * 2, base - 1, az - abs(dx) * 2, bx + abs(dz) * 2, base + 3, bz + abs(dx) * 2, bricks)
        ways[#ways + 1] = { ax, az, bx, bz, dx, dz }
    end
    for j = 0, CELLS - 1 do for i = 0, CELLS - 1 do
        local k = kinds[i + j * CELLS]
        local x, z = centre(i, j)
        local h, t = half(k), tall(k)
        P.box(x - h, base, z - h, x + h, base + t - 1, z + h, "air")
    end end
    for _, w in ipairs(ways) do
        local ax, az, bx, bz, dx, dz = table.unpack(w)
        P.box(ax - abs(dz), base, az - abs(dx), bx + abs(dz), base + 2, bz + abs(dx), "air")
    end

    -- doors: some ways in are shut, with a button either side of an iron one
    for _, w in ipairs(ways) do
        local ax, az, bx, bz, dx, dz = table.unpack(w)
        local roll = r()
        if roll < 0.45 then
            local iron = roll < 0.25
            local f = dir_of(dx, dz)
            local px, pz = abs(dz), abs(dx)
            P.box(ax - px, base, az - pz, ax + px, base + 2, az + pz, "stone_bricks")
            local name = iron and "iron_door" or "door"
            P.set(ax, base, az, name .. "_bottom", { meta = f })
            P.set(ax, base + 1, az, name .. "_top", { meta = f + 8 })
            if iron then                                         -- (a button's wall is behind the way it faces)
                P.set(ax + px - dx, base + 1, az + pz - dz, "button_off", { meta = dir_of(-dx, -dz) })
                P.set(ax + px + dx, base + 1, az + pz + dz, "button_off", { meta = dir_of(dx, dz) })
            end
        end
        for _, end_ in ipairs({ { ax - dx, az - dz }, { bx + dx, bz + dz } }) do     -- a torch inside each doorway
            if r() < 0.5 then
                P.set(end_[1] + abs(dz) * 2, base, end_[2] + abs(dx) * 2, "torch", { where = "air" })
            end
        end
    end

    -- what is in the rooms (kept clear of the doorways, which are in the middle of the walls)
    for j = 0, CELLS - 1 do for i = 0, CELLS - 1 do
        local k = kinds[i + j * CELLS]
        local x, z = centre(i, j)
        if k == "hall" then
            for _, sx_ in ipairs({ -2, 2 }) do for _, sz_ in ipairs({ -2, 2 }) do
                P.box(x + sx_, base, z + sz_, x + sx_, base + 4, z + sz_, bricks)
                P.set(x + sx_ // 2 * 1, base, z + sz_ // 2 * 1, "torch")
            end end
        elseif k == "library" then
            for _, s in ipairs({ { -4, -4, -2, -4 }, { 2, -4, 4, -4 }, { -4, 4, -2, 4 }, { 2, 4, 4, 4 },
                                 { -4, -3, -4, -2 }, { -4, 2, -4, 3 }, { 4, -3, 4, -2 }, { 4, 2, 4, 3 } }) do
                P.box(x + s[1], base, z + s[2], x + s[3], base + 2, z + s[4], "bookshelf")
                P.box(x + s[1], base + 5, z + s[2], x + s[3], base + 6, z + s[4], "bookshelf")
            end
            -- a gallery round the walls, a ladder up to it
            P.box(x - 4, base + 4, z - 4, x + 4, base + 4, z - 3, "planks")
            P.box(x - 4, base + 4, z + 3, x + 4, base + 4, z + 4, "planks")
            P.box(x - 4, base + 4, z - 2, x - 3, base + 4, z + 2, "planks")
            P.box(x + 3, base + 4, z - 2, x + 4, base + 4, z + 2, "planks")
            P.box(x + 2, base, z - 2, x + 2, base + 4, z - 2, "planks")
            P.box(x + 1, base, z - 2, x + 1, base + 4, z - 2, "ladder", { meta = 3 })
            P.box(x - 4, base + 6, z - 4, x + 4, base + 7, z + 4, "cobweb", { where = "air", chance = 0.07, salt = 321 })
            P.set(x, base, z, "torch")
            P.chest(x - 3, base + 5, z, 1, "library")
            P.set(x + 3, base + 5, z + 3, "torch")
        elseif k == "store" then
            P.box(x - 4, base, z - 4, x - 3, base + 1, z - 3, "planks", { chance = 0.8, salt = 322 })
            P.box(x + 3, base, z + 3, x + 4, base + 1, z + 4, "planks", { chance = 0.8, salt = 322 })
            P.chest(x - 4, base, z + 3, 1, "stronghold")
            P.chest(x + 4, base, z - 3, 3, "stronghold")
            P.set(x - 4, base, z + 2, "torch")
            P.box(x - 4, base + 3, z - 4, x + 4, base + 4, z + 4, "cobweb", { where = "air", chance = 0.05, salt = 323 })
        elseif k == "prison" then
            for _, s in ipairs({ -2, 2 }) do
                P.box(x + s, base, z - 4, x + s, base + 2, z - 2, "iron_bars")
                P.box(x + s, base, z + 2, x + s, base + 2, z + 4, "iron_bars")
                P.box(x + s, base + 3, z - 4, x + s, base + 4, z + 4, bricks)
                P.box(x + s, base, z - 2, x + s * 2, base + 2, z - 2, "iron_bars")
                P.box(x + s, base, z + 2, x + s * 2, base + 2, z + 2, "iron_bars")
            end
            P.set(x - 1, base, z - 4, "torch")
        elseif k == "fountain" then
            for _, s in ipairs({ { 2, 2 }, { -3, 2 }, { 2, -3 }, { -3, -3 } }) do
                local ax, az = x + s[1], z + s[2]
                P.box(ax - 1, base, az - 1, ax + 2, base, az + 2, "stone_bricks")
                P.box(ax, base, az, ax + 1, base, az + 1, "water")
            end
            P.set(x + 4, base + 1, z + 4, "torch")
            P.set(x - 4, base + 1, z - 4, "torch")
        elseif k == "portal" then
            -- the end portal's frames on their dais over lava; silverfish pour out of the spawner beside them
            P.box(x - 3, base, z - 3, x + 3, base, z + 3, bricks)
            P.box(x - 2, base - 1, z - 2, x + 2, base - 1, z + 2, "stone_bricks")
            P.box(x - 2, base, z - 2, x + 2, base, z + 2, "lava")
            P.box(x - 2, base + 2, z - 2, x + 2, base + 2, z + 2, "stone_bricks")
            P.box(x - 1, base + 2, z - 1, x + 1, base + 2, z + 1, "air")
            for _, s in ipairs({ { -2, -2 }, { 2, -2 }, { -2, 2 }, { 2, 2 } }) do
                P.box(x + s[1], base, z + s[2], x + s[1], base + 1, z + s[2], "iron_bars")
            end
            for n = -1, 1 do                        -- twelve frames round the 3x3 where the portal opens
                for i, at in ipairs({ { x - 2, z + n }, { x + 2, z + n }, { x + n, z - 2 }, { x + n, z + 2 } }) do
                    local eye = hash3(at[1], base + i, at[2], 325) < 0.1
                    P.set(at[1], base + 2, at[2], eye and "end_portal_frame_eye" or "end_portal_frame")
                end
            end
            P.box(x - 1, base + 1, z + 3, x + 1, base + 1, z + 3, "stone_bricks")     -- the step up
            P.set(x, base, z - 4, "spawner", { meta = 4 })
            P.set(x - 4, base, z - 4, "torch")
            P.set(x + 4, base, z + 4, "torch")
        else
            if r() < 0.5 then P.set(x - 2, base, z - 2, "torch") end
            P.box(x - 2, base + 2, z - 2, x + 2, base + 3, z + 2, "cobweb", { where = "air", chance = 0.08, salt = 324 })
        end
    end end
    return P
end

-- =========================================================================================================
-- VILLAGES: in plains, deserts and (1.7) savannas. A well, gravel roads, houses, farms, a smithy, a library and a church.
-- =========================================================================================================
local TOWN = 384
local function sea() return world_is_flat and world_is_flat() and 0 or SEA end   -- (a flat world has none)

-- where a region's village would stand, or nil (the first of a few places that is flat plains or desert)
local sites = {}
local function village_site(rx, rz)
    local key = rx .. "," .. rz
    local s = sites[key]
    if s ~= nil then return s or nil end
    local r = stream(rx, rz, 330)
    for _ = 1, 24 do
        local x, z = rx * TOWN + 64 + r(0, TOWN - 128), rz * TOWN + 64 + r(0, TOWN - 128)
        local biome = terrain.biome(x, z)
        if biome == "plains" or biome == "desert" or biome == "savanna" or biome == "taiga" or biome == "snowy_plains" then
            local low, high, ok = 999, 0, 0
            for dx = -32, 32, 16 do for dz = -32, 32, 16 do
                local h = terrain.height(x + dx, z + dz)
                low, high = min(low, h), max(high, h)
                local b = terrain.biome(x + dx, z + dz)
                if b == "plains" or b == "desert" or b == "forest" or b == "savanna" or b == "sunflower_plains" or b == "taiga" or b == "snowy_plains" then
                    ok = ok + 1
                end
            end end
            if low > sea() and high - low <= 9 and ok >= 18 then
                sites[key] = { x, z, biome == "desert", biome }
                return sites[key]
            end
        end
    end
    sites[key] = false
end

-- ---- the buildings are files: data/village.json and data/village/*.json (see the README there) ----
local schematics = require("schematics")
local json = rawget(_G, "json") or require("json")
local read_file = (structure and structure.read_mod_file) or engine.read_mod_file
local village = { buildings = {}, first = {}, spare = {}, spare_total = 0, desert_swap = {} }

local function building(entry)
    local name = "data/village/" .. tostring(entry.file)
    local text, why = read_file(name)
    local s
    if text then s, why = schematics.decode(text) end
    if not s then print("[Villages] " .. name .. ": " .. tostring(why)) return nil end
    for _, block in ipairs(schematics.palette(s)) do
        if block ~= "keep" and block ~= "air" and block ~= "wheat_random" and engine.get_block_id(block) == 0 then
            print("[Villages] " .. name .. ": there is no block called '" .. block .. "'")
        end
    end
    local w, h, d = schematics.size(s)
    local def = { w = w, h = h, d = d, cells = {}, below = entry.below or 0, loot = entry.loot, job = entry.job,
                  file = tostring(entry.file) }
    schematics.each(s, function(x, y, z, block, extra)
        if block == "keep" then return end
        def.cells[#def.cells + 1] = { x, y, z, block, extra }
        if block:find("door_bottom$") and (not def.door or z < def.door[2]) then def.door = { x, z } end
    end)
    def.door = def.door or { w // 2, 0 }
    return def
end

do
    local text, why = read_file("data/village.json")
    local index = text and json.decode(text)
    if type(index) ~= "table" then
        print("[Villages] data/village.json: " .. tostring(why or "not JSON"))
    else
        village.desert_swap = index.desert_swap or {}
        village.well = index.well and building(index.well)
        village.lamp = index.lamp and building(index.lamp)
        for _, entry in ipairs(index.buildings or {}) do
            local def = building(entry)
            if def then
                for _ = 1, entry.count or 0 do village.first[#village.first + 1] = def end
                if (entry.extra or 0) > 0 then
                    village.spare_total = village.spare_total + entry.extra
                    village.spare[#village.spare + 1] = { def, village.spare_total }
                end
            end
        end
    end
end

-- blocks whose metadata is the way they face (0 north, 1 east, 2 south, 3 west; higher bits are something else)
local FACED = { "torch_wall", "door_", "ladder", "chest", "furnace", "fence_gate", "trapdoor", "stairs", "bed", "button", "lever",
                "repeater", "piston", "dispenser", "jack_o_lantern", "carved_pumpkin", "sign", "vine" }
local function faced(name)
    for _, part in ipairs(FACED) do if name:find(part, 1, true) then return true end end
    return false
end
local FACE_NUMBER = { north = 0, east = 1, south = 2, west = 3 }

local function spare_building(r)
    if village.spare_total <= 0 then return nil end
    local roll = r() * village.spare_total
    for _, e in ipairs(village.spare) do if roll < e[2] then return e[1] end end
end

local function plan_village(rx, rz)
    local site = village_site(rx, rz)
    if not site then return false end
    local vx, vz, desert = site[1], site[2], site[3]
    local r = stream(vx, vz, 331)
    local P = new_plan()
    -- (1.10) each country builds with what it has
    local land = site[4]
    local swap = desert and village.desert_swap
        or land == "taiga" and { planks = "spruce_planks", log = "spruce_log", oak_fence = "spruce_fence" }
        or land == "savanna" and { planks = "acacia_planks", log = "acacia_log", oak_fence = "acacia_fence", cobble = "acacia_log" }
        or land == "snowy_plains" and { planks = "spruce_planks", log = "stripped_spruce_log", oak_fence = "spruce_fence" }
        or {}
    local dirt = swap.dirt or "dirt"
    local zombie = r() < 0.02                     -- (1.10) one village in fifty has been overrun
    if swap.log and engine.get_block_id(swap.log) == 0 then swap.log = "spruce_log" end
    if land == "taiga" or land == "snowy_plains" then swap.torch = "lantern" end      -- (1.14)
    -- (1.14) every house gets a bed and a job to do
    local jobs = { "composter", "blast_furnace", "smoker", "cartography_table", "brewing_stand", "barrel", "fletching_table",
                   "cauldron", "lectern", "stonecutter", "loom", "smithing_table", "grindstone" }
    for i = #jobs, 2, -1 do
        local j = 1 + floor(r() * i)
        jobs[i], jobs[j] = jobs[j], jobs[i]
    end
    local jobbed = 0
    local base = terrain.height(vx, vz)
    P.centre = { vx, base, vz }
    P.homes = {}                  -- who lives where (mcl_villagers)
    P.homes.zombie = zombie
    local taken = {}
    local function free(x1, z1, x2, z2)
        for _, t in ipairs(taken) do
            if x1 <= t[3] + 1 and x2 >= t[1] - 1 and z1 <= t[4] + 1 and z2 >= t[2] - 1 then return false end
        end
        taken[#taken + 1] = { x1, z1, x2, z2 }
        return true
    end
    -- level a patch: fill up to the floor from the land below, clear what is above
    local function level(x, z, y, top)
        local h = terrain.height(x, z)
        if h < y - 1 then P.box(x, h, z, x, y - 1, z, dirt) end
        P.box(x, y + 1, z, x, max(y + top, h + 6), z, "air")
    end

    -- put a building file down. (u, v): across its front from the left, and back from the front; (ax, az) runs along
    -- the road, (nx, nz) away from it; y is the floor
    local function stamp(def, ox, oz, ax, az, nx, nz, y)
        local mirrored = ax * nz - az * nx < 0                 -- the other side of the road: count u from the far end
        local function world(u, v)
            if mirrored then u = def.w - 1 - u end
            return ox + ax * u + nx * v, oz + az * u + nz * v
        end
        local right = mirrored and dir_of(-ax, -az) or dir_of(ax, az)
        local faces = { [0] = dir_of(-nx, -nz), right, dir_of(nx, nz), (right + 2) % 4 }      -- front right back left
        local mine = swap
        -- (stone stays stone in churches, smithies and about the well)
        if mine.cobble and (def.file == "church.json" or def.file == "smithy.json" or def.file == "well.json") then
            mine = {}
            for k, v in pairs(swap) do if k ~= "cobble" then mine[k] = v end end
        end
        for _, c in ipairs(def.cells) do
            local u, up, v, name, extra = c[1], c[2], c[3], c[4], c[5]
            local x, z = world(u, v)
            local at = y + up - def.below
            name = mine[name] or name
            -- (1.11) the floor of a desert well is sandstone, of a savanna one acacia log
            if def.file == "well.json" and up == 0 and c[4] == "cobble" then
                name = desert and "sandstone" or land == "savanna" and "acacia_log" or name
            end
            if zombie and (name:find("^door") or name:find("^torch") or name == "lantern") then name = "air" end
            if zombie then                                    -- (1.14) left to moss and spiders
                if name == "cobble" and hash3(x, at, z, 334) < 0.4 then name = "mossy_cobblestone"
                elseif name == "air" and up > def.below and hash3(x, at, z, 335) < 0.05 then name = "cobweb" end
                if name == "mossy_cobblestone" and engine.get_block_id(name) == 0 then name = "mossy_cobble" end
            end
            local meta = extra and extra.meta
            if name == "wheat_random" then
                -- (1.4: some villages' fields grow carrots or potatoes; a whole plot grows one thing)
                local sort = floor(hash3(ox, oz, 7, 333) * 4)
                if sort == 1 and (engine.get_block_id("carrots_0") or 0) ~= 0 then
                    name = "carrots_" .. floor(hash3(u, v, ox + oz, 332) * 4)
                elseif sort == 2 and (engine.get_block_id("potatoes_0") or 0) ~= 0 then
                    name = "potatoes_" .. floor(hash3(u, v, ox + oz, 332) * 4)
                elseif sort == 3 and (engine.get_block_id("beetroot_0") or 0) ~= 0 then       -- (1.9)
                    name = "beetroot_" .. floor(hash3(u, v, ox + oz, 332) * 4)
                else name = "wheat_" .. floor(hash3(u, v, ox + oz, 332) * 8) end
            elseif faced(name) then
                local word = extra and extra.st and extra.st.facing
                local n = word and FACE_NUMBER[word] or (meta and meta % 4)
                local rest = meta and meta - meta % 4 or (name:find("_top$") and name:find("door") and 8 or 0)
                if not n then n = (name:find("door") or name:find("ladder")) and 2 or 0 end
                meta = faces[n] + rest
            end
            if name == "chest" and def.loot then P.chest(x, at, z, meta or faces[0], def.loot)
            else P.set(x, at, z, name, meta and { meta = meta }) end
        end
        return world
    end

    -- the well
    local well = village.well
    if well then
        local ox, oz = vx - well.w // 2, vz - well.d // 2
        free(ox - 1, oz - 1, ox + well.w, oz + well.d)
        for x = ox, ox + well.w - 1 do for z = oz, oz + well.d - 1 do level(x, z, base, max(5, well.h - well.below)) end end
        local swapped = swap
        swap = {}                                             -- (1.6.2: a desert village's well is cobble too)
        stamp(well, ox, oz, 1, 0, 0, 1, base)
        swap = swapped
        -- (1.10) cobble underfoot round the well
        for x = ox - 1, ox + well.w do for z = oz - 1, oz + well.d do
            if x < ox or x >= ox + well.w or z < oz or z >= oz + well.d then P.set(x, base, z, "cobble") end
        end end
    end

    -- (1.14) two free squares for a bed and one for a job block, on the floor inside, clear of the door
    local function furnish(def, world, y, nx, nz, job)
        local open, solid, doors = {}, {}, {}
        for _, c in ipairs(def.cells) do
            local k = c[1] .. "," .. c[3]
            local up = c[2] - def.below
            if up == 0 and c[4] ~= "air" then solid[k] = true end
            if up == 1 and c[4] == "air" then open[k] = (open[k] or 0) + 1 end
            if up == 2 and c[4] == "air" then open[k] = (open[k] or 0) + 1 end
            if c[4]:find("^door") then doors[#doors + 1] = { c[1], c[3] } end
        end
        local function free_at(u, v)
            local k = u .. "," .. v
            if u < 1 or v < 1 or u > def.w - 2 or v > def.d - 2 or open[k] ~= 2 or not solid[k] then return false end
            for _, d in ipairs(doors) do if abs(d[1] - u) + abs(d[2] - v) <= 1 then return false end end
            return true
        end
        for v = def.d - 2, 1, -1 do                      -- the bed: from a free square towards the back
            for u = 1, def.w - 2 do
                if free_at(u, v) and free_at(u, v - 1) then
                    local fx, fz = world(u, v - 1)
                    local f = dir_of(nx, nz)
                    P.set(fx, y + 1, fz, "bed", { meta = f })
                    local hx, hz = world(u, v)
                    P.set(hx, y + 1, hz, "bed_head", { meta = f })
                    open[u .. "," .. v], open[u .. "," .. (v - 1)] = nil, nil
                    goto placed
                end
            end
        end
        ::placed::
        if job then
            for v = def.d - 2, 1, -1 do
                for u = def.w - 2, 1, -1 do
                    if free_at(u, v) then
                        local x, z = world(u, v)
                        P.set(x, y + 1, z, job, { meta = dir_of(-nx, -nz) })
                        return
                    end
                end
            end
            local x, z = world(def.w, 0)                  -- (no room indoors: beside the front)
            P.set(x, y + 1, z, job, { meta = dir_of(-nx, -nz) })
        end
    end

    local function build(def, ox, oz, ax, az, nx, nz)
        local function world(u, v) return ox + ax * u + nx * v, oz + az * u + nz * v end
        local x1, z1 = world(0, 0)
        local x2, z2 = world(def.w - 1, def.d - 1)
        x1, x2, z1, z2 = min(x1, x2), max(x1, x2), min(z1, z2), max(z1, z2)
        local dx, dz = world(def.w // 2, 0)
        local y = terrain.height(dx - nx, dz - nz)                  -- level with the ground at the door
        if y <= sea() then return false end
        for x = x1, x2 do for z = z1, z2 do
            if abs(terrain.height(x, z) - y) > 5 then return false end
        end end
        if not free(x1, z1, x2, z2) then return false end
        for x = x1, x2 do for z = z1, z2 do level(x, z, y, max(9, def.h - def.below)) end end
        local place = stamp(def, ox, oz, ax, az, nx, nz, y)
        if def.file == "farm.json" and not zombie then
            local fx, fz = place(-1, 0)
            P.set(fx, y + 1, fz, "composter")
        end
        if def.job then
            if not zombie then
                jobbed = jobbed + 1
                furnish(def, place, y, nx, nz, jobs[(jobbed - 1) % #jobs + 1])
            end
            local u, v = def.door[1], def.door[2]
            local dx1, dz1 = place(u, v)
            local ix, iz = place(u, min(v + 2, max(0, def.d - 2)))
            local ox1, oz1 = place(u, v - 1)
            P.homes[#P.homes + 1] = { y = y + 1, door = { dx1, dz1 }, inside = { ix, iz }, outside = { ox1, oz1 } }
        end
        return true
    end

    -- the meeting bell, by the well
    if well then P.set(vx - well.w // 2 - 1, base + 1, vz - well.d // 2 - 1, "bell") end

    -- four roads out from the well, buildings both sides
    local next_one = 1
    local roads = {}
    for d = 0, 3 do
        local dx, dz = DIR[d][1], DIR[d][2]
        local len = 22 + r(0, 22)
        roads[#roads + 1] = { d, len }
        for i = 3, len do
            for s = -1, 1 do
                local x, z = vx + dx * i - dz * s, vz + dz * i + dx * s
                local h = terrain.height(x, z)
                if h >= sea() then
                    P.box(x, h + 1, z, x, h + 4, z, "air")
                    -- (1.10) a path suits the ground it crosses
                    local under = terrain.biome(x, z)
                    if under:find("^desert") then P.set(x, h, z, "sandstone")
                    elseif under:find("beach") then
                        P.set(x, h - 1, z, land == "savanna" and "acacia_log" or "cobble")
                        P.set(x, h, z, "gravel")
                    else P.set(x, h, z, "grass_path") end
                else
                    P.set(x, SEA, z, desert and "smooth_sandstone" or swap.planks or "planks")      -- a bridge over water
                end
                if s == 0 then taken[#taken + 1] = { x, z, x, z } end
            end
            taken[#taken + 1] = { vx + dx * i - abs(dz), vz + dz * i - abs(dx), vx + dx * i + abs(dz), vz + dz * i + abs(dx) }
        end
    end
    for slot = 0, 3 do
        for _, road in ipairs(roads) do
            local d, len = road[1], road[2]
            local dx, dz = DIR[d][1], DIR[d][2]
            for _, s in ipairs({ 1, -1 }) do
                local i = 7 + slot * 11
                if i <= len - 2 then
                    local def = village.first[next_one] or spare_building(r)
                    local nx, nz = -dz * s, dx * s                       -- away from the road
                    local ox, oz = vx + dx * i + nx * 3, vz + dz * i + nz * 3
                    if def and build(def, ox, oz, dx, dz, nx, nz) then next_one = next_one + 1 end
                    if r() < 0.3 and village.lamp then
                        build(village.lamp, vx + dx * (i - 2) + nx * 2, vz + dz * (i - 2) + nz * 2, dx, dz, nx, nz)
                    end
                end
            end
        end
    end
    return P
end

-- ---- structures from other mods (mcl_temples). def = { key = , make = function(rx, rz) -> plan or false,
-- size = a region's width, reach = how far a plan stretches past a chunk, names = { locate name, ... },
-- clearing = function(x, z) -> true where no tree may grow }
local added = {}
mcl.structures = { plan = new_plan, stream = stream, hash = hash3, marks = function(...) return mcl.structures.mark_chests(...) end,
                   village_site = village_site, town = TOWN, paint = paint, add = function(def) added[#added + 1] = def end }

-- ---- which plans reach a chunk ----
local plans, plan_seed = {}, nil
local function fresh()
    if plan_seed ~= terrain.seed() then plans, sites, plan_seed = {}, {}, terrain.seed() end
end
local function cached(key, make, ...)
    local p = plans[key]
    if p == nil then p = make(...) or false; plans[key] = p end
    return p or nil
end

local function plans_near(x1, z1, x2, z2)
    fresh()
    local out = {}
    local tune = world_tuning and world_tuning() or {}          -- (1.8: Customized)
    if world_is_flat and world_is_flat() then              -- a flat world has villages only
        for rx = (x1 - 64) // TOWN, (x2 + 64) // TOWN do
            for rz = (z1 - 64) // TOWN, (z2 + 64) // TOWN do out[#out + 1] = cached("v" .. rx .. "," .. rz, plan_village, rx, rz) end
        end
        return out
    end
    for rx = (x1 - 90) // SHAFT, (x2 + 90) // SHAFT do
        for rz = (z1 - 90) // SHAFT, (z2 + 90) // SHAFT do
            if tune.mineshafts ~= false then out[#out + 1] = cached("m" .. rx .. "," .. rz, plan_mineshaft, rx, rz) end
        end
    end
    for n, at in ipairs(tune.strongholds ~= false and stronghold_places() or {}) do
        if x2 >= at[1] - 48 and x1 <= at[1] + 48 and z2 >= at[2] - 48 and z1 <= at[2] + 48 then
            out[#out + 1] = cached("s" .. n, plan_stronghold, n, at[1], at[2])
        end
    end
    for _, d in ipairs(added) do
        if tune[d.group or "temples"] ~= false then
        for rx = (x1 - d.reach) // d.size, (x2 + d.reach) // d.size do
            for rz = (z1 - d.reach) // d.size, (z2 + d.reach) // d.size do
                out[#out + 1] = cached(d.key .. rx .. "," .. rz, d.make, rx, rz)
            end
        end
        end
    end
    -- (strongholds are painted after mineshafts, villages last)
    for rx = (x1 - 64) // TOWN, (x2 + 64) // TOWN do
        for rz = tune.villages ~= false and (z1 - 64) // TOWN or 1e9, tune.villages ~= false and (z2 + 64) // TOWN or -1e9 do
            out[#out + 1] = cached("v" .. rx .. "," .. rz, plan_village, rx, rz)
        end
    end
    return out
end

-- the village whose land (x, z) is in: its key, centre {x, y, z} and homes (nil: none here)
function mcl.village_at(x, z)
    fresh()
    local rx, rz = floor(x) // TOWN, floor(z) // TOWN
    local p = cached("v" .. rx .. "," .. rz, plan_village, rx, rz)
    if p then return rx .. "," .. rz, p.centre, p.homes end
end

-- no trees or huge mushrooms inside a village
function mcl.clearing(x, z)
    fresh()
    for _, d in ipairs(added) do if d.clearing and d.clearing(x, z) then return true end end
    local site = village_site(x // TOWN, z // TOWN)
    return site ~= nil and abs(x - site[1]) <= 52 and abs(z - site[2]) <= 52
end

-- (a flat world is laid by the engine, which then asks here for anything more)
function decorate_flat_chunk(chunk, cx, cz)
    for _, p in ipairs(plans_near(cx * 16, cz * 16, cx * 16 + 15, cz * 16 + 15)) do paint(chunk, cx, cz, p) end
end

local previous_generate = generate_chunk
function generate_chunk(chunk, cx, cz, ...)
    if previous_generate then previous_generate(chunk, cx, cz, ...) end
    for _, p in ipairs(plans_near(cx * 16, cz * 16, cx * 16 + 15, cz * 16 + 15)) do paint(chunk, cx, cz, p) end
end

-- /locate village | stronghold | mineshaft
function mcl.locate_structure(what, x, z)
    fresh()
    local best, out = math.huge, nil
    local function take(c)
        local d = (c[1] - x) ^ 2 + (c[3] - z) ^ 2
        if d < best then best, out = d, c end
    end
    local asked = false                              -- (a structure from a file, by its name or its group)
    for _, d in ipairs(added) do
        local mine = false
        for _, name in pairs(d.names or {}) do mine = mine or name == what end
        if mine then
            asked = true
            local found = false
            for ring = 0, 10 do
                for rx = x // d.size - ring, x // d.size + ring do
                    for rz = z // d.size - ring, z // d.size + ring do
                        if max(abs(rx - x // d.size), abs(rz - z // d.size)) == ring then
                            local p = cached(d.key .. rx .. "," .. rz, d.make, rx, rz)
                            if p then take(p.centre); found = true end
                        end
                    end
                end
                if found and ring > 0 then break end
            end
        end
    end
    if asked then
        if out then return out[1], out[3], out[2] end
        return
    end
    if what == "stronghold" then
        -- (only the nearest is worked out: there are 128 of them)
        local near, at_n, at_d = nil, nil, math.huge
        for n, at in ipairs(stronghold_places()) do
            local d = (at[1] - x) ^ 2 + (at[2] - z) ^ 2
            if d < at_d then near, at_n, at_d = at, n, d end
        end
        take(cached("s" .. at_n, plan_stronghold, at_n, near[1], near[2]).centre)
    else
        local size, key, make = SHAFT, "m", plan_mineshaft
        if what == "village" then size, key, make = TOWN, "v", plan_village end
        for ring = 0, 8 do
            for rx = x // size - ring, x // size + ring do
                for rz = z // size - ring, z // size + ring do
                    if max(abs(rx - x // size), abs(rz - z // size)) == ring then
                        local p = cached(key .. rx .. "," .. rz, make, rx, rz)
                        if p then take(p.centre) end
                    end
                end
            end
            if out and ring > 0 and best < (ring * size) ^ 2 then break end
        end
    end
    if out then return out[1], out[3], out[2] end
end

-- ---- chests ----
local function marks(kind, pools)
    loot.register("mcl:chests/" .. kind, { pools = pools })
    engine.register_block("loot_" .. kind, 1, 1, 1, "mcl_planks.png", nil,
        { description = "Chest Mark", hardness = 2, drops = "chest", in_creative = false })
    engine.register_abm({ label = kind .. " chests are filled", nodenames = { "loot_" .. kind }, interval = 1, chance = 1,
        action = function(x, y, z, _, meta) mcl.fill_loot_chest(x, y, z, (tonumber(meta) or 0) % 4, "mcl:chests/" .. kind) end })
end
mcl.structures.mark_chests = marks
-- a mineshaft's chest cart, on a length of rail (a mark until someone is near)
engine.register_block("cart_mineshaft", 1, 1, 1, "mcl_planks.png", nil,
    { description = "Cart Mark", hardness = 2, drops = "", in_creative = false })
engine.register_abm({ label = "mineshaft carts are filled", nodenames = { "cart_mineshaft" }, interval = 1, chance = 1,
    action = function(x, y, z, _, meta)
        engine.set_block(x, y, z, (tonumber(meta) or 1) == 2 and "rail_ew" or "rail_ns")
        local cart = entities.spawn("mcl:chest_minecart", x + 0.5, y + 0.07, z + 0.5)
        if not cart then return end
        local items, free = {}, {}
        for i = 1, 27 do items[i], free[i] = 0, i end
        for _, s in ipairs(loot.roll("mcl:chests/mineshaft") or {}) do
            if #free == 0 then break end
            local book = s.item == "enchanted_book" and mcl.random_book_meta
            items[table.remove(free, math.random(#free))] = { s.item,
                math.min(book and 1 or s.count, mcl.max_stack(s.item)), book and (book()) or "" }
        end
        cart.data.items = items
    end })
local function e(item, weight, lo, hi) return { item = item, weight = weight, count = lo and { lo, hi or lo } or nil } end

marks("mineshaft", {                                             -- (1.9's three pools)
    { rolls = 1, entries = { e("golden_apple", 20), e("enchanted_golden_apple", 1), e("name_tag", 30), e("enchanted_book", 10),
        e("iron_pickaxe", 5), { empty = true, weight = 5 } } },
    { rolls = { 2, 4 }, entries = { e("iron_ingot", 10, 1, 5), e("gold_ingot", 5, 1, 3), e("redstone", 5, 4, 9),
        e("lapis_lazuli", 5, 4, 9), e("diamond", 3, 1, 2), e("coal", 10, 3, 8), e("bread", 15, 1, 3), e("melon_seeds", 10, 2, 4),
        e("pumpkin_seeds", 10, 2, 4), e("beetroot_seeds", 10, 2, 4) } },
    { rolls = 3, entries = { e("rail", 20, 4, 8), e("powered_rail", 5, 1, 4), e("detector_rail", 5, 1, 4),
        e("activator_rail", 5, 1, 4), e("torch", 15, 1, 16) } } })
marks("stronghold", { { rolls = { 2, 4 }, entries = {
    e("ender_pearl", 10), e("diamond", 3, 1, 3), e("iron_ingot", 10, 1, 5), e("gold_ingot", 5, 1, 3),
    e("redstone", 5, 4, 9), e("bread", 15, 1, 3), e("apple", 15, 1, 3), e("iron_pickaxe", 5), e("iron_sword", 5),
    e("iron_chestplate", 5), e("iron_helmet", 5), e("iron_leggings", 5), e("iron_boots", 5), e("golden_apple", 1),
    e("melon_seeds", 8, 2, 4), e("pumpkin_seeds", 8, 2, 4), e("enchanted_book", 3) } } })
marks("library", { { rolls = { 2, 10 }, entries = {          -- (1.9)
    e("book", 20, 1, 3), e("paper", 20, 2, 7), e("compass", 1), e("map_empty", 1), e("apple", 4, 1, 2), e("enchanted_book", 10) } } })
marks("smithy", { { rolls = { 3, 8 }, entries = {
    e("diamond", 3, 1, 3), e("iron_ingot", 10, 1, 5), e("gold_ingot", 5, 1, 3), e("bread", 15, 1, 3),
    e("apple", 15, 1, 3), e("iron_pickaxe", 5), e("iron_sword", 5), e("iron_chestplate", 5), e("iron_helmet", 5),
    e("iron_leggings", 5), e("iron_boots", 5), e("obsidian", 5, 3, 7), e("sapling", 5, 3, 7), e("saddle", 3), e("enchanted_book", 2) } } })

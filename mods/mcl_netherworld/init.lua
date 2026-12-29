-- 1.16 Nether Update: the Nether's biomes and what is built in it. Everything is worked out from the seed and the
-- place alone, so a host, a server and a guest all agree on which biome is where.
local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local loot = require("loot")
local NETHER, SEA = "mcl:nether", 31
local S, terrain = mcl.structures, mcl.terrain

local function seed_now() return floor(tonumber(terrain.seed()) or 0) & 0xffffff end
local function hash(x, y, z, seed)
    local h = (x * 374761393 + y * 668265263 + z * 2147483647 + seed * 1442695041) & 0xffffffff
    h = ((h ~ (h >> 13)) * 1274126177) & 0xffffffff
    return ((h ~ (h >> 16)) & 0xffffff) / 0x1000000
end
local function ease(t) return t * t * (3 - 2 * t) end
local function lerp(a, b, t) return a + (b - a) * t end
local function noise(x, z, seed)
    local ix, iz = floor(x), floor(z)
    local tx, tz = ease(x - ix), ease(z - iz)
    return lerp(lerp(hash(ix, 0, iz, seed), hash(ix + 1, 0, iz, seed), tx),
                lerp(hash(ix, 0, iz + 1, seed), hash(ix + 1, 0, iz + 1, seed), tx), tz)
end

local NAMES = { nether_wastes = "Nether Wastes", crimson_forest = "Crimson Forest", warped_forest = "Warped Forest",
                soul_sand_valley = "Soul Sand Valley", basalt_deltas = "Basalt Deltas" }
local function biome_of(x, z, seed)
    local t = noise(x / 170, z / 170, seed + 61) * 0.85 + noise(x / 23, z / 23, seed + 62) * 0.15
    local h = noise(x / 170, z / 170, seed + 63) * 0.85 + noise(x / 23, z / 23, seed + 64) * 0.15
    if h > 0.6 then return t > 0.5 and "crimson_forest" or "warped_forest" end
    if t < 0.34 then return "soul_sand_valley" end
    if t > 0.66 then return "basalt_deltas" end
    return "nether_wastes"
end
function mcl.nether_biome(x, z) return biome_of(floor(x), floor(z), seed_now()) end
mcl.nether_biome_names = NAMES

-- ---------------------------------------------------------------------------
-- The ground of each biome, what grows on it, and the veins in the rock
-- ---------------------------------------------------------------------------
local ids = {}
local function id(name)
    local v = ids[name]
    if not v then v = engine.get_block_id(name); ids[name] = v end
    return v
end

local function decorate(chunk, cx, cz)
    local seed = seed_now()
    local ox, oz = cx * 16, cz * 16
    local air, lava, rack, soul, gravel = id("air"), id("lava"), id("netherrack"), id("soul_sand"), id("gravel")
    local column = {}
    local function set(x, y, z, name) chunk:set_block(x, y, z, id(name)) end
    local function get(x, y, z) return chunk:get_block(x, y, z) end
    local function free(x, y, z) return x >= 0 and x < 16 and z >= 0 and z < 16 and y < 127 and get(x, y, z) == air end

    local fungi = {}
    for x = 0, 15 do
        for z = 0, 15 do
            local wx, wz = ox + x, oz + z
            local biome = biome_of(wx, wz, seed)
            local function r(y, k) return hash(wx, y, wz, seed + k) end
            for y = 0, 127 do column[y] = get(x, y, z) end
            if biome ~= "nether_wastes" then
                for y = 4, 123 do
                    local b = column[y]
                    if b == rack or b == soul or b == gravel then
                        local open, under = column[y + 1] == air, column[y - 1] == air
                        if biome == "crimson_forest" or biome == "warped_forest" then
                            local warped = biome == "warped_forest"
                            if open then
                                if r(y, 70) < 0.04 then set(x, y, z, warped and "warped_wart_block" or "nether_wart_block")
                                else set(x, y, z, warped and "warped_nylium" or "crimson_nylium") end
                                local p = r(y, 71)
                                if p < 0.022 and x >= 3 and x <= 12 and z >= 3 and z <= 12 then
                                    fungi[#fungi + 1] = { warped and "warped_fungus" or "crimson_fungus", x, y + 1, z }
                                elseif warped then
                                    if p < 0.12 then set(x, y + 1, z, "warped_roots")
                                    elseif p < 0.2 then set(x, y + 1, z, "nether_sprouts")
                                    elseif p < 0.225 then set(x, y + 1, z, "warped_fungus")
                                    elseif p < 0.243 then
                                        local len = 1 + floor(r(y, 72) * 7)
                                        for k = 1, len do
                                            if column[y + k] ~= air then break end
                                            local last = k == len or column[y + k + 1] ~= air
                                            set(x, y + k, z, last and "twisting_vines" or "twisting_vines_plant")
                                        end
                                    end
                                else
                                    if p < 0.13 then set(x, y + 1, z, "crimson_roots")
                                    elseif p < 0.16 then set(x, y + 1, z, "crimson_fungus")
                                    elseif p < 0.163 then set(x, y + 1, z, "warped_fungus") end
                                end
                            elseif b ~= rack then
                                chunk:set_block(x, y, z, rack)
                            end
                            if under and not warped then
                                local p = r(y, 73)
                                if p < 0.03 then
                                    local len = 1 + floor(r(y, 74) * 6)
                                    for k = 1, len do
                                        if column[y - k] ~= air then break end
                                        set(x, y - k, z, (k == len or column[y - k - 1] ~= air) and "weeping_vines" or "weeping_vines_plant")
                                    end
                                elseif p < 0.07 and column[y - 1] == air then
                                    set(x, y - 1, z, "nether_wart_block")
                                end
                            end
                        elseif biome == "soul_sand_valley" then
                            local skin = column[y + 1] == air or (y < 125 and column[y + 2] == air) or (y < 124 and column[y + 3] == air)
                            if skin or under then
                                set(x, y, z, noise(wx / 9, wz / 9, seed + 75) < 0.5 and "soul_sand" or "soul_soil")
                                if open and r(y, 76) < 0.004 then set(x, y + 1, z, "soul_fire") end
                            end
                        else                                            -- basalt deltas
                            local skin = column[y + 1] == air or (y < 125 and column[y + 2] == air) or (y < 124 and column[y + 3] == air)
                                or under or (y > 1 and column[y - 2] == air)
                            if skin then
                                set(x, y, z, noise(wx / 6, wz / 6, seed + 77) + (r(y, 78) - 0.5) * 0.3 < 0.52 and "basalt" or "blackstone")
                            end
                            if open and y >= SEA then
                                local p = r(y, 79)
                                if p < 0.1 then                                       -- a stub of a column
                                    for k = 1, 1 + floor(r(y, 80) ^ 2 * 5) do
                                        if column[y + k] ~= air then break end
                                        set(x, y + k, z, "basalt")
                                    end
                                elseif p < 0.16 and x > 0 and x < 15 and z > 0 and z < 15 and column[y - 1] ~= air
                                    and get(x - 1, y, z) ~= air and get(x + 1, y, z) ~= air
                                    and get(x, y, z - 1) ~= air and get(x, y, z + 1) ~= air then
                                    chunk:set_block(x, y, z, lava)                   -- a puddle of the delta
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    for _, f in ipairs(fungi) do
        local n = 0
        mcl.huge_fungus(f[1], f[2], f[3], f[4], function(x, y, z, name) if x >= 0 and x < 16 and z >= 0 and z < 16 and y < 127 then set(x, y, z, name) end end,
            free, function(a, b)
                n = n + 1
                local v = hash(ox + f[2] * 31 + n, f[3], oz + f[4] * 17, seed + 81)
                if not a then return v end
                return a + floor(v * (b - a + 1))
            end)
    end

    -- basalt pillars, floor to roof, in the valleys
    for n = 1, 4 do
        local x, z = 1 + floor(hash(cx, n, cz, seed + 82) * 14), 1 + floor(hash(cx, n, cz, seed + 83) * 14)
        if hash(cx, n, cz, seed + 84) < 0.22 and biome_of(ox + x, oz + z, seed) == "soul_sand_valley" then
            for dx = -1, 1 do
                for dz = -1, 1 do
                    if dx * dz == 0 or hash(ox + x + dx, n, oz + z + dz, seed + 85) < 0.4 then
                        local inside = false
                        for y = SEA, 122 do
                            if get(x + dx, y, z + dz) == air then set(x + dx, y, z + dz, "basalt") inside = true
                            elseif inside then break end
                        end
                    end
                end
            end
        end
    end

    -- a nether fossil: ribs of bone (with some basalt) standing out of the valley floor
    if hash(cx, 9, cz, seed + 86) < 0.09 and biome_of(ox + 8, oz + 8, seed) == "soul_sand_valley" then
        for y = SEA + 1, 100 do
            if get(8, y, 8) == air and get(8, y - 1, 8) ~= air and get(8, y - 1, 8) ~= lava then
                local along = hash(cx, 10, cz, seed + 87) < 0.5
                local function bone(a, b, c)
                    local x, z = along and 8 + a or 8 + c, along and 8 + c or 8 + a
                    if y + b < 126 then set(x, y + b, z, hash(ox + x, y + b, oz + z, seed + 88) < 0.12 and "basalt" or "bone_block") end
                end
                for a = -5, 5 do bone(a, 0, 0) end
                for a = -4, 4, 2 do
                    local high = 2 + floor(hash(cx, a + 20, cz, seed + 89) * 3)
                    for side = -1, 1, 2 do
                        bone(a, 0, side)
                        for b = 0, high do bone(a, b, side * 2) end
                        if hash(cx, a + side * 30, cz, seed + 90) < 0.7 then bone(a, high + 1, side) end
                    end
                end
                break
            end
        end
    end

    -- veins: ancient debris is buried out of sight, the others are not so shy
    local function buried(x, y, z)
        if x < 1 or x > 14 or z < 1 or z > 14 then return false end
        for _, d in ipairs({ { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }) do
            local n = get(x + d[1], y + d[2], z + d[3])
            if n == air or n == lava then return false end
        end
        return true
    end
    local function vein(k, name, ylo, yhi, most, ok)
        local x = 1 + floor(hash(cx, k, cz, seed + 91) * 14)
        local y = ylo + floor(hash(cx, k, cz, seed + 92) * (yhi - ylo + 1))
        local z = 1 + floor(hash(cx, k, cz, seed + 93) * 14)
        for i = 1, 1 + floor(hash(cx, k, cz, seed + 94) * most) do
            local at = x >= 0 and x < 16 and z >= 0 and z < 16 and y > 1 and y < 126 and get(x, y, z)
            if at == rack and (not ok or ok(x, y, z)) then set(x, y, z, name) end
            local way = floor(hash(cx, k * 40 + i, cz, seed + 95) * 6)
            x = x + (way == 0 and 1 or way == 1 and -1 or 0)
            y = y + (way == 2 and 1 or way == 3 and -1 or 0)
            z = z + (way == 4 and 1 or way == 5 and -1 or 0)
        end
    end
    vein(1, "ancient_debris", 8, 22, 3, buried)
    vein(2, "ancient_debris", 8, 119, 2, buried)
    for k = 10, 19 do vein(k, "nether_gold_ore", 10, 117, 10) end
    for k = 30, 31 do vein(k, "blackstone", 5, 28, 30) end
end
table.insert(mcl.nether_decorate, 1, decorate)              -- the land first; fortresses are built on it

-- ---------------------------------------------------------------------------
-- Bastion remnants
-- ---------------------------------------------------------------------------
local function item(name, weight, lo, hi, data) return { item = name, weight = weight, count = lo and { lo, hi or lo } or nil, data = data } end
S.mark_chests("bastion", { { rolls = { 3, 6 }, entries = {
    item("gold_ingot", 12, 1, 6), item("iron_ingot", 10, 2, 8), item("gold_block", 2), item("golden_carrot", 6, 4, 12),
    item("crossbow", 5), item("spectral_arrow", 6, 4, 16),
    item("gilded_blackstone", 6, 1, 5), item("chain", 6, 2, 10), item("crying_obsidian", 5, 1, 5), item("obsidian", 6, 4, 8),
    item("magma_cream", 4, 2, 6), item("gold_boots", 3), item("gold_helmet", 3), item("arrow", 8, 5, 17),
    item("snout_banner_pattern", 2), item("ancient_debris", 2), item("netherite_scrap", 1),
} } })
S.mark_chests("treasure", { { rolls = { 3, 5 }, entries = {
    item("netherite_ingot", 4), item("ancient_debris", 6, 1, 2), item("netherite_scrap", 6, 1, 2),
    item("diamond", 8, 2, 6), item("diamond_sword", 3), item("diamond_chestplate", 2), item("gold_block", 8, 2, 5),
    item("iron_block", 6, 2, 5), item("disc_9", 3), item("snout_banner_pattern", 3), item("spectral_arrow", 6, 12, 25),
} } })

local BASTION = 352
local TYPES = { "bridge", "stable", "housing", "treasure" }
local function bastion_at(rx, rz, seed)                      -- nil: no bastion in this region
    if hash(rx, 1, rz, seed + 100) > 0.7 then return end
    local x = rx * BASTION + 60 + floor(hash(rx, 2, rz, seed + 101) * (BASTION - 120))
    local z = rz * BASTION + 60 + floor(hash(rx, 3, rz, seed + 102) * (BASTION - 120))
    if biome_of(x, z, seed) == "basalt_deltas" then return end
    local fx, fz = mcl.locate_structure("fortress", x, z)
    if fx and abs(fx - x) < 90 and abs(fz - z) < 90 then return end        -- (it does not stand in a fortress)
    return x, z, TYPES[1 + floor(hash(rx, 4, rz, seed + 103) * 4)]
end

local Y = SEA + 3                                           -- the ground floor, clear of the lava
local function plan_bastion(rx, rz, seed)
    local cx, cz, kind = bastion_at(rx, rz, seed)
    if not cx then return false end
    local P = S.plan()
    local function wall(x, y, z)
        local p = hash(x, y, z, seed + 104)
        return p < 0.45 and "polished_blackstone_bricks" or p < 0.62 and "cracked_polished_blackstone_bricks"
            or p < 0.93 and "blackstone" or p < 0.955 and "gilded_blackstone" or "basalt"
    end
    local ragged = { chance = 0.93, salt = 105 }
    local function box(x1, y1, z1, x2, y2, z2, block, opt) P.box(cx + x1, y1, cz + z1, cx + x2, y2, cz + z2, block, opt) end
    local function shell(x1, z1, x2, z2, y1, y2)             -- four walls
        box(x1, y1, z1, x2, y2, z1, wall, ragged) box(x1, y1, z2, x2, y2, z2, wall, ragged)
        box(x1, y1, z1, x1, y2, z2, wall, ragged) box(x2, y1, z1, x2, y2, z2, wall, ragged)
    end
    local function chest(x, y, z, facing, what) P.chest(cx + x, y, cz + z, facing, what or "bastion") end
    local function mark(x, y, z, what) P.set(cx + x, y, cz + z, "mark_" .. what) end
    local function lantern(x, top, z, len)
        box(x, top - len + 1, z, x, top, z, "chain")
        box(x, top - len, z, x, top - len, z, "soul_lantern_hanging")
    end
    local function base(half)                                -- cleared, then footed down to the lava bed
        box(-half, Y + 1, -half, half, Y + 24, half, "air")
        box(-half, Y - 1, -half, half, Y, half, wall)
        for x = -half + 1, half - 1, 7 do
            for z = -half + 1, half - 1, 7 do box(x, 20, z, x + 1, Y - 2, z + 1, "blackstone") end
        end
    end
    if kind == "treasure" then
        base(16)
        shell(-16, -16, 16, 16, Y + 1, Y + 16)
        shell(-11, -11, 11, 11, Y + 1, Y + 8)
        box(-2, Y + 1, -16, 2, Y + 4, -11, "air")                           -- the way in
        box(-15, Y + 8, -15, 15, Y + 8, -12, wall, ragged) box(-15, Y + 8, 12, 15, Y + 8, 15, wall, ragged)
        box(-6, Y, -6, 6, Y, 6, "lava")
        box(-3, Y, -3, 3, Y + 1, 3, wall)                                   -- the island with the hoard
        box(-1, Y + 2, -1, 1, Y + 2, 1, "gold_block", { chance = 0.6, salt = 106 })
        P.set(cx, Y + 2, cz, "spawner", { meta = 21 })
        chest(-2, Y + 2, -2, 1, "treasure") chest(2, Y + 2, 2, 3, "treasure")
        box(-6, Y + 1, -1, -4, Y + 1, 1, wall) box(4, Y + 1, -1, 6, Y + 1, 1, wall)
        for _, c in ipairs({ { -14, -14 }, { 14, 14 }, { -14, 14 } }) do chest(c[1], Y + 1, c[2], 2) end
        for _, c in ipairs({ { -13, 0 }, { 13, 0 }, { 0, 13 }, { -8, -8 }, { 8, 8 } }) do mark(c[1], Y + 1, c[2], "brute") end
        lantern(-9, Y + 16, -9, 6) lantern(9, Y + 16, 9, 6)
    elseif kind == "stable" then
        base(15)
        shell(-15, -12, 15, 12, Y + 1, Y + 10)
        box(-2, Y + 1, -12, 2, Y + 4, -12, "air") box(-2, Y + 1, 12, 2, Y + 4, 12, "air")
        box(-15, Y + 6, -12, 15, Y + 6, -7, wall, ragged) box(-15, Y + 6, 7, 15, Y + 6, 12, wall, ragged)
        for _, x in ipairs({ -10, 0, 10 }) do
            for _, z in ipairs({ -7, 7 }) do
                box(x - 3, Y + 1, z - (z < 0 and 0 or 1), x + 3, Y + 1, z + (z < 0 and 1 or 0), "crimson_fence", { chance = 0.85, salt = 107 })
                box(x - 5, Y + 1, z, x - 5, Y + 5, z, "polished_basalt")
            end
            mark(x, Y + 1, -10, "hoglin") mark(x, Y + 1, 10, "hoglin")
        end
        chest(-13, Y + 1, -10, 1) chest(13, Y + 1, 10, 3) chest(13, Y + 7, -10, 3)
        mark(-6, Y + 1, 0, "piglin") mark(6, Y + 1, 0, "piglin") mark(0, Y + 7, -9, "piglin")
        lantern(0, Y + 10, 0, 3)
    elseif kind == "housing" then
        base(14)
        shell(-14, -14, 14, 14, Y + 1, Y + 18)
        box(-2, Y + 1, -14, 2, Y + 4, -14, "air")
        box(-4, Y + 1, 14, 4, Y + 12, 14, "air", { chance = 0.7, salt = 108 })       -- broken open
        for floor_y = Y + 6, Y + 12, 6 do
            box(-13, floor_y, -13, 13, floor_y, -5, wall, ragged) box(-13, floor_y, 5, 13, floor_y, 13, wall, ragged)
            box(-13, floor_y, -4, -6, floor_y, 4, wall, ragged)
            chest(-12, floor_y + 1, -12, 1) chest(12, floor_y + 1, 12, 3)
            mark(8, floor_y + 1, -9, "piglin") mark(-9, floor_y + 1, 9, "piglin")
            for k = 0, 5 do box(8 + k, floor_y - 5 + k, 2, 8 + k, floor_y - 5 + k, 4, wall) end
        end
        for _, c in ipairs({ { -5, -5 }, { 5, 5 }, { -5, 5 }, { 5, -5 } }) do box(c[1], Y + 1, c[2], c[1], Y + 12, c[2], "polished_basalt") end
        box(-1, Y + 1, -1, 1, Y + 1, 1, "gold_block", { chance = 0.3, salt = 109 })
        mark(0, Y + 1, 6, "piglin") mark(3, Y + 1, -3, "brute")
    else                                                      -- a bridge with its gatehouse
        box(-6, Y + 1, -28, 6, Y + 18, 28, "air")
        box(-4, Y - 1, -28, 4, Y, 28, wall, { chance = 0.96, salt = 110 })
        box(-4, Y + 1, -28, -4, Y + 1, 28, wall, ragged) box(4, Y + 1, -28, 4, Y + 1, 28, wall, ragged)
        for z = -24, 24, 12 do box(-3, 20, z, 3, Y - 2, z + 1, "blackstone") end
        shell(-6, -10, 6, 2, Y + 1, Y + 12)
        box(-2, Y + 1, -10, 2, Y + 5, -10, "air") box(-2, Y + 1, 2, 2, Y + 5, 2, "air")
        box(-5, Y + 7, -9, 5, Y + 7, 1, wall, ragged)
        box(-2, Y + 8, -10, 2, Y + 10, -10, "gilded_blackstone", { chance = 0.5, salt = 111 })
        chest(-5, Y + 8, -5, 1) chest(5, Y + 1, 0, 3)
        lantern(-3, Y + 6, -14 + 4, 2) lantern(3, Y + 6, -10, 2)
        mark(0, Y + 1, -14, "piglin") mark(-2, Y + 1, 8, "piglin") mark(3, Y + 8, -4, "piglin") mark(0, Y + 1, -4, "brute")
    end
    P.centre = { cx, Y + 1, cz }
    return P
end

-- marks: the bastion's own piglins and hoglins, there once somebody is near (and kept with the world)
for _, what in ipairs({ "piglin", "brute", "hoglin" }) do
    engine.register_block("mark_" .. what, 1, 1, 1, "mcl_cobble.png", nil,
        { description = "Mob Mark", hardness = 2, drops = "", in_creative = false })
    engine.register_abm({ label = "bastion " .. what, nodenames = { "mark_" .. what }, interval = 1, chance = 1,
        action = function(x, y, z)
            engine.set_block(x, y, z, "air")
            mcl.placing = true
            local mob = what == "hoglin" and "mcl:hoglin" or "mcl:piglin"
            local e = entities.spawn(mob, x + 0.5, y + 0.05, z + 0.5,
                { armed = true, baby = false, weapon = what == "brute" and "gold_sword" or nil })
            mcl.placing = nil
            if not e then return end
            if e.set_persistent then e:set_persistent(true) end
            if what ~= "hoglin" then
                e.data.baby = false
                for i, part in ipairs({ "helmet", "chestplate", "leggings", "boots" }) do       -- better armoured here
                    if not e.data.armor[i] and math.random() < (what == "brute" and 0.7 or 0.25) then
                        e.data.armor[i] = "gold_" .. part
                        e:set_worn(({ "head", "chest", "legs", "feet" })[i], mcl.armor.picture("gold_" .. part))
                    end
                end
            end
        end })
end
mcl.register_spawner(21, { show = "magma_cube", mobs = { { name = "mcl:magma_cube" } } })

local plans, plans_seed = {}, nil
local function bastion_plan(rx, rz, seed)
    if plans_seed ~= seed then plans, plans_seed = {}, seed end
    local k = rx .. "," .. rz
    local p = plans[k]
    if p == nil then p = plan_bastion(rx, rz, seed) plans[k] = p end
    return p or nil
end

-- ---------------------------------------------------------------------------
-- Ruined portals: a broken frame, some crying obsidian, and a chest beside it
-- ---------------------------------------------------------------------------
S.mark_chests("ruined_portal", { { rolls = { 4, 8 }, entries = {
    item("obsidian", 8, 1, 2), item("flint", 8, 1, 4), item("iron_nugget", 8, 9, 18), item("flint_and_steel", 6),
    item("fire_charge", 6), item("golden_apple", 2), item("gold_nugget", 8, 4, 24), item("gold_sword", 3),
    item("gold_axe", 3), item("gold_boots", 3), item("gold_chestplate", 3), item("gold_helmet", 3),
    item("glistering_melon", 3, 4, 12), item("golden_carrot", 3, 4, 12), item("gold_ingot", 3, 2, 8),
    item("clock", 2), item("light_weighted_pressure_plate", 2), item("golden_horse_armor", 1), item("gold_block", 1, 1, 2),
    item("enchanted_golden_apple", 1), item("bell", 1),
} } })
local function ruin(P, x, y, z, seed, nether, buried)
    local function p(a, b, c) return hash(x + a, y + b, z + c, seed + 120) end
    local wide, high = p(0, 1, 0) < 0.2 and 5 or 3, 4 + floor(p(0, 2, 0) * 3)
    if not buried then P.box(x - 2, y + 1, z - 3, x + wide + 2, y + high + 2, z + 3, "air") end
    P.box(x - 3, y, z - 3, x + wide + 3, y, z + 3, function(a, b, c)
        local v = hash(a, b, c, seed + 121)
        return v < 0.7 and "netherrack" or v < 0.78 and "magma_block" or v < 0.9 and (nether and "blackstone" or "stone_bricks")
            or (nether and "netherrack" or "cracked_stone_bricks")
    end)
    local function stone(a, b) if p(a, b, 7) < 0.78 then P.set(x + a, y + b, z, p(a, b, 8) < 0.18 and "crying_obsidian" or "obsidian") end end
    for a = 0, wide - 1 do stone(a, 1) stone(a, high + 1) end
    for b = 2, high do stone(-1, b) stone(wide, b) end
    if p(0, 3, 0) < 0.4 then P.set(x + wide - 1, y + high + 2, z, "gold_block") end
    for n = 1, 4 do                                                          -- what has fallen off it
        local a, c = floor(p(n, 4, 0) * (wide + 4)) - 2, p(n, 5, 0) < 0.5 and -2 or 2
        P.set(x + a, y + 1, z + c, n % 2 == 0 and "obsidian" or (nether and "chain" or "chiseled_stone_bricks"))
    end
    P.chest(x + wide + 1, y + 1, z + 1, 3, "ruined_portal")
    P.centre = { x, y + 1, z }
    return P
end

local RUIN = 256
local function nether_ruin_at(rx, rz, seed)
    if hash(rx, 1, rz, seed + 130) > 0.6 then return end
    return rx * RUIN + 30 + floor(hash(rx, 2, rz, seed + 131) * (RUIN - 60)),
           rz * RUIN + 30 + floor(hash(rx, 3, rz, seed + 132) * (RUIN - 60)),
           SEA + 2 + floor(hash(rx, 4, rz, seed + 133) * 45)
end
local ruins = {}
local function ruin_plan(rx, rz, seed)
    local k = seed .. ":" .. rx .. "," .. rz
    local p = ruins[k]
    if p == nil then
        local x, z, y = nether_ruin_at(rx, rz, seed)
        p = x and ruin(S.plan(), x, y, z, seed, true, false) or false
        ruins[k] = p
    end
    return p or nil
end

mcl.nether_decorate[#mcl.nether_decorate + 1] = function(chunk, cx, cz)
    local seed = seed_now()
    local ox, oz = cx * 16, cz * 16
    for rx = floor((ox - 40) / RUIN), floor((ox + 55) / RUIN) do
        for rz = floor((oz - 40) / RUIN), floor((oz + 55) / RUIN) do
            local P = ruin_plan(rx, rz, seed)
            if P then S.paint(chunk, cx, cz, P) end
        end
    end
    for rx = floor((ox - 40) / BASTION), floor((ox + 55) / BASTION) do
        for rz = floor((oz - 40) / BASTION), floor((oz + 55) / BASTION) do
            local P = bastion_plan(rx, rz, seed)
            if P then S.paint(chunk, cx, cz, P) end
        end
    end
end

-- in the Overworld: on the ground, under it, or on the sea bed
S.add({ key = "ruinedportal", size = 320, reach = 24, names = { "ruined_portal" }, make = function(rx, rz)
    local r = S.stream(rx, rz, 4716)
    if r() > 0.55 then return false end
    local x, z = rx * 320 + 30 + r(0, 260), rz * 320 + 30 + r(0, 260)
    local ground = terrain.height(x, z)
    local buried = r() < 0.2 and ground > 66
    local y = buried and ground - r(8, 14) or ground
    local P = S.plan()
    ruin(P, x, y, z, seed_now(), false, buried)
    if buried then P.box(x - 1, y + 1, z - 1, x + 4, y + 3, z + 1, "air", { chance = 0.5, salt = 122 }) end
    return P
end })

-- ---------------------------------------------------------------------------
-- /locate
-- ---------------------------------------------------------------------------
local function nearest(x, z, size, at, rings)
    local seed = seed_now()
    local best, bx, bz, by
    for ring = 0, rings or 6 do
        for rx = floor(x / size) - ring, floor(x / size) + ring do
            for rz = floor(z / size) - ring, floor(z / size) + ring do
                if max(abs(rx - floor(x / size)), abs(rz - floor(z / size))) == ring then
                    local px, pz, py = at(rx, rz, seed)
                    local d = px and (px - x) ^ 2 + (pz - z) ^ 2
                    if d and (not best or d < best) then best, bx, bz, by = d, px, pz, py end
                end
            end
        end
        if best and ring > 0 and best < (ring * size) ^ 2 then break end
    end
    return bx, bz, by
end
local locate = mcl.locate_structure
function mcl.locate_structure(what, x, z)
    if what == "bastion_remnant" then
        return nearest(x, z, BASTION, function(rx, rz, seed)
            local px, pz = bastion_at(rx, rz, seed)
            return px, pz, px and Y + 1
        end)
    elseif what == "ruined_portal" and dimensions.current() == NETHER then
        return nearest(x, z, RUIN, function(rx, rz, seed)
            local px, pz, py = nether_ruin_at(rx, rz, seed)
            return px, pz, py and py + 1
        end)
    elseif what == "nether_fossil" then
        local seed = seed_now()
        return nearest(x, z, 16, function(cx, cz)
            if hash(cx, 9, cz, seed + 86) < 0.09 and biome_of(cx * 16 + 8, cz * 16 + 8, seed) == "soul_sand_valley" then
                return cx * 16 + 8, cz * 16 + 8
            end
        end, 60)
    end
    return locate(what, x, z)
end

-- ---------------------------------------------------------------------------
-- Who else lives there
-- ---------------------------------------------------------------------------
local function only(...)
    local set = {}
    for _, b in ipairs({ ... }) do set[b] = true end
    return function(x, _, z) return set[mcl.nether_biome(x, z)] == true end
end
entities.register_spawn({ name = "mcl:enderman", max_light = 15, when = "any", chance = 0.1, group = { 1, 4 },
    max_nearby = 6, dimensions = { NETHER }, on = { "warped_nylium", "netherrack", "soul_sand", "soul_soil" },
    can_spawn = only("warped_forest", "soul_sand_valley", "nether_wastes") })
entities.register_spawn({ name = "mcl:skeleton", max_light = 15, when = "any", chance = 0.3, group = { 1, 4 },
    max_nearby = 6, dimensions = { NETHER }, on = { "soul_sand", "soul_soil" }, can_spawn = only("soul_sand_valley") })
entities.register_spawn({ name = "mcl:ghast", on = { "soul_soil", "basalt", "blackstone" }, max_light = 15, when = "any",
    chance = 0.04, group = { 1, 1 }, max_nearby = 1, dimensions = { NETHER }, can_spawn = only("soul_sand_valley", "basalt_deltas") })
entities.register_spawn({ name = "mcl:magma_cube", on = { "basalt", "blackstone" }, max_light = 15, when = "any",
    chance = 0.25, group = { 1, 3 }, max_nearby = 5, dimensions = { NETHER }, can_spawn = only("basalt_deltas") })

-- ---------------------------------------------------------------------------
-- The air of each biome: its fog, and what drifts in it
-- ---------------------------------------------------------------------------
local FOG = { nether_wastes = { 0.23, 0.05, 0.03 }, crimson_forest = { 0.2, 0.02, 0.02 }, warped_forest = { 0.07, 0.05, 0.11 },
              soul_sand_valley = { 0.09, 0.19, 0.2 }, basalt_deltas = { 0.3, 0.28, 0.3 } }
local DRIFT = {                                                -- texture tint, how many a second, how it moves
    crimson_forest = { { 0.9, 0.25, 0.2 }, 40, 0.0 }, warped_forest = { { 0.3, 0.8, 0.75 }, 16, 0.5 },
    soul_sand_valley = { { 0.55, 0.62, 0.65 }, 30, -0.25 }, basalt_deltas = { { 0.75, 0.75, 0.78 }, 110, -0.5 },
}
local veiled, carry, beat, biome = nil, 0, 0, nil
-- what it sounds like (our own, tools/make_sounds.py): a bed of noise for the biome, something heard now and
-- then, and in the dark a "mood" sound from somewhere off, as in Minecraft
local bed, bed_of, extra, gloom = nil, nil, 10, 0
local function heard(name, gain, far)
    if not (sound and sound.play and sound.exists(name)) then return end
    local x, y, z = engine.get_player_position()
    local a, r = math.random() * 2 * math.pi, far * (0.5 + math.random() * 0.5)
    sound.play(name, { pos = { x + math.cos(a) * r, y + math.random(-3, 4), z + math.sin(a) * r }, gain = gain,
                       group = "ambient", max_distance = 40, ref_distance = 6 })
end
local function hush()
    if bed and sound and sound.fade then sound.fade(bed, 0, 1.5) end
    bed, bed_of = nil, nil
end
local function air_sounds(dt, px, py, pz)
    if not (sound and sound.play) then return end
    if biome ~= bed_of then
        hush()
        local name = "mcl_made_nether_loop_" .. tostring(biome)
        if sound.exists(name) then
            bed = sound.play(name, { loop = true, gain = 0.01, group = "ambient" })
            if bed and sound.fade then sound.fade(bed, 0.55, 2) end
            bed_of = biome
        end
    end
    extra = extra - dt
    if extra <= 0 then
        extra = 6 + math.random() * 16
        heard("mcl_made_nether_add_" .. tostring(biome), 0.6, 10)
    end
    -- (as Minecraft does: it looks at places round about, not just where you stand, so the dark corners count)
    local sun, r, g, b = engine.get_light(floor(px) + math.random(-8, 8), floor(py) + math.random(-4, 6),
                                          floor(pz) + math.random(-8, 8))
    if math.max(sun or 0, r or 0, g or 0, b or 0) <= 7 then gloom = gloom + dt
    else gloom = math.max(0, gloom - dt * 0.5) end
    if gloom > 35 then
        gloom = -math.random() * 40
        heard("mcl_made_nether_mood_" .. tostring(biome), 0.9, 14)
    end
end
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if engine.is_server and engine.is_server() then return end
    dt = dt or 0
    local there = engine.is_in_game() and mcl.in_nether()
    if not there then
        if veiled then if fog and fog.clear_veil then fog.clear_veil() end veiled, biome = nil, nil end
        if bed then hush() end
        gloom = 0
        return
    end
    local px, py, pz = engine.get_player_position()
    beat = beat - dt
    if beat <= 0 or not biome then
        beat = 0.5
        biome = mcl.nether_biome(px, pz)
        if biome ~= veiled and fog and fog.set_veil then
            local c = FOG[biome]
            fog.set_veil(12, 80, c[1], c[2], c[3], 0.9)
            veiled = biome
        end
    end
    air_sounds(dt, px, py, pz)
    local d = DRIFT[biome]
    if not d or not (particles and particles.spawn) then return end
    carry = min(carry + dt * d[2], 12)
    while carry >= 1 do
        carry = carry - 1
        local x, y, z = px + (math.random() - 0.5) * 24, py + (math.random() - 0.3) * 12, pz + (math.random() - 0.5) * 24
        if engine.get_block_name(floor(x), floor(y), floor(z)) == "air" then
            local c = d[1]
            particles.spawn({ pos = { x, y, z },
                velocity = { (math.random() - 0.5) * 0.4, d[3] + (math.random() - 0.5) * 0.2, (math.random() - 0.5) * 0.4 },
                life = 2 + math.random() * 3, size = 0.04, size_end = 0.02, color = c, color_end = c, collide = false,
                glow = biome ~= "basalt_deltas" })
        end
    end
end

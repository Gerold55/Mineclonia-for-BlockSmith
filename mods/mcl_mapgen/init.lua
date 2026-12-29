-- Mineclonia mapgen (1.7 style): climates, biomes and their variants, mountains, plateaus, swamps, seas, rivers and ravines.
-- Everything is worked out from the seed and world position, so chunks join up
-- whatever order they're made in.

-- Raise this whenever the terrain changes: saved chunks nobody has built in are then made again.
terrain_version = 10

local SEA = 62
local BASE = 62              -- where the land is shaped from (a Customized world may move the sea, not the land)

-- ---- 1.8: the Customized world type. Its settings are saved with the world, as "c_sea=70;c_ores=high;..." ----
local KEYS = { "c_sea", "c_height", "c_biomes", "c_caves", "c_ravines", "c_dungeons", "c_ores", "c_stones",
               "c_lava", "c_villages", "c_mineshafts", "c_strongholds", "c_temples", "c_monuments", "c_biome", "c_type", "c_style", "c_buffet" }
local told_custom, tuned            -- (a guest is told what the host's world is)
local TUNE = { sea = 62, height = 1, biomes = 1, caves = true, ravines = true, dungeons = 1, ores = 1, stones = 1,
               lava = false, villages = true, mineshafts = true, strongholds = true, temples = true, monuments = true }
function world_custom_code()
    if told_custom then return told_custom end
    local get = engine.get_storage
    local kind = get and get("world:c_type")
    if kind ~= "customized" and kind ~= "buffet" then return "" end
    local out = {}
    for _, k in ipairs(KEYS) do out[#out + 1] = k .. "=" .. (get("world:" .. k) or "") end
    return table.concat(out, ";")
end
local function tune()
    if tuned then return end
    tuned = true
    local v = {}
    for k, val in world_custom_code():gmatch("(c_%a+)=([%w_]*)") do v[k] = val end
    local AMOUNT = { none = 0, few = 0.35, normal = 1, many = 2.5 }
    TUNE.sea = tonumber(v.c_sea) or 62
    TUNE.height = ({ flat = 0.3, low = 0.6, normal = 1, high = 1.8 })[v.c_height] or 1
    TUNE.biomes = ({ small = 0.5, normal = 1, large = 2, huge = 4 })[v.c_biomes] or 1
    for _, k in ipairs({ "caves", "ravines", "villages", "mineshafts", "strongholds", "temples", "monuments" }) do
        TUNE[k] = v["c_" .. k] ~= "off"
    end
    TUNE.lava = v.c_lava == "on"
    TUNE.only = v.c_biome ~= "all" and v.c_biome ~= "" and v.c_biome or nil      -- (1.13: one biome everywhere)
    TUNE.dungeons, TUNE.ores, TUNE.stones = AMOUNT[v.c_dungeons] or 1, AMOUNT[v.c_ores] or 1, AMOUNT[v.c_stones] or 1
    -- (1.13) Buffet: one biome, in one of three shapes of world
    TUNE.shape = nil
    if v.c_type == "buffet" then
        v.c_biome = nil
        TUNE.only = v.c_buffet ~= "" and v.c_buffet or "plains"
        TUNE.shape = (v.c_style == "caves" or v.c_style == "floating") and v.c_style or nil
        if TUNE.shape then
            for _, k in ipairs({ "caves", "ravines", "villages", "mineshafts", "strongholds", "temples", "monuments" }) do
                TUNE[k] = false
            end
            TUNE.dungeons = TUNE.shape == "floating" and 0 or TUNE.dungeons
            TUNE.sea = TUNE.shape == "caves" and 31 or 62
        end
    end
    SEA = TUNE.sea
    if world and world.set_cave_settings then
        world.set_cave_settings{ tunnels = TUNE.caves, caverns = TUNE.caves, noodles = TUNE.caves }
    end
end
function world_tuning() tune(); return TUNE end
local seed = 0

-- A repeatable "random" number from 0 to 1 for a point
local function hash(x, z, salt)
    local n = (x * 374761393 + z * 668265263 + (seed + salt) * 2246822519) % 4294967296
    n = ((n ~ (n >> 13)) * 1274126177) % 4294967296
    return (n ~ (n >> 16)) / 4294967296
end

-- Smooth noise, 0 to 1
local function noise(x, z, salt)
    local x0, z0 = math.floor(x), math.floor(z)
    local fx, fz = x - x0, z - z0
    fx, fz = fx * fx * (3 - 2 * fx), fz * fz * (3 - 2 * fz)
    local a, b = hash(x0, z0, salt), hash(x0 + 1, z0, salt)
    local c, d = hash(x0, z0 + 1, salt), hash(x0 + 1, z0 + 1, salt)
    local top, bottom = a + (b - a) * fx, c + (d - c) * fx
    return top + (bottom - top) * fz
end

local function clamp01(v) return v < 0 and 0 or v > 1 and 1 or v end
local function ramp(a, b, v)                              -- 0 below a, 1 above b, smooth between
    local t = clamp01((v - a) / (b - a))
    return t * t * (3 - 2 * t)
end
-- two sizes of noise: wide regions with ragged edges
local function wide(x, z, size, salt)
    return noise(x / size, z / size, salt) * 0.8 + noise(x / (size / 5), z / (size / 5), salt + 1) * 0.2
end

local function from_spawn(x, z) return math.sqrt((x - 8) ^ 2 + (z - 8) ^ 2) end

-- The "Large Biomes" world type (1.3): everything that decides which biome is where is four times as wide.
-- Mountains, hills and seas are biomes, so they grow too; rivers and the small bumps of the ground do not.
local told_large, grown                        -- (a guest is told what the host's world is)
local function grow()
    if not grown then
        local large = told_large
        if large == nil then large = engine.get_storage and engine.get_storage("world:large_biomes") == "true" end
        tune()
        grown = (large and 4 or 1) * TUNE.biomes
    end
    return grown
end
function world_is_large() return grow() / TUNE.biomes > 1 end

-- ---- 1.7: the biomes ----
-- Climate decides the biome, as in 1.7: snowy, cold, medium and warm lands, so that very different ones seldom
-- meet. Within a climate, "kind" picks the biome, and "rare" the unusual and mutated ones.
--   grass, leaves : their colours      name : what the debug screen and /locate call it
local BIOMES = {}
local function biome(id, name, grass, leaves, extra)
    local b = extra or {}
    b.id, b.name, b.grass, b.leaves = id, name, grass, leaves
    BIOMES[#BIOMES + 1] = b
    BIOMES[id] = b
end
local PLAINS, PLAINS_L = { 134, 190, 80 }, { 92, 166, 52 }
local FOREST, FOREST_L = { 108, 174, 66 }, { 76, 152, 48 }
local BIRCH, BIRCH_L = { 128, 184, 100 }, { 94, 162, 70 }
local TAIGA, TAIGA_L = { 122, 170, 126 }, { 90, 142, 100 }
local SNOW, SNOW_L = { 128, 176, 146 }, { 96, 148, 120 }
local DRY, DRY_L = { 186, 180, 90 }, { 160, 156, 62 }
local WET, WET_L = { 78, 196, 40 }, { 48, 176, 20 }
local HILL, HILL_L = { 126, 172, 128 }, { 92, 146, 100 }
local SWAMP, SWAMP_L = { 108, 130, 58 }, { 86, 112, 40 }
local MESA, MESA_L = { 144, 129, 77 }, { 158, 129, 77 }
local ROOF, ROOF_L = { 90, 150, 56 }, { 66, 124, 40 }
local SEAC, SEAC_L = { 128, 182, 100 }, { 80, 160, 55 }

biome("plains", "Plains", PLAINS, PLAINS_L)
biome("sunflower_plains", "Sunflower Plains", PLAINS, PLAINS_L)
biome("forest", "Forest", FOREST, FOREST_L)
biome("forest_hills", "Forest Hills", FOREST, FOREST_L)
biome("flower_forest", "Flower Forest", FOREST, FOREST_L)
biome("birch_forest", "Birch Forest", BIRCH, BIRCH_L)
biome("birch_forest_hills", "Birch Forest Hills", BIRCH, BIRCH_L)
biome("birch_forest_m", "Birch Forest M", BIRCH, BIRCH_L)
biome("birch_forest_hills_m", "Birch Forest Hills M", BIRCH, BIRCH_L)
biome("roofed_forest", "Roofed Forest", ROOF, ROOF_L)
biome("roofed_forest_m", "Roofed Forest M", ROOF, ROOF_L)
biome("taiga", "Taiga", TAIGA, TAIGA_L)
biome("taiga_hills", "Taiga Hills", TAIGA, TAIGA_L)
biome("taiga_m", "Taiga M", TAIGA, TAIGA_L)
biome("mega_taiga", "Mega Taiga", TAIGA, TAIGA_L)
biome("mega_taiga_hills", "Mega Taiga Hills", TAIGA, TAIGA_L)
biome("mega_spruce_taiga", "Mega Spruce Taiga", TAIGA, TAIGA_L)
biome("redwood_taiga_hills_m", "Redwood Taiga Hills M", TAIGA, TAIGA_L)
biome("cold_taiga", "Cold Taiga", SNOW, SNOW_L, { snowy = true })
biome("cold_taiga_hills", "Cold Taiga Hills", SNOW, SNOW_L, { snowy = true })
biome("cold_taiga_m", "Cold Taiga M", SNOW, SNOW_L, { snowy = true })
biome("snowy_plains", "Ice Plains", SNOW, SNOW_L, { snowy = true })
biome("ice_mountains", "Ice Mountains", SNOW, SNOW_L, { snowy = true })
biome("ice_spikes", "Ice Plains Spikes", SNOW, SNOW_L, { snowy = true })
biome("mountains", "Extreme Hills", HILL, HILL_L)
biome("mountains_plus", "Extreme Hills+", HILL, HILL_L)
biome("mountains_m", "Extreme Hills M", HILL, HILL_L)
biome("mountains_plus_m", "Extreme Hills+ M", HILL, HILL_L)
biome("desert", "Desert", DRY, DRY_L, { dry = true })
biome("desert_hills", "Desert Hills", DRY, DRY_L, { dry = true })
biome("desert_m", "Desert M", DRY, DRY_L, { dry = true })
biome("savanna", "Savanna", DRY, DRY_L, { dry = true })
biome("savanna_plateau", "Savanna Plateau", DRY, DRY_L, { dry = true })
biome("savanna_m", "Savanna M", DRY, DRY_L, { dry = true })
biome("savanna_plateau_m", "Savanna Plateau M", DRY, DRY_L, { dry = true })
biome("mesa", "Mesa", MESA, MESA_L, { dry = true })
biome("mesa_plateau", "Mesa Plateau", MESA, MESA_L, { dry = true })
biome("mesa_plateau_f", "Mesa Plateau F", MESA, MESA_L, { dry = true })
biome("mesa_bryce", "Mesa (Bryce)", MESA, MESA_L, { dry = true })
biome("mesa_plateau_m", "Mesa Plateau M", MESA, MESA_L, { dry = true })
biome("mesa_plateau_f_m", "Mesa Plateau F M", MESA, MESA_L, { dry = true })
biome("jungle", "Jungle", WET, WET_L)
biome("jungle_hills", "Jungle Hills", WET, WET_L)
-- (1.14; the ids begin "jungle" so that everything a jungle does, they do too)
biome("jungle_bamboo", "Bamboo Jungle", WET, WET_L)
biome("jungle_bamboo_hills", "Bamboo Jungle Hills", WET, WET_L)
biome("jungle_edge", "Jungle Edge", WET, WET_L)
biome("jungle_m", "Jungle M", WET, WET_L)
biome("jungle_edge_m", "Jungle Edge M", WET, WET_L)
biome("swamp", "Swampland", SWAMP, SWAMP_L)
biome("swamp_m", "Swampland M", SWAMP, SWAMP_L)
biome("river", "River", SEAC, SEAC_L)
biome("frozen_river", "Frozen River", SNOW, SNOW_L, { snowy = true })
biome("ocean", "Ocean", SEAC, SEAC_L)
biome("deep_ocean", "Deep Ocean", SEAC, SEAC_L)
-- (1.13) warm seas have coral, frozen ones icebergs
biome("warm_ocean", "Warm Ocean", SEAC, SEAC_L)
biome("lukewarm_ocean", "Lukewarm Ocean", SEAC, SEAC_L)
biome("deep_lukewarm_ocean", "Deep Lukewarm Ocean", SEAC, SEAC_L)
biome("cold_ocean", "Cold Ocean", SEAC, SEAC_L)
biome("deep_cold_ocean", "Deep Cold Ocean", SEAC, SEAC_L)
biome("frozen_ocean", "Frozen Ocean", SNOW, SNOW_L, { snowy = true })
biome("deep_frozen_ocean", "Deep Frozen Ocean", SNOW, SNOW_L, { snowy = true })
biome("beach", "Beach", { 140, 186, 96 }, { 92, 160, 62 })
biome("cold_beach", "Cold Beach", SNOW, SNOW_L, { snowy = true })
biome("stone_beach", "Stone Beach", HILL, HILL_L)
biome("mushroom_island", "Mushroom Island", { 124, 170, 108 }, { 80, 150, 80 })
biome("mushroom_shore", "Mushroom Island Shore", { 124, 170, 108 }, { 80, 150, 80 })

mapgen_biomes = {}
for _, b in ipairs(BIOMES) do mapgen_biomes[#mapgen_biomes + 1] = b.id end
-- the names Minecraft gave them in 1.13 (the ids, which saves and /locatebiome use, are unchanged)
for id, name in pairs({
    mountains = "Mountains", mountains_plus = "Wooded Mountains", mountains_m = "Gravelly Mountains",
    mountains_plus_m = "Modified Gravelly Mountains", snowy_plains = "Snowy Tundra", ice_mountains = "Snowy Mountains",
    ice_spikes = "Ice Spikes", cold_taiga = "Snowy Taiga", cold_taiga_hills = "Snowy Taiga Hills",
    cold_taiga_m = "Snowy Taiga Mountains", cold_beach = "Snowy Beach", stone_beach = "Stone Shore",
    roofed_forest = "Dark Forest", roofed_forest_m = "Dark Forest Hills", mega_taiga = "Giant Tree Taiga",
    mega_taiga_hills = "Giant Tree Taiga Hills", mega_spruce_taiga = "Giant Spruce Taiga",
    redwood_taiga_hills_m = "Giant Spruce Taiga Hills", mesa = "Badlands", mesa_plateau = "Badlands Plateau",
    mesa_plateau_f = "Wooded Badlands Plateau", mesa_bryce = "Eroded Badlands",
    mesa_plateau_m = "Modified Badlands Plateau", mesa_plateau_f_m = "Modified Wooded Badlands Plateau",
    savanna_m = "Shattered Savanna", savanna_plateau_m = "Shattered Savanna Plateau", swamp = "Swamp",
    swamp_m = "Swamp Hills", jungle_m = "Modified Jungle", jungle_edge_m = "Modified Jungle Edge",
    taiga_m = "Taiga Mountains", desert_m = "Desert Lakes", birch_forest_m = "Tall Birch Forest",
    birch_forest_hills_m = "Tall Birch Hills", forest_hills = "Wooded Hills", mushroom_island = "Mushroom Fields",
    mushroom_shore = "Mushroom Field Shore" }) do
    BIOMES[id].name = name
end
mapgen_biome_names = {}
for _, b in ipairs(BIOMES) do mapgen_biome_names[b.id] = b.name end

-- ---- the world types of 1.7 ----
local told_wide, amplified
local function is_amplified()
    if amplified == nil then
        local on = told_wide
        if on == nil then on = engine.get_storage and engine.get_storage("world:amplified") == "true" end
        amplified = on and true or false
    end
    return amplified
end
function world_is_amplified() return is_amplified() end

-- What the land is like at a column: its height and the things its biome is picked from
local function base_shape(x, z)
    local near = clamp01((200 - from_spawn(x, z)) / 100)      -- 1 around the start: mild, dry land
    local g = grow()
    local temp = wide(x, z, 460 * g, 60) * (1 - near) + 0.5 * near
    local wet  = wide(x, z, 400 * g, 62) * (1 - near) + 0.5 * near
    local kind = wide(x, z, 150 * g, 13)
    local rare = wide(x, z, 260 * g, 55) * (1 - near) + 0.5 * near
    local snowy_land = temp < 0.33
    local dry = temp > 0.555 and wet < 0.50
    -- jungle is where it is hot and wet together, and much rarer than it was
    local patch = noise(x / (400 * g), z / (400 * g), 62)
    local lush = temp > 0.57 and wet > 0.58 and patch > 0.63
    local edge = not lush and temp > 0.545 and wet > 0.555 and patch > 0.60

    -- oceans are smaller than they were, and their middles much deeper
    local land  = noise(x / (300 * g), z / (300 * g), 1) * 0.75 + noise(x / 120, z / 120, 4) * 0.25 - 0.37
    local rough = noise(x / 210, z / 210, 5)
    local h = BASE + 3 + land * 34 + (noise(x / 64, z / 64, 2) - 0.5) * (6 + 14 * rough)
              + (noise(x / 18, z / 18, 3) - 0.5) * 4
    local deep = ramp(0.13, 0.24, -land) * (1 - near)
    h = h - deep * 12
    local inland = ramp(BASE - 1, BASE + 5, h) * (1 - near)

    -- how much this is mesa, and savanna: both fade in, so the ground has no seams
    local dryness = ramp(0.54, 0.58, temp) * (1 - ramp(0.47, 0.51, wet))
    local mesa = dryness * ramp(0.62, 0.66, rare)
    local savanna = dryness * ramp(0.41, 0.45, wet) * (1 - mesa)

    local mount = ramp(0.62, 0.78, wide(x, z, 330 * g, 74)) * inland * (1 - math.max(mesa, savanna))
    if mount > 0 then                                          -- ridges and peaks, up to Y=150, with flat valleys between
        local ridge = 1 - math.abs(noise(x / 70, z / 70, 75) * 2 - 1)
        local flats = ramp(0.30, 0.55, noise(x / 160, z / 160, 77))
        h = h + mount * flats * (6 + ridge * ridge * ridge * 66 + (noise(x / 24, z / 24, 76) - 0.5) * 14)
    end

    -- plateaus: raised flat-topped land in mesa and savanna
    local plateau = math.max(mesa, savanna) * inland * ramp(0.585, 0.615, noise(x / (110 * g), z / (110 * g), 86))
    if plateau > 0 then
        local level = BASE + 26 + math.floor(noise(x / 260, z / 260, 87) * 6)
        h = h + (math.max(h, level) - h) * plateau
    end
    if mesa > 0 or savanna > 0 then             -- and they are very flat otherwise
        local flat = BASE + 4 + (noise(x / 40, z / 40, 88) - 0.5) * 4
        h = h + (flat - h) * math.max(mesa, savanna) * inland * (1 - plateau) * 0.75
    end
    -- savanna M: now and then mountains that stand above the clouds
    local wild = savanna * ramp(0.34, 0.27, rare) * inland
    if wild > 0 then
        local ridge = 1 - math.abs(noise(x / 90, z / 90, 89) * 2 - 1)          -- broad crags, not needles
        h = h + wild * ridge * ridge * (40 + noise(x / 130, z / 130, 91) * 55)
    end

    local swamp = 0
    if temp >= 0.40 and not dry and not lush and from_spawn(x, z) > 110 then
        swamp = ramp(0.62, 0.70, wet) * (1 - ramp(0.0, 0.25, mount)) * ramp(BASE - 4, BASE, h) * (1 - ramp(BASE + 9, BASE + 15, h))
        if swamp > 0 then                                      -- flat and waterlogged: shallow pools
            local flat = BASE + 0.6 + (noise(x / 13, z / 13, 80) - 0.5) * 5 + (noise(x / 5, z / 5, 81) - 0.5) * 1.2
            h = h + (flat - h) * swamp
        end
    end

    -- hill variants: stretches of most biomes rise into hills (plains, mesa, savanna and roofed forest stay level)
    local level = math.max(mesa, savanna,
        ramp(0.40, 0.44, temp) * (1 - ramp(0.56, 0.60, kind)) * (1 - ramp(0.40, 0.45, kind)))
    local hills = 0
    if swamp == 0 and inland > 0 and mount < 0.2 then
        hills = ramp(0.55, 0.67, wide(x, z, 190 * g, 84)) * inland * (1 - ramp(0.0, 0.2, mount)) * (1 - level)
        h = h + hills * (13 + noise(x / 28, z / 28, 85) * 12)
    end

    if is_amplified() and swamp == 0 and h > BASE then         -- AMPLIFIED: the land uses the whole height of the world
        local up = ramp(0, 6, h - BASE)
        local big = ramp(0.42, 0.78, noise(x / 130, z / 130, 130)) * inland
        h = BASE + (h - BASE) * (1 + 1.2 * up)
            + up * big * (30 + noise(x / 38, z / 38, 131) * 70 + (noise(x / 11, z / 11, 132) - 0.5) * 16)
        h = math.min(h, 236)
    end

    -- rivers wind along the middle line of a noise field, cutting down to below the sea
    local wx = x + (noise(x / 90, z / 90, 92) - 0.5) * 60
    local wz = z + (noise(x / 90, z / 90, 93) - 0.5) * 60
    local away = math.abs(noise(wx / 330, wz / 330, 90) - 0.5)
    local banks = 0.027 + 0.055 * mount + 0.03 * mesa
    local river = 1 - ramp(0.009, banks, away)
    local bed = BASE - 4
    if river > 0 and h > bed then h = h + (bed - h) * river end

    if TUNE.height ~= 1 then h = BASE + 3 + (h - BASE - 3) * TUNE.height end        -- (1.8: Customized)
    -- nobody starts under water
    if h < SEA + 3 then h = h + (SEA + 3 - h) * clamp01((90 - from_spawn(x, z)) / 45) end
    return { h = math.floor(h), temp = temp, wet = wet, kind = kind, rare = rare, snowy = snowy_land, dry = dry,
             lush = lush, edge = edge, swamp = swamp, mount = mount, river = river, hills = hills,
             mesa = mesa, savanna = savanna, plateau = plateau, wild = wild }
end

-- ---- mushroom islands (1.0): rare, small, and out at sea with water all round ----
local ISLE_CELL, ISLE_CHANCE, MOAT = 448, 0.6, 22
local isles = {}                 -- cell -> { x, z, radius }, or false

local function isle_in(cx, cz)
    local key = cx .. "," .. cz
    local i = isles[key]
    if i ~= nil then return i or nil end
    i = false
    if hash(cx, cz, 95) < ISLE_CHANCE then
        for try = 0, 11 do                         -- a few places in the cell: it needs open sea
            local radius = 26 + math.floor(hash(cx + try * 31, cz, 96) * 22)
            local edge = radius + MOAT + 8
            local x = cx * ISLE_CELL + edge + math.floor(hash(cx, cz + try * 17, 97) * (ISLE_CELL - 2 * edge))
            local z = cz * ISLE_CELL + edge + math.floor(hash(cx + try * 13, cz + 7, 98) * (ISLE_CELL - 2 * edge))
            if from_spawn(x, z) > 300 and base_shape(x, z).h < SEA - 2 then
                local sea = 0
                for k = 0, 7 do
                    local a = k * math.pi / 4
                    if base_shape(math.floor(x + math.cos(a) * edge), math.floor(z + math.sin(a) * edge)).h < SEA then sea = sea + 1 end
                end
                if sea >= 6 then i = { x, z, radius } break end
            end
        end
    end
    isles[key] = i
    return i or nil
end

local function shape_at(x, z)
    local s = base_shape(x, z)
    local isle = isle_in(x // ISLE_CELL, z // ISLE_CELL)
    if isle then
        local dx, dz = x - isle[1], z - isle[2]
        local d = math.sqrt(dx * dx + dz * dz)
        if d < isle[3] * 1.3 + MOAT then
            local coast = isle[3] * (0.75 + 0.5 * noise(x / 22, z / 22, 99))       -- a ragged shore
            if d < coast then
                local up = SEA + 1 + ramp(0, 0.6, 1 - d / coast) * (2 + noise(x / 19, z / 19, 96) * 5)
                s.h, s.isle = math.floor(up), true
                s.snowy, s.dry, s.swamp, s.mount, s.river = false, false, 0, 0, 0
            elseif d < coast + MOAT then            -- the channel round it: always water
                local deep = SEA - 1 - ramp(0, 8, d - coast) * 6
                if d > coast + MOAT - 6 then deep = deep + (math.min(s.h, SEA - 2) - deep) * ramp(MOAT - 6, MOAT, d - coast) end
                s.h = math.min(s.h, math.floor(deep))
            end
        end
    end
    return s
end

local function biome_from(x, z, s)
    local h, rare, kind = s.h, s.rare, s.kind
    if s.isle and h >= SEA then return h <= SEA + 1 and "mushroom_shore" or "mushroom_island" end
    if h < SEA and s.river > 0.6 then return s.snowy and "frozen_river" or "river" end
    if s.swamp > 0.5 then return rare < 0.31 and "swamp_m" or "swamp" end
    if h < SEA - 2 then
        local deep = h < SEA - 14
        local t = s.temp
        local of = s.snowy and "frozen_" or t < 0.43 and "cold_" or t > 0.60 and "warm_" or t > 0.53 and "lukewarm_" or ""
        if deep and of == "warm_" then of = "lukewarm_" end
        return (deep and "deep_" or "") .. of .. "ocean"
    end
    if s.mount > 0.35 then
        local plus = kind > 0.53
        if rare > 0.63 then return plus and "mountains_plus_m" or "mountains_m" end
        return plus and "mountains_plus" or "mountains"
    end
    local high = s.hills > 0.45
    if h <= SEA + 1 then
        if s.snowy then return "cold_beach" end
        if s.mount > 0.06 then return "stone_beach" end
        if s.mesa < 0.5 then return "beach" end
    end
    if s.snowy then
        if kind > 0.52 then
            if rare < 0.31 then return "cold_taiga_m" end
            return high and "cold_taiga_hills" or "cold_taiga"
        end
        if rare > 0.62 then return "ice_spikes" end
        return high and "ice_mountains" or "snowy_plains"
    end
    if s.temp < 0.415 then                                              -- cold
        if rare > 0.62 then
            if rare > 0.70 then return high and "redwood_taiga_hills_m" or "mega_spruce_taiga" end
            return high and "mega_taiga_hills" or "mega_taiga"
        end
        if kind > 0.46 then
            if rare < 0.30 then return "taiga_m" end
            return high and "taiga_hills" or "taiga"
        end
        return "plains"
    end
    if s.mesa > 0.5 then
        if s.plateau > 0.6 then
            if kind > 0.56 then return rare > 0.72 and "mesa_plateau_f_m" or "mesa_plateau_f" end
            return rare > 0.72 and "mesa_plateau_m" or "mesa_plateau"
        end
        return rare > 0.71 and "mesa_bryce" or "mesa"
    end
    if s.savanna > 0.5 then
        if s.wild > 0.45 then return s.plateau > 0.6 and "savanna_plateau_m" or "savanna_m" end
        return s.plateau > 0.6 and "savanna_plateau" or "savanna"
    end
    -- (between 0.43 and 0.50 wet, hot land is savanna or ordinary land: no thread of desert where the two meet)
    if s.dry and s.wet < 0.43 then
        if rare < 0.31 then return "desert_m" end
        return high and "desert_hills" or "desert"
    end
    if s.lush then
        if rare < 0.31 then return "jungle_m" end
        if rare > 0.57 then return high and "jungle_bamboo_hills" or "jungle_bamboo" end      -- (1.14)
        return high and "jungle_hills" or "jungle"
    end
    if s.edge then return rare < 0.31 and "jungle_edge_m" or "jungle_edge" end
    if kind > 0.665 then return rare < 0.31 and "roofed_forest_m" or "roofed_forest" end
    if kind > 0.585 then
        if rare < 0.31 then return high and "birch_forest_hills_m" or "birch_forest_m" end
        return high and "birch_forest_hills" or "birch_forest"
    end
    if kind > 0.43 then
        if rare > 0.63 then return "flower_forest" end
        return high and "forest_hills" or "forest"
    end
    return rare > 0.63 and "sunflower_plains" or "plains"
end

-- ---- the world type (1.1): "superflat" lays the layers chosen on Create World, everywhere ----
local told_flat, flat_code, flat_made          -- (a guest is told what the host's world is)
function set_world_flat(code) told_flat = code ~= "" and code or nil end
function world_flat_code()
    if told_flat then return told_flat end
    local get = engine.get_storage
    if get and get("world:mapgen_style") == "superflat" then
        return (get("world:mapgen_layers") or "") .. ";" .. (get("world:mapgen_flat_biome") or "")
    end
    return ""
end
local function flat()
    local code = world_flat_code()
    if code == "" then return nil end
    if code ~= flat_code then
        local layers = {}                       -- bottom first
        local text, biome = code:match("^(.-);(.*)$")
        for block, depth in (text or ""):gmatch("([^,;]+):(%d+)") do       -- (written top first)
            for _ = 1, math.min(tonumber(depth), 200) do table.insert(layers, 1, block) end
        end
        if #layers == 0 then layers = { "bedrock", "dirt", "dirt", "grass" } end
        biome = BIOMES[biome] and biome or "plains"
        flat_code = code
        flat_made = { layers = layers, column = { h = #layers - 1, biome = biome,
            cold = BIOMES[biome].snowy and true or false, dry = BIOMES[biome].dry and true or false } }
    end
    return flat_made
end
function world_is_flat() return world_flat_code() ~= "" end

-- (1.13) Buffet "Caves": rock from floor to roof, hollowed into great caverns. The hollowness is worked
-- out every 4 blocks and smoothed between (one corner is shared by many blocks).
local CAVE_TOP = 127
local noise3                                   -- (written further down)
local corners, corners_n = {}, 0
local function corner(i, j, k)
    local key = i * 4194304 + k * 64 + j
    local v = corners[key]
    if not v then
        v = noise3(i * 4, j * 9, k * 4, 36, 310) * 0.72 + noise3(i * 4, j * 6, k * 4, 17, 320) * 0.28
        if corners_n > 200000 then corners, corners_n = {}, 0 end
        corners[key], corners_n = v, corners_n + 1
    end
    return v
end
local function cave_solid(x, y, z)
    if y <= 4 or y >= CAVE_TOP - 4 then return true end
    local i, j, k = x // 4, y // 4, z // 4
    local fx, fy, fz = (x % 4) / 4, (y % 4) / 4, (z % 4) / 4
    local function along(jj, kk) local a = corner(i, jj, kk); return a + (corner(i + 1, jj, kk) - a) * fx end
    local low = along(j, k) + (along(j, k + 1) - along(j, k)) * fz
    local high = along(j + 1, k) + (along(j + 1, k + 1) - along(j + 1, k)) * fz
    local hollow = low + (high - low) * fy
    local edge = math.max(0, 1 - (y - 4) / 14, 1 - (CAVE_TOP - 4 - y) / 20)      -- solid again near floor and roof
    return hollow - edge * 0.35 < 0.52
end
-- the floor people call "the ground": the lowest one with room above the water
local function cave_floor(x, z)
    for y = SEA, CAVE_TOP - 6 do
        if cave_solid(x, y, z) and not cave_solid(x, y + 1, z) then return y end
    end
    return 1
end

-- (1.13) Buffet "Floating Islands": the top and the underside of the island over a column, if there is one
local function island_at(x, z)
    local d = noise(x / 62, z / 62, 300) * 0.8 + noise(x / 21, z / 21, 301) * 0.2
    d = math.max(d, 0.78 - from_spawn(x, z) / 160)                -- there's always one to start on
    if d <= 0.56 then return nil end
    local top = math.floor(74 + (noise(x / 170, z / 170, 302) - 0.5) * 34 * clamp01((from_spawn(x, z) - 30) / 60)
                           + (noise(x / 27, z / 27, 303) - 0.5) * 8 * clamp01((d - 0.56) * 6))
    local thick = (d - 0.56) * 110 * (0.7 + noise(x / 9, z / 9, 304) * 0.6)
    return top, math.max(2, top - math.floor(thick))
end

-- the biome and height of a column (remembered: the colours, the trees and the weather all ask)
local known, known_n = {}, 0
local function column(x, z)
    local f = flat()
    if f then return f.column end
    tune()
    local key = x * 2097152 + z
    local c = known[key]
    if not c then
        local s = shape_at(x, z)
        local biome = TUNE.only and BIOMES[TUNE.only] and TUNE.only or biome_from(x, z, s)
        local info = BIOMES[biome]
        -- it grows colder with height: snow on high taiga and mountains
        local line = biome:find("^mountains") and 96 or biome:find("taiga") and 126 or 152
        local cold = info.snowy or (not info.dry and s.h >= line + math.floor(noise(x / 9, z / 9, 153) * 4)) or false
        local h, under = s.h, nil
        if TUNE.shape == "floating" then
            h, under = island_at(x, z)
            h, under = h or 0, under or 1
        elseif TUNE.shape == "caves" then h = cave_floor(x, z) end
        if TUNE.shape then cold = info.snowy or false end
        c = { h = h, low = under, cold = cold, dry = info.dry or false, biome = biome }
        if known_n > 60000 then known, known_n = {}, 0 end
        known[key], known_n = c, known_n + 1
    end
    return c
end

local function forget()
    known, known_n = {}, 0
    corners, corners_n = {}, 0
    isles = {}
    grown, amplified, tuned = nil, nil, nil
    SEA = 62
    mapgen_forget_ravines()
end
function set_world_custom(code) told_custom = code; forget() end
-- (1.13) a cave world's first spawn lands on its bedrock roof: go down to a cavern
local roof_wait = 0
local before_roof = on_update
function on_update(dt, ...)
    roof_wait = roof_wait - dt
    if roof_wait <= 0 and mcl and mcl.playing and mcl.playing() then
        roof_wait = 0.5
        tune()
        local py = TUNE.shape == "caves" and engine.get_player_position
            and (not mcl.in_nether or not mcl.in_nether()) and (not engine.get_dimension or (engine.get_dimension() or "overworld") == "overworld")
            and select(2, engine.get_player_position())
        if py and py >= CAVE_TOP then
            for r = 0, 40 do                                -- the nearest column with a dry floor
                for a = 0, 7 do
                    local x, z = math.floor(8 + math.cos(a * math.pi / 4) * r * 3), math.floor(8 + math.sin(a * math.pi / 4) * r * 3)
                    local y = cave_floor(x, z)
                    if y > SEA and not cave_solid(x, y + 2, z) then engine.set_player_position(x + 0.5, y + 1.1, z + 0.5) return before_roof and before_roof(dt, ...) end
                end
            end
        end
    end
    if before_roof then return before_roof(dt, ...) end
end
function set_world_large(on) told_large = on and true or false; forget() end
function set_world_amplified(on) told_wide = on and true or false; forget() end

function set_world_seed(s)
    seed = math.floor(tonumber(s) or 0) % 2147483647
    told_flat, told_large, told_wide, told_custom = nil, nil, nil, nil
    forget()
end
function mapgen_seed() return seed end          -- (the host tells players who join: mcl_core)

local function height_at(x, z) return column(x, z).h end
get_surface_height = height_at
function biome_at(x, z) return column(x, z).biome end
function is_snowy(x, z) return column(x, z).cold end          -- snow falls here, not rain
function is_dry(x, z) return column(x, z).dry end             -- nothing falls here
local snowy = is_snowy

-- grass and leaves take the colour of their biome (the engine blends between them)
function get_grass_color(x, z) return table.unpack(BIOMES[biome_at(x, z)].grass) end
function get_foliage_color(x, z) return table.unpack(BIOMES[biome_at(x, z)].leaves) end
-- (1.13) each kind of sea has its own water: the colour Minecraft gives it, as a tint for the grey water picture
local WATER = { warm = { 67, 213, 238 }, lukewarm = { 69, 173, 242 }, cold = { 61, 87, 214 }, frozen = { 57, 56, 201 },
                swamp = { 97, 123, 100 } }
function get_water_tint(x, z)
    local b = biome_at(x, z)
    local c = b:find("^swamp") and WATER.swamp or b:find("warm") and (b:find("lukewarm") and WATER.lukewarm or WATER.warm)
        or b:find("frozen") and WATER.frozen or b:find("cold_ocean") and WATER.cold
    if not c then return 15 / 255, 68 / 255, 173 / 255 end
    return 15 / 255 * c[1] / 63, 68 / 255 * c[2] / 118, math.min(1, 173 / 255 * c[3] / 228)
end

-- ---- ravines: long, deep, narrow cracks ----
-- Some chunks start one; its path is worked out from the seed, and every chunk it crosses cuts its own part.
local paths = {}
function mapgen_forget_ravines() paths = {} end
local function ravine_path(cx, cz)
    local key = cx * 2097152 + cz
    local p = paths[key]
    if p ~= nil then return p end
    p = false
    if hash(cx, cz, 100) < 1 / 90 then
        local x, z = cx * 16 + hash(cx, cz, 101) * 16, cz * 16 + hash(cx, cz, 102) * 16
        local angle = hash(cx, cz, 103) * math.pi * 2
        local length = 50 + math.floor(hash(cx, cz, 104) * 50)
        local open = hash(cx, cz, 105) < 0.55                  -- the others are roofed over
        local floor_y = 8 + math.floor(hash(cx, cz, 106) * 14)
        local wide_by = 1.6 + hash(cx, cz, 107) * 2.2
        p = {}
        for i = 0, length do
            local t = i / length
            local swell = math.sin(math.pi * t)
            angle = angle + (hash(cx * 331 + i, cz, 108) - 0.5) * 0.35
            x, z = x + math.cos(angle), z + math.sin(angle)
            if spawn_clear(x, z) then
                p[#p + 1] = { x = x, z = z, r = 0.8 + swell * wide_by,
                    low = floor_y + math.floor((1 - swell) * 14),
                    high = open and 200 or (36 + math.floor(swell * 12)) }
            end
        end
    end
    paths[key] = p
    return p
end
function spawn_clear(x, z) return from_spawn(x, z) > 70 end

local REACH = 7                                             -- chunks a ravine can run from where it starts
-- the cuts through a chunk's columns: cuts[x + z * 16] = { low, high, radius, how far in } (0..15)
local function cuts_in(cx, cz)
    local cuts = {}
    tune()
    if not TUNE.ravines then return cuts end
    local ox, oz = cx * 16, cz * 16
    for sx = cx - REACH, cx + REACH do
        for sz = cz - REACH, cz + REACH do
            for _, q in ipairs(ravine_path(sx, sz) or {}) do
                if q.x + q.r >= ox and q.x - q.r <= ox + 16 and q.z + q.r >= oz and q.z - q.r <= oz + 16 then
                    for x = math.max(0, math.floor(q.x - q.r) - ox), math.min(15, math.floor(q.x + q.r) - ox) do
                        for z = math.max(0, math.floor(q.z - q.r) - oz), math.min(15, math.floor(q.z + q.r) - oz) do
                            local d = math.sqrt((ox + x + 0.5 - q.x) ^ 2 + (oz + z + 0.5 - q.z) ^ 2) / q.r
                            local old = cuts[x + z * 16]
                            if d < 1 and (not old or d < old.d) then
                                cuts[x + z * 16] = { low = q.low, high = q.high, d = d }
                            end
                        end
                    end
                end
            end
        end
    end
    return cuts
end

-- is the ground at this column cut open? (Not beside water: it would stand there as a wall.)
local function dry_around(x, z)
    for dx = -3, 3, 3 do for dz = -3, 3, 3 do
        if height_at(x + dx, z + dz) <= SEA then return false end
    end end
    return true
end
local cut_cache, cut_n = {}, 0
local function opened(x, z)
    local cx, cz = x // 16, z // 16
    local key = seed .. ":" .. cx .. ":" .. cz
    local cuts = cut_cache[key]
    if not cuts then
        if cut_n > 300 then cut_cache, cut_n = {}, 0 end
        cuts = cuts_in(cx, cz)
        cut_cache[key], cut_n = cuts, cut_n + 1
    end
    local c = cuts[(x - cx * 16) + (z - cz * 16) * 16]
    return c ~= nil and c.high >= height_at(x, z) and c.d < 0.75 and dry_around(x, z)
end

-- The nearest column of a biome, or the nearest open ravine, from (x, z); nil if none within reach (/locate)
function mapgen_locate(what, x, z)
    if what == "mushroom_island" then               -- they are far apart: ask where they are
        local best, bx, bz = math.huge, nil, nil
        for ring = 0, 14 do
            for cx = x // ISLE_CELL - ring, x // ISLE_CELL + ring do
                for cz = z // ISLE_CELL - ring, z // ISLE_CELL + ring do
                    if math.max(math.abs(cx - x // ISLE_CELL), math.abs(cz - z // ISLE_CELL)) == ring then
                        local i = isle_in(cx, cz)
                        local d = i and (i[1] - x) ^ 2 + (i[2] - z) ^ 2
                        if d and d < best then best, bx, bz = d, i[1], i[2] end
                    end
                end
            end
            if bx and ring >= 2 then break end
        end
        return bx, bz
    end
    local best, bx, bz = math.huge, nil, nil
    if what == "ravine" then
        for cx = x // 16 - 50, x // 16 + 50 do
            for cz = z // 16 - 50, z // 16 + 50 do
                for _, q in ipairs(ravine_path(cx, cz) or {}) do
                    local qx, qz = math.floor(q.x), math.floor(q.z)
                    local d = (qx - x) ^ 2 + (qz - z) ^ 2
                    if d < best and opened(qx, qz) then best, bx, bz = d, qx, qz end
                end
            end
        end
    else
        for r = 0, 6000, 16 do
            if bx and r * r > best then break end
            local steps = math.max(1, math.min(600, math.floor(r / 4)))
            for i = 0, steps - 1 do
                local a = i / steps * math.pi * 2
                local px, pz = math.floor(x + r * math.cos(a)), math.floor(z + r * math.sin(a))
                local d = (px - x) ^ 2 + (pz - z) ^ 2
                if d < best and biome_at(px, pz) == what then best, bx, bz = d, px, pz end
            end
        end
    end
    return bx, bz
end

-- ---- trees ----
-- single-trunk trees: how often one stands on a column of this biome
local DENSITY = {
    forest = 0.03, forest_hills = 0.03, flower_forest = 0.011,
    birch_forest = 0.027, birch_forest_hills = 0.027, birch_forest_m = 0.027, birch_forest_hills_m = 0.027,
    roofed_forest = 0.008, roofed_forest_m = 0.008,
    taiga = 0.024, taiga_hills = 0.024, taiga_m = 0.024, cold_taiga = 0.024, cold_taiga_hills = 0.024, cold_taiga_m = 0.024,
    mega_taiga = 0.008, mega_taiga_hills = 0.008, mega_spruce_taiga = 0.008, redwood_taiga_hills_m = 0.008,
    swamp = 0.011, swamp_m = 0.011, mountains = 0.002, mountains_plus = 0.016, mountains_m = 0.001, mountains_plus_m = 0.01,
    plains = 0.0012, sunflower_plains = 0.0012, snowy_plains = 0.0012, savanna = 0.0006, savanna_plateau = 0.0006,
    mesa_plateau_f = 0.012, mesa_plateau_f_m = 0.012,
    jungle_bamboo = 0.015, jungle_bamboo_hills = 0.015, jungle = 0.06, jungle_hills = 0.06, jungle_m = 0.06, jungle_edge = 0.012, jungle_edge_m = 0.012,
}
local ROOFED = { roofed_forest = true, roofed_forest_m = true }
local MEGA = { mega_taiga = true, mega_taiga_hills = true, mega_spruce_taiga = true, redwood_taiga_hills_m = true }
local SAVANNA = { savanna = true, savanna_plateau = true, savanna_m = true, savanna_plateau_m = true }

local function wants_tree(x, z)
    local r = hash(x, z, 10)
    if r > 0.06 then return false end
    local b = biome_at(x, z)
    if b == "plains" or b == "sunflower_plains" then     -- (1.10: trees in one chunk in twenty, and none elsewhere)
        return hash(x // 16, z // 16, 210) < 0.05 and r < 0.006
    end
    return r < (DENSITY[b] or 0)
end

-- A tree's trunk height if one grows at this column, else nil
local function tree_at(x, z)
    if not wants_tree(x, z) or (mcl.clearing and mcl.clearing(x, z)) then return nil end
    for dx = -2, 2 do                                       -- no two trunks side by side
        for dz = -2, 2 do
            if (dx < 0 or (dx == 0 and dz < 0)) and wants_tree(x + dx, z + dz) then return nil end
        end
    end
    local h, biome = height_at(x, z), biome_at(x, z)
    local wet = biome == "swamp" or biome == "swamp_m"
    if h < (wet and SEA - 1 or SEA + 1) or h > SEA + 90 or opened(x, z) then return nil end
    return 4 + math.floor(hash(x, z, 12) * 3)
end

-- Which tree it is
local function tree_kind(x, z)
    local b = biome_at(x, z)
    if b:find("taiga") or b == "snowy_plains" then return "spruce" end
    if b:find("^mountains") then return hash(x, z, 14) < 0.55 and "spruce" or "oak" end
    if b:find("^birch") then return "birch" end
    if (b == "forest" or b == "forest_hills" or b == "flower_forest" or b:find("^roofed")) and hash(x, z, 14) < 0.2 then return "birch" end
    if b:find("^jungle") and hash(x, z, 14) < 0.85 then return "jungle" end
    return "oak"
end

-- ---- big trees, spikes and boulders: one to a cell of a grid, some cells empty ----
local function each_cell(ox, oz, size, reach, chance, salt, fn)
    for gx = (ox - reach) // size, (ox + 15 + reach) // size do
        for gz = (oz - reach) // size, (oz + 15 + reach) // size do
            if hash(gx, gz, salt) < chance then
                local x = gx * size + math.floor(hash(gx, gz, salt + 1) * (size - 2))
                local z = gz * size + math.floor(hash(gx, gz, salt + 2) * (size - 2))
                local h = height_at(x, z)
                if h > SEA and not opened(x, z) and not (mcl.clearing and mcl.clearing(x, z)) then
                    fn(x, h, z, function(i) return hash(gx * 31 + i, gz * 17 - i, salt + 3) end, biome_at(x, z))
                end
            end
        end
    end
end

-- Ores: small clusters in the stone. { block, highest y, how common }
local ores = { { "coal_ore", 110, 0.012 }, { "iron_ore", 64, 0.008 },
               { "gold_ore", 32, 0.002 }, { "diamond_ore", 16, 0.0015 },
               { "redstone_ore", 16, 0.004 }, { "lapis_ore", 30, 0.0016 } }

local function ore_at(x, y, z)
    -- clusters are 2x2x2 cells; most cells hold nothing
    local cx, cy, cz = x // 2, y // 2, z // 2
    local roll = hash(cx + cy * 7919, cz - cy * 104729, 30)
    local from = 0
    for _, o in ipairs(ores) do
        if y <= o[2] and roll >= from and roll < from + o[3] * TUNE.ores then
            if hash(x + y * 131, z - y * 61, 31) < 0.7 then return o[1] end
            return nil
        end
        from = from + o[3] * TUNE.ores
    end
end

-- A huge mushroom standing on the ground at (x, y, z): put(x, y, z, block name) for each of its blocks.
-- (Bone meal grows the same shape: mcl_vines.)
function huge_mushroom_shape(x, y, z, kind, height, put)
    local top = y + height
    for py = y + 1, top - 1 do put(x, py, z, "mushroom_stem") end
    if kind == "brown" then                              -- one wide flat cap, without its corners
        for dx = -3, 3 do for dz = -3, 3 do
            if not (math.abs(dx) == 3 and math.abs(dz) == 3) then put(x + dx, top, z + dz, "brown_mushroom_block") end
        end end
    else                                                 -- a dome: walls three high, and a lid
        put(x, top, z, "mushroom_stem")
        for py = top - 2, top do
            for dx = -2, 2 do for dz = -2, 2 do
                if (math.abs(dx) == 2) ~= (math.abs(dz) == 2) then put(x + dx, py, z + dz, "red_mushroom_block") end
            end end
        end
        for dx = -1, 1 do for dz = -1, 1 do put(x + dx, top + 1, z + dz, "red_mushroom_block") end end
    end
end


-- the colours of a mesa's clay, in bands by height (the same everywhere in a world)
local CLAY = { "stained_clay_orange", "stained_clay_red", "stained_clay_yellow", "stained_clay_white",
               "stained_clay_light_gray", "stained_clay_brown" }
local bands, bands_seed
local function band(y, x, z)
    if bands_seed ~= seed then
        bands, bands_seed = {}, seed
        for i = 0, 63 do
            local r = hash(i, 7, 150)
            bands[i] = r < 0.42 and "hardened_clay" or CLAY[1 + math.floor(hash(i // 2, 13, 151) * #CLAY)]
        end
    end
    return bands[(y + math.floor(noise(x / 90, z / 90, 152) * 3)) % 64]
end

-- a smooth noise with height in it too (for Amplified's overhangs and floating land)
function noise3(x, y, z, size, salt)
    local k, f = y // 10, (y % 10) / 10
    local a, b = noise(x / size, z / size, salt + k), noise(x / size, z / size, salt + k + 1)
    return a + (b - a) * f * f * (3 - 2 * f)
end

-- (1.13) what grows on the floor of the sea and the rivers
local CORAL = { "tube", "brain", "bubble", "fire", "horn" }
local function sea_floor(chunk, x, z, wx, wz, top, biome, id)
    local ocean = biome:find("ocean$") ~= nil
    if not (ocean or biome == "river" or biome:find("^swamp")) then return end
    local depth = SEA - top
    if depth < 1 then return end
    local r = hash(wx, wz, 172)
    local function put(dy, name) chunk:set_block(x, top + dy, z, id(name)) end
    if biome == "warm_ocean" then
        if depth >= 4 and noise(wx / 26, wz / 26, 173) > 0.6 then                -- a coral reef
            local kind = CORAL[1 + math.floor(noise(wx / 6, wz / 6, 174) * 9 + hash(wx // 3, wz // 3, 175) * 3) % 5]
            local high = math.min(depth - 3, math.max(0, math.floor(noise(wx / 4, wz / 4, 176) * 7) - 2))
            for dy = 1, high do put(dy, kind .. "_coral_block") end
            local other = CORAL[1 + math.floor(hash(wx, wz, 177) * 5)]
            if high == 0 and r < 0.3 then put(0, other .. "_coral_block"); high = 0 end
            if r < 0.22 then put(high + 1, other .. "_coral")
            elseif r < 0.4 then put(high + 1, other .. "_coral_fan")
            elseif r < 0.48 then put(high + 1, "sea_pickle_" .. (1 + math.floor(hash(wx, wz, 178) * 4))) end
            return
        end
        if r < 0.004 then put(1, "sea_pickle_" .. (1 + math.floor(hash(wx, wz, 178) * 4))) return end
    end
    local deep = biome:find("^deep") ~= nil
    if deep and noise(wx / 7, wz / 7, 179) > 0.8 then put(0, "magma_block") return end       -- (bubbles rise from it)
    -- kelp forests: everywhere but the warm seas and the frozen ones
    if ocean and depth >= 4 and not biome:find("frozen") and biome ~= "warm_ocean"
       and noise(wx / 22, wz / 22, 180) > 0.6 and r < 0.3 then
        local h = 1 + math.floor(hash(wx, wz, 181) * math.min(depth - 2, 17))
        for dy = 1, h - 1 do put(dy, "kelp_plant") end
        put(h, "kelp_top")
        return
    end
    local thick = biome:find("^swamp") and 0.12 or biome:find("frozen") and 0.02 or (biome:find("warm") and 0.2 or 0.09)
    if hash(wx, wz, 182) < thick * (0.4 + noise(wx / 14, wz / 14, 183)) then
        if depth >= 2 and hash(wx, wz, 184) < 0.2 then put(1, "tall_seagrass_bottom") put(2, "tall_seagrass_top")
        else put(1, "seagrass_plant") end
    end
end

-- icebergs stand in the frozen seas, most of them under the water
local BERG = 48
local function iceberg(chunk, x, z, wx, wz, top, id)
    for gx = wx // BERG - 1, wx // BERG + 1 do
        for gz = wz // BERG - 1, wz // BERG + 1 do
            if hash(gx, gz, 185) < 0.3 then
                local bx = gx * BERG + 8 + math.floor(hash(gx, gz, 186) * 32)
                local bz = gz * BERG + 8 + math.floor(hash(gx, gz, 187) * 32)
                local size = 4 + hash(gx, gz, 188) * 8
                local d = math.sqrt((wx - bx) ^ 2 + (wz - bz) ^ 2) + (noise(wx / 4, wz / 4, 189) - 0.5) * 4
                if d < size then
                    local f = 1 - (d / size) ^ 2
                    local tall = 4 + hash(gx, gz, 190) * 14
                    local up = math.floor(tall * f + noise(wx / 3, wz / 3, 191) * 2)
                    local down = math.floor(tall * 0.8 * f) + 1
                    for y = math.max(top + 1, SEA - down), SEA + up do
                        local name = "packed_ice"
                        if y < SEA - 1 and noise3(wx, y, wz, 4, 192) > 0.66 then name = "blue_ice"
                        elseif y == SEA + up and y > SEA then name = "snow_block" end
                        chunk:set_block(x, y, z, id(name))
                    end
                    return
                end
            end
        end
    end
end

function generate_chunk(chunk, cx, cz)
    -- about one chunk in 24 has a dungeon somewhere under it (the room is built later: mcl_dungeons)
    tune()
    local dungeon = hash(cx, cz, 80) < TUNE.dungeons / 24
    local mx, mz = 5 + math.floor(hash(cx, cz, 81) * 6), 5 + math.floor(hash(cx, cz, 82) * 6)
    local my = 10 + math.floor(hash(cx, cz, 83) * 36)
    local ids = setmetatable({}, { __index = function(t, name) local v = engine.get_block_id(name); t[name] = v; return v end })
    local function id(name) return ids[name] end
    local air, bedrock, stone, dirt = id("air"), id("bedrock"), id("stone"), id("dirt")
    local grass, sand, gravel, water = id("grass"), id("sand"), id("gravel"), id("water")
    local sandstone, lava, clay, snowy_grass = id("sandstone"), id("lava"), id("clay"), id("snowy_grass")
    local leaves, emerald = id("leaves"), id("emerald_ore")
    local wood = {}
    for _, k in ipairs({ "oak", "birch", "spruce", "jungle", "acacia", "dark_oak" }) do
        wood[k] = { id(k == "oak" and "log" or k .. "_log"), id(k == "oak" and "leaves" or k .. "_leaves") }
    end
    local leafy = {}
    for _, w in pairs(wood) do leafy[w[2]] = true end
    local ox, oz = cx * 16, cz * 16
    local cuts = cuts_in(cx, cz)
    local amp = is_amplified()

    for x = 0, 15 do
        for z = 0, 15 do
            local wx, wz = ox + x, oz + z
            local c = column(wx, wz)
            local top, biome, cold = c.h, c.biome, c.cold
            local shape, lo = TUNE.shape, c.low or 1
            local under = top < SEA and not shape
            local mesa = biome:find("^mesa") ~= nil
            local peaks = biome:find("^mountains") ~= nil
            local patch = noise(wx / 13, wz / 13, 141)
            -- what the ground is made of: the top block, and what lies under it
            local surface, below = cold and snowy_grass or grass, dirt
            if biome == "mushroom_island" or biome == "mushroom_shore" then surface = id("mycelium")
            elseif biome:find("^desert") or biome == "beach" or biome == "cold_beach" then surface, below = sand, sand
            elseif biome == "stone_beach" then surface, below = stone, stone
            elseif biome == "warm_ocean" or biome == "lukewarm_ocean" then surface, below = sand, sand
            elseif biome:find("ocean$") then surface, below = gravel, gravel
            elseif biome == "river" or biome == "frozen_river" then
                surface = noise(wx / 9, wz / 9, 4) > 0.6 and gravel or sand
                below = surface
            elseif mesa then
                surface, below = id("red_sand"), id("red_sand")
                if top > SEA + 12 then surface = id(band(top, wx, wz)); below = surface end
                if (biome == "mesa_plateau_f" or biome == "mesa_plateau_f_m") and top > SEA + 22 then
                    surface, below = patch > 0.58 and id("coarse_dirt") or grass, dirt
                end
            elseif biome == "savanna_m" or biome == "savanna_plateau_m" then
                if top > SEA + 50 and patch > 0.45 then surface, below = stone, stone
                elseif patch > 0.52 then surface = id("coarse_dirt") end
            elseif MEGA[biome] then
                if patch > 0.56 then surface = id("podzol") elseif noise(wx / 7, wz / 7, 142) > 0.66 then surface = id("coarse_dirt") end
            elseif biome == "mountains_m" or biome == "mountains_plus_m" then
                if patch > 0.40 then surface, below = gravel, gravel
                elseif top > SEA + 34 then surface, below = stone, stone end
            elseif peaks then
                local bare = SEA + 30 + math.floor(noise(wx / 11, wz / 11, 6) * 9)
                if (biome == "mountains" and top > bare) or patch > 0.72 then surface, below = stone, stone end
            end
            if under and (surface == grass or surface == snowy_grass) then surface = dirt end

            if shape ~= "floating" then chunk:set_block(x, 0, z, bedrock) end
            local last = shape == "caves" and CAVE_TOP or top
            local air_above, depth = true, 99                 -- (caves: how far under a floor we are, going down)
            for y = last, lo, -1 do
                local b = stone
                local ore = y <= top - 4 and ore_at(wx, y, wz)
                if ore then b = id(ore) end
                -- (1.3) emeralds: single blocks, deep under the mountains only, and very few
                if peaks and y >= 4 and y <= 31 and y <= top - 4 and hash(wx + y * 977, wz - y * 353, 32) < 0.0008 then b = emerald end
                -- (1.4) silverfish blocks in the mountains: about one to a chunk
                if peaks and b == stone and y <= 62 and hash(wx - y * 613, wz + y * 811, 33) < 0.000065 then b = id("infested_stone") end
                -- (1.10) mesas are rich in gold, well above the usual depth
                if mesa and b == stone and y >= 32 and y <= 79
                   and hash((wx // 2) + (y // 2) * 7919, (wz // 2) - (y // 2) * 104729, 211) < 0.006 then b = id("gold_ore") end
                if shape == "caves" then
                    if y == CAVE_TOP then b = bedrock
                    elseif not cave_solid(wx, y, wz) then
                        b = y <= 10 and lava or (y <= SEA and (TUNE.lava and lava or water)) or nil
                        air_above, depth = not b, 99
                    elseif air_above then b, air_above, depth = (y > SEA and surface or below), false, 1
                    elseif depth < 4 then b, depth = below, depth + 1 end
                elseif y == top then b = surface
                elseif y > top - 4 then b = below
                elseif mesa and surface == id("red_sand") and y > top - 7 then b = id("red_sandstone")   -- (1.8)
                elseif mesa and y > SEA - 6 and (top <= SEA + 15 or y > top - 15) then
                    b = id(band(y, wx, wz))          -- the striped clay (1.10: no more than fifteen deep in high mesas)
                elseif biome:find("^desert") and y > top - 7 then b = sandstone end
                if b then chunk:set_block(x, y, z, b) end
            end
            if not shape then
                for y = top + 1, SEA do chunk:set_block(x, y, z, TUNE.lava and lava or water) end
            end
            if dungeon and x == mx and z == mz and my < top - 8 then chunk:set_block(x, my, z, id("dungeon_seed_bedrock")) end
            if cold and under and not TUNE.lava then chunk:set_block(x, SEA, z, id("ice")) end
            if (biome == "frozen_ocean" or biome == "deep_frozen_ocean") and not TUNE.lava then
                iceberg(chunk, x, z, wx, wz, top, id)
            end
            -- clay under shallow water
            if under and top >= SEA - 3 and noise(wx / 7, wz / 7, 50) > 0.72 then chunk:set_block(x, top, z, clay) end

            -- Amplified: overhangs and arches under the high land, and pieces of land in the air over it
            if amp and top > SEA + 24 then
                for y = SEA + 10, top - 5 do
                    if noise3(wx, y, wz, 22, 200) < 0.31 then chunk:set_block(x, y, z, air) end
                end
                if top > SEA + 70 and noise(wx / 90, wz / 90, 133) > 0.56 then
                    local first = math.min(250, top + 36)
                    for y = first, top + 14, -1 do
                        if noise3(wx, y, wz, 18, 240) > 0.74 then
                            local over = noise3(wx, y + 1, wz, 18, 240) > 0.74
                            local near = noise3(wx, y + 3, wz, 18, 240) > 0.74
                            chunk:set_block(x, y, z, not over and grass or near and stone or dirt)
                        end
                    end
                end
            end

            -- the ravine, if one crosses here
            local cut, carved = cuts[x + z * 16], false
            if cut and dry_around(wx, wz) then
                local high = math.min(cut.high, top)
                local low = amp and 2 or cut.low
                for y = low, high do
                    local up = (y - low) / math.max(1, high - low)      -- narrower towards the floor
                    local ledge = hash(y // 3, (wx + wz) // 5, 109) * 0.2
                    if cut.d < 0.55 + 0.45 * up - ledge then
                        chunk:set_block(x, y, z, y <= 10 and lava or air)
                        if y == top then carved = true end
                    end
                end
            end

            -- (1.13) under the sea a ravine is a trench full of water, with magma and obsidian along its floor
            if cut and under and top < SEA - 5 and biome:find("ocean$") then
                for y = math.max(8, cut.low), top do
                    local up = (y - cut.low) / math.max(1, top - cut.low)
                    if cut.d < 0.5 + 0.45 * up then
                        if y == math.max(8, cut.low) then
                            chunk:set_block(x, y, z, id(hash(wx, wz, 171) < 0.55 and "magma_block" or "obsidian"))
                        else chunk:set_block(x, y, z, water) end
                        if y == top then carved = true end
                    end
                end
            end

            if shape and top < lo then carved = true end       -- nothing here but sky
            if shape == "floating" and top <= 1 then carved = true end
            -- what grows on top
            local function plant(name) chunk:set_block(x, top + 1, z, id(name)) end
            local function tall(name) chunk:set_block(x, top + 1, z, id(name)); chunk:set_block(x, top + 2, z, id(name .. "_upper")) end
            local function level()                -- no lower ground beside it
                return height_at(wx + 1, wz) >= top and height_at(wx - 1, wz) >= top
                   and height_at(wx, wz + 1) >= top and height_at(wx, wz - 1) >= top
            end
            local r, spot = hash(wx, wz, 40), hash(wx, wz, 42)
            if carved then -- (nothing: there's no ground here)
            elseif biome == "desert_m" and not under and noise(wx / 8, wz / 8, 140) > 0.77 and level() then
                chunk:set_block(x, top, z, water)
            elseif top == SEA and not shape and not cold and not mesa and hash(wx, wz, 53) < (biome:find("^swamp") and 0.10 or 0.18) and
                   (height_at(wx + 1, wz) < SEA or height_at(wx - 1, wz) < SEA or
                    height_at(wx, wz + 1) < SEA or height_at(wx, wz - 1) < SEA) then
                for dy = 1, 1 + math.floor(hash(wx, wz, 54) * 3) do chunk:set_block(x, top + dy, z, id("sugar_cane")) end
            elseif under then
                if not TUNE.lava then sea_floor(chunk, x, z, wx, wz, top, biome, id) end
            elseif biome == "mushroom_island" or biome == "mushroom_shore" then
                if hash(wx, wz, 97) < 0.05 then plant(hash(wx, wz, 98) < 0.5 and "mushroom_brown" or "mushroom_red") end
            elseif biome:find("^desert") then
                if hash(wx, wz, 51) < 0.006 and height_at(wx + 1, wz) <= top and height_at(wx - 1, wz) <= top
                   and height_at(wx, wz + 1) <= top and height_at(wx, wz - 1) <= top then
                    for dy = 1, 1 + math.floor(hash(wx, wz, 52) * 3) do chunk:set_block(x, top + dy, z, id("cactus")) end
                elseif hash(wx, wz, 55) < 0.01 then plant("dead_bush") end
            elseif mesa and surface ~= grass then
                if hash(wx, wz, 55) < 0.015 then plant("dead_bush")
                elseif surface == id("red_sand") and hash(wx, wz, 51) < 0.003 and level() then
                    for dy = 1, 1 + math.floor(hash(wx, wz, 52) * 3) do chunk:set_block(x, top + dy, z, id("cactus")) end
                end
            elseif surface == snowy_grass or (cold and (surface == stone or surface == sand or surface == gravel)) then
                if surface == snowy_grass and hash(wx, wz, 45) < (biome:find("taiga") and 0.05 or 0.012) then plant("fern")
                else plant("snow_layer") end
            elseif surface == id("podzol") or surface == id("coarse_dirt") and MEGA[biome] then
                if r < 0.18 then plant("fern") elseif r < 0.22 then tall("large_fern")
                elseif r < 0.24 then plant("dead_bush") elseif r < 0.255 then plant(spot < 0.5 and "mushroom_brown" or "mushroom_red") end
            elseif surface == grass then
                local patchy = noise(wx / 24, wz / 24, 41)
                local pumpkins = (biome == "plains" or biome == "forest") and hash(wx // 9, wz // 9, 70) < 0.012
                local melons = biome:find("^jungle") and hash(wx // 9, wz // 9, 72) < 0.02
                -- (1.14) bamboo grows thick in its own forest, here and there in the others; berries in the taiga
                local shoots = biome:find("^jungle_bamboo") and 0.2 or biome:find("^jungle") and 0.004 or 0
                if biome:find("^jungle_bamboo") and noise(wx / 11, wz / 11, 160) > 0.6 then
                    chunk:set_block(x, top, z, id("podzol"))
                end
                if shoots > 0 and hash(wx, wz, 161) < shoots then
                    local high = biome:find("^jungle_bamboo") and 5 + math.floor(hash(wx, wz, 162) * 10)
                                 or 2 + math.floor(hash(wx, wz, 162) * 4)
                    for dy = 1, high do
                        if chunk:get_block(x, top + dy, z) ~= air then break end
                        chunk:set_block(x, top + dy, z, id(dy == high and "bamboo_top" or dy == high - 1 and "bamboo_leafy" or "bamboo"))
                    end
                elseif biome:find("taiga") and hash(wx // 7, wz // 7, 163) < 0.05 and hash(wx, wz, 164) < 0.14 then
                    plant("sweet_berry_bush_" .. (2 + math.floor(hash(wx, wz, 165) * 2)))
                elseif biome == "plains" and hash(wx // 12, wz // 12, 166) < 0.05 and hash(wx, wz, 167) < 0.1 then
                    plant("cornflower")
                elseif (biome == "forest" or biome == "flower_forest") and hash(wx // 12, wz // 12, 168) < 0.05
                       and hash(wx, wz, 169) < 0.1 then
                    plant("lily_of_the_valley")
                elseif pumpkins and hash(wx, wz, 71) < 0.09 then plant("pumpkin")
                elseif melons and hash(wx, wz, 73) < 0.09 then plant("melon")
                elseif biome == "sunflower_plains" and hash(wx, wz, 74) < 0.045 then tall("sunflower")
                elseif biome == "flower_forest" and hash(wx, wz, 75) < 0.32 then
                    local flowers = { "dandelion", "poppy", "allium", "azure_bluet", "red_tulip", "orange_tulip", "white_tulip",
                                      "pink_tulip", "oxeye_daisy" }
                    local big = hash(wx, wz, 76)
                    if big < 0.14 then tall(big < 0.05 and "lilac" or big < 0.10 and "rose_bush" or "peony")
                    else                                      -- drifts of one kind, shading into the next
                        local i = 1 + math.floor((noise(wx / 17, wz / 17, 77) * 2.2 - 0.6 + hash(wx, wz, 78) * 0.12) * #flowers)
                        plant(flowers[math.max(1, math.min(#flowers, i))])
                    end
                elseif (biome == "forest" or biome == "forest_hills" or biome:find("^birch")) and hash(wx, wz, 79) < 0.0025 then
                    tall(spot < 0.34 and "lilac" or spot < 0.67 and "rose_bush" or "peony")
                elseif biome:find("^swamp") and spot < 0.012 and patchy > 0.55 then plant("blue_orchid")
                elseif biome:find("^swamp") then
                    if spot < 0.02 then plant(hash(wx, wz, 43) < 0.5 and "mushroom_brown" or "mushroom_red")
                    elseif r < 0.08 then plant("tall_grass") end
                elseif (biome == "plains" or biome == "sunflower_plains") and patchy > 0.62 and spot < 0.14 then
                    local which = noise(wx / 55, wz / 55, 43)
                    if which < 0.36 then plant("azure_bluet") elseif which < 0.48 then plant("oxeye_daisy")
                    elseif which < 0.62 then plant("dandelion") elseif which < 0.70 then plant("poppy")
                    else                                                     -- (tulips: only some plains have them)
                        local t = { "red_tulip", "orange_tulip", "white_tulip", "pink_tulip" }
                        plant(t[1 + math.floor(hash(wx, wz, 44) * 4)])
                    end
                elseif (biome == "plains" or biome == "sunflower_plains" or SAVANNA[biome]) and r < (SAVANNA[biome] and 0.09 or 0.02)
                       and noise(wx / 15, wz / 15, 46) > 0.45 then tall("double_grass")
                elseif r < (SAVANNA[biome] and 0.34 or biome:find("^jungle") and 0.3 or biome:find("plains") and 0.14
                            or peaks and 0.02 or 0.06) then
                    local ferny = biome:find("taiga") or biome:find("^jungle")
                    if ferny and hash(wx, wz, 46) < 0.5 then
                        if hash(wx, wz, 47) < 0.12 then tall("large_fern") else plant("fern") end
                    else plant("tall_grass") end
                elseif patchy > 0.70 and spot < 0.08 then
                    plant(noise(wx / 60, wz / 60, 43) > 0.5 and "poppy" or "dandelion")
                end
            end
        end
    end

    -- (1.8) pockets of granite, diorite and andesite in the stone, up to Y=80. A pocket may reach over from next door.
    if TUNE.stones > 0 then
        for k, name in ipairs({ "granite", "diorite", "andesite" }) do
            local rock = id(name)
            for gx = cx - 1, cx + 1 do
                for gz = cz - 1, cz + 1 do
                    for n = 1, math.floor(6 * TUNE.stones + 0.5) do
                        local salt = 400 + k * 50 + n * 4
                        local px = gx * 16 + hash(gx, gz, salt) * 16 - ox
                        local pz = gz * 16 + hash(gx, gz, salt + 1) * 16 - oz
                        local py = 4 + hash(gx, gz, salt + 2) * 76
                        local r = 1.6 + hash(gx, gz, salt + 3) * 1.7
                        if px + r >= 0 and px - r <= 15 and pz + r >= 0 and pz - r <= 15 then
                            for x = math.max(0, math.floor(px - r)), math.min(15, math.ceil(px + r)) do
                                for z = math.max(0, math.floor(pz - r)), math.min(15, math.ceil(pz + r)) do
                                    for y = math.max(1, math.floor(py - r)), math.ceil(py + r) do
                                        if (x - px) ^ 2 + (y - py) ^ 2 * 1.6 + (z - pz) ^ 2 <= r * r
                                           and chunk:get_block(x, y, z) == stone then chunk:set_block(x, y, z, rock) end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- Trees. Crowns reach out, so trees just outside the chunk count too.
    local function put(wx, y, wz, b, over)
        local x, z = wx - ox, wz - oz
        if x < 0 or x > 15 or z < 0 or z > 15 or y < 1 or y > 255 then return end
        if leafy[b] then
            local at = chunk:get_block(x, y, z)
            if at ~= air and at ~= ids.snow_layer and at ~= ids.tall_grass then return end
        end
        chunk:set_block(x, y, z, b)
    end
    -- snow on the highest leaves round a snowy tree
    local function frost(tx, tz, from, to, reach, leaf)
        for dx = -reach, reach do
            for dz = -reach, reach do
                local x, z = tx + dx - ox, tz + dz - oz
                if x >= 0 and x <= 15 and z >= 0 and z <= 15 then
                    for y = math.min(254, from), to, -1 do
                        if chunk:get_block(x, y, z) == leaf then
                            if chunk:get_block(x, y + 1, z) == air then chunk:set_block(x, y + 1, z, id("snow_layer")) end
                            break
                        end
                    end
                end
            end
        end
    end

    -- (1.15) now and then a bee nest hangs on an oak or a birch, facing south
    local function bee_nest(wx, y, wz, b)
        local chance = (b == "plains" or b == "sunflower_plains") and 0.05 or b == "flower_forest" and 0.02
                       or (b == "forest" or b == "forest_hills" or b:find("^birch_forest")) and 0.002
        if not chance or hash(wx, wz, 221) >= chance then return end
        local x, z = wx - ox, wz - oz
        if x >= 0 and x <= 15 and z >= 0 and z <= 15 and id("bee_nest") then
            chunk:set_block_with_meta(x, y, z, id("bee_nest"), 2)
        end
    end

    for tx = ox - 2, ox + 17 do
        for tz = oz - 2, oz + 17 do
            local trunk = tree_at(tx, tz)
            if trunk then
                local base = height_at(tx, tz)
                local kind = tree_kind(tx, tz)
                local biome = biome_at(tx, tz)
                local log, leaves = wood[kind][1], wood[kind][2]
                if kind == "birch" then
                    trunk = trunk + 1
                    if biome:find("^birch_forest.*_m$") then trunk = trunk + 3 + math.floor(hash(tx, tz, 16) * 3) end   -- the tall ones
                elseif kind == "spruce" then trunk = trunk + 2
                elseif kind == "jungle" then trunk = trunk + 3 + math.floor(hash(tx, tz, 15) * 4) end
                local crown = base + trunk
                if kind == "spruce" then                   -- a cone: wide and narrow rings by turns, to a point
                    put(tx, crown + 2, tz, leaves)
                    for dy = 1, -(trunk - 3), -1 do
                        local r = dy == 1 and 1 or (dy % 2 == 0 and (dy == 0 and 1 or 2) or (dy == -1 and 2 or 1))
                        for dx = -r, r do
                            for dz = -r, r do
                                if not (math.abs(dx) == r and math.abs(dz) == r) then
                                    put(tx + dx, crown + dy, tz + dz, leaves)
                                end
                            end
                        end
                    end
                    put(tx, crown + 1, tz, leaves)
                else
                    for dy = -2, 1 do
                        local r = dy < 0 and 2 or 1
                        for dx = -r, r do
                            for dz = -r, r do
                                local corner = math.abs(dx) == r and math.abs(dz) == r
                                if not (corner and (dy == 1 or hash(tx + dx, tz + dz, 20 + dy) < 0.5)) then
                                    put(tx + dx, crown + dy, tz + dz, leaves)
                                end
                            end
                        end
                    end
                end
                put(tx, base, tz, dirt)
                for y = base + 1, crown do put(tx, y, tz, log) end
                if kind == "oak" or kind == "birch" then bee_nest(tx, crown - 3, tz + 1, biome) end
                -- big jungle trees have branches with their own tufts of leaves
                if kind == "jungle" and hash(tx, tz, 17) < 0.45 then
                    local d = ({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } })[1 + math.floor(hash(tx, tz, 18) * 4)]
                    local at = base + 3 + math.floor(hash(tx, tz, 19) * math.max(1, trunk - 6))
                    put(tx + d[1], at, tz + d[2], log)
                    for dx = -1, 1 do for dz = -1, 1 do put(tx + d[1] * 2 + dx, at + 1, tz + d[2] * 2 + dz, leaves) end end
                    put(tx + d[1] * 2, at + 1, tz + d[2] * 2, log)
                    put(tx + d[1] * 2, at + 2, tz + d[2] * 2, leaves)
                end
                -- cocoa (1.3): some jungle trees carry pods just under their leaves
                if kind == "jungle" and hash(tx, tz, 48) < 0.25 then
                    for i, side in ipairs({ { 0, -1, 0 }, { 1, 0, 1 }, { 0, 1, 2 }, { -1, 0, 3 } }) do
                        local x, z = tx + side[1] - ox, tz + side[2] - oz
                        local y = crown - 3 - math.floor(hash(tx, tz, 48 + i * 101) * 2)
                        if x >= 0 and x <= 15 and z >= 0 and z <= 15 and hash(tx, tz, 49 + i * 101) < 0.4
                           and chunk:get_block(x, y, z) == air then
                            chunk:set_block_with_meta(x, y, z, id("cocoa_" .. math.floor(hash(tx, tz, 50 + i * 101) * 3)), side[3])
                        end
                    end
                end
                if snowy(tx, tz) then frost(tx, tz, crown + 2, crown - 2, 2, leaves) end   -- snow lies on the crown
                if kind == "oak" and biome:find("^swamp") then      -- vines down the sides of the crown
                    local vine = id("vine")
                    for _, side in ipairs({ { 3, 0, 1 }, { -3, 0, 3 }, { 0, 3, 2 }, { 0, -3, 0 } }) do
                        for k = -1, 1 do
                            local vx = tx + side[1] + (side[1] == 0 and k or 0)
                            local vz = tz + side[2] + (side[2] == 0 and k or 0)
                            local x, z = vx - ox, vz - oz
                            if x >= 0 and x <= 15 and z >= 0 and z <= 15 and hash(vx, vz, 92) < 0.35 then
                                for dy = 0, math.floor(hash(vx, vz, 93) * 3) do
                                    local y = crown - 1 - dy
                                    if y <= height_at(vx, vz) or chunk:get_block(x, y, z) ~= air then break end
                                    chunk:set_block_with_meta(x, y, z, vine, side[3])
                                end
                            end
                        end
                    end
                end
                -- now and then mushrooms in the shade under it
                if hash(tx, tz, 44) < 0.18 and not snowy(tx, tz) then
                    local mx, mz = tx + (hash(tx, tz, 45) < 0.5 and -1 or 1), tz + (hash(tx, tz, 46) < 0.5 and -2 or 2)
                    local x, z, y = mx - ox, mz - oz, height_at(mx, mz)
                    if x >= 0 and x <= 15 and z >= 0 and z <= 15 and y > SEA + 1 and not biome_at(mx, mz):find("^mountains")
                       and not opened(mx, mz) then
                        chunk:set_block(x, y + 1, z, id(hash(tx, tz, 47) < 0.6 and "mushroom_brown" or "mushroom_red"))
                    end
                end
            end
        end
    end

    -- the shapes the woods share: roofed forest's dark oaks, savanna's acacias, the mega taiga's giants
    local function shaped(kind, tx, base, tz, rnd)
        local w = wood[mcl.tree_wood[kind]]
        local thick = kind ~= "acacia"
        put(tx, base, tz, dirt)
        if thick then put(tx + 1, base, tz, dirt); put(tx, base, tz + 1, dirt); put(tx + 1, base, tz + 1, dirt) end
        local tall = mcl.tree_shape(kind, tx, base, tz, rnd, function(px, py, pz, is_log) put(px, py, pz, is_log and w[1] or w[2]) end)
        if thick then                      -- (its trunk reaches the ground on a slope)
            for _, o in ipairs({ { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
                for y = height_at(tx + o[1], tz + o[2]) + 1, base do put(tx + o[1], y, tz + o[2], w[1]) end
            end
        end
        if snowy(tx, tz) then frost(tx, tz, base + tall + 2, base + 4, 5, w[2]) end
    end
    -- (1.9) large oaks grow in the forests again: a tall trunk, a crown, and clumps out on branches
    each_cell(ox, oz, 17, 8, 0.45, 190, function(x, h, z, rnd, b)
        local open = b == "plains" or b == "sunflower_plains"      -- (1.10: a third of a plain's few trees are large)
        if open then
            if hash(x // 16, z // 16, 210) >= 0.05 or rnd(30) > 0.5 then return end
        elseif b ~= "forest" and b ~= "forest_hills" then return end
        local w = wood.oak
        local function clump(cx, cy, cz, r)
            for dx = -r, r do for dz = -r, r do
                for dy = -1, 1 do
                    local rr = dy == 0 and r or r - 1
                    if dx * dx + dz * dz <= rr * rr + 1 then
                        local lx, ly, lz = cx + dx - ox, cy + dy, cz + dz - oz
                        if lx >= 0 and lx <= 15 and lz >= 0 and lz <= 15 and chunk:get_block(lx, ly, lz) == air then
                            put(cx + dx, cy + dy, cz + dz, w[2])
                        end
                    end
                end
            end end
        end
        local tall = 7 + math.floor(rnd(1) * 5)
        put(x, h, z, dirt)
        for y = 1, tall do put(x, h + y, z, w[1]) end
        bee_nest(x, h + tall - 3, z + 1, b)
        clump(x, h + tall + 1, z, 2)
        clump(x, h + tall - 1, z, 3)
        for i = 1, 3 + math.floor(rnd(2) * 3) do
            local a = i * 2.39996 + rnd(3 + i) * 1.5
            local out = 2 + math.floor(rnd(10 + i) * 3)
            local at = h + math.floor(tall * (0.45 + rnd(20 + i) * 0.4))
            local ex, ez = x + math.floor(math.cos(a) * out + 0.5), z + math.floor(math.sin(a) * out + 0.5)
            for s = 1, out do put(x + math.floor((ex - x) * s / out + 0.5), at + s // 2, z + math.floor((ez - z) * s / out + 0.5), w[1]) end
            clump(ex, at + out // 2 + 1, ez, 2)
        end
    end)
    each_cell(ox, oz, 6, 7, 0.82, 160, function(x, h, z, rnd, b)
        if ROOFED[b] then shaped("dark_oak", x, h, z, rnd) end
    end)
    each_cell(ox, oz, 11, 9, 0.55, 165, function(x, h, z, rnd, b)
        if SAVANNA[b] and h < SEA + 70 then shaped("acacia", x, h, z, rnd) end
    end)
    each_cell(ox, oz, 10, 7, 0.6, 170, function(x, h, z, rnd, b)
        if MEGA[b] then shaped("mega_spruce", x, h, z, rnd) end
    end)
    -- the mega taiga's mossy boulders
    each_cell(ox, oz, 19, 4, 0.55, 175, function(x, h, z, rnd, b)
        if not MEGA[b] then return end
        local r = 1.3 + rnd(1) * 1.4
        for dx = -3, 3 do for dy = -1, 3 do for dz = -3, 3 do
            if dx * dx + (dy - 0.5) ^ 2 * 1.4 + dz * dz <= r * r then put(x + dx, h + dy, z + dz, id("mossy_cobble")) end
        end end end
    end)
    -- ice plains spikes: spires of packed ice, a few of them very tall; snow blocks lie where grass would
    each_cell(ox, oz, 8, 5, 0.42, 180, function(x, h, z, rnd, b)
        if b ~= "ice_spikes" then return end
        local high = rnd(1) < 0.06
        local tall = high and 20 + math.floor(rnd(2) * 18) or 6 + math.floor(rnd(2) * 9)
        local wide_r = high and 1.6 or 1.6 + rnd(3) * 1.4
        for dy = -2, tall do
            local r = high and (dy < 4 and wide_r + (4 - dy) * 0.45 or math.max(0, wide_r * (1 - (dy - 4) / tall)))
                       or wide_r * (1 - math.max(0, dy) / tall)
            for dx = -4, 4 do for dz = -4, 4 do
                if dx * dx + dz * dz <= r * r + 0.3 then put(x + dx, h + dy, z + dz, id("packed_ice")) end
            end end
        end
    end)
    -- Bryce: thin spires of banded clay standing up from the sandy floor
    each_cell(ox, oz, 6, 3, 0.5, 185, function(x, h, z, rnd, b)
        if b ~= "mesa_bryce" then return end
        local tall = 4 + math.floor(rnd(1) * rnd(1) * 20)
        for dy = 0, tall do
            local r = dy > tall * 0.6 and 0.4 or (rnd(2) < 0.5 and 1.0 or 1.5)
            for dx = -2, 2 do for dz = -2, 2 do
                if dx * dx + dz * dz <= r * r then
                    put(x + dx, h + dy, z + dz, id(band(h + dy, x + dx, z + dz)))
                end
            end end
        end
    end)

    -- jungle giants (two by two, one to a patch) and bushes on the forest floor
    for gx = (ox - 8) // 11, (ox + 23) // 11 do
        for gz = (oz - 8) // 11, (oz + 23) // 11 do
            local tx, tz = gx * 11 + math.floor(hash(gx, gz, 110) * 7), gz * 11 + math.floor(hash(gx, gz, 111) * 7)
            local jb = biome_at(tx, tz)
            if hash(gx, gz, 112) < 0.45 and jb:find("^jungle") and not jb:find("edge") and height_at(tx, tz) > SEA
               and not opened(tx, tz) and not (mcl.clearing and mcl.clearing(tx, tz)) then
                local log, leaves = wood.jungle[1], wood.jungle[2]
                local base = height_at(tx, tz)
                local tall = 15 + math.floor(hash(gx, gz, 113) * 15)     -- (up to 31 with the crown)
                for _, ring in ipairs({ { -2, 3 }, { -1, 4 }, { 0, 4 }, { 1, 2 } }) do
                    local y, r = base + tall + ring[1], ring[2]
                    for dx = -r, r + 1 do
                        for dz = -r, r + 1 do
                            if (dx - 0.5) ^ 2 + (dz - 0.5) ^ 2 <= (r + 0.7) ^ 2 then put(tx + dx, y, tz + dz, leaves) end
                        end
                    end
                end
                for y = base, base + tall - 1 do
                    for dx = 0, 1 do for dz = 0, 1 do put(tx + dx, y, tz + dz, log) end end
                end
                -- vines down the trunk
                local vine = id("vine")
                for _, v in ipairs({ { -1, 0, 3 }, { 2, 1, 1 }, { 0, 2, 2 }, { 1, -1, 0 } }) do
                    local x, z = tx + v[1] - ox, tz + v[2] - oz
                    if x >= 0 and x <= 15 and z >= 0 and z <= 15 then
                        for y = base + 2, base + tall - 4 do
                            if hash(tx + v[1] + y, tz + v[2], 114) < 0.45 and chunk:get_block(x, y, z) == air then
                                chunk:set_block_with_meta(x, y, z, vine, v[3])
                            end
                        end
                    end
                end
            end
        end
    end
    for x = 1, 14 do
        for z = 1, 14 do
            local wx, wz = ox + x, oz + z
            local jb = biome_at(wx, wz)
            if hash(wx, wz, 115) < (jb:find("edge") and 0.008 or 0.035) and jb:find("^jungle") and height_at(wx, wz) > SEA
               and not opened(wx, wz) and not (mcl.clearing and mcl.clearing(wx, wz)) then
                local y = height_at(wx, wz) + 1
                if chunk:get_block(x, y - 1, z) ~= air then
                    chunk:set_block(x, y, z, wood.jungle[1])
                    for dx = -1, 1 do
                        for dz = -1, 1 do
                            if chunk:get_block(x + dx, y, z + dz) == air then chunk:set_block(x + dx, y, z + dz, wood.jungle[2]) end
                        end
                    end
                    if chunk:get_block(x, y + 1, z) == air then chunk:set_block(x, y + 1, z, wood.jungle[2]) end
                end
            end
        end
    end

    -- huge mushrooms (a cap reaches 3 blocks out, so ones just outside the chunk count too)
    for tx = ox - 3, ox + 18 do
        for tz = oz - 3, oz + 18 do
            local roll = hash(tx, tz, 94)
            if roll < 0.009 then
                local b = biome_at(tx, tz)
                if (roll < 0.003 and b:find("^swamp") or roll < 0.009 and b == "mushroom_island" or roll < 0.006 and ROOFED[b])
                   and not tree_at(tx, tz) and height_at(tx, tz) >= SEA and not (mcl.clearing and mcl.clearing(tx, tz)) then
                    huge_mushroom_shape(tx, height_at(tx, tz), tz, hash(tx, tz, 95) < 0.5 and "brown" or "red",
                        -- (1.10) one in twelve is twice as tall
                        (4 + math.floor(hash(tx, tz, 96) * 3)) * (hash(tx, tz, 97) < 1 / 12 and 2 or 1), function(wx, y, wz, name)
                            local x, z = wx - ox, wz - oz
                            if x < 0 or x > 15 or z < 0 or z > 15 then return end
                            local at = chunk:get_block(x, y, z)
                            if at == air or leafy[at] or (name == "mushroom_stem" and wx == tx and wz == tz) then
                                chunk:set_block(x, y, z, id(name))
                            end
                        end)
                end
            end
        end
    end
    for _, decorate in ipairs(mcl.chunk_decorate or {}) do decorate(chunk, cx, cz, seed) end     -- (other mods' buryings)
end

-- for what builds on the land (mcl_structures)
mcl.terrain = { height = height_at, biome = biome_at, seed = function() return seed end }

-- The engine carves caves after this, with lava at the bottom. (1.7: fewer and less joined up)
if world and world.set_cave_settings then
    world.set_cave_settings{ lava_level = 10, cavern_size = 0.75, tunnel_frequency = 0.8 }
end

-- ---- the debug screen's extra lines, as 1.2.1 added them: lc (the highest filled section), then block, sky and raw light ----
local top_of, top_at = 0, nil
local function highest_section(x, z)
    local cx, cz = x // 16, z // 16
    local now = ui and ui.get_time and ui.get_time() or 0
    if top_at and top_at[1] == cx and top_at[2] == cz and now - top_at[3] < 1 then return top_of end
    top_at, top_of = { cx, cz, now }, 0
    for y = 255, 0, -1 do
        for dx = 0, 15 do
            for dz = 0, 15 do
                if engine.get_block_name(cx * 16 + dx, y, cz * 16 + dz) ~= "air" then
                    top_of = y - y % 16
                    return top_of
                end
            end
        end
    end
    return top_of
end
local more_lines = get_debug_lines
function get_debug_lines(x, y, z)
    local lines = more_lines and more_lines(x, y, z) or {}
    local sun, r, g, b = engine.get_light(x, y, z)
    lines[#lines + 1] = string.format("lc: %d  bl: %d  sl: %d  rl: %d",
        highest_section(x, z), math.max(r, g, b), sun, engine.get_light_level(x, y, z))
    return lines
end

-- the engine's debug screen asks for the biome by this name
if not get_biome then
    function get_biome(x, z)
        local dim = dimensions and dimensions.current and dimensions.current()
        if dim == "mcl:nether" then return "Nether" end
        if dim == "mcl:end" then
            if mcl.end_biome_at then local _, name = mcl.end_biome_at(x, z) return name end
            return "The End"
        end
        return BIOMES[biome_at(x, z)].name
    end
end

-- (1.13) under water the view is that sea's colour, fading to a darker one with distance
function get_water_color(x, z)
    local r, g, b = get_water_tint(x, z)
    r, g, b = r * 0.73, g * 0.73, b * 0.73
    return { r, g, b, r * 0.35, g * 0.35, b * 0.4 }
end

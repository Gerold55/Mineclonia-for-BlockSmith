-- Pillager outposts (1.14): a dark oak watchtower, pillagers about its foot led by a captain, an iron golem in a cage
-- beside it, and a chest at the top.
local S, terrain = mcl.structures, mcl.terrain
local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local SIZE, SEA = 512, 62
local LAND = { plains = true, desert = true, savanna = true, taiga = true, snowy_plains = true, sunflower_plains = true }

local function e(item, weight, lo, hi) return { item = item, weight = weight, count = lo and { lo, hi or lo } or nil } end
S.marks("pillager_outpost", {
    { rolls = 1, entries = { e("crossbow", 1) } },
    { rolls = { 2, 3 }, entries = { e("wheat", 7, 3, 5), e("potato", 5, 2, 5), e("carrot", 5, 3, 5) } },
    { rolls = { 1, 3 }, entries = { e("dark_oak_log", 1, 2, 3) } },
    { rolls = { 2, 3 }, entries = { e("experience_bottle", 6), e("arrow", 4, 2, 7), e("string", 4, 1, 6),
                                    e("iron_ingot", 3, 1, 3), e("enchanted_book", 1) } },
})

local sites, looking = {}, false
local function site(rx, rz)
    local key = terrain.seed() .. ":" .. rx .. "," .. rz
    if sites[key] ~= nil then return sites[key] or nil end
    local r = S.stream(rx, rz, 1140)
    sites[key] = false
    if r() > 0.6 then return nil end
    local flat = world_is_flat and world_is_flat()
    if flat then return nil end
    for _ = 1, 12 do
        local x, z = rx * SIZE + 48 + r(0, SIZE - 96), rz * SIZE + 48 + r(0, SIZE - 96)
        local biome = terrain.biome(x, z)
        if LAND[biome] then
            local low, high = 999, 0
            for dx = -12, 12, 6 do for dz = -12, 12, 6 do
                local h = terrain.height(x + dx, z + dz)
                low, high = min(low, h), max(high, h)
            end end
            local v = S.village_site(x // S.town, z // S.town)
            -- (not on top of another structure: theirs also say where no tree may grow)
            looking = true
            local taken = false
            for dx = -14, 14, 14 do for dz = -14, 14, 14 do taken = taken or mcl.clearing(x + dx, z + dz) end end
            looking = false
            if low > SEA and high - low <= 5 and not taken and not (v and abs(v[1] - x) < 96 and abs(v[2] - z) < 96) then
                sites[key] = { x, z }
                return sites[key]
            end
        end
    end
end

local function make(rx, rz)
    local s = site(rx, rz)
    if not s then return false end
    local x, z = s[1], s[2]
    local y = terrain.height(x, z)
    local P = S.plan()
    P.centre = { x, y + 1, z }
    local function ground(x1, z1, x2, z2, top)
        for gx = x1, x2 do for gz = z1, z2 do
            local h = terrain.height(gx, gz)
            if h < y then P.box(gx, h, gz, gx, y, gz, "dirt") end
            P.box(gx, y + 1, gz, gx, max(y + top, h + 3), gz, "air")
        end end
    end
    ground(x - 6, z - 6, x + 6, z + 6, 24)
    -- the foot: cobble walls with a doorway to the south, mossy here and there
    local function stone(px, py, pz) return S.hash(px, py, pz, 1141) < 0.3 and "mossy_cobble" or "cobble" end
    P.box(x - 3, y, z - 3, x + 3, y, z + 3, stone)
    P.box(x - 3, y + 1, z - 3, x + 3, y + 4, z + 3, stone)
    P.box(x - 2, y + 1, z - 2, x + 2, y + 4, z + 2, "air")
    P.box(x, y + 1, z + 3, x, y + 2, z + 3, "air")
    -- the shaft of dark oak, and floors
    P.box(x - 3, y + 5, z - 3, x + 3, y + 5, z + 3, "dark_oak_planks")
    P.box(x - 3, y + 6, z - 3, x + 3, y + 13, z + 3, "dark_oak_planks")
    P.box(x - 2, y + 6, z - 2, x + 2, y + 13, z + 2, "air")
    for _, dx in ipairs({ -3, 3 }) do
        for _, dz in ipairs({ -3, 3 }) do P.box(x + dx, y + 1, z + dz, x + dx, y + 18, z + dz, "dark_oak_log") end
    end
    for _, d in ipairs({ -3, 3 }) do                                    -- windows
        P.box(x - 1, y + 8, z + d, x + 1, y + 10, z + d, "air")
        P.box(x + d, y + 8, z - 1, x + d, y + 10, z + 1, "air")
    end
    -- the lookout: a wider floor, a rail, and a roof
    P.box(x - 5, y + 14, z - 5, x + 5, y + 14, z + 5, "dark_oak_planks")
    P.box(x - 5, y + 15, z - 5, x + 5, y + 15, z + 5, "dark_oak_fence")
    P.box(x - 4, y + 15, z - 4, x + 4, y + 17, z + 4, "air")
    for _, dx in ipairs({ -3, 3 }) do
        for _, dz in ipairs({ -3, 3 }) do P.box(x + dx, y + 15, z + dz, x + dx, y + 18, z + dz, "dark_oak_log") end
    end
    P.box(x - 4, y + 19, z - 4, x + 4, y + 19, z + 4, "dark_oak_planks")
    P.box(x - 2, y + 20, z - 2, x + 2, y + 20, z + 2, "dark_oak_planks")
    -- the ladder up the north wall, through every floor
    P.box(x, y + 1, z - 2, x, y + 14, z - 2, "ladder", { meta = 2 })
    P.box(x, y + 1, z - 3, x, y + 14, z - 3, "dark_oak_log")
    P.chest(x + 2, y + 15, z + 2, 0, "pillager_outpost")
    P.set(x - 2, y + 15, z - 2, "crafting_table")
    -- the cage
    local cx, cz = x + 9, z + 2
    ground(cx - 3, cz - 3, cx + 3, cz + 3, 8)
    P.box(cx - 2, y, cz - 2, cx + 2, y, cz + 2, "cobble")
    P.box(cx - 2, y + 1, cz - 2, cx + 2, y + 3, cz + 2, "dark_oak_fence")
    P.box(cx - 1, y + 1, cz - 1, cx + 1, y + 3, cz + 1, "air")
    P.box(cx - 2, y + 4, cz - 2, cx + 2, y + 4, cz + 2, "dark_oak_planks")
    P.set(cx, y, cz, "outpost_cage")
    P.set(x, y, z + 5, "outpost_ground")
    return P
end

S.add({ key = "outpost@", size = SIZE, reach = 16, make = make, names = { "pillager_outpost" },
    clearing = function(x, z)
        if looking then return false end
        local s = site(x // SIZE, z // SIZE)
        return s ~= nil and abs(x - s[1]) <= 16 and abs(z - s[2]) <= 16
    end })
mcl.structure_names = mcl.structure_names or {}
mcl.structure_names.pillager_outpost = true

-- the golem in the cage (once)
engine.register_block("outpost_cage", 1, 1, 1, "mcl_cobble.png", nil,
    { description = "Outpost cage floor", hardness = 2, drops = "cobble", in_creative = false })
engine.register_abm({ label = "outpost cages are filled", nodenames = { "outpost_cage" }, interval = 1, chance = 1,
    action = function(x, y, z)
        engine.set_block(x, y, z, "cobble")
        local g = entities.spawn("mcl:iron_golem", x + 0.5, y + 1, z + 0.5)
        if g then g:set_persistent(true) end
    end })

-- the ground before the door: while someone is near, a band of pillagers is kept up, the first of them the captain
engine.register_block("outpost_ground", 1, 1, 1, "mcl_cobble.png", nil,
    { description = "Outpost ground", hardness = 2, drops = "cobble", in_creative = false })
local first = {}
engine.register_abm({ label = "outposts keep their pillagers", nodenames = { "outpost_ground" }, interval = 8, chance = 1,
    action = function(x, y, z)
        local near = false
        for _, p in ipairs(entities.get_players()) do near = near or (p.x - x) ^ 2 + (p.z - z) ^ 2 < 72 * 72 end
        if not near or #entities.in_radius(x, y, z, 40, "mcl:pillager") >= 4 then return end
        local key = x .. "," .. z
        for _ = 1, 8 do
            local px, pz = x + math.random(-8, 8), z + math.random(1, 9)
            if engine.get_block_name(px, y + 1, pz) == "air" and engine.get_block_name(px, y + 2, pz) == "air"
               and engine.get_block_name(px, y, pz) ~= "air" then
                entities.spawn("mcl:pillager", px + 0.5, y + 1, pz + 0.5, { captain = not first[key] or nil })
                first[key] = true
                return
            end
        end
    end })

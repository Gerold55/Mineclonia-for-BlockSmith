-- The two switches on Create World: a bonus chest beside the world's spawn point, and a map for each player.
local floor = math.floor

loot.register("mcl:chests/bonus", { pools = {
    { rolls = 1, entries = { { item = "stone_axe", weight = 1 }, { item = "wooden_axe", weight = 3 } } },
    { rolls = 1, entries = { { item = "stone_pickaxe", weight = 1 }, { item = "wooden_pickaxe", weight = 3 } } },
    { rolls = 3, entries = { { item = "apple", weight = 5, count = { 1, 2 } }, { item = "bread", weight = 3, count = { 1, 2 } },
                             { item = "fish", weight = 3, count = { 1, 2 } } } },
    { rolls = 4, entries = { { item = "stick", weight = 10, count = { 1, 12 } }, { item = "planks", weight = 10, count = { 1, 12 } },
                             { item = "log", weight = 3, count = { 1, 3 } }, { item = "birch_log", weight = 3, count = { 1, 3 } },
                             { item = "spruce_log", weight = 3, count = { 1, 3 } },
                             { item = "acacia_log", weight = 3, count = { 1, 3 } },
                             { item = "jungle_log", weight = 3, count = { 1, 3 } }, { item = "dark_oak_log", weight = 3, count = { 1, 3 } } } },
} })

local OPEN = { air = true, tall_grass = true, fern = true, dead_bush = true, dandelion = true, poppy = true, snow_layer = true,
               double_grass = true, double_grass_upper = true, large_fern = true, large_fern_upper = true, allium = true,
               azure_bluet = true, oxeye_daisy = true, red_tulip = true, orange_tulip = true, white_tulip = true,
               pink_tulip = true, blue_orchid = true }
local function block(x, y, z) return engine.get_block_name(x, y, z) end

-- the ground at x, z near height y (where a chest can stand), or nil
local function ground(x, y, z)
    for gy = y + 4, y - 6, -1 do
        if gy > 0 and engine.is_opaque(x, gy, z) and OPEN[block(x, gy + 1, z)] then
            local name = block(x, gy, z)
            if not name:find("leaves") and not name:find("log$") then return gy + 1 end
        end
    end
end

local function place_chest()
    local sx, sz = (engine.get_storage("mcl:world_spawn") or ""):match("^(%S+) (%S+)$")
    if not sx then return false end
    local px, py, pz = engine.get_player_position()
    sx, sz, py = floor(tonumber(sx)), floor(tonumber(sz)), floor(py + 0.1)
    for r = 3, 8 do
        for _, o in ipairs({ { r, 0 }, { 0, r }, { -r, 0 }, { 0, -r }, { r, r }, { -r, r }, { r, -r }, { -r, -r } }) do
            local x, z = sx + o[1], sz + o[2]
            local y = ground(x, py - 1, z)
            if y then
                mcl.fill_loot_chest(x, y, z, 0, "mcl:chests/bonus")
                for _, t in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do       -- torches round it
                    local tx, tz = x + t[1], z + t[2]
                    if OPEN[block(tx, y, tz)] and engine.is_opaque(tx, y - 1, tz) then engine.set_block(tx, y, tz, "torch") end
                end
                engine.set_storage("mcl:bonus_chest_at", x .. " " .. y .. " " .. z)
                return true
            end
        end
    end
    return false
end

local function wants_map()
    if mcl.authority() then return engine.get_storage("world:starting_map") == "true" end
    return mcl.load("mcl:starting_map") == "true"            -- (the host says, when a player joins)
end

local timer, tries = 0, 0
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not mcl.playing() then return end
    timer = timer + (dt or 0)
    if timer < 0.5 then return end
    timer = 0
    local p = engine.get_player_state()
    if not p or not p.on_ground then return end
    if mcl.authority() and engine.get_storage("world:bonus_chest") == "true" and engine.get_storage("mcl:bonus_done") ~= "true"
        and tries < 20 then
        tries = tries + 1
        if place_chest() then engine.set_storage("mcl:bonus_done", "true") end
    end
    if wants_map() and mcl.load("mcl:got_map") ~= "true" then
        local x, _, z = engine.get_player_position()
        local meta = string.format("map=%d,%d,%d", floor(x), floor(z), math.random(1, 999999))
        if mcl.give("map", 1, meta) == 0 then mcl.save("mcl:got_map", "true") end
    end
end

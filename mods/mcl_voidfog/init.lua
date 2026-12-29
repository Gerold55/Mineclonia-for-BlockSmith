-- Void fog (Beta 1.8): near the bottom of the overworld the dark closes in, and grey specks hang in the air.
-- Daylight holds it off, so it is only felt down where the sky cannot reach. Torches do not help.
if not (fog and fog.set_veil and events) then return end

local shown = nil          -- how far the player can see at the moment (nil: no veil)
local speck = 0

local function clear() if shown then fog.clear_veil() shown = nil end end

-- how far to see, from the height and the daylight reaching the player (Minecraft's own sum)
local function reach(x, y, z)
    local sun = engine.get_light(math.floor(x), math.floor(y + 1.62), math.floor(z)) or 0
    local d = sun / 16 + (y + 4) / 32
    if d >= 1 then return nil end
    d = math.max(0, d)
    return math.max(5, 100 * d * d)
end

events.on("update", function(e)
    local dt = (type(e) == "table" and e.dt) or 0.05
    if not (mcl.playing() and engine.get_player_name) then clear() return end
    local dim = engine.get_player_dimension and engine.get_player_dimension(engine.get_player_name())
    if dim and dim ~= "overworld" and dim ~= "" then clear() return end
    if world_is_flat and world_is_flat() then clear() return end      -- (a flat world is all "near the bottom")
    local x, y, z = engine.get_player_position()
    if not x then clear() return end                   -- (a dedicated server has no player of its own)
    local want = reach(x, y, z)
    if not want and not shown then return end
    -- ease towards it, so stepping in and out of a shaft of light does not flicker
    local from = shown or 128
    shown = from + ((want or 128) - from) * math.min(1, dt * 2)
    if not want and shown > 110 then clear() return end
    fog.set_veil(shown * 0.15, shown, 0.0, 0.0, 0.0)          -- black: down here the sky is not what you see

    if not (particles and particles.spawn) or y > 20 then return end
    speck = speck + dt * 60
    while speck >= 1 do
        speck = speck - 1
        local px = x + (math.random() - 0.5) * 24
        local py = y + (math.random() - 0.3) * 10
        local pz = z + (math.random() - 0.5) * 24
        if py < 17 and py > 0 and engine.get_block_name(math.floor(px), math.floor(py), math.floor(pz)) == "air" then
            local g = 0.3 + math.random() * 0.25
            particles.spawn({ pos = { px, py, pz }, velocity = { 0, -0.05, 0 }, life = 0.5 + math.random(),
                size = 0.05, size_end = 0.02, collide = false, texture = "mcl_void_speck.png", color = { g, g, g } })
        end
    end
end)

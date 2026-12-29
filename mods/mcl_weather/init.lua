-- Weather, as in Minecraft (Java Edition): rain, snow where it is cold, and thunderstorms.
-- Rain and thunder run on timers of their own; a storm is both at once. The world's game decides the weather and
-- everyone is shown it. "/weather clear|rain|thunder [seconds]" sets it.
local floor = math.floor
local random = math.random
local KINDS = { clear = true, rain = true, thunder = true }
-- how long each stays off and on, seconds (Minecraft's: 10 to 150 minutes off; rain 10 to 20 on, thunder 3 to 13)
local OFF = { rain = { 600, 9000 }, thunder = { 600, 9000 } }
local ON = { rain = { 600, 1200 }, thunder = { 180, 780 } }

local world_state                    -- the world's game's own record: { rain = {on, left}, thunder = {on, left} }
local kind = "clear"
local level, storm = 0, 0            -- what this game shows: how far in the rain and the thunder have faded (0..1)
local fair                           -- the clouds as they were before any weather

local function span(t) return random(t[1], t[2]) end
local function current()
    local k = engine.get_shared and engine.get_shared("mcl_weather") or kind
    return KINDS[k] and k or "clear"
end
mcl.weather = current

local function save()
    local r, t = world_state.rain, world_state.thunder
    mcl.save("weather", string.format("v2 %d %d %d %d", r.on and 1 or 0, floor(r.left), t.on and 1 or 0, floor(t.left)))
end
local function publish()
    local k = not world_state.rain.on and "clear" or world_state.thunder.on and "thunder" or "rain"
    if k ~= kind or (engine.get_shared and engine.get_shared("mcl_weather") ~= k) then
        kind = k
        if engine.set_shared then engine.set_shared("mcl_weather", k) end
        save()
    end
end
local function load()
    world_state = { rain = { on = false, left = span(OFF.rain) }, thunder = { on = false, left = span(OFF.thunder) } }
    local text = tostring(mcl.load("weather") or "")
    local a, b, c, d = text:match("^v2 (%d) (%d+) (%d) (%d+)$")
    if a then
        world_state.rain = { on = a == "1", left = tonumber(b) }
        world_state.thunder = { on = c == "1", left = tonumber(d) }
    else                                              -- (a world saved before the two timers)
        local k, t = text:match("^(%a+) (%d+)$")
        if k == "rain" or k == "thunder" then
            world_state.rain = { on = true, left = tonumber(t) }
            if k == "thunder" then world_state.thunder = { on = true, left = tonumber(t) } end
        end
    end
    kind = ""
    publish()
end

function mcl.set_weather(k, seconds)
    if not KINDS[k] or not mcl.authority() then return end
    if not world_state then load() end
    local n = tonumber(seconds)
    n = n and math.max(1, math.min(1000000, floor(n))) or random(300, 900)
    world_state.rain = { on = k ~= "clear", left = n }
    world_state.thunder = { on = k == "thunder", left = n }
    publish()
    save()
end

local function tick_weather(dt)
    local cycle = engine.get_shared("gamerule.doWeatherCycle") ~= "false"      -- (1.11: off, it stays as it is)
    for name, w in pairs(cycle and world_state or {}) do
        w.left = w.left - dt
        if w.left <= 0 then
            w.on = not w.on
            w.left = span((w.on and ON or OFF)[name])
            save()
        end
    end
    publish()
end

local function is_cold(x, y, z)                       -- snow, not rain: cold biomes, and high up in the cool ones
    if is_snowy ~= nil and is_snowy(x, z) then return true end
    if not biome_at or y < 90 then return false end
    local biome = biome_at(x, z)
    local name = tostring(type(biome) == "table" and (biome.id or biome.name) or biome):lower()
    if name:find("mountain", 1, true) or name:find("extreme", 1, true) then return y >= 95 end
    if name:find("taiga", 1, true) then return y >= 125 end
    return false
end
local function dry(x, z) return is_dry ~= nil and is_dry(x, z) end   -- deserts: cloud, but nothing falls

-- the Nether and the End have no weather at all (rain in the End hurt the endermen)
local function no_weather() return (mcl.in_nether and mcl.in_nether()) or (mcl.in_end and mcl.in_end()) or false end

-- is rain (not snow) falling on this spot of the Overworld?
function mcl.raining_at(x, y, z)
    x, y, z = floor(x), floor(y), floor(z)
    return not no_weather() and current() ~= "clear" and not dry(x, z) and not is_cold(x, y, z) and engine.is_outdoors(x, y, z)
end

-- ---- what everyone sees ----
local looking, sound_left, splash_left = nil, 0, 0

local function greyed(c, f)
    if type(c) ~= "table" then return { f, f, f } end
    return { (c[1] or c.r or 1) * f, (c[2] or c.g or 1) * f, (c[3] or c.b or 1) * f }
end
local function copy(t, f)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    out.color, out.night_color = greyed(t.color, f), greyed(t.night_color, f)
    return out
end
-- Minecraft's clouds are at y 192 (today's Java; it was 128 before 1.18) and stay there whatever the weather does
local CLOUD_Y = 192
if clouds and clouds.register_look then
    for _, name in ipairs(clouds.looks() or {}) do
        local each = clouds.get_look(name)
        if each then               -- (a server with no sky to draw has nothing to move)
            each.height = CLOUD_Y
            clouds.register_look(name, each)
        end
    end
    clouds.set_height(CLOUD_Y)
end
-- the same clouds, turned grey (rain) and dark (thunder), as Minecraft's are
local function look(k)
    if not (clouds and clouds.set_weather) then return end
    if not fair then
        fair = clouds.get()
        if fair then fair.height = CLOUD_Y end
        clouds.register_look("mcl_fair", fair)
        clouds.register_look("mcl_rain", copy(fair, 0.62))
        clouds.register_look("mcl_thunder", copy(fair, 0.18))
    end
    local name = k == "clear" and "mcl_fair" or k == "thunder" and "mcl_thunder" or "mcl_rain"
    if name ~= looking then
        clouds.set_weather(name, looking and 5 or 0)
        looking = name
    end
end

local function quiet_sky()
    sky.set_precipitation({ intensity = 0 })
    sky.set_light(1)
    sky.set_sky_tint(0, 0, 0, 0)
    if sky.set_celestial then sky.set_celestial(1) end
    if sky.set_rain_intensity then sky.set_rain_intensity(0) end
end

local function column(x, z, y)
    if dry(x, z) then return nil end
    return is_cold(x, y, z) and "snow" or "rain"
end

-- drops bursting where the rain lands, round the player
local function splashes(x, y, z, amount)
    if not (particles and particles.spawn) then return end
    for _ = 1, floor(amount * 45) do
        local px, pz = x + random() * 16 - 8, z + random() * 16 - 8
        local bx, bz = floor(px), floor(pz)
        if not dry(bx, bz) then
            for h = floor(y) + 6, floor(y) - 8, -1 do
                local name = engine.get_block_name(bx, h, bz)
                if name ~= "air" then
                    if name ~= "lava" and not is_cold(bx, h, bz) and engine.is_outdoors(bx, h + 1, bz) then
                        particles.spawn({ pos = { px, h + 1.06, pz }, texture = "mcl_rain_splash.png", life = 0.3,
                            size = 0.16, velocity = { 0, 0.7, 0 }, gravity = 6 })
                    end
                    break
                end
            end
        end
    end
end

local quiet = true
local function show(dt)
    local k = current()
    if no_weather() then                      -- no weather there
        if not quiet then quiet_sky(); quiet, looking = true, nil end
        level, storm = 0, 0
        return
    end
    local function toward(v, want) return v + math.max(-dt / 5, math.min(dt / 5, want - v)) end
    level = toward(level, k == "clear" and 0 or 1)
    storm = toward(storm, k == "thunder" and 1 or 0)
    local x, y, z = engine.get_player_position()
    if not x then return end                           -- (a dedicated server has no player of its own)
    if level <= 0 and storm <= 0 then
        if not quiet then quiet_sky(); quiet = true end
        if looking and looking ~= "mcl_fair" then look("clear") end
        return
    end
    quiet = false
    look(k)
    -- (like Java: a sheet of falling rain or snow standing in every column near you, not separate drops)
    sky.set_precipitation({ type = "rain", intensity = level, radius = 14, max_particles = 4500, fall_speed = 18,
        sheets = true, tile = 4, texture = "mcl_rain_sheet.png", color = { 1, 1, 1, 0.9 },
        other = { type = "snow", streaks = false, fall_speed = 1.6, size = 0.07, sway = 0.6, radius = 14,
                  sheets = true, tile = 4, texture = "mcl_snow_sheet.png", color = { 1, 1, 1, 0.9 } },
        column = column })
    sky.set_light(1 - 0.25 * level - 0.17 * storm)
    -- the sky greys (Minecraft's colours), and darkens further in a storm; it stays dark at night
    local day = math.max(0.04, math.min(1, -math.sin(2 * math.pi * sky.get_time()) * 2 + 0.5))
    local a1, a2 = 0.75 * level, 0.75 * storm
    local a = 1 - (1 - a1) * (1 - a2)
    if a > 0 then
        local grey = (0.39 * a1 * (1 - a2) + 0.09 * a2) / a * day
        sky.set_sky_tint(grey, grey, grey * 1.07, a / 1.6)
    end
    if sky.set_celestial then sky.set_celestial(1 - level) end
    local snow_here = is_cold(floor(x), floor(y), floor(z))
    local dry_here = dry(floor(x), floor(z))
    if sky.set_rain_intensity then sky.set_rain_intensity((snow_here or dry_here) and 0 or level) end

    if not (snow_here or dry_here) then
        splash_left = splash_left - dt
        if splash_left <= 0 then splash_left = 0.1; splashes(x, y, z, level) end
    end
    -- the hiss of the rain: quieter under a roof
    sound_left = sound_left - dt
    if sound_left <= 0 then
        sound_left = 1
        if not snow_here and not dry_here and sound and sound.exists("weather_rain") and not (mcl.rain_sound and sound.is_playing(mcl.rain_sound)) then
            local under = not engine.is_outdoors(floor(x), floor(y) + 2, floor(z))
            mcl.rain_sound = sound.play("weather_rain", { gain = (under and 0.4 or 1) * level, group = "ambient" })
        end
    end
end

-- ---- (1.7) the dust a long fall throws up: wider and thicker the further it was, of the ground landed on ----
function mcl.game_cmd.fall_dust(x, y, z, fell, block)
    if not (particles and particles.spawn) then return end
    local r = math.min(2.2, 0.35 + fell * 0.09)
    for i = 1, math.min(90, floor(fell * 6)) do
        local a = (i + math.random()) * 2.39996
        local out = 1 + math.random() * 1.5
        particles.spawn{ pos = { x + math.cos(a) * r, y + 0.1, z + math.sin(a) * r }, block = block,
            velocity = { math.cos(a) * out, 1 + math.random() * 2, math.sin(a) * out }, gravity = 14,
            life = 0.5 + math.random() * 0.5, size = 0.09 + math.random() * 0.06 }
    end
end
function mcl.fall_dust(x, y, z, fell)
    local block = engine.get_block_name(floor(x), floor(y - 0.1), floor(z))
    if block == "air" or block == "water" or block == "flowing_water" then return end
    mcl.tell_all("fall_dust", x, y, z, fell, block)
    mcl.game_cmd.fall_dust(x, y, z, fell, block)
end
function mcl.world_cmd.fall_dust(who, x, y, z, fell)
    if type(fell) == "number" and mcl.near(who, x, y, z) then mcl.fall_dust(x, y, z, math.min(fell, 100)) end
end

-- ---- lightning ----
-- one bolt, seen and heard by this player (and hurting them if they stood under it)
function mcl.game_cmd.bolt(x, y, z)
    if no_weather() then return end
    if sky.lightning_bolt then sky.lightning_bolt(x, z) end
    local px, py, pz = engine.get_player_position()
    local d = math.sqrt((px - x) ^ 2 + (pz - z) ^ 2)
    if sky.flash then sky.flash(math.max(0.25, 1 - d / 100), 0.4) end
    -- (thunder is heard everywhere; the crack of the strike itself only nearby)
    if sound and sound.exists("lightning_thunder") then
        sound.play("lightning_thunder", { gain = 1, pitch = 0.8 + random() * 0.2, group = "ambient" })
    end
    if d < 32 and sound and sound.exists("tnt_explode") then
        sound.play("tnt_explode", { gain = math.max(0.1, 1 - d / 32), pitch = 0.5 + random() * 0.2, group = "ambient" })
    end
    if d < 3 and math.abs(py - y) < 6 and mcl.damage then mcl.damage(5, "You were struck by lightning") end
end

function mcl.strike(x, y, z)            -- the world's game: a bolt hits the ground at x, y, z
    mcl.tell_all("bolt", x, y, z)
    mcl.game_cmd.bolt(x, y, z)
    for _, e in ipairs(entities.in_radius(x, y, z, 3.5)) do
        if e.name == "mcl:pig" then
            local ex, ey, ez = e:get_pos()
            e:remove()
            entities.spawn("mcl:zombie_pigman", ex, ey, ez)
        elseif e.name == "mcl:villager" then                  -- (1.8)
            local ex, ey, ez = e:get_pos()
            e:remove()
            local witch = entities.spawn("mcl:witch", ex, ey, ez)
            if witch and witch.set_persistent then witch:set_persistent(true) end     -- (1.16)
            if witch and witch.set_persistent then witch:set_persistent(true) end
        elseif e.name == "mcl:creeper" then
            e.charged = true                                   -- it goes off much harder
        elseif e.damage and not e.name:find("minecart") and e.name ~= "mcl:boat" and e.name ~= "mcl:framed"
               and e.name ~= "mcl:painting" then                 -- (1.9: hanging things are left be)
            e:damage(5)
            if mcl.set_alight then mcl.set_alight(e.id, 8) end
        end
    end
    local bx, by, bz = floor(x), floor(y), floor(z)
    local function burn(px, py, pz)
        if engine.get_block_name(px, py, pz) == "air" and engine.is_opaque(px, py - 1, pz) then
            engine.set_block(px, py, pz, "fire")
        end
    end
    burn(bx, by, bz)
    for _ = 1, 4 do burn(bx + random(-1, 1), by + random(-1, 1), bz + random(-1, 1)) end
end

-- the highest thing in a column near height y, or nil
local function ground(x, y, z)
    for h = floor(y) + 40, floor(y) - 30, -1 do
        local name = engine.get_block_name(x, h, z)
        if name ~= "air" then return h, name end
    end
end

-- Minecraft strikes about once in 17 seconds round a player, at random; a living thing close by under the open
-- sky draws the bolt to itself
local next_bolt = 8
local function lightning(dt)
    next_bolt = next_bolt - dt
    if next_bolt > 0 then return end
    next_bolt = math.max(1, -17 * math.log(1 - random() * 0.999))
    local players = entities.get_players()
    local p = players[random(math.max(1, #players))]
    if not p then return end
    local x, z = floor(p.x + random(-64, 64)), floor(p.z + random(-64, 64))
    local h = ground(x, p.y, z)
    if not h or dry(x, z) or is_cold(x, h, z) then return end
    for _, e in ipairs(entities.in_radius(x + 0.5, h + 1, z + 0.5, 4)) do
        local ex, ey, ez = e:get_pos()
        if ex and e.damage and engine.is_outdoors(floor(ex), floor(ey) + 1, floor(ez)) then
            return mcl.strike(ex, ey, ez)
        end
    end
    mcl.strike(x + 0.5, h + 1, z + 0.5)
end

-- ---- water freezes in the cold whatever the weather; snow settles only while it falls ----
local settle = 0
local function lit(x, y, z)                           -- a torch or lava close by keeps it from freezing
    local _, r, g, b = engine.get_light(x, y, z)
    return math.max(r or 0, g or 0, b or 0) >= 10
end
local function open_edge(x, y, z)                     -- ice grows in from the shore, as in Minecraft
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        if engine.get_block_name(x + d[1], y, z + d[2]) ~= "water" then return true end
    end
    return false
end
local function cold_ground(dt, snowing)
    settle = settle - dt
    if settle > 0 then return end
    settle = 0.25
    for _, p in ipairs(entities.get_players()) do
        for _ = 1, 2 do
            local x, z = floor(p.x + random(-24, 24)), floor(p.z + random(-24, 24))
            local h, name = ground(x, p.y, z)
            if h and is_cold(x, h, z) and not lit(x, h + 1, z) then
                if name == "water" then
                    if open_edge(x, h, z) then engine.set_block(x, h, z, "ice") end
                elseif snowing and name ~= "ice" and name ~= "snow_layer" and engine.is_opaque(x, h, z) then
                    engine.set_block(x, h + 1, z, "snow_layer")
                end
            end
        end
    end
end

-- ---- wolves shake themselves dry when they come out of the wet ----
function mcl.game_cmd.shake(x, y, z)
    if not (particles and particles.spawn) then return end
    for _ = 1, 24 do
        local a = random() * 6.2832
        particles.spawn({ pos = { x, y + 0.5, z }, texture = "mcl_rain_splash.png", life = 0.35, size = 0.1,
            velocity = { math.cos(a) * 2, random() * 2, math.sin(a) * 2 }, gravity = 12 })
    end
end
local wet_wolves, wolf_check = {}, 0
local function wolves(dt)
    wolf_check = wolf_check - dt
    if wolf_check > 0 then return end
    wolf_check = 0.5
    for _, p in ipairs(entities.get_players()) do
        for _, w in ipairs(entities.in_radius(p.x, p.y, p.z, 48, "mcl:wolf")) do
            local x, y, z = w:get_pos()
            local at = engine.get_block_name(floor(x), floor(y + 0.1), floor(z))
            local wet = at == "water" or at == "flowing_water" or mcl.raining_at(x, y + 1, z)
            if wet_wolves[w.id] and not wet then
                mcl.tell_all("shake", x, y, z)
                mcl.game_cmd.shake(x, y, z)
            end
            wet_wolves[w.id] = wet or nil
        end
    end
end

-- rain puts fires out
engine.register_abm({ label = "rain puts out fire", nodenames = { "fire" }, interval = 2, chance = 2,
    action = function(x, y, z)
        -- (1.9: only sometimes, and never on what burns for ever)
        local under = engine.get_block_name(x, y - 1, z)
        if under ~= "netherrack" and under ~= "magma_block" and mcl.raining_at(x, y, z) and math.random() < 0.45 then
            engine.set_block(x, y, z, "air")
        end
    end })

-- sleeping clears the sky
local sleep = mcl.world_cmd.sleep
function mcl.world_cmd.sleep(who, ...)
    if current() ~= "clear" then mcl.set_weather("clear", random(600, 9000)) end
    return sleep(who, ...)
end

-- ---- /weather ----
function mcl.world_cmd.weather(who, k, seconds)
    if KINDS[k] and (mcl.mine(who) or mcl.player_creative(who)) then mcl.set_weather(k, seconds) end
end
if chat and chat.register_command and events and events.on then
    chat.register_command("weather", "/weather <clear|rain|thunder> [seconds]", "Changes the weather")
    events.on("chat_command", function(e)
        local word, rest, seconds = tostring(e and e.text or ""):gsub("^/", ""):match("^(%S+)%s*(%S*)%s*(%S*)")
        if word ~= "weather" then return end
        if e.handle then e:handle() end
        local say = e.reply or function(t) chat.send(t, 1, 1, 0.6) end
        if not KINDS[rest] then say("Use /weather clear, /weather rain or /weather thunder, with the seconds it lasts if you like"); return end
        if not mcl.authority() and not engine.is_creative() then say("Only the host, or someone in creative, can change the weather"); return end
        mcl.ask_world("weather", rest, tonumber(seconds))
        say("Weather: " .. rest)
    end)
end

-- (1.7) the fog keeps to the far quarter of the view
if fog and fog.set_relative then fog.set_relative(0.75, 1.0) end

-- the sky's light drops under rain and further in a storm (crops, sensors); in a storm monsters come out by day
local function darkness(n) if entities.set_sky_darkness then entities.set_sky_darkness(n) end end

local was_playing = false
local previous_update = on_update
function on_update(dt, ...)
    if mcl.playing() then
        local step = math.min(dt, 0.25)
        if not was_playing then was_playing, world_state, looking, fair, level, storm, quiet = true, nil, nil, nil, 0, 0, true end
        if mcl.authority() and not (engine.is_paused and engine.is_paused()) then
            if not world_state then load() end
            tick_weather(step)
            if not no_weather() then
                cold_ground(step, current() ~= "clear")
                wolves(step)
                if current() == "thunder" then lightning(step) end
            end
        end
        if mcl.authority() then darkness(current() == "thunder" and 10 or current() == "rain" and 3 or 0) end
        if engine.get_player_name() ~= "" then show(step) end
    elseif was_playing then
        was_playing = false
        darkness(0)
    end
    if previous_update then return previous_update(dt, ...) end
end

-- The way to the End and what waits there: eyes of ender, the portal frames in a stronghold, the portal,
-- the island in the dark, the end crystals and the Ender Dragon.

local END = "mcl:end"
local floor, sqrt, abs, max, min, random = math.floor, math.sqrt, math.abs, math.max, math.min, math.random
local pi, cos, sin = math.pi, math.cos, math.sin

local SURFACE = 62                          -- the top of the island (before its bumps)
local ARRIVE = { x = 100, y = 63, z = 0 }   -- the obsidian platform you land on

-- ---- blocks and the eye ----
local function frame(name, eye)
    engine.register_block(name, 1, 1, 1, "mcl_end_portal_frame_side.png", nil, {
        description = "End Portal Frame", model = "models/mcl_" .. name .. ".json", hardness = -1,
        transparent = true, waterloggable = false, light = eye and 2 or 1, pick = "end_portal_frame",
        drops = "", in_creative = not eye,
        selection_box = { 0, 0, 0, 1, 0.8125, 1 }, collision_box = true, collision_height = 0.8125,
    })
end
frame("end_portal_frame", false)
frame("end_portal_frame_eye", true)
engine.register_block("end_portal", 1, 1, 1, "mcl_end_portal.png", nil, {
    description = "End Portal", model = "models/mcl_end_portal.json", transparent = true, walkable = false,
    selectable = false, drops = "", in_creative = false, light = 15, hardness = -1, waterloggable = false,
    animation = 0.1,          -- the stars drift
})

mcl.item("ender_eye", "Eye of Ender")
mcl.shapeless("ender_eye", 1, { "ender_pearl", "blaze_powder" })
if mcl.creative_add then
    mcl.creative_add("Miscellaneous", { "ender_eye" })
    mcl.creative_add("Building Blocks", { "end_portal_frame" })
end

particles.register("mcl:ender_dust", { texture = "mcl_portal_particle_3.png", life = 0.9, size = 0.12,
    size_end = 0.02, glow = true, collide = false, gravity = 0.6, color = { 0.4, 1.0, 0.7 } })
particles.register("mcl:crystal_beam", { texture = "mcl_portal_particle_3.png", life = 0.55, size = 0.22,
    size_end = 0.08, glow = true, collide = false, gravity = 0, color = { 1.0, 0.75, 1.0 } })

engine.register_block("end_fire", 1, 1, 1, "mcl_fire_0.png", nil, {
    description = "Crystal Fire", pattern = "plantlike", walkable = false, selectable = false, transparent = true,
    cutout = true, hardness = 0, drops = "", light = 15, light_color = "#ffb060",
    animation = { frame_time = 0.08 }, in_creative = false,
})

particles.register("mcl:dragon_breath", { texture = "mcl_portal_particle_3.png", life = 1.6, size = 0.22, size_end = 0.12,
    glow = true, collide = true, gravity = 1.2 })

local function now_dimension() return dimensions.current() end

-- ---- the island ----
local function hash(x, z, s)
    local h = (x * 374761393 + z * 668265263 + s * 1442695041) & 0xffffffff
    h = ((h ~ (h >> 13)) * 1274126177) & 0xffffffff
    return ((h ~ (h >> 16)) & 0xffffff) / 0x1000000
end
local function smooth(x, z, scale, s)
    local fx, fz = x / scale, z / scale
    local ix, iz = floor(fx), floor(fz)
    local tx, tz = fx - ix, fz - iz
    tx, tz = tx * tx * (3 - 2 * tx), tz * tz * (3 - 2 * tz)
    local a, b = hash(ix, iz, s), hash(ix + 1, iz, s)
    local c, d = hash(ix, iz + 1, s), hash(ix + 1, iz + 1, s)
    return (a + (b - a) * tx) * (1 - tz) + (c + (d - c) * tx) * tz
end

-- ten obsidian pillars in a ring, of different heights
local PILLARS = {}
for i = 0, 9 do
    local a = i * pi / 5
    local step = (i * 7) % 10
    PILLARS[#PILLARS + 1] = { x = floor(cos(a) * 43 + 0.5), z = floor(sin(a) * 43 + 0.5),
                              r = 2 + (step % 3 == 0 and 1 or 0), top = SURFACE + 14 + step * 3 }
end

local function column(wx, wz)
    local d = sqrt(wx * wx + wz * wz)
    local edge = 78 + (smooth(wx, wz, 13, 41) - 0.5) * 16
    if d >= edge then return end
    local top = SURFACE + floor(smooth(wx, wz, 17, 42) * 3 + 0.2) - 1
    if d < 6 then top = SURFACE end
    local depth = min(26, floor((edge - d) * 0.45) + 2) + floor(smooth(wx, wz, 7, 43) * 5)
    return top, top - depth
end

mcl.end_generators = {}
local function generate(chunk, cx, cz)
    local ox, oz = cx * 16, cz * 16
    for _, more in ipairs(mcl.end_generators) do more(chunk, cx, cz) end     -- (1.9: the outer islands)
    if ox > 140 or oz > 100 or ox < -116 or oz < -116 then return end     -- the void all round
    local id = engine.get_block_id
    local stone, obsidian, bedrock, bars, fire = id("end_stone"), id("obsidian"), id("bedrock"), id("iron_bars"), id("end_fire")
    for x = 0, 15 do
        for z = 0, 15 do
            local wx, wz = ox + x, oz + z
            local top, bottom = column(wx, wz)
            if top then
                for y = max(1, bottom), top do chunk:set_block(x, y, z, stone) end
            end
            for _, p in ipairs(PILLARS) do
                local dx, dz = wx - p.x, wz - p.z
                local out = max(abs(dx), abs(dz))
                if dx * dx + dz * dz <= p.r * p.r + 1 then
                    for y = SURFACE - 4, p.top do chunk:set_block(x, y, z, obsidian) end
                    if dx == 0 and dz == 0 then chunk:set_block(x, p.top, z, bedrock) end
                end
                if dx == 0 and dz == 0 then chunk:set_block(x, p.top + 1, z, fire) end
                if out <= 2 then              -- an iron cage round the crystal: bars on four sides and over it
                    chunk:set_block(x, p.top, z, (dx == 0 and dz == 0) and bedrock or obsidian)
                    if out == 2 then for y = p.top + 1, p.top + 3 do chunk:set_block(x, y, z, bars) end end
                    chunk:set_block(x, p.top + 4, z, bars)
                end
            end
            if abs(wx - ARRIVE.x) <= 2 and abs(wz - ARRIVE.z) <= 2 then
                chunk:set_block(x, ARRIVE.y, z, obsidian)
            end
        end
    end
end

dimensions.register(END, {
    generate_chunk = generate,
    has_skylight = false, natural = false, bed_works = false, ambient_light = 0.72,
    effects = "end", sky_color = "#0a0432", fog_color = "#0d0838", terrain_version = 3,
    sky = { sky = true },                     -- (so the starry picture is drawn; no sun, moon or clouds)
    spawn = { x = ARRIVE.x + 0.5, y = ARRIVE.y + 1.1, z = ARRIVE.z + 0.5 }, respawn = "overworld",
    unload_after = 30,
})
function mcl.in_end() return now_dimension() == END end

-- endermen live there
entities.register_spawn({ name = "mcl:enderman", on = { "end_stone" }, max_light = 15, when = "any",
    chance = 0.5, group = { 1, 3 }, max_nearby = 8, dimensions = { END } })

-- =========================================================================================================
-- THE EYE OF ENDER
-- =========================================================================================================
-- the twelve places of a ring, round the middle of the portal
local RING = {}
for i = -1, 1 do
    RING[#RING + 1] = { -2, i }; RING[#RING + 1] = { 2, i }
    RING[#RING + 1] = { i, -2 }; RING[#RING + 1] = { i, 2 }
end

local function open_portal(x, y, z)          -- (x, y, z = the frame just filled)
    for _, o in ipairs(RING) do
        local cx, cz = x - o[1], z - o[2]
        local full = true
        for _, p in ipairs(RING) do
            if engine.get_block_name(cx + p[1], y, cz + p[2]) ~= "end_portal_frame_eye" then full = false break end
        end
        if full then
            for dx = -1, 1 do for dz = -1, 1 do engine.set_block(cx + dx, y, cz + dz, "end_portal") end end
            mcl.sound("mcl_portals_open_end_portal", { cx + 0.5, y + 0.5, cz + 0.5 }, 1.0)
            return true
        end
    end
    return false
end

function mcl.world_cmd.eye_frame(who, x, y, z)
    if not (x and y and z) then return end
    dimensions.run_in(engine.get_player_dimension and engine.get_player_dimension(who) or "overworld", function()
        if not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
        if engine.get_block_name(x, y, z) ~= "end_portal_frame" then return end
        engine.set_block(x, y, z, "end_portal_frame_eye")
        mcl.sound("mcl_portals_place_frame_eye_" .. random(3), { x + 0.5, y + 1, z + 0.5 }, 0.9)
        particles.emit("mcl:ender_dust", { pos = { x + 0.5, y + 1.1, z + 0.5 }, amount = 14, spread = 0.3,
                                          velocity_spread = 0.5, dimension = dimensions.current() })
        open_portal(x, y, z)
    end)
end

function mcl.world_cmd.eye_throw(who)
    if engine.get_player_dimension and engine.get_player_dimension(who) ~= "overworld" then return end
    local px, py, pz = mcl.player_pos(who)
    if not px then return end
    local tx, tz = mcl.locate_structure("stronghold", floor(px), floor(pz))
    if not tx then return end
    entities.spawn("mcl:eye_of_ender", px, py + 1.5, pz, { tx, tz })
    mcl.sound("mcl_made_eye_throw", { px, py + 1.5, pz }, 0.8)
end

entities.register("mcl:eye_of_ender", {
    hitbox = { 0.25, 0.25 }, health = 1000, gravity = false, collides = false, knockback = false, solid = false,
    despawn = true, model = "mcl_eye_ball.geo.json", texture = "mcl_ball_eye.png",
    on_punch = function() return true end,
    on_spawn = function(self, v)
        self.life = 0
        if type(v) == "table" then self.tx, self.tz = v[1], v[2] end
    end,
    on_step = function(self, dt)
        if not self.tx then self:remove() return end
        self.life = self.life + dt
        local x, y, z = self:get_pos()
        local dx, dz = self.tx - x, self.tz - z
        local far = sqrt(dx * dx + dz * dz)
        if self.life < 2.2 then
            local speed = min(7, far * 2)                        -- (over the stronghold it sinks into the ground)
            local vy = far < 10 and -1.5 or 2.6 * (1 - self.life / 2.6)
            self:set_velocity(dx / max(far, 0.1) * speed, vy, dz / max(far, 0.1) * speed)
        else
            self:set_velocity(0, sin(self.life * 6) * 0.4, 0)    -- hangs a moment, then drops
        end
        self.dust = (self.dust or 0) - dt
        if self.dust <= 0 then
            self.dust = 0.07
            particles.emit("mcl:ender_dust", { pos = { x, y, z }, amount = 2, spread = 0.15, velocity_spread = 0.2 })
        end
        if self.life >= 3.4 then
            if random(5) == 1 then                               -- one in five shatters
                mcl.sound("mcl_made_eye_break", { x, y, z }, 0.9)
                particles.emit("mcl:ender_dust", { pos = { x, y, z }, amount = 26, spread = 0.2, velocity_spread = 2 })
            else
                engine.drop_item("ender_eye", 1, x, y, z)
                mcl.sound("mcl_made_eye_pop", { x, y, z }, 0.8)
            end
            self:remove()
        end
    end,
})

engine.register_item_use("ender_eye", function(pointed)
    if pointed.repeat_click then return true end
    local u = pointed.under
    if u and u.name == "end_portal_frame" then mcl.ask_world("eye_frame", u.x, u.y, u.z)
    elseif u and u.name == "end_portal_frame_eye" then return true
    elseif now_dimension() == "overworld" then mcl.ask_world("eye_throw")
    else return true end
    engine.swing_hand()
    if not engine.is_creative() then
        local slot = hotbar.get_active_slot()
        local _, count = hotbar.get_slot(slot)
        if count > 1 then hotbar.set_slot(slot, "ender_eye", count - 1) else hotbar.set_slot(slot, "air", 0) end
    end
    return true
end)

-- =========================================================================================================
-- THROUGH THE PORTAL
-- =========================================================================================================
local clock_now = 0
local travelled = {}          -- who -> when they last went through

function mcl.world_cmd.end_travel(who)
    if clock_now - (travelled[who] or -10) < 3 then return end
    local from = engine.get_player_dimension(who) or "overworld"
    local inside = dimensions.run_in(from, function()
        local x, y, z = mcl.player_pos(who)
        if not x then return false end
        for _, o in ipairs({ -0.4, 0.1, 0.9 }) do
            if engine.get_block_name(floor(x), floor(y + o), floor(z)) == "end_portal" then return true end
        end
        return false
    end)
    if not inside then return end
    travelled[who] = clock_now
    if from == END then
        local x, y, z
        if mcl.mine(who) then x, y, z = mcl.load("mcl:spawn"):match("^(%S+) (%S+) (%S+)")
        else x, y, z = (engine.get_storage("guest:" .. who .. ":mcl:spawn") or ""):match("^(%S+) (%S+) (%S+)") end
        if x then x, y, z = tonumber(x), tonumber(y), tonumber(z)
        else
            dimensions.load_area("overworld", 0, 0, 8)
            x, y, z = 0.5, 90, 0.5
            dimensions.run_in("overworld", function()
                for h = 200, 1, -1 do
                    if engine.get_block_name(0, h, 0) ~= "air" then y = h + 1.05 break end
                end
            end)
        end
        engine.set_player_dimension(who, "overworld", x, y, z)
    else
        dimensions.load_area(END, ARRIVE.x, ARRIVE.z, 24)
        dimensions.run_in(END, function()
            for dx = -2, 2 do for dz = -2, 2 do
                engine.set_block(ARRIVE.x + dx, ARRIVE.y, ARRIVE.z + dz, "obsidian")
                for dy = 1, 3 do engine.set_block(ARRIVE.x + dx, ARRIVE.y + dy, ARRIVE.z + dz, "air") end
            end end
        end)
        engine.set_player_dimension(who, END, ARRIVE.x + 0.5, ARRIVE.y + 1.1, ARRIVE.z + 0.5)
    end
end

-- in each player's own game: stepping into a portal, and falling out of the world
local asked, void_time = 0, 0
local function watch(dt)
    local x, y, z = engine.get_player_position()
    if not x then return end
    asked = asked - dt
    if asked <= 0 then
        for _, o in ipairs({ 0.1, 0.9 }) do
            if engine.get_block_name(floor(x), floor(y + o), floor(z)) == "end_portal" then
                asked = 1.5
                mcl.ask_world("end_travel")
                break
            end
        end
    end
    if now_dimension() == END and y < -12 then
        void_time = void_time - dt
        if void_time <= 0 then void_time = 0.5; mcl.damage(4, "You fell out of the world") end
    end
end

-- =========================================================================================================
-- END CRYSTALS
-- =========================================================================================================
local hurt_dragon

entities.register("mcl:end_crystal", {
    hitbox = { 2, 2 }, health = 1, scale = 2, gravity = false, knockback = false, despawn = false, portals = false,
    model = "end_crystal.geo.json", texture = "mcl_end_crystal.png", animations = "end_crystal.animation.json",
    on_step = function(self) self:set_animation("spin") end,
    on_death = function(self)
        if self.blown then return end                -- its own blast reaches it too
        self.blown = true
        local x, y, z = self:get_pos()
        explosions.explode(x, y + 0.8, z, { power = 4, source = "an end crystal" })
        for i, p in ipairs(PILLARS) do
            if abs(p.x + 0.5 - x) < 2 and abs(p.z + 0.5 - z) < 2 then
                mcl.save("mcl:end_broken", mcl.load("mcl:end_broken") .. "," .. i .. ",")
            end
        end
        hurt_dragon(x, y, z)
    end,
})

-- =========================================================================================================
-- THE ENDER DRAGON
-- =========================================================================================================
local HEALTH, REACH = 200, 48
local function dragon_dead() return mcl.load("mcl:dragon") == "dead" end

hurt_dragon = function(x, y, z)          -- a crystal blowing up close to it hurts it badly
    for _, d in ipairs(entities.in_radius(x, y, z, REACH + 4, "mcl:dragon")) do
        if d.healing_from and abs(d.healing_from[1] - x) < 1 and abs(d.healing_from[3] - z) < 1 then
            d.healing_from = nil
            d:damage(10)
            if d.state == "holding" then                       -- and it turns on whoever is about
                local best, far = nil, 90
                for _, p in ipairs(entities.get_players()) do
                    local at = sqrt((p.x - x) ^ 2 + (p.z - z) ^ 2)
                    if at < far then best, far = p.name, at end
                end
                if best then d.state, d.timer, d.prey = "strafe", 14, best end
            end
        end
    end
end

local function players_here()
    local out = {}
    for _, p in ipairs(entities.get_players()) do
        if (engine.get_player_dimension(p.name) or "overworld") == END then out[#out + 1] = p end
    end
    return out
end

-- the four torches hang on the pillar
local function hang_torch(x, y, z)
    engine.set_block_meta(x, y, z, "torch_wall", x == 1 and 1 or x == -1 and 3 or z == 1 and 2 or 0)
end
local function fountain(open)          -- the bedrock bowl in the middle; open: the way home, and the egg
    local y = SURFACE + 1
    for dx = -3, 3 do
        for dz = -3, 3 do
            local d = sqrt(dx * dx + dz * dz)
            if d <= 3.5 then
                engine.set_block(dx, y - 1, dz, "bedrock")
                engine.set_block(dx, y, dz, d > 2.5 and "bedrock" or open and "end_portal" or "air")
                for up = 1, 6 do engine.set_block(dx, y + up, dz, "air") end
            end
        end
    end
    for up = 0, 3 do engine.set_block(0, y + up, 0, "bedrock") end
    for _, o in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do hang_torch(o[1], y + 2, o[2]) end
    if open and mcl.load("mcl:egg_given") ~= "1" then              -- the first time only
        engine.set_block(0, y + 4, 0, "dragon_egg")
        mcl.save("mcl:egg_given", "1")
    end
end

-- =========================================================================================================
-- How it flies and fights, after Minecraft's: it circles the pillars (outside them while crystals stand, inside once
-- they are gone), strafes with fireballs, charges, comes down on the fountain to breathe, takes off again, and dies
-- rising over it. It smashes what it flies through, and its wings throw people.
-- =========================================================================================================
local PERCH_Y = SURFACE + 6.5
local rad, deg, atan = math.rad, math.deg, math.atan
local function wrap(a) return (a + 180) % 360 - 180 end
local function clamp(a, lo, hi) return a < lo and lo or a > hi and hi or a end
local function toward(a, b, step) return a < b and min(b, a + step) or max(b, a - step) end

local IMMUNE = { air = true, end_stone = true, obsidian = true, bedrock = true, iron_bars = true, end_portal = true,
                 end_portal_frame = true, command_block = true, command_block_cond = true, repeat_command_block = true,
                 repeat_command_block_cond = true, chain_command_block = true, chain_command_block_cond = true, end_fire = true, fire = true, dragon_egg = true,
                 torch = true, torch_wall = true, water = true, lava = true }

local function mortals()          -- who it goes for: not anyone in creative or spectating
    local out = {}
    for _, p in ipairs(players_here()) do
        if not (mcl.player_creative and mcl.player_creative(p.name)) then out[#out + 1] = p end
    end
    return out
end

local function crystals() return #entities.get_all("mcl:end_crystal") end

-- where its head is
local function head_of(self, ahead)
    local x, y, z = self:get_pos()
    local a = rad(self.heading or 0)
    return x + cos(a) * (ahead or 6.5), y + 1.2, z + sin(a) * (ahead or 6.5)
end

-- turn towards a point and fly on: it cannot turn on the spot, so it sweeps round in arcs
local function steer(self, dt, tx, ty, tz, speed, agility)
    local x, y, z = self:get_pos()
    local dx, dz = tx - x, tz - z
    local flat = sqrt(dx * dx + dz * dz)
    local off = flat > 0.5 and wrap(deg(atan(dz, dx)) - self.heading) or 0
    local most = 40 * (agility or 1)                                       -- degrees a second
    self.turn = toward(self.turn, clamp(off * 1.6, -most, most), 80 * (agility or 1) * dt)
    self.heading = wrap(self.heading + self.turn * dt)
    self.speed = toward(self.speed, speed * (1 - 0.35 * min(1, abs(off) / 140)), 9 * dt)
    local rise = clamp((ty - y) * 0.9, -self.speed * 0.6, self.speed * 0.5)
    self.rise = toward(self.rise, rise, 8 * dt)
    local a = rad(self.heading)
    self:set_velocity(cos(a) * self.speed, self.rise, sin(a) * self.speed)
    self:set_yaw(self.heading)
    return flat, off
end

local function hover(self, dt)
    self.speed, self.rise, self.turn = toward(self.speed, 0, 20 * dt), 0, 0
    self:set_velocity(0, 0, 0)
end

local function go(self, state, timer)
    self.state, self.timer, self.sitting = state, timer or 0, state == "scan" or state == "breathe"
end

local function roar(self, pitch)
    local x, y, z = self:get_pos()
    mcl.sound("mobs_mc_ender_dragon_shoot", { x, y, z }, 1.0, pitch or 0.8)
end

local function nearest(players, x, z, reach)
    local best, far = nil, reach
    for _, p in ipairs(players) do
        local d = sqrt((p.x - x) ^ 2 + (p.z - z) ^ 2)
        if d < far then best, far = p, d end
    end
    return best, far
end

local function named(players, name)
    for _, p in ipairs(players) do if p.name == name then return p end end
end

-- ---- purple clouds: what its fireballs and breath leave ----
local clouds = {}
local function cloud(x, y, z, radius, life, grow)
    clouds[#clouds + 1] = { x = x, y = y, z = z, r = radius, life = life, grow = grow or 0, puff = 0, bite = 0 }
end
-- (1.9) a glass bottle held to the breath comes away full of it, and the cloud is the smaller for it
function mcl.take_breath(x, y, z)
    for _, c in ipairs(clouds) do
        if (x - c.x) ^ 2 + (z - c.z) ^ 2 < (c.r + 2) ^ 2 and math.abs(y - c.y) < 4 and c.r > 0.6 then
            c.r = c.r - 0.5
            return true
        end
    end
    return false
end
local function step_clouds(dt)
    for i = #clouds, 1, -1 do
        local c = clouds[i]
        c.life, c.r = c.life - dt, c.r + c.grow * dt
        c.puff, c.bite = c.puff - dt, c.bite - dt
        if c.puff <= 0 then
            c.puff = 0.2
            for _ = 1, floor(2 + c.r * 1.5) do
                local a, d = random() * 6.283, sqrt(random()) * c.r
                particles.emit("mcl:dragon_breath", { pos = { c.x + cos(a) * d, c.y + 0.2, c.z + sin(a) * d }, amount = 1,
                    spread = 0.2, velocity = { 0, 0.4, 0 }, velocity_spread = 0.3, dimension = END })
            end
        end
        if c.bite <= 0 then
            for _, p in ipairs(mortals()) do
                if (p.x - c.x) ^ 2 + (p.z - c.z) ^ 2 < c.r * c.r and p.y > c.y - 1.8 and p.y < c.y + 1.2 then
                    entities.damage_player(p.name, 6, "You breathed the dragon's breath")
                    c.bite = 1
                end
            end
        end
        if c.life <= 0 then table.remove(clouds, i) end
    end
end

entities.register("mcl:dragon_fireball", {
    hitbox = { 0.9, 0.9 }, health = 1000, gravity = false, collides = false, knockback = false, solid = false,
    despawn = true, model = "dragon_fireball.geo.json", texture = "mcl_dragon_fireball.png",
    on_spawn = function(self, v)
        if type(v) == "table" then self.v = v end
        self.life = 0
    end,
    on_step = function(self, dt)
        local v = self.v
        self.life = self.life + dt
        if not v or self.life > 8 then self:remove() return end
        local x, y, z = self:get_pos()
        local solid = engine.get_block_name(floor(x), floor(y + 0.4), floor(z))
        local hit = solid ~= "air" and solid ~= "fire" and solid ~= "end_fire" and solid ~= "end_portal"
        for _, p in ipairs(players_here()) do
            if (p.x - x) ^ 2 + (p.y + 0.9 - y) ^ 2 + (p.z - z) ^ 2 < 1.7 then hit = true end
        end
        if hit then
            cloud(x, y, z, 3, 15, 0.15)
            mcl.sound("mobs_mc_ender_dragon_shoot", { x, y, z }, 0.7, 1.4)
            self:remove()
            return
        end
        self:set_velocity(v[1], v[2], v[3])
        particles.emit("mcl:dragon_breath", { pos = { x, y + 0.4, z }, amount = 2, spread = 0.3, dimension = END })
    end,
})

local function spit(self, p)
    local hx, hy, hz = head_of(self)
    local dx, dy, dz = p.x - hx, p.y + 0.3 - hy, p.z - hz
    local f = 22 / max(0.1, sqrt(dx * dx + dy * dy + dz * dz))
    entities.spawn("mcl:dragon_fireball", hx, hy, hz, { dx * f, dy * f, dz * f })
    roar(self, 0.6)
end

-- ---- what it does to what it meets ----
local function smash(self)
    local x, y, z = self:get_pos()
    local hx, _, hz = head_of(self)
    local function clear(cx, cz, r)
        for bx = floor(cx - r), floor(cx + r) do
            for bz = floor(cz - r), floor(cz + r) do
                for by = floor(y), floor(y + 3) do
                    local n = engine.get_block_name(bx, by, bz)
                    if not IMMUNE[n] then engine.set_block(bx, by, bz, "air") end
                end
            end
        end
    end
    clear(x, z, 3)
    clear(hx, hz, 1)
end

local function buffet(self, players)
    local x, y, z = self:get_pos()
    local hx, hy, hz = head_of(self)
    for _, p in ipairs(players) do
        local head = (p.x - hx) ^ 2 + (p.z - hz) ^ 2 < 6 and abs(p.y - hy) < 2.5
        local a = rad(self.heading)
        local along = (p.x - x) * cos(a) + (p.z - z) * sin(a)
        local across = -(p.x - x) * sin(a) + (p.z - z) * cos(a)
        local body = abs(along) < 3.5 and abs(across) < 7.5 and p.y > y - 2.5 and p.y < y + 3
        if head or body then
            entities.damage_player(p.name, head and 10 or 5, "The Ender Dragon got you", self.id)
            mcl.tell(p.name, "fling", 0, 15, 0)                    -- (thrown up off their feet)
            self.bite = 1
            if self.state == "charge" then go(self, "holding") end
        end
    end
end

function mcl.game_cmd.fling(x, y, z)
    if not engine.add_player_velocity then return end
    local px, py, pz = engine.get_player_position()
    if px and engine.set_player_position then engine.set_player_position(px, py + 0.15, pz) end   -- (off the ground first)
    engine.add_player_velocity(tonumber(x) or 0, tonumber(y) or 0, tonumber(z) or 0)
end

-- ---- its body: the beat of the wings, the lean into a turn, the neck and tail following ----
local function pose(self, dt)
    local x, y, z = self:get_pos()
    local anim = self.sitting and "perch" or "fly"
    -- (Minecraft's beat: the slower it goes the faster it flaps; twice as fast climbing)
    local hz = self.sitting and 1 or clamp(4 / (self.speed / 2 + 1) * 2 ^ (self.rise / 12), 0.45, 1.8)
    hz = floor(hz * 20 + 0.5) / 20
    self:set_animation(anim, hz)
    self.beat = (self.beat or 0) + dt * hz
    if self.beat >= 1 then
        self.beat = self.beat % 1
        mcl.sound("mobs_mc_ender_dragon_flap", { x, y, z }, self.sitting and 0.4 or 1.0)
    end
    self.lean = toward(self.lean or 0, clamp(-self.turn * 0.6, -28, 28), 45 * dt)
    local climb = self.speed > 1 and clamp(deg(atan(self.rise, self.speed)) * 0.7, -30, 30) or 0
    self.nose = toward(self.nose or 0, climb, 40 * dt)
    self:set_rotation(floor(self.nose * 2 + 0.5) / 2, floor(self.lean * 2 + 0.5) / 2)
    mob_trail.record(self, dt)
    mob_trail.chain(self, { "neck0", "neck1", "neck2", "neck3", "neck4", "head" },
        { delay = 0.25, spacing = -0.05, reference = 0.3, tilt = -1, max = 14,
          extra = self.look and function() return 0, self.look / 6, 0 end or nil })
    mob_trail.chain(self, { "tail0", "tail1", "tail2", "tail3", "tail4", "tail5", "tail6", "tail7", "tail8" },
        { delay = 0.6, spacing = 0.07, reference = 0.53, max = 16 })
end

local function think(self, dt)
    local x, y, z = self:get_pos()
    local players = mortals()
    local peaceful = difficulty and difficulty.get and difficulty.get() == "peaceful"
    self.timer, self.bite = self.timer - dt, self.bite - dt
    local state = self.state

    if state == "holding" then
        local out = crystals() > 0 and 56 or 28
        local tx, tz = cos(rad(self.ring)) * out, sin(rad(self.ring)) * out
        local flat = steer(self, dt, tx, self.high, tz, 13)
        if flat < 14 or self.timer <= 0 then
            -- the next point round
            if random(8) == 1 then self.dir = -self.dir end
            self.ring = deg(atan(z, x)) + self.dir * 50
            self.high = SURFACE + 20 + random() * 18
            self.timer = 9
            local who = nearest(players, x, z, 150)
            if who and random(3 + crystals()) == 1 then go(self, "approach", 20)
            elseif who and not peaceful and random(5) == 1 then go(self, "strafe", 14); self.prey = who.name
            elseif who and not peaceful and random(8) == 1 then go(self, "charge", 8); self.prey = who.name; roar(self, 1.0) end
        end
    elseif state == "strafe" then
        local p = named(players, self.prey)
        if not p or self.timer <= 0 then go(self, "holding") return end
        -- too close to line up: it flies on out and comes round again
        local close = (p.x - x) ^ 2 + (p.z - z) ^ 2
        if close < 26 * 26 then self.wide = true elseif close > 36 * 36 then self.wide = false end
        local a = rad(self.heading)
        local flat, off
        if self.wide then
            steer(self, dt, x + cos(a) * 30, p.y + 14, z + sin(a) * 30, 14)
            return
        end
        flat, off = steer(self, dt, p.x, p.y + 14, p.z, 12, 1.5)
        if flat < 48 and flat > 10 and abs(off) < 12 then spit(self, p); go(self, "holding"); self.timer = 4 end
    elseif state == "charge" then
        local p = named(players, self.prey)
        if not p or self.timer <= 0 then go(self, "holding") return end
        local flat, off = steer(self, dt, p.x, p.y, p.z, 19, 1.8)
        if flat < 3 or (flat < 12 and abs(off) > 90) then go(self, "holding"); self.high = SURFACE + 28 end
    elseif state == "approach" then
        -- round to the far side of the fountain from whoever is nearest, then down onto it
        if not self.from then
            local p = nearest(players, 0, 0, 200)
            local a = p and atan(p.z, p.x) + math.pi or atan(z, x)
            self.from = { cos(a) * 32, sin(a) * 32 }
        end
        local flat = steer(self, dt, self.from[1], SURFACE + 18, self.from[2], 11, 1.4)
        if flat < 10 or self.timer <= 0 then go(self, "land", 14); self.from = nil end
    elseif state == "land" then
        local flat = sqrt(x * x + z * z)
        steer(self, dt, 0, PERCH_Y + clamp(flat * 0.35 - 1, 0, 14), 0, clamp(flat * 0.7, 2.5, 11), 3)
        if flat < 2.5 and abs(y - PERCH_Y) < 2.5 then
            go(self, "scan", 1.25)
            self:set_pos(0.5, PERCH_Y, 0.5)
            self.breaths, self.alone, self.sat_hp = 0, 0, self:get_health()
            roar(self, 0.8)
        elseif self.timer <= 0 then go(self, "holding") end
    elseif state == "scan" or state == "breathe" then
        hover(self, dt)
        local p, far = nearest(players, x, z, 150)
        if p and state == "scan" then                        -- it turns to watch them, head first
            local off = wrap(deg(atan(p.z - z, p.x - x)) - self.heading)
            self.look = toward(self.look or 0, clamp(off, -40, 40), 80 * dt)
            self.turn = clamp(off * 1.2, -35, 35)
            self.heading = wrap(self.heading + self.turn * dt)
            self:set_yaw(self.heading)
        end
        local hurt_much = self.sat_hp - self:get_health() > 50
        if peaceful or hurt_much or self.breaths >= 4 then go(self, "takeoff", 4); self.look = nil return end
        if state == "scan" then
            if p and far < 20 then
                self.alone = 0
                if self.timer <= 0 then go(self, "breathe", 3); self.breaths = self.breaths + 1; self.spat = false; roar(self, 0.5) end
            else
                self.alone = self.alone + dt
                if self.alone > 5 then
                    self.look = nil
                    if p then go(self, "charge", 8); self.prey = p.name; roar(self, 1.0) else go(self, "takeoff", 4) end
                end
            end
        else
            local hx, hy, hz = head_of(self)
            local a = rad(self.heading + (self.look or 0) * 0.3)
            self.puff = (self.puff or 0) - dt
            if self.puff <= 0 then
                self.puff = 0.1
                particles.emit("mcl:dragon_breath", { pos = { hx, hy - 0.5, hz }, amount = 6, spread = 0.4,
                    velocity = { cos(a) * 6, -5, sin(a) * 6 }, velocity_spread = 1.2, dimension = END })
            end
            if not self.spat and self.timer < 2.4 then
                self.spat = true
                cloud(x + cos(a) * 10, SURFACE + 2, z + sin(a) * 10, 2.8, 3, 0)
            end
            if self.timer <= 0 then go(self, "scan", 2) end
        end
    elseif state == "takeoff" then
        local a = rad(self.heading)
        steer(self, dt, x + cos(a) * 30, SURFACE + 30, z + sin(a) * 30, 11)
        if self.timer <= 0 then go(self, "holding"); self.high = SURFACE + 28; self.ring = deg(atan(z, x)) + self.dir * 50 end
    end
end

entities.register("mcl:dragon", {
    hitbox = { 4.5, 3.0 }, health = HEALTH, gravity = false, collides = false, knockback = false, solid = false, portals = false,
    despawn = false, model = "dragon.geo.json", texture = "mcl_dragon.png", animations = "dragon.animation.json",
    on_spawn = function(self, saved)
        self.state, self.timer, self.bite, self.heading, self.turn, self.speed, self.rise = "holding", 9, 0, 0, 0, 8, 0
        self.ring, self.high, self.dir, self.sitting = 0, SURFACE + 28, 1, false
        self.dodge_projectile = function(me) return me.sitting end     -- (sat on the fountain, arrows glance off)
        local hp = tonumber(saved or "")
        if hp and hp > 0 then self:set_health(hp) end
    end,
    on_save = function(self) return tostring(self:get_health()) end,
    on_punch = function(self) mcl.sound("mobs_mc_ender_dragon_hurt", { self:get_pos() }, 1.0) end,
    on_death = function(self)
        mcl.save("mcl:dragon", "dead")
        if mcl.load("mcl:gateways") == "" then mcl.save("mcl:gateways", "0") end    -- (one opens when it has died)
        local x, y, z = self:get_pos()
        roar(self, 0.5)
        entities.spawn("mcl:dragon_dying", x, y, z, { yaw = self.heading })
    end,
    on_step = function(self, dt)
        local x, y, z = self:get_pos()

        -- the nearest crystal heals it, with a beam from the crystal
        self.heal = (self.heal or 0) - dt
        if self.heal <= 0 then
            self.heal = 0.5
            local best, far = nil, REACH
            for _, c in ipairs(entities.in_radius(x, y, z, REACH, "mcl:end_crystal")) do
                local d = c:distance_to(x, y, z)
                if d < far then best, far = c, d end
            end
            if best then
                self:set_health(min(HEALTH, self:get_health() + 1))
                local cx, cy, cz = best:get_pos()
                self.healing_from = { cx, cy, cz }
            else
                self.healing_from = nil
            end
        end
        local from = self.healing_from                  -- the beam: every game is told its two ends
        if from then
            self.beam = (self.beam or 0) - dt
            if self.beam <= 0 then
                self.beam = 0.1
                mcl.tell_all("crystal_beam", from[1], from[2] + 1.75, from[3], x, y + 1.5, z)
            end
        end

        think(self, dt)
        pose(self, dt)
        if self.bite <= 0 then buffet(self, mortals()) end
        self.smashing = (self.smashing or 0) - dt
        if self.smashing <= 0 and not self.sitting then self.smashing = 0.15; smash(self) end
    end,
})

-- ---- its end: it makes for the fountain, rises over it throwing light, and bursts ----
entities.register("mcl:dragon_dying", {
    hitbox = { 0.1, 0.1 }, health = 100000, gravity = false, collides = false, knockback = false, solid = false,
    despawn = false, model = "dragon.geo.json", texture = "mcl_dragon.png", animations = "dragon.animation.json",
    on_spawn = function(self, data)
        self.t, self.shed = 0, 0
        if type(data) == "table" then self:set_yaw(data.yaw or 0) end
    end,
    on_save = function() return "dying" end,
    on_punch = function() return true end,
    on_step = function(self, dt)
        local x, y, z = self:get_pos()
        local dx, dz = 0.5 - x, 0.5 - z
        local flat = sqrt(dx * dx + dz * dz)
        self:set_animation("fly", 0.35)
        if flat > 1.5 and not self.rising then
            local s = min(14, flat)
            local rise = clamp((SURFACE + 9 - y) * 0.8, -8, 8)
            self:set_velocity(dx / flat * s, rise, dz / flat * s)
            self:set_yaw(deg(atan(dz, dx)))
            return
        end
        self.rising, self.t = true, self.t + dt
        self:set_velocity(0, 1.2, 0)
        self:set_rotation(0, sin(self.t * 3) * 4)
        self.shed = self.shed - dt
        if self.shed <= 0 then
            self.shed = 0.25
            particles.emit("mcl:crystal_beam", { pos = { x + random(-4, 4), y + random(-1, 3), z + random(-4, 4) },
                amount = 10 + floor(self.t * 4), spread = 1.0 + self.t * 0.15, velocity_spread = 3 + self.t * 0.5, dimension = END })
            if self.t > 6 then experience.drop(random(-4, 4), SURFACE + 8, random(-4, 4), 600) end
        end
        if self.t < 10 then return end
        mcl.sound("mobs_mc_ender_dragon_shoot", { x, y, z }, 1.0, 0.5)
        if mcl.load("mcl:egg_given") == "1" then experience.drop(0, SURFACE + 8, 0, 500)      -- (one called back)
        else for i = 1, 6 do experience.drop(random(-4, 4), SURFACE + 8 + i % 3, random(4, 8), 1500) end end
        fountain(true)
        for _, p in ipairs(players_here()) do
            hud.hide(p.name, "mcl:dragon")
            hud.title(p.name, "Free the End", "The Ender Dragon is slain", { duration = 6 })
        end
        if mcl.on_dragon_slain then for _, f in ipairs(mcl.on_dragon_slain) do f(players_here()) end end
        self:remove()
    end,
})

-- ---- what is kept going while somebody is in the End ----
local arrived, checked, bar_time = 0, 0, 0
local shown = {}          -- who sees the dragon's bar

local function look_after(dt)
    local players = players_here()
    local here = {}
    for _, p in ipairs(players) do here[p.name] = true end
    for name in pairs(shown) do
        if not here[name] then shown[name] = nil; hud.hide(name, "mcl:dragon") end
    end
    if #players == 0 then arrived = 0 return end
    arrived = arrived + dt
    checked = checked - dt
    if arrived < 2.5 or checked > 0 then return end
    checked = 0.5
    dimensions.load_area(END, 0, 0, 56)
    dimensions.run_in(END, function()
        if dragon_dead() then return end
        if engine.get_block_name(3, SURFACE + 1, 0) ~= "bedrock" then fountain(false) end
        for _, o in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do     -- (older worlds: stood upright in mid-air)
            if engine.get_block_name(o[1], SURFACE + 3, o[2]) == "torch" then hang_torch(o[1], SURFACE + 3, o[2]) end
        end
        local broken = mcl.load("mcl:end_broken")
        for i, p in ipairs(PILLARS) do
            local x, z = p.x, p.z
            if not broken:find("," .. i .. ",", 1, true) and engine.get_block_name(x, p.top + 1, z) == "air" then
                engine.set_block(x, p.top + 1, z, "end_fire")
            end
            if not broken:find("," .. i .. ",", 1, true)
                and #entities.in_radius(p.x + 0.5, p.top + 1, p.z + 0.5, 3, "mcl:end_crystal") == 0 then
                entities.spawn("mcl:end_crystal", p.x + 0.5, p.top + 1, p.z + 0.5)
            end
        end
        local dragon = entities.get_all("mcl:dragon")[1]
        if not dragon then dragon = entities.spawn("mcl:dragon", 0.5, SURFACE + 30, 0.5) end
        if not dragon then return end
        local part = max(0, min(1, dragon:get_health() / HEALTH))
        for _, p in ipairs(players) do
            if p.x * p.x + p.z * p.z > 220 * 220 then                   -- (1.9) out on the far islands: no bar
                if shown[p.name] then shown[p.name] = nil; hud.hide(p.name, "mcl:dragon") end
            elseif not shown[p.name] then
                shown[p.name] = true
                hud.bossbar(p.name, "mcl:dragon", "Ender Dragon", part, "#c040c0")
            else
                hud.update(p.name, "mcl:dragon", { progress = part })
            end
        end
    end)
end

-- ---- (1.9) calling the dragon back: four end crystals round the fountain ----
mcl.end_surface = SURFACE
function mcl.end_respawn()
    local y = SURFACE + 1
    if not dragon_dead() or engine.get_block_name(3, y, 0) ~= "bedrock" then return false end
    local found = {}
    for _, at in ipairs({ { 3, 0 }, { -3, 0 }, { 0, 3 }, { 0, -3 } }) do
        local c = entities.in_radius(at[1] + 0.5, y + 1, at[2] + 0.5, 1.2, "mcl:end_crystal")[1]
        if not c then return false end
        found[#found + 1] = c
    end
    if engine.get_block_name(0, y + 4, 0) == "dragon_egg" then engine.drop_item("dragon_egg", 1, 2.5, y + 1.5, 2.5) end
    for _, c in ipairs(found) do
        local x, cy, z = c:get_pos()
        particles.emit("mcl:crystal_beam", { pos = { x, cy + 1, z }, amount = 40, spread = 0.6, velocity_spread = 4, dimension = END })
        c:remove()
    end
    mcl.save("mcl:egg_given", "1")
    mcl.save("mcl:end_broken", "")          -- the pillars get their crystals again
    mcl.save("mcl:dragon", "")
    fountain(false)
    checked = 0
    mcl.sound("mobs_mc_ender_dragon_shoot", { 0, y + 6, 0 }, 1.0, 0.6)
    return true
end

-- ---- the sky over the End and the healing beam: each player's game draws its own ----
local beam = nil
local LENGTH = 2          -- blocks in one piece of the beam
-- two layers, both see-through: a purple glow inside, the sparkling beam round it
local LAYERS = {
    { model = "end_beam_glow.geo.json", texture = "mcl_end_beam_glow.png", speed = 2, pieces = {} },
    { model = "end_beam.geo.json", texture = "mcl_end_beam.png", speed = 6, pieces = {},
      tint = { 0.93, 0.55, 1.0, 0.55 } },
}

function mcl.game_cmd.crystal_beam(ax, ay, az, bx, by, bz)
    if not (engine.add_model and engine.is_in_game()) or now_dimension() ~= END then return end
    if beam then beam.from, beam.want, beam.till = { ax, ay, az }, { bx, by, bz }, clock_now + 0.35
    else beam = { from = { ax, ay, az }, to = { bx, by, bz }, want = { bx, by, bz }, till = clock_now + 0.35 } end
end

-- A straight strip from the crystal to the dragon, in pieces that run along it (towards the dragon).
local function draw_beam(dt)
    if beam and (beam.till < clock_now or now_dimension() ~= END) then beam = nil end
    local a, dx, dy, dz, len
    if beam then
        for k = 1, 3 do beam.to[k] = beam.to[k] + (beam.want[k] - beam.to[k]) * min(1, dt * 12) end
        a = beam.from
        dx, dy, dz = beam.to[1] - a[1], beam.to[2] - a[2], beam.to[3] - a[3]
        len = sqrt(dx * dx + dy * dy + dz * dz)
        if len < 0.5 then len = nil end
    end
    for _, layer in ipairs(LAYERS) do
        local used = 0
        if len and layer.loaded == nil then layer.loaded = engine.load_model(layer.model, layer.texture) or false end
        if len and layer.loaded then
            local ux, uy, uz = dx / len, dy / len, dz / len
            local yaw, pitch = math.deg(math.atan(dx, dz)), math.deg(-math.asin(uy))
            local thick = 1 + 0.1 * sin(clock_now * 11)
            local at = (clock_now * layer.speed) % LENGTH - LENGTH          -- where the first piece starts
            while at < len and used < 40 do
                local s, e = max(0, at), min(len, at + LENGTH)
                if e - s > 0.05 then
                    used = used + 1
                    local mid = (s + e) / 2
                    local x, y, z = a[1] + ux * mid, a[2] + uy * mid, a[3] + uz * mid
                    if not layer.pieces[used] then layer.pieces[used] = engine.add_model(layer.loaded, x, y, z, yaw) end
                    engine.move_model(layer.pieces[used], x, y, z, yaw)
                    if engine.set_model_transform then
                        engine.set_model_transform(layer.pieces[used], { pitch = pitch, stretch = { thick, thick, e - s },
                            glow = true, translucent = true, tint = layer.tint })
                    end
                end
                at = at + LENGTH
            end
        end
        for i = #layer.pieces, used + 1, -1 do engine.remove_model(layer.pieces[i]); layer.pieces[i] = nil end
    end
end

local sky_on = false
local function sky_picture()
    if not sky.set_layer then return end
    local want = now_dimension() == END
    if want then
        local have = false
        for _, id in ipairs(sky.get_layers()) do if id == "mcl:end_sky" then have = true end end
        if not have then sky.set_layer("mcl:end_sky", { texture = "mcl_end_sky.png", mode = "dome", blend = "alpha" }) end
        sky_on = true
    elseif sky_on then
        sky.remove_layer("mcl:end_sky")
        sky_on = false
    end
end

local previous_update = on_update
function on_update(dt, ...)
    clock_now = clock_now + (dt or 0)
    if mcl.playing() then
        if mcl.authority() then look_after(dt or 0); step_clouds(dt or 0) end
        if engine.is_in_game() then watch(dt or 0); sky_picture(); draw_beam(dt or 0) end
    end
    if previous_update then return previous_update(dt, ...) end
end

-- (1.9) a summoned dragon stays where it is put: it flaps, has no boss bar, and only /kill gets rid of it
entities.register("mcl:ender_dragon", {
    hitbox = { 4.5, 3.0 }, health = HEALTH, gravity = false, collides = false, knockback = false, solid = false, portals = false,
    despawn = false, model = "dragon.geo.json", texture = "mcl_dragon.png", animations = "dragon.animation.json",
    on_spawn = function(self)
        self.state, self.timer, self.bite, self.heading, self.turn, self.speed, self.rise = "holding", 0, 0, 0, 0, 8, 0
        self.ring, self.high, self.dir, self.sitting = 0, 0, 1, false
    end,
    on_punch = function() return true end,
    on_step = function(self, dt) pose(self, dt) end,
})
mcl.summonable = mcl.summonable or {}
mcl.summonable.ender_dragon = 3

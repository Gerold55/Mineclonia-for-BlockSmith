-- The Nether, as it arrived in Alpha: a lava-floored cavern world under a rock roof, reached through an
-- obsidian frame lit with flint and steel. One block walked there is eight in the overworld.

local NETHER = "mcl:nether"
local SEA = 31               -- lava fills everything open up to here

-- ---- blocks and items ----
local function rock(name, desc, def)
    def.description = desc
    engine.register_block(name, 1, 1, 1, "mcl_" .. name .. ".png", nil, def)
end
rock("netherrack", "Netherrack", { hardness = 0.4, tool = "pickaxe" })
rock("soul_sand", "Soul Sand", { hardness = 0.5, tool = "shovel" })
rock("glowstone", "Glowstone", { hardness = 0.3, light = 15, light_color = "#ffd98a",
    drops = { { "glowstone_dust", 2, 4 } } })
mcl.item("glowstone_dust", "Glowstone Dust")
mcl.item("gold_nugget", "Gold Nugget")
mcl.shaped("glowstone", 1, { "dd", "dd" }, { d = "glowstone_dust" })
mcl.shaped("gold_nugget", 9, { "g" }, { g = "gold_ingot" })
mcl.shaped("gold_ingot", 1, { "nnn", "nnn", "nnn" }, { n = "gold_nugget" })

engine.register_block("nether_portal", 1, 1, 1, "mcl_portal.png", nil, {
    description = "Nether Portal", pattern = "sheet", transparent = true, walkable = false, selectable = false,
    drops = "", in_creative = false, light = 11, light_color = "#a060ff", animation = 0.08 })

-- ---- the terrain ----
local function hash(x, y, z, seed)
    local h = (x * 374761393 + y * 668265263 + z * 2147483647 + seed * 1442695041) & 0xffffffff
    h = ((h ~ (h >> 13)) * 1274126177) & 0xffffffff
    return ((h ~ (h >> 16)) & 0xffffff) / 0x1000000
end
local function ease(t) return t * t * (3 - 2 * t) end
local function lerp(a, b, t) return a + (b - a) * t end
local function noise(x, y, z, seed)
    local ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
    local tx, ty, tz = ease(x - ix), ease(y - iy), ease(z - iz)
    local function c(dx, dy, dz) return hash(ix + dx, iy + dy, iz + dz, seed) end
    return lerp(lerp(lerp(c(0, 0, 0), c(1, 0, 0), tx), lerp(c(0, 1, 0), c(1, 1, 0), tx), ty),
                lerp(lerp(c(0, 0, 1), c(1, 0, 1), tx), lerp(c(0, 1, 1), c(1, 1, 1), tx), ty), tz)
end

mcl.nether_decorate = mcl.nether_decorate or {}     -- function(chunk, cx, cz, seed): structures other mods add

local function generate(chunk, cx, cz, seed)
    seed = math.floor(tonumber(seed) or 0) & 0xffffff
    local id = engine.get_block_id
    local bedrock, netherrack, lava = id("bedrock"), id("netherrack"), id("lava")
    local soul, gravel, glow = id("soul_sand"), id("gravel"), id("glowstone")
    local ox, oz = cx * 16, cz * 16

    -- how solid it is, every 4 blocks; in between is blended. Rock gathers at the floor and the roof.
    local d = {}
    for i = 0, 4 do
        d[i] = {}
        for k = 0, 4 do
            d[i][k] = {}
            local wx, wz = ox + i * 4, oz + k * 4
            for j = 0, 32 do
                local y = j * 4
                local v = noise(wx / 34, y / 22, wz / 34, seed + 1) * 0.7 + noise(wx / 13, y / 11, wz / 13, seed + 2) * 0.3
                if y < 28 then v = v + (28 - y) / 100 end
                if y > 92 then v = v + (y - 92) / 60 end
                d[i][k][j] = v
            end
        end
    end
    local solid = {}
    local function at(x, y, z) return solid[(x * 16 + z) * 128 + y] end
    for x = 0, 15 do
        for z = 0, 15 do
            local i, k = x // 4, z // 4
            local tx, tz = (x % 4) / 4, (z % 4) / 4
            for y = 0, 127 do
                local j, ty = y // 4, (y % 4) / 4
                local v = lerp(lerp(lerp(d[i][k][j], d[i + 1][k][j], tx), lerp(d[i][k + 1][j], d[i + 1][k + 1][j], tx), tz),
                               lerp(lerp(d[i][k][j + 1], d[i + 1][k][j + 1], tx), lerp(d[i][k + 1][j + 1], d[i + 1][k + 1][j + 1], tx), tz), ty)
                solid[(x * 16 + z) * 128 + y] = v > 0.56
            end
        end
    end
    for x = 0, 15 do
        for z = 0, 15 do
            local wx, wz = ox + x, oz + z
            local sandy = noise(wx / 18, 0, wz / 18, seed + 3)
            for y = 0, 127 do
                local b
                if y == 0 or y == 127 or (y < 4 and hash(wx, y, wz, seed + 4) < (4 - y) / 4)
                    or (y > 123 and hash(wx, y, wz, seed + 4) < (y - 123) / 4) then
                    b = bedrock
                elseif at(x, y, z) then
                    b = netherrack
                    if y < 126 and not at(x, y + 1, z) then             -- a floor
                        local band = y >= SEA - 3 and y <= SEA + 6
                        if sandy > 0.66 and y >= SEA - 2 then b = soul
                        elseif sandy < 0.3 and band then b = gravel end
                    elseif y < 125 and sandy > 0.66 and y >= SEA - 2 and not at(x, y + 2, z) then
                        b = soul
                    end
                elseif y <= SEA then
                    b = lava
                end
                if b then chunk:set_block(x, y, z, b) end
            end
        end
    end
    -- glowstone hanging from the roof, in clumps (kept inside the chunk)
    for n = 1, 5 do
        local x = 2 + math.floor(hash(cx, n, cz, seed + 5) * 12)
        local z = 2 + math.floor(hash(cx, n, cz, seed + 6) * 12)
        local from = 45 + math.floor(hash(cx, n, cz, seed + 7) * 75)
        for y = from, math.min(124, from + 24) do
            if not at(x, y, z) and at(x, y + 1, z) then
                for dx = -2, 2 do for dz = -2, 2 do for dy = 0, 3 do
                    local far = math.abs(dx) + math.abs(dz) + dy
                    if far <= 3 and y - dy > SEA and not at(x + dx, y - dy, z + dz)
                        and (far == 0 or hash(ox + x + dx, y - dy, oz + z + dz, seed + 8) < 0.75 - far * 0.15) then
                        chunk:set_block(x + dx, y - dy, z + dz, glow)
                    end
                end end end
                break
            end
        end
    end
    for _, decorate in ipairs(mcl.nether_decorate) do decorate(chunk, cx, cz, seed) end
end

dimensions.register(NETHER, {
    generate_chunk = generate,
    has_skylight = false, has_ceiling = true, ultrawarm = true, natural = false,
    bed_works = false, coordinate_scale = 8, ambient_light = 0.48, logical_height = 120,
    effects = "nether", fixed_time = 0.75, fog_color = "#3a0c08", terrain_version = 4,
})

-- ---- the way there ----
portals.register("mcl:nether", {
    frame = "obsidian", block = "nether_portal",
    from = "overworld", to = NETHER,
    delay = 4, creative_delay = 0, cooldown = 1, mob_cooldown = 15,
})
-- flint and steel on the inside of an obsidian frame (mcl_combat asks this first)
function mcl.light_portal(a)
    if not portals.shape_at("mcl:nether", a.x, a.y, a.z) then return false end
    if engine.is_authority() then return portals.light(a.x, a.y, a.z, "mcl:nether") end
    engine.send_to_server("portals:light", string.format("%d %d %d %s", a.x, a.y, a.z, "mcl:nether"))
    return true
end

function mcl.in_nether() return dimensions.current() == NETHER end

local previous_change = on_dimension_change
function on_dimension_change(to, from, ...)
    mcl.sound("mcl_portals_teleport", nil, 0.7)
    if previous_change then return previous_change(to, from, ...) end
end

-- (1.7) any fire inside a whole frame lights it, however it got there
engine.register_abm({ label = "fire in a portal frame", nodenames = { "fire" }, interval = 1, chance = 1,
    action = function(x, y, z)
        if portals.shape_at("mcl:nether", x, y, z) then portals.light(x, y, z, "mcl:nether") end
    end })

-- the purple swim over your eyes while you stand in a portal
local previous_hud = render_hud
function render_hud(W, H, ...)
    local x, y, z = engine.get_player_position()
    if engine.get_block_name(math.floor(x), math.floor(y + 1), math.floor(z)) == "nether_portal" then
        local frame = math.floor(ui.get_time() / 0.08) % 32
        ui.draw_image("mcl_portal.png", 0, 0, W, H, 0, frame / 32, 1, (frame + 1) / 32)
    end
    if previous_hud then previous_hud(W, H, ...) end
end

-- ---- the portal in the floor (with shaders on) ----
-- A faint, mirrored picture of the sheet lies on the ground on both sides of it, fading away from the portal.
-- It is a picture laid on the floor, not a traced reflection, and each player's game draws its own.
local glow = {}                    -- "x y z" of a bottom portal block -> the pictures laid beside it
local glow_model                   -- { near, far }, loaded when first needed
local glow_on, glow_t = false, 0

local function solid(x, y, z)
    local n = engine.get_block_name(x, y, z)
    return n ~= "air" and n ~= "water" and n ~= "flowing_water" and n ~= "lava" and n ~= "fire" and n ~= "nether_portal"
end

function mcl.seen_portal(x, y, z)
    if engine.get_block_name(x, y - 1, z) ~= "nether_portal" then
        local key = x .. " " .. y .. " " .. z
        glow[key] = glow[key] or { x = x, y = y, z = z }
    end
end

local function lift(g)
    for _, id in pairs(g.models or {}) do engine.remove_model(id) end
    g.models = nil
end

local function lay(g)
    glow_model = glow_model or { engine.load_model("portal_glow.geo.json", "mcl_portal_glow_near.png"),
                                 engine.load_model("portal_glow.geo.json", "mcl_portal_glow_far.png") }
    local along_x = engine.get_metadata(g.x, g.y, g.z) == 0
    g.models = g.models or {}
    for _, side in ipairs({ -1, 1 }) do
        for step, model in ipairs(glow_model) do
            local key = side * step
            local out = side * (step - 0.5)                      -- from the sheet, in blocks
            local x = g.x + 0.5 + (along_x and 0 or out)
            local z = g.z + 0.5 + (along_x and out or 0)
            -- (only on a floor level with the frame's top, with nothing standing on it)
            local fx, fz = g.x + (along_x and 0 or side * (step - 1)), g.z + (along_x and side * (step - 1) or 0)
            local bx, bz = g.x + (along_x and 0 or side * step), g.z + (along_x and side * step or 0)
            local fits = solid(fx, g.y - 1, fz) and solid(bx, g.y - 1, bz) and not solid(bx, g.y, bz)
            if fits and not g.models[key] then
                local yaw = along_x and (side > 0 and 0 or 180) or (side > 0 and 90 or 270)
                g.models[key] = engine.add_model(model, x, g.y, z, yaw)
            elseif not fits and g.models[key] then
                engine.remove_model(g.models[key]); g.models[key] = nil
            end
        end
    end
end

local previous_glow_update = on_update
function on_update(dt, ...)
    glow_t = glow_t + dt
    if glow_t >= 0.5 and engine.add_model and engine.get_video_settings then
        glow_t = 0
        glow_on = false
        for _, v in ipairs(engine.get_video_settings() or {}) do   -- (a server has none)
            if v.id == "light_quality" then glow_on = v.value > 0 end
        end
        local px, py, pz
        if engine.is_in_game() then px, py, pz = engine.get_player_position() end
        for key, g in pairs(glow) do
            local near = px and math.abs(g.x - px) < 48 and math.abs(g.z - pz) < 48
            if not near or engine.get_block_name(g.x, g.y, g.z) ~= "nether_portal" then lift(g); glow[key] = nil
            elseif glow_on then lay(g)
            else lift(g) end
        end
    end
    if previous_glow_update then return previous_glow_update(dt, ...) end
end

-- ---- portal sparks, moving as Minecraft's do ----
-- Each mote appears around and a block above the sheet, swings a little further out, then swoops into it,
-- growing and brightening on the way. With t going 0 to 1 over its life, Minecraft puts it at
--     home + out * (1 + t - 2t^2) + up * (1 - t)
-- which is exactly a starting speed and a steady pull, so the engine's particles can follow it.
if particles and particles.register_ambient then
    local function centred(width) return (math.random() - 0.5) * width end
    particles.register_ambient({ nodenames = { "nether_portal" }, action = function(x, y, z)
        mcl.seen_portal(x, y, z)
        local along_x = engine.get_metadata(x, y, z) == 0          -- (which way the sheet runs)
        for _ = 1, 2 do
            local side = math.random() < 0.5 and -1 or 1
            local hx, hy, hz = x + math.random(), y + math.random(), z + math.random()     -- where it ends up
            local ox, oy, oz = centred(0.5), centred(0.5), centred(0.5)                    -- how far out it goes
            if along_x then hz, oz = z + 0.5 + 0.25 * side, math.random() * 2 * side
            else hx, ox = x + 0.5 + 0.25 * side, math.random() * 2 * side end
            local life = 2 + math.random() * 0.5
            local light = 0.4 + math.random() * 0.6
            particles.spawn({ pos = { hx + ox, hy + oy + 1, hz + oz },
                velocity = { ox / life, (oy - 1) / life, oz / life },
                acceleration = { -4 * ox / life ^ 2, -4 * oy / life ^ 2, -4 * oz / life ^ 2 },
                life = life, size = 0.03, size_end = 0.13, glow = true, collide = false,
                texture = "mcl_portal_particle_" .. math.random(4) .. ".png",
                color = { 0.55 * light, 0.18 * light, 0.65 * light }, color_end = { 0.95 * light + 0.05, 0.35 * light, light } })
        end
    end })
end

-- ---- fireballs ----
local function length(x, y, z) return math.sqrt(x * x + y * y + z * z) end

-- (1.4.6) how big a fireball's blast is can be set: for every ghast here, or for one (its data.blast)
mcl.ghast_blast = 1.6
local function burst(self, x, y, z)
    self:remove()
    local grief = engine.get_shared("gamerule.mobGriefing") ~= "false"
    local power = math.max(0, math.min(8, tonumber(self.blast) or mcl.ghast_blast))
    explosions.explode(x, y, z, { power = power, fire = grief, breaks_blocks = grief, source = "a ghast's fireball" })
end

entities.register("mcl:fireball", {
    hitbox = { 0.8, 0.8 }, health = 1000, gravity = false, collides = false, knockback = false, solid = false,
    despawn = true, model = "fireball.geo.json", texture = "mcl_fireball.png", scale = 0.7,
    on_spawn = function(self, v)
        if type(v) == "table" then self.vx, self.vy, self.vz, self.blast, self.by = v[1], v[2], v[3], v[4], v[5] end
        self.life = 0
    end,
    on_step = function(self, dt)
        if not self.vx then self:remove() return end
        self.life = self.life + dt
        local x, y, z = self:get_pos()
        local cy = y + 0.3
        local n = engine.get_block_name(math.floor(x), math.floor(cy), math.floor(z))
        if self.life > 8 then self:remove() return end
        if n ~= "air" and n ~= "fire" and n ~= "nether_portal" then burst(self, x, cy, z) return end
        if self.returned then
            for _, g in ipairs(entities.in_radius(x, cy, z, 5, "mcl:ghast")) do
                local gx, gy, gz = g:get_pos()
                if length(gx - x, gy + 3 - cy, gz - z) < 3 then
                    if self.hit_by then mcl.fire(mcl.on_ghast_returned, self.hit_by) g:damage(1000, self.hit_by)
                    else g:damage(1000) end
                    burst(self, x, cy, z)
                    return
                end
            end
        else
            for _, p in ipairs(entities.get_players()) do
                if length(p.x - x, p.y + 1 - cy, p.z - z) < 1.1 then
                    entities.damage_player(p.name, 6, "A ghast got you", self.by)
                    burst(self, x, cy, z)
                    return
                end
            end
        end
        self:set_velocity(self.vx, self.vy, self.vz)
    end,
    -- hit it and it goes back the way you hit it
    on_punch = function(self, player)
        for _, p in ipairs(entities.get_players()) do
            if p.name == player and self.vx then
                self.hit_by = player
                local x, y, z = self:get_pos()
                local dx, dy, dz = x - p.x, y + 0.3 - (p.y + 1.6), z - p.z
                local f = 18 / math.max(0.1, length(dx, dy, dz))
                self.vx, self.vy, self.vz = dx * f, dy * f, dz * f
                self.returned, self.life = true, 0
                self:set_velocity(self.vx, self.vy, self.vz)
            end
        end
        return true
    end,
})

-- ---- ghasts: huge, floating, and they spit fire ----
local function voice(self, name, volume)
    local x, y, z = self:get_pos()
    mcl.sound(name, { x, y + 2, z }, volume or 1)
end

local function open(x, y, z) return engine.get_block_name(math.floor(x), math.floor(y), math.floor(z)) == "air" end

entities.register("mcl:ghast", {
    hitbox = { 3.6, 5 }, health = 10, gravity = false, knockback = false, despawn = true,
    model = "ghast.geo.json", texture = "mcl_ghast.png", scale = 4,
    drops = { { "gunpowder", 0, 2 }, { "ghast_tear", 0, 1 } },
    on_spawn = function(self) self.turn, self.cooldown = 0, 3 end,
    on_punch = function(self) voice(self, "mobs_mc_ghast_hurt") end,
    on_death = function(self) voice(self, "mobs_mc_ghast_dying") end,
    on_step = function(self, dt)
        local x, y, z = self:get_pos()
        -- drifting: a new way every few seconds, or when something is ahead
        self.turn = self.turn - dt
        local ahead = self.vx and not open(x + self.vx * 2, y + 2.5 + self.vy * 2, z + self.vz * 2)
        if self.turn <= 0 or ahead then
            self.turn = 3 + math.random() * 4
            local a = math.random() * 6.283
            self.vx, self.vz = math.cos(a) * 1.5, math.sin(a) * 1.5
            self.vy = (not open(x, y - 4, z) and 1) or (math.random() - 0.5) * 1.5
            if ahead then self.vx, self.vy, self.vz = -self.vx * 0.5, 0.5, -self.vz * 0.5 end
        end
        self:set_velocity(self.vx, self.vy, self.vz)

        self.cooldown = self.cooldown - dt
        local name, px, py, pz = entities.nearest_player(x, y, z, 40)
        local sees = name and entities.line_of_sight(x, y + 3, z, px, py + 1.2, pz)
        if sees then
            self:look_at(px, pz)
            if self.cooldown <= 0.8 and not self.gaping then
                self.gaping = true
                self:set_model("ghast.geo.json", "mcl_ghast_shooting.png")
            end
            if self.cooldown <= 0 then
                self.cooldown = 3 + math.random() * 2
                local dx, dy, dz = px - x, py + 1 - (y + 2.5), pz - z
                local l = math.max(0.1, length(dx, dy, dz))
                local sx, sy, sz = x + dx / l * 3, y + 2.2 + dy / l * 3, z + dz / l * 3
                entities.spawn("mcl:fireball", sx, sy, sz, { dx / l * 14, dy / l * 14, dz / l * 14, self.data.blast or false, self.id })
                voice(self, "mobs_mc_ghast_shot")
                voice(self, "mobs_fireball", 0.6)
            end
        else
            self:set_yaw(math.deg(math.atan(self.vz, self.vx)))
            if self.cooldown < 1 then self.cooldown = 1 end
        end
        if self.gaping and (self.cooldown > 0.8 or not sees) then self.gaping = nil; self:set_model("", "") end
    end,
})
entities.register_spawn({ name = "mcl:ghast", on = { "netherrack", "soul_sand" }, max_light = 15, when = "any",
    chance = 0.04, group = { 1, 1 }, max_nearby = 1, dimensions = { NETHER },
    can_spawn = function(x, _, z) return not mcl.nether_biome or not mcl.nether_biome(x, z):find("forest") end })

-- ---- zombie pigmen: leave you be, unless one of them is hit ----
local ANGRY_FOR, HEARD = 30, 24
local PORTAL_CHANCE = 0.25        -- each time a calm pigman near a portal decides where to walk

entities.register("mcl:zombie_pigman", mcl.gear.setup({
    hitbox = { 0.6, 1.9 }, health = 20, despawn = true,
    model = "zombie_pigman.geo.json", texture = "mcl_zombie_pigman.png", animations = "zombie_pigman.animation.json",
    drops = { { "cooked_porkchop", 0, 2 }, { "gold_nugget", 0, 1 } },
    bone_names = { head = "head", body = "body", arm_right = "arm0", arm_left = "arm1", leg_right = "leg0", leg_left = "leg1" },
    on_spawn = function(self) self.anger, self.cooldown, self.wait = 0, 0, math.random() * 4 end,
    on_punch = function(self, who)
        voice(self, "mobs_mc_zombiepig_hurt")
        local x, y, z = self:get_pos()
        for _, e in ipairs(entities.in_radius(x, y, z, HEARD, "mcl:zombie_pigman")) do
            if (e.anger or 0) <= 0 then voice(e, "mobs_mc_zombiepig_war_cry", 0.7) end
            e.anger = ANGRY_FOR + math.random() * 10
            if type(who) == "string" then e.foe = who end     -- (1.16: it is that player they are after)
        end
    end,
    on_death = function(self) voice(self, "mobs_mc_zombiepig_death") end,
    on_step = function(self, dt)
        self.cooldown = math.max(0, self.cooldown - dt)
        self.anger = math.max(0, self.anger - dt)
        self.quiet = (self.quiet or math.random() * 15) - dt
        if self.quiet <= 0 then self.quiet = 10 + math.random() * 20; voice(self, "mobs_mc_zombiepig_random", 0.6) end
        local x, y, z = self:get_pos()
        local name, px, py, pz = entities.nearest_player(x, y, z, 32)
        -- (1.16) only whoever struck one of them, unless the universalAnger rule says everyone; a foe who has died
        -- (and so is suddenly far away) is forgiven, unless forgiveDeadPlayers says not
        if self.foe and engine.get_shared("gamerule.universalAnger") ~= "true" then
            name = nil
            for _, p in ipairs(entities.get_players()) do
                if p.name == self.foe and self:distance_to(p.x, p.y, p.z) < 40 then name, px, py, pz = p.name, p.x, p.y, p.z end
            end
            if not name and engine.get_shared("gamerule.forgiveDeadPlayers") ~= "false" then self.anger, self.foe = 0, nil end
        end
        if self.anger > 0 and name then
            if self:distance_to(px, py, pz) < 1.6 then
                self:stop()
                self:look_at(px, pz)
                if self.cooldown <= 0 then
                    self.cooldown = 1
                    entities.damage_player(name, 5 + math.max(0, mcl.gear.weapon_damage(self.data.gear and self.data.gear.hand) - 4), "A zombified piglin got you", self.id)
                end
            else
                self:go_to(px, py, pz, self.data.baby and 4.8 or 3.2)
            end
        elseif self:path_state() ~= "following" then
            self.wait = self.wait - dt
            if self.wait <= 0 then
                self.wait = 4 + math.random() * 5
                -- now and then one strolls into a portal it is near, and comes out on the other side
                local portal = math.random() < PORTAL_CHANCE and portals.find(self:get_dimension(), x, y, z, 10, "mcl:nether")
                if portal then
                    local middle = (portal.w or 2) / 2
                    local along_x = portal.axis == "x"
                    self:go_to(portal.x + (along_x and middle or 0.5), portal.y, portal.z + (along_x and 0.5 or middle), 2)
                else
                    self:wander(8, 1)
                end
            end
        end
        self:set_animation((self:path_state() == "following" and "walk" or "idle") .. (self.anger > 0 and "_hostile" or ""))
    end,
}, { no_hand = true }))            -- (its golden sword is part of the model)
entities.register_spawn({ name = "mcl:zombie_pigman", on = { "netherrack", "soul_sand", "gravel" }, max_light = 15,
    when = "any", chance = 0.2, group = { 2, 4 }, max_nearby = 6, dimensions = { NETHER },
    can_spawn = function(x, _, z)
        local b = mcl.nether_biome and mcl.nether_biome(x, z)
        return not b or b == "nether_wastes" or b == "crimson_forest"
    end })

mcl.summonable.ghast, mcl.summonable.zombie_pigman = 3, 1
local previous_chat = on_chat_command
function on_chat_command(text, ...)
    local kind, young = text:match("^/?summon%s+([%a_]+)%s*(%a*)")
    if kind == "ghast" or kind == "zombie_pigman" then
        mcl.ask_world("summon", kind, young == "baby")
        return true
    end
    if previous_chat then return previous_chat(text, ...) end
    return false
end

-- ---- soul sand drags at your feet ----
local attributes = require("attributes")
local slowed = false
local previous_update = on_update
function on_update(dt, ...)
    if engine.is_in_game() then
        local x, y, z = engine.get_player_position()
        local on = engine.get_block_name(math.floor(x), math.floor(y - 0.2), math.floor(z)) == "soul_sand"
        local slime = engine.get_block_name(math.floor(x), math.floor(y - 0.2), math.floor(z)) == "slime_block"   -- (1.8)
        if on and mcl.armor and mcl.armor.slot then                -- (1.16: Soul Speed boots don't sink)
            local boots = mcl.armor.slot(4).get()
            if boots and (enchantments.read(boots.meta or "").soul_speed or 0) > 0 then on = false end
        end
        on = on or slime
        if on ~= slowed then
            slowed = on
            local who = engine.get_player_name()
            if on then attributes.add_modifier(who, "base:speed", "mcl:soul_sand", { op = "mul_base", value = -0.55 })
            else attributes.remove_modifier(who, "base:speed", "mcl:soul_sand") end
        end
    end
    if previous_update then return previous_update(dt, ...) end
end

-- ---- magma cubes (1.0): the Nether's slimes. Three sizes, high hops; big ones break into small ones ----
local CUBE = { [1] = { health = 1, hit = 3, speed = 2, jump = 7 }, [2] = { health = 4, hit = 4, speed = 2.5, jump = 8.5 },
               [4] = { health = 16, hit = 6, speed = 3, jump = 10 } }
entities.register("mcl:magma_cube", {
    hitbox = { 0.5, 0.5 }, health = 16, model = "magma_cube.geo.json", texture = "mcl_magma_cube.png", despawn = true,
    on_spawn = function(self, data)
        if not CUBE[self.data.size] then
            self.data.size = data and CUBE[data.size] and data.size or ({ 1, 2, 4 })[math.random(3)]
            self:set_health(CUBE[self.data.size].health)
        end
        self:set_scale(self.data.size, true)
    end,
    on_punch = function(self) voice(self, "green_slime_land", 0.7) end,
    on_step = function(self, dt)
        local size = CUBE[self.data.size] or CUBE[1]
        self.cooldown = math.max(0, (self.cooldown or 0) - dt)
        local x, y, z = self:get_pos()
        local name, px, py, pz = entities.nearest_player(x, y, z, 16)
        if name and self.cooldown <= 0 and self:distance_to(px, py, pz) < 0.45 + self.data.size * 0.25 then
            self.cooldown = 1
            entities.damage_player(name, size.hit, "A magma cube got you", self.id)
        end
        if self:is_on_ground() then
            if not self.landed then self.landed = true; voice(self, "green_slime_land", 0.4) end
            self.hop = (self.hop or math.random()) - dt
            if self.hop <= 0 then
                self.hop = 1 + math.random() * 2
                local a = name and math.atan(pz - z, px - x) or math.random() * 2 * math.pi
                self:set_yaw(math.deg(a))
                self.vx, self.vz = math.cos(a) * size.speed, math.sin(a) * size.speed
                self:set_velocity(self.vx, size.jump, self.vz)
                self.landed = false
                voice(self, "green_slime_jump", 0.4)
            end
        else
            local _, vy = self:get_velocity()
            self:set_velocity(self.vx or 0, vy, self.vz or 0)
        end
    end,
    on_death = function(self)
        local x, y, z = self:get_pos()
        local size = self.data.size or 1
        if size > 1 then
            for _ = 1, 2 + math.random(0, 2) do
                entities.spawn("mcl:magma_cube", x + math.random() - 0.5, y + 0.3, z + math.random() - 0.5, { size = size // 2 })
            end
            if math.random(4) == 1 then engine.drop_item("magma_cream", 1, x, y + 0.2, z) end
        end
    end,
})
entities.register_spawn({ name = "mcl:magma_cube", on = { "netherrack", "soul_sand", "gravel", "nether_bricks" },
    max_light = 15, when = "any", chance = 0.08, group = { 1, 1 }, max_nearby = 3, dimensions = { NETHER },
    can_spawn = function(x, _, z)
        local b = mcl.nether_biome and mcl.nether_biome(x, z)
        return not b or b == "nether_wastes" or b == "basalt_deltas"
    end })     -- (1.10: twice as often)
mcl.summonable.magma_cube = 1
local previous_cube_chat = on_chat_command
function on_chat_command(text, ...)
    if text:match("^/?summon%s+magma_cube") then mcl.ask_world("summon", "magma_cube") return true end
    if previous_cube_chat then return previous_cube_chat(text, ...) end
    return false
end

-- (1.2) the Nether's fog closes in nearer
if fog and fog.set_veil and events then
    local veiled = false
    events.on("update", function()
        if mcl.nether_biome then return end                 -- (1.16: each biome has its own, mcl_netherworld)
        local there = engine.is_in_game() and mcl.in_nether()
        if there and not veiled then fog.set_veil(12, 80, 0.23, 0.05, 0.03, 0.9) veiled = true
        elseif veiled and not there then fog.clear_veil() veiled = false end
    end)
end

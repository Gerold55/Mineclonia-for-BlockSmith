-- The creatures of 1.4, the Pretty Scary Update: wither skeletons in the fortresses, bats in the caves, witches
-- in their swamp huts, zombie villagers, and the Wither.
local floor, random, min, max = math.floor, math.random, math.min, math.max
local sqrt, atan, cos, sin = math.sqrt, math.atan, math.cos, math.sin
local NETHER = "mcl:nether"

local function voice(kind, event, x, y, z, volume)
    local list, pitch = mcl.mob_sound_names(kind, event), 0.95 + random() * 0.1
    if #list > 0 then mcl.sound(list[random(#list)], { x, y + 1, z }, volume or 0.8, pitch) end
end
local function animate(self) self:set_animation(self:path_state() == "following" and "walk" or "idle") end
local function wander(self, dt, range, speed)
    if self:path_state() == "following" then return end
    self.wait = (self.wait or 0) - dt
    if self.wait <= 0 then self.wait = 5; self:wander(range or 8, speed or 1) end
end
local function killed_by_player(killer)
    for _, p in ipairs(entities.get_players()) do if p.name == killer then return true end end
    return false
end
local function reward(self, killer, points)
    if killer and killer ~= "" and killed_by_player(killer) then
        local x, y, z = self:get_pos()
        experience.drop(x, y + 0.5, z, points)
    end
end
local function punched(kind)
    return function(self, who)
        mcl.hurt_by(self, who)
        local x, y, z = self:get_pos()
        voice(kind, "hurt", x, y, z)
    end
end
local function burn_in_daylight(self, dt)
    local x, y, z = self:get_pos()
    local t = sky.get_time()
    if t > 0.55 and t < 0.9 and engine.get_light_level(floor(x), floor(y + 1), floor(z)) >= 12
       and not (mcl.raining_at and mcl.raining_at(x, y + 1, z)) then
        self.burn = (self.burn or 0) + dt
        if self.burn >= 1 then self.burn = 0; self:damage(3) end
    end
end
-- walk up to who it hunts and strike; true while it has somebody
local function melee(self, dt, speed, hurt, why, on_hit)
    self.cooldown = max(0, (self.cooldown or 1) - dt)
    local name, px, py, pz, foe = mcl.prey(self, 16, dt)
    if not (foe or (name and self:can_see_player(name))) then return false end
    if self:distance_to(px, py, pz) < 1.8 then
        self:stop()
        self:look_at(px, pz)
        if self.cooldown <= 0 then
            self.cooldown = 1
            if foe then foe:damage(hurt)
            else
                if entities.damage_player(name, hurt, why, self.id) ~= "blocked" and on_hit then on_hit(name) end
            end
        end
    else
        self:go_to(px, py, pz, speed)
    end
    return true
end

-- ---- wither skeletons: tall, black, a stone sword, and a wound that withers ----
function mcl.game_cmd.withered(seconds) effects.apply(nil, "mcl:wither", { duration = tonumber(seconds) or 10 }) end

entities.register("mcl:wither_skeleton", {
    hitbox = { 0.7, 2.4 }, health = 20, model = "wither_skeleton.geo.json", texture = "mcl_wither_skeleton.png",
    animations = "zombie.animation.json", scale = 1.2, despawn = true, fire_immune = true,
    drops = { { "bone", 0, 2 } },
    on_punch = punched("skeleton"),
    on_death = function(self, killer)
        local x, y, z = self:get_pos()
        voice("skeleton", "death", x, y, z)
        if random(3) == 1 then engine.drop_item("coal", 1, x, y + 0.5, z) end
        if killed_by_player(killer) then
            if random(40) == 1 then engine.drop_item("wither_skeleton_skull", 1, x, y + 0.8, z) end
            if random(12) == 1 then engine.drop_item("stone_sword", 1, x, y + 0.5, z) end
        end
        reward(self, killer, 5)
    end,
    on_step = function(self, dt)
        if not melee(self, dt, 2.4, 7, "A wither skeleton got you",
                     function(name) mcl.tell(name, "withered", 10) end) then wander(self, dt) end
        animate(self)
    end,
})
entities.register_spawn({ name = "mcl:wither_skeleton", on = { "nether_bricks" }, max_light = 7, when = "any",
    chance = 0.04, group = { 1, 3 }, max_nearby = 4, dimensions = { NETHER } })

-- ---- bats: they hang in the dark, and flutter about when someone comes ----
local function solid(x, y, z) return engine.is_opaque(floor(x), floor(y), floor(z)) end
entities.register("mcl:bat", {
    hitbox = { 0.4, 0.5 }, health = 6, model = "bat.geo.json", texture = "mcl_bat.png", animations = "bat.animation.json",
    scale = 0.35, despawn = true, gravity = false, drops = {},
    on_punch = function(self)
        self.hanging, self.awake = false, 8
        local x, y, z = self:get_pos()
        voice("bat", "hurt", x, y, z, 0.5)
    end,
    on_step = function(self, dt)
        local x, y, z = self:get_pos()
        self.quiet = (self.quiet or random() * 8) - dt
        if self.quiet <= 0 then self.quiet = 6 + random() * 10; if not self.hanging then voice("bat", "idle", x, y, z, 0.3) end end
        local under = solid(x, y + 0.7, z)
        if self.hanging then
            self:set_velocity(0, 0, 0)
            self:set_animation("hang")
            local name, px, py, pz = entities.nearest_player(x, y, z, 4)
            if not under or (name and not mcl.player_creative(name)) then self.hanging, self.awake = false, 8 end
            return
        end
        self:set_animation("fly")
        self.awake = (self.awake or 2) - dt
        if under and self.awake <= 0 and random() < dt * 0.5 then self.hanging = true return end
        self.turn = (self.turn or 0) - dt
        if self.turn <= 0 or solid(x + (self.vx or 0) * 0.3, y + 0.3, z + (self.vz or 0) * 0.3) then
            self.turn = 0.4 + random()
            local a = random() * math.pi * 2
            self.vx, self.vz = cos(a) * (1.5 + random() * 2), sin(a) * (1.5 + random() * 2)
            self.vy = (random() - (self.awake <= 0 and 0.2 or 0.5)) * 2
        end
        if solid(x, y - 0.4, z) then self.vy = 1.2 elseif under then self.vy = -0.5 end
        self:set_velocity(self.vx, self.vy, self.vz)
        self:look_at(x + self.vx, z + self.vz)
    end,
})
entities.register_spawn({ name = "mcl:bat", on = { "stone", "dirt", "gravel" }, max_light = 3, when = "any",
    chance = 0.05, group = { 1, 3 }, max_nearby = 4 })

-- ---- witches: they throw what they brew ----
local LOOT = { "glass_bottle", "glowstone_dust", "gunpowder", "redstone", "spider_eye", "sugar", "stick" }
local function lob(self, potion, px, py, pz)
    local x, y, z = self:get_pos()
    local dx, dz = px - x, pz - z
    local flat = max(0.1, sqrt(dx * dx + dz * dz))
    local speed = 13
    local dy = (py + 0.5) - (y + 1.6) + flat * flat * 18 / (2 * speed * speed)      -- (the throw drops)
    ranged.shoot("mcl:splash_potion_" .. potion, "witch", { x + dx / flat * 0.8, y + 1.6, z + dz / flat * 0.8 },
        { dx, dy, dz }, { speed = speed, spread = 2, owner_id = self.id })
    mcl.sound("mcl_throwing_throw", { x, y + 1.6, z }, 0.6, 0.6)
end
entities.register("mcl:witch", {
    hitbox = { 0.6, 1.9 }, health = 26, model = "witch.geo.json", texture = "mcl_witch.png",
    animations = "villager.animation.json", scale = 0.94, despawn = true, drops = {},
    on_punch = punched("witch"),
    on_death = function(self, killer)
        local x, y, z = self:get_pos()
        voice("witch", "death", x, y, z)
        if (self.breathing or 0) > 0 and random() < 0.085 then engine.drop_item("potion_water_breathing", 1, x, y + 0.5, z) end
        for _ = 1, random(1, 3) do engine.drop_item(LOOT[random(#LOOT)], random(1, 2), x, y + 0.5, z) end
        reward(self, killer, 5)
    end,
    on_step = function(self, dt)
        local x, y, z = self:get_pos()
        self.quiet = (self.quiet or 6) - dt
        if self.quiet <= 0 then self.quiet = 8 + random() * 12; voice("witch", "idle", x, y, z, 0.7) end
        -- (1.7) head under water: they drink Water Breathing
        self.breathing = max(0, (self.breathing or 0) - dt)
        local head = engine.get_block_name(math.floor(x), math.floor(y + 1.6), math.floor(z))
        if (head == "water" or head == "flowing_water") and self.breathing <= 0 then
            self.under = (self.under or 0) + dt
            if self.under >= 0.5 then
                self.breathing, self.under = 180, 0
                mcl.sound("mcl_potions_drinking", { x, y + 1.5, z }, 0.9)
            end
        else self.under = max(0, (self.under or 0) - dt * 0.25) end   -- (bobbing at the top counts too)
        -- a drink of healing when they're hurt
        self.sip = max(0, (self.sip or 0) - dt)
        if self:get_health() < 26 and self.sip <= 0 then
            self.sip = 6
            if self.set_health then self:set_health(min(26, self:get_health() + 4)) end
            mcl.sound("mcl_potions_drinking", { x, y + 1.5, z }, 0.7)
        end
        self.cooldown = max(0, (self.cooldown or 2) - dt)
        local name, px, py, pz, foe = mcl.prey(self, 16, dt)
        if foe or (name and self:can_see_player(name)) then
            local d = self:distance_to(px, py, pz)
            if d > 9 then self:go_to(px, py, pz, 1.8)
            else
                self:stop()
                self:look_at(px, pz)
                if self.cooldown <= 0 then
                    self.cooldown = 3
                    local potion = "harming"
                    if d >= 7 and not self.slowed then potion, self.slowed = "slowness", true
                    elseif not self.poisoned then potion, self.poisoned = "poison", true
                    elseif d < 3 and random(4) == 1 then potion = "weakness" end
                    lob(self, potion, px, py, pz)
                end
            end
        else
            self.slowed, self.poisoned = nil, nil
            wander(self, dt)
        end
        animate(self)
    end,
})

-- the witch's hut keeps one (witch_floor is in mcl_temples, with the other marks of its buildings)
engine.register_abm({ label = "witches at home", nodenames = { "witch_floor" }, interval = 20, chance = 1,
    run_at_every_load = true,
    action = function(x, y, z)
        if difficulty and difficulty.get and difficulty.get() == "peaceful" then return end
        if #entities.in_radius(x + 0.5, y + 1, z + 0.5, 24, "mcl:witch") == 0 then
            entities.spawn("mcl:witch", x + 0.5, y + 1.05, z + 0.5)
        end
    end })

-- ---- zombie villagers ----
local function hearts(x, y, z) mcl.tell_all("hearts", x, y + 2.2, z) end
entities.register("mcl:zombie_villager", {
    hitbox = { 0.6, 1.9 }, health = 20, model = "zombie_villager.geo.json", texture = "mcl_zombie_villager.png",
    animations = "villager.animation.json", scale = 0.94, despawn = true, drops = { { "rotten_flesh", 0, 2 } },
    on_spawn = function(self, data)
        -- (one that was a villager, or is on the mend, stays)
        if data and data.cure then self.data.cure = data.cure end
        if not self.data.job then self.data.job = ({ "farmer", "librarian", "priest", "smith", "butcher", "nitwit" })[random(6)] end
    end,
    on_punch = punched("zombie"),
    on_death = function(self, killer)
        local x, y, z = self:get_pos()
        voice("zombie", "death", x, y, z)
        reward(self, killer, 5)
    end,
    on_right_click = function(self, player, held)
        if held ~= "golden_apple" or not self.weak or self.data.cure then return end
        self.data.cure = random(120, 300)
        self.data.cured_by = player
        if not mcl.player_creative(player) then mcl.tell(player, "use_held", "golden_apple") end
        local x, y, z = self:get_pos()
        mcl.sound("mcl_potions_drinking", { x, y + 1, z }, 1, 0.6)
    end,
    on_step = function(self, dt)
        if self.shown_job ~= self.data.job and self.data.job then        -- (1.9: dressed for what they were)
            self.shown_job = self.data.job
            self:set_model("zombie_villager.geo.json", "mcl_zombie_" .. self.data.job .. ".png")
        end
        local x, y, z = self:get_pos()
        if self.weak then self.weak = self.weak > dt and self.weak - dt or nil end
        if self.data.cure then
            self.data.cure = self.data.cure - dt
            -- it shakes while it mends
            self:set_yaw((self:get_yaw() or 0) + (random() - 0.5) * 30)
            if self.data.cure <= 0 then
                self:remove()
                if self.data.cured_by then mcl.fire(mcl.on_cured, self.data.cured_by) end
                entities.spawn("mcl:villager", x, y, z, { job = self.data.job or "farmer" })
                hearts(x, y, z)
                return
            end
        end
        burn_in_daylight(self, dt)
        if not self:is_alive() then return end
        if not melee(self, dt, 2.3, 3, "A zombie villager got you") then wander(self, dt) end
        animate(self)
    end,
})
mcl.on_cured = mcl.on_cured or {}          -- (who gave the apple), where the world runs
entities.register_spawn({ name = "mcl:zombie_villager", max_light = 7, when = "any", chance = 0.008,
    group = { 1, 1 }, max_nearby = 2 })

-- a zombie that kills a villager raises them again (half the time, always on hard)
function mcl.villager_killed(x, y, z, job)
    local level = difficulty and difficulty.get and difficulty.get() or "normal"
    if level == "hard" or (level == "normal" and random(2) == 1) then
        local e = entities.spawn("mcl:zombie_villager", x, y, z)
        if e then e.data.job = job end
    end
end

-- ---- the Wither ----
local HEALTH = 300
local function end_of(self)
    for name in pairs(self.shown or {}) do hud.hide(name, "mcl:wither") end
    self.shown = {}
end
local function bar(self, part)
    self.shown = self.shown or {}
    local x, y, z = self:get_pos()
    local here = {}
    for _, p in ipairs(entities.get_players()) do
        if self:distance_to(p.x, p.y, p.z) < 48 then
            here[p.name] = true
            if self.shown[p.name] ~= nil and self.bar_title ~= (self.data.name or "Wither") then self.shown[p.name] = nil end
            if not self.shown[p.name] then hud.bossbar(p.name, "mcl:wither", self.data.name or "Wither", part, "#8030c0")
            else hud.update(p.name, "mcl:wither", { progress = part }) end
        end
    end
    for name in pairs(self.shown) do if not here[name] then hud.hide(name, "mcl:wither") end end
    self.shown, self.bar_title = here, self.data.name or "Wither"
end

local function griefing() return engine.get_shared("gamerule.mobGriefing") ~= "false" end

-- what a skull does when it lands
local function burst(self, hit_name)
    if self.burst then return end
    self.burst = true
    local x, y, z = self:get_pos()
    self:remove()
    if hit_name then
        if entities.damage_player(hit_name, 8, "You were withered away") ~= "blocked" then
            mcl.tell(hit_name, "withered", 10)
        end
    end
    explosions.explode(x, y, z, { power = 1, source = "a wither skull", breaks_blocks = griefing() })
end
local function abs_near(dx, dy, dz) return math.abs(dx) < 0.7 and math.abs(dy) < 1.1 and math.abs(dz) < 0.7 end
entities.register("mcl:wither_skull", {
    hitbox = { 0.35, 0.35 }, health = 1, gravity = false, despawn = true, drops = {}, knockback = false,
    model = "wither_shot.geo.json", texture = "mcl_wither.png", collides = false, solid = false,
    on_punch = function(self) burst(self) return true end,
    on_step = function(self, dt)
        if not self.dir then self:remove() return end
        self.age = (self.age or 0) + dt
        local x, y, z = self:get_pos()
        if self.age > 6 then self:remove() return end
        local d = self.dir
        self:set_velocity(d[1] * 10, d[2] * 10, d[3] * 10)
        self:look_at(x + d[1], z + d[3])
        for _, p in ipairs(entities.get_players()) do
            if not mcl.player_creative(p.name) and abs_near(p.x - x, p.y + 0.9 - y, p.z - z) then burst(self, p.name) return end
        end
        for _, e in ipairs(entities.in_radius(x, y, z, 1.1)) do
            if e.name ~= "mcl:wither" and e.name ~= "mcl:wither_skull" and e.name:find("^mcl:") then
                local ex, ey, ez = e:get_pos()
                e:damage(8)
                -- (1.14) where the wither kills something, a wither rose takes root (or drops)
                if (e:get_health() or 0) <= 0 and (engine.get_block_id("wither_rose") or 0) ~= 0 then
                    local bx, by, bz = math.floor(ex), math.floor(ey + 0.1), math.floor(ez)
                    local under = engine.get_block_name(bx, by - 1, bz)
                    if (not mcl.rule or mcl.rule("mobGriefing")) and engine.get_block_name(bx, by, bz) == "air"
                        and (under == "grass" or under == "dirt" or under == "podzol" or under == "soul_sand" or under == "netherrack") then
                        engine.set_block(bx, by, bz, "wither_rose")
                    else
                        engine.drop_item("wither_rose", 1, ex, ey + 0.5, ez)
                    end
                end
                burst(self)
                return
            end
        end
        if solid(x + d[1] * 0.4, y + d[2] * 0.4, z + d[3] * 0.4) then burst(self) end
    end,
})

local function shoot(self, hx, hy, tx, ty, tz)
    local x, y, z = self:get_pos()
    x, y = x + hx, y + hy
    local dx, dy, dz = tx - x, ty - y, tz - z
    local l = max(0.1, sqrt(dx * dx + dy * dy + dz * dz))
    local s = entities.spawn("mcl:wither_skull", x + dx / l * 1.2, y + dy / l * 1.2, z + dz / l * 1.2)
    if s then s.dir = { dx / l, dy / l, dz / l } end
    voice("wither", "attack", x, y, z)
end

local UNDEAD = { ["mcl:zoglin"] = true, ["mcl:zombie"] = true, ["mcl:skeleton"] = true, ["mcl:zombie_pigman"] = true, ["mcl:wither_skeleton"] = true,
                 ["mcl:zombie_villager"] = true, ["mcl:wither"] = true, ["mcl:wither_skull"] = true }
local function creature_near(self, range)
    local x, y, z = self:get_pos()
    local best, near = nil, range
    for _, e in ipairs(entities.in_radius(x, y, z, range)) do
        if e.name:find("^mcl:") and not UNDEAD[e.name] and e.name ~= "mcl:framed" and e.name ~= "mcl:end_crystal" then
            local d = self:distance_to(e:get_pos())
            if d < near then best, near = e, d end
        end
    end
    return best
end

-- the blocks round it go when it has been hurt
local UNBREAKABLE = { bedrock = true, obsidian = true, end_portal = true, end_portal_frame = true, command_block = true, air = true,
    command_block_cond = true, repeat_command_block = true, repeat_command_block_cond = true, chain_command_block = true,
    chain_command_block_cond = true }
local function smash(x, y, z)
    for dx = -1, 1 do
        for dy = 0, 3 do
            for dz = -1, 1 do
                local bx, by, bz = floor(x) + dx, floor(y) + dy, floor(z) + dz
                local n = engine.get_block_name(bx, by, bz)
                if not UNBREAKABLE[n] and n ~= "water" and n ~= "lava" and n ~= "end_gateway" and not n:find("piston_head", 1, true) then
                    engine.set_block(bx, by, bz, "air")
                    engine.drop_item(n, 1, bx + 0.5, by + 0.3, bz + 0.5)
                end
            end
        end
    end
end

entities.register("mcl:wither", {
    hitbox = { 1.4, 3.2 }, health = HEALTH, model = "wither.geo.json", texture = "mcl_wither.png",
    scale = 1.8, despawn = false, gravity = false, fire_immune = true, knockback = false, drops = {}, portals = false,
    on_punch = function(self, who)
        if (self.data.charging or 0) > 0 then return true end          -- (nothing touches it while it gathers)
        mcl.hurt_by(self, who)
        self.break_in = 1
        local x, y, z = self:get_pos()
        voice("wither", "hurt", x, y, z)
    end,
    on_death = function(self, killer)
        local x, y, z = self:get_pos()
        end_of(self)
        voice("wither", "death", x, y, z, 1)
        engine.drop_item("nether_star", 1, x, y + 1, z)
        reward(self, killer, 50)
    end,
    on_step = function(self, dt)
        local x, y, z = self:get_pos()
        local c = self.data.charging or 0
        if c > 0 then                                   -- gathering strength: it can't be hurt, then it bursts out
            self.data.charging = c - dt
            self:set_velocity(0, 0, 0)
            self:set_texture_safe(floor(c * 4) % 2 == 0)
            self:set_yaw((self:get_yaw() or 0) + dt * 200)
            if self.set_health then self:set_health(HEALTH - (HEALTH - 100) * min(1, c / 11)) end
            bar(self, 1 - min(1, c / 11))
            if self.data.charging <= 0 then
                self:set_texture_safe(false)
                explosions.explode(x, y + 1.5, z, { power = 7, source = "the Wither", breaks_blocks = griefing() })
                voice("wither", "idle", x, y, z, 1)
            end
            return
        end
        local half = self:get_health() <= HEALTH / 2
        bar(self, max(0, self:get_health() / HEALTH))
        if half then                                    -- its armour: arrows glance off
            for _, a in ipairs(entities.in_radius(x, y + 1.6, z, 2.4, "mcl:arrow")) do a:remove() end
        end
        -- it heals, slowly
        self.mend = (self.mend or 0) + dt
        if self.mend >= 1 then
            self.mend = 0
            if self.set_health then self:set_health(min(HEALTH, self:get_health() + 1)) end
        end
        if self.break_in then
            self.break_in = self.break_in - dt
            if self.break_in <= 0 then self.break_in = nil; if griefing() then smash(x, y, z) end end
        end
        self.quiet = (self.quiet or 3) - dt
        if self.quiet <= 0 then self.quiet = 5 + random() * 6; voice("wither", "idle", x, y, z) end

        -- the big head hunts players, the little ones any living thing
        local name, px, py, pz, foe = mcl.prey(self, 40, dt)
        local other = creature_near(self, 20)
        local tx, ty, tz
        if px then tx, ty, tz = px, py, pz elseif other then tx, ty, tz = other:get_pos() end
        local vx, vy, vz = 0, 0, 0
        if tx then
            local dx, dz = tx - x, tz - z
            local flat = max(0.1, sqrt(dx * dx + dz * dz))
            if flat > 9 then vx, vz = dx / flat * 4, dz / flat * 4 end
            vy = max(-3, min(3, (ty + (half and 0.5 or 5) - y)))
            self:look_at(tx, tz)
            self.main = (self.main or 2) - dt
            if self.main <= 0 then self.main = 2; shoot(self, 0, 2.8, tx, ty + 1, tz) end
        else
            if solid(x, y - 2, z) then vy = 1 elseif not solid(x, y - 6, z) then vy = -1 end
        end
        if other then
            self.side = (self.side or 3) - dt
            if self.side <= 0 then
                self.side = 3
                local ox, oy, oz = other:get_pos()
                shoot(self, random() < 0.5 and -1.6 or 1.6, 2.4, ox, oy + 0.6, oz)
            end
        end
        self:set_velocity(vx, vy, vz)
    end,
})

-- flashing while it gathers
local function skin_of(white) return white and "mcl_wither_invulnerable.png" or "mcl_wither.png" end
local function flash(me, white)
    if me.white ~= white then me.white = white; me:set_model("wither.geo.json", skin_of(white)) end
end
do
    local def = entities._defs["mcl:wither"]
    local spawned = def.on_spawn
    def.on_spawn = function(self, data)
        if spawned then spawned(self, data) end            -- (this makes self.data)
        if not data then self.data.charging = 11 end
    end
    local step = def.on_step
    def.on_step = function(self, dt)
        self.set_texture_safe = self.set_texture_safe or flash
        return step(self, dt)
    end
end

-- soul sand in a T with three wither skeleton skulls along the top
mcl.on_wither_spawned = mcl.on_wither_spawned or {}       -- (who put the last skull on)
local SKULL = { wither_skeleton_skull = true, wither_skeleton_skull_wall = true }
local BASE = { soul_sand = true, soul_soil = true }          -- (1.16: either)
local function try_summon(x, y, z)
    for _, axis in ipairs({ { 1, 0 }, { 0, 1 } }) do
        local ax, az = axis[1], axis[2]
        for offset = -1, 1 do
            local cx, cz = x - ax * offset, z - az * offset          -- the middle skull
            local whole = true
            for i = -1, 1 do
                whole = whole and SKULL[engine.get_block_name(cx + ax * i, y, cz + az * i)]
                    and BASE[engine.get_block_name(cx + ax * i, y - 1, cz + az * i)]
            end
            if whole and BASE[engine.get_block_name(cx, y - 2, cz)] then
                for i = -1, 1 do
                    engine.set_block(cx + ax * i, y, cz + az * i, "air")
                    engine.set_block(cx + ax * i, y - 1, cz + az * i, "air")
                end
                engine.set_block(cx, y - 2, cz, "air")
                entities.spawn("mcl:wither", cx + 0.5, y - 1.8, cz + 0.5)
                mcl.sound("mobs_mc_wither_spawn", { cx + 0.5, y, cz + 0.5 }, 1)
                return true
            end
        end
    end
    return false
end
local previous_placed = on_block_placed
function on_block_placed(x, y, z, block, player, ...)
    if SKULL[block] and mcl.authority() and not (difficulty and difficulty.get and difficulty.get() == "peaceful") then
        if try_summon(x, y, z) and player and player ~= "" then mcl.fire(mcl.on_wither_spawned, player) end
    end
    if previous_placed then return previous_placed(x, y, z, block, player, ...) end
end
mcl.try_wither = try_summon

-- ---- /summon ----
local KINDS = { "bat", "witch", "wither", "wither_skeleton", "zombie_villager" }
for _, k in ipairs(KINDS) do mcl.summonable[k] = 1 end
mcl.summonable.wither = 3
local previous_chat = on_chat_command
function on_chat_command(text, ...)
    local kind = text:match("^/?summon%s+([%a_]+)%s*$")
    for _, k in ipairs(KINDS) do
        if kind == k then mcl.ask_world("summon", kind) return true end
    end
    if previous_chat then return previous_chat(text, ...) end
    return false
end

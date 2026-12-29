-- 1.11: the illagers (vindicators and evokers), the vexes and fangs an evoker calls up, and the totem of undying.
local effects = require("effects")
local floor, random, sqrt, sin, cos, pi = math.floor, math.random, math.sqrt, math.sin, math.cos, math.pi

mcl.item("totem_of_undying", "Totem of Undying", "mcl_totem.png")
mcl.stack_size.totem_of_undying = 1

local ILLAGER = { ["mcl:vindicator"] = true, ["mcl:evoker"] = true, ["mcl:vex"] = true, ["mcl:evocation_fang"] = true,
                   ["mcl:illusioner"] = true, ["mcl:illusion"] = true }
local function level() return difficulty and difficulty.get and difficulty.get() or "normal" end
local function sound(self, name, gain, pitch)
    local x, y, z = self:get_pos()
    mcl.sound(name, { x, y + 1, z }, gain or 1, pitch)
end

-- who it is after: a player, something that hurt it, or else a villager
local function target(self, reach, dt)
    local name, px, py, pz, foe = mcl.prey(self, reach, dt)
    if foe and ILLAGER[foe.name] then self.grudge, foe, px = nil, nil, nil end
    if name or foe then return name, px, py, pz, foe end
    local x, y, z = self:get_pos()
    local v = entities.in_radius(x, y, z, reach, "mcl:villager")[1]
    if v then
        local vx, vy, vz = v:get_pos()
        return nil, vx, vy, vz, v
    end
end
local function strike(self, name, foe, amount)
    if name then
        entities.damage_player(name, amount, "An " .. (self.name == "mcl:evoker" and "Evoker" or "Vindicator") .. " got you", self.id)
    elseif foe then foe:damage(amount, self) end
end

local function dress(self, model, held)
    if self.model_now ~= model then
        self.model_now = model
        self:set_model(model .. ".geo.json", "mcl_" .. self.name:sub(5) .. ".png")
        self.held_now = nil
    end
    if held and self.held_now ~= held then self.held_now = held self:set_held_item(held) end
end

local function moving(self)
    local vx, _, vz = self:get_velocity()
    return vx * vx + vz * vz > 0.09
end

local function roam(self, dt)
    if self:path_state() == "following" then return end
    self.wait = (self.wait or random() * 5) - dt
    if self.wait <= 0 then self.wait = 5 + random() * 5 self:wander(8, 1) end
end

-- ---- vindicators ----
local AXE = { peaceful = 0, easy = 7, normal = 13, hard = 19 }

entities.register("mcl:vindicator", {
    hitbox = { 0.6, 1.95 }, health = 24, model = "illager.geo.json", texture = "mcl_vindicator.png",
    animations = "illager.animation.json", hand_bone = "arm0", despawn = true, voice = "pillager",
    drops = { { "emerald", 0, 1 } },
    on_spawn = function(self) self.wields_axe = true end,        -- (an axe knocks a shield down)
    on_step = function(self, dt)
        self.wields_axe = true
        local x, y, z = self:get_pos()
        local name, px, py, pz, foe = target(self, 16, dt)
        if not px and self.data.name == "Johnny" then             -- anything that moves
            for _, e in ipairs(entities.in_radius(x, y, z, 12)) do
                if e.id ~= self.id and e.damage and not ILLAGER[e.name] and e.name ~= "__item" and e.get_health and e:get_health() > 0 then
                    px, py, pz = e:get_pos() foe = e break
                end
            end
        end
        self.cooldown = math.max(0, (self.cooldown or 0) - dt)
        if px then
            dress(self, "illager_armed", "iron_axe")
            if self:distance_to(px, py, pz) < 1.9 then
                self:stop() self:look_at(px, pz)
                self:set_animation("ready")
                if self.cooldown <= 0 then
                    self.cooldown = 1
                    strike(self, name, foe, AXE[level()] or 13)
                end
            else
                self.plan = (self.plan or 0) - dt
                if self.plan <= 0 then self.plan = 0.5 self:go_to(px, py, pz, 3.5) end
                self:set_animation("chase")
            end
        else
            dress(self, "illager")
            roam(self, dt)
            self:set_animation(moving(self) and "walk" or "idle")
        end
    end,
    on_death = function(self)
        if random() < 0.085 then
            local x, y, z = self:get_pos()
            entities.drop_item("iron_axe|" .. tools.with_data("", "wear", 0), 1, x, y + 0.8, z)
        end
    end,
})

-- ---- the fangs ----
local FANG_HURT = "You were killed by magic"
mcl.unarmoured = mcl.unarmoured or {}
mcl.unarmoured[FANG_HURT] = true

entities.register("mcl:evocation_fang", {
    hitbox = { 0.5, 0.8 }, health = 1, model = "fangs.geo.json", texture = "mcl_evoker_fangs.png",
    animations = "fangs.animation.json", gravity = false, collides = false, knockback = false, solid = false,
    on_spawn = function(self, given)
        if type(given) == "table" then self.data.delay, self.data.floor = given.delay, given.floor
        else self:remove() end                                    -- (none is kept in a save)
    end,
    on_punch = function() return true end,
    on_step = function(self, dt)
        local d = self.data
        if not d.delay then self:remove() return end
        self.t = (self.t or 0) + dt
        local x, y, z = self:get_pos()
        d.floor = d.floor or y + 1.2                                  -- (it waits out of sight, below)
        if self.t < d.delay then return end
        local up = math.min(1, (self.t - d.delay) / 0.15)
        self:set_pos(x, d.floor - 1.2 + 1.2 * up, z)
        if not self.out then
            self.out = true
            self:set_animation("bite")
            mcl.sound("default_tool_breaks", { x, d.floor, z }, 0.6, 0.6)
        end
        if not self.bitten and self.t > d.delay + 0.25 then
            self.bitten = true
            for _, p in ipairs(entities.get_players()) do
                if math.abs(p.x - x) < 0.85 and math.abs(p.z - z) < 0.85 and math.abs(p.y - d.floor) < 1.5 then
                    entities.damage_player(p.name, 6, FANG_HURT, self.id)
                end
            end
            for _, e in ipairs(entities.in_radius(x, d.floor + 0.5, z, 1.1)) do
                if e.id ~= self.id and not ILLAGER[e.name] and e.name ~= "__item" and e.damage then e:damage(6) end
            end
        end
        if self.t > d.delay + 1 then self:remove() end
    end,
})

-- the floor under a point near height y (nil: none close by)
local function ground(x, y, z)
    for dy = 1, -3, -1 do
        local by = floor(y) + dy
        if engine.is_opaque(floor(x), by - 1, floor(z)) and not engine.is_opaque(floor(x), by, floor(z)) then return by end
    end
end
local function fang(x, y, z, yaw, delay)
    local gy = ground(x, y, z)
    if not gy then return end
    local e = entities.spawn("mcl:evocation_fang", x, gy - 1.2, z, { delay = delay, floor = gy })
    if e then e:set_yaw(yaw) end
end
local function fangs_at(self, px, py, pz)
    local x, y, z = self:get_pos()
    local a = math.atan(pz - z, px - x)
    local from = math.min(y, py)
    if (px - x) ^ 2 + (pz - z) ^ 2 < 9 then                       -- close: two rings round itself
        for i = 0, 4 do
            local b = a + i * pi * 2 / 5
            fang(x + cos(b) * 1.5, from, z + sin(b) * 1.5, math.deg(b), 1.0)
        end
        for i = 0, 7 do
            local b = a + i * pi / 4 + 1.256
            fang(x + cos(b) * 2.5, from, z + sin(b) * 2.5, math.deg(b), 1.15)
        end
    else                                                          -- further: a line of sixteen running out at them
        for i = 1, 16 do
            fang(x + cos(a) * 1.25 * i, from, z + sin(a) * 1.25 * i, math.deg(a), 1.0 + i * 0.05)
        end
    end
end
mcl.evoker_fangs = fangs_at

-- ---- vexes ----
local SWORD = { peaceful = 0, easy = 5, normal = 9, hard = 13 }

entities.register("mcl:vex", {
    hitbox = { 0.45, 0.8 }, health = 14, model = "vex.geo.json", texture = "mcl_vex.png",
    animations = "vex.animation.json", voice = "vex", hand_bone = "arm0", gravity = false, collides = false, despawn = false,
    drops = {},
    on_spawn = function(self, given)
        if type(given) == "table" then self.data.life = given.life end
        self:set_scale(0.42, true)
        self:set_held_item("iron_sword")
    end,
    on_step = function(self, dt)
        local d = self.data
        local x, y, z = self:get_pos()
        if d.life then                                            -- the ones an evoker calls do not last
            d.life = d.life - dt
            if d.life <= 0 then
                self.fade = (self.fade or 0) - dt
                if self.fade <= 0 then self.fade = 1 self:damage(1) if not self:is_alive() then return end end
            end
        end
        d.home = d.home or { x, y, z }
        local name, px, py, pz, foe = target(self, 20, dt)
        self.wait = (self.wait or 1 + random() * 3) - dt
        local goal, speed = nil, 3
        if self.charging then
            if not px then self.charging = nil
            else
                goal, speed = { px, py + 1, pz }, 9
                self.charging = self.charging - dt
                if (px - x) ^ 2 + (py + 1 - y) ^ 2 + (pz - z) ^ 2 < 1.2 then
                    strike(self, name, foe, SWORD[level()] or 9)
                    self.charging, self.wait = nil, 2 + random() * 3
                elseif self.charging <= 0 then self.charging, self.wait = nil, 2 end
            end
        else
            if px and self.wait <= 0 then
                self.charging = 3
                sound(self, "mobs_mc_vex_hurt", 0.8, 1.4)
            end
            if not d.drift or self.wait <= 0 or random() < dt / 2 then
                local h = d.home
                if px then h = { px, py + 2, pz } end
                d.drift = { h[1] + random(-5, 5), h[2] + random(-1, 3), h[3] + random(-5, 5) }
            end
            goal = d.drift
        end
        local skin = self.charging and "mcl_vex_charging.png" or "mcl_vex.png"
        if skin ~= self.skin then self.skin = skin self:set_model("vex.geo.json", skin) end
        self:set_animation(self.charging and "charge" or "idle")
        if goal then
            local dx, dy, dz = goal[1] - x, goal[2] - y, goal[3] - z
            local far = sqrt(dx * dx + dy * dy + dz * dz)
            if far > 0.2 then
                local v = math.min(speed, far * 4)
                self:set_velocity(dx / far * v, dy / far * v, dz / far * v)
                self:set_yaw(math.deg(math.atan(dz, dx)))
            else self:set_velocity(0, 0, 0) end
        end
    end,
})

-- ---- evokers ----
local function cast(self, what, seconds, warm)
    self.casting = { what = what, left = seconds, warm = warm }
    self:stop()
    sound(self, "mcl_enchanting_enchant", 0.8, what == "wololo" and 1.4 or 0.8)
end

local function summon_vexes(self)
    local x, y, z = self:get_pos()
    if #entities.in_radius(x, y, z, 16, "mcl:vex") >= 8 then return end
    for _ = 1, 3 do
        entities.spawn("mcl:vex", x + random(-2, 2), y + 1 + random(), z + random(-2, 2), { life = 30 + random(0, 89) })
    end
end

local function blue_sheep(self)
    local x, y, z = self:get_pos()
    for _, e in ipairs(entities.in_radius(x, y, z, 16, "mcl:sheep")) do
        if e.data.colour == "blue" then return e end
    end
end

function mcl.game_cmd.spell(x, y, z)
    if particles and particles.spawn then
        particles.spawn({ pos = { x, y, z }, texture = "mcl_smoke_particle.png", amount = 3, spread = { 0.7, 0.2, 0.7 },
            velocity = { 0, 0.7, 0 }, gravity = -0.3, life = 0.8, size = 0.1 })
    end
end

entities.register("mcl:evoker", {
    hitbox = { 0.6, 1.95 }, health = 24, model = "illager.geo.json", texture = "mcl_evoker.png",
    animations = "illager.animation.json", despawn = true, voice = "pillager", drops = { { "emerald", 0, 1 } },
    on_step = function(self, dt)
        self.fang_wait = (self.fang_wait or 1) - dt
        self.vex_wait = (self.vex_wait or 3) - dt
        self.wololo_wait = (self.wololo_wait or 2) - dt
        local x, y, z = self:get_pos()
        local name, px, py, pz, foe = target(self, 16, dt)
        if px and name and not self:can_see_player(name) and not self.seen then px = nil end
        self.seen = px ~= nil
        local c = self.casting
        if c then
            dress(self, "illager_armed")
            self:set_animation("cast")
            if px then self:look_at(px, pz) end
            self.puff = (self.puff or 0) - dt
            if self.puff <= 0 then self.puff = 0.15 mcl.tell_all("spell", x, y + 2, z) end
            if c.warm then
                c.warm = c.warm - dt
                if c.warm <= 0 then
                    c.warm = nil
                    if c.what == "vex" then summon_vexes(self)
                    elseif c.what == "fang" and px then fangs_at(self, px, py, pz)
                    elseif c.what == "wololo" then
                        local s = blue_sheep(self)
                        if s then s.data.colour = "red" end
                    end
                end
            end
            c.left = c.left - dt
            if c.left <= 0 then self.casting = nil end
            return
        end
        dress(self, "illager")
        if px then
            local far = self:distance_to(px, py, pz)
            if self.vex_wait <= 0 and #entities.in_radius(x, y, z, 16, "mcl:vex") < 8 then
                self.vex_wait = 17
                cast(self, "vex", 4, 1)
            elseif self.fang_wait <= 0 then
                self.fang_wait = 5
                cast(self, "fang", 2, 0.5)
            elseif far < 8 then                                   -- it keeps its distance
                local a = math.atan(z - pz, x - px)
                if self:path_state() ~= "following" then self:go_to(x + cos(a) * 6, y, z + sin(a) * 6, 2.2) end
            elseif far > 14 then
                if self:path_state() ~= "following" then self:go_to(px, py, pz, 1.8) end
            else self:stop() self:look_at(px, pz) end
        else
            if self.wololo_wait <= 0 then
                self.wololo_wait = 7
                if blue_sheep(self) then cast(self, "wololo", 3, 1) return end
            end
            roam(self, dt)
        end
        self:set_animation(moving(self) and "walk" or "idle")
    end,
    on_death = function(self)
        local x, y, z = self:get_pos()
        entities.drop_item("totem_of_undying", 1, x, y + 0.8, z)
    end,
})

-- ---- the illusioner: in Minecraft's files (1.12) but never met there; in Mineclonia's mansions it is ----
-- A hooded archer that sees through walls, blinds whoever it has just set on, and hides itself behind four
-- copies of itself. Only the real one (unseen) shoots and can be hurt.
effects.register("mcl:blindness", { title = "Blindness", color = { 0.12, 0.12, 0.14 } })
local blind = false
function mcl.blinded() return blind end
function mcl.game_cmd.blinded() effects.apply(nil, "mcl:blindness", { duration = 20 }) end
local previous_sight = on_update
function on_update(dt, ...)
    if previous_sight then previous_sight(dt, ...) end
    if not (fog and fog.set_veil) then return end
    local now = engine.is_in_game() and effects.has(nil, "mcl:blindness") ~= nil
    if now then fog.set_veil(0.8, 6, 0.0, 0.0, 0.0)          -- (the dark closes to a few blocks)
    elseif blind then fog.clear_veil() end
    blind = now
end

local SPREAD = { { 2.4, 0.6 }, { -0.7, 2.4 }, { -2.4, -0.6 }, { 0.7, -2.4 } }     -- where the four copies stand

entities.register("mcl:illusion", {                              -- one copy: a picture, moved by its owner
    hitbox = { 0.02, 0.02 }, health = 1, model = "illusioner_armed.geo.json", texture = "mcl_illusioner.png",
    animations = "illager.animation.json", hand_bone = "arm0", gravity = false, collides = false, knockback = false,
    solid = false,
    on_spawn = function(self, given) if not given then self:remove() end end,      -- (none is kept in a save)
    on_punch = function() return true end,
    on_step = function(self, dt)
        self.alone = (self.alone or 0) + dt
        if self.alone > 0.5 then self:remove() end               -- its owner has stopped moving it: gone
    end,
})

local function vanish_copies(self)
    for _, c in ipairs(self.copies or {}) do if c:is_alive() then c:remove() end end
    self.copies = nil
end
local function move_copies(self, dt, anim)
    local x, y, z = self:get_pos()
    self.copies = self.copies or {}
    self.spread = math.min(1, (self.spread or 0) + dt * (self.struck and 4 or 0))   -- (bunched until first hit)
    self.sway = (self.sway or 0) + dt
    for i, off in ipairs(SPREAD) do
        local c = self.copies[i]
        if not (c and c:is_alive()) then
            c = entities.spawn("mcl:illusion", x, y, z, { copy = i })
            self.copies[i] = c
            if c then c:set_held_item("bow") end
        end
        if c then
            local wave = 0.25 * sin(self.sway * 2 + i * 1.7)
            c:set_pos(x + off[1] * self.spread + wave * self.spread, y, z + off[2] * self.spread - wave * self.spread)
            c:set_yaw(self:get_yaw())
            c:set_animation(anim)
            c.alone = 0
        end
    end
end

entities.register("mcl:illusioner", {
    hitbox = { 0.6, 1.95 }, health = 32, model = "illusioner.geo.json", texture = "mcl_illusioner.png",
    animations = "illager.animation.json", hand_bone = "arm0", despawn = true, voice = "illusioner", drops = {},
    on_step = function(self, dt)
        self.shot_wait = (self.shot_wait or 1) - dt
        self.blind_wait = (self.blind_wait or 0) - dt
        self.mirror_wait = (self.mirror_wait or 0) - dt
        self.spell_wait = (self.spell_wait or 0.5) - dt
        if self.hidden then self.hidden = self.hidden - dt; if self.hidden <= 0 then self.hidden = nil end end
        local x, y, z = self:get_pos()
        local name, px, py, pz, foe = target(self, 16, dt)                        -- (walls do not hide you from it)
        local c = self.casting
        if c then
            c.left = c.left - dt
            if c.left <= 0 then
                self.casting = nil
                if c.what == "blind" then mcl.tell(c.who, "blinded")
                else self.hidden, self.spread, self.struck = 60, 0, false end
            end
        elseif px and self.spell_wait <= 0 then
            local hard = level() == "hard" or level() == "normal"
            if name and hard and self.blinded_one ~= name and self.blind_wait <= 0 then
                self.blinded_one, self.blind_wait, self.spell_wait = name, 9, 2
                self.casting = { what = "blind", who = name, left = 1 }
                sound(self, "mcl_made_illusion_blind", 0.9)
            elseif not self.hidden and self.mirror_wait <= 0 then
                self.mirror_wait, self.spell_wait = 17, 2
                self.casting = { what = "mirror", left = 1 }
                sound(self, "mcl_made_illusion_mirror", 0.9)
            end
        end
        local anim = "idle"
        if self.casting then
            anim = "cast"
            self:stop()
            if px then self:look_at(px, pz) end
            self.puff = (self.puff or 0) - dt
            if self.puff <= 0 then self.puff = 0.15 mcl.tell_all("spell", x, y + 2, z) end
        elseif px then
            anim = "aim"
            local far = self:distance_to(px, py, pz)
            self.turn = (self.turn or 0) - dt
            if self.turn <= 0 then self.turn = 1 + random() * 2 self.side = random() < 0.5 and -1 or 1 end
            self.plan = (self.plan or 0) - dt
            if self.plan <= 0 then                                    -- round its mark, holding its distance
                self.plan = 0.4
                local a = math.atan(z - pz, x - px) + (self.side or 1) * 0.5
                local keep = math.max(7, math.min(11, far))
                self:go_to(px + cos(a) * keep, y, pz + sin(a) * keep, 3.2)
            end
            self:look_at(px, pz)
            if self.shot_wait <= 0 then
                self.shot_wait = 1
                local dx, dy, dz = px - x, (py + 1.2) - (y + 1.5), pz - z
                local flat = sqrt(dx * dx + dz * dz)
                dy = dy + flat * flat * 20 / (2 * 28 * 28)
                local f = 0.7 / math.max(0.1, flat)
                ranged.shoot("mcl:arrow", "illusioner", { x + dx * f, y + 1.5, z + dz * f }, { dx, dy, dz },
                    { speed = 28, spread = level() == "hard" and 1.2 or 3, owner_id = self.id, damage = 3 })
                mcl.sound("mcl_bows_bow_shoot", { x, y + 1.5, z }, 0.8)
            end
        else
            self.blinded_one = nil
            roam(self, dt)
            if moving(self) then anim = "walk" end
        end
        -- what is seen of it: unseen behind its copies, hooded with arms folded, or with the bow out
        if self.hidden and px then
            dress(self, "illusioner_hidden", "")
            move_copies(self, dt, anim)
        else
            vanish_copies(self)
            if px then dress(self, "illusioner_armed", "bow") else dress(self, "illusioner", "") end
            self:set_animation(anim)
        end
    end,
    on_punch = function(self)
        if self.copies then                        -- the copies snap back to it, then out again
            self.struck, self.spread = true, 0
            sound(self, "mcl_made_illusion_mirror", 0.5, 1.4)
        end
    end,
    on_death = function(self)
        vanish_copies(self)
        if random() < 0.085 then
            local x, y, z = self:get_pos()
            entities.drop_item("bow|" .. tools.with_data("", "wear", random(0, 300)), 1, x, y + 0.8, z)
        end
    end,
})

-- ---- eggs, /summon, and the places the mansion keeps for them ----
for _, k in ipairs({ { "vindicator", "Vindicator" }, { "evoker", "Evoker" }, { "vex", "Vex" }, { "illusioner", "Illusioner" } }) do
    mcl.summonable[k[1]] = 0.05
    mcl.add_spawn_egg(k[1], k[2])
end
for _, kind in ipairs({ "vindicator", "evoker", "illusioner" }) do
    engine.register_block(kind .. "_mark", 1, 1, 1, "mcl_void_blank.png", nil,
        { description = kind .. " mark", walkable = false, transparent = true, cutout = true, drops = "", in_creative = false,
          waterloggable = false, selection_box = { 0, 0, 0, 0, 0, 0 } })
    engine.register_abm({ label = kind .. " moves in", nodenames = { kind .. "_mark" }, interval = 1, chance = 1,
        action = function(x, y, z)
            local e = entities.spawn("mcl:" .. kind, x + 0.5, y + 0.05, z + 0.5)
            if e then
                e:set_persistent(true)                -- (a mansion's own stay for good)
                engine.set_block(x, y, z, "air")
            end
        end })
end

-- ---- the totem: in either hand, it stands between you and death ----
local rising = 0                              -- seconds left of the picture coming up the screen

function mcl.game_cmd.totem_burst(x, y, z)
    if particles and particles.spawn then
        particles.spawn({ pos = { x, y + 1, z }, texture = "mcl_totem_particle.png", amount = 40, spread = { 0.6, 0.8, 0.6 },
            velocity = { 0, 1.5, 0 }, gravity = 3, life = 1.4, size = 0.14 })
    end
    mcl.sound("mcl_totems_totem", { x, y + 1, z }, 1)
end
function mcl.world_cmd.totem_used(who)
    local x, y, z = mcl.player_pos(who)
    if x then mcl.tell_all("totem_burst", x, y, z) end
end

mcl.death_savers = mcl.death_savers or {}
mcl.death_savers[#mcl.death_savers + 1] = function(reason)
    reason = tostring(reason)
    if reason:find("out of the world", 1, true) or reason == "You were killed" then return false end   -- the void, /kill
    local slot = hotbar.get_active_slot()
    if hotbar.get_slot(slot) == "totem_of_undying" then hotbar.set_slot(slot, "air", 0)
    elseif hotbar.get_offhand and hotbar.get_offhand() == "totem_of_undying" then hotbar.set_offhand("")
    else return false end
    mcl.player.hp = 1
    effects.clear()
    effects.apply(nil, "base:regeneration", { level = 2, duration = 45 })
    effects.apply(nil, "mcl:absorption", { level = 2, duration = 5 })
    mcl.player.fire = 0
    rising = 1.6
    mcl.ask_world("totem_used")
    return true
end

local before_hud = render_hud
function render_hud(W, H, ...)
    if before_hud then before_hud(W, H, ...) end
    if rising > 0 then
        local t = 1 - rising / 1.6
        local size = H * (0.2 + 0.45 * math.min(1, t * 2.5))
        local swing = sin(t * pi * 4) * (1 - t) * W * 0.03
        ui.draw_image("mcl_totem.png", W / 2 - size / 2 + swing, H * (0.75 - 0.5 * math.min(1, t * 2)) - size / 3, size, size,
            { tint = { 1, 1, 1, math.min(1, rising * 2.5) } })
    end
end
local before_rise = on_update
function on_update(dt, ...)
    if rising > 0 then rising = rising - dt end
    if before_rise then return before_rise(dt, ...) end
end

-- what killing one is worth (only a player's kill pays)
for kind, worth in pairs({ vindicator = 5, evoker = 10, illusioner = 5, vex = 3 }) do
    local def = entities._defs["mcl:" .. kind]
    local death = def.on_death
    def.on_death = function(self, killer, ...)
        local keep = death and death(self, killer, ...)
        if not keep and killer and killer ~= "" then
            local x, y, z = self:get_pos()
            experience.drop(x, y, z, worth)
        end
        return keep
    end
end

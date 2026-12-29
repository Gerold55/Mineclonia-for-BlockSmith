-- Wolves (Beta 1.4). Wild ones leave you alone until you hit one; then the pack comes for you. Give one bones
-- until it takes to you. A tamed wolf sits or follows as you tell it, fights what you fight and what fights
-- you, heals with meat (its tail shows how it is) and takes a dye on its collar.
local DYES = {}
for _, c in ipairs(mcl.colours) do DYES[c .. "_dye"] = c end
local MEAT = { beef = 3, cooked_beef = 8, porkchop = 3, cooked_porkchop = 8, chicken = 2, cooked_chicken = 6,
    rotten_flesh = 4 }
local WILD_HP, TAME_HP = 8, 20
local floor, random = math.floor, math.random

local function sound_at(self, name, gain)
    local x, y, z = self:get_pos()
    mcl.sound(name, { x, y + 0.5, z }, gain or 0.8, 0.95 + random() * 0.1)
end
local function voice(self, event)
    local list = mcl.mob_sound_names("wolf", event)
    if #list > 0 then sound_at(self, list[random(#list)]) end
end

-- hearts for yes, smoke for no: seen by everyone
function mcl.game_cmd.wolf_fx(x, y, z, happy)
    if particles and particles.spawn then
        particles.spawn({ pos = { x, y + 0.9, z }, texture = happy and "mcl_heart_particle.png" or "mcl_smoke_particle.png",
            amount = 7, spread = { 0.5, 0.3, 0.5 }, velocity = { 0, 0.5, 0 }, gravity = 0, life = 1.0, size = 0.18,
            glow = happy })
    end
end
local function fx(self, happy)
    local x, y, z = self:get_pos()
    mcl.tell_all("wolf_fx", x, y, z, happy)
end

local function player_at(name)
    for _, p in ipairs(entities.get_players()) do if p.name == name then return p end end
end

local function look(self)
    local d = self.data
    local texture = d.owner and ("mcl_wolf_tame_" .. (d.collar or "red") .. ".png")
        or (self.angry and "mcl_wolf_angry.png") or "mcl_wolf.png"
    local shown = texture .. (d.baby and " young" or "")
    if shown ~= self.shown then
        self.shown = shown
        self:set_model(d.baby and "wolf_baby.geo.json" or "wolf.geo.json", texture)
    end
end

local function pose(self)
    local d = self.data
    local tail = self.angry and "hi" or "lo"
    if d.owner then
        local hp = self:get_health() / TAME_HP
        tail = hp > 0.7 and "hi" or hp > 0.35 and "mid" or "lo"
    end
    local what = d.sit and "sit" or self:path_state() == "following" and "walk" or "stand"
    self:set_animation(what .. "_" .. tail .. (d.baby and "_young" or ""))
end

local function alive(e) return e and e:is_alive() end

-- set the dogs on something
local function set_target(self, prey)
    if not prey or prey == self or self.data.sit then return end
    local name = prey.name
    if name == "mcl:creeper" then return end                                  -- never (Minecraft)
    if name == "mcl:wolf" and prey.data.owner == self.data.owner then return end
    self.prey, self.prey_time = prey, 20
end

local function beside(self, p)
    for _ = 1, 12 do
        local x, z = floor(p.x) + random(-2, 2), floor(p.z) + random(-2, 2)
        for dy = 1, -2, -1 do
            local y = floor(p.y) + dy
            if engine.is_opaque(x, y - 1, z) and engine.get_block_name(x, y, z) == "air"
                and engine.get_block_name(x, y + 1, z) == "air" then
                self:stop(); self:set_pos(x + 0.5, y, z + 0.5)
                return true
            end
        end
    end
end

local function chase(self, x, y, z, speed, dt)
    self.plan = (self.plan or 0) - dt
    if self.plan <= 0 then self.plan = 0.4; if not self:go_to(x, y, z, speed) then self:walk_to(x, z, speed, 1) end end
end

local function step(self, dt)
    local d = self.data
    local x, y, z = self:get_pos()
    self.cooldown = math.max(0, (self.cooldown or 0) - dt)
    self.quiet = (self.quiet or random() * 10) - dt
    if self.quiet <= 0 then
        self.quiet = 8 + random() * 12
        if self.angry then sound_at(self, "mobs_mc_wolf_growl") else voice(self, "idle") end
    end

    if not self.angry and not alive(self.prey) and not d.sit then          -- (1.8) they hunt skeletons
        self.sniff = (self.sniff or random()) - dt
        if self.sniff <= 0 then
            self.sniff = 1.5
            local bones = entities.in_radius(x, y, z, 14, "mcl:skeleton")[1]
            if bones then self.prey, self.prey_time = bones, 20 end
        end
    end

    if self.angry then                                     -- after a player
        self.anger = self.anger - dt
        local p = player_at(self.angry)
        if not p or self.anger <= 0 or mcl.player_creative(self.angry) then self.angry = nil; self:stop()
        else
            if self:distance_to(p.x, p.y, p.z) < 1.4 then
                self:stop(); self:look_at(p.x, p.z)
                if self.cooldown <= 0 then
                    self.cooldown = 1
                    entities.damage_player(self.angry, 2, "A wolf got you", self.id)
                end
            else chase(self, p.x, p.y, p.z, 3.6, dt) end
        end
    elseif alive(self.prey) and not d.sit then             -- after something else
        self.prey_time = self.prey_time - dt
        local px, py, pz = self.prey:get_pos()
        if self.prey_time <= 0 or self:distance_to(px, py, pz) > 24 then self.prey = nil; self:stop()
        elseif self:distance_to(px, py, pz) < 1.3 then
            self:stop(); self:look_at(px, pz)
            if self.cooldown <= 0 then self.cooldown = 1; self.prey:damage(4) if mcl.hurt_by then mcl.hurt_by(self.prey, self) end end
        else chase(self, px, py, pz, 3.6, dt) end
    elseif d.owner then
        self.prey = nil
        local p = player_at(d.owner)
        if d.sit or not p then self:stop()
        else
            local far = self:distance_to(p.x, p.y, p.z)
            if far > 12 then beside(self, p)
            elseif far > 3.5 then chase(self, p.x, p.y, p.z, 3.4, dt)
            elseif self:path_state() == "following" and far < 2.5 then self:stop() end
        end
    else                                                   -- wild: it roams, and hunts sheep now and then
        self.prey = nil
        if self:path_state() ~= "following" then
            self.wait = (self.wait or 0) - dt
            if self.wait <= 0 then
                self.wait = 4 + random() * 6
                local sheep = entities.in_radius(x, y, z, 10, "mcl:sheep")
                if #sheep > 0 and random() < 0.15 then self.prey, self.prey_time = sheep[1], 12
                else self:wander(8, 1.2) end
            end
        end
    end
    look(self)
    pose(self)
end

local wolf = {
    hitbox = { 0.6, 0.85 }, health = WILD_HP, model = "wolf.geo.json", texture = "mcl_wolf.png",
    animations = "wolf.animation.json", despawn = false, drops = {},
    on_spawn = function(self)
        if self.data.owner then self:set_health(self.data.hp or TAME_HP) else self:set_health(WILD_HP) end
    end,
    on_step = function(self, dt)
        if not self.ready then                              -- (a saved tame wolf gets its health back)
            self.ready = true
            if self.data.owner and self.data.hp then self:set_health(math.min(TAME_HP, self.data.hp)) end
        end
        step(self, dt)
        if self.data.owner then self.data.hp = self:get_health() end
    end,
    on_punch = function(self, player)
        voice(self, "hurt")
        if self.data.owner then self.data.sit = false return end
        local x, y, z = self:get_pos()
        for _, w in ipairs(entities.in_radius(x, y, z, 16, "mcl:wolf")) do      -- the whole pack
            if not w.data.owner then w.angry, w.anger, w.prey = player, 25, nil end
        end
        self.angry, self.anger, self.prey = player, 25, nil
    end,
    on_death = function(self, killer) voice(self, "death") mcl.pet_died(self, "wolf", killer) end,
    on_right_click = function(self, player, item)
        local d = self.data
        local function used()
            if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end
        end
        if not d.owner then
            if item ~= "bone" or self.angry then return false end
            used()
            sound_at(self, "mobs_mc_wolf_take_bone")
            if random(3) == 1 then
                d.owner, d.sit, d.collar, d.hp = player, true, "red", TAME_HP
                mcl.fire(mcl.on_tamed, player)
                self:set_health(TAME_HP)
                self.prey = nil; self:stop()
                fx(self, true)
            else fx(self, false) end
            return true
        end
        if d.owner ~= player then return false end
        if MEAT[item or ""] and self:get_health() < TAME_HP then
            used()
            self:set_health(math.min(TAME_HP, self:get_health() + MEAT[item]))
            sound_at(self, "mobs_mc_animal_eat_generic")
            fx(self, true)
        elseif DYES[item or ""] and DYES[item] ~= d.collar then
            used()
            d.collar = DYES[item]
            sound_at(self, "mcl_sounds_cloth", 0.7)
        else
            d.sit = not d.sit
            self.prey = nil; self:stop()
        end
        look(self); pose(self)
        return true
    end,
}
mcl.breeding.setup("mcl:wolf", wolf, { food = MEAT, look = look, animate = pose,
    tempted = function(self) return false end,
    ready = function(self, player) return self.data.owner == player and self:get_health() >= TAME_HP and not self.data.sit end,
    child = function(a) return { owner = a.data.owner, collar = a.data.collar, hp = TAME_HP } end })
entities.register("mcl:wolf", wolf)

entities.register_spawn({ name = "mcl:wolf", on = { "grass", "snowy_grass" }, min_light = 9, sky = true,
    when = "any", chance = 0.02, group = { 2, 4 }, max_nearby = 4 })

-- your tame wolves join your fights
local function my_wolves(player, x, y, z, prey)
    for _, w in ipairs(entities.in_radius(x, y, z, 20, "mcl:wolf")) do
        if w.data.owner == player then set_target(w, prey) end
    end
end

local previous_hurt = on_entity_hurt
function on_entity_hurt(id, kind, damage, attacker, ...)
    local e = entities.get(id)
    if e and attacker and attacker ~= "" then
        local p = player_at(attacker)
        if p then my_wolves(attacker, p.x, p.y, p.z, e) end
    end
    if previous_hurt then return previous_hurt(id, kind, damage, attacker, ...) end
end

local BITERS = { "mcl:zombie", "mcl:spider", "mcl:slime", "mcl:zombie_pigman", "mcl:wolf" }
local hurt_player = entities.damage_player
function entities.damage_player(name, amount, reason, ...)
    local p = player_at(name)
    if p and mcl.authority() then
        for _, kind in ipairs(BITERS) do                    -- who was it? whatever is in reach
            local near = entities.in_radius(p.x, p.y, p.z, 3, kind)
            if near[1] and near[1].data.owner ~= name then my_wolves(name, p.x, p.y, p.z, near[1]) break end
        end
    end
    return hurt_player(name, amount, reason, ...)
end

mcl.summonable.wolf = 1

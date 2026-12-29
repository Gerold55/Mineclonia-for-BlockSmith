-- 1.8: rabbits, endermites, guardians and elder guardians, and the armor stand.
local function block_at(x, y, z) return engine.get_block_name(math.floor(x), math.floor(y), math.floor(z)) end
local function water(x, y, z) local n = block_at(x, y, z) return n == "water" or n == "flowing_water" end
local function moving(self) return self:path_state() == "following" end
-- (there is no gravity switch on a creature, so the ones without it fall by hand on dry land)
local function fall(self, dt) local vx, vy, vz = self:get_velocity(); self:set_velocity(vx, math.max(-12, vy - 20 * dt), vz) end

-- their voices: now and then, when hit, and at the end
local function voice(self, what, volume, pitch)
    local x, y, z = self:get_pos()
    mcl.sound("mobs_mc_" .. what, { x, y + 0.5, z }, volume or 0.7, pitch)
end
local function mutter(self, dt, kind)
    self.quiet = (self.quiet or math.random() * 12) - dt
    if self.quiet <= 0 then self.quiet = 8 + math.random() * 15; voice(self, kind .. "_random", 0.5) end
end

-- ---- rabbits ----
local COATS = { "brown", "white", "black", "white_splotched", "gold", "salt" }
local function coat_for(x, y, z)
    local b = biome_at and biome_at(math.floor(x), math.floor(z)) or ""
    local r = math.random(100)
    if b:find("desert") or b:find("mesa") then return "gold" end
    if b:find("ice") or b:find("snow") or b:find("cold") or b:find("frozen") then return r <= 80 and "white" or "white_splotched" end
    return r <= 50 and "brown" or r <= 90 and "salt" or "black"
end
local function dress(self)
    local coat = self.data.coat or "brown"
    if self.data.name == "Toast" then coat = "toast" end
    local look = coat .. (self.data.baby and "_b" or "")
    if self.look ~= look then
        self.look = look
        self:set_model("mcl_rabbit.geo.json", "mcl_rabbit_" .. coat .. ".png")
    end
end
local SHY_OF = {}
for _, k in ipairs({ "zombie", "skeleton", "creeper", "spider", "cave_spider", "enderman", "witch", "zombie_pigman",
                     "wither_skeleton", "silverfish", "zombie_villager", "blaze", "husk", "stray" }) do SHY_OF["mcl:" .. k] = true end
local rabbit = {
    hitbox = { 0.5, 0.55 }, health = 3, model = "mcl_rabbit.geo.json", texture = "mcl_rabbit_brown.png",
    animations = "mcl_rabbit.animation.json", scale = 0.6, drops = {},
    on_spawn = function(self, data)
        if not self.data.coat then
            local x, y, z = self:get_pos()
            self.data.coat = math.random(1000) == 1 and "caerbannog" or coat_for(x, y, z)
        end
        if self.data.coat == "caerbannog" and not self.data.name then
            self.data.name = "The Killer Rabbit"
            self:set_nametag(self.data.name)
        end
        dress(self)
    end,
    on_punch = function(self) self.flee = 5; voice(self, "rabbit_hurt") end,
    on_death = function(self)
        voice(self, "rabbit_death")
        if self.data.baby then return end
        local x, y, z = self:get_pos()
        local function drop(item, n) if n > 0 then engine.drop_item(item, n, x, y + 0.2, z) end end
        drop("rabbit_hide", math.random(0, 1))
        drop("rabbit", math.random(0, 1) + math.random(0, self.looting or 0))
        if math.random(10) == 1 then drop("rabbit_foot", 1) end
    end,
    on_step = function(self, dt)
        dress(self)
        mutter(self, dt, "rabbit")
        local x, y, z = self:get_pos()
        self.hop = (self.hop or 0) - dt
        local killer = self.data.coat == "caerbannog"
        local name, px, py, pz = entities.nearest_player(x, y, z, killer and 8 or 6)
        local unseen = name and (mcl.player_creative(name) or mcl.player_mode(name) == "spectator")
        if killer and name and not unseen then
            self.wait = (self.wait or 0) - dt
            if self.wait <= 0 then self.wait = 0.4; self:go_to(px, py, pz, 4) end
            self.bite = (self.bite or 0) - dt
            if self.bite <= 0 and self:distance_to(px, py, pz) < 1.4 then
                self.bite = 1
                voice(self, "rabbit_attack", 1)
                entities.damage_player(name, 8, "The Killer Rabbit got you", self.id)
            end
        else
            self.flee = self.flee and self.flee > dt and self.flee - dt or nil
            self.wait = (self.wait or math.random() * 4) - dt
            -- (1.9) players within 8; monsters within 4 (not slimes, magma cubes or ghasts) and wolves within 10
            local shy
            for _, e in ipairs(entities.in_radius(x, y, z, 10)) do
                local far = self:distance_to(e:get_pos())
                if (e.name == "mcl:wolf" and far <= 10 and not e.data.owner) or (SHY_OF[e.name] and far <= 4) then
                    shy = e break
                end
            end
            if shy then name, unseen = shy.name, false; px, py, pz = shy:get_pos() end
            local scared = self.flee or (name and not unseen and (shy or not self.tempted))
            if scared and self.wait <= 0 then
                self.wait = 0.8
                local ax, az = x - (px or x + math.random() - 0.5), z - (pz or z + math.random() - 0.5)
                local far = math.max(0.1, math.sqrt(ax * ax + az * az))
                self:go_to(x + ax / far * 7, y, z + az / far * 7, 4.4)
            elseif self.wait <= 0 then
                self.wait = 2 + math.random() * 4
                self:wander(5, 1.6)
            end
        end
        if moving(self) then
            if self.hop <= 0 and self:is_on_ground() then
                self.hop = 0.45
                local vx, _, vz = self:get_velocity()
                self:set_velocity(vx, 4.2, vz)
            end
            self:set_animation("walk")
        else
            self:set_animation("idle")
        end
    end,
}
mcl.breeding.setup("mcl:rabbit", rabbit, { food = { "carrot", "golden_carrot", "dandelion" },
    tempt = { "carrot", "golden_carrot", "dandelion" }, child = "mcl:rabbit",
    look = function(self) self.look = nil; self:set_scale(self.data.baby and 0.35 or 0.6) dress(self) end })
entities.register("mcl:rabbit", rabbit)
entities.register_spawn({ name = "mcl:rabbit", on = { "grass", "snowy_grass", "sand" }, min_light = 9, sky = true,
    when = "day", chance = 0.04, group = { 2, 3 }, max_nearby = 4,
    -- (1.9) deserts, flower forests, taigas and the snowy lands
    can_spawn = function(x, _, z)
        local b = biome_at and biome_at(x, z) or ""
        return b == "" or b:find("desert") ~= nil or b:find("flower") ~= nil or b:find("taiga") ~= nil or b:find("ice") ~= nil
            or b:find("snow") ~= nil or b:find("cold") ~= nil
    end })

-- ---- endermites: two minutes, unless somebody named one. A thrown pearl sometimes leaves one ----
entities.register("mcl:endermite", {
    hitbox = { 0.4, 0.3 }, health = 8, model = "mcl_endermite.geo.json", texture = "mcl_endermite.png", drops = {},
    despawn = true,
    on_punch = function(self) voice(self, "endermite_hurt") end,
    on_death = function(self) voice(self, "endermite_death") end,
    on_step = function(self, dt)
        mutter(self, dt, "endermite")
        if not self.data.name then
            self.data.age = (self.data.age or 0) + dt
            if self.data.age > 120 then self:remove() return end
        end
        local x, y, z = self:get_pos()
        self.cooldown = math.max(0, (self.cooldown or 0) - dt)
        self.wait = (self.wait or 0) - dt
        if mcl.retaliate(self, dt, 2, 2.5) then return end
        local name, px, py, pz = entities.nearest_player(x, y, z, 12)
        if name and not mcl.player_creative(name) and mcl.player_mode(name) ~= "spectator" then
            if self.wait <= 0 then self.wait = 0.4; self:go_to(px, py, pz, 2.6) end
            if self.cooldown <= 0 and self:distance_to(px, py, pz) < 1.3 then
                self.cooldown = 1
                entities.damage_player(name, 2, "An endermite got you", self.id)
            end
        elseif self.wait <= 0 then
            self.wait = 2 + math.random() * 3
            self:wander(5, 1)
        end
        if self.data.pearl and mcl.hurt_by then                    -- (endermen hate one a pearl left)
            self.smell = (self.smell or 0) - dt
            if self.smell <= 0 then
                self.smell = 2
                for _, e in ipairs(entities.in_radius(x, y, z, 24, "mcl:enderman")) do mcl.hurt_by(e, self) end
            end
        end
    end,
})
function mcl.on_pearl_landed(x, y, z)
    if math.random() < 0.05 then entities.spawn("mcl:endermite", x, y + 0.05, z, { pearl = true }) end
end

-- ---- guardians ----
effects.register("mcl:mining_fatigue", { title = "Mining Fatigue", color = { 0.29, 0.26, 0.18 }, harmful = true,
    modifiers = { dig_speed = -0.3 }, icon = "mcl_effect_mining_fatigue.png" })

function mcl.game_cmd.elder()
    effects.apply(nil, "mcl:mining_fatigue", { level = 3, duration = 300 })
    mcl.sound("mobs_mc_guardian_death", { engine.get_player_position() }, 1, 0.5)
    engine.send_chat("An elder guardian has seen you.")
end

local function sees(x, y, z, px, py, pz)
    local dx, dy, dz = px - x, py - y, pz - z
    local far = math.sqrt(dx * dx + dy * dy + dz * dz)
    for i = 1, math.floor(far * 2) - 1 do
        local t = i / (far * 2)
        if engine.is_opaque(math.floor(x + dx * t), math.floor(y + dy * t), math.floor(z + dz * t)) then return false end
    end
    return true, far
end
local function beam(x, y, z, px, py, pz, strength)
    for i = 1, 16 do
        local t = i / 17
        particles.spawn({ pos = { x + (px - x) * t, y + (py - y) * t, z + (pz - z) * t }, texture = "mcl_guardian_beam.png",
            amount = 1, velocity = { 0, 0, 0 }, gravity = 0, life = 0.2, size = 0.1 + 0.12 * strength, glow = true, collide = false })
    end
end
function mcl.game_cmd.beam(x, y, z, px, py, pz, strength) if particles and particles.spawn then beam(x, y, z, px, py, pz, strength) end end

local function guardian(name, def)
    entities.register(name, {
        hitbox = def.hitbox, health = def.health, model = "mcl_guardian.geo.json", texture = def.texture,
        scale = def.scale, gravity = false, despawn = not def.elder,
        on_spawn = def.elder and function(self) self:set_persistent(true) end or nil,
        drops = def.drops,
        on_death = function(self) voice(self, "guardian_death", 1, def.elder and 0.7 or nil) end,
        on_punch = function(self, who)                       -- spines out: hurting it hurts
            voice(self, "guardian_hurt", 0.8, def.elder and 0.7 or nil)
            if type(who) == "string" and who ~= "" and not mcl.player_creative(who) and not self.swimming then
                entities.damage_player(who, 2, "You were pricked by a guardian", self.id)
            end
        end,
        on_step = function(self, dt)
            local x, y, z = self:get_pos()
            local cy = y + def.hitbox[2] / 2
            mutter(self, dt, "guardian")
            if not water(x, cy, z) then                       -- on land it flops about, still cross
                fall(self, dt)
                if self:is_on_ground() and (self.flop or 0) <= 0 then
                    self.flop = 0.8
                    local a = math.random() * 6.28
                    self:set_velocity(math.cos(a) * 1.5, 4, math.sin(a) * 1.5)
                end
                self.flop = (self.flop or 0) - dt
            end
            -- who to go for: the nearest player it can see, or a squid
            local tx, ty, tz, target, squid
            local who, px, py, pz = entities.nearest_player(x, cy, z, 16)
            if who and not mcl.player_creative(who) and mcl.player_mode(who) ~= "spectator" and sees(x, cy, z, px, py + 1, pz) then
                tx, ty, tz, target = px, py + 1, pz, who
            else
                local s = entities.in_radius(x, cy, z, 12, "mcl:squid")[1]
                if s then tx, ty, tz = s:get_pos(); ty = ty + 0.5; squid = s end
            end
            if def.elder then                                 -- the curse, once a minute
                self.curse = (self.curse or 5) - dt
                if self.curse <= 0 then
                    self.curse = 60
                    for _, p in ipairs(entities.get_players()) do
                        if self:distance_to(p.x, p.y, p.z) <= 50 and not mcl.player_creative(p.name) then mcl.tell(p.name, "elder") end
                    end
                end
            end
            self.rest = math.max(0, (self.rest or 0) - dt)
            if tx and self.rest <= 0 then                     -- the beam warns for two seconds, then it lands
                self.charge = (self.charge or 0) + dt
                self.draw = (self.draw or 0) - dt
                if self.draw <= 0 then
                    self.draw = 0.15
                    mcl.tell_all("beam", x, cy, z, tx, ty, tz, math.min(1, self.charge / 2))
                end
                self:set_yaw(math.deg(math.atan(tz - z, tx - x)))
                if self.charge >= 2 then
                    self.charge, self.rest = 0, 2
                    if target then entities.damage_player(target, def.hit, "A guardian got you", self.id)
                    elseif squid then squid:damage(def.hit) end
                end
            else
                self.charge = 0
            end
            if not water(x, cy, z) then return end
            self.turn = (self.turn or 0) - dt
            self.swimming = self.charge == 0
            if self.turn <= 0 then
                self.turn = 2 + math.random() * 3
                local a = math.random() * 6.28
                self.dx, self.dy, self.dz = math.cos(a), (math.random() - 0.5) * 0.6, math.sin(a)
                self.still = math.random() < 0.35
            end
            local speed = (self.still or self.charge > 0) and 0 or 1.6
            if not water(x + self.dx, cy, z + self.dz) then self.dx, self.dz = -self.dx, -self.dz end
            if self.dy > 0 and not water(x, cy + 1.2, z) then self.dy = -0.3 end
            if self.dy < 0 and not water(x, y - 0.4, z) then self.dy = 0.3 end
            self:set_velocity(self.dx * speed, self.dy * speed, self.dz * speed)
            if speed > 0 then self:set_yaw(math.deg(math.atan(self.dz, self.dx))) end
        end,
    })
end
guardian("mcl:guardian", { hitbox = { 0.85, 0.85 }, health = 30, texture = "mcl_guardian.png", scale = 0.55, hit = 6,
    drops = { { "prismarine_shard", 0, 2 } } })
guardian("mcl:elder_guardian", { hitbox = { 2.0, 2.0 }, health = 80, texture = "mcl_guardian_elder.png", scale = 1.3, hit = 8,
    elder = true, drops = { { "prismarine_shard", 0, 2 }, { "wet_sponge", 1, 1 } } })

-- guardians come back in the water about a monument
local look = 0
local previous_update = on_update
function on_update(dt, ...)
    if mcl.playing() and mcl.authority() then
        look = look + dt
        if look >= 3 then
            look = 0
            for _, p in ipairs(entities.get_players()) do
                for _ = 1, 4 do
                    local x = math.floor(p.x) + math.random(-24, 24)
                    local z = math.floor(p.z) + math.random(-24, 24)
                    local y = math.random(40, 58)
                    local prism
                    for dy = 0, 14 do
                        if block_at(x, y - dy, z):find("prismarine") then prism = true break end
                    end
                    if prism and water(x, y, z) and water(x, y + 1, z) and #entities.in_radius(x, y, z, 32, "mcl:guardian") < 6 then
                        entities.spawn("mcl:guardian", x + 0.5, y, z + 0.5)
                    end
                end
            end
        end
    end
    if previous_update then return previous_update(dt, ...) end
end

-- ---- the armor stand ----
mcl.item("armor_stand", "Armor Stand", "mcl_armor_stand_item.png")
mcl.stack_size.armor_stand = 16
mcl.shaped("armor_stand", 1, { "sss", " s ", "sbs" }, { s = "stick", b = "stone_slab" })
local SLOTS = { "head", "chest", "legs", "feet" }
local function wear_all(self)
    for _, slot in ipairs(SLOTS) do
        local item = self.data.gear[slot]
        local name = item and item:match("^[^|]+")
        self:set_worn(slot, name and mcl.armor.info(name) and mcl.armor.picture(item) or "")
    end
end
local function give(self, item)
    local x, y, z = self:get_pos()
    engine.drop_item(item, 1, x, y + 1, z)
end
entities.register("mcl:armor_stand", {
    hitbox = { 0.5, 1.95 }, health = 100, model = "mcl_armor_stand.geo.json", texture = "mcl_armor_stand.png",
    knockback = false, solid = false, drops = {},
    bone_names = { head = "head", body = "body", arm_right = "arm0", arm_left = "arm1", leg_right = "leg0", leg_left = "leg1" },
    on_spawn = function(self, data)
        self:set_persistent(true)
        self.data.gear = self.data.gear or {}
        if self.data.yaw then self:set_yaw(self.data.yaw) end
        wear_all(self)
    end,
    on_punch = function(self, who)                    -- one hit knocks it loose, a second takes it down
        self:set_health(100)
        local creative = type(who) == "string" and mcl.player_creative(who)
        if creative or (self.hit and engine.clock() - self.hit < 1.0) then
            mcl.sound("mcl_made_stand_break", { self:get_pos() }, 0.9)
            if not creative then give(self, "armor_stand") end
            for _, item in pairs(self.data.gear) do give(self, item) end
            self:remove()
        else
            self.hit = engine.clock()
            local x, y, z = self:get_pos()
            mcl.sound("mcl_made_stand_hit", { x, y + 1, z }, 0.8)
        end
        return true
    end,
    on_step = function(self, dt)
        local now = 0
        for _, slot in ipairs(SLOTS) do now = now .. (self.data.gear[slot] or "") end
        if now ~= self.seen then self.seen = now; wear_all(self) end    -- (a dispenser may have dressed it)
        local since = self.hit and engine.clock() - self.hit
        if since and since < 0.4 then                                   -- (1.9: it wobbles when knocked)
            self.still = self.still or self:get_yaw() or 0
            self:set_yaw(self.still + math.sin(since * 45) * 12 * (1 - since / 0.4))
        elseif self.still then self:set_yaw(self.still) self.still = nil end
    end,
    on_right_click = function(self, player) mcl.tell(player, "armor_stand", self.id) end,
})
engine.register_item_use("armor_stand", function(pointed)
    local a = pointed.above
    if not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
    local yaw = engine.get_player_look()
    mcl.ask_world("place_stand", a.x, a.y, a.z, yaw)
    engine.swing_hand()
    return true
end)
function mcl.world_cmd.place_stand(who, x, y, z, yaw)
    if not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    local turn = math.floor(((tonumber(yaw) or 0) + 180) / 45 + 0.5) * 45 % 360
    if not entities.spawn("mcl:armor_stand", x + 0.5, y, z + 0.5, { yaw = turn }) then return end
    mcl.sound("mcl_made_stand_place", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
    if not mcl.player_creative(who) then mcl.tell(who, "use_held", "armor_stand") end
end
-- the clicking player's game says what is in the hand and how high on the stand they are looking
function mcl.game_cmd.armor_stand(id)
    local slot = hotbar.get_active_slot()
    local name, count, meta = hotbar.get_slot(slot)
    local px, py, pz = engine.get_player_position()
    local e = entities.get and entities.get(id)
    local _, pitch = engine.get_player_look()
    local far = 2
    if e then local x, _, z = e:get_pos(); far = math.sqrt((x - px) ^ 2 + (z - pz) ^ 2) end
    local high = 1.62 + math.tan(math.rad(pitch)) * far
    mcl.ask_world("dress_stand", id, (name ~= "air" and name) or "", meta or "", high)
end
function mcl.world_cmd.dress_stand(who, id, item, meta, high)
    local e = entities.get(id)
    if not e or e.name ~= "mcl:armor_stand" then return end
    local x, y, z = e:get_pos()
    if not mcl.near(who, x, y + 1, z, 8) then return end
    local piece = item ~= "" and mcl.armor.info(item)
    if piece then
        local slot = SLOTS[piece.part]
        local old = e.data.gear[slot]
        e.data.gear[slot] = meta ~= "" and (item .. "|" .. meta) or item
        if not mcl.player_creative(who) then
            mcl.tell(who, "use_held", item)
            if old then give(e, old) end
        end
        mcl.sound("default_place_node_metal", { x, y + 1, z }, 0.5)
    else
        high = tonumber(high) or 1
        local want = high > 1.45 and 1 or high > 0.85 and 2 or high > 0.4 and 3 or 4
        for _, i in ipairs({ want, 2, 1, 3, 4 }) do
            local worn = e.data.gear[SLOTS[i]]
            if worn then
                e.data.gear[SLOTS[i]] = nil
                give(e, worn)
                break
            end
        end
    end
end

-- ---- spawn eggs ----
registry.on_mods_loaded(function()
    mcl.creative_add("Functional Blocks", { "armor_stand" })
    for _, k in ipairs({ { "rabbit", "Rabbit" }, { "endermite", "Endermite" }, { "guardian", "Guardian" },
                         { "elder_guardian", "Elder Guardian" } }) do
        mcl.add_spawn_egg(k[1], k[2])
    end
end)

-- (1.9) each of these drops by its own chance
for name, chances in pairs({ ["mcl:guardian"] = { fish = 0.4, prismarine_crystals = 0.4 },
                             ["mcl:elder_guardian"] = { fish = 0.5, prismarine_crystals = 0.33 } }) do
    local def = entities._defs[name]
    if def then
        local death = def.on_death
        def.on_death = function(self, ...)
            if not mcl.rule or mcl.rule("doMobLoot") then
                local x, y, z = self:get_pos()
                for item, c in pairs(chances) do
                    local item = item                            -- (Lua 5.5: a loop's own name can't be given a new value)
                    if item == "fish" and (self.was_alight or mcl.is_alight and mcl.is_alight(self.id)) then item = "cooked_fish" end
                    if math.random() < c then engine.drop_item(item, 1, x, y + 0.4, z) end
                end
            end
            if death then return death(self, ...) end
        end
    end
end

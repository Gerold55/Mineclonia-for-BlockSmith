-- 1.10, the Frostburn Update. First the blocks (the creatures follow).
local effects = require("effects")
local floor, random = math.floor, math.random

engine.register_block("bone_block", 1, 1, 1, { top = "mcl_bone_block_top.png", bottom = "mcl_bone_block_top.png",
    sides = "mcl_bone_block_side.png" }, nil,
    { description = "Bone Block", hardness = 2, tool = "pickaxe", rotation = "axis" })
engine.register_block("magma_block", 1, 1, 1, "mcl_magma.png", nil,
    { description = "Magma Block", hardness = 0.5, tool = "pickaxe", light = 3, light_color = "#ff7a20", hazard = true,
      animation = { frame_time = 1.0, interpolate = true } })
engine.register_block("nether_wart_block", 1, 1, 1, "mcl_nether_wart_block.png", nil, { description = "Nether Wart Block", hardness = 1 })
engine.register_block("red_nether_bricks", 1, 1, 1, "mcl_red_nether_bricks.png", nil,
    { description = "Red Nether Brick", hardness = 2, tool = "pickaxe" })
-- nothing to see and nothing in the way: a structure block leaves these places alone
engine.register_block("structure_void", 1, 1, 1, "mcl_void_blank.png", nil,
    { description = "Structure Void", hardness = 0, walkable = false, transparent = true, cutout = true, waterloggable = false,
      selection_box = { 0.3125, 0.3125, 0.3125, 0.6875, 0.6875, 0.6875 }, inventory_image = "mcl_structure_void.png",
      in_creative = false })

mcl.shaped("bone_block", 1, { "bbb", "bbb", "bbb" }, { b = "bone_meal" })
mcl.shapeless("bone_meal", 9, { "bone_block" })
mcl.shaped("magma_block", 1, { "mm", "mm" }, { m = "magma_cream" })
mcl.shaped("nether_wart_block", 1, { "www", "www", "www" }, { w = "nether_wart" })
mcl.shaped("red_nether_bricks", 1, { "wb", "bw" }, { w = "nether_wart", b = "nether_brick" })
mcl.creative_add("Building Blocks", { "bone_block", "magma_block", "nether_wart_block", "red_nether_bricks" })

-- ---- magma burns what stands on it ----
local function on_magma(x, y, z) return engine.get_block_name(floor(x), floor(y - 0.2), floor(z)) == "magma_block" end
local hot = 0
local before_hot = on_update
function on_update(dt, ...)
    if mcl.playing() and engine.is_in_game() then
        hot = math.max(0, hot - dt)
        local x, y, z = engine.get_player_position()
        if hot == 0 and not engine.is_creative() and on_magma(x, y, z) then
            local i = engine.player_input and engine.player_input(engine.get_player_name())
            local boots = mcl.armor.slot(4)
            local frost = boots and (enchantments.read(boots.meta or "") or {}).frost_walker
            if not (i and i.sneak) and not effects.has(nil, "mcl:fire_resistance") and not frost then
                hot = 0.5
                mcl.damage(1, "You discovered the floor was lava")
            end
        end
    end
    if before_hot then return before_hot(dt, ...) end
end

local FIREPROOF = { ["mcl:strider"] = true, ["mcl:zoglin"] = true, ["mcl:magma_cube"] = true, ["mcl:zombie_pigman"] = true, ["mcl:blaze"] = true, ["mcl:ghast"] = true,
    ["mcl:wither"] = true, ["mcl:wither_skeleton"] = true, ["mcl:dragon"] = true, ["mcl:boat"] = true, ["mcl:minecart"] = true,
    ["mcl:armor_stand"] = true, ["mcl:framed"] = true, ["mcl:painting"] = true, ["__item"] = true }
local seared = {}                                     -- where magma is being stood on, seen this turn
engine.register_abm({ label = "magma burns", nodenames = { "magma_block" }, interval = 0.5, chance = 1,
    action = function(x, y, z)
        if not mcl.authority() then return end
        for _, e in ipairs(entities.in_radius(x + 0.5, y + 1, z + 0.5, 0.9)) do
            if e.damage and not FIREPROOF[e.name] and not (e.name or ""):find("minecart") then
                local ex, ey, ez = e:get_pos()
                local now = engine.clock()
                if floor(ex) == x and floor(ez) == z and math.abs(ey - (y + 1)) < 0.25 and now - (seared[e.id] or 0) > 0.4 then
                    seared[e.id] = now
                    e:damage(1)
                end
            end
        end
    end })
-- it boils away water resting on it, and steams in the rain
engine.register_random_tick({ label = "magma dries the water above", nodenames = { "magma_block" }, action = function(x, y, z)
    local above = engine.get_block_name(x, y + 1, z)
    if above == "water" or above == "flowing_water" then
        engine.set_block(x, y + 1, z, "air")
        mcl.sound("default_cool_lava", { x + 0.5, y + 1, z + 0.5 }, 0.5)
    end
end })
engine.register_abm({ label = "magma steams in the rain", nodenames = { "magma_block" }, interval = 1, chance = 8,
    action = function(x, y, z)
        if mcl.raining_at and mcl.raining_at(x + 0.5, y + 1, z + 0.5) then mcl.tell_all("magma_steam", x, y, z) end
    end })
function mcl.game_cmd.magma_steam(x, y, z)
    if particles and particles.spawn then
        particles.spawn({ pos = { x + 0.5, y + 1.1, z + 0.5 }, texture = "mcl_smoke_particle.png", amount = 4,
            spread = { 0.8, 0.1, 0.8 }, velocity = { 0, 0.8, 0 }, gravity = -0.2, life = 1.0, size = 0.15 })
    end
end

-- ---- in the Nether: four seams of it in a chunk, about the lava sea ----
mcl.nether_decorate[#mcl.nether_decorate + 1] = function(chunk, cx, cz, seed)
    local rock, magma = engine.get_block_id("netherrack"), engine.get_block_id("magma_block")
    local h = (cx * 374761393 + cz * 668265263 + seed * 1442695041) & 0x7fffffff
    local function roll(n)
        h = (h * 1103515245 + 12345) & 0x7fffffff
        return (h >> 8) % n
    end
    for _ = 1, 4 do
        local x, y, z = 2 + roll(12), 27 + roll(10), 2 + roll(12)
        for _ = 1, 33 do
            if x >= 0 and x <= 15 and z >= 0 and z <= 15 and chunk:get_block(x, y, z) == rock then chunk:set_block(x, y, z, magma) end
            local way = roll(6)
            x = x + (way == 0 and 1 or way == 1 and -1 or 0)
            y = math.max(27, math.min(36, y + (way == 2 and 1 or way == 3 and -1 or 0)))
            z = z + (way == 4 and 1 or way == 5 and -1 or 0)
        end
    end
end

-- ---- (1.10) redstone power saves or loads a structure block ----
for _, name in ipairs({ "structure_block_save", "structure_block_load" }) do
    mcl.redstone_triggers[name] = function(x, y, z) mcl.structure_powered(x, y, z) end
end

do
-- 1.10's creatures. As in 1.10 itself, a husk is a kind of zombie and a stray a kind of skeleton (so everything that
-- is true of those is true of them too); the polar bear is new.

local SNOWY = { snowy_plains = true, ice_mountains = true, ice_spikes = true }
local function biome(x, z) return mcl.terrain and mcl.terrain.biome(floor(x), floor(z)) or "" end
local function surface(x, y, z) return y >= (mcl.terrain and mcl.terrain.height(floor(x), floor(z)) or y) - 1 end

local VARIANT = {
    husk = { of = "mcl:zombie", texture = "mcl_husk.png", here = function(b) return b:find("^desert") ~= nil end },
    stray = { of = "mcl:skeleton", texture = "mcl_stray.png", here = function(b) return SNOWY[b] == true end },
}

-- "mcl:husk" and "mcl:stray" can be asked for by name (eggs, /summon, structures)
local spawn = entities.spawn
function entities.spawn(name, x, y, z, data, ...)
    local v = type(name) == "string" and VARIANT[name:match("^mcl:(.*)$") or ""]
    if v then
        data = data or {}
        data.variant = name:sub(5)
        name = v.of
    end
    return spawn(name, x, y, z, data, ...)
end

local function dress(self)
    local v = VARIANT[self.data.variant or ""]
    if not v then return end
    self:set_model(self.data.variant == "husk" and "zombie.geo.json" or "skeleton.geo.json", v.texture)
    if self.data.variant == "husk" then self:set_scale((self.data.baby and 0.5 or 1) * 1.0625, true) end
end

for kind, v in pairs(VARIANT) do
    local def = entities._defs[v.of]
    local spawned = def.on_spawn
    def.on_spawn = function(self, data)
        if spawned then spawned(self, data) end
        if not self:is_alive() then return end
        if data and data.variant then self.data.variant = data.variant end
        if not self.data.variant then
            local x, y, z = self:get_pos()
            -- eight in ten of those that turn up under the sky in its own country
            local here = not mcl.placing and v.here(biome(x, z)) and surface(x, y, z) and random() < 0.8
            self.data.variant = here and kind or "none"
        end
        dress(self)
    end
    mcl.summonable[kind] = 1
    mcl.add_spawn_egg(kind, kind == "husk" and "Husk" or "Stray")
end

-- the desert sun is nothing to a husk
local sunproof = mcl.gear.sunproof
function mcl.gear.sunproof(self) return (self.data.variant == "husk") or sunproof(self) end

-- ---- the husk's touch leaves you hungry ----
-- (seven seconds for each whole step of regional difficulty: none in new Easy country)
local REGIONAL = { peaceful = 0, easy = 0.75, normal = 1.5, hard = 2.25 }
local function husk_hunger_seconds(self)
    local x, _, z = self:get_pos()
    local level = difficulty and difficulty.get and difficulty.get() or "normal"
    return 7 * floor((REGIONAL[level] or 1.5) * (mcl.regional and mcl.regional(x, z) or 1))
end
do
    local def = entities._defs["mcl:zombie"]
    local step = def.on_step
    def.on_step = function(self, dt, ...)
        if self.data.variant ~= "husk" then return step(self, dt, ...) end
        local hurt = entities.damage_player
        entities.damage_player = function(who, amount, reason, ...)
            if reason ~= "A zombie got you" then return hurt(who, amount, reason, ...) end
            local struck = hurt(who, amount, "A husk got you", ...)
            local seconds = husk_hunger_seconds(self)
            if struck ~= "blocked" and seconds > 0 and not (self.data.gear and self.data.gear.hand) then
                mcl.tell(who, "husk_hunger", seconds)
            end
            return struck
        end
        local ok, err = pcall(step, self, dt, ...)
        entities.damage_player = hurt
        if not ok then error(err, 0) end
    end
end
function mcl.game_cmd.husk_hunger(seconds)
    if not engine.is_creative() then effects.apply(nil, "mcl:hunger", { duration = tonumber(seconds) or 7 }) end
end

-- ---- the stray's arrows slow ----
do
    local slow = {}
    for k, v in pairs(mcl.arrow_def) do slow[k] = v end
    local hit = slow.on_hit_player
    slow.on_hit_player = function(body, player, info)
        local vx, _, vz = body:get_velocity()
        local blocked = mcl.shield_blocks and info and info.pos
            and mcl.shield_blocks(player, info.pos.x - (vx or 0), info.pos.z - (vz or 0))
        hit(body, player, info)
        if not blocked then mcl.tell(player, "stray_slow") end
    end
    ranged.register_projectile("mcl:stray_arrow", slow)

    local def = entities._defs["mcl:skeleton"]
    local step, death = def.on_step, def.on_death
    def.on_step = function(self, dt, ...)
        if self.data.variant ~= "stray" then return step(self, dt, ...) end
        local shoot = ranged.shoot
        ranged.shoot = function(name, ...)
            return shoot(name == "mcl:arrow" and "mcl:stray_arrow" or name, ...)
        end
        local ok, err = pcall(step, self, dt, ...)
        ranged.shoot = shoot
        if not ok then error(err, 0) end
    end
    def.on_death = function(self, killer, ...)
        if self.data.variant == "stray" and ((killer and killer ~= "") or self.struck) and random() < 0.5
           and (not mcl.rule or mcl.rule("doMobLoot")) then
            local x, y, z = self:get_pos()
            engine.drop_item("tipped_arrow_slowness", 1, x, y + 0.5, z)
        end
        if death then return death(self, killer, ...) end
    end
end
function mcl.game_cmd.stray_slow() effects.apply(nil, "base:slowness", { duration = 30 }) end

-- ---- their voices: a husk's is a zombie's made raspy, a stray's a skeleton's with an echo ----
-- (sounds named for the husk or the stray themselves are used instead when the sound folder has them)
local echoes = {}
function mcl.variant_voice(self, kind, event)
    local variant = self.data.variant
    if not VARIANT[variant or ""] then return false end
    local own = mcl.mob_sound_names(variant, event)
    local list = #own > 0 and own or mcl.mob_sound_names(kind, event)
    if #list == 0 and event ~= "idle" then list = mcl.mob_sound_names(kind, "hurt") end
    if #list == 0 then list = mcl.mob_sound_names(kind, "idle") end
    if #list == 0 then return true end
    local x, y, z = self:get_pos()
    local name, pos = list[random(#list)], { x, y + 1, z }
    local pitch = (self.data.baby and 1.45 or 1) * (0.95 + random() * 0.1) * ((#own == 0 and variant == "husk") and 0.72 or 1)
    mcl.sound(name, pos, 1, pitch)
    if #own == 0 and variant == "stray" then
        echoes[#echoes + 1] = { 0.16, name, pos, 0.45, pitch * 0.98 }
        echoes[#echoes + 1] = { 0.32, name, pos, 0.2, pitch * 0.96 }
    end
    return true
end
local before_echo = on_update
function on_update(dt, ...)
    for i = #echoes, 1, -1 do
        local e = echoes[i]
        e[1] = e[1] - dt
        if e[1] <= 0 then mcl.sound(e[2], e[3], e[4], e[5]); table.remove(echoes, i) end
    end
    if before_echo then return before_echo(dt, ...) end
end

-- ---- the polar bear ----
local CALM, ANGER = 1.2, 3.2
local DAMAGE = { peaceful = 0, easy = 4, normal = 6, hard = 9 }
local function hard() return difficulty and difficulty.get and difficulty.get() or "normal" end
local function sound(self, what, vol)
    mcl.sound("mobs_mc_bear_" .. what, { self:get_pos() }, vol or 0.8)
end
local function near_bears(self, r)
    local x, y, z = self:get_pos()
    return entities.in_radius(x, y, z, r, "mcl:polar_bear")
end
local function grow(self)
    self:set_scale((self.data.baby and 0.6 or 1.2), true)
end

entities.register("mcl:polar_bear", {
    hitbox = { 1.1, 1.15 }, scale = 1.2, health = 30, model = "polar_bear.geo.json", texture = "mcl_polar_bear.png",
    animations = "quadruped.animation.json",
    on_spawn = function(self, data)
        if data and data.baby then self.data.baby, self.data.age = true, 1200 end
        if self.data.baby == nil then
            -- the second of a pair that turns up is its cub
            local grown = false
            for _, e in ipairs(near_bears(self, 10)) do
                if e.id ~= self.id and e.data and not e.data.baby then grown = true end
            end
            self.data.baby = (grown and not mcl.placing and random() < 0.6) or false
            if self.data.baby then self.data.age = 1200 end
        end
        grow(self)
    end,
    on_punch = function(self, who)
        if not self:is_alive() then return end
        sound(self, "hurt")
        local x, y, z = self:get_pos()
        mcl.tell_all("hurt_hearts", x, y + 1.1, z)
        if self.data.baby then
            self.flee = 5
            for _, e in ipairs(near_bears(self, 16)) do
                if e.data and not e.data.baby then mcl.hurt_by(e, who) end
            end
        else
            mcl.hurt_by(self, who)
        end
    end,
    on_death = function(self, killer)
        sound(self, "death")
        if self.data.baby or (mcl.rule and not mcl.rule("doMobLoot")) then return end
        local x, y, z = self:get_pos()
        local n = random(0, 2)
        if n > 0 then
            local item = random() < 0.75 and "fish" or "salmon"
            if mcl.is_alight and mcl.is_alight(self.id) then item = "cooked_" .. item end
            engine.drop_item(item, n, x, y + 0.5, z)
        end
        if killer and killer ~= "" then experience.drop(x, y, z, random(1, 3)) end
    end,
    on_step = function(self, dt)
        if self.data.baby then
            self.data.age = (self.data.age or 1200) - dt
            if self.data.age <= 0 then self.data.baby = false grow(self) end
        end
        self.quiet = (self.quiet or random() * 10) - dt
        if self.quiet <= 0 then self.quiet = 8 + random() * 12; sound(self, "random", 0.6) end
        local x, y, z = self:get_pos()

        if self.rear and self.rear > 0 then                       -- up on its hind legs, then down on you
            self.rear = self.rear - dt
            if self.rear <= 0 then self:set_bone_rotation("rear", 0, 0, 0) end
        end
        if self.flee then
            self.flee = self.flee - dt
            if self.flee <= 0 then self.flee = nil
            elseif self:path_state() ~= "following" then self:wander(8, ANGER) end
            self:set_animation("walk", 2)
            return
        end

        -- who it is after: whoever struck it (or its cub), or anyone who comes near one with cubs
        local name, px, py, pz, foe
        if not self.data.baby then
            local g = self.grudge
            if g then
                g.left = g.left - dt
                if g.left <= 0 then self.grudge = nil
                elseif type(g.who) == "string" then
                    for _, p in ipairs(entities.get_players()) do
                        if p.name == g.who then name, px, py, pz = p.name, p.x, p.y, p.z end
                    end
                elseif g.who:is_alive() then foe = g.who px, py, pz = foe:get_pos() end
            end
            if not px and hard() ~= "peaceful" then
                local cub = false
                for _, e in ipairs(near_bears(self, 8)) do if e.data and e.data.baby then cub = true end end
                if cub then
                    for _, p in ipairs(entities.get_players()) do
                        if not mcl.player_creative(p.name) and mcl.player_mode(p.name) ~= "spectator"
                           and self:distance_to(p.x, p.y, p.z) < 10 and self:can_see_player(p.name) then
                            name, px, py, pz = p.name, p.x, p.y, p.z
                        end
                    end
                end
            end
        end

        local wet = (engine.get_block_name(floor(x), floor(y + 0.3), floor(z))):find("water") ~= nil
        if px then
            if not self.roused then self.roused = true sound(self, "growl") end
            if self:distance_to(px, py, pz) < 2.2 then
                self:stop()
                self:look_at(px, pz)
                self.bite = (self.bite or 0.4) - dt
                if self.bite <= 0 then
                    self.bite = 1.2
                    self.rear = 0.5
                    self:set_bone_rotation("rear", -55, 0, 0)
                    sound(self, "attack")
                    local d = DAMAGE[hard()] or 6
                    if d > 0 then
                        if foe then foe:damage(d, self) else entities.damage_player(name, d, "A polar bear got you", self.id) end
                    end
                end
            elseif wet then                                         -- a strong swimmer
                self:look_at(px, pz)
                local dx, dz = px - x, pz - z
                local far = math.max(0.1, math.sqrt(dx * dx + dz * dz))
                self:set_velocity(dx / far * ANGER, py > y and 2 or 0, dz / far * ANGER)
            else
                self:go_to(px, py, pz, ANGER)
            end
            self:set_animation(self:path_state() == "following" and "walk" or "idle", 1.6)
            return
        end
        self.roused = nil

        -- a cub keeps by a grown one
        if self.data.baby then
            for _, e in ipairs(near_bears(self, 16)) do
                if e.data and not e.data.baby then
                    if self:distance_to(e:get_pos()) > 4 then
                        local ex, ey, ez = e:get_pos()
                        self:go_to(ex, ey, ez, CALM * 1.5)
                    end
                    break
                end
            end
        end
        if self:path_state() ~= "following" then
            self.wait = (self.wait or 2) - dt
            if self.wait <= 0 then self.wait = 4 + random() * 8; self:wander(8, CALM) end
        end
        self:set_animation(self:path_state() == "following" and "walk" or "idle")
    end,
})
mcl.summonable["polar_bear"] = 1
mcl.add_spawn_egg("polar_bear", "Polar Bear")
entities.register_spawn({ name = "mcl:polar_bear", on = { "grass", "snowy_grass", "snow_block", "ice" }, min_light = 9,
    sky = true, when = "any", chance = 0.02, group = { 1, 2 }, max_nearby = 2,
    can_spawn = function(x, y, z) return SNOWY[biome(x, z)] == true end })
end

-- ---- (1.10) other changes to creatures ----
entities.register_spawn({ name = "mcl:enderman", on = { "netherrack" }, max_light = 15, when = "any", chance = 0.004,
    group = { 1, 1 }, max_nearby = 1, dimensions = { "mcl:nether" } })

do  -- a skeleton that is on fire, where the difficulty has grown (Hard, or a long-lived place), shoots burning arrows half the time
    local flame = {}
    for k, v in pairs(mcl.arrow_def) do flame[k] = v end
    local hit, struck = flame.on_hit_player, flame.on_hit_entity
    flame.on_hit_player = function(body, player, info)
        hit(body, player, info)
        mcl.tell(player, "ablaze")
    end
    flame.on_hit_entity = function(body, target, info)
        struck(body, target, info)
        if mcl.set_alight and target.id then mcl.set_alight(target.id, 5) end
    end
    ranged.register_projectile("mcl:flame_arrow", flame)
    local def = entities._defs["mcl:skeleton"]
    local step = def.on_step
    def.on_step = function(self, dt, ...)
        local alight = (self.burning_in_sun and self.burning_in_sun > 0) or (mcl.is_alight and mcl.is_alight(self.id))
        local x, _, z = self:get_pos()
        local level = difficulty and difficulty.get() or "normal"
        local grown = level == "hard" or (level == "normal" and mcl.regional and mcl.regional(x, z) >= 1.5)
        if not alight or self.data.variant == "stray" or not grown then
            return step(self, dt, ...)
        end
        local shoot = ranged.shoot
        ranged.shoot = function(name, ...)
            return shoot((name == "mcl:arrow" and random() < 0.5) and "mcl:flame_arrow" or name, ...)
        end
        local ok, err = pcall(step, self, dt, ...)
        ranged.shoot = shoot
        if not ok then error(err, 0) end
    end
end

do  -- a witch that has caught fire drinks Fire Resistance
    local def = entities._defs["mcl:witch"]
    local step = def.on_step
    def.on_step = function(self, dt, ...)
        self.resist = math.max(0, (self.resist or 0) - dt)
        if mcl.is_alight and mcl.is_alight(self.id) then
            if self.resist <= 0 and random() < 0.15 then
                self.resist = 180
                mcl.sound("mcl_potions_drinking", { self:get_pos() }, 0.8)
            end
            if self.resist > 0 then mcl.put_out(self.id) end
        end
        return step(self, dt, ...)
    end
end

-- ---- (1.10) fossils: the bones of something enormous, deep under deserts and swamps ----
for axis, faces in pairs({
    x = { top = "mcl_bone_block_side_turned.png", bottom = "mcl_bone_block_side_turned.png", front = "mcl_bone_block_side_turned.png",
          back = "mcl_bone_block_side_turned.png", east = "mcl_bone_block_top.png", west = "mcl_bone_block_top.png" },
    z = { top = "mcl_bone_block_side.png", bottom = "mcl_bone_block_side.png", front = "mcl_bone_block_top.png",
          back = "mcl_bone_block_top.png", east = "mcl_bone_block_side_turned.png", west = "mcl_bone_block_side_turned.png" },
}) do
    engine.register_block("bone_block_" .. axis, 1, 1, 1, faces, nil,
        { description = "Bone Block", hardness = 2, tool = "pickaxe", drops = "bone_block", in_creative = false })
end

local OLD = { desert = true, desert_hills = true, desert_m = true, swamp = true, swamp_m = true }
-- Minecraft's eight fossils (four skulls, four spines), each with its number of bone blocks; the layouts are our own.
-- A skull: its layers from the bottom up, each a comma-separated row for each step along it, a letter for each block
-- across: x = a bone block lying along the fossil, z = across it, y = upright.
local SKULLS = {
    { ".......,.......,.......,.......,.......,yzz.zzy,.y...y.,.......", ".......,.......,.......,.......,.......,yzzzzzy,.xxxxx.,.xxxxx.", ".......,.......,.......,.......,.......,y..z..y,.......,.......", ".zzzzz.,x.....x,x.....x,x.....x,x.....x,y..z..y,.......,.......", "yzzzzzy,zzzzzzz,zzzzzzz,zzzzzzz,zzzzzzz,yzzzzzy,.......,......." },   -- 86 blocks
    { ".......,.......,.......,.......,yzz.zzy,.y...y.,.......", ".......,.......,.......,.......,yzzzzzy,.xxxxx.,.xxxxx.", ".......,.......,.......,.......,y..z..y,.......,.......", "..zzz..,x.....x,x.....x,x.....x,y..z..y,.......,.......", "yzzzzzy,zzzzzzz,zzzzzzz,zzzzzzz,yzzzzzy,.......,......." },   -- 75 blocks
    { ".....,.....,.....,.....,yzzzy,.y.y.,.....", ".....,.....,.....,.....,yzzzy,.xxx.,.xxx.", ".....,.....,.....,.....,y.z.y,.....,.....", ".zzz.,x...x,x...x,x...x,y.z.y,.....,.....", "yzzzy,zzzzz,zzzzz,zzzzz,yzzzy,.....,....." },   -- 58 blocks
    { ".....,.....,yz.zy,.y.y.", ".....,.....,yz.zy,.xxx.", ".....,.....,yz.zy,.....", "yzzzy,zzzzz,yzzzy,....." },   -- 32 blocks
}
-- A spine: a 13-long backbone and six pairs of ribs, each going `out` blocks sideways and then `down`.
local SPINES = { { 1, 1 }, { 2, 2 }, { 3, 4 }, { 4, 5 } }             -- 37, 61, 97 and 121 blocks

local function fossil_cells(kind)                                   -- 1..4 skulls, 5..8 spines -> { a, y, b, axis }, length, width
    local cells, long, wide = {}, 0, 0
    local function add(a, y, b, axis)
        cells[#cells + 1] = { a, y, b, axis }
        long, wide = math.max(long, a + 1), math.max(wide, b + 1)
    end
    if kind <= 4 then
        for y, layer in ipairs(SKULLS[kind]) do
            local a = 0
            for row in layer:gmatch("[^,]+") do
                for b = 1, #row do
                    local c = row:sub(b, b)
                    if c ~= "." then add(a, y - 1, b - 1, c) end
                end
                a = a + 1
            end
        end
    else
        local out, down = table.unpack(SPINES[kind - 4])
        for a = 0, 12 do
            add(a, down, out, "x")
            if a % 2 == 1 then
                for side = -1, 1, 2 do
                    for d = 1, out do add(a, down, out + side * d, "z") end
                    for d = 1, down do add(a, down - d, out + side * out, "y") end
                end
            end
        end
    end
    return cells, long, wide
end
mcl.fossil_cells = fossil_cells

mcl.chunk_decorate = mcl.chunk_decorate or {}
mcl.chunk_decorate[#mcl.chunk_decorate + 1] = function(chunk, cx, cz, seed)
    local h = (cx * 198491317 + cz * 6542989 + math.floor(tonumber(seed) or 0) * 357239 + 9311) & 0x7fffffff
    local function roll(n)
        h = (h * 1103515245 + 12345) & 0x7fffffff
        return (h >> 8) % n
    end
    roll(2)
    if roll(64) ~= 0 then return end
    local wx, wz = cx * 16 + 8, cz * 16 + 8
    if not OLD[mcl.terrain.biome(wx, wz)] then return end
    local base = mcl.terrain.height(wx, wz) - 24 + roll(10)          -- 15 to 24 blocks down
    if base < 6 then return end
    local air = engine.get_block_id("air")
    local coal = engine.get_block_id("coal_ore")
    local bone = { x = engine.get_block_id("bone_block_x"), y = engine.get_block_id("bone_block"),
                   z = engine.get_block_id("bone_block_z") }
    local cells, long, wide = fossil_cells(1 + roll(8))
    local turn = roll(4)                                             -- any of the four ways round
    for _, c in ipairs(cells) do
        local a, y, b, axis = c[1], c[2], c[3], c[4]
        if turn >= 2 then a, b = long - 1 - a, wide - 1 - b end
        local x, z = 8 - long // 2 + a, 8 - wide // 2 + b
        if turn % 2 == 1 then
            x, z = 8 - wide // 2 + b, 8 - long // 2 + (long - 1 - a)
            axis = axis == "x" and "z" or axis == "z" and "x" or "y"
        end
        -- as Minecraft lays them: a tenth of the bones are missing, then coal takes a tenth of the places
        local block = roll(10) ~= 0 and bone[axis] or nil
        if roll(10) == 0 then block = coal end
        if block and x >= 0 and x <= 15 and z >= 0 and z <= 15 and chunk:get_block(x, base + y, z) ~= air then
            chunk:set_block(x, base + y, z, block)
        end
    end
end

-- ---- (1.10) a rider who is teleported leaves the mount behind ----
local riding = require("riding")
function mcl.unseat(who)
    local x, y, z = mcl.player_pos(who)
    if not x then return end
    for _, e in ipairs(entities.in_radius(x, y, z, 4)) do
        for _, n in ipairs(riding.riders(e)) do
            if n == who then riding.dismount(e, who) return end
        end
    end
end

-- (1.10's auto-jump is switched on in game.conf: auto_jump = on)

-- (1.9) no crosshair with the camera behind the player
if engine.set_third_person_crosshair then engine.set_third_person_crosshair(false) end

-- (1.9) sneaking players are 1.65 blocks tall, and 0.6 while gliding
if engine.set_player_params then engine.set_player_params({ sneak_height = 1.5, glide_height = 0.6,
    sneak_drop = 0.6 }) end   -- (1.11: sneaking only holds you back from a drop of more than 0.6 blocks)

-- ---- (1.10) dust sifts down from sand and gravel that has nothing under it ----
local DUST = { sand = "mcl_dust_sand.png", red_sand = "mcl_dust_red_sand.png", gravel = "mcl_dust_gravel.png" }
local sifting = 0
local before_dust = on_update
function on_update(dt, ...)
    if mcl.playing() and engine.is_in_game() and particles and particles.spawn then
        sifting = sifting + dt
        if sifting >= 0.15 then
            sifting = 0
            local px, py, pz = engine.get_player_position()
            for _ = 1, 60 do
                local x, y, z = floor(px) + random(-9, 9), floor(py) + random(-3, 8), floor(pz) + random(-9, 9)
                local dust = DUST[engine.get_block_name(x, y, z)]
                if dust and engine.get_block_name(x, y - 1, z) == "air" then
                    particles.spawn({ pos = { x + random(), y - 0.05, z + random() }, texture = dust, amount = 1,
                        velocity = { 0, -0.4, 0 }, gravity = 4, life = 1.4, size = 0.09 })
                end
            end
        end
    end
    if before_dust then return before_dust(dt, ...) end
end

-- (1.10) a skeleton with a tipped arrow in its off hand shoots that kind, strays too; the arrow is never used up
-- (/summon skeleton <x y z> tipped_arrow_poison, or a command block)
do
    local def = entities._defs["mcl:skeleton"]
    local step = def.on_step
    def.on_step = function(self, dt, ...)
        local held = self.data.offhand
        if self.set_offhand_item and self.shown_off ~= (held or false) then     -- in the hand the bow is not in
            self.shown_off = held or false
            self:set_offhand_item(held and (held .. (self.data.lefty and "@arm0" or "@arm1")) or "")
        end
        if not held then return step(self, dt, ...) end
        local shoot = ranged.shoot
        ranged.shoot = function(name, ...)
            if name == "mcl:arrow" or name == "mcl:stray_arrow" or name == "mcl:flame_arrow" then name = "mcl:" .. held end
            return shoot(name, ...)
        end
        local ok, err = pcall(step, self, dt, ...)
        ranged.shoot = shoot
        if not ok then error(err, 0) end
    end
end

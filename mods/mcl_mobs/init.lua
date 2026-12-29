-- First animals (cow, pig, sheep) and the first night creature (zombie).

mcl.item("beef", "Raw Beef")
mcl.item("cooked_beef", "Steak")
mcl.item("porkchop", "Raw Porkchop")
mcl.item("cooked_porkchop", "Cooked Porkchop")
mcl.item("rotten_flesh", "Rotten Flesh")
mcl.item("chicken", "Raw Chicken", "mcl_chicken_raw.png")
mcl.item("cooked_chicken", "Cooked Chicken")
mcl.item("slime_ball", "Slimeball")
mcl.item("saddle", "Saddle")
mcl.stack_size.saddle = 1
-- (saddles are not crafted: they are found in dungeon chests)
require("furnaces").register_recipe({ input = "chicken", output = "cooked_chicken", time = 10 })
local riding = require("riding")
if events and events.on then
    events.on("riding:saddle", function(e)
        if not e.on then return end
        mcl.sound("mcl_armor_equip_leather", { e.mob:get_pos() }, 0.8)
        if e.player and not mcl.player_creative(e.player) then mcl.tell(e.player, "use_held", "saddle") end
    end)
end

-- ---- voices ----
-- The sounds come from tools/get_mineclonia_sounds (mcl.found_sounds). They are picked by the words in their names,
-- so mobs stay quiet until the tool has been run.
local NOT_KIND = { pigman = true, piglin = true, zombiepig = true, villager = true, cave = true }
local HURT = { hurt = true, damage = true, hit = true, angry = true }
local DIE = { death = true, die = true, dies = true, dying = true }
local OTHER = { attack = true, explode = true, explosion = true, shoot = true, eat = true, step = true, walk = true,
                footstep = true, saddle = true, milk = true, shear = true, converting = true, convert = true,
                door = true, ["break"] = true, mushroom = true, stew = true, lay = true, egg = true, child = true,
                jump = true, land = true,
                fuse = true, ignite = true, teleport = true }
local picked = {}

function mcl.mob_sound_names(kind, event)
    local key = kind .. " " .. event
    if picked[key] then return picked[key] end
    local out = {}
    for _, name in ipairs(mcl.found_sounds or {}) do
        local words, mine, hurt, die, other, fuse = {}, false, false, false, false, false
        for w in name:lower():gmatch("%a+") do
            if w == kind then mine = true end
            if NOT_KIND[w] and w ~= kind then other = true; mine = false; break end
            if HURT[w] then hurt = true end
            if DIE[w] then die = true end
            if OTHER[w] then other = true end
            if w == "fuse" or w == "ignite" or w == "hiss" then fuse = true end
        end
        if mine and ((event == "hurt" and hurt) or (event == "death" and die) or (event == "fuse" and fuse)
           or (event == "idle" and not (hurt or die or other or fuse))) then out[#out + 1] = name end
    end
    if mcl.found_sounds then picked[key] = out end
    return out
end

local function voice(self, kind, event)
    if mcl.variant_voice and mcl.variant_voice(self, kind, event) then return end     -- (a husk, a stray)
    local list, pitch = mcl.mob_sound_names(kind, event), 0.95 + math.random() * 0.1
    -- where Mineclonia has no file of its own for it: the nearest thing, at another pitch
    if #list == 0 and event == "death" then list, pitch = mcl.mob_sound_names(kind, "hurt"), 0.8 end
    if #list == 0 and event == "hurt" then list, pitch = mcl.mob_sound_names(kind, "idle"), 1.25 end
    if #list == 0 and event == "death" then list, pitch = mcl.mob_sound_names(kind, "idle"), 0.8 end
    if #list == 0 and event == "fuse" then list = { "tnt_ignite" } end
    if #list > 0 then
        local x, y, z = self:get_pos()
        mcl.sound(list[math.random(#list)], { x, y + 1, z }, 1, pitch)
    end
end

function mcl.game_cmd.hurt_hearts(x, y, z)
    if particles and particles.spawn then
        particles.spawn({ pos = { x, y, z }, texture = "mcl_hurt_heart.png", amount = 2, spread = { 0.4, 0.2, 0.4 },
            velocity = { 0, 0.8, 0 }, gravity = 2, life = 0.6, size = 0.12 })
    end
end

-- ---- how much spawns: Minecraft's caps (70 monsters and 10 animals near a player), tried all the time ----
if entities.set_spawning then
    entities.set_spawning({ interval = 0.5, attempts = 24, min_distance = 24, max_distance = 64,
        caps = { monster = 70, creature = 10 } })
    local CREATURE = { cow = true, pig = true, sheep = true, chicken = true, wolf = true, mooshroom = true }
    -- chance (Minecraft's weights), smallest and largest pack, most of the kind within 48 blocks
    local MONSTER = { zombie = { 1, 2, 4, 20 }, skeleton = { 1, 1, 4, 20 }, creeper = { 1, 1, 4, 20 },
        spider = { 1, 1, 4, 20 }, enderman = { 0.1, 1, 4, 8 }, slime = { 0.4, 1, 2, 8 },
        zombie_pigman = { 1, 4, 4, 30 }, ghast = { 0.3, 1, 1, 2 }, magma_cube = { 0.1, 1, 4, 6 }, blaze = { 1, 2, 3, 6 } }
    local add = entities.register_spawn
    function entities.register_spawn(r)
        local kind = tostring(r.name):match("^mcl:(.+)$")
        local m = MONSTER[kind]
        if m then
            r.category = "monster"
            if kind == "enderman" and r.dimensions then m = { 1, 1, 4, 30 } end      -- (they crowd the End)
            r.chance, r.group, r.max_nearby = m[1], { m[2], m[3] }, m[4]
        elseif CREATURE[kind] then
            r.category = "creature"
            r.chance, r.group, r.max_nearby = kind == "wolf" and 0.2 or 1, { 2, 4 }, 10
        end
        return add(r)
    end
end

local register = entities.register
local FALLS = { zombie = true, skeleton = true, creeper = true, spider = true, cave_spider = true }     -- (1.4: falling)
mcl.passenger_kinds = {}                      -- (1.9: who can sit in a boat)
local function register_mob(name, def)
    mcl.passenger_kinds[name] = true
    if name == "mcl:zombie" then mcl.gear.setup(def, { extra = { iron_sword = 0.007, iron_shovel = 0.014 } })
    elseif name == "mcl:skeleton" then mcl.gear.setup(def, { weapon = "bow" }) end
    local kind = def.voice or name:match(":([%a_]+)")
    local step, punch, death = def.on_step, def.on_punch, def.on_death
    def.on_step = function(self, dt)
        -- (1.5) they do not stroll across rails; only one that is after somebody will cross them
        if self.chasing and self.chasing > 0 then self.chasing = self.chasing - dt
        elseif self:path_state() == "following" then
            local x, y, z = self:get_pos()
            local yaw = math.rad(self:get_yaw() or 0)
            local ax, az = math.floor(x + math.cos(yaw) * 0.8), math.floor(z + math.sin(yaw) * 0.8)
            if (ax ~= math.floor(x) or az ~= math.floor(z)) and engine.get_block_name(ax, math.floor(y + 0.2), az):find("rail")
               and not engine.get_block_name(math.floor(x), math.floor(y + 0.2), math.floor(z)):find("rail") then
                self:stop()
            end
        end
        self.quiet = (self.quiet or math.random() * 10) - dt
        if self.quiet <= 0 then self.quiet = 8 + math.random() * 12; voice(self, kind, "idle") end
        if FALLS[kind] and self:get_attached() == nil then
            local fell = mcl.landed(self)
            if fell then
                local x, y, z = self:get_pos()
                if kind == "creeper" and fell >= 2 then          -- 1.5 ticks of fuse for each block, short of going off
                    local lit = self.fuse
                    self.fuse = math.min(1.25, (self.fuse or 0) + fell * 0.075)
                    if not lit then voice(self, kind, "fuse") end
                end
                local n = engine.get_block_name(math.floor(x), math.floor(y + 0.2), math.floor(z))
                if fell > 3 and mcl.fall_dust then mcl.fall_dust(x, y, z, fell) end
                if fell > 3.5 and n ~= "water" and n ~= "flowing_water" then self:damage(math.floor(fell - 2.99)) end
                if not self:is_alive() then return end
            end
        end
        if step then
            local before = self.fuse
            step(self, dt)
            if kind == "creeper" and self.fuse and not before and self:is_alive() then voice(self, kind, "fuse") end
        end
    end
    def.on_punch = function(self, ...)
        local who = ...
        if mcl.hurt_by then mcl.hurt_by(self, who) end
        voice(self, kind, "hurt")
        local x, y, z = self:get_pos()                     -- (1.9: a brown heart or two come off)
        mcl.tell_all("hurt_hearts", x, y + ((def.hitbox or {})[2] or 1) * 0.8, z)
        if punch then return punch(self, ...) end
    end
    def.on_death = function(self, ...)
        voice(self, kind, "death")
        if death then return death(self, ...) end
    end
    if def.despawn and not def.friendly then
        local spawned = def.on_spawn
        def.on_spawn = function(self, data)
            local x, y, z = self:get_pos()
            if not data and engine.get_block_name(math.floor(x), math.floor(y - 0.5), math.floor(z)) == "mycelium" then
                self:remove() return
            end
            if spawned then return spawned(self, data) end
        end
    end
    return register(name, def)
end

local function animate(self)
    local moving = self:path_state() == "following"
    local up = self.hunting and self.name == "mcl:zombie" and "_hostile" or ""         -- (1.9)
    self:set_animation((moving and "walk" or "idle") .. up)
end

-- ---- who a monster is after ----
-- (1.3) A monster turns on whoever last hit it, a player or another creature. Players in creative or spectator are
-- left alone, except for a few seconds after they hit one.
local GRUDGE, FORGIVE = 30, 3           -- seconds; how long one against a creative player lasts

local function out_of_it(name)                       -- (1.4: nor anyone who can't be seen)
    return mcl.player_creative(name) or mcl.player_mode(name) == "spectator" or effects.has(name, "mcl:invisibility") ~= nil
end

-- who = a player's name, or the creature that did it
function mcl.hurt_by(mob, who)
    if not mob or not who or who == "" or mob == who then return end
    if type(who) == "string" and mcl.player_creative(who) then return end       -- (1.6: nothing turns on a creative player)
    if type(who) == "string" then
        mob.grudge = { who = who, left = out_of_it(who) and FORGIVE or GRUDGE }
    elseif type(who) == "table" and who.is_alive then
        mob.grudge = { who = who, left = GRUDGE }
    end
end

-- what each player has on their head (their own game says)
local worn_head, head_told = {}, nil
local HEAD_OF = { ["mcl:zombie"] = "zombie_head", ["mcl:skeleton"] = "skeleton_skull", ["mcl:creeper"] = "creeper_head" }
function mcl.world_cmd.worn_head(who, item) worn_head[who] = tostring(item):sub(1, 40) end
local before_head = on_update
function on_update(dt, ...)
    if mcl.playing() and engine.is_in_game() and mcl.armor and mcl.armor.slot then
        local s = mcl.armor.slot(1)
        local now = s and (s.name or s.item) or ""
        if now ~= head_told then head_told = now; mcl.ask_world("worn_head", now) end
    else head_told = nil end
    if before_head then return before_head(dt, ...) end
end

-- -> name, x, y, z for a player (name nil, x, y, z, creature for a creature); nothing if there is nobody
function mcl.prey(self, range, dt)
    local x, y, z = self:get_pos()
    local g = self.grudge
    if g then
        g.left = g.left - (dt or 0)
        if g.left > 0 then
            if type(g.who) == "table" then
                if g.who:is_alive() then
                    local ex, ey, ez = g.who:get_pos()
                    if self:distance_to(ex, ey, ez) <= 24 then return nil, ex, ey, ez, g.who end
                end
            else
                for _, p in ipairs(entities.get_players()) do
                    if p.name == g.who and self:distance_to(p.x, p.y, p.z) <= math.max(range, 24) then return p.name, p.x, p.y, p.z end
                end
            end
        end
        self.grudge = nil
    end
    local best, near
    for _, p in ipairs(entities.get_players()) do
        local d = self:distance_to(p.x, p.y, p.z)
        local far = (worn_head[p.name] == HEAD_OF[self.name]) and HEAD_OF[self.name] and range / 2 or range      -- (1.9)
        if d <= far and (not near or d < near) and not out_of_it(p.name) then best, near = p, d end
    end
    if best then return best.name, best.x, best.y, best.z end
end

-- ---- (1.4) falling ----
-- A monster after someone will jump down to them, further the healthier it is (and the harder the game); it is hurt
-- by a long drop like anyone else, and a creeper that lands from one is already lighting its fuse.
local HARD = { peaceful = 1, easy = 1, normal = 2, hard = 3 }
local prey = mcl.prey
function mcl.prey(self, range, dt)
    local name, px, py, pz, foe = prey(self, range, dt)
    if name or foe then self.chasing = 1 end
    self.hunting = (name or foe) ~= nil
    local drop = 3
    if name or foe then
        local hard = HARD[difficulty and difficulty.get and difficulty.get() or "normal"] or 2
        local top = (entities._defs[self.name] or {}).health or 20
        drop = 3 + math.max(0, math.floor(self:get_health() - top * 0.33) - (3 - hard) * 4)
    end
    if drop ~= self.max_drop then self.max_drop = drop self:set_max_drop(drop) end
    return name, px, py, pz, foe
end

-- -> how many blocks it has just landed from (nil: it hasn't)
function mcl.landed(self)
    local _, y = self:get_pos()
    if self:is_on_ground() then
        local from = self.air_top
        self.air_top = nil
        if from and from - y > 0.5 then return from - y end
    else
        self.air_top = math.max(self.air_top or y, y)
    end
end

-- ---- running away when hit ----
local RUN_FOR, RUN_SPEED = 5, 4          -- seconds, blocks a second

-- somewhere further from whoever is near: straight away first, then to either side
local function run_away(self)
    local x, y, z = self:get_pos()
    local name, px, _, pz = entities.nearest_player(x, y, z, 32)
    if name then
        local away = math.atan(z - pz, x - px)
        for _, turn in ipairs({ 0, 0.8, -0.8, 1.6, -1.6 }) do
            local a = away + turn + (math.random() - 0.5) * 0.5
            local d = 6 + math.random() * 4
            local tx, tz = x + math.cos(a) * d, z + math.sin(a) * d
            for _, up in ipairs({ 0, 1, -1, 2, -2 }) do        -- the ground there may be higher or lower
                local below = engine.get_block_name(math.floor(tx), math.floor(y + up) - 1, math.floor(tz))
                local here = engine.get_block_name(math.floor(tx), math.floor(y + up), math.floor(tz))
                if below ~= "air" and below ~= "water" and here ~= "water"
                   and self:go_to(tx, y + up, tz, RUN_SPEED) then return end
            end
        end
    end
    self:wander(10, RUN_SPEED)           -- cornered: anywhere will do
end

local SEEDS = { wheat_seeds = true, melon_seeds = true, pumpkin_seeds = true, beetroot_seeds = true }
local wear_fleece
local BREEDING = {                     -- what each is fed (1.0)
    cow = { food = { wheat = true } },
    mooshroom = { food = { wheat = true } },
    pig = { food = { carrot = true, potato = true, beetroot = true }, tempt = { carrot_on_a_stick = true } },   -- (1.9: any root)
    chicken = { food = SEEDS },
    sheep = { food = { wheat = true },
        look = function(self) wear_fleece(self) end,
        child = function(a, b) return { colour = (math.random(2) == 1 and a or b).data.colour } end },
}

local function animal(name, hitbox, health, drops, scale, extra)
    local def = {
        hitbox = hitbox, health = health, model = name .. ".geo.json", texture = "mcl_" .. name .. ".png",
        animations = "quadruped.animation.json", drops = drops, scale = scale,
        on_punch = function(self)
            self.flee = RUN_FOR
            self.turn_in = 0.3                 -- let the knockback finish, then run
            self:stop()
        end,
        on_step = function(self, dt)
            if self.flee then
                self.flee = self.flee - dt
                self.turn_in = self.turn_in - dt
                if self.turn_in <= 0 and (self:path_state() ~= "following" or self.turn_in < -1.5) then
                    self.turn_in = 0
                    run_away(self)
                end
                if self.flee <= 0 then self.flee = nil; self:stop(); self.wait = 2 end
                self:set_animation(self:path_state() == "following" and "walk" or "idle", 2)
                return
            end
            self.wait = (self.wait or 0) - dt
            if self.wait <= 0 then
                self.wait = 4 + math.random() * 6
                self:wander(8, 1)
            end
            animate(self)
        end,
    }
    if extra then def = extra(def) or def end
    local b = BREEDING[name]
    if b then
        mcl.breeding.setup("mcl:" .. name, def, { food = b.food, tempt = b.tempt, child = b.child, animate = animate,
            look = b.look or function(self)
                self:set_model(name .. (self.data.baby and "_baby" or "") .. ".geo.json", "mcl_" .. name .. ".png")
            end })
    end
    register_mob("mcl:" .. name, def)
    entities.register_spawn({ name = "mcl:" .. name, on = def.spawn_on or { "grass", "snowy_grass" }, min_light = 9, sky = true,
        when = "day", chance = 0.1, group = { 2, 3 }, max_nearby = 4,
        -- (1.10) the ice plains, ice mountains and ice spikes have only rabbits and polar bears
        can_spawn = function(x, _, z)
            local b = mcl.terrain and mcl.terrain.biome(math.floor(x), math.floor(z))
            return b ~= "snowy_plains" and b ~= "ice_mountains" and b ~= "ice_spikes"
        end })
end
animal("cow", { 0.9, 1.4 }, 10, { { "beef", 1, 3 }, { "leather", 0, 2 } }, nil, function(def)
    def.on_right_click = function(self, player, item)
        if item ~= "bucket" then return false end
        mcl.tell(player, "milked")
        mcl.sound("mobs_mc_cow_milk", { self:get_pos() }, 0.8)
        return true
    end
    return def
end)
-- mooshrooms (1.0): on mushroom islands. A bowl fills with stew; shears turn one back into a cow.
mcl.item("mushroom_stew", "Mushroom Stew")
animal("mooshroom", { 0.9, 1.4 }, 10, { { "beef", 1, 3 }, { "leather", 0, 2 } }, nil, function(def)
    def.voice, def.spawn_on = "cow", { "mycelium" }
    def.on_right_click = function(self, player, item)
        local x, y, z = self:get_pos()
        if item == "bowl" or item == "bucket" then
            mcl.tell(player, item == "bowl" and "stewed" or "milked")
            mcl.sound("mobs_mc_cow_milk", { x, y, z }, 0.8)
            return true
        end
        if item ~= "shears" then return false end
        self:remove()
        engine.drop_item("mushroom_red", 5, x, y + 1.2, z)
        entities.spawn("mcl:cow", x, y, z)
        mcl.sound("mcl_tools_shears_cut", { x, y, z }, 0.8)
        if not mcl.player_creative(player) then mcl.tell(player, "shear_wear") end
        return true
    end
    return def
end)
-- a pig takes a saddle, and can then be ridden: W/S and the mouse steer, Shift gets off
animal("pig", { 0.9, 0.9 }, 10, { { "porkchop", 1, 3 } }, nil, function(def)
    local death = def.on_death
    def.on_death = function(self, ...)
        if riding.saddled(self) then
            local x, y, z = self:get_pos()
            engine.drop_item("saddle", 1, x, y + 0.5, z)
        end
        if death then return death(self, ...) end
    end
    return riding.apply(def, { saddle = "saddle", saddle_model = "pig.geo.json", saddle_texture = "mcl_pig_saddled.png",
        can_ride = function(_, _, held) return held ~= "saddle" end,     -- (whatever else is in your hand)
        seat_height = 0.65, speed = 4, sprint_speed = 6, jump = 7,
        control = function(self, rider, inp, dt) if mcl.steer_pig then return mcl.steer_pig(self, rider, inp, dt) end end,
        animate = function(self, forward, side) self:set_animation((forward ~= 0 or side ~= 0) and "walk" or "idle", 2) end })
end)

-- chickens flutter down instead of falling, and lay eggs
animal("chicken", { 0.4, 0.8 }, 4, { { "chicken", 1, 1 }, { "feather", 0, 2 } }, nil, function(def)
    local step = def.on_step
    def.on_step = function(self, dt)
        step(self, dt)
        if not self:is_alive() then return end
        local vx, vy, vz = self:get_velocity()
        if vy < -2 then self:set_velocity(vx, -2, vz) end
        if self.data.baby then return end
        self.data.egg = (self.data.egg or (200 + math.random(200))) - dt
        if self.data.egg <= 0 then
            self.data.egg = 300 + math.random(300)
            local x, y, z = self:get_pos()
            engine.drop_item("egg", 1, x, y + 0.3, z)
            mcl.sound("mobs_mc_chicken_lay_egg", { x, y, z }, 0.7)
        end
    end
    return def
end)

-- ---- slimes: three sizes, hopping about in the dark underground; big ones break into small ones ----
local SLIME = { [1] = { health = 1, hit = 0, speed = 2 }, [2] = { health = 4, hit = 2, speed = 2.5 },
                [4] = { health = 16, hit = 4, speed = 3 } }
register_mob("mcl:slime", {
    hitbox = { 0.5, 0.5 }, health = 16, model = "slime.geo.json", texture = "mcl_slime.png", despawn = true,
    on_spawn = function(self, data)
        if not SLIME[self.data.size] then
            self.data.size = data and SLIME[data.size] and data.size or ({ 1, 2, 4 })[math.random(3)]
            self:set_health(SLIME[self.data.size].health)
        end
        self:set_scale(self.data.size, true)
    end,
    on_step = function(self, dt)
        local size = SLIME[self.data.size] or SLIME[1]
        self.cooldown = math.max(0, (self.cooldown or 0) - dt)
        local x, y, z = self:get_pos()
        local name, px, py, pz = entities.nearest_player(x, y, z, 16)
        local foe = self.grudge and type(self.grudge.who) == "table" and self.grudge.who       -- (1.9)
        if foe then
            self.grudge.left = self.grudge.left - dt
            if self.grudge.left <= 0 or not foe:is_alive() then self.grudge = nil
            else
                name, px, py, pz = nil, foe:get_pos()
                if size.hit > 0 and self.cooldown <= 0 and self:distance_to(px, py, pz) < 0.45 + self.data.size * 0.25 then
                    self.cooldown = 1 foe:damage(size.hit, self)
                end
            end
        end
        if name and size.hit > 0 and self.cooldown <= 0 and self:distance_to(px, py, pz) < 0.45 + self.data.size * 0.25 then
            self.cooldown = 1
            entities.damage_player(name, size.hit, "A slime got you", self.id)
            mcl.sound("green_slime_attack", { x, y, z }, 0.6)          -- (1.9)
        end
        local ground = self:is_on_ground()
        if ground then
            if not self.landed then self.landed = true; mcl.sound("green_slime_land", { x, y, z }, 0.4) end
            self.hop = (self.hop or math.random()) - dt
            if self.hop <= 0 then
                self.hop = 0.6 + math.random() * 1.2
                local a = px and math.atan(pz - z, px - x) or math.random() * 2 * math.pi
                self:set_yaw(math.deg(a))
                self.vx, self.vz = math.cos(a) * size.speed, math.sin(a) * size.speed
                self:set_velocity(self.vx, 6, self.vz)
                self.landed = false
                mcl.sound("green_slime_jump", { x, y, z }, 0.4)
            end
        else
            local _, vy = self:get_velocity()
            self:set_velocity(self.vx or 0, vy, self.vz or 0)     -- keep going through the air
        end
    end,
    on_death = function(self)
        local x, y, z = self:get_pos()
        local size = self.data.size or 1
        if size > 1 then
            for i = 1, 2 + math.random(0, 2) do
                entities.spawn("mcl:slime", x + math.random() - 0.5, y + 0.3, z + math.random() - 0.5, { size = size // 2 })
            end
        else
            local n = math.random(0, 2)
            if n > 0 then engine.drop_item("slime_ball", n, x, y + 0.2, z) end
        end
    end,
})
entities.register_spawn({ name = "mcl:slime", on = { "stone", "dirt", "gravel" }, max_light = 7, max_y = 40,
    when = "any", chance = 0.04, group = { 1, 1 }, max_nearby = 3 })
-- Sheep come in wool colours (mostly white), keep theirs, drop it, and take a dye.
local DYES = {}
for _, c in ipairs({ "white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray", "light_gray",
    "cyan", "purple", "blue", "brown", "green", "red", "black" }) do DYES[c .. "_dye"] = c end

local function natural_colour()
    local r = math.random()
    if r < 0.05 then return "black" elseif r < 0.10 then return "gray" elseif r < 0.15 then return "light_gray"
    elseif r < 0.18 then return "brown" elseif r < 0.1816 then return "pink" end
    return "white"
end

function wear_fleece(self)
    self.data.colour = self.data.colour or natural_colour()
    self.shown = self.data.shorn and "shorn" or self.data.colour
    if self.data.shorn then
        self:set_model(self.data.baby and "sheep_shorn_baby.geo.json" or "sheep_shorn.geo.json", "mcl_sheep.png")  -- no fleece
    else
        self:set_model(self.data.baby and "sheep_baby.geo.json" or "sheep.geo.json",
            self.shown == "white" and "mcl_sheep.png" or "mcl_sheep_" .. self.shown .. ".png")
    end
end

animal("sheep", { 0.9, 1.3 }, 8, {}, 0.9, function(def)   -- Mineclonia draws sheep a little small
    local step, death = def.on_step, def.on_death
    def.on_step = function(self, dt)
        if not self.shown then wear_fleece(self) end
        step(self, dt)
        if not self.data.shorn or not self:is_alive() then return end
        -- a shorn sheep grows its wool back by eating grass
        self.graze = (self.graze or (20 + math.random(60))) - dt
        if self.graze > 0 then return end
        self.graze = 10 + math.random(30)
        local x, y, z = self:get_pos()
        local bx, by, bz = math.floor(x), math.floor(y - 0.5), math.floor(z)
        local under, at = engine.get_block_name(bx, by, bz), engine.get_block_name(bx, by + 1, bz)
        if at == "tall_grass" then engine.set_block(bx, by + 1, bz, "air")
        elseif under == "grass" then engine.set_block(bx, by, bz, "dirt")
        else return end
        mcl.sound("default_dig_crumbly", { x, y, z }, 0.6)
        self.data.shorn = nil
        wear_fleece(self)
    end
    def.on_right_click = function(self, player, item)
        if item == "shears" then
            if self.data.shorn then return true end
            local x, y, z = self:get_pos()
            for _ = 1, math.random(1, 3) do
                engine.drop_item("wool_" .. (self.data.colour or "white"), 1, x, y + 0.8, z)
            end
            self.data.shorn, self.graze = true, nil
            wear_fleece(self)
            mcl.sound("mcl_tools_shears_cut", { x, y, z }, 0.8)
            if not mcl.player_creative(player) then mcl.tell(player, "shear_wear") end
            return true
        end
        local colour = DYES[item or ""]
        if not colour or colour == (self.data.colour or "white") then return false end
        self.data.colour = colour
        wear_fleece(self)
        mcl.sound("mcl_sounds_cloth", { self:get_pos() }, 0.7)
        if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end
        return true
    end
    def.on_death = function(self, ...)
        local x, y, z = self:get_pos()
        if not self.data.shorn then
            engine.drop_item("wool_" .. (self.data.colour or "white"), math.random(1, 2), x, y + 0.5, z)
        end
        if not self.data.baby then engine.drop_item("mutton", math.random(1, 2), x, y + 0.5, z) end     -- (1.8)
        if death then return death(self, ...) end
    end
    return def
end)

-- ---- squid: as in Minecraft 1.11 ----
-- One stroke after another: the arms spread, then snap shut and drive it forward, and it coasts. It wanders in any
-- direction, its body tipping to lead the way; it pays nobody any attention, and out of water it lies and suffocates.
local SQUID_ARMS = {}
for i = 0, 7 do SQUID_ARMS[i] = { math.cos(i * math.pi / 4), math.sin(i * math.pi / 4) } end     -- where each arm hangs

local function squid_pose(self, spread, tip)
    spread, tip = math.floor(spread + 0.5), math.floor(tip + 0.5)
    if spread == self.shown_spread and tip == self.shown_tip then return end      -- (nothing new to tell anyone)
    self.shown_spread, self.shown_tip = spread, tip
    self:set_bone_rotation("root", tip, 0, 0)
    for i = 0, 7 do
        local c = SQUID_ARMS[i]
        self:set_bone_rotation("tentacle" .. i, -spread * c[2], 0, spread * c[1])
    end
end

register_mob("mcl:squid", {
    hitbox = { 0.8, 0.8 }, health = 10, model = "squid.geo.json", texture = "mcl_squid.png",
    scale = 0.65, gravity = false, despawn = true,
    drops = { { "ink_sac", 1, 3 } },
    on_step = function(self, dt)
        local x, y, z = self:get_pos()
        local function water(px, py, pz)
            local n = engine.get_block_name(math.floor(px), math.floor(py), math.floor(pz))
            return n == "water" or n == "flowing_water"
        end
        if not self.beat then                                  -- its own rhythm (radians per second)
            self.beat, self.rate = math.random() * 2 * math.pi, 4 / (math.random() + 1)
            self.tip, self.push = 0, 0
        end
        self.beat = self.beat + self.rate * dt
        if self.beat >= 2 * math.pi then
            self.beat = self.beat % (2 * math.pi)
            if math.random() < 0.1 then self.rate = 4 / (math.random() + 1) end
        end

        if not water(x, y + 0.4, z) then                       -- stranded: it cannot move, and suffocates
            local _, vy = self:get_velocity()
            self:set_velocity(0, math.max(-12, vy - 20 * dt), 0)
            self.dry = (self.dry or 0) + dt
            if self.dry > 16 then self.dry = 15; self:damage(2) end
            self.push = 0
            self.tip = self.tip + (90 - self.tip) * math.min(1, 2 * dt)
            squid_pose(self, math.abs(math.sin(self.beat)) * 45, self.tip)
            return
        end
        self.dry = 0

        if not self.dx or math.random() < dt * 0.4 then        -- a new way to go, every couple of seconds or so
            local a = math.random() * 2 * math.pi
            self.dx, self.dy, self.dz = math.cos(a), math.random() - 0.5, math.sin(a)
        end
        local spread = 0
        if self.beat < math.pi then
            local f = self.beat / math.pi
            spread = math.sin(f * f * math.pi) * 45
            if f > 0.75 then self.push = 1 end                 -- the arms snap shut: the stroke
        else
            self.push = self.push * 0.9 ^ (dt * 20)            -- coasting
        end
        -- turn back before leaving the water
        if not water(x + self.dx, y + 0.4, z + self.dz) then self.dx, self.dz = -self.dx, -self.dz end
        if self.dy > 0 and not water(x, y + 1.7, z) then self.dy = -0.3 end
        if self.dy < 0 and not water(x, y - 0.4, z) then self.dy = 0.3 end
        local speed = 4 * self.push
        self:set_velocity(self.dx * speed, self.dy * speed, self.dz * speed)
        -- the body comes round to lead with its mantle: upright going up, level going along, head down diving
        local lean = math.deg(math.atan(1, self.dy))
        self.tip = self.tip + (lean - self.tip) * (1 - 0.9 ^ (dt * 20))
        self:set_yaw(math.deg(math.atan(self.dz, self.dx)))
        squid_pose(self, spread, self.tip)
    end,
})

-- (the engine only spawns things on dry ground, so squid have their own)
local squid_timer = 0
local previous_squid = on_update
function on_update(dt, ...)
    if mcl.playing() and mcl.authority() then
        squid_timer = squid_timer + dt
        if squid_timer >= 4 then
            squid_timer = 0
            for _, p in ipairs(entities.get_players()) do
                local a, d = math.random() * 2 * math.pi, 20 + math.random() * 24
                local x, z = math.floor(p.x + math.cos(a) * d), math.floor(p.z + math.sin(a) * d)
                local y = math.random(52, 61)
                local deep = engine.get_block_name(x, y, z) == "water" and engine.get_block_name(x, y + 1, z) == "water"
                if deep and #entities.in_radius(x, y, z, 48, "mcl:squid") < 4 then
                    for _ = 1, math.random(1, 3) do
                        entities.spawn("mcl:squid", x + 0.5 + math.random() - 0.5, y, z + 0.5 + math.random() - 0.5)
                    end
                end
            end
        end
    end
    if previous_squid then return previous_squid(dt, ...) end
end

register_mob("mcl:zombie", {
    hitbox = { 0.6, 1.9 }, health = 20, model = "zombie.geo.json", texture = "mcl_zombie.png",
    animations = "zombie.animation.json", despawn = true, drops = { { "rotten_flesh", 0, 2 }, { "feather", 0, 2 } },
    on_spawn = function(self, data) if data and data.siege then self.data.siege = data.siege end end,
    on_step = function(self, dt)
        self.cooldown = math.max(0, (self.cooldown or 0) - dt)
        local x, y, z = self:get_pos()
        local t = sky.get_time()
        local pace = self.data.baby and 1.5 or 1                 -- (babies are half as fast again, and don't burn)
        if not mcl.gear.sunproof(self) and t > 0.55 and t < 0.9 and engine.get_light_level(math.floor(x), math.floor(y + 1), math.floor(z)) >= 12
       and not (mcl.raining_at and mcl.raining_at(x, y + 1, z)) then
            self.burn = (self.burn or 0) + dt            -- daylight
            self.burning_in_sun = 1.5
            if self.burn >= 1 then self.burn = 0; self:damage(3) end
            if mcl.douse_cauldron and mcl.douse_cauldron(math.floor(x), math.floor(y + 0.2), math.floor(z)) then
                self.burn, self.burning_in_sun = -2, 0           -- (1.7)
            end
        else
            self.burning_in_sun = (self.burning_in_sun or 0) - dt
        end
        -- (1.5) they notice you from forty blocks, and one that does brings the others near it
        local name, px, py, pz = mcl.prey(self, attributes.of(self).get("follow_range", 40), dt)
        if name and self:can_see_player(name) then
            self.call = (self.call or 0) - dt
            if self.call <= 0 then
                self.call = 3
                for _, e in ipairs(entities.in_radius(x, y, z, 16, "mcl:zombie")) do
                    if e.id ~= self.id and not e.grudge then e.grudge = { who = name, left = 8 } end
                end
            end
        end
        if name and (self:can_see_player(name) or (self.grudge and self.grudge.who == name)) then
            if self:distance_to(px, py, pz) < 1.5 then
                self:stop()
                self:look_at(px, pz)
                if self.cooldown <= 0 then
                    self.cooldown = 1
                    -- (1.5) the worse hurt it is, the harder it hits; a burning one sets you alight
                    local hurt = math.max(0, math.floor((20 - self:get_health()) / 5))
                    local struck = entities.damage_player(name, 3 + hurt + mcl.gear.weapon_damage(self.data.gear and self.data.gear.hand), "A zombie got you", self.id)
                    local sunlit = self.burning_in_sun and self.burning_in_sun > 0
                    -- (1.10) a burning zombie with an empty hand only sometimes sets you alight, more the harder the game
                    local d = difficulty and difficulty.get and difficulty.get() or "normal"
                    local spread = ({ normal = 0.15, hard = 0.3 })[d] or 0
                    if (sunlit or (mcl.is_alight and mcl.is_alight(self.id))) and not (self.data.gear and self.data.gear.hand)
                       and math.random() < spread and struck ~= "blocked" then mcl.tell(name, "ablaze") end
                end
            else
                self:go_to(px, py, pz, 2.3 * pace)
            end
        else
            local folk, near = nil, 16
            for _, e in ipairs(entities.in_radius(x, y, z, 16, "mcl:villager")) do
                local far = self:distance_to(e:get_pos())
                if far < near then folk, near = e, far end
            end
            if folk and near < 1.5 then
                self:stop()
                if self.cooldown <= 0 then
                    self.cooldown = 1
                    local vx, vy, vz = folk:get_pos()
                    local job = folk.data and folk.data.job
                    folk:damage(3)
                    if not folk:is_alive() and mcl.villager_killed then mcl.villager_killed(vx, vy, vz, job) end
                end
            elseif folk then
                self.plan = (self.plan or 0) - dt
                if self.plan <= 0 then self.plan = 0.5; local vx, vy, vz = folk:get_pos(); self:go_to(vx, vy, vz, 2.3) end
            elseif self:path_state() ~= "following" then
                self.wait = (self.wait or 0) - dt
                local siege = self.data.siege             -- (a siege's zombie makes for the middle of the village)
                if self.wait <= 0 then
                    self.wait = 5
                    if siege and self:distance_to(siege[1], y, siege[2]) > 6 then self:go_to(siege[1], y, siege[2], 2.0)
                    else self:wander(8, 1) end
                end
            end
        end
        animate(self)
    end,
})
entities.register_spawn({ name = "mcl:zombie", max_light = 7, when = "any", chance = 0.15,
    group = { 1, 2 }, max_nearby = 4 })

-- ---- Indev's other monsters ----
local function burn_in_daylight(self, dt)
    local x, y, z = self:get_pos()
    local t = sky.get_time()
    if t > 0.55 and t < 0.9 and engine.get_light_level(math.floor(x), math.floor(y + 1), math.floor(z)) >= 12
       and not (mcl.raining_at and mcl.raining_at(x, y + 1, z)) then
        self.burn = (self.burn or 0) + dt
        if self.burn >= 1 then self.burn = 0; self:damage(3) end
    end
end

local function idle(self, dt)
    if self:path_state() == "following" then return end
    self.wait = (self.wait or 0) - dt
    if self.wait <= 0 then self.wait = 5; self:wander(8, 1) end
end

-- ---- spider jockeys (Alpha v1.0.17): now and then a spider turns up with a skeleton on its back ----
local JOCKEY_CHANCE = 100                 -- one spider in this many
local SEAT = 0.35                         -- the rider's feet above the spider's: its hips rest on the spider's back

local function seat(rider, spider)
    rider.data.riding, rider.lost = true, 0
    rider:attach_to(spider, 0, SEAT, 0, false)     -- (false: the skeleton turns by itself, to aim)
end

mcl.seat_rider = function(rider, mount, height) rider:attach_to(mount, 0, height, 0, false) end      -- (1.9: horsemen)

-- skeletons keep their distance and shoot, and run from wolves
-- (1.9) while it draws: sideways one way for a while then the other, back from anyone close, up on anyone far
local function strafe(self, dt, px, pz)
    local x, y, z = self:get_pos()
    self.side_t = (self.side_t or 0) - dt
    if self.side_t <= 0 then self.side_t, self.side = 0.8 + math.random() * 1.6, math.random(2) == 1 and 1 or -1 end
    local dx, dz = px - x, pz - z
    local far = math.max(0.1, math.sqrt(dx * dx + dz * dz))
    dx, dz = dx / far, dz / far
    local along = far < 5 and -1 or far > 11 and 1 or 0
    local vx, vz = (dx * along - dz * self.side * 0.7) * 1.8, (dz * along + dx * self.side * 0.7) * 1.8
    local nx, nz = math.floor(x + vx * 0.4), math.floor(z + vz * 0.4)
    local _, vy = self:get_velocity()
    if engine.is_opaque(nx, math.floor(y - 0.5), nz) and not engine.is_opaque(nx, math.floor(y + 0.5), nz) then
        self:set_velocity(vx, vy, vz)
    else self.side = -self.side end
end

-- (1.9) one hurt by another creature turns on it
function mcl.retaliate(self, dt, damage, speed)
    local g = self.grudge
    local foe = g and type(g.who) == "table" and g.who
    if not foe then return false end
    g.left = g.left - dt
    if g.left <= 0 or not foe:is_alive() then self.grudge = nil return false end
    local x, y, z = self:get_pos()
    local fx, fy, fz = foe:get_pos()
    if self:distance_to(fx, fy, fz) < 1.3 then
        self.bite = (self.bite or 0) - dt
        if self.bite <= 0 then self.bite = 1 foe:damage(damage, self) end
        self:stop()
    else
        self:go_to(fx, fy, fz, speed)
    end
    return true
end

register_mob("mcl:skeleton", {
    hitbox = { 0.6, 1.99 }, health = 20, model = "skeleton.geo.json", texture = "mcl_skeleton.png",
    animations = "zombie.animation.json", despawn = true, drops = { { "bone", 0, 2 }, { "arrow", 0, 2 } },
    on_step = function(self, dt)
        local wolf = entities.in_radius(select(1, self:get_pos()), select(2, self:get_pos()), select(3, self:get_pos()), 6, "mcl:wolf")[1]
        if wolf then                                              -- (1.8) they are afraid of wolves
            local x, y, z = self:get_pos()
            local wx, _, wz = wolf:get_pos()
            local far = math.max(0.1, math.sqrt((x - wx) ^ 2 + (z - wz) ^ 2))
            self:go_to(x + (x - wx) / far * 7, y, z + (z - wz) / far * 7, 2.6)
            return
        end
        local riding_spider = self:get_attached() ~= nil
        if self.data.riding and not riding_spider then
            local sx, sy, sz = self:get_pos()
            for _, e in ipairs(entities.in_radius(sx, sy, sz, 2, "mcl:spider")) do
                if #e:get_children() == 0 then seat(self, e); riding_spider = true break end
            end
            self.lost = (self.lost or 0) + dt
            if not riding_spider and self.lost > 3 then self.data.riding = nil end     -- its spider is gone
        end
        if not mcl.gear.sunproof(self) then burn_in_daylight(self, dt) end
        if not self:is_alive() then return end          -- (burnt up)
        self.cooldown = math.max(0, (self.cooldown or 1) - dt)
        local x, y, z = self:get_pos()
        local wolf = entities.in_radius(x, y, z, 6, "mcl:wolf")[1]
        if wolf and not riding_spider then
            local wx, wy, wz = wolf:get_pos()
            local away = math.atan(z - wz, x - wx)
            self:go_to(x + math.cos(away) * 6, y, z + math.sin(away) * 6, 2.8)
            animate(self)
            return
        end
        local name, px, py, pz, foe = mcl.prey(self, 24, dt)
        if foe or (name and self:can_see_player(name)) then
            if self:distance_to(px, py, pz) > 15 then          -- (1.5: from fifteen blocks, not ten or twelve)
                self:go_to(px, py, pz, 2.2)
            else
                self:stop()
                if not riding_spider then strafe(self, dt, px, pz) end
                self:look_at(px, pz)
                -- the bow is seen being drawn in the last moment before the shot
                local pull = self.cooldown <= 0 and "bow" or self.cooldown < 0.25 and "bow_pulling_2"
                             or self.cooldown < 0.55 and "bow_pulling_1" or self.cooldown < 0.9 and "bow_pulling_0" or "bow"
                if pull ~= self.pull then self.pull = pull self:set_held_item(pull) end
                if self.cooldown <= 0 then
                    -- quicker the closer you are, and truer the harder the game
                    self.cooldown = 1 + 2 * math.min(1, self:distance_to(px, py, pz) / 15)
                    local d = difficulty and difficulty.get and difficulty.get() or "normal"
                    local dx, dy, dz = px - x, (py + 1.2) - (y + 1.5), pz - z
                    local flat = math.sqrt(dx * dx + dz * dz)
                    dy = dy + flat * flat * 20 / (2 * 28 * 28)          -- aim above, for the arrow's drop
                    local f = 0.7 / math.max(0.1, flat)
                    ranged.shoot("mcl:arrow", "skeleton", { x + dx * f, y + 1.5, z + dz * f }, { dx, dy, dz },
                        { speed = 28, spread = d == "easy" and 5 or d == "hard" and 1.2 or 3, owner_id = self.id,
                          damage = 3 * (mcl.gear.bow_strength and mcl.gear.bow_strength(self) or 1) })
                    mcl.sound("mcl_bows_bow_shoot", { x, y + 1.5, z }, 0.8)
                end
            end
        elseif not riding_spider then idle(self, dt) end
        if self.pull and self.pull ~= "bow" and not (name and (foe or self:can_see_player(name))) then
            self.pull = "bow" self:set_held_item("bow")              -- lost sight of them: the string goes slack
        end
        if riding_spider then self:set_animation("ride") else animate(self) end
    end,
})

-- a lit fuse shows as it does in Minecraft: blinking white, faster nearer the end, and swelling
-- (1.8) whatever can runs from a lit creeper
local TIMID = { "mcl:cow", "mcl:pig", "mcl:sheep", "mcl:chicken", "mcl:mooshroom", "mcl:villager", "mcl:rabbit", "mcl:wolf",
                "mcl:horse", "mcl:ocelot" }
local function scatter(self)
    if not self.fuse or engine.clock() - (self.scared_at or 0) < 0.4 then return end
    self.scared_at = engine.clock()
    local x, y, z = self:get_pos()
    for _, kind in ipairs(TIMID) do
        for _, e in ipairs(entities.in_radius(x, y, z, 6, kind)) do
            local ex, ey, ez = e:get_pos()
            local far = math.max(0.1, math.sqrt((ex - x) ^ 2 + (ez - z) ^ 2))
            e:go_to(ex + (ex - x) / far * 7, ey, ez + (ez - z) / far * 7, 2.6)
        end
    end
end

-- (1.8) a charged creeper's blast leaves the head of one of the monsters it kills
local HEADS = { ["mcl:zombie"] = "zombie_head", ["mcl:skeleton"] = "skeleton_skull", ["mcl:creeper"] = "creeper_head",
                ["mcl:wither_skeleton"] = "wither_skeleton_skull" }
local function behead(x, y, z)
    for _, e in ipairs(entities.in_radius(x, y, z, 3.5)) do
        local head = HEADS[e.name]
        local ex, ey, ez = e:get_pos()
        if head and (ex - x) ^ 2 + (ez - z) ^ 2 > 0.01 then
            e:remove()
            engine.drop_item(head, 1, ex, ey + 0.5, ez)
            return
        end
    end
end

local function fuse_look(self)
    scatter(self)
    local f = self.fuse and math.min(1, self.fuse / 1.5)
    if not f and not self.fusing then return end
    self.fusing = f ~= nil
    local white = f and math.floor(f * f * 10 + f * 4) % 2 == 0
    if self.set_tint then self:set_tint(1, 1, 1, white and 0.75 or 0) end     -- (needs the rebuilt engine)
    if self.set_scale then self:set_scale(1 + (f and 0.25 * f * f * f or 0)) end
end

-- creepers walk up, hiss for a moment and blow up
register_mob("mcl:creeper", {
    hitbox = { 0.6, 1.7 }, health = 20, model = "creeper.geo.json", texture = "mcl_creeper.png",
    animations = "quadruped.animation.json", despawn = true, drops = { { "gunpowder", 0, 2 } },
    on_death = function(self, killer)                         -- (1.14: a disc only when a skeleton's arrow did it)
        if killer == "skeleton" and (not mcl.rule or mcl.rule("doMobLoot")) then
            local x, y, z = self:get_pos()
            engine.drop_item("disc_" .. math.random(8), 1, x, y + 0.5, z)
        end
    end,
    -- (1.7) flint and steel sets one off, and there is no calming it
    on_right_click = function(self, player, item)
        if item ~= "flint_and_steel" then return false end
        self.lit = true
        local x, y, z = self:get_pos()
        mcl.sound("fire_flint_and_steel", { x, y + 1, z }, 0.8)
        if not mcl.player_creative(player) then mcl.tell(player, "weapon_wear") end
        return true
    end,
    on_step = function(self, dt)
        local x, y, z = self:get_pos()
        local name, px, py, pz, foe = mcl.prey(self, 24, dt)
        if self.lit then
            self.fuse = (self.fuse or 0) + dt
            self:stop()
            if self.fuse >= 1.5 then
                if self.charged then behead(x, y, z) end
                self:remove()
                if self.splashed and mcl.effect_cloud then mcl.effect_cloud(x, y + 0.1, z, self.splashed) end
                explosions.explode(x, y + 0.6, z, { power = self.charged and 6 or 3, source = "a creeper", knockback = 1.5,
                    breaks_blocks = engine.get_shared("gamerule.mobGriefing") ~= "false" })
                return
            end
        elseif foe or (name and self:can_see_player(name)) then
            local d = self:distance_to(px, py, pz)
            if d < 2.5 or (self.fuse and d < 5) then
                if not self.fuse then self.fuse = 0; if sound and sound.play then sound.play("default_dig_crumbly", { pos = { x, y, z }, pitch = 2 }) end end
                self.fuse = self.fuse + dt
                self:stop()
                self:look_at(px, pz)
                if self.fuse >= 1.5 then
                    if self.charged then behead(x, y, z) end
                    self:remove()
                    if self.splashed and mcl.effect_cloud then mcl.effect_cloud(x, y + 0.1, z, self.splashed) end
                    explosions.explode(x, y + 0.6, z, { power = self.charged and 6 or 3, source = "a creeper", knockback = 1.5,
                        breaks_blocks = engine.get_shared("gamerule.mobGriefing") ~= "false" })
                    return
                end
            else
                self.fuse = self.fuse and self.fuse > dt and self.fuse - dt or nil
                self:go_to(px, py, pz, 2.3)
            end
        else self.fuse = self.fuse and self.fuse > dt and self.fuse - dt or nil; idle(self, dt) end
        fuse_look(self)
        animate(self)
    end,
})

-- a new jockey: give the spider its rider
local function add_rider(spider)
    if spider.data.jockey ~= "new" then return end
    spider.data.jockey = nil
    local x, y, z = spider:get_pos()
    local rider = entities.spawn("mcl:skeleton", x, y + SEAT, z)
    if rider then seat(rider, spider) end
end

-- spiders hunt in the dark, and after being hit
register_mob("mcl:spider", {
    hitbox = { 1.2, 0.9 }, health = 16, model = "spider.geo.json", animations = "spider.animation.json", texture = "mcl_spider.png",
    despawn = true, drops = { { "string", 0, 2 }, { "spider_eye", 0, 1 } },
    on_punch = function(self) self.angry = 15 end,
    on_spawn = function(self, data)
        if data and data.jockey then self.data.jockey = "new"
        elseif not self.data.rolled and math.random(JOCKEY_CHANCE) == 1 then self.data.jockey = "new" end
        self.data.rolled = true                          -- (once, not again each time the world is loaded)
    end,
    on_step = function(self, dt)
        add_rider(self)
        self.cooldown = math.max(0, (self.cooldown or 0) - dt)
        self.angry = math.max(0, (self.angry or 0) - dt)
        local x, y, z = self:get_pos()
        local dark = engine.get_light_level(math.floor(x), math.floor(y + 0.5), math.floor(z)) < 10
        local name, px, py, pz, foe = mcl.prey(self, 16, dt)
        if foe or (name and (dark or self.angry > 0 or self.grudge) and self:can_see_player(name)) then
            if self:distance_to(px, py, pz) < 1.6 then
                self:stop()
                self:look_at(px, pz)
                if self.cooldown <= 0 then
                    self.cooldown = 1
                    if foe then foe:damage(2) mcl.hurt_by(foe, self)
                    else entities.damage_player(name, 2, "A spider got you", self.id) end
                end
            else
                self:go_to(px, py, pz, 3)
            end
        else idle(self, dt) end
        animate(self)                                            -- (the legs go when it walks)
    end,
})
for _, m in ipairs({ { "skeleton", 0.08 }, { "creeper", 0.08 }, { "spider", 0.08 } }) do
    entities.register_spawn({ name = "mcl:" .. m[1], max_light = 7, when = "any", chance = m[2],
        group = { 1, 1 }, max_nearby = 3 })
end

-- ---- silverfish, and the blocks they hide in ----
local INFESTED = { infested_stone = { "Infested Stone", "mcl_stone.png" },
    infested_cobble = { "Infested Cobblestone", "mcl_cobble.png" },
    infested_stone_bricks = { "Infested Stone Bricks", "mcl_stone_bricks.png" },
    infested_mossy_stone_bricks = { "Infested Mossy Stone Bricks", "mcl_mossy_stone_bricks.png" },
    infested_cracked_stone_bricks = { "Infested Cracked Stone Bricks", "mcl_cracked_stone_bricks.png" } }
for name, info in pairs(INFESTED) do
    engine.register_block(name, 1, 1, 1, info[2], nil, { description = info[1], hardness = 0.75, tool = "pickaxe", drops = "" })
end
local function release(x, y, z) entities.spawn("mcl:silverfish", x + 0.5, y + 0.05, z + 0.5) end
events.on("block_broken", function(e)
    if INFESTED[e.block] and engine.is_authority() and not mcl.player_creative(e.player) then release(e.x, e.y, e.z) end
end)
-- a hurt one calls the others out of the blocks nearby
local function call_others(x, y, z)
    if mcl.rule and not mcl.rule("mobGriefing") then return end        -- (1.9: none break out of their blocks)
    local n = 0
    for dy = -3, 3 do for dx = -5, 5 do for dz = -5, 5 do
        if n < 4 and INFESTED[engine.get_block_name(x + dx, y + dy, z + dz)] then
            n = n + 1
            engine.set_block(x + dx, y + dy, z + dz, "air")
            release(x + dx, y + dy, z + dz)
        end
    end end end
end
register_mob("mcl:silverfish", {
    hitbox = { 0.4, 0.3 }, health = 8, model = "silverfish.geo.json", texture = "mcl_silverfish.png",
    despawn = true, drops = {},
    on_punch = function(self) self.call = self.call or 1 end,
    on_step = function(self, dt)
        self.cooldown = math.max(0, (self.cooldown or 0) - dt)
        local x, y, z = self:get_pos()
        if self.call then
            self.call = self.call - dt
            if self.call <= 0 then self.call = nil; call_others(math.floor(x), math.floor(y), math.floor(z)) end
        end
        if mcl.retaliate(self, dt, 1, 2.5) then return end
        local name, px, py, pz = entities.nearest_player(x, y, z, 16)
        if name and self:can_see_player(name) then
            if self:distance_to(px, py, pz) < 1.2 then
                self:stop()
                self:look_at(px, pz)
                if self.cooldown <= 0 then self.cooldown = 1; entities.damage_player(name, 1, "A silverfish got you", self.id) end
            else
                self:go_to(px, py, pz, 2.5)
            end
        else idle(self, dt) end
    end,
})

-- ---- poison on creatures (splash potions): it wears them down but never kills; a poisoned silverfish calls the
-- others out again and again (1.3) ----
local poisoned = {}
function mcl.poison_mob(mob, seconds)
    if mob.damage then poisoned[mob] = { left = seconds, wait = 1.25 } end
end
events.on("update", function(ev)
    if not engine.is_authority() then return end
    local dt = ev and ev.dt or 0
    for mob, p in pairs(poisoned) do
        p.left, p.wait = p.left - dt, p.wait - dt
        if not mob:is_alive() or p.left <= 0 then poisoned[mob] = nil
        elseif p.wait <= 0 then
            p.wait = 1.25
            if mob:get_health() > 1 then mob:damage(1) end
            if mob.name == "mcl:silverfish" then mob.call = mob.call or 0.6 end
        end
    end
end)

-- ---- cave spiders (Beta 1.8): small, blue and poisonous ----
function mcl.game_cmd.poisoned() effects.apply(nil, "base:poison", { duration = 7 }) end
register_mob("mcl:cave_spider", {
    voice = "spider",
    hitbox = { 0.7, 0.5 }, health = 12, model = "spider.geo.json", animations = "spider.animation.json", texture = "mcl_cave_spider.png",
    scale = 0.7, despawn = true, drops = { { "string", 0, 2 }, { "spider_eye", 0, 1 } },
    on_punch = function(self) self.angry = 15 end,
    on_step = function(self, dt)
        self.cooldown = math.max(0, (self.cooldown or 0) - dt)
        self.angry = math.max(0, (self.angry or 0) - dt)
        local x, y, z = self:get_pos()
        local dark = engine.get_light_level(math.floor(x), math.floor(y + 0.3), math.floor(z)) < 10
        local name, px, py, pz, foe = mcl.prey(self, 16, dt)
        if foe or (name and (dark or self.angry > 0 or self.grudge) and self:can_see_player(name)) then
            if self:distance_to(px, py, pz) < 1.3 then
                self:stop()
                self:look_at(px, pz)
                if self.cooldown <= 0 then
                    self.cooldown = 1
                    if foe then foe:damage(2) mcl.hurt_by(foe, self)
                    else
                        if entities.damage_player(name, 2, "A cave spider got you", self.id) ~= "blocked"
                           and not mcl.player_creative(name) and difficulty.at_least("normal") then mcl.tell(name, "poisoned") end
                    end
                end
            else
                self:go_to(px, py, pz, 3)
            end
        else idle(self, dt) end
        animate(self)                                            -- (the legs go when it walks)
    end,
})

-- ---- endermen (Beta 1.8) ----
-- Calm until you look one in the face or hit it. It stands shaking while you hold its eye and comes when you
-- look away; arrows and the like never touch it; water, rain and daylight send it elsewhere. It moves blocks about.
local CARRY = {                          -- block -> the picture it is carried with
    dirt = "mcl_dirt", grass = "mcl_dirt", sand = "mcl_sand", gravel = "mcl_gravel", tnt = "mcl_tnt_side",
    cactus = "mcl_cactus_side", pumpkin = "mcl_pumpkin_side", melon = "mcl_melon_side",
    dandelion = "mcl_dandelion", poppy = "mcl_poppy", mushroom_brown = "mcl_mushroom_brown",
    mushroom_red = "mcl_mushroom_red",
    -- (1.16: the Nether's growths, not its netherrack)
    crimson_nylium = "mcl_crimson_nylium", warped_nylium = "mcl_warped_nylium", crimson_roots = "mcl_crimson_roots",
    warped_roots = "mcl_warped_roots", crimson_fungus = "mcl_crimson_fungus", warped_fungus = "mcl_warped_fungus",
}
local PLANTS = { dandelion = { grass = true, dirt = true }, poppy = { grass = true, dirt = true },
    mushroom_brown = { grass = true, dirt = true, stone = true }, mushroom_red = { grass = true, dirt = true, stone = true },
    cactus = { sand = true } }
local FLAT = { dandelion = true, poppy = true, mushroom_brown = true, mushroom_red = true, crimson_roots = true,
    warped_roots = true, crimson_fungus = true, warped_fungus = true }
for _, n in ipairs({ "crimson_roots", "warped_roots", "crimson_fungus", "warped_fungus" }) do
    PLANTS[n] = { crimson_nylium = true, warped_nylium = true, netherrack = true, soul_soil = true }
end

-- the block in its arms: a little creature of its own that rides along
register("mcl:held_block", {
    hitbox = { 0.1, 0.1 }, health = 1, model = "held_cube.geo.json", texture = "mcl_dirt.png",
    despawn = true, gravity = false, collides = false, solid = false, knockback = false, drops = {},
    on_punch = function() return true end,
    on_step = function(self, dt)
        if not self:get_attached() then
            self.alone = (self.alone or 0) + dt
            if self.alone > 0.5 then self:remove() end
        end
    end,
})

local function show_held(self)
    local block, held = self.data.carry, self.held
    if block ~= self.kept then self.kept = block; self:set_persistent(block ~= nil) end     -- (1.16: one carrying stays)
    if held and (not held:is_alive() or not block) then held:remove(); self.held, held = nil, nil end
    if block and not held then
        local x, y, z = self:get_pos()
        held = entities.spawn("mcl:held_block", x, y + 1.2, z)
        if held then
            held:set_model(FLAT[block] and "held_plant.geo.json" or "held_cube.geo.json", CARRY[block] .. ".png")
            held.dodge_projectile = function() return true end
            held:attach_to(self, 0.55, 0.7, 0)
            self.held = held
        end
    end
end

-- somewhere else to stand, within `range` of (cx, cy, cz)
local function blink(self, cx, cy, cz, range)
    local x, y, z = self:get_pos()
    for _ = 1, 24 do
        local tx, tz = math.floor(cx) + math.random(-range, range), math.floor(cz) + math.random(-range, range)
        for ty = math.floor(cy) + 8, math.floor(cy) - 8, -1 do
            if engine.is_opaque(tx, ty - 1, tz) and engine.get_block_name(tx, ty, tz) == "air"
               and engine.get_block_name(tx, ty + 1, tz) == "air" and engine.get_block_name(tx, ty + 2, tz) == "air" then
                self:stop()
                self:set_pos(tx + 0.5, ty, tz + 0.5)
                mcl.sound("mobs_mc_enderman_teleport_src", { x, y + 1, z }, 0.8)
                mcl.sound("mobs_mc_enderman_teleport_dst", { tx + 0.5, ty + 1, tz + 0.5 }, 0.8)
                return true
            end
        end
    end
    return false
end
local function flee(self)
    local x, y, z = self:get_pos()
    return blink(self, x, y, z, 24)
end

-- who is looking at its head (a pumpkin worn over the eyes hides it)
local pumpkin, told = {}, false
function mcl.world_cmd.pumpkin(who, on) pumpkin[who] = on == true end
local function wears_pumpkin()
    local head = mcl.armor.slot(1).get()
    return head ~= nil and head.name == "carved_pumpkin"
end
events.on("update", function()
    if engine.is_authority() or not engine.is_in_game() then told = false return end
    local on = wears_pumpkin()
    if on ~= told then told = on; mcl.ask_world("pumpkin", on) end
end)

local function looking_at(self, p)
    local yaw, pitch
    if mcl.mine(p.name) then
        if wears_pumpkin() then return false end
        yaw, pitch = engine.get_player_look()
    else
        if pumpkin[p.name] then return false end
        local input = engine.player_input(p.name)
        if not input then return false end
        yaw, pitch = input.yaw, input.pitch
    end
    local x, y, z = self:get_pos()
    local dx, dy, dz = x - p.x, (y + 2.55) - (p.y + 1.62), z - p.z
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    if d > 48 or d < 0.5 then return false end
    local ry, rp = math.rad(yaw), math.rad(pitch or 0)
    local dot = (math.cos(rp) * math.cos(ry) * dx + math.sin(rp) * dy + math.cos(rp) * math.sin(ry) * dz) / d
    return dot > 1 - 0.03 / d and self:can_see_player(p.name)
end

local function calm(self) self.target, self.watched = nil, nil end

-- (1.3) an angry one stalks: while your eyes are elsewhere it steps out of sight and comes up behind you
local function stalk(self, p)
    local yaw
    if mcl.mine(p.name) then yaw = engine.get_player_look()
    else local input = engine.player_input(p.name); yaw = input and input.yaw end
    if not yaw then return false end
    local r = math.rad(yaw + math.random(-35, 35))
    local d = 2.5 + math.random() * 2
    return blink(self, p.x - math.cos(r) * d, p.y, p.z - math.sin(r) * d, 1)
end

local function move_blocks(self)
    if engine.get_shared("gamerule.mobGriefing") == "false" then return end
    local x, y, z = self:get_pos()
    local bx, by, bz = math.floor(x) + math.random(-2, 2), math.floor(y) + math.random(0, 2), math.floor(z) + math.random(-2, 2)
    local here = engine.get_block_name(bx, by, bz)
    local carry = self.data.carry
    local function reachable()                       -- (1.9) nothing solid between its eyes and the block
        local ex, ey, ez = x, y + 2.5, z
        for i = 1, 9 do
            local t = i / 10
            local cx, cy, cz = math.floor(ex + (bx + 0.5 - ex) * t), math.floor(ey + (by + 0.5 - ey) * t), math.floor(ez + (bz + 0.5 - ez) * t)
            if not (cx == bx and cy == by and cz == bz) and engine.is_opaque(cx, cy, cz) then return false end
        end
        return true
    end
    if not carry then
        local plant_on_top = PLANTS[engine.get_block_name(bx, by + 1, bz)]
        if CARRY[here] and not plant_on_top and reachable() then
            engine.set_block(bx, by, bz, "air")
            self.data.carry = here
        end
    elseif here == "air" and math.random(4) == 1 then
        local under = engine.get_block_name(bx, by - 1, bz)
        if (PLANTS[carry] and PLANTS[carry][under]) or (not PLANTS[carry] and engine.is_opaque(bx, by - 1, bz)) then
            engine.set_block(bx, by, bz, carry)
            self.data.carry = nil
        end
    end
end

register_mob("mcl:enderman", {
    hitbox = { 0.6, 2.9 }, health = 40, model = "enderman.geo.json", texture = "mcl_enderman.png",
    animations = "enderman.animation.json", despawn = true, drops = { { "ender_pearl", 0, 1 } },
    on_death = function(self)
        if self.data.carry then
            local x, y, z = self:get_pos()
            engine.drop_item(self.data.carry, 1, x, y + 1, z)        -- (1.9)
            self.data.carry = nil
        end
    end,
    on_spawn = function(self, data) if data and CARRY[data.carry or ""] then self.data.carry = data.carry end end,
    on_punch = function(self, player)
        if player and player ~= "" and not mcl.player_creative(player) then self.target, self.watched = player, nil end
        self.blink_in = 0.4                                  -- take the hit, then gone
    end,
    on_death = function(self)
        if self.held and self.held:is_alive() then self.held:remove() end
        if self.data.carry then
            local x, y, z = self:get_pos()
            engine.drop_item(self.data.carry, 1, x, y + 1, z)
        end
    end,
    on_step = function(self, dt)
        if not self.dodge_projectile then
            self.dodge_projectile = function(mob) flee(mob) return true end
        end
        self.cooldown = math.max(0, (self.cooldown or 0) - dt)
        self.hop = math.max(0, (self.hop or 0) - dt)
        local x, y, z = self:get_pos()
        local bx, by, bz = math.floor(x), math.floor(y + 1), math.floor(z)
        if self.blink_in then
            self.blink_in = self.blink_in - dt
            if self.blink_in <= 0 then self.blink_in = nil; flee(self) return end
        end
        -- water and rain burn it
        local at = engine.get_block_name(bx, math.floor(y + 0.1), bz)
        if at == "water" or at == "flowing_water" or (mcl.raining_at and mcl.raining_at(x, y + 3, z)) then
            self.wet = (self.wet or 0) - dt
            if self.wet <= 0 then self.wet = 0.5; self:damage(1); calm(self); flee(self) end
            if not self:is_alive() then return end
        end
        local t = sky.get_time()
        if t > 0.55 and t < 0.9 and not (mcl.in_end and mcl.in_end()) and engine.get_light_level(bx, math.floor(y + 3), bz) >= 12 then
            self.sun = (self.sun or 3 + math.random() * 5) - dt
            if self.sun <= 0 then self.sun = nil; calm(self); flee(self) return end
        end

        -- eyes
        local looked = nil
        for _, p in ipairs(entities.get_players()) do
            if not mcl.player_creative(p.name) and looking_at(self, p) then looked = p break end
        end
        if looked and not self.target then
            self.target, self.watched = looked.name, true
            local list = mcl.mob_sound_names("enderman", "hurt")
            if #list > 0 then mcl.sound(list[math.random(#list)], { x, y + 2, z }, 1, 0.6) end
        end

        local prey
        if self.target then
            for _, p in ipairs(entities.get_players()) do
                if p.name == self.target then prey = p break end
            end
            if not prey or mcl.player_creative(prey.name) or self:distance_to(prey.x, prey.y, prey.z) > 48 then
                calm(self); prey = nil
            end
        end

        if prey then
            local d = self:distance_to(prey.x, prey.y, prey.z)
            local held_by_eye = looked and looked.name == prey.name
            if held_by_eye and d > 3 and (self.watched or d > 10) then
                self:stop()                                   -- shaking, waiting for you to look away
                self:look_at(prey.x, prey.z)
                self.watched = true
            else
                self.watched = nil
                if d > 4 and not held_by_eye and self.hop <= 0 then
                    self.hop = 2 + math.random() * 2
                    if not stalk(self, prey) then blink(self, prey.x, prey.y, prey.z, 5) end
                elseif d < 1.7 then
                    self:stop()
                    self:look_at(prey.x, prey.z)
                    if self.cooldown <= 0 then
                        self.cooldown = 1
                        entities.damage_player(prey.name, 7, "An enderman got you", self.id)
                    end
                else
                    self:go_to(prey.x, prey.y, prey.z, 4.2)
                end
            end
        else
            idle(self, dt)
            self.fiddle = (self.fiddle or 2) - dt
            if self.fiddle <= 0 then self.fiddle = 1 + math.random() * 3; move_blocks(self) end
        end
        show_held(self)
        local walking = self:path_state() == "following"
        if self.target then self:set_animation(walking and "angry_walk" or "angry", 1.6)
        elseif self.data.carry then self:set_animation(walking and "carry_walk" or "carry")
        else self:set_animation(walking and "walk" or "idle") end
    end,
})
entities.register_spawn({ name = "mcl:enderman", max_light = 7, when = "any", chance = 0.02,
    group = { 1, 1 }, max_nearby = 2 })

-- ---- ender pearls ----
-- Thrown, they take you where they land, at a small cost. (Minecraft added the throw in 1.0.)
mcl.item("ender_pearl", "Ender Pearl")
mcl.stack_size.ender_pearl = 16

local function roomy(x, y, z)
    local function open(by) return not engine.is_opaque(math.floor(x), by, math.floor(z)) end
    return open(math.floor(y)) and open(math.floor(y + 1))
end
local function arrive(shot, pos)
    local d = shot.data
    local who = d.owner
    if type(who) ~= "string" or who == "" then return end
    local x, y, z = d.px, d.py and d.py - 0.1, d.pz           -- where it last flew free: short of the wall
    if not x then x, y, z = pos.x, pos.y, pos.z end
    for up = 0, 4 do
        if roomy(x, y + up, z) then
            local ty = y + up
            if engine.is_opaque(math.floor(x), math.floor(ty) - 1, math.floor(z)) then ty = math.floor(ty) end
            if mcl.unseat then mcl.unseat(who) end                         -- (1.10: off whatever they ride)
            engine.teleport_player(who, x, ty, z)
            mcl.sound("mobs_mc_enderman_teleport_dst", { x, ty + 1, z }, 0.8)
            if mcl.on_pearl_landed then mcl.on_pearl_landed(x, ty, z) end           -- (1.8: endermites)
            if not mcl.player_creative(who) then entities.damage_player(who, 5, "You landed badly") end
            return
        end
    end
end
ranged.register_projectile("mcl:ender_pearl", {
    entity = { model = "mcl_ball.geo.json", texture = "mcl_ball_pearl.png", hitbox = { 0.25, 0.25 } },
    size = 0.12, gravity = 18, drag = 0.01, damage = 0, speed = 20, lifetime = 10,
    on_hit_entity = function(shot, _, info) arrive(shot, info.pos) end,
    on_hit_block = function(shot, block, info)
        if mcl.pearl_gateway and block and mcl.pearl_gateway(shot.data.owner, block) then return end      -- (1.9)
        arrive(shot, info.pos)
    end,
})
ranged.register_throwable("ender_pearl", { projectile = "mcl:ender_pearl", speed = 20, cooldown = 1, spread = 0,
    consume = true, on_shoot = function(_, shot) mcl.sound("mcl_throwing_throw", shot.pos, 0.6) end })

mcl.summonable = {}          -- kind -> how far up it appears
function mcl.world_cmd.summon(who, kind, young)
    local up = mcl.summonable[kind]
    if not up or not (mcl.mine(who) or mcl.player_creative(who)) then return end   -- (guests: creative only)
    local x, y, z = mcl.player_pos(who)
    if not x then return end
    if kind == "jockey" then entities.spawn("mcl:spider", x + 2, y + up, z, { jockey = true })
    else
        mcl.placing = true
        entities.spawn("mcl:" .. kind, x + 2, y + up, z, young == true and { baby = true } or nil)
        mcl.placing = nil
    end
end

local SUMMON = { mooshroom = true, chicken = true, slime = true, cow = true, pig = true, sheep = true, zombie = true, skeleton = true, creeper = true, spider = true, squid = true, wolf = true, jockey = true, silverfish = true, cave_spider = true, enderman = true }
for kind in pairs(SUMMON) do mcl.summonable[kind] = 1 end
chat.register_command("summon", "/summon mooshroom|villager|snow_golem|magma_cube|cow|pig|sheep|chicken|squid|wolf|slime|zombie|skeleton|creeper|spider|cave_spider|enderman|silverfish|jockey|horse|donkey|mule|skeleton_horse|zombie_horse", "Makes a creature next to you")
local previous_chat = on_chat_command
function on_chat_command(text, ...)
    local kind, young = text:match("^/?summon%s+([%a_]+)%s*(%a*)")
    if SUMMON[kind] or (kind and mcl.summonable[kind]) then
        mcl.ask_world("summon", kind, young == "baby")
        return true
    end
    if previous_chat then return previous_chat(text, ...) end
    return false
end

-- ---- (1.4) slimes rise in swamps at night ----
local swamp_timer = 0
local before_swamp = on_update
function on_update(dt, ...)
    if mcl.playing() and mcl.authority() and biome_at and get_surface_height then
        swamp_timer = swamp_timer + dt
        if swamp_timer >= 3 then
            swamp_timer = 0
            local t = sky.get_time()
            local night = not (t >= 0.5 and t < 0.98)
            local calm = difficulty and difficulty.peaceful and difficulty.peaceful()
            if night and not calm and engine.get_shared("gamerule.doMobSpawning") ~= "false" then
                for _, p in ipairs(entities.get_players()) do
                    local a, d = math.random() * 2 * math.pi, 24 + math.random() * 30
                    local x, z = math.floor(p.x + math.cos(a) * d), math.floor(p.z + math.sin(a) * d)
                    -- (1.5) by the moon: most under a full one, none at the new moon
                    local phase = sky.get_moon_phase and sky.get_moon_phase() or (sky.get_day and math.floor(sky.get_day()) % 8) or 0
                    local bright = 1 - math.min(phase % 8, 8 - phase % 8) / 4
                    if biome_at(x, z):find("^swamp") and math.random() < 0.5 * bright then
                        local y = get_surface_height(x, z) + 1
                        if y >= 50 and y <= 70 and engine.get_block_name(x, y - 1, z) ~= "air" and engine.get_block_name(x, y, z) == "air"
                           and engine.get_block_name(x, y + 1, z) == "air" and engine.get_light_level(x, y, z) <= 7
                           and #entities.in_radius(x, y, z, 48, "mcl:slime") < 6 then
                            entities.spawn("mcl:slime", x + 0.5, y + 0.05, z + 0.5)
                        end
                    end
                end
            end
        end
    end
    if before_swamp then return before_swamp(dt, ...) end
end

-- (1.13) an infested block gives way at once
if engine.override_block then
    for n in pairs(INFESTED) do engine.override_block(n, { hardness = 0.1 }) end
end

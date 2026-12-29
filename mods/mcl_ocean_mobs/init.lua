-- 1.13's creatures: cod, salmon, pufferfish and tropical fish (and buckets to carry them in), dolphins, turtles
-- and their eggs, the drowned, and the phantoms that come for those who don't sleep.

local floor, ceil, max, min, abs, sqrt, sin, cos, atan, deg, random = math.floor, math.ceil, math.max, math.min,
    math.abs, math.sqrt, math.sin, math.cos, math.atan, math.deg, math.random

local function block(x, y, z) return engine.get_block_name(floor(x), floor(y), floor(z)) end
local function water(x, y, z)
    local n = block(x, y, z)
    return n == "water" or n == "flowing_water" or engine.is_waterlogged(floor(x), floor(y), floor(z))
end
local function free(x, y, z)
    local d = engine.get_block_def(block(x, y, z))
    return not (d and d.solid)
end
local function gamerule_mobs() return engine.get_shared("gamerule.doMobSpawning") ~= "false" end
local function peaceful() return difficulty and difficulty.peaceful and difficulty.peaceful() end

local function bend(self, bone, x, y, z)
    x, y, z = floor(x / 4 + 0.5) * 4, floor(y / 4 + 0.5) * 4, floor(z / 4 + 0.5) * 4
    self.bent = self.bent or {}
    local key = x * 1000000 + y * 1000 + z
    if self.bent[bone] ~= key then self.bent[bone] = key; self:set_bone_rotation(bone, x, y, z) end
end

local function face(self, dx, dy, dz)
    local flat = sqrt(dx * dx + dz * dz)
    if flat > 0.01 then self:set_yaw(deg(atan(dz, dx))) end
    if self.set_rotation then self:set_rotation(max(-50, min(50, -deg(atan(dy, max(flat, 0.01))))), 0) end
end

-- Swim along (dx, dy, dz) at a speed, turning back rather than leaving the water.
local function swim(self, speed, keep_under)
    local x, y, z = self:get_pos()
    local dx, dy, dz = self.dx or 1, self.dy or 0, self.dz or 0
    if not water(x + dx * 0.7, y + 0.2, z + dz * 0.7) or not free(x + dx * 0.7, y + 0.2, z + dz * 0.7) then
        dx, dz = -dx + (random() - 0.5), -dz + (random() - 0.5)
    end
    if dy > 0 and not water(x, y + (keep_under or 0.9), z) then dy = -0.25 end
    if dy < 0 and not water(x, y - 0.3, z) then dy = 0.25 end
    self.dx, self.dy, self.dz = dx, dy, dz
    self:set_velocity(dx * speed, dy * speed, dz * speed)
    face(self, dx, dy, dz)
end

local function new_heading(self, up)
    local a = random() * 6.283
    self.dx, self.dy, self.dz = cos(a), (random() - 0.5) * (up or 0.5), sin(a)
end

local function head_for(self, tx, ty, tz)
    local x, y, z = self:get_pos()
    local dx, dy, dz = tx - x, ty - y, tz - z
    local l = max(0.01, sqrt(dx * dx + dy * dy + dz * dz))
    self.dx, self.dy, self.dz = dx / l, dy / l, dz / l
    return l
end

-- out of the water: flop about, and in time suffocate
local function flop(self, dt, after)
    local vx, vy, vz = self:get_velocity()
    self.dry = (self.dry or 0) + dt
    if abs(vy) < 0.05 and random() < dt * 4 then
        self:set_velocity((random() - 0.5) * 2, 3 + random(), (random() - 0.5) * 2)
    else
        self:set_velocity(vx * 0.98, max(-14, vy - 22 * dt), vz * 0.98)
    end
    if self.set_rotation then self:set_rotation(0, 90) end
    if self.dry > after then self.dry = after - 1; self:damage(2) end
end

-- ---------------------------------------------------------------------------
-- The fish
-- ---------------------------------------------------------------------------
local FISH = {
    cod = { drop = "fish", cooked = "cooked_fish", title = "Cod", box = { 0.5, 0.3 }, model = "cod" },
    salmon = { drop = "salmon", cooked = "cooked_salmon", title = "Salmon", box = { 0.7, 0.4 }, model = "salmon" },
    pufferfish = { drop = "pufferfish", title = "Pufferfish", box = { 0.6, 0.55 }, model = "pufferfish_small" },
    tropical_fish = { drop = "clownfish", title = "Tropical Fish", box = { 0.5, 0.4 }, model = "tropical_a" },
}
engine.override_block("fish", { description = "Raw Cod" })
engine.override_block("cooked_fish", { description = "Cooked Cod" })
engine.override_block("clownfish", { description = "Tropical Fish" })

local function dress_tropical(self)
    local v = self.data.variant
    self:set_model("mcl_tropical_" .. (v <= 6 and "a" or "b") .. ".geo.json", "mcl_tropical_fish_" .. v .. ".png")
end

local function puff(self, on)
    if self.puffed == on then return end
    self.puffed = on
    if on then self:set_model("mcl_pufferfish.geo.json", "mcl_pufferfish_mob.png")
    else self:set_model("mcl_pufferfish_small.geo.json", "mcl_pufferfish_mob.png") end
end

for kind, f in pairs(FISH) do
    local name = "mcl:" .. kind
    mcl.item(kind .. "_bucket", "Bucket of " .. f.title, "mcl_" .. kind .. "_bucket.png")
    mcl.stack_size[kind .. "_bucket"] = 1

    entities.register(name, {
        hitbox = f.box, health = 3, model = "mcl_" .. f.model .. ".geo.json",
        texture = kind == "tropical_fish" and "mcl_tropical_fish_1.png" or "mcl_" .. kind .. "_mob.png",
        gravity = false, despawn = true, despawn_distance = 64,      -- (1.16: fish go sooner)
        drops = kind == "pufferfish" and { { "pufferfish", 1, 1 } } or { { f.drop, 1, 1 }, { "bone_meal", 0, 0 } },
        on_save = function(self) return self.data end,
        on_spawn = function(self, data)
            if type(data) == "table" then for k, v in pairs(data) do self.data[k] = v end end
            if self.data.bucketed then self:set_persistent(true) end
            if kind == "tropical_fish" then
                self.data.variant = self.data.variant or random(1, 12)
                dress_tropical(self)
            end
        end,
        on_punch = function(self) self.scared = 3; new_heading(self) end,
        on_death = function(self)
            if random() < 0.05 then
                local x, y, z = self:get_pos()
                engine.drop_item("bone_meal", 1, x, y + 0.2, z)
            end
        end,
        on_right_click = function(self, player, item)
            if item ~= "water_bucket" then return false end
            mcl.tell(player, "bucketed", kind, self.data.variant or 0)
            self:remove()
            return true
        end,
        on_step = function(self, dt)
            local x, y, z = self:get_pos()
            self.beat = (self.beat or random() * 6) + dt * (self.scared and 18 or 9)
            if not water(x, y + 0.1, z) then
                flop(self, dt, 15)
                bend(self, "tail", 0, sin(self.beat * 1.6) * 30, 0)
                return
            end
            self.dry = 0
            if self.scared then self.scared = self.scared - dt; if self.scared <= 0 then self.scared = nil end end
            self.think = (self.think or 0) - dt
            if self.think <= 0 then
                self.think = 0.6 + random()
                if random() < 0.5 or not self.dx then new_heading(self) end
                local near
                for _, p in ipairs(entities.get_players()) do
                    local d = (p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2
                    if d < 9 and not mcl.player_creative(p.name) then near = p end
                end
                if kind == "pufferfish" then
                    if near then self.puff_left = 3 end
                elseif near then
                    head_for(self, 2 * x - near.x, y, 2 * z - near.z)
                    self.scared = max(self.scared or 0, 1)
                else                                    -- they keep to their own kind
                    local mate = entities.in_radius(x, y, z, 6, name)[2]
                    if mate and mate.id ~= self.id and random() < 0.4 then
                        local mx, my, mz = mate:get_pos()
                        if (mx - x) ^ 2 + (mz - z) ^ 2 > 2 then head_for(self, mx, my, mz) end
                    end
                end
            end
            if kind == "pufferfish" then
                self.puff_left = (self.puff_left or 0) - dt
                puff(self, self.puff_left > 0)
                self.sting = (self.sting or 0) - dt
                if self.puffed and self.sting <= 0 then
                    for _, p in ipairs(entities.get_players()) do
                        if not mcl.player_creative(p.name) and (p.x - x) ^ 2 + (p.z - z) ^ 2 < 1 and abs(p.y + 0.6 - y) < 1.4 then
                            self.sting = 1
                            entities.damage_player(p.name, 3, "was stung by a Pufferfish", self.id)
                            mcl.tell(p.name, "stung")
                        end
                    end
                end
            end
            swim(self, self.scared and 3.2 or 1.1)
            bend(self, "tail", 0, sin(self.beat) * 24, 0)
        end,
    })
    mcl.passenger_kinds[name] = true

    engine.register_item_use(kind .. "_bucket", function(pointed)
        local a = pointed.above
        if not a or pointed.repeat_click then return false end
        local variant = tonumber((tools.read_data(hotbar.get_slot_meta(hotbar.get_active_slot()) or "").fish)) or 0
        mcl.ask_world("release_fish", kind, a.x, a.y, a.z, variant)
        if not engine.is_creative() then hotbar.set_slot(hotbar.get_active_slot(), "bucket", 1) end
        mcl.sound("mcl_sounds_dug_water", { a.x + 0.5, a.y + 0.5, a.z + 0.5 }, 0.8)
        engine.swing_hand()
        return true
    end)
end

function mcl.world_cmd.release_fish(who, kind, x, y, z, variant)
    x, y, z = tonumber(x), tonumber(y), tonumber(z)
    local px, py, pz = mcl.player_pos(who)
    if not (FISH[kind] and x and y and z and px) or (px - x) ^ 2 + (py - y) ^ 2 + (pz - z) ^ 2 > 100 then return end
    local n = engine.get_block_name(x, y, z)
    if n == "air" or n == "flowing_water" then engine.set_block(x, y, z, "water") end
    variant = tonumber(variant) or 0
    entities.spawn("mcl:" .. kind, x + 0.5, y + 0.2, z + 0.5, { bucketed = true, variant = variant > 0 and variant or nil })
end

function mcl.game_cmd.bucketed(kind, variant)
    local slot = hotbar.get_active_slot()
    if not FISH[kind] or hotbar.get_slot(slot) ~= "water_bucket" then return end
    local meta = (tonumber(variant) or 0) > 0 and tools.with_data("", "fish", floor(tonumber(variant))) or ""
    if not engine.is_creative() then hotbar.set_slot(slot, kind .. "_bucket", 1, meta) else mcl.give(kind .. "_bucket", 1, meta) end
    mcl.sound("mcl_sounds_dug_water", nil, 0.8, 1.2)
    mcl.ask_world("caught_by_bucket")
end
function mcl.world_cmd.caught_by_bucket(who) mcl.grant(who, "husbandry/tactical_fishing") end
function mcl.game_cmd.stung() effects.apply(nil, "base:poison", { duration = 7 }) end

-- ---------------------------------------------------------------------------
-- Dolphins: quick, playful, and a swimmer beside one is quicker too
-- ---------------------------------------------------------------------------
effects.register("mcl:dolphins_grace", { title = "Dolphin's Grace", color = { 0.53, 0.64, 0.75 },
    icon = "mcl_effect_dolphins_grace.png", modifiers = { swim = 1.2 } })
function mcl.game_cmd.graced()
    local state = engine.get_player_state and engine.get_player_state()
    if state and state.swimming then effects.apply(nil, "mcl:dolphins_grace", { duration = 5 }) end
end

entities.register("mcl:dolphin", {
    hitbox = { 0.9, 0.6 }, health = 10, model = "mcl_dolphin.geo.json", texture = "mcl_dolphin_mob.png",
    gravity = false, despawn = true, drops = { { "fish", 0, 1 } },
    on_punch = function(self, who)
        if type(who) == "string" and who ~= "" and not mcl.player_creative(who) then
            for _, e in ipairs(entities.in_radius(select(1, self:get_pos()), select(2, self:get_pos()), select(3, self:get_pos()), 12, "mcl:dolphin")) do
                e.angry = { who = who, left = 12 }
            end
        end
    end,
    on_right_click = function(self, player, item)
        if item ~= "fish" and item ~= "salmon" then return false end
        if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end
        local x, y, z = self:get_pos()
        local at = mcl.find_treasure and mcl.find_treasure(x, z)       -- it leads you to a wreck or a ruin
        if at then self.lead = { at[1], at[2], left = 40 } end
        mcl.sound("mcl_hunger_bite", { x, y, z }, 0.8)
        return true
    end,
    on_step = function(self, dt)
        local x, y, z = self:get_pos()
        self.beat = (self.beat or 0) + dt * 8
        if not water(x, y + 0.2, z) then
            if self.leaping and self.leaping > 0 then                  -- a jump clear of the water
                self.leaping = self.leaping - dt
                local vx, vy, vz = self:get_velocity()
                self:set_velocity(vx, vy - 16 * dt, vz)
                face(self, vx, vy, vz)
                return
            end
            flop(self, dt, 60)
            return
        end
        self.dry, self.leaping = 0, nil
        local speed, target = 2.6, nil
        for _, p in ipairs(entities.get_players()) do
            local d = (p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2
            if d < 144 and water(p.x, p.y + 0.3, p.z) then
                target = p
                if d < 81 then self.gift = (self.gift or 0) - dt; if self.gift <= 0 then self.gift = 1.5; mcl.tell(p.name, "graced") end end
            end
        end
        self.think = (self.think or 0) - dt
        if self.angry then
            local a = self.angry
            a.left = a.left - dt
            local px, py, pz = mcl.player_pos(a.who)
            if not px or a.left <= 0 then self.angry = nil
            else
                speed = 4.5
                if head_for(self, px, py + 0.5, pz) < 1.3 then
                    self.bite = (self.bite or 0) - dt
                    if self.bite <= 0 then self.bite = 1; entities.damage_player(a.who, 3, "was slain by a Dolphin", self.id) end
                end
            end
        elseif self.lead then
            self.lead.left = self.lead.left - dt
            speed = 4
            if head_for(self, self.lead[1], y, self.lead[2]) < 4 or self.lead.left <= 0 then self.lead = nil end
        elseif self.think <= 0 then
            self.think = 1 + random() * 2
            if target and random() < 0.6 then
                head_for(self, target.x + (random() - 0.5) * 5, target.y + random(), target.z + (random() - 0.5) * 5)
            else new_heading(self, 0.6) end
            if random() < 0.12 and not water(x, y + 2, z) then       -- leap
                self.leaping = 1.6
                self:set_velocity((self.dx or 1) * 5, 7.5, (self.dz or 0) * 5)
                self:set_pos(x, y + 0.9, z)
                return
            end
        end
        swim(self, speed)
        bend(self, "tail", sin(self.beat) * 14, 0, 0)
    end,
})

-- ---------------------------------------------------------------------------
-- Turtles and their eggs
-- ---------------------------------------------------------------------------
mcl.item("turtle_egg", "Turtle Egg", "mcl_turtle_egg_item.png")
local EGG_NODES, EGGS = {}, {}
for n = 1, 4 do
    for stage = 0, 2 do
        local name = "turtle_egg_" .. n .. "_" .. stage
        engine.register_block(name, 1, 1, 1, "mcl_turtle_egg_" .. stage .. ".png", nil, {
            description = "Turtle Egg", model = "models/mcl_turtle_egg_" .. n .. "_" .. stage .. ".json", transparent = true,
            cutout = true, hardness = 0.5, drops = "", pick = "turtle_egg", in_creative = false,
            selection_box = { 0.1, 0, 0.1, 0.9, 0.45, 0.9 } })
        EGGS[name] = { n = n, stage = stage }
        EGG_NODES[#EGG_NODES + 1] = name
    end
end
local SAND = { sand = true, red_sand = true }
engine.register_item_use("turtle_egg", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or pointed.repeat_click then return false end
    local there = EGGS[engine.get_block_name(u.x, u.y, u.z)]
    if there and there.n < 4 then engine.set_block(u.x, u.y, u.z, "turtle_egg_" .. (there.n + 1) .. "_" .. there.stage)
    elseif a and engine.get_block_name(a.x, a.y, a.z) == "air" and free(u.x, u.y, u.z) == false then
        engine.set_block(a.x, a.y, a.z, "turtle_egg_1_0")
    else return false end
    if not engine.is_creative() then
        local slot = hotbar.get_active_slot()
        local item, count = hotbar.get_slot(slot)
        if count > 1 then hotbar.set_slot(slot, item, count - 1) else hotbar.set_slot(slot, "air", 0) end
    end
    mcl.sound("mcl_sounds_place_grass", nil, 0.8, 0.8)
    engine.swing_hand()
    return true
end)

local function smash(x, y, z, egg)
    if egg.n > 1 then engine.set_block(x, y, z, "turtle_egg_" .. (egg.n - 1) .. "_" .. egg.stage)
    else engine.set_block(x, y, z, "air") end
    mcl.sound("mcl_sounds_dug_grass", { x + 0.5, y, z + 0.5 }, 1, 1.5)
end

engine.register_abm({ label = "turtle eggs", nodenames = EGG_NODES, interval = 2, chance = 1,
    action = function(x, y, z)
        local egg = EGGS[engine.get_block_name(x, y, z)]
        if not egg then return end
        for _, p in ipairs(entities.get_players()) do           -- treading on them breaks them
            if abs(p.x - x - 0.5) < 0.7 and abs(p.z - z - 0.5) < 0.7 and abs(p.y - y) < 0.6 and random() < 0.35 then
                smash(x, y, z, egg) return
            end
        end
        local hunters = entities.in_radius(x + 0.5, y, z + 0.5, 10, "mcl:zombie")           -- zombies hunt them out
        if #hunters == 0 then hunters = entities.in_radius(x + 0.5, y, z + 0.5, 10, "mcl:zombie_pigman") end
        for _, z_ in ipairs(hunters) do
            local zx, zy, zz = z_:get_pos()
            if (zx - x - 0.5) ^ 2 + (zz - z - 0.5) ^ 2 < 1 then smash(x, y, z, egg) return end
            z_:go_to(x + 0.5, y, z + 0.5, 2.3)
            break
        end
        if not SAND[engine.get_block_name(x, y - 1, z)] then return end
        local t = sky.get_time()
        local night = not (t >= 0.5 and t < 0.98)
        if random() > (night and 0.04 or 0.002) then return end
        if egg.stage < 2 then
            engine.set_block(x, y, z, "turtle_egg_" .. egg.n .. "_" .. (egg.stage + 1))
            mcl.sound("mcl_sounds_dug_grass", { x + 0.5, y, z + 0.5 }, 0.7, 1.8)
        else
            engine.set_block(x, y, z, "air")
            for _ = 1, egg.n do
                entities.spawn("mcl:turtle", x + 0.3 + random() * 0.4, y + 0.05, z + 0.3 + random() * 0.4,
                    { baby = true, home = { x, y, z } })
            end
        end
    end })

local function grown(self)
    if self.data.baby then self:set_scale(0.3, true) else self:set_scale(1, true) end
end

entities.register("mcl:turtle", {
    hitbox = { 1.1, 0.4 }, health = 30, model = "mcl_turtle.geo.json", texture = "mcl_turtle_mob.png",
    gravity = false, despawn = false, drops = { { "seagrass", 0, 2 } },
    on_save = function(self) return self.data end,
    on_spawn = function(self, data)
        if type(data) == "table" then for k, v in pairs(data) do self.data[k] = v end end
        local x, y, z = self:get_pos()
        self.data.home = self.data.home or { floor(x), floor(y), floor(z) }
        if self.data.baby then self.data.age = self.data.age or 0 end
        grown(self)
    end,
    on_punch = function(self) self.scared = 4; new_heading(self) end,
    on_right_click = function(self, player, item)
        if item ~= "seagrass" then return false end
        if self.data.baby then self.data.age = (self.data.age or 0) + 120
        elseif self.data.eggs or (self.love or 0) > 0 or (self.data.rest or 0) > 0 then return true
        else self.love = 30 end
        if not mcl.player_creative(player) then mcl.tell(player, "use_held", "seagrass") end
        local x, y, z = self:get_pos()
        particles.spawn({ pos = { x, y + 0.7, z }, texture = "mcl_hurt_heart.png", amount = 4, spread = { 0.5, 0.2, 0.5 },
            velocity = { 0, 0.6, 0 }, life = 0.8, size = 0.14 })
        return true
    end,
    on_step = function(self, dt)
        local x, y, z = self:get_pos()
        local d = self.data
        if d.baby then
            d.age = (d.age or 0) + dt
            if d.age >= 1200 then
                d.baby = nil
                grown(self)
                engine.drop_item("scute", 1, x, y + 0.5, z)        -- it sheds as it grows up
            end
        end
        if d.rest then d.rest = d.rest - dt; if d.rest <= 0 then d.rest = nil end end
        self.beat = (self.beat or 0) + dt * 5
        self.think = (self.think or 0) - dt
        if self.scared then self.scared = self.scared - dt; if self.scared <= 0 then self.scared = nil end end
        if (self.love or 0) > 0 then
            self.love = self.love - dt
            for _, e in ipairs(entities.in_radius(x, y, z, 8, "mcl:turtle")) do
                if e.id ~= self.id and (e.love or 0) > 0 and not e.data.baby then
                    local ex, ey, ez = e:get_pos()
                    if (ex - x) ^ 2 + (ez - z) ^ 2 < 2.5 then
                        d.eggs, e.data.rest, self.love, e.love = true, 300, 0, 0
                        if mcl.grant then for _, p in ipairs(entities.get_players()) do
                            if (p.x - x) ^ 2 + (p.z - z) ^ 2 < 100 then mcl.grant(p.name, "husbandry/breed_an_animal") end
                        end end
                    else head_for(self, ex, y, ez); self.think = 0.5 end
                    break
                end
            end
        end
        local home = d.home
        if d.eggs then                                        -- back to the beach it came from
            if head_for(self, home[1] + 0.5, y, home[3] + 0.5) < 1.5 then
                local hy = floor(y + 0.2)
                if SAND[block(x, hy - 1, z)] and block(x, hy, z) == "air" then
                    self.digging = (self.digging or 0) + dt
                    self:set_velocity(0, 0, 0)
                    bend(self, "legFR", 0, sin(self.beat * 2) * 30, 0)
                    bend(self, "legFL", 0, -sin(self.beat * 2) * 30, 0)
                    if self.digging > 6 then
                        engine.set_block(floor(x), hy, floor(z), "turtle_egg_" .. random(1, 4) .. "_0")
                        d.eggs, d.rest, self.digging = nil, 300, nil
                    end
                    return
                end
            end
        elseif self.think <= 0 then
            self.think = 2 + random() * 4
            if (x - home[1]) ^ 2 + (z - home[3]) ^ 2 > 40 * 40 then head_for(self, home[1], y, home[3])
            elseif random() < 0.7 then new_heading(self) else self.resting = 2 + random() * 3 end
        end
        local wet = water(x, y + 0.1, z)
        local moving = true
        if wet then
            swim(self, self.scared and 2.6 or 1.5, 0.6)
            -- out onto the beach: a step up at the water's edge
            if d.eggs and not free(x + self.dx * 0.8, y + 0.1, z + self.dz * 0.8) and free(x + self.dx * 0.8, y + 1.1, z + self.dz * 0.8) then
                self:set_velocity(self.dx * 2, 4, self.dz * 2)
            end
        else
            local vx, vy, vz = self:get_velocity()
            vy = max(-14, vy - 22 * dt)
            if self.resting and not d.eggs then
                self.resting = self.resting - dt
                if self.resting <= 0 then self.resting = nil end
                moving = false
                self:set_velocity(0, vy, 0)
            else
                local speed = d.baby and 0.9 or (self.scared and 1.2 or 0.45)
                local fx, fz = x + (self.dx or 1) * 0.8, z + (self.dz or 0) * 0.8
                if not free(fx, y + 0.1, fz) then
                    if free(fx, y + 1.1, fz) and abs(vy) < 1 then vy = 5 else new_heading(self) end
                end
                self:set_velocity((self.dx or 1) * speed, vy, (self.dz or 0) * speed)
                face(self, self.dx or 1, 0, self.dz or 0)
            end
        end
        local swing = moving and sin(self.beat * (wet and 1 or 1.4)) * 28 or 0
        bend(self, "legFR", 0, swing, 0)
        bend(self, "legFL", 0, wet and -swing or swing, 0)
        bend(self, "legHR", 0, -swing * 0.6, 0)
        bend(self, "legHL", 0, swing * 0.6, 0)
    end,
})

-- zombies, skeletons, wolves and ocelots go for baby turtles
local HUNTERS = { "mcl:zombie", "mcl:skeleton", "mcl:wolf", "mcl:ocelot" }
local hunt_wait = 0
events.on("update", function(ev)
    if not mcl.playing() or not mcl.authority() then return end
    hunt_wait = hunt_wait - (ev and ev.dt or 0)
    if hunt_wait > 0 then return end
    hunt_wait = 0.8
    local done = {}
    for _, p in ipairs(entities.get_players()) do
        for _, t in ipairs(entities.in_radius(p.x, p.y, p.z, 48, "mcl:turtle")) do
            if t.data.baby and not done[t.id] then
                done[t.id] = true
                local x, y, z = t:get_pos()
                for _, kind in ipairs(HUNTERS) do
                    for _, e in ipairs(entities.in_radius(x, y, z, 10, kind)) do
                        local ex, ey, ez = e:get_pos()
                        if not (e.data and (e.data.owner or e.data.sitting)) then     -- (a tame one leaves them be)
                            if (ex - x) ^ 2 + (ez - z) ^ 2 < 1.4 and abs(ey - y) < 1.5 then t:damage(3, e)
                            else e:go_to(x, y, z, 2.2) end
                        end
                    end
                end
            end
        end
    end
end)

-- a hurt squid lets out a cloud of ink and makes off
particles.register("mcl:squid_ink", { texture = "mcl_effect.png", life = 1.4, size = 0.35, size_end = 0.1,
    collide = false, gravity = 0, color = { 0.05, 0.05, 0.08 } })
function mcl.game_cmd.ink(x, y, z)
    particles.emit("mcl:squid_ink", { pos = { x, y, z }, amount = 40, spread = 0.7, velocity = { 0, 0, 0 }, velocity_spread = 1.6 })
    mcl.sound("mcl_made_squid_ink", { x, y, z }, 0.9)
end
local squid = entities._defs["mcl:squid"]
if squid then
    local punch, step = squid.on_punch, squid.on_step
    squid.on_punch = function(self, ...)
        local x, y, z = self:get_pos()
        mcl.tell_all("ink", x, y + 0.4, z)
        mcl.game_cmd.ink(x, y + 0.4, z)
        self.flee = 3
        new_heading(self)
        if punch then return punch(self, ...) end
    end
    squid.on_step = function(self, dt)
        step(self, dt)
        if self.flee and self:is_alive() then
            self.flee = self.flee - dt
            local x, y, z = self:get_pos()
            if water(x, y + 0.4, z) then swim(self, 4.5) end
            if self.flee <= 0 then self.flee = nil end
        end
    end
end

-- ---------------------------------------------------------------------------
-- The drowned
-- ---------------------------------------------------------------------------
entities.register("mcl:drowned", {
    hitbox = { 0.6, 1.9 }, health = 20, model = "mcl_drowned.geo.json", texture = "mcl_drowned_mob.png", hand_bone = "arm0",
    animations = "zombie.animation.json", despawn = true, drops = { { "rotten_flesh", 0, 2 } },
    on_save = function(self) return self.data end,
    on_spawn = function(self, data)
        if type(data) == "table" then for k, v in pairs(data) do self.data[k] = v end end
        if self.data.trident == nil then
            self.data.trident = random() < 0.0625
            self.data.shell = not self.data.trident and random() < 0.03
        end
        if self.data.trident then self:set_held_item("trident")
        elseif self.data.shell then self:set_offhand_item("nautilus_shell@arm1") end
    end,
    on_death = function(self, killer)
        local x, y, z = self:get_pos()
        if self.data.trident and type(killer) == "string" and killer ~= "" and random() < 0.085 then
            engine.drop_item("trident", 1, x, y + 0.6, z, "wear=" .. random(1, 249))
        end
        if self.data.shell then engine.drop_item("nautilus_shell", 1, x, y + 0.6, z) end
        if type(killer) == "string" and killer ~= "" and random() < 0.05 then engine.drop_item("gold_ingot", 1, x, y + 0.6, z) end
    end,
    on_step = function(self, dt)
        local x, y, z = self:get_pos()
        local wet = water(x, y + 0.3, z)
        local t = sky.get_time()
        if not wet and t > 0.55 and t < 0.9 and engine.get_light_level(floor(x), floor(y + 1), floor(z)) >= 12
           and not (mcl.raining_at and mcl.raining_at(x, y + 1, z)) then
            self.burn = (self.burn or 0) + dt
            if self.burn >= 1 then self.burn = 0; self:damage(3) end
        end
        local name, px, py, pz = mcl.prey(self, 32, dt)
        -- by day they only go for someone in the water with them
        if name and not (t < 0.55 or t > 0.9) and not water(px, py + 0.3, pz) and not self.grudge then name = nil end
        self.cooldown = max(0, (self.cooldown or 0) - dt)
        if name then
            local far = sqrt((px - x) ^ 2 + (py - y) ^ 2 + (pz - z) ^ 2)
            if self.data.trident and far > 4 and far < 20 and self.cooldown <= 0 and self:can_see_player(name) then
                self.cooldown = 2.5
                local dx, dy, dz = px - x, py + 1.2 - (y + 1.5), pz - z
                local flat = sqrt(dx * dx + dz * dz)
                dy = dy + flat * flat / 144                            -- aim above, for the drop
                local l = sqrt(dx * dx + dy * dy + dz * dz)
                entities.spawn("mcl:thrown_trident", x + dx / l * 0.6, y + 1.5, z + dz / l * 0.6,
                    { mob = true, state = "fly", vx = dx / l * 30, vy = dy / l * 30, vz = dz / l * 30, meta = "" })
                self:look_at(px, pz)
                return
            end
            if far < 1.5 then
                self:stop()
                self:look_at(px, pz)
                if self.cooldown <= 0 then self.cooldown = 1; entities.damage_player(name, 3, "was slain by a Drowned", self.id) end
            elseif self.data.trident and far < 12 then
                self:stop()
                self:look_at(px, pz)
            elseif wet then
                head_for(self, px, py, pz)
                self:set_velocity(self.dx * 2, self.dy * 2 + 0.3, self.dz * 2)
                self:set_yaw(deg(atan(self.dz, self.dx)))
            else
                self:go_to(px, py, pz, 2.2)
            end
        elseif wet then
            local vx, vy, vz = self:get_velocity()
            self:set_velocity(vx * 0.9, max(-1, vy), vz * 0.9)           -- settles to the bottom, slowly
        elseif self:path_state() ~= "following" then
            self.wait = (self.wait or 0) - dt
            if self.wait <= 0 then self.wait = 6; self:wander(8, 1) end
        end
        local moving = self:path_state() == "following" or (wet and name ~= nil)
        self:set_animation((moving and "walk" or "idle") .. (name and "_hostile" or ""))
    end,
})

-- a zombie that stays under water drowns into one; a husk (a zombie by another name here) into a plain zombie first
local function sink(self)
    local x, y, z = self:get_pos()
    if water(x, y + 0.6, z) and self:get_attached() == nil then
        local vx, vy, vz = self:get_velocity()
        if vy > -1.5 then self:set_velocity(vx, -1.5, vz) end
    end
end
local zombie = entities._defs["mcl:zombie"]
if zombie then
    local step = zombie.on_step
    zombie.on_step = function(self, dt)
        local x, y, z = self:get_pos()
        if water(x, y + (self.data.baby and 0.8 or 1.6), z) then
            self.soaked = (self.soaked or 0) + dt
            if self.soaked > 45 then
                local husk = self.data.variant == "husk"
                local baby = self.data.baby
                self:remove()
                if husk then
                    local plain = entities.spawn("mcl:zombie", x, y, z, { baby = baby })
                    if plain and plain.data.variant == "husk" then plain.data.variant = nil
                        plain:set_model("zombie.geo.json", "mcl_zombie.png"); plain:set_scale(baby and 0.5 or 1, true) end
                else entities.spawn("mcl:drowned", x, y, z, { baby = baby, trident = false }) end
                mcl.sound(husk and "mcl_made_husk_convert" or "watersplash", { x, y + 1, z }, 1, husk and 1 or 0.6)
                return
            end
        else self.soaked = nil end
        step(self, dt)
        if self:is_alive() then sink(self) end
    end
end

-- (1.13) the undead don't bob back up: they go down and walk the bottom
for _, kind in ipairs({ "mcl:skeleton", "mcl:zombie_villager", "mcl:zombie_pigman" }) do
    local def = entities._defs[kind]
    if def and def.on_step then
        local step = def.on_step
        def.on_step = function(self, dt)
            step(self, dt)
            if self:is_alive() then sink(self) end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Phantoms: three days without sleep and they come down out of the night sky
-- ---------------------------------------------------------------------------
entities.register("mcl:phantom", {
    hitbox = { 0.9, 0.5 }, health = 20, model = "mcl_phantom.geo.json", texture = "mcl_phantom_mob.png",
    gravity = false, despawn = true, drops = { { "phantom_membrane", 0, 1 } },
    on_step = function(self, dt)
        local x, y, z = self:get_pos()
        local t = sky.get_time()
        if t > 0.55 and t < 0.9 and engine.is_outdoors(floor(x), floor(y), floor(z)) then
            self.burn = (self.burn or 0) + dt
            if self.burn >= 1 then self.burn = 0; self:damage(3) end
        end
        self.beat = (self.beat or random() * 6) + dt * 6
        bend(self, "wingL", 0, 0, sin(self.beat) * 28)
        bend(self, "wingR", 0, 0, -sin(self.beat) * 28)
        local name, px, py, pz = mcl.prey(self, 64, dt)
        if name then self.anchor = { px, py + 14, pz } else self.anchor = self.anchor or { x, y, z } end
        self.think = (self.think or (4 + random() * 6)) - dt
        if self.think <= 0 then
            self.think = 6 + random() * 8
            if name then self.swoop = { left = 5 } end
        end
        local speed = 6
        if self.swoop and name then
            self.swoop.left = self.swoop.left - dt
            speed = 9
            if head_for(self, px, py + 1, pz) < 1.3 then
                entities.damage_player(name, 6, "was slain by a Phantom", self.id)
                self.swoop = nil
            elseif self.swoop.left <= 0 or self.hit then self.swoop = nil end
            self.hit = nil
        else
            self.swoop = nil
            self.round = (self.round or random() * 6) + dt * 0.7
            head_for(self, self.anchor[1] + cos(self.round) * 9, self.anchor[2], self.anchor[3] + sin(self.round) * 9)
        end
        if not free(x + self.dx, y + self.dy, z + self.dz) then self.dy = 0.8; self.swoop = nil end
        self:set_velocity(self.dx * speed, self.dy * speed, self.dz * speed)
        face(self, self.dx, self.dy, self.dz)
    end,
    on_punch = function(self) self.hit = true end,
})

local DAY_LIMIT = 3
local function rested(who)
    if sky.get_day then mcl.save("phantom:" .. who, tostring(sky.get_day())) end
end
function mcl.world_cmd.rested(who) rested(who) end
local sleep = mcl.world_cmd.sleep
if sleep then
    function mcl.world_cmd.sleep(who, ...)
        rested(who)
        return sleep(who, ...)
    end
end
local was_dead = false
events.on("update", function()
    if not engine.is_in_game() or (engine.is_server and engine.is_server()) then return end
    local dead = mcl.player and mcl.player.dead or false
    if dead and not was_dead then mcl.ask_world("rested") end
    was_dead = dead
end)

local function days_awake(who)
    if not sky.get_day then return 0 end
    local since = tonumber(mcl.load("phantom:" .. who) or "")
    local now = sky.get_day()
    if not since or since > now then rested(who) return 0 end
    return now - since
end
mcl.days_awake = days_awake

-- ---------------------------------------------------------------------------
-- Where they turn up
-- ---------------------------------------------------------------------------
local function biome(x, z) return biome_at and biome_at(x, z) or "" end
local function near(x, y, z, kind, r) return #entities.in_radius(x, y, z, r or 48, kind) end

local function school(kind, x, y, z, n)
    for _ = 1, n do
        local ox, oz = x + random() * 2 - 1, z + random() * 2 - 1
        if water(ox, y, oz) then entities.spawn("mcl:" .. kind, ox + 0.5, y + 0.2, oz + 0.5) end
    end
end

local function spawn_in_water(x, z)
    local y = random(40, 61)
    if not (water(x, y, z) and water(x, y + 1, z)) then return end
    local b = biome(x, z)
    local ocean, river = b:find("ocean") ~= nil, b:find("river") ~= nil
    if not (ocean or river) then return end
    local warm, lukewarm = b:find("^warm") ~= nil, b:find("lukewarm") ~= nil
    local cold = b:find("cold") ~= nil or b:find("frozen") ~= nil
    local fish = near(x, y, z, "mcl:cod") + near(x, y, z, "mcl:salmon") + near(x, y, z, "mcl:tropical_fish")
        + near(x, y, z, "mcl:pufferfish")
    local r = random()
    if r < 0.55 and fish < 10 then
        if river then school("salmon", x, y, z, random(1, 3))
        elseif warm then school(random() < 0.8 and "tropical_fish" or "pufferfish", x, y, z, random(2, 4))
        elseif lukewarm then school(random() < 0.4 and "tropical_fish" or (random() < 0.15 and "pufferfish" or "cod"), x, y, z, random(2, 4))
        elseif cold then school(random() < 0.6 and "salmon" or "cod", x, y, z, random(2, 4))
        else school("cod", x, y, z, random(3, 5)) end
    elseif r < 0.62 and ocean and not cold and near(x, y, z, "mcl:dolphin", 64) < 2 then
        school("dolphin", x, y, z, random(1, 2))
    end
    local t = sky.get_time()
    local night = not (t >= 0.5 and t < 0.98)
    if not peaceful() and random() < (river and 0.1 or 0.25) and engine.get_light_level(x, y, z) <= 7 + (night and 0 or -2)
       and near(x, y, z, "mcl:drowned", 40) < 3 then
        local dy = y
        while dy > 2 and water(x, dy - 1, z) do dy = dy - 1 end
        entities.spawn("mcl:drowned", x + 0.5, dy, z + 0.5)
    end
end

local function spawn_turtles(x, z)
    local b = biome(x, z)
    if not (b:find("beach") and not b:find("snowy") and not b:find("cold")) then return end
    if not get_surface_height then return end
    local y = get_surface_height(x, z) + 1
    if y > 70 or not SAND[block(x, y - 1, z)] or block(x, y, z) ~= "air" or near(x, y, z, "mcl:turtle") >= 4 then return end
    for i = 1, random(2, 4) do
        entities.spawn("mcl:turtle", x + 0.5 + (i - 1) * 0.8, y + 0.05, z + 0.5, { baby = random() < 0.1 or nil })
    end
end

local water_timer, phantom_timer = 0, 0
local previous_update = on_update
function on_update(dt, ...)
    if mcl.playing() and mcl.authority() and gamerule_mobs() then
        water_timer = water_timer + dt
        if water_timer >= 2 then
            water_timer = 0
            for _, p in ipairs(entities.get_players()) do
                for _ = 1, 3 do
                    local a, d = random() * 6.283, 18 + random() * 30
                    local x, z = floor(p.x + cos(a) * d), floor(p.z + sin(a) * d)
                    spawn_in_water(x, z)
                    if random() < 0.04 then spawn_turtles(x, z) end
                end
            end
        end
        phantom_timer = phantom_timer + dt
        if phantom_timer >= 45 then
            phantom_timer = 0
            local t = sky.get_time()
            if not (t >= 0.5 and t < 0.98) and not peaceful() and engine.get_shared("gamerule.doInsomnia") ~= "false" then
                for _, p in ipairs(entities.get_players()) do
                    local x, y, z = floor(p.x), floor(p.y), floor(p.z)
                    local awake = days_awake(p.name)
                    -- the longer without sleep, the surer they are to come
                    if awake >= DAY_LIMIT and y >= 62 and not mcl.player_creative(p.name) and engine.is_outdoors(x, y + 2, z)
                       and random() < 1 - (DAY_LIMIT - 0.5) / awake and near(x, y, z, "mcl:phantom", 64) < 3 then
                        for _ = 1, random(1, 3) do
                            entities.spawn("mcl:phantom", x + random(-8, 8), y + 22 + random() * 8, z + random(-8, 8))
                        end
                    end
                end
            end
        end
    end
    if previous_update then return previous_update(dt, ...) end
end

for _, k in ipairs({ { "cod", "Cod" }, { "salmon", "Salmon" }, { "pufferfish", "Pufferfish" }, { "tropical_fish", "Tropical Fish" },
                     { "dolphin", "Dolphin" }, { "turtle", "Turtle" }, { "drowned", "Drowned" }, { "phantom", "Phantom" } }) do
    mcl.summonable[k[1]] = 1
    mcl.add_spawn_egg(k[1], k[2])
end
registry.on_mods_loaded(function()
    mcl.creative_add("Food & Drinks", { "cod_bucket", "salmon_bucket", "pufferfish_bucket", "tropical_fish_bucket" })
    mcl.creative_add("Natural Blocks", { "turtle_egg" })
end)

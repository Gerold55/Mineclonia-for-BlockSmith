-- 1.14: pandas, foxes, cats (their own animal now; ocelots only learn to trust you), pillagers, ravagers and
-- brown mooshrooms.
local floor, random, sqrt, sin, cos, pi = math.floor, math.random, math.sqrt, math.sin, math.cos, math.pi
local get = engine.get_block_name

local function level() return difficulty and difficulty.get and difficulty.get() or "normal" end
local function say(self, kind, event, gain, pitch)
    local list = mcl.mob_sound_names(kind, event)
    if #list == 0 then return end
    local x, y, z = self:get_pos()
    mcl.sound(list[random(#list)], { x, y + 0.6, z }, gain or 0.8, (pitch or 1) * (0.95 + random() * 0.1))
end
local function moving(self)
    local vx, _, vz = self:get_velocity()
    return vx * vx + vz * vz > 0.09
end
local function chase(self, x, y, z, speed, dt)
    self.plan = (self.plan or 0) - (dt or 0.05)
    if self.plan <= 0 or self:path_state() ~= "following" then
        self.plan = 0.5
        if not self:go_to(x, y, z, speed) then self:walk_to(x, z, speed, 1) end
    end
end
local function roam(self, dt, speed)
    if self:path_state() == "following" then return end
    self.wait = (self.wait or random() * 5) - dt
    if self.wait <= 0 then self.wait = 4 + random() * 7 self:wander(8, speed or 1) end
end
local function chatter(self, kind, dt)
    self.quiet = (self.quiet or random() * 10) - dt
    if self.quiet <= 0 then self.quiet = 8 + random() * 14 say(self, kind, "idle") end
end
local function flee(self, x, z, speed, dt)
    local mx, my, mz = self:get_pos()
    local away = math.atan(mz - z, mx - x) + (random() - 0.5) * 0.7
    chase(self, mx + cos(away) * 9, my, mz + sin(away) * 9, speed, dt)
end
local function near_one(x, y, z, r, kinds)
    for _, k in ipairs(kinds) do
        local e = entities.in_radius(x, y, z, r, "mcl:" .. k)[1]
        if e and e:is_alive() then return e end
    end
end
local function dropped(e, items)
    local x, y, z = e:get_pos()
    if mcl.rule and not mcl.rule("doMobLoot") then return end
    for _, d in ipairs(items) do
        local n = random(d[2], d[3])
        if n > 0 then engine.drop_item(d[1], n, x, y + 0.4, z) end
    end
end
local function biome(x, z) return mcl.terrain and tostring(mcl.terrain.biome(floor(x), floor(z))) or "" end
local function announce(kind, title)
    mcl.passenger_kinds["mcl:" .. kind] = true
    mcl.summonable[kind] = 1
    mcl.add_spawn_egg(kind, title)
end

-- ---- pandas: each has two genes, and the one it shows gives it its ways ----
local GENES = { "normal", "normal", "normal", "normal", "lazy", "worried", "playful", "aggressive", "weak", "brown" }
local HIDDEN = { weak = true, brown = true }          -- shown only when both genes agree
local function gene() return GENES[random(#GENES)] end
local function character(d)
    if d.main == d.hidden or not HIDDEN[d.main] then return d.main end
    return "normal"
end
local function panda_look(self)
    local d = self.data
    local kind = character(d)
    local key = kind .. (d.baby and "b" or "")
    if key ~= self.shown then
        self.shown = key
        self:set_model("mcl_panda.geo.json", kind == "normal" and "mcl_panda.png" or "mcl_" .. kind .. "_panda.png")
        self:set_scale(d.baby and 0.5 or 1)
    end
end
local function panda_pose(self) self:set_animation(moving(self) and "walk" or "idle") end
local panda = {
    hitbox = { 1.3, 1.25 }, health = 20, model = "mcl_panda.geo.json", texture = "mcl_panda.png",
    animations = "quadruped.animation.json", despawn = false, drops = {},
    on_spawn = function(self, data)
        local d = self.data
        d.main = d.main or (data and data.main) or gene()
        d.hidden = d.hidden or (data and data.hidden) or gene()
        if character(d) == "weak" and self.get_health and self:get_health() > 10 then self:set_health(10) end
        panda_look(self)
    end,
    on_step = function(self, dt)
        local d = self.data
        local kind = character(d)
        local x, y, z = self:get_pos()
        panda_look(self)
        chatter(self, "panda", dt)
        if self.angry then
            self.angry = self.angry - dt
            local foe
            for _, p in ipairs(entities.get_players()) do if p.name == self.foe then foe = p end end
            if foe and self.angry > 0 and self:distance_to(foe.x, foe.y, foe.z) < 16 then
                self.cool = (self.cool or 0) - dt
                if self:distance_to(foe.x, foe.y, foe.z) < 2 then
                    if self.cool <= 0 then
                        self.cool = 1.2
                        entities.damage_player(foe.name, 6, "A Panda got you", self.id)
                        if kind ~= "aggressive" then self.angry = nil end       -- one blow, and it is done
                    end
                else chase(self, foe.x, foe.y, foe.z, 3, dt) end
                panda_pose(self)
                return
            end
            self.angry = nil
            self:stop()
        end
        if kind == "worried" then
            local m = near_one(x, y, z, 8, { "zombie", "skeleton", "creeper", "spider" })
            if m then
                local mx, _, mz = m:get_pos()
                flee(self, mx, mz, 3, dt)
                panda_pose(self)
                return
            end
        end
        if kind == "weak" or d.baby then                           -- it sneezes, now and then a slime ball with it
            self.sneeze = (self.sneeze or 30 + random() * 120) - dt
            if self.sneeze <= 0 then
                self.sneeze = 60 + random() * 200
                say(self, "panda", "hurt", 0.6, 1.8)
                if random(30) == 1 then engine.drop_item("slime_ball", 1, x, y + 0.8, z) end
            end
        end
        if kind == "playful" and self:is_on_ground() and random() < dt / 9 then self:add_velocity(0, 5, 0) end
        roam(self, dt, kind == "lazy" and 0.6 or 1)
        panda_pose(self)
    end,
    on_punch = function(self, player)
        say(self, "panda", "hurt")
        if type(player) == "string" and level() ~= "peaceful" then self.foe, self.angry = player, 12 end
    end,
    on_death = function(self) say(self, "panda", "death") dropped(self, { { "bamboo", 0, 2 } }) end,
}
mcl.breeding.setup("mcl:panda", panda, { food = { bamboo = true }, look = panda_look, animate = panda_pose,
    child = function(a, b)
        local function one(p) return random(2) == 1 and p.data.main or p.data.hidden end
        local main, hidden = one(a), one(b)
        if random(32) == 1 then main = gene() end
        if random(32) == 1 then hidden = gene() end
        return { main = main, hidden = hidden }
    end })
entities.register("mcl:panda", panda)
announce("panda", "Panda")
entities.register_spawn({ name = "mcl:panda", on = { "grass", "podzol" }, min_light = 9, sky = true, when = "day",
    chance = 0.08, group = { 1, 2 }, max_nearby = 3,
    can_spawn = function(x, _, z) return biome(x, z):find("jungle") ~= nil end })

-- ---- foxes: shy hunters that sleep the day away and carry things in their mouths ----
local function fox_look(self)
    local d = self.data
    local texture = "mcl_" .. (d.snow and "snow_fox" or "fox") .. (self.asleep and "_sleep" or "")
    local key = texture .. (d.baby and "b" or "")
    if key ~= self.shown then
        self.shown = key
        self:set_model("mcl_fox.geo.json", texture .. ".png")
        self:set_scale(d.baby and 0.5 or 0.9)
        self.held_now = nil
    end
    if d.held ~= self.held_now then self.held_now = d.held self:set_held_item(d.held or "") end
end
local function fox_pose(self) self:set_animation(moving(self) and "walk" or "idle") end
local function fox_drop(self)
    local d = self.data
    if not d.held then return end
    local x, y, z = self:get_pos()
    engine.drop_item(d.held, 1, x, y + 0.4, z)
    d.held = nil
end
local function night()
    local t = sky and sky.get_time and sky.get_time()
    return t ~= nil and (t < 0.5 or t >= 0.98)
end
local PREY = { "chicken", "rabbit", "cod", "salmon" }
local fox = {
    hitbox = { 0.6, 0.7 }, health = 10, model = "mcl_fox.geo.json", texture = "mcl_fox.png",
    animations = "quadruped.animation.json", scale = 0.9, despawn = false, drops = {},
    on_spawn = function(self, data)
        local d = self.data
        if d.snow == nil then
            local x, _, z = self:get_pos()
            d.snow = (data and data.snow) or biome(x, z):find("snow") ~= nil
        end
        d.trusts = d.trusts or (data and data.trusts)
        if not d.born then
            d.born = true
            if not d.baby and random(5) == 1 then
                local things = { "emerald", "egg", "rabbit_foot", "wheat", "leather", "feather" }
                d.held = things[random(#things)]
            end
        end
        fox_look(self)
    end,
    on_step = function(self, dt)
        local d = self.data
        local x, y, z = self:get_pos()
        chatter(self, "fox", dt)
        local name, px, py, pz = entities.nearest_player(x, y, z, 10)
        local input = name and engine.player_input and engine.player_input(name)
        local scared = name and name ~= d.trusts and not mcl.player_creative(name) and not (input and input.sneak)
        local danger = near_one(x, y, z, 8, { "wolf", "polar_bear" })
        self.hurt_for = self.hurt_for and self.hurt_for - dt
        if self.hurt_for and self.hurt_for <= 0 then self.hurt_for = nil end
        self.asleep = not night() and not scared and not danger and not self.hurt_for and not moving(self)
            and not engine.is_outdoors(floor(x), floor(y + 1), floor(z))
        fox_look(self)
        if self.asleep then self:stop() self:set_animation("idle") return end
        if scared or danger or self.hurt_for then
            if danger then local ex, _, ez = danger:get_pos() px, pz = ex, ez end
            if px then flee(self, px, pz, 4.5, dt) else roam(self, dt, 3) end
            fox_pose(self)
            return
        end
        self.hunger = (self.hunger or 20 + random() * 30) - dt
        if self.hunger <= 0 then
            local prey = near_one(x, y, z, 12, PREY)
            if prey then
                local ex, ey, ez = prey:get_pos()
                if self:distance_to(ex, ey, ez) < 1.3 then
                    prey:damage(3, self)
                    self.hunger = 25 + random() * 30
                else chase(self, ex, ey, ez, 4, dt) end
                fox_pose(self)
                return
            end
            self.hunger = 10
        end
        -- what lies about: picked up, and food is eaten in time
        self.look_in = (self.look_in or 0) - dt
        if not d.held and self.look_in <= 0 then
            self.look_in = 1
            local it = entities.items_near(x, y, z, 1.5)[1]
            if it then
                local item = entities.take_item(it.id)
                d.held = item and item:match("^[^|]+")
            end
        end
        if d.held == "sweet_berries" then
            self.chew = (self.chew or 6) - dt
            if self.chew <= 0 then self.chew, d.held = nil, nil end
        end
        local bx, by, bz = floor(x), floor(y + 0.1), floor(z)
        if not d.held and get(bx, by, bz):find("^sweet_berry_bush_[23]") then
            engine.set_block(bx, by, bz, "sweet_berry_bush_1")
            d.held = "sweet_berries"
        end
        roam(self, dt, 1.5)
        fox_pose(self)
    end,
    on_punch = function(self)
        say(self, "fox", "hurt")
        self.hurt_for = 4
        fox_drop(self)
    end,
    on_death = function(self) say(self, "fox", "death") fox_drop(self) end,
}
mcl.breeding.setup("mcl:fox", fox, { food = { sweet_berries = true }, look = fox_look, animate = fox_pose,
    child = function(a, b) return { snow = (random(2) == 1 and a or b).data.snow, trusts = a.data.trusts or a.data.fed_by } end })
entities.register("mcl:fox", fox)
announce("fox", "Fox")
entities.register_spawn({ name = "mcl:fox", on = { "grass", "snowy_grass", "podzol", "coarse_dirt", "snow_layer" }, min_light = 7,
    sky = true, chance = 0.08, group = { 2, 3 }, max_nearby = 3,
    can_spawn = function(x, _, z) return biome(x, z):find("taiga") ~= nil end })

-- ---- cats ----
local BREEDS = { "tabby", "black", "red", "siamese", "british_shorthair", "calico", "persian", "ragdoll", "white", "jellie" }
local FISH = { fish = true, salmon = true }
local GIFTS = { "string", "rabbit_hide", "rabbit_foot", "chicken", "feather", "rotten_flesh", "phantom_membrane" }
local function cat_look(self)
    local d = self.data
    local texture = "mcl_cat_" .. d.breed .. (d.owner and "_tame" or "") .. ".png"
    local key = texture .. (d.baby and "b" or "")
    if key ~= self.shown then
        self.shown = key
        self:set_model("ocelot.geo.json", texture)
        self:set_scale(d.baby and 0.45 or 0.8)
    end
end
local function cat_pose(self)
    self:set_animation(self.data.sit and "sit" or moving(self) and "walk" or "stand")
end
local function beside(self, p)
    for _ = 1, 12 do
        local x, z = floor(p.x) + random(-2, 2), floor(p.z) + random(-2, 2)
        for dy = 1, -2, -1 do
            local y = floor(p.y) + dy
            if engine.is_opaque(x, y - 1, z) and get(x, y, z) == "air" then self:stop() self:set_pos(x + 0.5, y, z + 0.5) return end
        end
    end
end
local cat = {
    hitbox = { 0.6, 0.7 }, health = 10, model = "ocelot.geo.json", texture = "mcl_cat_tabby.png",
    animations = "ocelot.animation.json", scale = 0.8, despawn = false, drops = {},
    on_spawn = function(self, data)
        local d = self.data
        d.breed = d.breed or (data and data.breed) or BREEDS[random(#BREEDS)]
        d.owner = d.owner or (data and data.owner)
        cat_look(self)
    end,
    on_step = function(self, dt)
        local d = self.data
        local x, y, z = self:get_pos()
        chatter(self, "cat", dt)
        cat_look(self)
        if d.owner then
            local p
            for _, q in ipairs(entities.get_players()) do if q.name == d.owner then p = q end end
            -- a morning present, when its owner has slept the night through
            local dark = night()
            if self.was_night and not dark and p and self:distance_to(p.x, p.y, p.z) < 12 and random(10) <= 7 then
                engine.drop_item(GIFTS[random(#GIFTS)], 1, p.x, p.y + 0.5, p.z)
                say(self, "cat", "idle", 1, 1.2)
            end
            self.was_night = dark
            if d.sit or not p then self:stop()
            else
                local far = self:distance_to(p.x, p.y, p.z)
                if far > 12 then beside(self, p)
                elseif far > 4 then chase(self, p.x, p.y, p.z, 3.4, dt)
                elseif far < 3 and self:path_state() == "following" then self:stop() end
            end
        else
            local name, px, _, pz = entities.nearest_player(x, y, z, 6)
            local held = name and mcl.held_of and mcl.held_of(name)
            if name and not FISH[held or ""] and not mcl.player_creative(name) then flee(self, px, pz, 3.5, dt)
            else roam(self, dt, 1.1) end
        end
        cat_pose(self)
    end,
    on_right_click = function(self, player, item)
        local d = self.data
        if not d.owner then
            if not FISH[item] then return false end
            if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end
            local x, y, z = self:get_pos()
            local yes = random(3) == 1
            if yes then
                d.owner, d.sit = player, true
                self:stop()
                mcl.fire(mcl.on_tamed, player)
                if mcl.grant then mcl.grant(player, "husbandry/complete_catalogue", d.breed) end
                cat_look(self) cat_pose(self)
            end
            mcl.tell_all("wolf_fx", x, y, z, yes)
            return true
        end
        if d.owner ~= player then return false end
        d.sit = not d.sit
        self:stop() cat_pose(self)
        return true
    end,
    on_punch = function(self) say(self, "cat", "idle") self.data.sit = false end,
    on_death = function(self, killer)
        if self.data.owner then mcl.pet_died(self, "cat", killer) end
        dropped(self, { { "string", 0, 2 } })
    end,
}
mcl.breeding.setup("mcl:cat", cat, { food = FISH, look = cat_look, animate = cat_pose,
    ready = function(self, player) return self.data.owner == player and not self.data.sit end,
    tempted = function(self) return not self.data.owner end,
    child = function(a, b) return { owner = a.data.owner, breed = (random(2) == 1 and a or b).data.breed } end })
entities.register("mcl:cat", cat)
announce("cat", "Cat")

-- an ocelot no longer becomes a cat: fish only teaches it that you mean no harm. (Cats tamed before 1.14 stay cats.)
local ocelot = entities._defs and entities._defs["mcl:ocelot"]
if ocelot then
    local step, click = ocelot.on_step, ocelot.on_right_click
    ocelot.on_step = function(self, dt, ...)
        local d = self.data
        if d.owner then
            local x, y, z = self:get_pos()
            local c = entities.spawn("mcl:cat", x, y, z, { owner = d.owner, breed = "tabby" })
            if c then c.data.sit = d.sit self:remove() return end
        end
        if d.trusting then
            if self:path_state() ~= "following" then roam(self, dt, 1.1) end
            self:set_animation(moving(self) and "walk" or "stand")
            return
        end
        return step(self, dt, ...)
    end
    ocelot.on_right_click = function(self, player, item, ...)
        if not self.data.trusting and (FISH[item] or item == "clownfish" or item == "pufferfish") then
            if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end
            local x, y, z = self:get_pos()
            local yes = random(3) == 1
            if yes then self.data.trusting = true self:stop() end
            mcl.tell_all("wolf_fx", x, y, z, yes)
            return true
        end
        if FISH[item] or item == "clownfish" or item == "pufferfish" then return false end
        return click and click(self, player, item, ...)
    end
end
-- creepers and phantoms keep away from cats too
for _, kind in ipairs({ "creeper", "phantom" }) do
    local def = entities._defs and entities._defs["mcl:" .. kind]
    if def then
        local walk = def.on_step
        def.on_step = function(self, dt, ...)
            self.cat_in = (self.cat_in or random()) - dt
            if self.cat_in <= 0 then
                self.cat_in = 0.5
                local x, y, z = self:get_pos()
                self.scared_cat = entities.in_radius(x, y, z, kind == "phantom" and 16 or 6, "mcl:cat")[1]
            end
            local c = self.scared_cat
            if c and c:is_alive() then
                local cx, _, cz = c:get_pos()
                self.fuse = nil
                if kind == "phantom" then
                    local x, _, z = self:get_pos()
                    local away = math.atan(z - cz, x - cx)
                    self:set_velocity(cos(away) * 5, 2, sin(away) * 5)
                else flee(self, cx, cz, 3, dt) self:set_animation("walk") end
                return
            end
            return walk(self, dt, ...)
        end
    end
end

-- ---- pillagers: crossbows, patrols, outposts and raids ----
local ILLAGERS = { ["mcl:pillager"] = true, ["mcl:ravager"] = true, ["mcl:vindicator"] = true, ["mcl:evoker"] = true,
    ["mcl:vex"] = true, ["mcl:illusioner"] = true, ["mcl:witch"] = true }
mcl.raiders = ILLAGERS
local FOLK = { "villager", "wandering_trader", "iron_golem" }
-- who a raider is after: a player, what hurt it, or a villager
local function foe_of(self, reach, dt)
    local name, px, py, pz, foe = mcl.prey(self, reach, dt)
    if foe and ILLAGERS[foe.name] then self.grudge, foe, px = nil, nil, nil end
    if name or foe then return name, px, py, pz, foe end
    local x, y, z = self:get_pos()
    local v = near_one(x, y, z, reach, FOLK)
    if v then local vx, vy, vz = v:get_pos() return nil, vx, vy, vz, v end
end
local function sight(x, y, z, tx, ty, tz)
    local dx, dy, dz = tx - x, ty - y, tz - z
    local n = floor(sqrt(dx * dx + dy * dy + dz * dz) * 2)
    for i = 1, n - 1 do
        local f = i / n
        if engine.is_opaque(floor(x + dx * f), floor(y + dy * f), floor(z + dz * f)) then return false end
    end
    return true
end
local function march(self, dt)                 -- a patrol or a raid with somewhere to be
    local goal = self.data.goal
    if not goal then return roam(self, dt) end
    local x, y, z = self:get_pos()
    if self:distance_to(goal[1], goal[2], goal[3]) < 5 then
        if self.data.patrol then self.data.goal = nil else roam(self, dt) end
        return
    end
    local dx, dz = goal[1] - x, goal[3] - z
    local far = sqrt(dx * dx + dz * dz)
    if far > 12 then chase(self, x + dx / far * 10, y, z + dz / far * 10, self.data.patrol and 1.4 or 2.6, dt)
    else chase(self, goal[1], goal[2], goal[3], 2, dt) end
end
local function captain_tag(self)
    if self.data.captain and not self.tagged then self.tagged = true self:set_nametag("Patrol Captain") end
end
entities.register("mcl:pillager", {
    hitbox = { 0.6, 1.95 }, health = 24, model = "illager_armed.geo.json", texture = "mcl_pillager.png",
    animations = "illager.animation.json", hand_bone = "arm0", despawn = true, voice = "pillager", drops = {},
    on_spawn = function(self, data)
        for k, v in pairs(data or {}) do if self.data[k] == nil then self.data[k] = v end end
        self:set_held_item("crossbow")
        captain_tag(self)
    end,
    on_step = function(self, dt)
        captain_tag(self)
        if not self.held then self.held = true self:set_held_item("crossbow") end
        chatter(self, "pillager", dt)
        local x, y, z = self:get_pos()
        local name, px, py, pz, foe = foe_of(self, 20, dt)
        self.load = math.max(0, (self.load or 1.25) - dt)
        if not px or level() == "peaceful" then
            march(self, dt)
            self:set_animation(moving(self) and "walk" or "idle")
            return
        end
        local far = self:distance_to(px, py, pz)
        if far > 12 or not sight(x, y + 1.6, z, px, py + 1, pz) then
            chase(self, px, py, pz, 2.6, dt)
            self:set_animation("walk")
            return
        end
        self:stop() self:look_at(px, pz)
        self:set_animation("ready")
        if self.load <= 0 then
            self.load = 2 + random()
            local dx, dy, dz = px - x, py + 1.1 - (y + 1.5), pz - z
            local d = sqrt(dx * dx + dy * dy + dz * dz)
            dy = dy + d * d * 0.004                     -- (aimed a little high, for the drop)
            local f = 0.8 / math.max(0.1, d)
            mcl.sound("mcl_made_crossbow_shoot", { x, y + 1.5, z }, 0.8)
            ranged.shoot("mcl:arrow", "pillager", { x + dx * f, y + 1.5, z + dz * f }, { dx, dy, dz },
                { speed = 34, damage = level() == "easy" and 3 or level() == "hard" and 5 or 4,
                  spread = level() == "hard" and 2 or 6 })
        end
    end,
    on_punch = function(self) say(self, "pillager", "hurt") end,
    on_death = function(self, killer)
        dropped(self, { { "arrow", 0, 2 } })
        if random() < 0.085 then
            local x, y, z = self:get_pos()
            engine.drop_item("crossbow|" .. tools.with_data("", "wear", random(0, 250)), 1, x, y + 0.8, z)
        end
        if mcl.on_raider_death then mcl.on_raider_death(self, killer) end
    end,
})
announce("pillager", "Pillager")

-- ---- ravagers ----
local CRUSH = { leaves = true, wheat_7 = true }
entities.register("mcl:ravager", {
    hitbox = { 1.9, 2.2 }, health = 100, model = "mcl_ravager.geo.json", texture = "mcl_ravager.png",
    animations = "quadruped.animation.json", despawn = true, drops = {}, knockback = false, step_height = 1,
    on_spawn = function(self, data) for k, v in pairs(data or {}) do if self.data[k] == nil then self.data[k] = v end end end,
    on_step = function(self, dt)
        chatter(self, "ravager", dt)
        local x, y, z = self:get_pos()
        if not mcl.rule or mcl.rule("mobGriefing") then            -- it tramples through leaves and crops
            self.crush = (self.crush or 0) - dt
            if self.crush <= 0 then
                self.crush = 0.25
                for dx = -1, 1 do for dz = -1, 1 do for dy = 0, 2 do
                    local bx, by, bz = floor(x) + dx, floor(y) + dy, floor(z) + dz
                    local n = get(bx, by, bz)
                    if CRUSH[n] or n:find("_leaves$") or n:find("^wheat_") or n:find("^carrots") or n:find("^potatoes") then
                        engine.set_block(bx, by, bz, "air")
                    end
                end end end
            end
        end
        self.cooldown = math.max(0, (self.cooldown or 0) - dt)
        if self.stunned then
            self.stunned = self.stunned - dt
            if self.stunned <= 0 then                              -- it comes round with a roar that throws you back
                self.stunned = nil
                mcl.sound("mobs_mc_ravager_roar", { x, y + 1.5, z }, 1)
                for _, p in ipairs(entities.get_players()) do
                    if self:distance_to(p.x, p.y, p.z) < 4 then entities.damage_player(p.name, 6, "A Ravager got you", self.id) end
                end
                for _, e in ipairs(entities.in_radius(x, y, z, 4)) do
                    if e.id ~= self.id and e.damage and not ILLAGERS[e.name] and e.name ~= "__item" then e:damage(6, self) end
                end
            end
            self:stop()
            self:set_animation("idle")
            return
        end
        local name, px, py, pz, foe = foe_of(self, 24, dt)
        if not px or level() == "peaceful" then
            march(self, dt)
            self:set_animation(moving(self) and "walk" or "idle")
            return
        end
        if self:distance_to(px, py, pz) < 2.6 then
            self:stop() self:look_at(px, pz)
            if self.cooldown <= 0 then
                self.cooldown = 2
                local hit = level() == "easy" and 7 or level() == "hard" and 18 or 12
                if name then
                    local input = engine.player_input and engine.player_input(name)
                    if input and input.blocking and random(2) == 1 then self.stunned = 2 return end
                    entities.damage_player(name, hit, "A Ravager got you", self.id)
                elseif foe then
                    foe:damage(hit, self)
                    local ex, _, ez = foe:get_pos()
                    if ex and foe.add_velocity then foe:add_velocity((ex - x) * 4, 3, (ez - z) * 4) end
                end
            end
        else chase(self, px, py, pz, 3.6, dt) end
        self:set_animation(moving(self) and "walk" or "idle")
    end,
    on_punch = function(self) say(self, "ravager", "hurt") end,
    on_death = function(self, killer)
        say(self, "ravager", "death")
        dropped(self, { { "saddle", 1, 1 } })
        if mcl.on_raider_death then mcl.on_raider_death(self, killer) end
    end,
})
announce("ravager", "Ravager")

-- ---- brown mooshrooms: lightning turns one colour into the other, and a flower in one flavours the next bowl ----
local mooshroom = entities._defs and entities._defs["mcl:mooshroom"]
if mooshroom then
    local step, click, spawned = mooshroom.on_step, mooshroom.on_right_click, mooshroom.on_spawn
    local function paint(self)
        local d = self.data
        local key = (d.brown and "brown" or "red") .. (d.baby and "b" or "")
        if d.brown and self.painted ~= key then
            self.painted = key
            self:set_model("mooshroom" .. (d.baby and "_baby" or "") .. ".geo.json", "mcl_brown_mooshroom.png")
        elseif not d.brown and self.painted and self.painted ~= key then
            self.painted = nil
            self:set_model("mooshroom" .. (d.baby and "_baby" or "") .. ".geo.json", "mcl_mooshroom.png")
        end
    end
    mooshroom.on_spawn = function(self, data)
        if spawned then spawned(self, data) end
        if data and data.brown then self.data.brown = true end
        paint(self)
    end
    mooshroom.on_step = function(self, dt, ...)
        paint(self)
        return step(self, dt, ...)
    end
    mooshroom.on_right_click = function(self, player, item, ...)
        local d = self.data
        local x, y, z = self:get_pos()
        local flower = mcl.stews and mcl.stews[item] and item
        if d.brown and flower and not d.flower then
            d.flower = flower
            if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end
            say(self, "cow", "idle", 1, 1.3)
            return true
        end
        if d.brown and item == "bowl" and d.flower then
            mcl.tell(player, "brown_stew", d.flower)
            d.flower = nil
            return true
        end
        if d.brown and item == "shears" then
            self:remove()
            engine.drop_item("mushroom_brown", 5, x, y + 1.2, z)
            entities.spawn("mcl:cow", x, y, z)
            mcl.sound("mcl_tools_shears_cut", { x, y, z }, 0.8)
            if not mcl.player_creative(player) then mcl.tell(player, "shear_wear") end
            return true
        end
        return click(self, player, item, ...)
    end
end
function mcl.game_cmd.brown_stew(flower)
    local stew = "suspicious_stew_" .. tostring(flower)
    if not mcl.stews[flower] then return end
    local slot = hotbar.get_active_slot()
    local name, count = hotbar.get_slot(slot)
    if name ~= "bowl" then return end
    if count <= 1 then hotbar.set_slot(slot, stew, 1)
    else
        hotbar.set_slot(slot, "bowl", count - 1)
        local x, y, z = engine.get_player_position()
        mcl.ask_world("brown_stew_drop", stew, x, y, z)
    end
end
function mcl.world_cmd.brown_stew_drop(who, stew, x, y, z)
    if tostring(stew):find("^suspicious_stew_") and mcl.near(who, x, y, z) then engine.drop_item(stew, 1, x, y + 0.5, z) end
end
local strike = mcl.strike
function mcl.strike(x, y, z, ...)
    local struck = entities.in_radius(x, y, z, 3.5, "mcl:mooshroom")
    for _, e in ipairs(struck) do e.data.brown = not e.data.brown or nil end
    return strike(x, y, z, ...)
end
mcl.summonable.brown_mooshroom = nil
mcl.add_spawn_egg("brown_mooshroom", "Brown Mooshroom")

-- 1.11: llamas. Tamed by riding (never steered), they wear carpets, carry chests, follow one another in caravans when
-- one of them is on a lead, and spit.
local riding = require("riding")
local floor, sqrt, random, min, max = math.floor, math.sqrt, math.random, math.min, math.max

local COLOURS = { "creamy", "white", "brown", "gray" }
local FOOD = { wheat = { 2, 10, 3 }, hay_bale = { 10, 90, 6, love = true } }
local GROWN, LOVING, REST, FOAL = 1200, 30, 300, 0.5
mcl.leashable.llama = true

local function carpet_colour(name)
    local c = name and name:match("^carpet_(.+)$")
    return c
end

local function look(self)
    local d = self.data
    local model = d.chest and "llama_chest" or "llama"
    local texture = "mcl_llama_" .. (d.colour or "creamy") .. "_" .. (d.carpet or (d.trader and "trader") or "none")      -- (1.14: a trader's own cloth)
    local key = model .. texture .. (d.baby and "b" or "")
    if key ~= self.shown then
        self.shown = key
        self:set_model(model .. ".geo.json", texture .. ".png")
        self.pictured = { model .. ".geo.json", texture .. ".png" }
        if self.viewer then mcl.tell(self.viewer, "horse_look", self.pictured[1], self.pictured[2]) end
        self:set_scale(d.baby and FOAL or 1, true)
    end
end

local function born(data)
    data.hp = data.hp or 15 + random(0, 8) + random(0, 7)
    data.colour = data.colour or COLOURS[random(#COLOURS)]
    if not data.strength then data.strength = random() < 0.04 and random(4, 5) or random(1, 3) end
    data.temper = data.temper or 0
end

-- ---- its screen: a carpet on its back, and three slots of chest for each point of strength ----
local function llama_box(e)
    local d = e.data
    local slots = 3 * (d.strength or 1)
    return {
        kind = d.chest and ("llama_" .. (d.strength or 1)) or "llama",
        size = function() return slots + 2 end, resize = function() end, pos = function() return e:get_pos() end,
        stack = function(_, list, i)
            if list == "horse" then
                if i == 2 and d.carpet then return "carpet_" .. d.carpet, 1, "" end
                return
            end
            local s = d.items and d.items[i]
            if type(s) == "table" then return s[1], s[2], s[3] end
        end,
        set_stack = function(_, list, i, name, count, meta)
            if list == "horse" then
                if i == 2 then d.carpet = carpet_colour(name) look(e) end
                return
            end
            if i < 1 or i > slots then return end
            if not d.items then
                d.items = {}
                for n = 1, 15 do d.items[n] = 0 end
            end
            d.items[i] = name and { name, count, meta or "" } or 0
        end,
    }
end
local cart_box = mcl.cart_box
function mcl.cart_box(id)
    local e = entities.get(math.tointeger(id) or id)
    if e and e.name == "mcl:llama" then
        if not e:is_alive() or not e.data.tame or e.data.baby then return nil end
        return llama_box(e)
    end
    return cart_box and cart_box(id)
end

local function draw(x0, y0, k)
    local p = mcl.llama_pictured
    if not (p and ui.draw_model_preview) then return end
    local mx = ui.get_mouse_pos()
    local yaw = 55 + math.sin(ui.get_time() * 0.6) * 25 + math.max(-35, math.min(35, (mx - (x0 + 52 * k)) / (6 * k)))
    ui.draw_model_preview(x0 + 27 * k, y0 + 19 * k, 50 * k, 50 * k, yaw, p[1], p[2], 40)
end
local function register_screen(name, columns)         -- three rows, a column for each point of strength
    local chest_slots = 3 * columns
    local slots = { { "horse", 2, 8, 36, accept = function(n) return carpet_colour(n) ~= nil end } }
    for i = 1, chest_slots do
        slots[#slots + 1] = { "main", i, 80 + ((i - 1) % columns) * 18, 18 + floor((i - 1) / columns) * 18 }
    end
    mcl.register_screen(name, {
        title = "Llama", image = "mcl_llama_gui_" .. columns .. ".png",
        tx = 8, ty = 1, h = 166, inv_y = 84, entity = true,
        lists = { horse = 2, main = chest_slots }, slots = slots, draw = draw,
    })
end
register_screen("llama", 0)
for s = 1, 5 do register_screen("llama_" .. s, s) end
local was_look = mcl.game_cmd.horse_look
function mcl.game_cmd.horse_look(model, texture)
    mcl.llama_pictured = { model, texture }
    return was_look(model, texture)
end

local function open_inventory(self, player)
    if not self.pictured then self.shown = nil look(self) end
    self.viewer = player
    mcl.tell(player, "horse_look", self.pictured[1], self.pictured[2])
    mcl.open_cart(player, self.id, llama_box(self).kind)
end

local function say(self, event)
    local x, y, z = self:get_pos()
    mcl.sound("mobs_mc_llama", { x, y + 1, z }, 0.8,
        (self.data.baby and 1.4 or 1) * (event == "hurt" and 1.2 or 0.95 + random() * 0.1))
end

local function used(player, item)
    if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end
end

local function feed(self, player, item)
    local f, d = FOOD[item], self.data
    local took = false
    if self:get_health() < d.hp then self:set_health(min(d.hp, self:get_health() + f[1])) took = true end
    if d.baby then d.baby = d.baby - f[2] took = true end
    if not d.tame and (d.temper or 0) < 100 then d.temper = min(100, (d.temper or 0) + f[3]) took = true end
    if f.love and d.tame and not d.baby and not d.love and (d.rest or 0) <= 0 then
        d.love, d.lover = LOVING, player
        took = true
        local x, y, z = self:get_pos()
        mcl.tell_all("hearts", x, y + 1.6, z)
    end
    if took then
        used(player, item)
        mcl.sound("mcl_hunger_eat", { self:get_pos() }, 0.7)
    end
end

local function clicked(self, player, item, ride)
    local d = self.data
    local input = engine.player_input and engine.player_input(player)
    local sneaking
    if mcl.mine(player) then sneaking = engine.is_sneaking and engine.is_sneaking() or (input and input.sneak)
    else sneaking = input and input.sneak end
    if sneaking then
        if d.tame and not d.baby then open_inventory(self, player) end
        return true
    end
    if self.rider then return true end
    if FOOD[item] then feed(self, player, item) return true end
    if d.baby then return true end
    if d.tame and carpet_colour(item) then
        if not d.carpet then d.carpet = carpet_colour(item) used(player, item) look(self) end
        return true
    end
    if d.tame and item == "chest" and not d.chest then
        d.chest = true used(player, item) look(self)
        mcl.sound("mcl_made_saddlebag", { self:get_pos() }, 0.8)
        return true
    end
    ride(self, player, "")
    return true
end

-- wild it bucks until it gives in; tame it still goes nowhere you tell it
local function control(self, rider, inp, dt)
    local d = self.data
    if not d.tame then
        self.tame_t = (self.tame_t or (1.2 + random() * 2.5)) - dt
        if (self.wild_t or 0) <= 0 then self.wild_t, self.wild_yaw = 0.8 + random(), random(0, 359) end
        self.wild_t = self.wild_t - dt
        if self.tame_t <= 0 then
            self.tame_t = nil
            if random(0, 29) < (d.temper or 0) then                  -- (a llama gives in far sooner than a horse)
                d.tame, d.owner = true, rider
                mcl.fire(mcl.on_tamed, rider)
                local x, y, z = self:get_pos()
                mcl.tell_all("hearts", x, y + 1.8, z)
            else
                d.temper = min(100, (d.temper or 0) + 5)
                say(self, "hurt")
                return { sneak = true, yaw = self:get_yaw() }
            end
        end
        return { forward = not d.tame, yaw = self.wild_yaw, sneak = inp.sneak }
    end
    return { yaw = self:get_yaw(), sneak = inp.sneak }
end

local function spit(self, tx, ty, tz)
    local x, y, z = self:get_pos()
    local hy = y + (self.data.baby and 0.9 or 1.6)
    local dx, dy, dz = tx - x, ty - hy, tz - z
    local far = sqrt(dx * dx + dy * dy + dz * dz)
    if far < 0.3 or far > 16 then return false end
    self:stop()
    self:look_at(tx, tz)
    local a = math.atan(dz, dx)
    ranged.shoot("mcl:llama_spit", "", { x + math.cos(a) * 0.9, hy, z + math.sin(a) * 0.9 },
        { dx, dy + far * 0.04, dz }, { speed = 18 })
    mcl.sound("mobs_mc_llama", { x, hy, z }, 1, 1.6)
    return true
end

ranged.register_projectile("mcl:llama_spit", {
    entity = { model = "mcl_ball.geo.json", texture = "mcl_llama_spit.png", hitbox = { 0.2, 0.2 }, scale = 0.6 },
    size = 0.1, gravity = 8, drag = 0.01, damage = 1, lifetime = 3,
})

-- ---- caravans: one on a lead, and the others near it fall in behind, ten in all ----
local function length(e)
    local n = 0
    while e and e.name == "mcl:llama" and n < 11 do
        n = n + 1
        e = e.ahead and entities.get(e.ahead)
    end
    return n
end
local function in_caravan(self) return type(self.data.leash) == "string" or self.ahead ~= nil end
local function caravan(self, dt)
    local d = self.data
    if d.leash or self.rider then self.ahead = nil return false end
    local x, y, z = self:get_pos()
    local front = self.ahead and entities.get(self.ahead)
    if front and (not front:is_alive() or front.behind ~= self.id or not in_caravan(front)
                  or self:distance_to(front:get_pos()) > 26) then
        if front.behind == self.id then front.behind = nil end
        front, self.ahead = nil, nil
    end
    if not front then
        self.seek = (self.seek or random()) - dt
        if self.seek > 0 then return false end
        self.seek = 1
        for _, o in ipairs(entities.in_radius(x, y, z, 9, "mcl:llama")) do
            local tail = o.behind and entities.get(o.behind)
            if o.id ~= self.id and not (tail and tail:is_alive() and tail.ahead == o.id) and in_caravan(o)
               and self.behind ~= o.id and length(o) < 10 then
                self.ahead, o.behind = o.id, self.id
                return true
            end
        end
        return false
    end
    local fx, fy, fz = front:get_pos()
    local dx, dz = fx - x, fz - z
    local flat = sqrt(dx * dx + dz * dz)
    if flat > 2 then
        local speed = min(7, (flat - 2) * 2 + 1)
        local _, vy = self:get_velocity()
        if self:is_blocked() and self:is_on_ground() then vy = 8 end
        self:stop()
        self:set_yaw(math.deg(math.atan(dz, dx)))
        self:set_velocity(dx / flat * speed, vy, dz / flat * speed)
    end
    return true
end

local function mate(self)
    local d = self.data
    local x, y, z = self:get_pos()
    for _, o in ipairs(entities.in_radius(x, y, z, 8, "mcl:llama")) do
        if o.id ~= self.id and o.data.love then
            if self:distance_to(o:get_pos()) > 2 then
                if self:path_state() ~= "following" then local ox, oy, oz = o:get_pos() self:go_to(ox, oy, oz, 2) end
                return
            end
            local fed = d.lover or o.data.lover
            d.love, o.data.love, d.rest, o.data.rest = nil, nil, REST, REST
            if fed and mcl.on_bred then mcl.fire(mcl.on_bred, fed, "mcl:llama") end
            -- a foal is as strong as one parent or less, now and then a point stronger than the stronger
            local strength = random(1, max(d.strength or 1, o.data.strength or 1))
            if random() < 0.03 then strength = strength + 1 end
            entities.spawn("mcl:llama", x, y + 0.05, z, { baby = GROWN, strength = min(5, strength),
                colour = (random(2) == 1 and d or o.data).colour })
            mcl.tell_all("hearts", x, y + 1.5, z)
            return
        end
    end
end

local function animate(self)
    local vx, _, vz = self:get_velocity()
    local v = sqrt(vx * vx + vz * vz)
    self:set_animation(v > 0.3 and "walk" or "idle", v > 0.3 and max(0.7, min(2.6, v / 3)) or 1)
end

local function step(self, dt)
    local d = self.data
    look(self)
    local fell = mcl.landed(self)
    if fell and fell > 6 then self:damage(floor((fell - 6) / 2) + 1) end
    self.quiet = (self.quiet or random() * 12) - dt
    if self.quiet <= 0 then self.quiet = 10 + random() * 14 say(self, "idle") end

    -- whoever hurt it gets spat at, once
    local g = self.grudge
    if g then
        self.cross = (self.cross or 0.6) - dt
        if self.cross <= 0 then
            self.grudge, self.cross = nil, nil
            local px, py, pz
            if type(g.who) == "string" then
                for _, p in ipairs(entities.get_players()) do if p.name == g.who then px, py, pz = p.x, p.y + 1.2, p.z end end
            elseif g.who:is_alive() then
                px, py, pz = g.who:get_pos()
                py = py + 0.6
            end
            if px then spit(self, px, py, pz) end
        end
    end
    -- wild dogs it spits at; a strong llama sends them running
    self.watch = (self.watch or random() * 3) - dt
    if self.watch <= 0 then
        self.watch = 3
        if not in_caravan(self) and not d.baby then
            local x, y, z = self:get_pos()
            for _, w in ipairs(entities.in_radius(x, y, z, 12, "mcl:wolf")) do
                if not w.data.owner then
                    local wx, wy, wz = w:get_pos()
                    if spit(self, wx, wy + 0.4, wz) and random(1, 5) <= (d.strength or 1) then
                        w.angry, w.anger, w.prey = nil, nil, nil
                        w:go_to(wx + (wx - x) * 2, wy, wz + (wz - z) * 2, 5)
                    end
                    break
                end
            end
        end
    end

    if self.flee then
        self.flee = self.flee - dt
        if self.flee <= 0 then self.flee = nil self:stop() end
        if self.flee and self:path_state() ~= "following" then self:wander(10, 4) end
    elseif caravan(self, dt) then                        -- following
    elseif d.love then
        mate(self)
    elseif d.trader and not d.tame and not d.leash and mcl.follow_trader and mcl.follow_trader(self, dt) then
    else
        self.wait = (self.wait or 0) - dt
        if self.wait <= 0 then
            self.wait = 4 + random() * 8
            if not d.leash then self:wander(8, 1.4) end
        end
    end
    animate(self)
end

local function upkeep(self, dt)
    local d = self.data
    if d.love then d.love = d.love - dt if d.love <= 0 then d.love = nil end end
    if d.rest then d.rest = d.rest - dt if d.rest <= 0 then d.rest = nil end end
    if d.baby then d.baby = d.baby - dt if d.baby <= 0 then d.baby = nil end look(self) end
    self.heal_t = (self.heal_t or 0) + dt
    if self.heal_t >= 10 then
        self.heal_t = 0
        if self:get_health() < (d.hp or 20) then self:set_health(min(d.hp or 20, self:get_health() + 1)) end
    end
end

local def = {
    hitbox = { 0.9, 1.87 }, health = 30, model = "llama.geo.json", texture = "mcl_llama_creamy_none.png",
    animations = "quadruped.animation.json", step_height = 1.0, max_drop = 3, on_step = step,
}
riding.apply(def, {
    seat_height = 1.3,
    speed = function() return 4 end, sprint_speed = function() return 4 end,
    control = control,
    animate = function(self) animate(self) end,
    can_ride = function(self) return not self.data.baby end,
})
local spawned, ridden, click, death = def.on_spawn, def.on_step, def.on_right_click, def.on_death
def.on_spawn = function(self, data)
    local x, _, z = self:get_pos()
    if type(data) == "table" then for key, v in pairs(data) do self.data[key] = v end end
    if self.data.baby == true then self.data.baby = GROWN end
    if not self.data.hp then
        -- on their own they are found in the hills and on the savanna plateaus
        if type(data) ~= "table" and not mcl.placing and rawget(_G, "biome_at") then
            local b = biome_at(floor(x), floor(z))
            if not (b:find("^mountains") or b == "mountain" or b:find("^savanna_plateau")) then self:remove() return end
        end
        born(self.data)
        self:set_health(self.data.hp)
    end
    spawned(self, data)
    look(self)
end
def.on_save = function(self) self.data.now = self:get_health() end
def.on_step = function(self, dt)
    if not self.data.hp then born(self.data) end
    if self.data.now then self:set_health(self.data.now) self.data.now = nil end
    upkeep(self, dt)
    if self.rider then look(self) end
    ridden(self, dt)
end
def.on_right_click = function(self, player, item) return clicked(self, player, item or "", click) end
def.on_punch = function(self, who)
    mcl.hurt_by(self, who)
    say(self, "hurt")
    if not self.rider and not self.data.tame then self.flee = 1 self:stop() end
end
def.on_death = function(self, ...)
    say(self, "death")
    local x, y, z = self:get_pos()
    local d = self.data
    local function drop(name, n) if n > 0 then engine.drop_item(name, n, x, y + 0.6, z) end end
    if not d.baby then drop("leather", random(0, 2)) end
    if d.carpet then drop("carpet_" .. d.carpet, 1) end
    if d.chest then
        drop("chest", 1)
        for i = 1, 15 do
            local s = d.items and d.items[i]
            if type(s) == "table" then drop((s[3] or "") ~= "" and (s[1] .. "|" .. s[3]) or s[1], s[2]) end
        end
    end
    return death(self, ...)
end
entities.register("mcl:llama", def)

entities.register_spawn({ name = "mcl:llama", on = { "grass", "stone" }, min_light = 9, sky = true, when = "day",
    category = "creature", chance = 0.08, group = { 4, 6 }, max_nearby = 6 })
mcl.summonable.llama = 1
-- (1.14) "trader_llama": a llama wearing a trader's cloth
entities.register("mcl:trader_llama", {
    hitbox = { 0.9, 1.87 }, health = 30, model = "llama.geo.json", texture = "mcl_llama_creamy_trader.png",
    on_step = function(self)
        local x, y, z = self:get_pos()
        local d = { trader = self.data.trader or true, tame = self.data.tame }
        self:remove()
        entities.spawn("mcl:llama", x, y, z, d)
    end,
})
mcl.add_spawn_egg("llama", "Llama")

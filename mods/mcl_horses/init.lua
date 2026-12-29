-- 1.6, the Horse Update: horses, donkeys, mules, skeleton and zombie horses, horse armour, leads and name tags.
local riding = require("riding")
local loot = require("loot")
local floor, sqrt, random, min, max, abs = math.floor, math.sqrt, math.random, math.min, math.max, math.abs

mcl.item("lead", "Lead")
mcl.shaped("lead", 2, { "ss ", "sb ", "  s" }, { s = "string", b = "slime_ball" })
mcl.item("name_tag", "Name Tag")
local ARMOUR = { leather_horse_armor = { "leather", 3 }, iron_horse_armor = { "iron", 5 }, golden_horse_armor = { "gold", 7 }, diamond_horse_armor = { "diamond", 11 } }
for name, a in pairs(ARMOUR) do
    mcl.item(name, (a[1]:gsub("^%l", string.upper)) .. " Horse Armor")
    mcl.stack_size[name] = 1
end
mcl.creative_add("Tools", { "lead", "name_tag" })
mcl.shaped("leather_horse_armor", 1, { "l l", "lll", "l l" }, { l = "leather" })     -- (1.14: the one you can make)
mcl.creative_add("Combat", { "leather_horse_armor", "iron_horse_armor", "golden_horse_armor", "diamond_horse_armor" })

-- found, never made (name tags only in dungeons and mineshafts)
for _, list in ipairs({ "dungeon", "mineshaft", "fortress", "temple", "smithy" }) do
    local id = "mcl:chests/" .. list
    for _, e in ipairs({ { "iron_horse_armor", 5 }, { "golden_horse_armor", 3 }, { "diamond_horse_armor", 2 } }) do
        loot.add_entry(id, { item = e[1], weight = e[2] })
    end
    if list == "dungeon" or list == "mineshaft" then loot.add_entry(id, { item = "name_tag", weight = 10 }) end
end

-- ---- the animals ----
local COLOURS = { "white", "creamy", "chestnut", "brown", "black", "gray", "darkbrown" }
local KINDS = {
    horse          = { label = "Horse",          size = 1.1,  voice = "horse",  seat = 1.32 },
    donkey         = { label = "Donkey",         size = 0.87, voice = "donkey", seat = 0.98, chest = true },
    mule           = { label = "Mule",           size = 0.93, voice = "donkey", seat = 1.08, chest = true },
    skeleton_horse = { label = "Skeleton Horse", size = 1.1,  voice = "skeleton", seat = 1.32, undead = true },
    zombie_horse   = { label = "Zombie Horse",   size = 1.1,  voice = "zombie", seat = 1.32, undead = true },
}
local function kind_of(e) return e and e.name and e.name:match("^mcl:(.+)$") end
function mcl.is_horse(e) return KINDS[kind_of(e) or ""] ~= nil end

-- what each is fed: health given back, seconds a foal grows, temper (how ready it is to be tamed)
local FOOD = { sugar = { 1, 30, 3 }, wheat = { 2, 20, 3 }, apple = { 3, 60, 3 }, bread = { 7, 180, 3 },
               golden_carrot = { 4, 60, 5, love = true }, golden_apple = { 10, 240, 10, love = true },
               enchanted_golden_apple = { 10, 240, 10, love = true }, hay_bale = { 20, 180, 0 } }
local GROWN, LOVING, REST, FOAL = 1200, 30, 300, 0.5

local function say(self, event)
    local k = KINDS[kind_of(self)]
    local list = mcl.mob_sound_names(k.voice, event)
    if #list > 0 then
        local x, y, z = self:get_pos()
        mcl.sound(list[random(#list)], { x, y + 1, z }, 1, (self.data.baby and 1.4 or 1) * (0.95 + random() * 0.1))
    end
end

-- its own numbers (Minecraft's): health 15-30, speed 4.9-14.6 blocks a second, jumps of 1 to 5 blocks
local function third() return (random() + random() + random()) / 3 end
local function born(kind, data)
    data.hp = data.hp or (kind == "horse" or kind == "mule") and 15 + random(0, 8) + random(0, 7) or nil
    data.hp = data.hp or 15 + random(0, 8) + random(0, 7)
    data.speed = data.speed or ((kind == "donkey" or kind == "mule") and 7.5 or 4.86 + third() * 9.7)
    data.leap = data.leap or ((kind == "donkey" or kind == "mule") and 0.5 or 0.4 + third() * 0.6)
    if kind == "horse" then
        data.colour = data.colour or COLOURS[random(#COLOURS)]
        data.marks = data.marks or random(0, 4)
    end
    data.temper = data.temper or 0
end
-- how high a jump of that strength goes, and the speed it takes to get there (gravity 24)
local function jump_speed(strength)
    local h = -0.1817 * strength ^ 3 + 3.69 * strength ^ 2 + 2.128 * strength - 0.344
    return sqrt(48 * max(0.6, h + 0.15))
end

local function look(self)
    local k, d = kind_of(self), self.data
    local model = (k == "donkey" or k == "mule") and (d.chest and "mcl_donkey_chest" or "mcl_donkey") or "mcl_horse"
    if d.saddle then model = model .. "_saddled" end
    local texture = k == "horse" and ("mcl_horse_" .. (d.colour or "brown") .. "_" .. (d.marks or 0) .. "_"
        .. (d.armor and ARMOUR[d.armor] and ARMOUR[d.armor][1] or "none")) or ("mcl_" .. k)
    local key = model .. texture .. (d.baby and "b" or "")
    if key ~= self.shown then
        self.shown = key
        self:set_model(model .. ".geo.json", texture .. ".png")
        self.pictured = { model .. ".geo.json", texture .. ".png" }
        if self.viewer then mcl.tell(self.viewer, "horse_look", self.pictured[1], self.pictured[2]) end
        local size = k and KINDS[k].size * (d.baby and FOAL or 1) or 1
        self:set_scale(size, true)
    end
end

local function tell_rider(self)
    local who = self.rider
    if who then
        mcl.tell(who, "mount_hud", floor(self:get_health() + 0.5), self.data.hp or 20, self.data.saddle and 1 or 0)
        self.told = who
    end
end

-- ---- the rider ----
-- Not yet tame: it goes where it likes until it throws you off, or gives in. Tame without a saddle: it stands.
local function control(self, rider, inp, dt)
    local d = self.data
    if not d.tame then
        self.tame_t = (self.tame_t or (1.2 + random() * 2.5)) - dt
        if (self.wild_t or 0) <= 0 then self.wild_t, self.wild_yaw = 0.8 + random(), random(0, 359) end
        self.wild_t = self.wild_t - dt
        if self.tame_t <= 0 then
            self.tame_t = nil
            if random(0, 99) < (d.temper or 0) then
                d.tame, d.owner = true, rider
                mcl.fire(mcl.on_tamed, rider)
                local x, y, z = self:get_pos()
                mcl.tell_all("hearts", x, y + 1.6, z)
            else
                d.temper = min(100, (d.temper or 0) + 5)
                say(self, "hurt")
                return { sneak = true, yaw = self:get_yaw() }             -- thrown off
            end
        end
        return { forward = not d.tame, yaw = self.wild_yaw, sneak = inp.sneak }
    end
    if not d.saddle then return { yaw = self:get_yaw(), sneak = inp.sneak } end
    return inp
end

-- hold jump to gather yourself, let go to leap
local function jumper(self, inp, dt)
    if not self.data.saddle or not self.data.tame then self.charge = 0 return end
    if inp.jump then self.charge = min(1, (self.charge or 0) + dt / 0.8) return end
    local charge = self.charge or 0
    self.charge = 0
    if charge > 0 and self:is_on_ground() then
        mcl.sound("mobs_mc_horse_jump", { self:get_pos() }, 0.8)
        return jump_speed(attributes.of(self).get("jump_strength", self.data.leap or 0.7)) * (0.55 + 0.45 * charge)
    end
end

local function die_drops(self)
    local x, y, z = self:get_pos()
    local d = self.data
    local function drop(name, n) if n > 0 then engine.drop_item(name, n, x, y + 0.6, z) end end
    local k = kind_of(self)
    if not d.baby then
        local more = random(0, self.looting or 0)
        if k == "skeleton_horse" then drop("bone", random(0, 2) + more)
        elseif k == "zombie_horse" then drop("rotten_flesh", random(0, 2) + more)
        else drop("leather", random(0, 2) + more) end
    end
    if d.saddle then drop("saddle", 1) end
    if d.armor then drop((d.armor_meta or "") ~= "" and (d.armor .. "|" .. d.armor_meta) or d.armor, 1) end
    if d.chest then
        drop("chest", 1)
        for i = 1, 15 do
            local s = d.items and d.items[i]
            if type(s) == "table" then drop((s[3] or "") ~= "" and (s[1] .. "|" .. s[3]) or s[1], s[2]) end
        end
    end
end

-- ---- their inventory: saddle, armour, and a donkey's or mule's chest ----
local function screen_kind(e)
    local k = kind_of(e)
    local c = e.data.chest and "_chest" or ""
    return (k == "donkey" or k == "mule") and (k .. c) or "horse"
end
local function horse_box(e)
    local d = e.data
    local function special(i) if i == 1 then return d.saddle and "saddle" end return d.armor, d.armor_meta end
    return {
        kind = screen_kind(e),
        size = function() return 17 end, resize = function() end, pos = function() return e:get_pos() end,
        stack = function(_, list, i)
            if list == "horse" then
                local n, meta = special(i)
                if n then return n, 1, meta or "" end
                return
            end
            local s = d.items and d.items[i]
            if type(s) == "table" then return s[1], s[2], s[3] end
        end,
        set_stack = function(_, list, i, name, count, meta)
            if list == "horse" then
                if i == 1 then d.saddle = name == "saddle" or nil
                else
                    d.armor = name and ARMOUR[name] and name or nil
                    d.armor_meta = d.armor and meta ~= "" and meta or nil
                end
                look(e)
                tell_rider(e)
                return
            end
            if i < 1 or i > 15 then return end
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
    if e and mcl.is_horse(e) then
        if not e:is_alive() or not e.data.tame or e.data.baby then return nil end
        return horse_box(e)
    end
    return cart_box and cart_box(id)
end

local pictured                                  -- { model, texture } of the horse whose screen this is
function mcl.game_cmd.horse_look(model, texture) pictured = { model, texture } end

-- (1.13) the horse's shape: the new one, or the one it had before. Each player picks what THEY see.
local SHAPES = { "horse", "horse_saddled", "donkey", "donkey_saddled", "donkey_chest", "donkey_chest_saddled" }
local shape, shape_wait = "new", 0
local function use_shape(v)
    shape = v == "classic" and "classic" or "new"
    if not engine.set_model_replacement then return end
    for _, n in ipairs(SHAPES) do
        engine.set_model_replacement("mcl_" .. n .. ".geo.json", shape == "classic" and ("mcl_classic_" .. n .. ".geo.json") or nil)
    end
    if not engine.set_texture_replacement then return end       -- the classic horse has its own sheets
    local function swap(n)
        engine.set_texture_replacement("mcl_" .. n .. ".png", shape == "classic" and ("mcl_classic_" .. n .. ".png") or nil)
    end
    swap("skeleton_horse")
    swap("zombie_horse")
    for _, c in ipairs(COLOURS) do
        for m = 0, 4 do
            for _, a in ipairs({ "none", "leather", "iron", "gold", "diamond" }) do swap("horse_" .. c .. "_" .. m .. "_" .. a) end
        end
    end
end
if engine.get_ui_setting then use_shape(engine.get_ui_setting("mcl_horse_model")) end
local before_shape = on_update
function on_update(dt, ...)                     -- (the Options screen changes the setting)
    shape_wait = shape_wait - dt
    if shape_wait <= 0 and engine.get_ui_setting then
        shape_wait = 0.5
        local v = engine.get_ui_setting("mcl_horse_model") == "classic" and "classic" or "new"
        if v ~= shape then use_shape(v) end
    end
    if before_shape then return before_shape(dt, ...) end
end
chat.register_command("horsemodel", "/horsemodel new|classic", "Which horse shape you see")
local previous_chat = on_chat_command
function on_chat_command(text, ...)
    local word = text:match("^/?horsemodel%s*(%a*)%s*$")
    if word then
        word = word:lower()
        if word == "" then word = shape == "classic" and "new" or "classic" end      -- on its own: swap
        if word ~= "new" and word ~= "classic" then mcl.warn("/horsemodel new|classic") return true end
        if engine.set_ui_setting then engine.set_ui_setting("mcl_horse_model", word) end
        use_shape(word)
        mcl.warn("Horses now use the " .. word .. " model")
        return true
    end
    if previous_chat then return previous_chat(text, ...) end
    return false
end
local function draw_horse(x0, y0, k)            -- it turns slowly in the dark box, and follows the mouse left and right
    if not (pictured and ui.draw_model_preview) then return end
    local mx = ui.get_mouse_pos()
    local yaw = 55 + math.sin(ui.get_time() * 0.6) * 25 + math.max(-35, math.min(35, (mx - (x0 + 52 * k)) / (6 * k)))
    local model = shape == "classic" and pictured[1]:gsub("^mcl_(horse)", "mcl_classic_%1"):gsub("^mcl_(donkey)", "mcl_classic_%1") or pictured[1]
    local skin = pictured[2]
    if shape == "classic" then skin = skin:gsub("^mcl_(horse_)", "mcl_classic_%1"):gsub("^mcl_(%a+_horse%.png)$", "mcl_classic_%1") end
    ui.draw_model_preview(x0 + 27 * k, y0 + 19 * k, 50 * k, 50 * k, yaw, model, skin, 44)
end

local function register_screen(name, title, picture, has_armour, has_chest)
    local slots = { { "horse", 1, 8, 18, accept = function(n) return n == "saddle" end } }
    if has_armour then slots[#slots + 1] = { "horse", 2, 8, 36, accept = function(n) return ARMOUR[n] ~= nil end } end
    if has_chest then
        for row = 0, 2 do
            for col = 0, 4 do slots[#slots + 1] = { "main", row * 5 + col + 1, 80 + col * 18, 18 + row * 18 } end
        end
    end
    mcl.register_screen(name, {
        title = title, image = "mcl_horse_gui_" .. picture .. ".png", tx = 8, ty = 1, h = 166, inv_y = 84, entity = true,
        lists = { horse = 2, main = has_chest and 15 or 0 }, slots = slots,
        draw = function(x0, y0, k) draw_horse(x0, y0, k) end,
    })
end
register_screen("horse", "Horse", "horse", true, false)
register_screen("donkey", "Donkey", "mule", false, false)
register_screen("donkey_chest", "Donkey", "mule_chest", false, true)
register_screen("mule", "Mule", "mule", false, false)
register_screen("mule_chest", "Mule", "mule_chest", false, true)

local function open_inventory(self, player)
    if not self.pictured then self.shown = nil; look(self) end
    self.viewer = player
    mcl.tell(player, "horse_look", self.pictured[1], self.pictured[2])
    mcl.open_cart(player, self.id, screen_kind(self))
end

mcl.open_horse = open_inventory                 -- (self, player): its screen, with its picture

-- ---- what right-clicking one does ----
local function used(player, item)
    if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end
end
local function feed(self, player, item)
    local f, d = FOOD[item], self.data
    if not f or KINDS[kind_of(self)].undead then return false end
    local took = false
    if self:get_health() < d.hp then self:set_health(min(d.hp, self:get_health() + f[1])); took = true end
    if d.baby then d.baby = d.baby - f[2]; took = true end
    if not d.tame and f[3] > 0 and (d.temper or 0) < 100 then d.temper = min(100, (d.temper or 0) + f[3]); took = true end
    if f.love and d.tame and not d.baby and not d.love and (d.rest or 0) <= 0 and kind_of(self) ~= "mule" then
        d.love, d.lover = LOVING, player
        took = true
        local x, y, z = self:get_pos()
        mcl.tell_all("hearts", x, y + 1.3, z)
    end
    if took then
        used(player, item)
        mcl.sound("mcl_hunger_eat", { self:get_pos() }, 0.7)
        tell_rider(self)
    end
    return true
end

local function clicked(self, player, item, ride)
    local d, k = self.data, kind_of(self)
    local input = engine.player_input and engine.player_input(player)
    local sneaking
    if mcl.mine(player) then sneaking = engine.is_sneaking and engine.is_sneaking() or (input and input.sneak)
    else sneaking = input and input.sneak end
    if sneaking then
        if d.tame and not d.baby then open_inventory(self, player) end
        return true
    end
    if self.rider then return true end
    if FOOD[item] and feed(self, player, item) then return true end
    if d.baby then return true end
    if d.tame then
        if item == "saddle" and not d.saddle then d.saddle = true; used(player, item); look(self)
            mcl.sound("mcl_armor_equip_leather", { self:get_pos() }, 0.8)
            return true
        end
        if ARMOUR[item] and k == "horse" then
            if not d.armor then
                d.armor = item
                d.armor_meta = mcl.held_meta_of and mcl.held_meta_of(player, item) or nil
                used(player, item); look(self); mcl.sound("mcl_armor_equip_iron", { self:get_pos() }, 0.8) end
            return true
        end
        if item == "chest" and KINDS[k].chest and not d.chest then
            d.chest = true; used(player, item); look(self)
            mcl.sound("mcl_made_saddlebag", { self:get_pos() }, 0.8)
            return true
        end
    elseif item == "saddle" or ARMOUR[item] or item == "chest" then
        say(self, "hurt")                       -- it won't have it
        return true
    end
    ride(self, player, "")
    return true
end

-- ---- breeding ----
local CHILD = { ["horse horse"] = "horse", ["donkey donkey"] = "donkey", ["donkey horse"] = "mule" }
local function mate(self)
    local d, k = self.data, kind_of(self)
    local x, y, z = self:get_pos()
    for _, other in ipairs({ "mcl:horse", "mcl:donkey" }) do
        for _, o in ipairs(entities.in_radius(x, y, z, 8, other)) do
            local pair = { k, kind_of(o) }
            table.sort(pair)
            local child = o.id ~= self.id and o.data.love and CHILD[pair[1] .. " " .. pair[2]]
            if child then
                if self:distance_to(o:get_pos()) > 2 then
                    local ox, oy, oz = o:get_pos()
                    if self:path_state() ~= "following" then self:go_to(ox, oy, oz, 2) end
                    return
                end
                local fed = d.lover or o.data.lover
                d.love, o.data.love, d.rest, o.data.rest = nil, nil, REST, REST
                if fed and mcl.on_bred then mcl.fire(mcl.on_bred, fed, "mcl:" .. child) end     -- (1.16: the young one's kind)
                -- the foal takes after both, and a little after nobody
                local roll = { hp = 15 + random(0, 8) + random(0, 7), speed = 4.86 + third() * 9.7, leap = 0.4 + third() * 0.6 }
                local data = { baby = GROWN }
                for key, v in pairs(roll) do data[key] = ((d[key] or v) + (o.data[key] or v) + v) / 3 end
                data.hp = floor(data.hp + 0.5)
                if child == "horse" then
                    data.colour = (random(2) == 1 and d or o.data).colour
                    data.marks = (random(2) == 1 and d or o.data).marks
                end
                entities.spawn("mcl:" .. child, x, y + 0.05, z, data)
                mcl.tell_all("hearts", x, y + 1.3, z)
                return
            end
        end
    end
end

local function animate(self)
    local vx, _, vz = self:get_velocity()
    local v = sqrt(vx * vx + vz * vz)
    self:set_animation(v > 0.3 and "walk" or "idle", v > 0.3 and max(0.7, min(2.6, v / 3.5)) or 1)
end

-- Depth Strider: less held back in water
local function wading(self)
    local m = self.data.armor and self.data.armor_meta
    local level = m and enchantments.read(m).depth_strider or 0
    if level == 0 then return 1 end
    local x, y, z = self:get_pos()
    local n = engine.get_block_name(floor(x), floor(y + 0.2), floor(z))
    return (n == "water" or n == "flowing_water") and 1 + 0.32 * min(3, level) or 1
end
local function land(self)                        -- a long fall hurts it, and whoever is on it, half as much
    local fell = mcl.landed(self)
    if fell and fell > 6 then
        local n = floor((fell - 6) / 2) + 1
        if self.rider then entities.damage_player(self.rider, n, "You fell from a high place") end
        local soft = self.data.armor and self.data.armor_meta and enchantments.read(self.data.armor_meta) or {}
        local points = min(20, (soft.protection or 0) + 3 * (soft.feather_falling or 0))
        self:damage(n * (1 - points * 0.04))
    end
end

local function step(self, dt)                    -- when nobody is on it
    local d = self.data
    if self.told then
        if not riding._active[self.told] then mcl.tell(self.told, "mount_hud", -1, 0, 0) end
        self.told = nil
    end
    look(self)
    land(self)
    self.quiet = (self.quiet or random() * 12) - dt
    if self.quiet <= 0 then self.quiet = 10 + random() * 14; say(self, "idle") end
    if self.flee then
        self.flee = self.flee - dt
        if self.flee <= 0 then self.flee = nil; self:stop() end
        if self.flee and self:path_state() ~= "following" then self:wander(10, 6) end
    elseif d.love then
        mate(self)
    else
        self.wait = (self.wait or 0) - dt
        if self.wait <= 0 then
            self.wait = 4 + random() * 8
            if not d.leash_post then self:wander(8, 1.6) end
        end
    end
    animate(self)
end

-- A living horse can drown: 15 seconds of breath with its head under, then 2 a second. Respiration on its armour
-- stretches both, as in Minecraft (level III: four times as long). The undead ones never need air.
local BREATH = 15
local function breathe(self, k, dt)
    if k.undead then return end
    local x, y, z = self:get_pos()
    local hx, hy, hz = floor(x), floor(y + 1.55 * k.size * (self.data.baby and 0.45 or 0.85)), floor(z)
    local n = engine.get_block_name(hx, hy, hz)
    if not (n == "water" or n == "flowing_water" or engine.is_waterlogged(hx, hy, hz)) then
        self.air = min(BREATH, (self.air or BREATH) + dt * 4)
        return
    end
    local m = self.data.armor and self.data.armor_meta
    self.air = (self.air or BREATH) - dt / (1 + (m and enchantments.read(m).respiration or 0))
    if self.air <= -1 then
        self.air = 0
        self:damage(2, "drown")
        if self.rider then tell_rider(self) end
    end
end

local function upkeep(self, dt)                  -- ridden or not
    local d = self.data
    if d.love then d.love = d.love - dt; if d.love <= 0 then d.love = nil end end
    if d.rest then d.rest = d.rest - dt; if d.rest <= 0 then d.rest = nil end end
    if d.baby then d.baby = d.baby - dt; if d.baby <= 0 then d.baby = nil end; look(self) end
    self.heal_t = (self.heal_t or 0) + dt
    if self.heal_t >= 10 then
        self.heal_t = 0
        if self:get_health() < (d.hp or 20) then self:set_health(min(d.hp or 20, self:get_health() + 1)); tell_rider(self) end
    end
end

for name, k in pairs(KINDS) do
    local def = {
        hitbox = { 1.35 * k.size, 1.55 * k.size }, health = 30, model = "mcl_horse.geo.json",
        texture = name == "horse" and "mcl_horse_brown_0_none.png" or ("mcl_" .. name .. ".png"),
        animations = "quadruped.animation.json", step_height = 1.0, max_drop = 3,
        on_step = step,
    }
    riding.apply(def, {
        seat_height = k.seat,
        speed = function(self) return self.data.tame and attributes.of(self).get("movement_speed", self.data.speed or 8) * wading(self) or 5 end,
        sprint_speed = function(self) return self.data.tame and attributes.of(self).get("movement_speed", self.data.speed or 8) * wading(self) or 5 end,
        control = control, jumper = jumper,
        animate = function(self) animate(self) end,
        can_ride = function(self) return not self.data.baby end,
    })
    def.sinks = KINDS[name].undead or nil                -- (1.13) the undead ones walk along the bottom, ridden or not
    local spawned, ridden, click, death = def.on_spawn, def.on_step, def.on_right_click, def.on_death
    def.on_spawn = function(self, data)
        local x, y, z = self:get_pos()
        if type(data) == "table" then for key, v in pairs(data) do self.data[key] = v end end
        if self.data.baby == true then self.data.baby = GROWN end
        if not self.data.hp then                      -- a new one (a saved one has its numbers already)
            -- out on their own they belong to the plains
            if type(data) ~= "table" and not mcl.placing and rawget(_G, "biome_at")
               and not (biome_at(floor(x), floor(z)):find("plains$") and biome_at(floor(x), floor(z)) ~= "snowy_plains"
                   or biome_at(floor(x), floor(z)):find("^savanna")) then self:remove() return end
            born(name, self.data)
            self:set_health(self.data.hp)
        end
        spawned(self, data)
        look(self)
    end
    def.on_save = function(self) self.data.now = self:get_health() end          -- (self.data is kept by itself)
    def.on_step = function(self, dt)
        if not self.data.hp then born(name, self.data) end
        if self.data.now then self:set_health(self.data.now); self.data.now = nil end
        upkeep(self, dt)
        breathe(self, k, dt)
        if not self:is_alive() then return end
        if self.rider then
            land(self)
            if self.told ~= self.rider then tell_rider(self) end
        end
        ridden(self, dt)
    end
    def.on_right_click = function(self, player, item) return clicked(self, player, item or "", click) end
    def.on_punch = function(self, who)
        say(self, "hurt")
        if not self.rider then self.flee = 3; self:stop() end
        self.hit_at = true
    end
    def.on_death = function(self, ...)
        say(self, "death")
        die_drops(self)
        if self.rider then mcl.tell(self.rider, "mount_hud", -1, 0, 0) end
        return death(self, ...)
    end
    entities.register("mcl:" .. name, def)
    mcl.summonable[name] = 1
end

-- (1.14) and what is enchanted on it works for the horse
local function enchants(e)
    local m = e.data.armor and e.data.armor_meta
    return m and enchantments.read(m) or {}
end
local blasts, clock = {}, 0
if explosions and explosions.on_explode then
    explosions.on_explode(function(c) blasts[#blasts + 1] = { c.x, c.y, c.z, c.power * 2, clock } end)
end
do
    local tick = on_update
    function on_update(dt, ...)
        clock = clock + (dt or 0)
        while blasts[1] and clock - blasts[1][5] > 0.2 do table.remove(blasts, 1) end
        if tick then return tick(dt, ...) end
    end
end
local SHOOTERS = { skeleton = true, pillager = true, illusioner = true }
-- how much of a blow the enchantments turn aside (as on a player: 4 in 100 for each point, 80 at most)
local function guarded(e, attacker)
    local ench = enchants(e)
    local x, y, z = e:get_pos()
    local points = ench.protection or 0
    if mcl.is_alight and mcl.is_alight(e.id) then points = points + 2 * (ench.fire_protection or 0) end
    for _, b in ipairs(blasts) do
        if (x - b[1]) ^ 2 + (y - b[2]) ^ 2 + (z - b[3]) ^ 2 < b[4] * b[4] then
            points = points + 2 * (ench.blast_protection or 0)
            break
        end
    end
    if SHOOTERS[attacker or ""] then points = points + 2 * (ench.projectile_protection or 0) end
    return min(20, points) * 0.04, ench
end
local damage_hook = on_entity_hurt
function on_entity_hurt(id, kind, damage, attacker, ...)
    local e = entities.get(id)
    if e and mcl.is_horse(e) and e:is_alive() then
        local a = e.data.armor and ARMOUR[e.data.armor]
        if a and attacker == "drown" then                    -- (the metal is no help, Protection is)
            e:set_health(min(e.data.hp or 30, e:get_health() + damage * min(20, enchants(e).protection or 0) * 0.04))
        elseif a then
            local turned, ench = guarded(e, attacker)
            local saved = 1 - (1 - a[2] * 0.04) * (1 - turned)
            e:set_health(min(e.data.hp or 30, e:get_health() + damage * saved))
            local thorns = ench.thorns or 0
            if thorns > 0 and type(attacker) == "string" and attacker ~= "" and not SHOOTERS[attacker]
               and random() < 0.15 * thorns then
                entities.damage_player(attacker, random(1, 4), "You were pricked to death")
            end
        end
        tell_rider(e)
    end
    if damage_hook then return damage_hook(id, kind, damage, attacker, ...) end
end

entities.register_spawn({ name = "mcl:horse", on = { "grass" }, min_light = 9, sky = true, when = "day",
    category = "creature", chance = 0.3, group = { 2, 6 }, max_nearby = 8 })
entities.register_spawn({ name = "mcl:donkey", on = { "grass" }, min_light = 9, sky = true, when = "day",
    category = "creature", chance = 0.06, group = { 1, 3 }, max_nearby = 4 })

-- ---- the rider's screen: its health, and the jump gauge ----
function mcl.game_cmd.mount_hud(hp, top, saddled)
    if hp < 0 then mcl.mount_hud = nil return end
    local was = mcl.mount_hud
    mcl.mount_hud = { hp = hp, max = top, saddled = saddled == 1, charge = was and was.charge or 0 }
end
local hud_update = on_update
function on_update(dt, ...)
    local h = mcl.mount_hud
    if h then
        if ui and ui.is_key_down and h.saddled and not engine.is_inventory_open() and ui.keys and ui.is_key_down(ui.keys.SPACE) then
            h.charge = min(1, h.charge + dt / 0.8)
        else h.charge = 0 end
        if not mcl.playing() then mcl.mount_hud = nil end
    end
    if hud_update then return hud_update(dt, ...) end
end

-- ---- leads: walk an animal with one, or tie it to a fence ----
local LEASHABLE = { cow = true, pig = true, sheep = true, chicken = true, mooshroom = true, wolf = true, ocelot = true,
                    squid = true, iron_golem = true, snow_golem = true }
for name in pairs(KINDS) do LEASHABLE[name] = true end
mcl.leashable = LEASHABLE                        -- (1.11: llamas add themselves)
local leashed, ropes, knots = {}, {}, {}        -- mob id -> true; mob id -> pieces of rope; "x,y,z" -> knot

local function fence(name) return name:find("fence") ~= nil and name:find("gate") == nil end
local function key(p) return p[1] .. "," .. p[2] .. "," .. p[3] end
local function player_at(name)
    for _, p in ipairs(entities.get_players()) do if p.name == name then return p end end
end
local function held_by(name)
    local out = {}
    for id in pairs(leashed) do
        local e = entities.get(id)
        if e and e:is_alive() and e.data.leash == name then out[#out + 1] = e end
    end
    return out
end
local told_leading = {}
local function tell_leading(name)
    local n = #held_by(name)
    if told_leading[name] ~= n then told_leading[name] = n; mcl.tell(name, "leading", n) end
end

local function unrope(id)
    for _, seg in ipairs(ropes[id] or {}) do if seg:is_alive() then seg:remove() end end
    ropes[id] = nil
end
local function unleash(e, give)
    local was = e.data.leash
    e.data.leash = nil
    leashed[e.id] = nil
    unrope(e.id)
    if was then mcl.sound("mcl_made_lead_break", { e:get_pos() }, 0.8) end
    if type(was) == "string" then tell_leading(was) end
    if give then
        local x, y, z = e:get_pos()
        engine.drop_item("lead", 1, x, y + 0.6, z)
    end
end

local function make(kind, x, y, z)
    mcl.roping = true
    local e = entities.spawn(kind, x, y, z)
    mcl.roping = nil
    return e
end
local function piece_def(model, texture, box)
    return { hitbox = box, health = 1, model = model, texture = texture, gravity = false, collides = false,
             knockback = false, solid = false,
             on_spawn = function(self) if not mcl.roping then self:remove() end end }       -- (never left over from a save)
end
local rope_def = piece_def("mcl_rope.geo.json", "mcl_rope.png", { 0.02, 0.02 })
rope_def.on_punch = function() return true end
entities.register("mcl:lead_rope", rope_def)

local knot_def = piece_def("mcl_knot.geo.json", "mcl_lead_knot.png", { 0.4, 0.5 })
local function tied_at(k)
    local out = {}
    for id in pairs(leashed) do
        local e = entities.get(id)
        if e and type(e.data.leash) == "table" and key(e.data.leash) == k then out[#out + 1] = e end
    end
    return out
end
knot_def.on_punch = function(self)
    for _, e in ipairs(tied_at(self.post or "")) do unleash(e, true) end
    self:remove()
    return true
end
knot_def.on_right_click = function(self, player)
    for _, e in ipairs(tied_at(self.post or "")) do e.data.leash = player end
    tell_leading(player)
    self:remove()
    return true
end
entities.register("mcl:lead_knot", knot_def)

function mcl.world_cmd.tie(who, x, y, z)
    if not mcl.near(who, x + 0.5, y + 0.5, z + 0.5, 8) or not fence(engine.get_block_name(x, y, z)) then return end
    local mine = held_by(who)
    for _, e in ipairs(mine) do e.data.leash = { x, y, z }; e:stop() end
    if #mine > 0 then mcl.sound("mcl_made_lead_tie", { x + 0.5, y + 0.5, z + 0.5 }, 0.8) end
    if #mine > 0 then mcl.sound("mcl_armor_equip_leather", { x + 0.5, y + 0.5, z + 0.5 }, 0.7) end
    tell_leading(who)
end
local leading = 0                                            -- (this screen) how many you have on leads
function mcl.game_cmd.leading(n) leading = n end
local tie_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if leading > 0 and not repeat_click and fence(block) then
        mcl.ask_world("tie", x, y, z)
        engine.swing_hand()
        return true
    end
    if tie_click then return tie_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

local function follow(e, dt)
    local d = e.data
    local x, y, z = e:get_pos()
    local tx, ty, tz, reach
    if type(d.leash) == "string" then
        local p = player_at(d.leash)
        if not p then return unleash(e, true) end
        tx, ty, tz, reach = p.x, p.y + 1.0, p.z, 3
    else
        local bx, by, bz = d.leash[1], d.leash[2], d.leash[3]
        local block = engine.get_block_name(bx, by, bz)
        if block ~= "air" and not fence(block) or block == "air" and engine.get_block_name(bx, by - 1, bz) ~= "air" then
            return unleash(e, true)                          -- (air over air: not loaded yet)
        end
        tx, ty, tz, reach = bx + 0.5, by + 0.55, bz + 0.5, 4
        local k = key(d.leash)
        if not knots[k] or not knots[k]:is_alive() then
            knots[k] = make("mcl:lead_knot", bx + 0.5, by + 0.3, bz + 0.5)
            if knots[k] then knots[k].post = k end
        end
    end
    local dx, dy, dz = tx - x, ty - (y + 0.7), tz - z
    local far = sqrt(dx * dx + dy * dy + dz * dz)
    if far > 10 then return unleash(e, true) end
    local flat = sqrt(dx * dx + dz * dz)
    if flat > reach and not e.rider then
        local speed = min(7, (flat - reach) * 2 + 1)
        local _, vy = e:get_velocity()
        if e:is_blocked() and e:is_on_ground() then vy = 8 end
        e:stop()
        e:set_yaw(math.deg(math.atan(dz, dx)))
        e:set_velocity(dx / flat * speed, vy, dz / flat * speed)
    end
    -- the rope itself: short pieces from its neck to the hand or the knot, hanging a little
    local size = e.data.baby and 0.5 or 1
    local ax, ay, az = x, y + 0.7 * size, z
    local lx, ly, lz = tx - ax, ty - ay, tz - az
    local length = sqrt(lx * lx + ly * ly + lz * lz)
    local n = max(1, min(22, math.ceil(length / 0.46)))
    local list = ropes[e.id] or {}
    ropes[e.id] = list
    local sag = 0.3 * max(0, 1 - length / 8)
    local function at(t) return ax + lx * t, ay + ly * t - math.sin(math.pi * t) * sag, az + lz * t end
    for i = 1, n do
        local px, py, pz = at((i - 1) / n)
        local qx, qy, qz = at(i / n)
        local seg = list[i]
        if not seg or not seg:is_alive() then seg = make("mcl:lead_rope", px, py, pz); list[i] = seg end
        if seg then
            local sx, sy, sz = qx - px, qy - py, qz - pz
            seg:set_pos((px + qx) / 2, (py + qy) / 2, (pz + qz) / 2)
            seg:set_yaw(math.deg(math.atan(sz, sx)))
            seg:set_rotation(math.deg(math.atan(sy, sqrt(sx * sx + sz * sz))), 0)
            seg:set_scale(max(0.3, min(1.3, sqrt(sx * sx + sy * sy + sz * sz) / 0.48)))
        end
    end
    for i = #list, n + 1, -1 do
        if list[i]:is_alive() then list[i]:remove() end
        list[i] = nil
    end
end

-- ---- name tags: name one at an anvil, then use it on a creature ----
local UNNAMEABLE = { ender_dragon = true }
local tag_name = {}                                          -- player -> the name on the tag in their hand
function mcl.world_cmd.tag_name(who, name) tag_name[who] = tostring(name or ""):sub(1, 40) end
local function show_name(e)
    local n = e.data.name
    if not n or e.named == n then return end
    e.named = n
    e:set_nametag(n)
    e:set_persistent(true)
    if n == "Dinnerbone" or n == "Grumm" then e:set_rotation(0, 180) elseif e.flipped then e:set_rotation(0, 0) end
    e.flipped = n == "Dinnerbone" or n == "Grumm"
end

local function handle(e, kind, player, item)
    if item == "lead" or type(e.data.leash) == "string" then
        if e.data.leash == player then
            unleash(e, true)
            return true
        end
        if item == "lead" and LEASHABLE[kind] and not e.data.leash then
            e.data.leash = player
            leashed[e.id] = true
            mcl.sound("mcl_made_lead_tie", { e:get_pos() }, 0.8)
            used(player, "lead")
            tell_leading(player)
            return true
        end
    end
    if item == "name_tag" and not UNNAMEABLE[kind] then
        local n = tag_name[player]
        if n and n ~= "" and e.data.name ~= n then
            e.data.name = n
            show_name(e)
            used(player, "name_tag")
        end
        return true
    end
    return false
end

local hooked
local function hook_all()
    hooked = true
    for name, def in pairs(entities._defs or {}) do
        local kind = tostring(name):match("^mcl:(.+)$")
        if kind and def.model and kind ~= "lead_rope" and kind ~= "lead_knot" and not kind:find("minecart") and kind ~= "boat" then
            local click, step_, death = def.on_right_click, def.on_step, def.on_death
            local living = LEASHABLE[kind] or step_ ~= nil
            if living then
                def.on_right_click = function(self, player, item, ...)
                    if handle(self, kind, player, item or "") then return true end
                    if click then return click(self, player, item, ...) end
                end
                def.on_step = function(self, dt)
                    if step_ then step_(self, dt) end
                    if not self:is_alive() then return end
                    show_name(self)
                    if self.data.leash then leashed[self.id] = true; follow(self, dt) end
                end
                def.on_death = function(self, ...)
                    if self.data.leash then unleash(self, true) end
                    if death then return death(self, ...) end
                end
            end
        end
    end
end

local told_tag, since = nil, 0
local lead_update = on_update
function on_update(dt, ...)
    if not hooked and mcl.playing() then hook_all() end
    if mcl.playing() then
        since = since + dt
        local name = hotbar.get_slot(hotbar.get_active_slot()) == "name_tag"
            and tools.read_data(hotbar.get_slot_meta(hotbar.get_active_slot()) or "").name or ""
        if name ~= told_tag or since > 5 and name ~= "" then told_tag, since = name, 0; mcl.ask_world("tag_name", name) end
        if mcl.authority() then
            for k, knot in pairs(knots) do
                if not knot:is_alive() then knots[k] = nil
                elseif #tied_at(k) == 0 then knot:remove(); knots[k] = nil end
            end
            for id in pairs(ropes) do
                local e = entities.get(id)
                if not e or not e:is_alive() or not e.data.leash then unrope(id) end
            end
        end
    else
        leashed, ropes, knots, told_leading, leading, told_tag = {}, {}, {}, {}, 0, nil
    end
    if lead_update then return lead_update(dt, ...) end
end

-- a saddled pig's health shows too
if events and events.on then
    events.on("riding:mount", function(e)
        local m = e.mob
        if m and m.name == "mcl:pig" then mcl.tell(e.player, "mount_hud", floor(m:get_health() + 0.5), 10, 0) end
    end)
    events.on("riding:dismount", function(e)
        if e.mob and e.mob.name == "mcl:pig" then mcl.tell(e.player, "mount_hud", -1, 0, 0) end
    end)
end

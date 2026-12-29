-- 1.16 Nether Update: piglins (and bartering), hoglins, zoglins, striders; zombie pigmen become zombified piglins.
local floor, random, sqrt = math.floor, math.random, math.sqrt
local loot = loot or require("loot")
local NETHER = "mcl:nether"

local function get(x, y, z) return engine.get_block_name(floor(x), floor(y), floor(z)) end
local function say(self, sound, volume) local x, y, z = self:get_pos() mcl.sound(sound, { x, y + 1, z }, volume or 1) end
local function away(self, x, z, speed)                    -- off, away from x, z
    local sx, sy, sz = self:get_pos()
    local dx, dz = sx - x, sz - z
    local l = math.max(0.1, sqrt(dx * dx + dz * dz))
    if not self:go_to(sx + dx / l * 8, sy, sz + dz / l * 8, speed) then self:walk_to(sx + dx / l * 8, sz + dz / l * 8, speed, 1) end
end
local function chase(self, x, y, z, speed)
    if not self:go_to(x, y, z, speed) then self:walk_to(x, z, speed, 1) end
end
local function near_block(x, y, z, r, names)
    x, y, z = floor(x), floor(y), floor(z)
    for dy = -1, 2 do for dx = -r, r do for dz = -r, r do
        local n = engine.get_block_name(x + dx, y + dy, z + dz)
        if names[n] then return x + dx + 0.5, y + dy, z + dz + 0.5 end
    end end end
end
local function wander(self, dt, far)
    self.wait = (self.wait or random() * 4) - dt
    if self.wait <= 0 and self:path_state() ~= "following" then self.wait = 3 + random() * 6 self:wander(far or 8, 1) end
end
local function zombifies(self, dt, into)                  -- out of the Nether, they turn
    if self.data.immune or self:get_dimension() == NETHER then self.turning = nil return false end
    self.turning = (self.turning or 0) + dt
    if self.turning < 15 then return false end
    local x, y, z = self:get_pos()
    local baby = self.data.baby
    self:remove()
    entities.spawn(into, x, y, z, { baby = baby and true or nil })
    mcl.sound("mobs_mc_zombiepig_death", { x, y, z }, 0.8, 0.7)
    return true
end

-- ---- who wears gold (their own games say), and what angers a piglin ----
local gilded, told = {}, nil
function mcl.world_cmd.gold_worn(who, on) gilded[who] = on == true or nil end
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not mcl.playing() or (engine.is_server and engine.is_server()) or not mcl.armor or not mcl.armor.slot then return end
    local on = false
    for i = 1, 4 do
        local s = mcl.armor.slot(i).get()
        if s and s.name:find("^gold_") then on = true end
    end
    if on ~= told then told = on; mcl.ask_world("gold_worn", on) end
end
local function anger_near(who, x, y, z, range)
    for _, e in ipairs(entities.in_radius(x, y, z, range or 16, "mcl:piglin")) do
        if not e.data.baby and e:distance_to(x, y, z) <= (range or 16) then e.anger, e.foe = 30, who end
    end
end
mcl.piglin_anger = anger_near
local GUARDED = { gold_block = true, gold_ore = true, nether_gold_ore = true, gilded_blackstone = true, chest = true,
                  trapped_chest = true, barrel = true, ender_chest = true }
function mcl.world_cmd.piglin_anger(who)
    for _, p in ipairs(entities.get_players()) do
        if p.name == who then anger_near(who, p.x, p.y, p.z) end
    end
end
local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    if GUARDED[block] and mcl.authority() and player and player ~= "" and not mcl.player_creative(player) then
        anger_near(player, x + 0.5, y, z + 0.5)
    end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end
local previous_click = on_right_click_block
function on_right_click_block(x, y, z, name, held, sneaking, repeat_click, ...)
    if (name:find("chest") or name == "barrel" or name:find("shulker")) and not sneaking and not repeat_click then
        mcl.ask_world("piglin_anger")
    end
    if previous_click then return previous_click(x, y, z, name, held, sneaking, repeat_click, ...) end
    return false
end

-- ---------------------------------------------------------------------------
-- Bartering: a gold ingot for one of these (Minecraft 1.16's table, by weight)
-- ---------------------------------------------------------------------------
local BARTER = {
    { "enchanted_book", 5, 1, 1, "soul_speed" }, { "iron_boots", 8, 1, 1, "soul_speed" },
    { "potion_fire_resistance_splash", 8 }, { "potion_fire_resistance", 8 }, { "potion_water", 10 },
    { "iron_nugget", 10, 10, 36 }, { "ender_pearl", 10, 2, 4 }, { "string", 20, 3, 9 }, { "quartz", 20, 5, 12 },
    { "obsidian", 40 }, { "crying_obsidian", 40, 1, 3 }, { "fire_charge", 40 }, { "leather", 40, 2, 4 },
    { "soul_sand", 40, 2, 8 }, { "nether_brick", 40, 2, 8 }, { "spectral_arrow", 40, 6, 12 }, { "gravel", 40, 8, 16 },
    { "blackstone", 40, 8, 16 },
}
mcl.barter_table = BARTER
function mcl.barter_roll()                                 -- -> item (with its data after |), count
    local total = 0
    for _, e in ipairs(BARTER) do total = total + e[2] end
    local roll = random(total)
    for _, e in ipairs(BARTER) do
        roll = roll - e[2]
        if roll <= 0 then
            local item = e[1]
            if e[5] then item = item .. "|" .. enchantments.with("", e[5], random(1, 3)) end
            return item, random(e[3] or 1, e[4] or e[3] or 1)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Piglins
-- ---------------------------------------------------------------------------
local SOUL = { soul_fire = true, soul_torch = true, soul_torch_wall = true, soul_lantern = true,
               soul_lantern_hanging = true, soul_campfire = true }
local ADMIRE = 6
local function hold(self) self:set_held_item(self.admiring and "gold_ingot" or self.data.baby and "" or self.data.weapon or "") end
local function admire(self)
    self.admiring = ADMIRE
    self:stop()
    hold(self)
    say(self, "mcl_made_piglin_admire")
end
local function throw(self, item, count)
    local x, y, z = self:get_pos()
    local yaw = math.rad(self:get_yaw() or 0)
    engine.drop_item(item, count, x + math.cos(yaw), y + 1.1, z + math.sin(yaw))
end

entities.register("mcl:piglin", {
    hitbox = { 0.6, 1.95 }, health = 16, despawn = true, model = "piglin.geo.json", texture = "mcl_piglin.png",
    animations = "piglin.animation.json", bone_names = { head = "head", body = "body", arm_right = "arm0", arm_left = "arm1",
        leg_right = "leg0", leg_left = "leg1" }, hand_bone = "arm0",
    drops = {},
    on_spawn = function(self, data)
        local d = self.data
        if data and data.baby then d.baby = true end
        if data and data.weapon then d.weapon = data.weapon end
        if d.baby == nil then d.baby = random() < 0.1 and true or false end
        if d.weapon == nil then d.weapon = random() < 0.5 and "crossbow" or "gold_sword" end
        if d.armor == nil then
            d.armor = {}
            for i, part in ipairs({ "helmet", "chestplate", "leggings", "boots" }) do
                if not d.baby and random() < 0.05 then d.armor[i] = "gold_" .. part end
            end
        end
        for i, slot in ipairs({ "head", "chest", "legs", "feet" }) do
            if d.armor[i] then self:set_worn(slot, mcl.armor.picture(d.armor[i])) end
        end
        if d.baby then self:set_scale(0.5) self:set_hitbox_scale(0.5) end
        self.anger, self.cooldown = 0, 0
        hold(self)
    end,
    on_punch = function(self, player)
        say(self, "mcl_made_piglin_hurt")
        local x, y, z = self:get_pos()
        self.admiring = nil
        hold(self)
        anger_near(player, x, y, z)
        if not self.data.baby then self.anger, self.foe = 30, player end
    end,
    on_death = function(self)
        say(self, "mcl_made_piglin_death")
        local x, y, z = self:get_pos()
        if not self.data.baby and self.data.weapon and random() < 0.085 then engine.drop_item(self.data.weapon, 1, x, y + 0.5, z) end
    end,
    on_right_click = function(self, player, item)
        if item ~= "gold_ingot" then return false end
        if self.data.baby or self.admiring or self.anger > 0 then return true end
        if not mcl.player_creative(player) then mcl.tell(player, "use_held", "gold_ingot") end
        self.trader = player
        admire(self)
        return true
    end,
    on_step = function(self, dt)
        if zombifies(self, dt, "mcl:zombie_pigman") then return end
        local x, y, z = self:get_pos()
        self.cooldown = math.max(0, self.cooldown - dt)
        self.anger = math.max(0, self.anger - dt)
        self.quiet = (self.quiet or random() * 10) - dt
        if self.quiet <= 0 then self.quiet = 8 + random() * 12 say(self, "mcl_made_piglin_idle", 0.7) end

        if self.admiring then                               -- turning the ingot over in its hands
            self.admiring = self.admiring - dt
            self:set_animation("admire")
            if self.admiring <= 0 then
                self.admiring = nil
                hold(self)
                local item, count = mcl.barter_roll()
                throw(self, item, count)
                if self.trader and mcl.on_barter then mcl.on_barter(self.trader, self, item) end
                self.trader = nil
            end
            return
        end

        -- what they keep away from
        self.scan = (self.scan or random()) - dt
        if self.scan <= 0 then
            self.scan = 1
            local bx, _, bz = near_block(x, y, z, 5, SOUL)
            if not bx then
                for _, e in ipairs(entities.in_radius(x, y, z, 6)) do
                    if e.name == "mcl:zombie_pigman" or e.name == "mcl:zoglin" then
                        local ex, _, ez = e:get_pos()
                        bx, bz = ex, ez
                        break
                    end
                end
            end
            self.dread = bx and { bx, bz } or nil
            -- gold lying about is theirs for the taking
            if not self.data.baby and self.anger <= 0 then
                for _, it in ipairs(entities.items_near(x, y, z, 6)) do
                    local name = it.item:match("^[^|]+")
                    if name == "gold_ingot" or name:find("^gold_") or name == "clock" then
                        self.lure = it
                        break
                    end
                end
            end
        end
        if self.dread then
            if self:path_state() ~= "following" then away(self, self.dread[1], self.dread[2], 4) end
            self:set_animation("walk")
            return
        end
        if self.lure then
            local it = self.lure
            if self:distance_to(it.x, it.y, it.z) < 1.2 then
                local got = entities.take_item(it.id)
                self.lure = nil
                if got == "gold_ingot" then admire(self) end
            else
                chase(self, it.x, it.y, it.z, 2.4)
                if self:distance_to(it.x, it.y, it.z) > 12 then self.lure = nil end
            end
            self:set_animation("walk")
            return
        end

        if self.data.baby then
            if self:get_attached() then self:set_animation("idle") return end
            -- up to three young piglins pile up on a young hoglin and ride about on it
            if random() < dt / 8 then
                for _, h in ipairs(entities.in_radius(x, y, z, 2.5, "mcl:hoglin")) do
                    if h.data.baby and (h.riders or 0) < 3 then
                        h.riders = (h.riders or 0) + 1
                        self:attach_to(h, 0, 0.3 + 0.5 * h.riders, 0, true)
                        return
                    end
                end
            end
            wander(self, dt)
            self:set_animation(self:path_state() == "following" and "walk" or "idle")
            return
        end

        -- a player without gold on, or one who has angered it; a wither skeleton; now and then a hoglin
        local tx, ty, tz, foe, mob
        local name, px, py, pz = entities.nearest_player(x, y, z, 16)
        if self.anger > 0 and self.foe then
            for _, p in ipairs(entities.get_players()) do
                if p.name == self.foe and self:distance_to(p.x, p.y, p.z) < 32 then foe, tx, ty, tz = p.name, p.x, p.y, p.z end
            end
        end
        if not foe and name and not gilded[name] and not mcl.player_creative(name)
           and entities.line_of_sight(x, y + 1.6, z, px, py + 1.2, pz) then foe, tx, ty, tz = name, px, py, pz end
        if not foe then
            for _, e in ipairs(entities.in_radius(x, y, z, 12, "mcl:wither_skeleton")) do mob = e break end
            if not mob and self.hunting then
                for _, e in ipairs(entities.in_radius(x, y, z, 12, "mcl:hoglin")) do
                    if not e.data.baby then mob = e break end
                end
            end
            if not mob then self.hunting = random() < dt / 120 or (self.hunting and random() > dt / 20) or nil end
            if mob then tx, ty, tz = mob:get_pos() end
        end
        if not tx then
            if self.dancing then
                self.dancing = self.dancing - dt
                if self.dancing <= 0 then self.dancing = nil end
                self:stop()
                self:set_animation("dance")
                return
            end
            wander(self, dt)
            self:set_animation(self:path_state() == "following" and "walk" or "idle")
            return
        end
        local far = self:distance_to(tx, ty, tz)
        self:look_at(tx, tz)
        local bow = self.data.weapon == "crossbow"
        if bow and far < 10 and far > 2 and entities.line_of_sight(x, y + 1.6, z, tx, ty + 1, tz) then
            self:stop()
            self:set_animation("aim")
            if self.cooldown <= 0 then
                self.cooldown = 2.2
                local dx, dy, dz = tx - x, ty + 1.1 - (y + 1.5), tz - z
                local l = math.max(0.1, sqrt(dx * dx + dy * dy + dz * dz))
                ranged.shoot("mcl:arrow", "piglin", { x + dx / l, y + 1.5, z + dz / l }, { dx / l, dy / l + 0.03, dz / l },
                    { speed = 24, damage = 4, spread = 3, owner_id = self.id })
                mcl.sound("mcl_made_crossbow_shoot", { x, y + 1.5, z }, 0.8)
            end
        elseif far < 1.7 then
            self:stop()
            self:set_animation("attack")
            if self.cooldown <= 0 then
                self.cooldown = 1.2
                if foe then entities.damage_player(foe, 8, "A piglin got you", self.id)
                elseif mob then
                    mob:damage(8)
                    if not mob:is_alive() and mob.name == "mcl:hoglin" then self.dancing, self.hunting = 6, nil end
                end
            end
        else
            chase(self, tx, ty, tz, 3.4)
            self:set_animation("walk_hostile")
        end
    end,
})

-- ---------------------------------------------------------------------------
-- Hoglins and zoglins
-- ---------------------------------------------------------------------------
local HATED = { warped_fungus = true, nether_portal = true, respawn_anchor = true, respawn_anchor_1 = true,
                respawn_anchor_2 = true, respawn_anchor_3 = true, respawn_anchor_4 = true }
local function gore(self, foe, mob, damage)
    local x, _, z = self:get_pos()
    self:set_animation("attack")
    self.swing = 0.5
    say(self, "mcl_made_hoglin_attack")
    local amount = self.data.baby and 1 or damage
    if foe then
        entities.damage_player(foe.name, amount, "A hoglin got you", self.id)
        if engine.push_player and not self.data.baby then
            local dx, dz = foe.x - x, foe.z - z
            local l = math.max(0.1, sqrt(dx * dx + dz * dz))
            engine.push_player(foe.name, dx / l * 6, 8, dz / l * 6)          -- up and away
        end
    else
        mob:damage(amount)
    end
end
local function tusker(self, dt, speed, find)
    local x, y, z = self:get_pos()
    self.cooldown = math.max(0, (self.cooldown or 0) - dt)
    self.swing = math.max(0, (self.swing or 0) - dt)
    self.quiet = (self.quiet or random() * 10) - dt
    if self.quiet <= 0 then self.quiet = 8 + random() * 12 say(self, "mcl_made_hoglin_idle", 0.7) end
    local foe, mob = find(x, y, z)
    local tx, ty, tz
    if foe then tx, ty, tz = foe.x, foe.y, foe.z elseif mob then tx, ty, tz = mob:get_pos() end
    if not tx then
        wander(self, dt)
        if self.swing <= 0 then self:set_animation(self:path_state() == "following" and "walk" or "idle") end
        return
    end
    if self:distance_to(tx, ty, tz) < (self.data.baby and 1.2 or 2.1) then
        self:stop()
        self:look_at(tx, tz)
        if self.cooldown <= 0 then self.cooldown = 2 gore(self, foe, mob, random(3, 8)) end
    else
        chase(self, tx, ty, tz, speed)
        if self.swing <= 0 then self:set_animation("walk") end
    end
end
local function player_near(x, y, z, range)
    local best, far = nil, range
    for _, p in ipairs(entities.get_players()) do
        local d = sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2)
        if d < far and not mcl.player_creative(p.name) and entities.line_of_sight(x, y + 1, z, p.x, p.y + 1.2, p.z) then best, far = p, d end
    end
    return best
end
local function sized(self)
    local k = self.data.baby and 0.5 or 1
    self:set_scale(k)
    self:set_hitbox_scale(k)
end

local hoglin = {
    hitbox = { 1.39, 1.4 }, health = 40, despawn = true, model = "hoglin.geo.json", texture = "mcl_hoglin.png",
    animations = "hoglin.animation.json", drops = { { "porkchop", 2, 4 }, { "leather", 0, 1 } },
    on_spawn = function(self, data)
        if data and data.immune then self.data.immune = true end
        if self.data.baby == nil and not (data and data.baby) and random() < 0.2 and not mcl.placing then self.data.baby = 1200 end
        sized(self)
    end,
    on_punch = function(self, player) say(self, "mcl_made_hoglin_hurt") self.foe, self.anger = player, 20 end,
    on_death = function(self) say(self, "mcl_made_hoglin_death") end,
    on_step = function(self, dt)
        if zombifies(self, dt, "mcl:zoglin") then return end
        local x, y, z = self:get_pos()
        self.scan = (self.scan or random()) - dt
        if self.scan <= 0 then
            self.scan = 1.5
            local bx, _, bz = near_block(x, y, z, 7, HATED)
            self.dread = bx and { bx, bz } or nil
        end
        if self.dread then
            if self:path_state() ~= "following" then away(self, self.dread[1], self.dread[2], 3.5) end
            self:set_animation("walk")
            return
        end
        self.anger = math.max(0, (self.anger or 0) - dt)
        tusker(self, dt, self.data.baby and 4 or 3, function(hx, hy, hz)
            if self.data.baby and self.anger <= 0 then return nil end
            return player_near(hx, hy, hz, 14)
        end)
    end,
}
mcl.breeding.setup("mcl:hoglin", hoglin, { food = { crimson_fungus = true }, look = sized,
    animate = function(self) self:set_animation(self:path_state() == "following" and "walk" or "idle") end })
entities.register("mcl:hoglin", hoglin)

local SPARED = { ["mcl:creeper"] = true, ["mcl:ghast"] = true, ["mcl:zoglin"] = true, ["__item"] = true, ["mcl:boat"] = true,
                 ["mcl:minecart"] = true, ["mcl:armor_stand"] = true, ["mcl:framed"] = true, ["mcl:painting"] = true }
entities.register("mcl:zoglin", {
    hitbox = { 1.39, 1.4 }, health = 40, despawn = true, model = "hoglin.geo.json", texture = "mcl_zoglin.png",
    animations = "hoglin.animation.json", drops = { { "rotten_flesh", 1, 3 } },
    on_spawn = function(self, data) if data and data.baby then self.data.baby = true end sized(self) end,
    on_punch = function(self) say(self, "mcl_made_hoglin_hurt", 0.9) end,
    on_death = function(self) say(self, "mcl_made_hoglin_death") end,
    on_step = function(self, dt)
        tusker(self, dt, 3.2, function(x, y, z)
            local foe = player_near(x, y, z, 14)
            if foe then return foe end
            for _, e in ipairs(entities.in_radius(x, y, z, 10)) do
                if e.id ~= self.id and not SPARED[e.name] and e.get_health and (e:get_health() or 0) > 0
                   and not e.name:find("minecart") then return nil, e end
            end
        end)
    end,
})

-- ---------------------------------------------------------------------------
-- Striders: at home on lava, miserable off it
-- ---------------------------------------------------------------------------
local function on_lava(self)
    local x, y, z = self:get_pos()
    return get(x, y - 0.3, z):find("lava") ~= nil or get(x, y + 0.2, z):find("lava") ~= nil
end
local function look(self)
    local tex = self.cold and "mcl_strider_cold" or "mcl_strider"
    if riding.saddled(self) then tex = tex .. "_saddled" end
    local key = tex .. (self.data.baby and "b" or "")
    if key ~= self.looks then
        self.looks = key
        self:set_model("strider.geo.json", tex .. ".png")
        sized(self)
    end
end
local strider = {
    hitbox = { 0.9, 1.7 }, health = 20, despawn = true, float_depth = 0.1, model = "strider.geo.json", texture = "mcl_strider.png",
    animations = "strider.animation.json", drops = { { "string", 2, 5 } },
    on_punch = function(self) say(self, "mcl_made_strider_hurt") self.flee = 4 end,
    on_death = function(self)
        say(self, "mcl_made_strider_death")
        if riding.saddled(self) then local x, y, z = self:get_pos() engine.drop_item("saddle", 1, x, y + 0.5, z) end
    end,
    on_step = function(self, dt)
        local x, y, z = self:get_pos()
        local lava = on_lava(self)
        self.cold = not lava
        look(self)
        -- water and rain hurt them
        self.wet = (self.wet or 0) - dt
        if self.wet <= 0 then
            self.wet = 0.5
            if get(x, y + 0.2, z):find("water") or get(x, y + 1.2, z):find("water")
               or (mcl.raining_at and mcl.raining_at(x, y + 2, z)) then self:damage(1) end
            if not self:is_alive() then return end
        end
        if self.rider then
            local vx, _, vz = self:get_velocity()
            self:set_animation(not lava and "shiver" or (vx * vx + vz * vz > 0.1) and "walk" or "idle")
            return
        end
        self.wait = (self.wait or 0) - dt
        if self.flee then self.flee = self.flee - dt if self.flee <= 0 then self.flee = nil end end
        if self.wait <= 0 then
            self.wait = 2 + random() * 4
            self.heading = random() < 0.7 and random() * 6.283 or nil
            if lava and random() < 0.1 then say(self, "mcl_made_strider_idle", 0.7) end
        end
        if self.heading or self.flee then
            local a = self.heading or 0
            local ax, az = x + math.cos(a) * 3, z + math.sin(a) * 3
            -- on lava it keeps to lava; off it, it makes for some
            if lava and not get(ax, y - 0.3, az):find("lava") and not self.flee then self.heading = a + 2.5
            else self:walk_to(ax, az, lava and 1.6 or 0.8, 1) end
            self:set_animation(lava and "walk" or "shiver")
        else
            self:stop()
            self:set_animation(lava and "idle" or "shiver")
        end
    end,
}
mcl.breeding.setup("mcl:strider", strider, { food = { warped_fungus = true }, tempt = { warped_fungus_on_a_stick = true },
    look = function(self) self.looks = nil look(self) end })
local held_by = {}
function mcl.world_cmd.holding_fungus(who, on) held_by[who] = on == true or nil end
function mcl.world_cmd.strider_boost(who) if held_by[who] then held_by[who] = "boost" end end
function mcl.game_cmd.wear_fungus(uses)
    local slot = hotbar.get_active_slot()
    if hotbar.get_slot(slot) == "warped_fungus_on_a_stick" and not engine.is_creative() then
        tools.wear(slot, uses)
        if hotbar.get_slot(slot) ~= "warped_fungus_on_a_stick" then hotbar.set_slot(slot, "fishing_rod", 1) end
    end
end
riding.apply(strider, { saddle = "saddle", can_ride = function(_, _, held) return held ~= "saddle" end, seat_height = 1.6,
    speed = function(self) return on_lava(self) and 4.2 or 1.7 end,
    sprint_speed = function(self) return on_lava(self) and 6.5 or 2.6 end, jump = 0,
    control = function(self, rider, inp, dt)
        local state = held_by[rider]
        if not state then return { yaw = self:get_yaw() or 0, sneak = inp.sneak, forward = false } end
        if state == "boost" then held_by[rider], self.boost = true, 3 mcl.tell(rider, "wear_fungus", 1) end
        self.boost = math.max(0, (self.boost or 0) - (dt or 0))
        return { yaw = inp.yaw, sneak = inp.sneak, forward = true, sprint = self.boost > 0 }
    end,
    animate = function() end })
entities.register("mcl:strider", strider)

local stick_told, was_down = nil, false
local tick = on_update
function on_update(dt, ...)
    if tick then tick(dt, ...) end
    if not mcl.playing() or (engine.is_server and engine.is_server()) then return end
    local holding = hotbar.get_slot(hotbar.get_active_slot()) == "warped_fungus_on_a_stick"
    if holding ~= stick_told then stick_told = holding; mcl.ask_world("holding_fungus", holding) end
    local down = holding and ui and ui.is_mouse_down and ui.is_mouse_down(1) or false
    if down and not was_down then mcl.ask_world("strider_boost") end
    was_down = down
end

-- striders appear out on the lava (the engine's own spawning only puts creatures on solid ground)
local since = 0
local spawn_tick = on_update
function on_update(dt, ...)
    if spawn_tick then spawn_tick(dt, ...) end
    if not mcl.authority() then return end
    since = since + (dt or 0)
    if since < 4 then return end
    since = 0
    if engine.get_shared("gamerule.doMobSpawning") == "false" then return end
    for _, p in ipairs(entities.get_players()) do
        dimensions.run_in(engine.get_player_dimension and engine.get_player_dimension(p.name) or dimensions.current(), function()
            if dimensions.current() ~= NETHER or #entities.in_radius(p.x, p.y, p.z, 64, "mcl:strider") >= 4 then return end
            local a, r = random() * 6.283, random(16, 40)
            local x, z = floor(p.x + math.cos(a) * r), floor(p.z + math.sin(a) * r)
            for y = 40, 20, -1 do
                if get(x, y, z):find("lava") and get(x, y + 1, z) == "air" and get(x, y + 2, z) == "air" then
                    mcl.placing = true
                    local s = entities.spawn("mcl:strider", x + 0.5, y + 0.9, z + 0.5)
                    mcl.placing = nil
                    if s then
                        local roll = random()
                        if roll < 0.1 then                          -- ridden by a zombified piglin, saddled
                            riding.set_saddle(s, true)
                            local pig = entities.spawn("mcl:zombie_pigman", x + 0.5, y + 2.6, z + 0.5)
                            if pig then pig:attach_to(s, 0, 1.5, 0, true) end
                        elseif roll < 0.2 then                      -- or carrying its young
                            local young = entities.spawn("mcl:strider", x + 0.5, y + 2.6, z + 0.5, { baby = true })
                            if young then young:attach_to(s, 0, 1.6, 0, true) end
                        end
                    end
                    return
                end
            end
        end)
    end
end

-- ---- where the others appear ----
local function biome(x, z) return mcl.nether_biome and mcl.nether_biome(floor(x), floor(z)) or "nether_wastes" end
entities.register_spawn({ name = "mcl:piglin", on = { "netherrack", "crimson_nylium" }, max_light = 15, when = "any",
    chance = 0.12, group = { 2, 4 }, max_nearby = 6, dimensions = { NETHER },
    can_spawn = function(x, _, z) local b = biome(x, z) return b == "nether_wastes" or b == "crimson_forest" end })
entities.register_spawn({ name = "mcl:hoglin", on = { "crimson_nylium" }, max_light = 15, when = "any",
    chance = 0.15, group = { 2, 3 }, max_nearby = 5, dimensions = { NETHER } })

-- ---- zombie pigmen are zombified piglins now (the same creature to a saved world) ----
do
    local def = entities._defs and entities._defs["mcl:zombie_pigman"]
    if def then
        def.model, def.texture, def.animations = "piglin.geo.json", "mcl_zombified_piglin.png", "piglin.animation.json"
        local spawned = def.on_spawn
        def.on_spawn = function(self, data)
            if spawned then spawned(self, data) end
            self:set_held_item("gold_sword")
        end
    end
end
mcl.add_spawn_egg("piglin", "Piglin")
mcl.add_spawn_egg("hoglin", "Hoglin")
mcl.add_spawn_egg("strider", "Strider")
mcl.add_spawn_egg("zoglin", "Zoglin")
mcl.summonable.piglin, mcl.summonable.hoglin, mcl.summonable.strider, mcl.summonable.zoglin = 1, 1, 1, 1
mcl.summonable.zombified_piglin = 1

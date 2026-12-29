-- Parrots (1.12). They live in the jungle, fly a little and perch a lot. Seeds tame one; a cookie kills it. A tame one
-- follows you or sits as you tell it, rides on your shoulder, copies the noises of monsters nearby, and dances when a
-- jukebox plays.
local accessories = require("accessories")
local floor, random, min, max = math.floor, math.random, math.min, math.max
local sqrt = math.sqrt

local COLOURS = { "red", "blue", "green", "cyan", "gray" }
local SEEDS = { wheat_seeds = true, melon_seeds = true, pumpkin_seeds = true, beetroot_seeds = true }
local MIMIC = { "blaze", "cave_spider", "creeper", "drowned", "phantom", "elder_guardian", "endermite", "evoker", "ghast", "guardian", "husk",
                "illusioner", "magma_cube", "shulker", "silverfish", "skeleton", "slime", "spider", "stray", "vex",
                "vindicator", "witch", "wither_skeleton", "zombie", "zombie_villager", "ender_dragon", "wither" }

local function player_at(name)
    for _, p in ipairs(entities.get_players()) do if p.name == name then return p end end
end
local function sounds(kind, event)
    return mcl.mob_sound_names(kind, event)
end
local function say(self, event, pitch)
    local list = sounds("parrot", event)
    if #list == 0 then return end
    local x, y, z = self:get_pos()
    mcl.sound(list[random(#list)], { x, y + 0.4, z }, 0.7, (pitch or 1) * (0.95 + random() * 0.1))
end

-- it copies a monster it can hear, in its own high voice
local function mimic(self)
    local x, y, z = self:get_pos()
    local found = {}
    for _, kind in ipairs(MIMIC) do
        if entities.in_radius(x, y, z, 20, "mcl:" .. kind)[1] then found[#found + 1] = kind end
    end
    if #found == 0 then return false end
    local kind = found[random(#found)]
    local list = sounds(kind, "idle")
    if #list == 0 and kind == "husk" then list = sounds("zombie", "idle") end
    if #list == 0 and kind == "stray" then list = sounds("skeleton", "idle") end
    if #list == 0 then return false end
    mcl.sound(list[random(#list)], { x, y + 0.4, z }, 0.7, 1.7 + random() * 0.15)
    return true
end

local function look(self)
    local d = self.data
    if self.shown ~= d.colour then
        self.shown = d.colour
        self:set_model("parrot.geo.json", "mcl_parrot_" .. d.colour .. ".png")
    end
end
local function pose(self, what)
    if self.doing ~= what then self.doing = what; self:set_animation(what) end
end

-- solid ground to stand on, with room above
local function perch(x, y, z)
    for dy = 3, -6, -1 do
        local by = floor(y) + dy
        local under = engine.get_block_name(x, by - 1, z)
        if under ~= "air" and under ~= "water" and under ~= "flowing_water" and under ~= "lava" and under ~= "flowing_lava"
           and engine.get_block_name(x, by, z) == "air" then return by end
    end
end

-- wings: straight at the spot, over what is in the way
local function fly(self, tx, ty, tz, speed)
    local x, y, z = self:get_pos()
    local dx, dy, dz = tx - x, ty - y, tz - z
    local flat = sqrt(dx * dx + dz * dz)
    if flat < 0.25 and math.abs(dy) < 0.25 then self:set_velocity(0, 0, 0) return true end
    if flat > 1 then dy = dy + min(1.5, flat * 0.3) end                  -- (up and over, then down on to it)
    local far = sqrt(dx * dx + dy * dy + dz * dz)
    if far < 0.01 then self:set_velocity(0, 0, 0) return true end
    local v = min(speed, far * 3)
    local vx, vy, vz = dx / far * v, dy / far * v, dz / far * v
    if engine.is_opaque(floor(x + vx * 0.2), floor(y + 0.2), floor(z + vz * 0.2)) then vx, vz, vy = 0, speed, 0 end
    self:set_velocity(vx, vy, vz)
    if flat > 0.3 then self:set_yaw(math.deg(math.atan(dz, dx))) end
    return false
end

-- a jukebox playing within earshot of a dancer (the host keeps where the discs are)
mcl.juke_spots = mcl.juke_spots or {}
local juke = mcl.world_cmd.juke
function mcl.world_cmd.juke(who, x, y, z, disc, ...)
    juke(who, x, y, z, disc, ...)
    local key = x .. "," .. y .. "," .. z
    local d = engine.get_storage("mcl:juke:" .. key) or ""
    mcl.juke_spots[key] = d ~= "" and { x + 0.5, y, z + 0.5, os.time() + 190 } or nil
end
local function music(x, y, z)
    for key, s in pairs(mcl.juke_spots) do
        if os.time() > s[4] or (engine.get_storage("mcl:juke:" .. key) or "") == "" then mcl.juke_spots[key] = nil
        elseif (s[1] - x) ^ 2 + (s[2] - y) ^ 2 + (s[3] - z) ^ 2 < 16 then return true end
    end
    return false
end

local function somewhere(self)
    local x, y, z = self:get_pos()
    -- now and then it makes for another creature, to sit about with it
    if random() < 0.35 then
        for _, e in ipairs(entities.in_radius(x, y, z, 10)) do
            if e.id ~= self.id and e.name ~= "mcl:parrot" and mcl.passenger_kinds[e.name] then
                local ex, ey, ez = e:get_pos()
                if ex then
                    local tx, tz = floor(ex) + random(-1, 1), floor(ez) + random(-1, 1)
                    local ty = perch(tx, ey, tz)
                    if ty then return { tx + 0.5, ty, tz + 0.5 } end
                end
            end
        end
    end
    for _ = 1, 8 do
        local tx, tz = floor(x) + random(-7, 7), floor(z) + random(-7, 7)
        local ty = perch(tx, y + random(-1, 3), tz)
        if ty then return { tx + 0.5, ty, tz + 0.5 } end
    end
end

local function step(self, dt)
    local d = self.data
    local x, y, z = self:get_pos()
    look(self)
    self.quiet = (self.quiet or 2 + random() * 8) - dt
    if self.quiet <= 0 then
        self.quiet = 4 + random() * 10
        if not (random() < 0.5 and mimic(self)) then say(self, "idle") end
    end
    local standing = perch(floor(x), y, floor(z))
    local down = standing and math.abs(y - standing) < 0.3
    if down and music(x, y, z) then
        self:set_velocity(0, 0, 0)
        pose(self, "dance")
        return
    end
    local p = d.owner and player_at(d.owner)
    if d.owner and d.sit then
        self.goal = nil
        if not down then fly(self, x, standing or y - 1, z, 2.5) pose(self, "fly")
        else self:set_velocity(0, 0, 0) pose(self, "sit") end
        return
    end
    if p then
        local far = self:distance_to(p.x, p.y, p.z)
        if far > 12 then                                             -- too far behind: it is beside you again
            for _ = 1, 12 do
                local bx, bz = floor(p.x) + random(-2, 2), floor(p.z) + random(-2, 2)
                local by = perch(bx, p.y, bz)
                if by then self:set_pos(bx + 0.5, by, bz + 0.5) break end
            end
            self.goal = nil
            return
        elseif far > 4 then
            self.goal = nil
            fly(self, p.x, p.y + 0.5, p.z, 4.5)
            pose(self, "fly")
            return
        end
    end
    if self.goal then
        self.trying = (self.trying or 0) + dt
        if fly(self, self.goal[1], self.goal[2], self.goal[3], 3) or self.trying > 6 then self.goal = nil end
        pose(self, "fly")
    elseif not down then                                              -- nothing under it: flutter down
        self:set_velocity(0, -1.5, 0)
        pose(self, "fly")
    else
        self:set_velocity(0, 0, 0)
        pose(self, "idle")
        self.rest = (self.rest or 3 + random() * 6) - dt
        if self.rest <= 0 then
            self.rest = 3 + random() * 9
            self.goal, self.trying = somewhere(self), 0
        end
    end
end

entities.register("mcl:parrot", {
    hitbox = { 0.5, 0.9 }, health = 6, model = "parrot.geo.json", texture = "mcl_parrot_red.png",
    animations = "parrot.animation.json", gravity = false, despawn = false, drops = { { "feather", 1, 2 } },
    on_spawn = function(self, data)
        local d = self.data
        d.colour = d.colour or (data and data.colour) or COLOURS[random(#COLOURS)]
        d.owner = d.owner or (data and data.owner)
        look(self)
    end,
    on_step = step,
    on_punch = function(self)
        say(self, "hurt")
        self.data.sit = false
        self.rest = 0
    end,
    on_death = function(self, killer)
        say(self, "death")
        mcl.pet_died(self, "parrot", killer)
        if not mcl.rule or mcl.rule("doMobLoot") then
            local x, y, z = self:get_pos()
            engine.drop_item("feather", random(1, 2), x, y + 0.3, z)
        end
    end,
    on_right_click = function(self, player, item)
        local d = self.data
        local x, y, z = self:get_pos()
        local function used() if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end end
        if item == "cookie" then                              -- chocolate is poison to a parrot
            used()
            mcl.pet_died(self, "parrot", player)
            mcl.tell_all("wolf_fx", x, y, z, false)
            say(self, "death")
            self:remove()
            return true
        end
        if not d.owner then
            if not SEEDS[item] then return false end
            used()
            say(self, "idle", 1.2)
            local yes = random(10) == 1
            if yes then d.owner = player; mcl.fire(mcl.on_tamed, player) end
            mcl.tell_all("wolf_fx", x, y, z, yes)
            return true
        end
        if d.owner ~= player then return false end
        d.sit = not d.sit
        self.goal = nil
        return true
    end,
})

-- ---------------------------------------------------------------------------
-- Riding on your shoulders: one each side. The world keeps them; your own game shows them and says when to get off
-- ---------------------------------------------------------------------------
local SIDES = { "left", "right" }
local function kept(name, side) return engine.get_storage("mcl:shoulder:" .. name .. ":" .. side) or "" end
local function keep(name, side, colour) engine.set_storage("mcl:shoulder:" .. name .. ":" .. side, colour) end
local function show(name) mcl.tell(name, "shoulders", kept(name, "left"), kept(name, "right")) end
local wait = {}                              -- name -> no one climbs back on for a moment

local function climb(name, p)
    for _, e in ipairs(entities.in_radius(p.x, p.y + 0.3, p.z, 1.0, "mcl:parrot")) do
        if e.data.owner == name and not e.data.sit then
            for _, side in ipairs(SIDES) do
                if kept(name, side) == "" then
                    keep(name, side, e.data.colour)
                    e:remove()
                    show(name)
                    return
                end
            end
        end
    end
end
local function hop_off(name)
    local x, y, z = mcl.player_pos(name)
    if not x then return end
    local any = false
    for _, side in ipairs(SIDES) do
        local colour = kept(name, side)
        if colour ~= "" then
            any = true
            keep(name, side, "")
            entities.spawn("mcl:parrot", x + (side == "left" and -0.4 or 0.4), y + 1.4, z, { colour = colour, owner = name })
        end
    end
    wait[name] = 2
    if any then show(name) end
end
function mcl.world_cmd.unshoulder(who) hop_off(who) end

local shown = {}
function mcl.game_cmd.shoulders(left, right)
    mcl.on_shoulder = { left = left, right = right }
end
local made = {}
local function perched(colour, side)
    local name = "mcl:shoulder_" .. side .. "_" .. colour
    if not made[name] then
        made[name] = true
        -- the parrot's own picture, on the few boxes that show at this size
        local function face(u, v, w, h) return { uv = { u, v }, uv_size = { w, h } } end
        local function skin(u, v, w, h, d)                                   -- Minecraft's box layout
            return { up = face(u + d, v, w, d), down = face(u + d + w, v, w, d), east = face(u, v + d, d, h),
                     north = face(u + d, v + d, w, h), west = face(u + d + w, v + d, d, h),
                     south = face(u + d + w + d, v + d, w, h) }
        end
        local function box(x, y, z, w, h, d, u, v) return { from = { x, y, z }, size = { w, h, d }, uv = skin(u, v, w, h, d) } end
        accessories.register{ name = name, slot = "shoulder_" .. side, bone = "upper_body",
            offset = { side == "left" and 6 or -6, 24, 0 }, texture = "mcl_parrot_" .. colour .. ".png",
            texture_size = { 32, 32 }, boxes = {
                box(-1.5, 1, -1.5, 3, 6, 3, 2, 8),       -- body
                box(-1, 7, -2, 2, 3, 2, 2, 2),           -- head
                box(-1, 10, -3, 2, 1, 4, 10, 0),         -- crest
                box(-0.5, 7, -3, 1, 2, 1, 11, 7),        -- beak
                box(1.5, 2, -1.5, 1, 5, 3, 19, 8),       -- wings
                box(-2.5, 2, -1.5, 1, 5, 3, 19, 8),
                box(-1.5, -2, 1, 3, 4, 1, 22, 1),        -- tail
                box(-1.5, 0, -0.5, 1, 2, 1, 14, 18),     -- feet
                box(0.5, 0, -0.5, 1, 2, 1, 14, 18),
            } }
    end
    return name
end

local held = false
local function mine_on() local on = mcl.on_shoulder return on and (on.left ~= "" or on.right ~= "") end
local damage = mcl.damage                              -- hurt, and they fly off
function mcl.damage(amount, ...)
    if mine_on() then mcl.ask_world("unshoulder") end
    return damage(amount, ...)
end
local sleep = mcl.world_cmd.sleep                      -- and before you lie down
function mcl.world_cmd.sleep(who, ...)
    hop_off(who)
    return sleep(who, ...)
end
local previous_update = on_update
local tick = 0
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not (mcl.playing() and engine.is_in_game()) then return end
    local me = engine.get_player_name()
    -- my own shoulders: what to show, and whether something has shaken them off
    local on = mcl.on_shoulder
    if on and accessories.available() then
        local changed = false
        for _, side in ipairs(SIDES) do
            if shown[side] ~= on[side] then
                shown[side], changed = on[side], true
                if on[side] == "" then accessories.remove("shoulder_" .. side)
                else accessories.wear(perched(on[side], side)) end
            end
        end
        if changed then accessories.update() end
    end
    local p = engine.get_player_state()
    if p then
        local riding = require("riding")._active[engine.get_player_name()] or mcl.seats[engine.get_player_name()]   -- (1.15: they ride along)
        if mine_on() and not riding and ((p.jumping and not held) or p.feet_fluid or p.flying or (not p.on_ground and p.vy < -6)) then
            mcl.ask_world("unshoulder")
        end
        held = p.jumping
    end
    if not mcl.authority() then return end
    tick = tick + dt
    if tick < 0.25 then return end
    for name, t in pairs(wait) do wait[name] = t > tick and t - tick or nil end
    tick = 0
    for _, pl in ipairs(entities.get_players()) do
        if not wait[pl.name] and (kept(pl.name, "left") == "" or kept(pl.name, "right") == "") then
            local i = engine.player_input and engine.player_input(pl.name)
            if i and i.sneak then climb(pl.name, pl) end          -- (crouch against it and it steps up)
        end
    end
end

-- on the first look round, show what was there when the world was left
local seen_world
local previous_after = on_update
function on_update(dt, ...)
    if previous_after then previous_after(dt, ...) end
    if not (mcl.playing() and mcl.authority() and engine.is_in_game()) then return end
    for _, pl in ipairs(entities.get_players()) do
        seen_world = seen_world or {}
        if not seen_world[pl.name] then
            seen_world[pl.name] = true
            if kept(pl.name, "left") ~= "" or kept(pl.name, "right") ~= "" then show(pl.name) end
        end
    end
end

-- ---- in the jungle, one or two at a time ----
entities.register_spawn({ name = "mcl:parrot", on = { "grass", "jungle_leaves", "jungle_log" }, min_light = 9, sky = true,
    when = "day", chance = 0.1, group = { 1, 2 }, max_nearby = 3,
    can_spawn = function(x, _, z)
        return mcl.terrain ~= nil and tostring(mcl.terrain.biome(floor(x), floor(z))):find("^jungle") ~= nil
    end })

mcl.add_spawn_egg("parrot", "Parrot")
mcl.summonable.parrot = 1
local previous_chat = on_chat_command
function on_chat_command(text, ...)
    if text:match("^/?summon%s+parrot") then mcl.ask_world("summon", "parrot") return true end
    if previous_chat then return previous_chat(text, ...) end
    return false
end

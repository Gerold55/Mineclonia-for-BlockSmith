-- What monsters learnt in 1.2: zombies break doors (Hardcore, which is as hard as this game gets), burning
-- zombies and skeletons make for shade or water, a few carry something worth having, cave spiders swim fast.
local floor, random = math.floor, math.random
local min, max = math.min, math.max
local defs = entities._defs or {}

local function is_door_foot(n) return mcl.DOORS[n] ~= nil and mcl.DOORS[n].half == "bottom" end
local function wrap(name, field, make)
    local d = defs[name]
    if d then d[field] = make(d[field]) end
end

local function block(x, y, z) return engine.get_block_name(x, y, z) end
local function wet(x, y, z) local n = block(floor(x), floor(y + 0.1), floor(z)) return n == "water" or n == "flowing_water" end

-- ---- doors ----
local BANG = 10                                  -- seconds of banging before it gives way

local function hard()
    if difficulty.get() == "hard" then return true end
    for _, p in ipairs(entities.get_players()) do
        if mcl.player_mode(p.name) == "hardcore" then return true end
    end
    return false
end

local function closed_door(x, y, z)              -- a shut door in this cell or beside it: its bottom half
    for _, o in ipairs({ { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local dx, dz = x + o[1], z + o[2]
        if is_door_foot(block(dx, y, dz)) and (engine.get_metadata(dx, y, dz) & 4) == 0 then return dx, y, dz end
    end
end

local function quarry(self, x, y, z)             -- who it wants, through a wall or not
    local best, near = nil, 16
    for _, p in ipairs(entities.get_players()) do
        if not mcl.player_creative(p.name) then
            local d = self:distance_to(p.x, p.y, p.z)
            if d < near then best, near = { p.x, p.y, p.z }, d end
        end
    end
    for _, e in ipairs(entities.in_radius(x, y, z, 16, "mcl:villager")) do
        local ex, ey, ez = e:get_pos()
        local d = self:distance_to(ex, ey, ez)
        if d < near then best, near = { ex, ey, ez }, d end
    end
    return best, near
end

local function door_near(goal)                   -- a shut door by where its quarry is: the way in
    local gx, gy, gz = floor(goal[1]), floor(goal[2] + 0.1), floor(goal[3])
    for r = 1, 6 do
        for dx = -r, r do
            for dz = -r, r do
                if math.max(math.abs(dx), math.abs(dz)) == r and is_door_foot(block(gx + dx, gy, gz + dz))
                   and (engine.get_metadata(gx + dx, gy, gz + dz) & 4) == 0 then
                    return { gx + dx + 0.5, gy, gz + dz + 0.5 }
                end
            end
        end
    end
end

local function at_the_door(self, dt)
    local x, y, z = self:get_pos()
    self.door_look = (self.door_look or random()) - dt
    if self.door_look <= 0 then
        self.door_look = 0.5
        local goal, far = quarry(self, x, y, z)
        local dx, dy, dz = closed_door(floor(x), floor(y + 0.1), floor(z))
        self.door = goal and far > 1.6 and dx and { dx, dy, dz } or nil
        if not self.door then self.banged = nil end
        self.way = not self.door and goal and far > 1.6 and door_near(goal) or nil
    end
    local door = self.door
    if not door then
        if not self.way then return false end
        self:walk_to(self.way[1], self.way[3], 2.0, 0.4)
        self:set_animation("walk")
        return true
    end
    self:stop()
    self:look_at(door[1] + 0.5, door[3] + 0.5)
    self.banged = (self.banged or 0) + dt
    self.knock = (self.knock or 0) - dt
    if self.knock <= 0 then
        self.knock = 1.2
        mcl.sound("default_dig_choppy", { door[1] + 0.5, door[2] + 1, door[3] + 0.5 }, 1.0, 0.6)
    end
    self.crack_wait = (self.crack_wait or 0) - dt                 -- (1.3) the damage shows on the door
    if self.crack_wait <= 0 then
        self.crack_wait = 0.25
        for h = 0, 1 do mcl.tell_all("crack", "door" .. self.id .. h, door[1], door[2] + h, door[3], math.min(1, self.banged / BANG)) end
    end
    if self.banged >= BANG then
        for h = 0, 1 do
            local n = block(door[1], door[2] + h, door[3])
            if mcl.DOORS[n] then engine.set_block(door[1], door[2] + h, door[3], "air") end
        end
        mcl.sound("default_break_glass", { door[1] + 0.5, door[2] + 1, door[3] + 0.5 }, 0.8, 0.5)
        self.door, self.banged = nil, nil
    end
    return true
end

-- ---- shade ----
local function sun_on(x, y, z)
    local t = sky.get_time()
    return t > 0.55 and t < 0.9 and engine.get_light_level(floor(x), floor(y + 1), floor(z)) >= 12
           and not (mcl.raining_at and mcl.raining_at(x, y + 1, z))
end

local function refuge(x, y, z, water_only)        -- the nearest water or shade with footing
    local bx, by, bz = floor(x), floor(y + 0.1), floor(z)
    for r = 1, 12 do
        for dx = -r, r do
            for dz = -r, r do
                if math.max(math.abs(dx), math.abs(dz)) == r then
                    for dy = 1, -2, -1 do
                        local cx, cy, cz = bx + dx, by + dy, bz + dz
                        local here = block(cx, cy, cz)
                        if here == "water" then return cx, cy, cz end
                        if not water_only and here == "air" and block(cx, cy + 1, cz) == "air"
                           and engine.is_opaque(cx, cy - 1, cz) and engine.get_light_level(cx, cy + 1, cz) < 11 then      -- (well in, not on the edge)
                            return cx, cy, cz
                        end
                    end
                end
            end
        end
    end
end

local function seeking(self, dt)                  -- true while it is busy saving itself
    local x, y, z = self:get_pos()
    local alight = mcl.is_alight and mcl.is_alight(self.id)
    local scorched = sun_on(x, y, z)
    if self:get_attached() then return false end
    if not (alight or scorched) then
        -- once in the shade it stays there while the sun is up, unless someone comes near
        local t = sky.get_time()
        if self.safe and t > 0.55 and t < 0.9 then
            local name = entities.nearest_player(x, y, z, 8)
            if name and not mcl.player_creative(name) then self.safe = nil return false end
            self:stop()
            self:set_animation("idle")
            return true
        end
        self.safe = nil
        return false
    end
    if wet(x, y, z) then
        if mcl.put_out then mcl.put_out(self.id) end
        self.burn = 0
        self:stop()
        return true
    end
    self.refuge_look = (self.refuge_look or 0) - dt
    if self.refuge_look <= 0 then
        self.refuge_look = 1.5
        local rx, ry, rz = refuge(x, y, z, alight and not scorched)
        self.safe = rx and { rx + 0.5, ry, rz + 0.5 } or nil
        if self.safe and not self:go_to(rx + 0.5, ry, rz + 0.5, 2.6) then self:walk_to(rx + 0.5, rz + 0.5, 2.6, 1) end
    end
    if not self.safe then return false end
    if scorched then                              -- (the sun still burns on the way)
        self.burn = (self.burn or 0) + dt
        if self.burn >= 1 then self.burn = 0; self:damage(3) end
    end
    self:set_animation("walk")
    return true
end

-- ---- rare gear, from one a player struck ----
local GEAR = {
    ["mcl:zombie"] = { "iron_ingot", "iron_helmet", "iron_shovel", "iron_sword" },
    ["mcl:skeleton"] = { "bow" },
    ["mcl:zombie_pigman"] = { "gold_helmet", "gold_ingot", "gold_sword" },
}
mcl.rare_drop_chance = 0.025
for name, gear in pairs(GEAR) do
    wrap(name, "on_punch", function(old)
        return function(self, player, ...)
            if player and player ~= "" then self.struck = true end
            if old then return old(self, player, ...) end
        end
    end)
    wrap(name, "on_death", function(old)
        return function(self, killer, ...)
            if (self.struck or (killer and killer ~= "")) and random() < mcl.rare_drop_chance then
                local x, y, z = self:get_pos()
                engine.drop_item(gear[random(#gear)], 1, x, y + 0.6, z)
            end
            if old then return old(self, killer, ...) end
        end
    end)
end

wrap("mcl:zombie", "on_step", function(walk)
    return function(self, dt, ...)
        if not mcl.gear.sunproof(self) and seeking(self, dt) then return end
        if self.data.breaker == nil then self.data.breaker = random() < 0.1 end    -- (1.7: only some can break doors)
        if self.data.breaker and hard() and at_the_door(self, dt) then return end
        return walk(self, dt, ...)
    end
end)
wrap("mcl:skeleton", "on_step", function(walk)
    return function(self, dt, ...)
        if not mcl.gear.sunproof(self) and seeking(self, dt) then return end
        return walk(self, dt, ...)
    end
end)

-- cave spiders are quick in the water
wrap("mcl:cave_spider", "on_step", function(walk)
    return function(self, dt, ...)
        walk(self, dt, ...)
        if not self:is_alive() then return end
        local x, y, z = self:get_pos()
        if not wet(x, y, z) then return end
        local name, px, py, pz = entities.nearest_player(x, y, z, 16)
        if not name then return end
        local dx, dz = px - x, pz - z
        local d = math.max(0.1, math.sqrt(dx * dx + dz * dz))
        self:set_velocity(dx / d * 3.5, py > y and 2.5 or 0, dz / d * 3.5)
    end
end)

-- ---- lava (1.2): a low rumble, and sparks that leap out with a pop ----
local since = 0
local function pool(x, y, z)                       -- open lava near x, y, z
    for _ = 1, 60 do
        local lx, ly, lz = x + random(-12, 12), y + random(-6, 4), z + random(-12, 12)
        local n = block(lx, ly, lz)
        if (n == "lava" or n == "flowing_lava") and block(lx, ly + 1, lz) == "air" then return lx, ly, lz end
    end
end
if events then
    events.on("update", function(e)
        if not engine.is_in_game() then return end
        since = since + ((type(e) == "table" and e.dt) or (type(e) == "number" and e) or 0.016)
        if since < 0.6 then return end
        since = 0
        local px, py, pz = engine.get_player_position()
        local x, y, z = pool(floor(px), floor(py), floor(pz))
        if not x then return end
        if random() < 0.5 and particles and particles.spawn then
            particles.spawn({ pos = { x + random(), y + 1.0, z + random() }, texture = "mcl_lava_spark.png", amount = 1,
                velocity = { random() * 2 - 1, 3 + random() * 2, random() * 2 - 1 }, gravity = 12, life = 0.9, size = 0.09,
                glow = true })
            mcl.sound("builtin_item_lava", { x + 0.5, y + 1, z + 0.5 }, 0.25, 1.4 + random() * 0.4)
        elseif random() < 0.25 then
            mcl.sound("default_place_node_lava", { x + 0.5, y + 1, z + 0.5 }, 0.3, 0.45 + random() * 0.15)
        end
    end)
end

-- =========================================================================================================
-- ON FIRE: flames over the whole body as in Minecraft, a flame overlay on your own screen, and the fire
-- round the foot of each end crystal. The world says who burns; each game draws the flames itself.
-- =========================================================================================================
local FRAMES = 8
local models = {}                                 -- shape -> one loaded model for each frame of the fire
if engine.load_model then
    for _, shape in ipairs({ "body", "block" }) do
        models[shape] = {}
        for i = 1, FRAMES do models[shape][i] = engine.load_model("mcl_flame_" .. shape .. ".json", "mcl_flame_" .. i .. ".png") end
    end
end

local flames = {}                                 -- key -> { x, y, z, w, h, shape, who, t, ids = { frame -> model } }
local clock = 0
local own = 0                                     -- seconds this player's screen still shows fire

local function put_out(key)
    local f = flames[key]
    if not f then return end
    for _, id in pairs(f.ids) do engine.remove_model(id) end
    flames[key] = nil
end

-- the world's list: { key, shape, x, y, z, width, height, player }
function mcl.game_cmd.flames(list)
    if not engine.add_model then return end
    for _, e in ipairs(list) do
        local f = flames[e[1]]
        if not f then f = { ids = {}, x = e[3], y = e[4], z = e[5] } flames[e[1]] = f end
        f.shape, f.tx, f.ty, f.tz, f.w, f.h, f.who, f.t = e[2], e[3], e[4], e[5], e[6], e[7], e[8], 0.6
    end
end

local function draw(dt)
    clock = clock + dt
    own = max(0, own - dt)
    if not next(flames) then return end
    local px, py, pz = engine.get_player_position()
    local third = engine.is_third_person and engine.is_third_person()
    local front = third and engine.get_camera_mode and engine.get_camera_mode() == "front"
    local yaw = engine.get_player_look and engine.get_player_look() or 0
    local cx, cz = px, pz                          -- where the camera is, near enough
    if third then
        local far = front and 4 or -4
        cx, cz = px + math.cos(math.rad(yaw)) * far, pz + math.sin(math.rad(yaw)) * far
    end
    for key, f in pairs(flames) do
        f.t = f.t - min(dt, 0.1)      -- (one slow frame must not put it out)
        if f.t <= 0 or not engine.is_in_game() then put_out(key)
        else
            local mine = f.who and mcl.mine(f.who)
            if mine then
                own = 0.2
                f.x, f.y, f.z = px, py, pz
            else
                local k = min(1, dt * 14)
                f.x, f.y, f.z = f.x + (f.tx - f.x) * k, f.y + (f.ty - f.y) * k, f.z + (f.tz - f.z) * k
            end
            local frame = 1 + (floor(clock * 20) + (type(key) == "number" and key or 0)) % FRAMES
            if mine and not third then frame = 0 end      -- in first person you see the overlay instead
            if frame > 0 and not f.ids[frame] and models[f.shape] and models[f.shape][frame] then
                f.ids[frame] = engine.add_model(models[f.shape][frame], f.x, f.y, f.z)
                engine.set_model_transform(f.ids[frame], { glow = true })
            end
            local face = f.shape == "body" and math.deg(math.atan(cx - f.x, cz - f.z)) or 0
            local wide, tall = f.w, f.h
            if f.shape == "body" then wide, tall = f.w * 1.55, f.h * 16 / 32 end     -- (rising well over the head)
            for i, id in pairs(f.ids) do
                engine.set_model_visible(id, i == frame)
                if i == frame then
                    local ox, oz = 0, 0
                    if f.shape == "body" then             -- held just in front of the body, on the camera's side
                        local dx, dz = cx - f.x, cz - f.z
                        local far = math.sqrt(dx * dx + dz * dz)
                        if far > 0.01 then
                            local out = f.w * (f.who and 0.2 or 0.38)   -- (a mob's chest and arms reach further out)
                            ox, oz = dx / far * out, dz / far * out
                        end
                    end
                    engine.move_model(id, f.x + ox, f.y, f.z + oz, face)
                    engine.set_model_transform(id, { stretch = { wide, tall, f.shape == "body" and wide or f.w }, glow = true })
                end
            end
        end
    end
end

local previous_hud = render_hud
function render_hud(W, H, ...)
    if own > 0 and ui and ui.draw_image and not (engine.is_third_person and engine.is_third_person()) then
        local size = H * 0.62
        local frame = floor(clock * 20) % FRAMES
        for side = 0, 1 do                              -- two sheets of flame across the bottom of the view
            local x = side == 0 and W * 0.5 - size * 1.12 or W * 0.5 + size * 0.12
            ui.draw_image("mcl_flame_" .. ((frame + side * 3) % FRAMES + 1) .. ".png", x, H - size * 0.66, size, size,
                          { alpha = 0.82, flip_x = side == 1 })
        end
    end
    if previous_hud then return previous_hud(W, H, ...) end
end

local players_burning = {}                        -- name -> seconds left to show (each game says when it burns)
function mcl.world_cmd.burning(who) players_burning[who] = 0.5 end

-- zombies and skeletons catch light in fire and lava
for _, name in ipairs({ "mcl:zombie", "mcl:skeleton" }) do
    wrap(name, "on_step", function(walk)
        return function(self, dt, ...)
            local x, y, z = self:get_pos()
            local n = block(floor(x), floor(y + 0.1), floor(z))
            if (n == "fire" or n == "lava" or n == "flowing_lava") and mcl.set_alight then mcl.set_alight(self.id, n == "fire" and 8 or 15) end
            return walk(self, dt, ...)
        end
    end)
end

-- the world's side: who is alight, told to every game ten times a second
local CRYSTAL_WIDE, CRYSTAL_TALL = 1.05, 0.85      -- one block of fire on the crystal's plate, just under it
local shown = 0
local function tell(dt)
    shown = shown + dt
    if shown < 0.1 then return end
    local passed = shown
    shown = 0
    local list, done = {}, {}
    local function add(e)
        if done[e.id] or e.name == "mcl:ghast" or e.name == "mcl:zombie_pigman" then return end    -- (1.6: fire is nothing to them)
        done[e.id] = true
        local x, y, z = e:get_pos()
        if not x or wet(x, y, z) then return end
        local w, h = 0.6, 1.95
        local def = entities._defs[e.name]
        if def and def.hitbox then w, h = def.hitbox[1] * (def.scale or 1), def.hitbox[2] * (def.scale or 1) end
        if e.data and e.data.baby and (e.name == "mcl:zombie" or e.name == "mcl:zombie_pigman") then w, h = w * 0.5, h * 0.5 end
        list[#list + 1] = { e.id, "body", x, y, z, w, h }
    end
    for _, id in ipairs(mcl.alight_ids and mcl.alight_ids() or {}) do
        local e = entities.get(id)
        if e then add(e) end
    end
    for _, kind in ipairs({ "mcl:zombie", "mcl:skeleton" }) do
        for _, e in ipairs(entities.get_all(kind)) do
            local x, y, z = e:get_pos()
            if x and not mcl.gear.sunproof(e) and sun_on(x, y, z) then add(e) end
        end
    end
    for _, p in ipairs(entities.get_players()) do
        local left = players_burning[p.name]
        if left then
            list[#list + 1] = { "player:" .. p.name, "body", p.x, p.y, p.z, 0.6, 1.8, p.name }
            players_burning[p.name] = left > passed and left - passed or nil
        end
    end
    for _, e in ipairs(entities.get_all("mcl:end_crystal")) do
        local x, y, z = e:get_pos()
        if x then list[#list + 1] = { e.id, "block", x, y + 0.5, z, CRYSTAL_WIDE, CRYSTAL_TALL } end
    end
    if #list > 0 then mcl.tell_all("flames", list) end
end

local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if mcl.playing() and mcl.authority() then tell(dt or 0) end
    draw(dt or 0)
end

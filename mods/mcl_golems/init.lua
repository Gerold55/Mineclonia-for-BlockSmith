-- The snow golem (1.0). Stack two snow blocks and set a pumpkin (or jack o'lantern) on top. It pelts monsters
-- with snowballs, leaves snow where it walks, and melts in water, rain, deserts and the Nether.
local floor, random = math.floor, math.random
local FOES = { "mcl:zombie", "mcl:skeleton", "mcl:creeper", "mcl:spider", "mcl:cave_spider", "mcl:silverfish",
               "mcl:slime", "mcl:magma_cube", "mcl:blaze", "mcl:enderman", "mcl:zombie_pigman",
               "mcl:witch", "mcl:zombie_villager", "mcl:wither_skeleton" }

local function step(self, dt)
    local x, y, z = self:get_pos()
    local bx, by, bz = floor(x), floor(y + 0.1), floor(z)
    local at = engine.get_block_name(bx, by, bz)
    local hot = (mcl.in_nether and self:get_dimension() ~= "overworld" and self:get_dimension() ~= "mcl:end")
        or (self:get_dimension() == "overworld" and biome_at and is_dry(bx, bz))
    if at == "water" or at == "flowing_water" or at == "lava" or hot or (mcl.raining_at and mcl.raining_at(x, y + 2, z)) then
        self.melt = (self.melt or 0) - dt
        if self.melt <= 0 then self.melt = 0.8; self:damage(1) end
        if not self:is_alive() then return end
    end
    -- its trail of snow
    if at == "air" and engine.is_opaque(bx, by - 1, bz) and self:is_on_ground()
       and engine.get_shared("gamerule.mobGriefing") ~= "false" then
        engine.set_block(bx, by, bz, "snow_layer")
    end
    -- snowballs for monsters
    self.cooldown = (self.cooldown or 1) - dt
    if self.cooldown <= 0 then
        self.cooldown = 1
        local prey, near = nil, 11
        for _, kind in ipairs(FOES) do
            for _, e in ipairs(entities.in_radius(x, y, z, 10, kind)) do
                if kind ~= "mcl:enderman" and kind ~= "mcl:zombie_pigman" then
                    local far = self:distance_to(e:get_pos())
                    if far < near then prey, near = e, far end
                end
            end
        end
        if prey then
            local px, py, pz = prey:get_pos()
            local dx, dy, dz = px - x, (py + 1) - (y + 1.6), pz - z
            local flat = math.sqrt(dx * dx + dz * dz)
            dy = dy + flat * flat * 18 / (2 * 20 * 20)                -- aim above, for the drop
            local f = 0.7 / math.max(0.1, flat)
            self:stop(); self:look_at(px, pz)
            ranged.shoot("mcl:snowball", "snow_golem", { x + dx * f, y + 1.6, z + dz * f }, { dx, dy, dz },
                { speed = 20, spread = 2, owner_id = self.id })
            mcl.sound("mcl_throwing_throw", { x, y + 1.6, z }, 0.6)
        end
    end
    if self:path_state() ~= "following" then
        self.wait = (self.wait or 0) - dt
        if self.wait <= 0 then self.wait = 3 + random() * 6; self:wander(6, 1) end
    end
end

entities.register("mcl:snow_golem", {
    hitbox = { 0.7, 1.8 }, health = 4, model = "snow_golem.geo.json", texture = "mcl_snow_golem.png",
    despawn = false, drops = { { "snowball", 0, 15 } },
    on_step = function(self, dt)
        if self.data.sheared and not self.shown_bare then
            self.shown_bare = true
            self:set_model("snow_golem_derp.geo.json", "mcl_snow_golem.png")
        end
        return step(self, dt)
    end,
    -- (1.9) shears take the pumpkin off its head (nothing drops)
    on_right_click = function(self, player, item)
        if item ~= "shears" or self.data.sheared then return false end
        self.data.sheared = true
        mcl.sound("mcl_tools_shears_cut", { self:get_pos() }, 0.8)
        local x, y, z = self:get_pos()
        engine.drop_item("carved_pumpkin", 1, x, y + 1.5, z)                -- (1.16: it comes off whole)
        if not mcl.player_creative(player) then mcl.tell(player, "wear_held", 1) end
        return true
    end,
})

-- built where the pumpkin goes on two snow blocks (the world does it, whoever placed it)
local HEADS = { carved_pumpkin = true, jack_o_lantern = true }
local previous_placed = on_block_placed
function on_block_placed(x, y, z, block, ...)
    if HEADS[block] and mcl.authority() and engine.get_block_name(x, y - 1, z) == "snow_block"
       and engine.get_block_name(x, y - 2, z) == "snow_block" then
        for dy = 0, 2 do engine.set_block(x, y - dy, z, "air") end
        entities.spawn("mcl:snow_golem", x + 0.5, y - 2, z + 0.5)
    end
    if previous_placed then return previous_placed(x, y, z, block, ...) end
end

mcl.summonable.snow_golem = 1
local previous_chat = on_chat_command
function on_chat_command(text, ...)
    if text:match("^/?summon%s+snow_golem") then mcl.ask_world("summon", "snow_golem") return true end
    if previous_chat then return previous_chat(text, ...) end
    return false
end

-- ---- the iron golem (1.2) ----
-- Four iron blocks in a T with a pumpkin on top, or one that a large village raises. It goes for monsters and
-- throws them in the air. A village's own golem turns on a player who hits it; one you built never does.
local HUNTS = { "mcl:zombie", "mcl:skeleton", "mcl:spider", "mcl:cave_spider", "mcl:silverfish", "mcl:slime",
                "mcl:magma_cube", "mcl:blaze", "mcl:wither_skeleton", "mcl:zombie_villager", "mcl:witch", "mcl:endermite",
                "mcl:guardian" }                                              -- (1.8: all monsters; creepers it leaves be)

local function strike(self) self.swing = 0.5; self:set_animation("attack")
    local x, y, z = self:get_pos()
    mcl.sound("mcl_throwing_throw", { x, y + 2, z }, 1, 0.5)
end

local function iron_step(self, dt)
    local x, y, z = self:get_pos()
    self.cooldown = math.max(0, (self.cooldown or 0) - dt)
    self.swing = self.swing and self.swing > dt and self.swing - dt or nil
    self.scan = (self.scan or 0) - dt
    if self.scan <= 0 then
        self.scan = 1
        local near = 16
        self.prey = nil
        for _, kind in ipairs(HUNTS) do
            for _, e in ipairs(entities.in_radius(x, y, z, 16, kind)) do
                local far = self:distance_to(e:get_pos())
                if far < near then self.prey, near = e, far end
            end
        end
    end
    local chase_to
    if not self.angry and self.data.village and self.scan == 1 and mcl.disliked then    -- (1.4: a player the village can't stand)
        for _, q in ipairs(entities.get_players()) do
            if math.abs(q.x - x) <= 10 and math.abs(q.z - z) <= 10 and math.abs(q.y - y) <= 8
               and not mcl.player_creative(q.name) and mcl.disliked(q.x, q.z, q.name) then
                self.angry, self.anger = q.name, 10
                break
            end
        end
    end
    if self.angry then
        self.anger = self.anger - dt
        local p
        for _, q in ipairs(entities.get_players()) do if q.name == self.angry then p = q end end
        if not p or self.anger <= 0 or mcl.player_creative(self.angry) then self.angry = nil
        elseif self:distance_to(p.x, p.y, p.z) < 2.4 then
            self:stop(); self:look_at(p.x, p.z)
            if self.cooldown <= 0 then
                self.cooldown = 1.2
                strike(self)
                entities.damage_player(self.angry, random(7, 21), "An iron golem struck you", self.id)
            end
        else chase_to = { p.x, p.y, p.z } end
    elseif self.prey and self.prey:is_alive() then
        local px, py, pz = self.prey:get_pos()
        if self:distance_to(px, py, pz) < 2.4 then
            self:stop(); self:look_at(px, pz)
            if self.cooldown <= 0 then
                self.cooldown = 1.2
                strike(self)
                if self.prey.add_velocity then self.prey:add_velocity(0, 8, 0) end
                self.prey:damage(random(7, 21)) if mcl.hurt_by then mcl.hurt_by(self.prey, self) end
            end
        else chase_to = { px, py, pz } end
    elseif self:path_state() ~= "following" then
        self.wait = (self.wait or 0) - dt
        local home = self.data.village
        if self.wait <= 0 then
            self.wait = 4 + random() * 8
            if home and self:distance_to(home[1], y, home[2]) > 30 then self:go_to(home[1], y, home[2], 1.2)
            else self:wander(10, 1) end
        end
    end
    if chase_to then
        self.plan = (self.plan or 0) - dt
        if self.plan <= 0 then
            self.plan = 0.5
            if not self:go_to(chase_to[1], chase_to[2], chase_to[3], 2.2) then self:walk_to(chase_to[1], chase_to[3], 2.2, 1) end
        end
    end
    if not self.swing then self:set_animation(self:path_state() == "following" and "walk" or "stand") end
end

entities.register("mcl:iron_golem", {
    hitbox = { 1.4, 2.7 }, health = 100, model = "iron_golem.geo.json", texture = "mcl_iron_golem.png",
    animations = "iron_golem.animation.json", despawn = false, knockback = false,
    drops = { { "iron_ingot", 3, 5 }, { "poppy", 0, 2 } },
    on_step = iron_step,
    on_spawn = function(self, data) if data and data.village then self.data.village = data.village end end,
    on_punch = function(self, player)
        if self.data.village then
            self.angry, self.anger = player, 20
            local x, _, z = self:get_pos()
            if mcl.change_reputation then mcl.change_reputation(x, z, player, -1) end
        end
    end,
    on_death = function(self, killer)
        local x, _, z = self:get_pos()
        if self.data.village and mcl.change_reputation then mcl.change_reputation(x, z, killer, -5) end
    end,
})

local function at(x, y, z) return engine.get_block_name(x, y, z) end
local function try_iron(x, y, z)          -- a pumpkin was put at x, y, z: is it the top of an iron T?
    if at(x, y - 1, z) ~= "iron_block" or at(x, y - 2, z) ~= "iron_block" then return false end
    for _, a in ipairs({ { 1, 0 }, { 0, 1 } }) do
        local ax, az = a[1], a[2]
        if at(x + ax, y - 1, z + az) == "iron_block" and at(x - ax, y - 1, z - az) == "iron_block"
           and at(x + ax, y - 2, z + az) == "air" and at(x - ax, y - 2, z - az) == "air" then
            for dy = 0, 2 do engine.set_block(x, y - dy, z, "air") end
            engine.set_block(x + ax, y - 1, z + az, "air")
            engine.set_block(x - ax, y - 1, z - az, "air")
            entities.spawn("mcl:iron_golem", x + 0.5, y - 2, z + 0.5)
            return true
        end
    end
    return false
end
local after_snow = on_block_placed
function on_block_placed(px, py, pz, block, ...)
    if HEADS[block] and mcl.authority() then try_iron(px, py, pz) end
    if after_snow then return after_snow(px, py, pz, block, ...) end
end

mcl.summonable.iron_golem = 1
local after_chat = on_chat_command
function on_chat_command(text, ...)
    if text:match("^/?summon%s+iron_golem") then mcl.ask_world("summon", "iron_golem") return true end
    if after_chat then return after_chat(text, ...) end
    return false
end

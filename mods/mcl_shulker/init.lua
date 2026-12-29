-- Shulkers (1.9): a shell stuck where it is. It opens to look about, and at anyone near it sends a bullet that
-- chases them and makes them float. Shut, it is armoured and arrows glance off. Hurt badly, it moves house.

local floor, sqrt, random, min = math.floor, math.sqrt, math.random, math.min
local HEALTH = 30

local function voice(self, what, pitch)
    local x, y, z = self:get_pos()
    local s = ({ open = { "mcl_chests_shulker_open", 1 }, close = { "mcl_chests_shulker_close", 1 },
        hurt = { "mcl_chests_shulker_close", 1.5 }, death = { "mcl_chests_shulker_open", 0.6 },
        shoot = { "mcl_throwing_throw", 0.7 } })[what]
    mcl.sound(s[1], { x, y, z }, 0.8, pitch or s[2])
end

local function prey(self, reach)
    local x, y, z = self:get_pos()
    local dim = dimensions.current and dimensions.current()
    local best, far = nil, reach
    for _, p in ipairs(entities.get_players()) do
        if not (mcl.player_creative and mcl.player_creative(p.name))
           and (not dim or (engine.get_player_dimension(p.name) or "overworld") == dim) then
            local d = sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2)
            if d < far then best, far = p, d end
        end
    end
    return best, far
end

local function shut(self, yes)
    self.closed = yes
    self:set_animation(yes and "closed" or "open")
end

-- somewhere else to sit: air with a solid block under it, within eight blocks
local function move_house(self)
    local x, y, z = self:get_pos()
    for _ = 1, 24 do
        local px, py, pz = floor(x) + random(-8, 8), floor(y) + random(-6, 6), floor(z) + random(-8, 8)
        if engine.get_block_name(px, py, pz) == "air" and engine.get_block_name(px, py + 1, pz) == "air"
           and engine.is_opaque(px, py - 1, pz) then
            mcl.sound("mobs_mc_enderman_teleport_dst", { x, y, z }, 0.8, 1.3)
            self:set_pos(px + 0.5, py, pz + 0.5)
            return true
        end
    end
    return false
end

entities.register("mcl:shulker", {
    hitbox = { 1.0, 1.0 }, health = HEALTH, gravity = false, despawn = false, knockback = false, portals = false,
    model = "shulker.geo.json", texture = "mcl_shulker.png", animations = "shulker.animation.json",
    on_spawn = function(self, saved)
        self.wait, self.open_for, self.shoot = 1 + random() * 2, 0, 0
        self.dodge_projectile = function(me) return me.closed end
        local hp = tonumber(saved or "")
        if hp and hp > 0 then self:set_health(hp) end
        shut(self, true)
    end,
    on_save = function(self) return tostring(self:get_health()) end,
    on_punch = function(self, _, _, damage)
        voice(self, self.closed and "close" or "hurt")
        if self:get_health() <= HEALTH / 2 and random() < 0.25 then self.flit = true end
        if self.closed and type(damage) == "number" then return damage * 0.2 end
    end,
    on_death = function(self, killer)
        voice(self, "death")
        if killer and killer ~= "" then local x, y, z = self:get_pos() experience.drop(x, y + 0.5, z, 5) end
    end,
    on_step = function(self, dt)
        if self.flit then self.flit = nil; move_house(self) end
        local x, y, z = self:get_pos()
        -- what it sat on is gone
        self.check = (self.check or 1) - dt
        if self.check <= 0 then
            self.check = 1
            if engine.get_block_name(floor(x), floor(y - 0.5), floor(z)) == "air" then move_house(self) end
        end
        local p = prey(self, 16)
        if p then
            if self.closed then
                self.wait = self.wait - dt
                if self.wait <= 0 then
                    shut(self, false); voice(self, "open")
                    self.open_for, self.shoot = 3 + random() * 3, 0.8
                end
            else
                self.shoot = self.shoot - dt
                if self.shoot <= 0 then
                    self.shoot = 1 + random() * 4.5
                    voice(self, "shoot")
                    entities.spawn("mcl:shulker_bullet", x, y + 1.1, z, { target = p.name })
                end
            end
        elseif self.closed then                                 -- now and then it peeps out
            self.wait = self.wait - dt
            if self.wait <= 0 then shut(self, false); self.open_for = 1.5 end
        end
        if not self.closed then
            self.open_for = self.open_for - dt
            if self.open_for <= 0 then shut(self, true); voice(self, "close"); self.wait = 2 + random() * 3 end
        end
    end,
})

-- ---- the bullet: it goes along one axis at a time, turning towards its mark; a blow knocks it out of the air ----
entities.register("mcl:shulker_bullet", {
    hitbox = { 0.4, 0.4 }, health = 1, gravity = false, collides = false, knockback = false, solid = false,
    despawn = true, portals = false, model = "shulker_spark.geo.json", texture = "mcl_shulker_spark.png",
    on_spawn = function(self, data)
        self.target = type(data) == "table" and data.target or nil
        self.turn, self.age, self.spin, self.vx, self.vy, self.vz = 0, 0, 0, 0, 3, 0
    end,
    on_save = function() return "" end,
    on_step = function(self, dt)
        self.age = self.age + dt
        local x, y, z = self:get_pos()
        local mark
        for _, p in ipairs(entities.get_players()) do if p.name == self.target then mark = p end end
        if not mark or self.age > 20 then self:remove() return end
        local dx, dy, dz = mark.x - x, mark.y + 1.0 - y, mark.z - z
        if dx * dx + dz * dz < 0.5 and dy > -1.2 and dy < 1.2 then
            if entities.damage_player(mark.name, 4, "A shulker got you", self.id) ~= "blocked" then mcl.tell(mark.name, "levitate", 10) end
            self:remove()
            return
        end
        self.turn = self.turn - dt
        if self.turn <= 0 then
            self.turn = 0.3 + random() * 0.5
            local ax, ay, az = math.abs(dx), math.abs(dy), math.abs(dz)
            local way
            if ax + ay + az < 2.5 then self.vx, self.vy, self.vz = dx * 2, dy * 2, dz * 2
            else
                local r = random() * (ax + ay + az)              -- mostly the longest way, sometimes another
                way = r < ax and 1 or r < ax + ay and 2 or 3
                self.vx = way == 1 and (dx > 0 and 5 or -5) or 0
                self.vy = way == 2 and (dy > 0 and 5 or -5) or 0
                self.vz = way == 3 and (dz > 0 and 5 or -5) or 0
            end
        end
        self:set_velocity(self.vx, self.vy, self.vz)
        self.spin = (self.spin + dt * 400) % 360
        self:set_yaw(self.spin)
    end,
})

-- the places the city builders marked
engine.register_block("shulker_mark", 1, 1, 1, "mcl_planks.png", nil,
    { description = "Shulker Mark", hardness = 1, drops = "", in_creative = false })
engine.register_abm({ label = "shulkers move in", nodenames = { "shulker_mark" }, interval = 1, chance = 1,
    action = function(x, y, z)
        if entities.spawn("mcl:shulker", x + 0.5, y, z + 0.5) then engine.set_block(x, y, z, "air") end
    end })

mcl.summonable = mcl.summonable or {}
mcl.summonable.shulker = 0.1

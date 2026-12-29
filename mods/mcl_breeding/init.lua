-- Breeding (1.0). Feed two grown animals of a kind what they like and they have a young one, which grows up in
-- twenty minutes. Animals follow whoever holds their food.
-- A mob joins in with:  mcl.breeding.setup("mcl:cow", def, { food = { wheat = true }, look = function(self) ... end })
--   food    what it is fed            look(self)     puts on the model that suits self.data.baby
--   ready(self, player, item)  may it fall in love now?         child(a, b) -> data for the young one
mcl.breeding = {}
local B = mcl.breeding
mcl.on_bred = mcl.on_bred or {}          -- (who fed them, the creature's kind), where the world runs
local GROW, LOVE, REST = 1200, 30, 300          -- seconds
local floor, random = math.floor, math.random

local holding = {}                              -- player -> the item in their hand
function mcl.world_cmd.holding(who, item) holding[who] = tostring(item or "") end
function mcl.held_of(who) return holding[who] end     -- (what a player has in hand, as the world knows it)
local told, since = nil, 0
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not (engine.is_in_game and engine.is_in_game()) then told = nil return end
    since = since + (dt or 0)
    local name = hotbar.get_slot(hotbar.get_active_slot()) or ""
    if name ~= told or since > 5 then told, since = name, 0; mcl.ask_world("holding", name) end
end

function mcl.game_cmd.hearts(x, y, z)
    if particles and particles.spawn then
        particles.spawn({ pos = { x, y, z }, texture = "mcl_heart_particle.png", amount = 7, spread = { 0.5, 0.3, 0.5 },
            velocity = { 0, 0.5, 0 }, gravity = 0, life = 1.0, size = 0.18, glow = true })
    end
end
local function hearts(self)
    local x, y, z = self:get_pos()
    mcl.tell_all("hearts", x, y + (self.data.baby and 0.7 or 1.3), z)
end

local function size(self) self:set_hitbox_scale(self.data.baby and 0.5 or 1) end

local function walk_to(self, x, y, z, speed, dt)
    self.plan = (self.plan or 0) - dt
    if self.plan <= 0 then
        self.plan = 0.5
        if not self:go_to(x, y, z, speed) then self:walk_to(x, z, speed, 1) end
    end
end

function B.setup(kind, def, o)
    local step, click, death, spawned = def.on_step, def.on_right_click, def.on_death, def.on_spawn

    def.on_spawn = function(self, data)
        if data and data.baby then self.data.baby = data.baby == true and GROW or data.baby end
        if data and data.colour then self.data.colour = data.colour end
        if data and data.owner then self.data.owner, self.data.collar, self.data.hp = data.owner, data.collar, data.hp end
        if spawned then return spawned(self, data) end
    end

    local function courting(self, dt)
        local d = self.data
        local x, y, z = self:get_pos()
        local mate, near = nil, 9
        for _, e in ipairs(entities.in_radius(x, y, z, 8, kind)) do
            if e.id ~= self.id and (e.love or 0) > 0 and not e.data.baby then
                local far = self:distance_to(e:get_pos())
                if far < near then mate, near = e, far end
            end
        end
        if not mate then
            self.together = 0
            self:stop()
        elseif near > 1.6 then
            self.together = 0
            local mx, my, mz = mate:get_pos()
            walk_to(self, mx, my, mz, 1.2, dt)
        else
            self:stop()
            self.together = (self.together or 0) + dt
            if self.together >= 2.5 then
                self.love, mate.love, self.together, mate.together = 0, 0, 0, 0
                d.cool, mate.data.cool = REST, REST
                local mx, _, mz = mate:get_pos()
                local young = o.child and o.child(self, mate) or {}
                young.baby = GROW
                entities.spawn(kind, (x + mx) / 2, y + 0.1, (z + mz) / 2, young)
                local fed = self.lover or mate.lover
                if fed then mcl.fire(mcl.on_bred, fed, kind) end
                if experience and experience.drop then experience.drop(x, y + 0.5, z, random(1, 7)) end
                hearts(self)
            end
        end
    end

    def.on_step = function(self, dt)
        local d = self.data
        if not self.grown_look then                       -- (first step after spawning or loading)
            self.grown_look = true
            size(self)
            if d.baby then o.look(self) end
        end
        if d.baby then
            d.baby = d.baby - dt
            if d.baby <= 0 then d.baby = nil; size(self); o.look(self) end
        end
        if d.cool then d.cool = d.cool > dt and d.cool - dt or nil end
        if self.rider then return step(self, dt) end     -- (ridden: the rider steers, nothing tempts it away)
        if self.flee then self.love = 0 end
        if (self.love or 0) > 0 then
            self.love = self.love - dt
            self.sigh = (self.sigh or 0) - dt
            if self.sigh <= 0 then self.sigh = 0.8; hearts(self) end
            courting(self, dt)
            if o.animate then o.animate(self) end
            return
        end
        if not self.flee and (not o.tempted or o.tempted(self)) then
            -- follows whoever holds its food
            local x, y, z = self:get_pos()
            for _, p in ipairs(entities.get_players()) do
                local far = self:distance_to(p.x, p.y, p.z)
                if (o.food[holding[p.name] or ""] or (o.tempt and o.tempt[holding[p.name] or ""])) and far < 10 then
                    if far > 2.2 then walk_to(self, p.x, p.y, p.z, 1.3, dt) else self:stop(); self:look_at(p.x, p.z) end
                    if o.animate then o.animate(self) end
                    return
                end
            end
            -- a young one keeps near a grown one
            if d.baby then
                local parent, near = nil, 12
                for _, e in ipairs(entities.in_radius(x, y, z, 12, kind)) do
                    local far = self:distance_to(e:get_pos())
                    if not e.data.baby and far < near then parent, near = e, far end
                end
                if parent and near > 3 then
                    local px, py, pz = parent:get_pos()
                    walk_to(self, px, py, pz, 1.2, dt)
                    if o.animate then o.animate(self) end
                    return
                end
            end
        end
        return step(self, dt)
    end

    def.on_right_click = function(self, player, item)
        -- (1.8) food given to a young one takes a tenth off the time it has left to grow
        if self.data.baby then
            for _, f in ipairs(o.food or {}) do
                if f == item then
                    self.data.baby = self.data.baby * 0.9
                    if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end
                    hearts(self)
                    return true
                end
            end
        end
        local d = self.data
        if o.food[item or ""] and not d.baby and not d.cool and (self.love or 0) <= 0
           and (not o.ready or o.ready(self, player, item)) then
            self.love, self.sigh, self.flee = LOVE, 0, nil
            self.lover = player
            if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end
            hearts(self)
            return true
        end
        if d.baby and (item == "bucket" or item == "bowl" or item == "shears" or item == "saddle") then return true end
        if click then return click(self, player, item) end
        return false
    end

    def.on_death = function(self, ...)
        if self.data.baby then self:remove() return true end      -- (young ones leave nothing behind)
        if death then return death(self, ...) end
    end
    return def
end

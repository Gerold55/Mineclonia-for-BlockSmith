-- Ocelots and cats (1.2). Wild ocelots live in the jungle and are shy: hold a raw fish and one comes to you,
-- and may be tamed with it. A cat follows you or sits as you tell it, and creepers keep well away from it.
local floor, random = math.floor, math.random

local function player_at(name)
    for _, p in ipairs(entities.get_players()) do if p.name == name then return p end end
end
local function voice(self, kind)
    local list = mcl.mob_sound_names(kind == "cat" and "cat" or "ocelot", "idle")
    if #list == 0 then list = mcl.mob_sound_names("cat", "idle") end
    if #list > 0 then
        local x, y, z = self:get_pos()
        mcl.sound(list[random(#list)], { x, y + 0.5, z }, 0.7, 0.95 + random() * 0.1)
    end
end
local function look(self)
    local d = self.data
    local texture = d.owner and "mcl_cat.png" or "mcl_ocelot.png"
    local shown = texture .. (d.baby and " young" or "")
    if shown ~= self.shown then
        self.shown = shown
        self:set_model("ocelot.geo.json", texture)
        self:set_scale(d.baby and 0.5 or 0.85)
    end
end
local function pose(self)
    self:set_animation(self.data.sit and "sit" or self:path_state() == "following" and "walk" or "stand")
end
local function chase(self, x, y, z, speed, dt)
    self.plan = (self.plan or 0) - dt
    if self.plan <= 0 then self.plan = 0.4; if not self:go_to(x, y, z, speed) then self:walk_to(x, z, speed, 1) end end
end
local function beside(self, p)
    for _ = 1, 12 do
        local x, z = floor(p.x) + random(-2, 2), floor(p.z) + random(-2, 2)
        for dy = 1, -2, -1 do
            local y = floor(p.y) + dy
            if engine.is_opaque(x, y - 1, z) and engine.get_block_name(x, y, z) == "air" then
                self:stop(); self:set_pos(x + 0.5, y, z + 0.5)
                return
            end
        end
    end
end

local function step(self, dt)
    local d = self.data
    local x, y, z = self:get_pos()
    self.quiet = (self.quiet or random() * 12) - dt
    if self.quiet <= 0 then self.quiet = 10 + random() * 16; voice(self, d.owner and "cat" or "ocelot") end
    if d.owner then
        local p = player_at(d.owner)
        if d.sit or not p then self:stop()
        else
            local far = self:distance_to(p.x, p.y, p.z)
            if far > 12 then beside(self, p)
            elseif far > 4 then chase(self, p.x, p.y, p.z, 3.4, dt)
            elseif self:path_state() == "following" and far < 3 then self:stop() end
        end
    else
        local name, px, _, pz = entities.nearest_player(x, y, z, 7)
        if name and not mcl.player_creative(name) then              -- shy (the fish is seen to by breeding)
            local away = math.atan(z - pz, x - px) + (random() - 0.5) * 0.6
            chase(self, x + math.cos(away) * 8, y, z + math.sin(away) * 8, 3.8, dt)
        elseif self:path_state() ~= "following" then
            self.wait = (self.wait or 0) - dt
            if self.wait <= 0 then self.wait = 3 + random() * 6; self:wander(8, 1.1) end
        end
    end
    look(self)
    pose(self)
end

local cat = {
    hitbox = { 0.6, 0.7 }, health = 10, model = "ocelot.geo.json", texture = "mcl_ocelot.png",
    animations = "ocelot.animation.json", scale = 0.85, despawn = false, drops = {},
    on_step = step,
    on_death = function(self, killer) mcl.pet_died(self, "cat", killer) end,
    on_right_click = function(self, player, item)
        local d = self.data
        local function used() if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end end
        if not d.owner then
            if item ~= "fish" and item ~= "salmon" and item ~= "clownfish" and item ~= "pufferfish" then return false end
            used()
            local x, y, z = self:get_pos()
            local yes = random(3) == 1
            if yes then
                d.owner, d.sit = player, true
                self:stop()
                mcl.fire(mcl.on_tamed, player)
                look(self); pose(self)
            end
            mcl.tell_all("wolf_fx", x, y, z, yes)                    -- hearts for yes, smoke for no
            return true
        end
        if d.owner ~= player then return false end
        d.sit = not d.sit
        self:stop(); pose(self)
        return true
    end,
    on_punch = function(self)
        voice(self, self.data.owner and "cat" or "ocelot")
        self.data.sit = false
    end,
}
mcl.breeding.setup("mcl:ocelot", cat, { food = { fish = true, salmon = true, clownfish = true, pufferfish = true }, look = look, animate = pose,
    ready = function(self, player) return self.data.owner == player and not self.data.sit end,
    tempted = function(self) return not self.data.owner end,
    child = function(a) return { owner = a.data.owner } end })
entities.register("mcl:ocelot", cat)

-- creepers will not come near a cat or an ocelot
local creeper = entities._defs and entities._defs["mcl:creeper"]
if creeper then
    local walk = creeper.on_step
    creeper.on_step = function(self, dt, ...)
        self.cat_look = (self.cat_look or random()) - dt
        if self.cat_look <= 0 then
            self.cat_look = 0.5
            local x, y, z = self:get_pos()
            self.scared_of = entities.in_radius(x, y, z, 6, "mcl:ocelot")[1]
        end
        local c = self.scared_of
        if c and c:is_alive() then
            local x, y, z = self:get_pos()
            local cx, _, cz = c:get_pos()
            local away = math.atan(z - cz, x - cx)
            self.fuse = nil
            chase(self, x + math.cos(away) * 7, y, z + math.sin(away) * 7, 3, dt)
            self:set_animation("walk")
            return
        end
        return walk(self, dt, ...)
    end
end

-- ocelots appear in jungles, on the ground or up in the leaves
local since = 0
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not (mcl.playing() and mcl.authority() and biome_at) then return end
    since = since + (dt or 0)
    if since < 5 then return end
    since = 0
    for _, p in ipairs(entities.get_players()) do
        local a, far = random() * math.pi * 2, 24 + random() * 30
        local x, z = floor(p.x + math.cos(a) * far), floor(p.z + math.sin(a) * far)
        if biome_at(x, z):find("^jungle") and #entities.in_radius(x, 70, z, 64, "mcl:ocelot") < 3 then
            for y = 110, 55, -1 do
                local n = engine.get_block_name(x, y, z)
                if n ~= "air" then
                    if (n == "grass" or n == "jungle_leaves") and engine.get_block_name(x, y + 2, z) == "air" then
                        for _ = 1, random(1, 2) do entities.spawn("mcl:ocelot", x + 0.5, y + 1, z + 0.5) end
                    end
                    break
                end
            end
        end
    end
end

mcl.summonable.ocelot = 1
local previous_chat = on_chat_command
function on_chat_command(text, ...)
    if text:match("^/?summon%s+ocelot") then mcl.ask_world("summon", "ocelot") return true end
    if previous_chat then return previous_chat(text, ...) end
    return false
end

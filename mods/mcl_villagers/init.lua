-- Villagers (1.0): farmers, librarians, priests, smiths and butchers. One moves into each house of a village.
-- By day they stroll about; at dusk they go home, opening and shutting the door; they run from zombies.
-- (Trading came in 1.3.)
local floor, random = math.floor, math.random
-- what a village's houses were once said to hold, and the trade it now means (1.14 takes trades from job sites)
local OLD = { farmer = "farmer", librarian = "librarian", priest = "cleric", smith = "toolsmith", butcher = "butcher" }
local DOOR = setmetatable({}, { __index = function(_, n) return mcl.DOORS[n] ~= nil end })

local function voice(self, event, pitch)
    local list = mcl.mob_sound_names("villager", event)
    if #list > 0 then
        local x, y, z = self:get_pos()
        mcl.sound(list[random(#list)], { x, y + 1.5, z }, 0.8, (pitch or 1) * (0.95 + random() * 0.1))
    end
end

local function night() local t = sky.get_time() return t > 0.04 and t < 0.5 end

local function head_for(self, x, y, z, speed, dt)
    self.plan = (self.plan or 0) - dt
    if self.plan <= 0 then
        self.plan = 0.6
        if not self:go_to(x, y, z, speed) then self:walk_to(x, z, speed, 1) end
    end
end

local function indoors(home, x, z)
    local ox, oz, ix, iz = home.outside[1], home.outside[2], home.inside[1], home.inside[2]
    return (x - ox - 0.5) * (ix - ox) + (z - oz - 0.5) * (iz - oz) > 1.4 * math.sqrt((ix - ox) ^ 2 + (iz - oz) ^ 2)
        and (x - ix - 0.5) ^ 2 + (z - iz - 0.5) ^ 2 < 9
end

-- (1.14) they open wooden doors on the way anywhere, and shut them behind: paths are planned through them
local door_names
local function openable()
    if not door_names then
        door_names = {}
        for n in pairs(mcl.DOORS) do if not n:find("iron", 1, true) then door_names[#door_names + 1] = n end end
    end
    return door_names
end
local function swing_door(x, y, z, open)
    for dy = -1, 1 do
        local name = engine.get_block_name(x, y + dy, z)
        if DOOR[name] and not name:find("iron", 1, true) then
            local meta = engine.get_metadata(x, y + dy, z)
            if (meta & 4 ~= 0) ~= open then
                engine.set_block_meta(x, y + dy, z, name, meta ~ 4)
                if name:find("bottom", 1, true) then
                    mcl.sound(open and "doors_door_open" or "doors_door_close", { x + 0.5, y + dy + 0.5, z + 0.5 }, 0.6)
                end
            end
        end
    end
end
local function doors(self)
    if not self.opens_doors then self.opens_doors = true; self:set_path_through(openable()) end
    local x, y, z = self:get_pos()
    -- in a doorway there is no room to shove past each other (two wedged in it for good): no pushing there
    local by_door = false
    for ox = -1, 1 do
        for oz = -1, 1 do
            if DOOR[engine.get_block_name(floor(x) + ox, floor(y + 0.1), floor(z) + oz)] then by_door = true end
        end
    end
    if by_door ~= (self.by_door or false) then self.by_door = by_door; self:set_pushable(not by_door) end
    local d = self.opened                -- one it opened: shut it once it is clear of it
    if d and ((x - d[1] - 0.5) ^ 2 + (z - d[3] - 0.5) ^ 2 > 1.7 or math.abs(y - d[2]) > 1.5) then
        swing_door(d[1], d[2], d[3], false)
        self.opened = nil
    end
    if self:path_state() ~= "following" then return end
    local vx, _, vz = self:get_velocity()
    local l = math.sqrt((vx or 0) ^ 2 + (vz or 0) ^ 2)
    local yaw = math.rad(self:get_yaw())
    local dx, dz = math.cos(yaw), math.sin(yaw)
    if l > 0.2 then dx, dz = vx / l, vz / l end
    for _, far in ipairs({ 0.3, 0.75 }) do
        local cx, cy, cz = floor(x + dx * far), floor(y + 0.1), floor(z + dz * far)
        local name = engine.get_block_name(cx, cy, cz)
        if DOOR[name] and not name:find("iron", 1, true) and engine.get_metadata(cx, cy, cz) & 4 == 0 then
            if self.opened then swing_door(self.opened[1], self.opened[2], self.opened[3], false) end
            swing_door(cx, cy, cz, true)
            self.opened = { cx, cy, cz }
            return
        end
    end
end

-- in or out through the door: to the other side of it (the path goes through the doorway)
local function pass(self, home, goal, dt)
    local x, y, z = self:get_pos()
    local finish = goal == "inside" and home.inside or home.outside
    if self.passing ~= goal then self.passing, self.passed, self.plan = goal, 0, 0 end
    self.passed = self.passed + dt
    if (x - finish[1] - 0.5) ^ 2 + (z - finish[2] - 0.5) ^ 2 < 0.4 and math.abs(y - home.y) < 1.2 then
        self.passing, self.stuck = nil, 0
        self:stop()
        return
    end
    head_for(self, finish[1] + 0.5, home.y, finish[2] + 0.5, 1.5, dt)
    if self.passed > 15 then                     -- (caught on something for good: put it there)
        self.stuck, self.passed = (self.stuck or 0) + 1, 0
        if self.stuck >= 3 then self.stuck = 0; self:set_pos(finish[1] + 0.5, home.y, finish[2] + 0.5) end
    end
end

-- (1.8) farmers reap what is ripe, sow it again, and share the food round
local RIPE = { wheat_7 = "wheat_0", carrots_3 = "carrots_0", potatoes_3 = "potatoes_0", beetroot_3 = "beetroot_0" }
local function farm(self, dt, x, y, z)
    local d = self.data
    self.seek = (self.seek or random() * 3) - dt
    if self.crop then
        local c = self.crop
        local name = engine.get_block_name(c[1], c[2], c[3])
        self.tries = (self.tries or 0) + dt
        if not RIPE[name] or self.tries > 12 then self.crop = nil
        elseif (x - c[1] - 0.5) ^ 2 + (z - c[3] - 0.5) ^ 2 < 2.6 then
            self:stop(); self:look_at(c[1] + 0.5, c[3] + 0.5)
            engine.set_block(c[1], c[2], c[3], RIPE[name])
            d.food = math.min(48, (d.food or 0) + 4)
            self.crop = nil
        elseif self:path_state() ~= "following" then self:go_to(c[1] + 0.5, c[2], c[3] + 0.5, 1.2) end
        return true
    end
    if self.seek > 0 then return false end
    self.seek = 3
    -- (1.16) spare seed goes into a composter nearby, and the bone meal onto the crop
    if (d.food or 0) > 24 and mcl.compost then
        local cx, cy, cz = math.floor(x), math.floor(y + 0.2), math.floor(z)
        for dx = -3, 3 do
            for dz = -3, 3 do
                for dy = -1, 1 do
                    local b = engine.get_block_name(cx + dx, cy + dy, cz + dz)
                    if b == "composter_8" then
                        engine.set_block(cx + dx, cy + dy, cz + dz, "composter")
                        for ax = -4, 4 do
                            for az = -4, 4 do
                                local n = engine.get_block_name(cx + ax, cy, cz + az)
                                if (n:find("^wheat_[0-6]$") or n:find("^carrots_[0-2]$") or n:find("^potatoes_[0-2]$"))
                                   and mcl.fertilize then
                                    mcl.fertilize(cx + ax, cy, cz + az)
                                    return false
                                end
                            end
                        end
                        return false
                    end
                    if mcl.compost(cx + dx, cy + dy, cz + dz, "wheat_seeds") then d.food = d.food - 2 return false end
                end
            end
        end
    end
    if (d.food or 0) > 16 then                                   -- hand some to one who has little
        for _, e in ipairs(entities.in_radius(x, y, z, 8, "mcl:villager")) do
            if e.id ~= self.id and (e.data.food or 0) < 12 then
                e.data.food, d.food = (e.data.food or 0) + 12, d.food - 12
                break
            end
        end
    end
    local bx, by, bz = math.floor(x), math.floor(y + 0.2), math.floor(z)
    for dx = -4, 4 do
        for dz = -4, 4 do
            for dy = -1, 1 do
                if RIPE[engine.get_block_name(bx + dx, by + dy, bz + dz)] then
                    self.crop, self.tries = { bx + dx, by + dy, bz + dz }, 0
                    return true
                end
            end
        end
    end
    return false
end

-- ---- (1.14) outfits, job sites, beds and the meeting bell ----
local TYPES = { { "desert", "desert" }, { "badlands", "desert" }, { "mesa", "desert" }, { "jungle", "jungle" },
    { "bamboo", "jungle" }, { "savanna", "savanna" }, { "snow", "snow" }, { "ice", "snow" }, { "frozen", "snow" },
    { "swamp", "swamp" }, { "taiga", "taiga" } }
local function type_at(x, z)
    local b = mcl.terrain and tostring(mcl.terrain.biome(floor(x), floor(z))) or ""
    for _, t in ipairs(TYPES) do if b:find(t[1]) then return t[2] end end
    return "plains"
end
local function dress(self)
    local d = self.data
    if not d.type then local x, _, z = self:get_pos() d.type = type_at(x, z) end
    local what = d.nitwit and "nitwit" or d.career or "none"
    self:set_model("villager.geo.json", "mcl_villager_" .. d.type .. "_" .. what .. "_"
        .. (d.career and (d.level or 1) or 1) .. ".png")
end

local function job_of(block)
    if not block then return end
    local j = mcl.job_sites and mcl.job_sites[block]
    if j then return j end
    if block:find("^cauldron") then return "leatherworker" end
    if block:find("^brewing_stand") then return "cleric" end
end
local claimed = {}                                  -- "x,y,z" -> the villager that works there
local function key(p) return p[1] .. "," .. p[2] .. "," .. p[3] end
local function free(p, self)
    local e = claimed[key(p)]
    return not e or e == self or not e:is_alive() or not e.data.site or key(e.data.site) ~= key(p)
end
-- the nearest block fitting `wanted` within reach, nearest rings first
local function search(x, y, z, reach, wanted)
    local bx, by, bz = floor(x), floor(y + 0.3), floor(z)
    for r = 1, reach do
        for dx = -r, r do
            for dz = -r, r do
                if math.max(math.abs(dx), math.abs(dz)) == r then
                    for dy = -2, 2 do
                        local p = { bx + dx, by + dy, bz + dz }
                        if wanted(engine.get_block_name(p[1], p[2], p[3]), p) then return p end
                    end
                end
            end
        end
    end
end

local function employment(self, dt)
    local d = self.data
    if d.baby or d.nitwit then return end
    self.job_in = (self.job_in or random() * 4) - dt
    if self.job_in > 0 then return end
    self.job_in = 4 + random() * 2
    local x, y, z = self:get_pos()
    -- (1.16) work is taken up by day and in peace, by walking to the block
    local t = sky.get_time()
    local may_take = t >= 0.5 and not (mcl.raid_near and mcl.raid_near(x, z))
    if d.site then
        local job = job_of(engine.get_block_name(d.site[1], d.site[2], d.site[3]))
        if not job or (d.career and job ~= d.career) then
            claimed[key(d.site)], d.site = nil, nil
            if (d.xp or 0) == 0 and not self.trading then              -- never traded: it forgets the trade
                d.career, d.job, d.offers, d.level = nil, nil, nil, nil
                self.redress = true
            end
        else claimed[key(d.site)] = self end
        return
    end
    if not d.career and OLD[d.job or ""] then d.career = OLD[d.job]; self.redress = true end
    if not may_take then return end
    local p = search(x, y, z, 12, function(block, at)
        local job = job_of(block)
        return job ~= nil and (not d.career or job == d.career) and free(at, self)
    end)
    if p then
        -- the one of that trade with the most experience has first call on it
        if d.career then
            for _, e in ipairs(entities.in_radius(p[1], p[2], p[3], 12, "mcl:villager")) do
                if e.id ~= self.id and e.data.career == d.career and not e.data.site and (e.data.xp or 0) > (d.xp or 0) then return end
            end
        elseif (x - p[1] - 0.5) ^ 2 + (z - p[3] - 0.5) ^ 2 > 3.2 or math.abs(y - p[2]) > 2 then
            self.job_in = 0.5
            head_for(self, p[1] + 0.5, p[2], p[3] + 0.5, 1.2, 0.5)
            return
        end
        d.site, claimed[key(p)] = p, self
        if not d.career then
            d.career = job_of(engine.get_block_name(p[1], p[2], p[3]))
            d.level, d.xp, d.offers = 1, 0, nil
            self.redress = true
        end
        mcl.tell_all("mood", p[1] + 0.5, p[3] + 0.5, true)
    end
end

local function day() return sky.get_time() end      -- 0 to 0.5 is night; sunrise 0.5, noon about 0.74
local function working() local t = day() return t >= 0.53 and t < 0.74 end
local function meeting() local t = day() return t >= 0.74 and t < 0.82 end

local function at_work(self, dt)
    local d = self.data
    local s = d.site
    if not s then return false end
    local x, y, z = self:get_pos()
    if (x - s[1] - 0.5) ^ 2 + (z - s[3] - 0.5) ^ 2 > 3.2 then
        head_for(self, s[1] + 0.5, s[2], s[3] + 0.5, 1.2, dt)
        return true
    end
    self:stop() self:look_at(s[1] + 0.5, s[3] + 0.5)
    self.work_noise = (self.work_noise or random() * 8) - dt
    if self.work_noise <= 0 then self.work_noise = 9 + random() * 9 voice(self, "idle", 0.9) end
    local today = floor((mcl.day_count and mcl.day_count()) or 0)
    if d.restock_day ~= today then d.restock_day, d.restocks = today, 0 end
    self.restock_in = (self.restock_in or 5) - dt
    if self.restock_in <= 0 then
        self.restock_in = 60
        if (d.restocks or 0) < 2 and mcl.restock and mcl.restock(self) then d.restocks = (d.restocks or 0) + 1 end
    end
    return true
end

local function to_meeting(self, dt)
    if self.bell == nil then
        local x, y, z = self:get_pos()
        self.bell = search(x, y, z, 24, function(block) return block == "bell" or block == "bell_wall" or block == "bell_ceiling" end) or false
    end
    local b = self.bell
    if not b then return false end
    if self:distance_to(b[1] + 0.5, b[2], b[3] + 0.5) > 4 then head_for(self, b[1] + 0.5, b[2], b[3] + 0.5, 1.1, dt)
    elseif self:path_state() ~= "following" then
        self.wait = (self.wait or 0) - dt
        if self.wait <= 0 then self.wait = 2 + random() * 4 self:wander(3, 0.8) end
    end
    return true
end

-- (1.15) a player wants the bed: whoever is in it gets up, and stays up a while
function mcl.world_cmd.bed_kick(who, x, y, z)
    if not mcl.near(who, x + 0.5, y + 0.5, z + 0.5, 8) then return end
    for _, e in ipairs(entities.in_radius(x + 0.5, y + 0.5, z + 0.5, 2.2, "mcl:villager")) do
        if e.abed then e.bed_kicked = 20 end
    end
end

-- into bed, and up again in the morning
local function get_up(self)
    if not self.abed then return end
    self.abed = nil
    if self.set_rotation then self:set_rotation(0, 0) end
end
local function sleep(self, home, dt)
    if self.abed then self:stop() return true end
    if self.bed == nil then
        self.bed = search(home.inside[1] + 0.5, home.y, home.inside[2] + 0.5, 4,
            function(block) return mcl.is_bed ~= nil and mcl.is_bed(block) and not block:find("head") or false end) or false
    end
    local b = self.bed
    if not b or not engine.get_block_name(b[1], b[2], b[3]):find("bed") then return false end
    local x, _, z = self:get_pos()
    if (x - b[1] - 0.5) ^ 2 + (z - b[3] - 0.5) ^ 2 > 2.3 then head_for(self, b[1] + 0.5, b[2], b[3] + 0.5, 1.2, dt) return true end
    self:stop()
    self.abed = true
    local ux, uz = 1, 0                                   -- which way the pillow is
    for _, o in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local n = engine.get_block_name(b[1] + o[1], b[2], b[3] + o[2])
        if n:find("bed") and n:find("head") then ux, uz = o[1], o[2] break end
    end
    self:set_pos(b[1] + 0.5 - ux * 0.4, b[2] + 0.6, b[3] + 0.5 - uz * 0.4)     -- feet at the foot end
    self:set_yaw(math.deg(math.atan(uz, ux)))
    if self.set_rotation then self:set_rotation(-90, 0) end     -- on its back
    return true
end

-- a bell rung: run for home
local alarmed = 0
if mcl.on_bell then
    table.insert(mcl.on_bell, function(x, y, z)
        for _, e in ipairs(entities.in_radius(x, y, z, 32, "mcl:villager")) do e.alarm = 15 end
    end)
end

local function step(self, dt)
    doors(self)
    local d = self.data
    local x, y, z = self:get_pos()
    if self.trading then                        -- stands still and looks at whoever is trading with it
        local px, _, pz = mcl.player_pos(self.trading)
        if px then
            self:stop(); self:look_at(px, pz)
            self:set_animation("idle")
            return
        end
    end
    self.quiet = (self.quiet or random() * 12) - dt
    if self.quiet <= 0 then self.quiet = 10 + random() * 20; voice(self, "idle") end
    self.look_round = (self.look_round or random()) - dt
    if self.look_round <= 0 then
        self.look_round = 0.5
        self.threat = entities.in_radius(x, y, z, 8, "mcl:zombie")[1]
    end
    local home = d.home
    employment(self, dt)
    if self.redress then self.redress = nil dress(self) end
    self.alarm = self.alarm and self.alarm - dt
    if self.alarm and self.alarm <= 0 then self.alarm = nil end
    self.bed_kicked = self.bed_kicked and self.bed_kicked > dt and self.bed_kicked - dt or nil
    if self.abed and (not night() or self.alarm or self.bed_kicked) then get_up(self) end
    if self.alarm and home then
        if not indoors(home, x, z) then pass(self, home, "inside", dt) else self:stop() end
    elseif self.threat and self.threat:is_alive() and not (home and indoors(home, x, z)) then
        local tx, _, tz = self.threat:get_pos()
        if home then pass(self, home, "inside", dt)
        else
            local away = math.atan(z - tz, x - tx)
            head_for(self, x + math.cos(away) * 6, y, z + math.sin(away) * 6, 2.4, dt)
        end
    elseif home and night() then
        if self.abed then self:stop()
        elseif not indoors(home, x, z) or self.passing == "inside" then pass(self, home, "inside", dt)
        elseif not self.bed_kicked and sleep(self, home, dt) then self.passing = nil
        elseif self:path_state() ~= "following" then
            self.wait = (self.wait or 0) - dt
            if self.wait <= 0 then self.wait = 5 + random() * 8; self:look_at(x + random() - 0.5, z + random() - 0.5) end
        end
    elseif home and (indoors(home, x, z) or self.passing == "outside") then
        pass(self, home, "outside", dt)
    elseif d.career == "farmer" and not d.baby and farm(self, dt, x, y, z) then
        self.passing = nil
    elseif working() and not d.baby and at_work(self, dt) then
        self.passing = nil
    elseif meeting() and to_meeting(self, dt) then
        self.passing = nil
    else
        self.passing = nil
        if self:path_state() ~= "following" then
            self.wait = (self.wait or 0) - dt
            if self.wait <= 0 then
                self.wait = 3 + random() * 7
                if home and self:distance_to(home.outside[1], home.y, home.outside[2]) > 24 then
                    self:go_to(home.outside[1] + 0.5, home.y, home.outside[2] + 0.5, 1.3)
                else self:wander(8, 1) end
            end
        end
    end
    self:set_animation(self:path_state() == "following" and "walk" or "idle")
end

-- ---- (1.4) how a village thinks of each player ----
-- Trading with its people raises it; hurting them or their golems lowers it. At -15 or less the village's golem
-- turns on that player. It runs from -30 to 10.
local GOLEM_TURNS = -15
function mcl.reputation(key, who) return tonumber(mcl.load("mcl:rep:" .. key .. ":" .. who)) or 0 end
local function village_of(x, z) if mcl.village_at then return (mcl.village_at(x, z)) end end
function mcl.change_reputation(x, z, who, by)
    if type(who) ~= "string" or who == "" then return end
    local key = village_of(x, z)
    if not key then return end
    mcl.save("mcl:rep:" .. key .. ":" .. who, tostring(math.max(-30, math.min(10, mcl.reputation(key, who) + by))))
    mcl.tell_all("mood", x, z, by > 0)
end
function mcl.disliked(x, z, who)
    local key = village_of(x, z)
    return key ~= nil and mcl.reputation(key, who) <= GOLEM_TURNS
end
function mcl.game_cmd.mood(x, z, liked)          -- green for pleased, dark red for angry
    if not (particles and particles.spawn) then return end
    local _, y = engine.get_player_position()
    for _, e in ipairs(entities.in_radius(x, y, z, 6, "mcl:villager")) do
        local ex, ey, ez = e:get_pos()
        if math.abs(ex - x) < 3 and math.abs(ez - z) < 3 then y = ey break end
    end
    for _ = 1, 8 do
        particles.spawn({ pos = { x + random() - 0.5, y + 1.7 + random() * 0.5, z + random() - 0.5 },
            velocity = { 0, 0.4 + random() * 0.3, 0 }, gravity = 0, life = 0.8 + random() * 0.6, size = 0.1,
            texture = "mcl_portal_particle_" .. random(4) .. ".png", glow = true,
            color = liked and { 0.3, 0.95, 0.3 } or { 0.8, 0.1, 0.1 } })
    end
end

entities.register("mcl:villager", {
    hitbox = { 0.6, 1.95 }, health = 20, model = "villager.geo.json", texture = "mcl_villager_farmer.png",
    animations = "villager.animation.json", scale = 0.94, despawn = false, drops = {},
    on_spawn = function(self, data)
        data = data or {}
        local d = self.data
        d.job, d.home, d.baby = d.job or data.job, d.home or data.home, d.baby or data.baby
        d.career, d.type = d.career or data.career, d.type or data.type
        if d.job == "nitwit" or (not d.job and not d.career and not d.baby and d.nitwit == nil and random(16) == 1) then d.nitwit = true end
        if d.nitwit == nil then d.nitwit = false end
    end,
    on_step = function(self, dt)
        if not self.dressed then
            self.dressed = true
            if not self.data.career and OLD[self.data.job or ""] then self.data.career = OLD[self.data.job] end
            dress(self)
            if self.data.baby then self:set_scale(0.5); self:set_hitbox_scale(0.5) end
        end
        local d = self.data
        if d.baby then                                          -- a child grows up
            d.baby = d.baby - dt
            if d.baby <= 0 then d.baby = nil; self:set_scale(0.94); self:set_hitbox_scale(1) end
        end
        step(self, dt)
    end,
    on_punch = function(self, player)
        voice(self, "hurt")
        local x, _, z = self:get_pos()
        mcl.change_reputation(x, z, player, -1)
    end,
    on_death = function(self, killer)
        voice(self, "death")
        local x, _, z = self:get_pos()
        mcl.change_reputation(x, z, killer, self.data.baby and -3 or -2)
        if mcl.village_mourn then mcl.village_mourn(x, z) end           -- (no children for a while)
    end,
    on_right_click = function(self, player)
        voice(self, "idle", 1.1)
        if mcl.stat then mcl.stat(player, "talked_villager") end                              -- (1.8)
        if mcl.trade_with and not self.data.baby then mcl.trade_with(self, player) end       -- (1.3)
        return true
    end,
})

-- ---- moving in: once for each village, when its houses are first there ----
local since = 0
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not (mcl.playing() and mcl.authority() and mcl.village_at) then return end
    since = since + (dt or 0)
    if since < 2 then return end
    since = 0
    for _, p in ipairs(entities.get_players()) do
        local key, centre, homes = mcl.village_at(p.x, p.z)
        if key and mcl.load("mcl:village:" .. key) ~= "settled" and (p.x - centre[1]) ^ 2 + (p.z - centre[3]) ^ 2 < 64 * 64 then
            local ready = #homes > 0
            for _, h in ipairs(homes) do
                -- (1.10: an overrun village has no doors, so its floors say whether it is there yet)
                if homes.zombie then
                    if engine.get_block_name(h.inside[1], h.y - 1, h.inside[2]) == "air" then ready = false break end
                elseif not DOOR[engine.get_block_name(h.door[1], h.y, h.door[2])] then ready = false break end
            end
            if ready then
                mcl.save("mcl:village:" .. key, "settled")
                for _, h in ipairs(homes) do
                    if homes.zombie then
                        local e = entities.spawn("mcl:zombie_villager", h.inside[1] + 0.5, h.y, h.inside[2] + 0.5)
                        if e then e.data.job = h.job e:set_persistent(true) end
                    else
                        entities.spawn("mcl:villager", h.outside[1] + 0.5, h.y, h.outside[2] + 0.5, { job = h.job, home = h })
                    end
                end
                if not homes.zombie then                               -- (1.14) village cats
                    for i = 1, #homes, 4 do
                        local h = homes[i]
                        local cat = entities.spawn("mcl:cat", h.outside[1] + 0.5, h.y, h.outside[2] + 0.5)
                        if cat then cat:set_persistent(true) end
                    end
                end
                if #homes >= 10 and not homes.zombie then          -- (1.2) a large village has an iron golem to watch over it
                    local h = homes[1]
                    entities.spawn("mcl:iron_golem", h.outside[1] + 0.5, h.y, h.outside[2] + 0.5,
                        { village = { centre[1] + 0.5, centre[3] + 0.5 } })
                end
            end
        end
    end
end

mcl.summonable.villager = 1
local previous_chat = on_chat_command
function on_chat_command(text, ...)
    if text:match("^/?summon%s+villager") then mcl.ask_world("summon", "villager") return true end
    if previous_chat then return previous_chat(text, ...) end
    return false
end

-- ---- (1.2) a village with empty houses has children: one more to each empty house, in time ----
mcl.village_breed = { first = 60, again = 300, grow = 1200 }          -- seconds
local wait = {}                                                     -- village -> time to the next child

local function empty_home(folk, homes)
    local taken = {}
    for _, e in ipairs(folk) do
        local h = e.data.home
        if h then taken[h.door[1] .. "," .. h.door[2]] = true end
    end
    for _, h in ipairs(homes) do
        if not taken[h.door[1] .. "," .. h.door[2]] and DOOR[engine.get_block_name(h.door[1], h.y, h.door[2])] then return h end
    end
end

function mcl.village_birth(centre, homes)          -- true if a child was born
    local folk = entities.in_radius(centre[1], centre[2], centre[3], 64, "mcl:villager")
    local home = empty_home(folk, homes)
    if not home or #folk >= #homes then return false end
    -- (1.8) both must be willing: from a good trade, or from having food put by
    local function willing(v) return not v.data.baby and (v.data.willing or (v.data.food or 0) >= 12) end
    local function spend(v)
        if v.data.willing then v.data.willing = nil else v.data.food = v.data.food - 12 end
    end
    for i, a in ipairs(folk) do
        if willing(a) then
            local ax, ay, az = a:get_pos()
            for j = i + 1, #folk do
                local b = folk[j]
                if willing(b) and a:distance_to(b:get_pos()) < 24 then
                    spend(a); spend(b)
                    entities.spawn("mcl:villager", ax, ay + 0.1, az,
                                   { home = home, baby = mcl.village_breed.grow })
                    mcl.tell_all("hearts", ax, ay + 2.2, az)
                    local bx, by, bz = b:get_pos()
                    mcl.tell_all("hearts", bx, by + 2.2, bz)
                    return true
                end
            end
        end
    end
    return false
end

function mcl.village_mourn(x, z)
    local key = village_of(x, z)
    if key then wait[key] = math.max(wait[key] or 0, 180) end
end

local tick = 0
local after_move_in = on_update
function on_update(dt, ...)
    if after_move_in then after_move_in(dt, ...) end
    if not (mcl.playing() and mcl.authority() and mcl.village_at) then return end
    tick = tick + (dt or 0)
    if tick < 5 then return end
    local passed, done = tick, {}
    tick = 0
    for _, p in ipairs(entities.get_players()) do
        local key, centre, homes = mcl.village_at(p.x, p.z)
        if key and not done[key] and mcl.load("mcl:village:" .. key) == "settled"
           and (p.x - centre[1]) ^ 2 + (p.z - centre[3]) ^ 2 < 64 * 64 then
            done[key] = true
            wait[key] = (wait[key] or mcl.village_breed.first) - passed
            if wait[key] <= 0 then
                wait[key] = mcl.village_birth(centre, homes) and mcl.village_breed.again or mcl.village_breed.first
            end
        end
    end
end

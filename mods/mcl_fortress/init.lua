-- Nether fortresses (1.0): nether brick bridges over the lava, with blaze spawners, a room of nether wart and
-- chests. A fortress is worked out from the seed and its region alone, so every chunk paints its own part.

local loot = require("loot")
local floor, max, min, random = math.floor, math.max, math.min, math.random
local NETHER, REGION, Y = "mcl:nether", 256, 60

-- ---- nether wart: grows on soul sand, with no light needed ----
for stage = 0, 2 do
    local tall = ({ [0] = 0.3125, 0.6875, 0.875 })[stage]       -- (1.9: its box grows with it)
    engine.register_block("nether_wart_" .. stage, 1, 1, 1, "mcl_nether_wart_stage" .. stage .. ".png", nil, {
        description = "Nether Wart", pattern = "plantlike", walkable = false, transparent = true, cutout = true,
        hardness = 0, waterloggable = false, in_creative = false,
        drops = stage == 2 and { { "nether_wart", 2, 4 } } or "nether_wart", pick = "nether_wart", selection_box = { 0, 0, 0, 1, tall, 1 },
    })
end
mcl.item("nether_wart", "Nether Wart")
engine.register_item_use("nether_wart", function(pointed)
    local u = pointed.under
    if not u or u.name ~= "soul_sand" or engine.get_block_name(u.x, u.y + 1, u.z) ~= "air" then return false end
    engine.set_block(u.x, u.y + 1, u.z, "nether_wart_0")
    mcl.sound("default_place_node", { u.x + 0.5, u.y + 1, u.z + 0.5 }, 0.6)
    if not engine.is_creative() then
        local slot = hotbar.get_active_slot()
        local name, count = hotbar.get_slot(slot)
        if count > 1 then hotbar.set_slot(slot, name, count - 1) else hotbar.set_slot(slot, "air", 0) end
    end
    engine.swing_hand()
    return true
end)
engine.register_random_tick({ label = "nether wart grows", nodenames = { "nether_wart_0", "nether_wart_1" },
    action = function(x, y, z, name)
        if random() < 0.3 and engine.get_block_name(x, y - 1, z) == "soul_sand" then
            engine.set_block(x, y, z, "nether_wart_" .. (tonumber(name:sub(-1)) + 1))
        end
    end })
engine.register_abm({ label = "nether wart needs soul sand", nodenames = { "nether_wart_0", "nether_wart_1", "nether_wart_2" },
    interval = 0.5, chance = 1, action = function(x, y, z, name)
        if engine.get_block_name(x, y - 1, z) == "soul_sand" then return end
        engine.set_block(x, y, z, "air")
        engine.drop_item("nether_wart", name == "nether_wart_2" and random(2, 4) or 1, x + 0.5, y + 0.3, z + 0.5)
    end })

-- ---- chests ----
loot.register("mcl:chests/fortress", { pools = { { rolls = { 2, 4 }, entries = {          -- (1.9)
    { item = "diamond", count = { 1, 3 }, weight = 5 }, { item = "iron_ingot", count = { 1, 5 }, weight = 5 },
    { item = "gold_ingot", count = { 1, 3 }, weight = 15 }, { item = "golden_sword", weight = 5 },
    { item = "golden_chestplate", weight = 5 }, { item = "flint_and_steel", weight = 5 },
    { item = "nether_wart", count = { 3, 7 }, weight = 5 }, { item = "saddle", weight = 10 },
    { item = "golden_horse_armor", weight = 8 }, { item = "iron_horse_armor", weight = 5 },
    { item = "diamond_horse_armor", weight = 3 }, { item = "obsidian", count = { 2, 4 }, weight = 2 },
} } } })
engine.register_block("loot_fortress", 1, 1, 1, "mcl_cobble.png", nil,
    { description = "Fortress Loot Mark", hardness = 2, drops = "", in_creative = false })
engine.register_abm({ label = "fortress chests are filled", nodenames = { "loot_fortress" }, interval = 1, chance = 1,
    action = function(x, y, z) mcl.fill_loot_chest(x, y, z, engine.get_metadata(x, y, z) or 0, "mcl:chests/fortress") end })

-- ---- the fortress of a region ----
local function hash(a, b, c, seed)
    local h = (a * 374761393 + b * 668265263 + c * 2147483647 + seed * 1442695041) & 0xffffffff
    h = ((h ~ (h >> 13)) * 1274126177) & 0xffffffff
    return ((h ~ (h >> 16)) & 0xffffff) / 0x1000000
end
local function centre(rx, rz, seed)
    return rx * REGION + 64 + floor(hash(rx, 1, rz, seed) * (REGION - 128)),
           rz * REGION + 64 + floor(hash(rx, 2, rz, seed) * (REGION - 128))
end

-- the boxes, in the order they are painted
local function plan(rx, rz, seed)
    local cx, cz = centre(rx, rz, seed)
    local ops = {}
    local function box(x1, y1, z1, x2, y2, z2, block, meta)
        ops[#ops + 1] = { min(x1, x2), y1, min(z1, z2), max(x1, x2), y2, max(z1, z2), block, meta }
    end
    local function pillar(x, z) box(x - 1, 24, z - 1, x + 1, Y - 1, z + 1, "nether_bricks") end
    local function deck(x1, z1, x2, z2)                    -- floor, room to walk and a fence all round
        box(x1, Y + 1, z1, x2, Y + 5, z2, "air")
        box(x1, Y - 1, z1, x2, Y, z2, "nether_bricks")
        box(x1, Y + 1, z1, x2, Y + 1, z1, "nether_brick_fence") box(x1, Y + 1, z2, x2, Y + 1, z2, "nether_brick_fence")
        box(x1, Y + 1, z1, x1, Y + 1, z2, "nether_brick_fence") box(x2, Y + 1, z1, x2, Y + 1, z2, "nether_brick_fence")
    end
    local reach = {}
    for d = 1, 4 do reach[d] = 28 + floor(hash(rx, 10 + d, rz, seed) * 16) end
    local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
    local ends = {}
    for d, v in ipairs(DIRS) do
        ends[d] = { cx + v[1] * (reach[d] + 4), cz + v[2] * (reach[d] + 4) }
    end
    -- the platforms first, then the bridges, which open their fences where they meet them
    deck(cx - 5, cz - 5, cx + 5, cz + 5)
    for d, e in ipairs(ends) do deck(e[1] - 4, e[2] - 4, e[1] + 4, e[2] + 4) pillar(e[1], e[2]) end
    for d, v in ipairs(DIRS) do
        local x1, z1, x2, z2 = cx + v[1] * 5, cz + v[2] * 5, ends[d][1] - v[1] * 4, ends[d][2] - v[2] * 4
        local sx, sz = v[2] ~= 0 and 2 or 0, v[1] ~= 0 and 2 or 0
        box(x1 - sx, Y + 1, z1 - sz, x2 + sx, Y + 5, z2 + sz, "air")
        box(x1 - sx, Y - 1, z1 - sz, x2 + sx, Y, z2 + sz, "nether_bricks")
        box(x1 - sx, Y + 1, z1 - sz, x2 - sx, Y + 1, z2 - sz, "nether_brick_fence")
        box(x1 + sx, Y + 1, z1 + sz, x2 + sx, Y + 1, z2 + sz, "nether_brick_fence")
        for i = 8, reach[d] - 4, 10 do pillar(cx + v[1] * i, cz + v[2] * i) end
    end
    pillar(cx, cz)
    -- two blaze platforms (east and west): a spawner on a step
    for d = 1, 2 do
        local x, z = ends[d][1], ends[d][2]
        box(x - 1, Y + 1, z - 1, x + 1, Y + 1, z + 1, "nether_bricks")
        box(x, Y + 2, z, x, Y + 2, z, "spawner", 5)
    end
    -- the wart room (south): walls, a roof and two beds of soul sand
    do
        local x, z = ends[3][1], ends[3][2]
        box(x - 4, Y + 1, z - 4, x + 4, Y + 4, z + 4, "nether_bricks")
        box(x - 3, Y + 1, z - 3, x + 3, Y + 3, z + 3, "air")
        box(x - 1, Y + 1, z - 4, x + 1, Y + 3, z - 4, "air")                  -- the way in
        for _, bx in ipairs({ x - 3, x + 2 }) do
            box(bx, Y, z - 2, bx + 1, Y, z + 3, "soul_sand")
            for wx = bx, bx + 1 do
                for wz = z - 2, z + 3 do
                    box(wx, Y + 1, wz, wx, Y + 1, wz, "nether_wart_" .. floor(hash(wx, 3, wz, seed) * 3))
                end
            end
        end
        box(x, Y + 1, z + 3, x, Y + 1, z + 3, "loot_fortress", 0)
    end
    -- and a chest at the north end
    box(ends[4][1], Y + 1, ends[4][2] - 2, ends[4][1], Y + 1, ends[4][2] - 2, "loot_fortress", 2)
    return ops
end

-- the seed the overworld's generator keeps, so that the generator and /locate (and a guest's) agree
local function fort_seed() return math.floor(tonumber(mcl.terrain.seed()) or 0) & 0xffffff end

local function paint(chunk, cx, cz)
    local seed = fort_seed()
    local ox, oz = cx * 16, cz * 16
    local rx, rz = floor(ox / REGION), floor(oz / REGION)
    local ids, metas = {}, {}
    for _, o in ipairs(plan(rx, rz, seed)) do
        local x1, z1 = max(o[1] - ox, 0), max(o[3] - oz, 0)
        local x2, z2 = min(o[4] - ox, 15), min(o[6] - oz, 15)
        if x1 <= x2 and z1 <= z2 then
            local name = o[7]
            ids[name] = ids[name] or engine.get_block_id(name)
            for x = x1, x2 do
                for z = z1, z2 do
                    for y = o[2], o[5] do
                        if o[8] then chunk:set_block_with_meta(x, y, z, ids[name], o[8])
                        else chunk:set_block(x, y, z, ids[name]) end
                    end
                end
            end
        end
    end
end
mcl.nether_decorate[#mcl.nether_decorate + 1] = paint

local locate = mcl.locate_structure
function mcl.locate_structure(what, x, z)
    if what ~= "fortress" then return locate(what, x, z) end
    local seed = fort_seed()
    local best, bx, bz
    local rx, rz = floor(x / REGION), floor(z / REGION)
    for i = -1, 1 do
        for k = -1, 1 do
            local px, pz = centre(rx + i, rz + k, seed)
            local d = (px - x) ^ 2 + (pz - z) ^ 2
            if not best or d < best then best, bx, bz = d, px, pz end
        end
    end
    return bx, bz, Y + 1
end

-- ---- blazes ----
local function voice(self, event, volume)
    local list = mcl.mob_sound_names("blaze", event)
    if #list == 0 then return end
    local x, y, z = self:get_pos()
    mcl.sound(list[random(#list)], { x, y + 1, z }, volume or 0.8)
end

entities.register("mcl:blaze_fireball", {
    hitbox = { 0.3, 0.3 }, health = 1000, gravity = false, collides = false, knockback = false, solid = false,
    despawn = true, model = "fireball.geo.json", texture = "mcl_fireball.png", scale = 0.25,
    on_spawn = function(self, v) if type(v) == "table" then self.vx, self.vy, self.vz = v[1], v[2], v[3] end self.life = 0 end,
    on_step = function(self, dt)
        if not self.vx then self:remove() return end
        self.life = self.life + dt
        local x, y, z = self:get_pos()
        local n = engine.get_block_name(floor(x), floor(y + 0.1), floor(z))
        if self.life > 4 or (n ~= "air" and n ~= "fire" and n ~= "nether_brick_fence") then self:remove() return end
        for _, p in ipairs(entities.get_players()) do
            local dx, dy, dz = p.x - x, p.y + 1 - y, p.z - z
            if dx * dx + dy * dy + dz * dz < 0.8 then
                entities.damage_player(p.name, 5, "You went up in flames")
                self:remove()
                return
            end
        end
        self:set_velocity(self.vx, self.vy, self.vz)
    end,
})

entities.register("mcl:blaze", {
    hitbox = { 0.6, 1.8 }, health = 20, gravity = false, despawn = true,
    model = "blaze.geo.json", texture = "mcl_blaze.png", drops = { { "blaze_rod", 0, 1 } },
    on_spawn = function(self) self.cooldown, self.shots, self.turn = 3, 0, 0 end,
    on_punch = function(self) voice(self, "hurt") end,
    on_death = function(self, killer)
        voice(self, "death")
        if killer and killer ~= "" then local x, y, z = self:get_pos() experience.drop(x, y + 0.5, z, 10) end
    end,
    on_step = function(self, dt)
        self.spin = ((self.spin or 0) + dt * 90) % 360
        self.quiet = (self.quiet or random() * 6) - dt
        if self.quiet <= 0 then self.quiet = 4 + random() * 6; voice(self, "idle", 0.6) end
        local x, y, z = self:get_pos()
        local name, px, py, pz = entities.nearest_player(x, y, z, 24)
        local sees = name and entities.line_of_sight(x, y + 1.4, z, px, py + 1.2, pz)
        local low = engine.get_block_name(floor(x), floor(y - 0.6), floor(z)) ~= "air"
        self.turn = self.turn - dt
        if self.turn <= 0 then self.turn = 1 + random() * 2; self.dx, self.dz = random() - 0.5, random() - 0.5 end
        local vx, vy, vz = self.dx or 0, low and 0.8 or -0.4, self.dz or 0
        if sees then
            self:look_at(px, pz)
            if y < py + 1.5 then vy = 1.2 elseif y > py + 3.5 then vy = -0.6 else vy = 0 end
            if self:distance_to(px, py, pz) > 8 then
                local l = max(0.1, math.sqrt((px - x) ^ 2 + (pz - z) ^ 2))
                vx, vz = (px - x) / l * 1.5, (pz - z) / l * 1.5
            end
            self.cooldown = self.cooldown - dt
            if self.cooldown <= 0 then                                       -- three in a burst, then a rest
                self.shots = self.shots + 1
                self.cooldown = self.shots >= 3 and 4 or 0.35
                if self.shots >= 3 then self.shots = 0 end
                local dx, dy, dz = px - x, py + 1 - (y + 1.2), pz - z
                local l = max(0.1, math.sqrt(dx * dx + dy * dy + dz * dz))
                entities.spawn("mcl:blaze_fireball", x + dx / l, y + 1.2 + dy / l, z + dz / l,
                    { dx / l * 12, dy / l * 12, dz / l * 12 })
                voice(self, "attack", 0.7)
                mcl.sound("mobs_fireball", { x, y + 1, z }, 0.5)
            end
            if self:distance_to(px, py, pz) < 1.4 and (self.bite or 0) <= 0 then
                self.bite = 1
                entities.damage_player(name, 6, "A blaze got you", self.id)
            end
        else
            self:set_yaw(self.spin)
        end
        self.bite = max(0, (self.bite or 0) - dt)
        self:set_velocity(vx, vy, vz)
    end,
})
entities.register_spawn({ name = "mcl:blaze", on = { "nether_bricks" }, max_light = 15, when = "any",
    chance = 0.02, group = { 1, 2 }, max_nearby = 3, dimensions = { NETHER } })

mcl.summonable.blaze = 1
local previous_chat = on_chat_command
function on_chat_command(text, ...)
    if text:match("^/?summon%s+blaze$") then mcl.ask_world("summon", "blaze") return true end
    if previous_chat then return previous_chat(text, ...) end
    return false
end

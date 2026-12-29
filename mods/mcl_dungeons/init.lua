-- Dungeons, as in Alpha: a small cobblestone room underground with a monster spawner in the middle and
-- one or two chests. The world generator only leaves a mark; the room is built round it afterwards, once
-- the caves have been carved, so a cave that runs into a room becomes its way in.

local loot = require("loot")
local containers = require("containers")

engine.register_block("mossy_cobble", 1, 1, 1, "mcl_mossy_cobble.png", nil,
    { description = "Mossy Cobblestone", hardness = 2, tool = "pickaxe" })
engine.register_block("spawner", 1, 1, 1, "mcl_spawner.png", nil,
    { description = "Monster Spawner", hardness = 5, tool = "pickaxe", transparent = true, cutout = true, drops = "" })
-- the mark ("bedrock" in its name keeps the cave carver off it)
engine.register_block("dungeon_seed_bedrock", 1, 1, 1, "mcl_cobble.png", nil,
    { description = "Dungeon Mark", hardness = 2, drops = "cobble", in_creative = false })

mcl.item("golden_apple", "Golden Apple")
mcl.shaped("golden_apple", 1, { "nnn", "nan", "nnn" }, { n = "gold_ingot", a = "apple" })           -- (ingots since 1.6)
-- the enchanted one (1.3): a whole block of gold each side; it shimmers
mcl.item("enchanted_golden_apple", "Enchanted Golden Apple")
-- (1.9: the enchanted one can no longer be crafted - it is only found)
if engine.add_glint_rule then engine.add_glint_rule(function(name) return name == "enchanted_golden_apple" end) end

local function e(item, weight, lo, hi) return { item = item, weight = weight, count = lo and { lo, hi or lo } or nil } end
loot.register("mcl:chests/dungeon", { pools = {                       -- (1.9's three pools)
    { rolls = { 1, 3 }, entries = { e("saddle", 20), e("golden_apple", 15), e("enchanted_golden_apple", 2), e("disc_1", 15),
        e("disc_2", 15), e("name_tag", 20), e("golden_horse_armor", 10), e("iron_horse_armor", 15),
        e("diamond_horse_armor", 5), e("enchanted_book", 10) } },
    { rolls = { 1, 4 }, entries = { e("iron_ingot", 10, 1, 4), e("gold_ingot", 5, 1, 4), e("bread", 20), e("wheat", 20, 1, 4),
        e("bucket", 10), e("redstone", 15, 1, 4), e("coal", 15, 1, 4), e("melon_seeds", 10, 2, 4), e("pumpkin_seeds", 10, 2, 4),
        e("beetroot_seeds", 10, 2, 4) } },
    { rolls = 3, entries = { e("bone", 10, 1, 8), e("gunpowder", 10, 1, 8), e("rotten_flesh", 10, 1, 8), e("string", 10, 1, 8) } },
} })

local MOBS = { [0] = "zombie", "skeleton", "spider", "cave_spider", "silverfish", "blaze" }    -- (spawner metadata)

local function fill_chest(x, y, z, facing, list)
    engine.set_block(x, y, z, "chest")
    engine.set_block_meta(x, y, z, "chest", facing)
    for _, o in ipairs({ { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }) do     -- (a sunken chest)
        if engine.get_block_name(x + o[1], y + o[2], z + o[3]) == "water" then engine.set_waterlogged(x, y, z, true) break end
    end
    local c = containers.at(x, y, z)
    c:resize("main", 27)
    list = list or "mcl:chests/dungeon"
    mcl.save("mcl:unopened:" .. math.floor(x) .. "," .. math.floor(y) .. "," .. math.floor(z), list)     -- (until somebody first opens it)
    list = mcl.loot_replaced and mcl.loot_replaced[list] or list      -- (1.13: a data pack's table instead)
    for _, s in ipairs(loot.roll(list) or {}) do
        -- scattered: into any empty slot, a stack at a time
        local left, book = s.count, s.item == "enchanted_book" and mcl.random_book_meta
        while left > 0 do
            local free = {}
            for i = 1, 27 do if not c:stack("main", i) then free[#free + 1] = i end end
            if #free == 0 then break end
            local n = math.min(left, (mcl.max_stack and mcl.max_stack(s.item)) or 64)
            if book then n = 1 end                                    -- (each with its own enchantment)
            local special = mcl.loot_meta and mcl.loot_meta[s.item]      -- (items that are made for the place: maps)
            c:set_stack("main", free[math.random(#free)], s.item, n, special and special(x, z) or book and (book()) or nil)
            left = left - n
        end
    end
end

mcl.fill_loot_chest = fill_chest      -- (villages, strongholds, mineshafts)

-- The room round the mark at x, y, z (the spawner's place: one above the floor)
local function build(x, y, z)
    local r = math.random() < 0.5 and 3 or 4                  -- 5x5 or 7x7 inside
    local roll = math.random()
    local kind = roll < 0.5 and 0 or roll < 0.75 and 1 or 2
    for dx = -r, r do
        for dz = -r, r do
            local edge = math.abs(dx) == r or math.abs(dz) == r
            engine.set_block(x + dx, y - 1, z + dz, math.random() < 0.6 and "mossy_cobble" or "cobble")
            for dy = 0, 3 do
                local bx, by, bz = x + dx, y + dy, z + dz
                if edge then                                   -- a wall only where there is rock: a cave stays open
                    if engine.get_block_name(bx, by, bz) ~= "air" then engine.set_block(bx, by, bz, "cobble") end
                else
                    engine.set_block(bx, by, bz, "air")
                end
            end
            if engine.get_block_name(x + dx, y + 4, z + dz) ~= "air" then engine.set_block(x + dx, y + 4, z + dz, "cobble") end
        end
    end
    for dx = -3, 3, 6 do                                      -- cobwebs in the high corners
        for dz = -3, 3, 6 do
            for dy = 1, 2 do
                if math.random() < 0.6 and engine.get_block_name(x + dx, y + dy, z + dz) == "air" then
                    engine.set_block(x + dx, y + dy, z + dz, "cobweb")
                end
            end
        end
    end
    engine.set_block(x, y, z, "spawner")
    engine.set_block_meta(x, y, z, "spawner", kind)
    -- chests against different walls, facing into the room (meta 0 north, 1 east, 2 south, 3 west)
    local i = r - 1
    local spots = { { 0, i, 0 }, { -i, 0, 1 }, { 0, -i, 2 }, { i, 0, 3 } }
    for _ = 1, math.random(1, 2) do
        local s = table.remove(spots, math.random(#spots))
        fill_chest(x + s[1], y, z + s[2], s[3])
    end
end
mcl.build_dungeon = build

engine.register_abm({
    label = "a dungeon is built round its mark", nodenames = { "dungeon_seed_bedrock" }, interval = 1, chance = 1,
    action = function(x, y, z) build(x, y, z) end,
})

-- ---- the spawner ----
local RANGE, NEARBY, CAP = 16, 6, 6
local live = {}          -- "x,y,z" -> what is going on in one spawner
local models = {}
local clock = 0

local function key(x, y, z) return x .. "," .. y .. "," .. z end

-- (1.4.6) a spawner may make several differently set up creatures, some more often than others. Another mod (or a
-- structure) registers a kind under a number of its own (6 to 255) and puts that number on a spawner:
--   mcl.register_spawner(20, { show = "zombie", mobs = {
--       { name = "mcl:zombie", weight = 4 }, { name = "mcl:zombie", weight = 1, data = { baby = true } } } })
--   engine.set_block_meta(x, y, z, "spawner", 20)
local SPAWNERS = {}
function mcl.register_spawner(number, def)
    number = math.floor(assert(tonumber(number), "a spawner kind is a number"))
    assert(number >= 6 and number <= 255, "spawner kinds 6 to 255 are free")
    assert(type(def) == "table" and type(def.mobs) == "table" and #def.mobs > 0, "a spawner kind needs mobs")
    local total = 0
    for _, m in ipairs(def.mobs) do total = total + (m.weight or 1) end
    SPAWNERS[number] = { show = def.show or (def.mobs[1].name:gsub("^.-:", "")), mobs = def.mobs, total = total }
end
local function pick(kind)
    local n = math.random() * kind.total
    for _, m in ipairs(kind.mobs) do
        n = n - (m.weight or 1)
        if n <= 0 then return m end
    end
    return kind.mobs[#kind.mobs]
end
local function wake(x, y, z, _, meta)
    local k = key(x, y, z)
    local s = live[k]
    if not s then
        local kind = SPAWNERS[tonumber(meta) or 0]
        local name = kind and kind.show or MOBS[meta or 0] or "zombie"
        local shape = name == "cave_spider" and "spider" or name
        models[name] = models[name] or engine.load_model(shape .. ".geo.json", "mcl_" .. name .. ".png")
        s = { x = x, y = y, z = z, name = name, kind = kind, wait = 2 + math.random() * 3, spin = 0 }
        local scale = name == "spider" and 0.4 or name == "cave_spider" and 0.3 or 0.45
        s.model = models[name] and engine.add_model(models[name], x + 0.5, y + 0.07, z + 0.5, 0, scale)
        live[k] = s
    end
    s.seen = clock
end
engine.register_abm({ label = "spawners near a player", nodenames = { "spawner" }, interval = 1, chance = 1, action = wake })

local function near_player(s)
    for _, p in ipairs(entities.get_players()) do
        local dx, dy, dz = p.x - s.x - 0.5, p.y - s.y, p.z - s.z - 0.5
        if dx * dx + dy * dy + dz * dz <= RANGE * RANGE then return true end
    end
    return false
end

local function spawn(s)
    local name = "mcl:" .. s.name
    local have = 0
    if s.kind then
        local counted = {}
        for _, m in ipairs(s.kind.mobs) do
            if not counted[m.name] then
                counted[m.name] = true
                have = have + #entities.in_radius(s.x + 0.5, s.y, s.z + 0.5, NEARBY, m.name)
            end
        end
    else
        have = #entities.in_radius(s.x + 0.5, s.y, s.z + 0.5, NEARBY, name)
    end
    local want = math.min(math.random(1, 3), CAP - have)
    if difficulty.is_hostile(name) and difficulty.peaceful() then want = 0 end
    local made = 0
    for _ = 1, 16 do
        if made >= want then break end
        local x = s.x + math.random(-3, 3)
        local z = s.z + math.random(-3, 3)
        local y = s.y
        if engine.get_block_name(x, y, z) == "air" and engine.get_block_name(x, y + 1, z) == "air"
            and engine.is_opaque(x, y - 1, z)
            and (s.name == "silverfish" or s.name == "blaze" or engine.get_light_level(x, y, z) <= 7) then      -- (these mind no light)
            local m = s.kind and pick(s.kind)
            if m then
                local data = {}                                 -- (a copy: the creature may change its own)
                for k, v in pairs(m.data or {}) do data[k] = v end
                entities.spawn(m.name, x + 0.5, y, z + 0.5, data)
            else entities.spawn(name, x + 0.5, y, z + 0.5) end
            made = made + 1
        end
    end
    return made
end

local previous_update = on_update
function on_update(dt, ...)
    clock = clock + (dt or 0)
    if mcl.playing() then
        for k, s in pairs(live) do
            if clock - s.seen > 2.5 or engine.get_block_name(s.x, s.y, s.z) ~= "spawner" then
                if s.model then engine.remove_model(s.model) end
                live[k] = nil
            else
                local close = near_player(s)
                s.spin = (s.spin + dt * (close and 200 or 30)) % 360
                if s.model then engine.move_model(s.model, s.x + 0.5, s.y + 0.07, s.z + 0.5, s.spin) end
                if close and engine.is_authority() then
                    s.wait = s.wait - dt
                    if s.wait <= 0 then s.wait = 10 + math.random() * 30; spawn(s) end
                end
            end
        end
    end
    if previous_update then return previous_update(dt, ...) end
end

-- ---- cobwebs ----
-- They all but stop whatever walks or falls into them. A sword gets the string out.
engine.register_block("cobweb", 1, 1, 1, "mcl_cobweb.png", nil, {
    description = "Cobweb", pattern = "plantlike", walkable = false, transparent = true, cutout = true,
    hardness = 2, drops = "", waterloggable = false,
})
function mcl.in_web(x, y, z)
    x, z = math.floor(x), math.floor(z)
    return engine.get_block_name(x, math.floor(y + 0.1), z) == "cobweb"
        or engine.get_block_name(x, math.floor(y + 1.3), z) == "cobweb"
end

local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    if block == "cobweb" and mcl.authority() and not mcl.player_creative(player) then
        mcl.tell(player, "web_cut", x, y, z)
    end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end

function mcl.game_cmd.web_cut(x, y, z)
    if tostring((hotbar.get_slot(hotbar.get_active_slot()))):find("sword") then
        mcl.ask_world("web_string", x, y, z)
    end
end
function mcl.world_cmd.web_string(who, x, y, z)
    if mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then engine.drop_item("string", 1, x + 0.5, y + 0.3, z + 0.5) end
end

local stuck = {}        -- players now in a web
local webbed = 0
local previous_update = on_update
function on_update(dt, ...)
    webbed = webbed - dt
    if mcl.playing() and engine.is_authority() and webbed <= 0 then
        webbed = 0.1
        for _, p in ipairs(entities.get_players()) do
            local now = mcl.in_web(p.x, p.y, p.z)
            if now ~= (stuck[p.name] or false) and engine.set_player_physics then
                engine.set_player_physics(p.name, now and { speed = 0.15, jump = 0.3, gravity = 0.08 } or nil)
                stuck[p.name] = now or nil
            end
        end
        for _, e in ipairs(entities.get_all()) do            -- animals and monsters are held too
            local x, y, z = e:get_pos()
            if x and e.go_to and mcl.in_web(x, y, z) then e:stop() end
        end
    end
    if previous_update then return previous_update(dt, ...) end
end

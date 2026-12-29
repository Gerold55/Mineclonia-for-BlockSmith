-- Structures that come from files: data/structures.json says where each one stands and what is in its chests, and
-- data/structures/*.json are the buildings themselves (see data/README.md). The desert pyramid, jungle temple (1.3)
-- and desert well are made this way; add a file and an entry to have more.
local containers = require("containers")
local schematics = require("schematics")
local json = rawget(_G, "json") or require("json")
local read_file = (structure and structure.read_mod_file) or engine.read_mod_file
local S, terrain = mcl.structures, mcl.terrain
local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local SEA = 62
local DIRNAME = { [0] = "north", "east", "south", "west" }
local FACE_NUMBER = { north = 0, east = 1, south = 2, west = 3 }

local function turned(du, dv, r)
    if r == 0 then return du, dv elseif r == 1 then return -dv, du elseif r == 2 then return -du, -dv end
    return dv, -du
end

-- a trap's dispenser ("arrow_dispenser" in a building file), filled when a player comes near like the chests
engine.register_block("loot_jtrap", 1, 1, 1, "mcl_cobble.png", nil,
    { description = "Trap Mark", hardness = 2, drops = "cobble", in_creative = false })
engine.register_abm({ label = "temple traps are loaded", nodenames = { "loot_jtrap" }, interval = 1, chance = 1,
    action = function(x, y, z, _, meta)
        engine.set_block(x, y, z, "dispenser")
        engine.set_block_meta(x, y, z, "dispenser", (tonumber(meta) or 0) % 4)
        local c = containers.at(x, y, z)
        c:resize("main", 9)
        c:set_stack("main", math.random(9), "arrow", math.random(2, 7))
    end })

-- the lever puzzle's works (worked further down)
engine.register_block("jungle_puzzle", 1, 1, 1, "mcl_mossy_cobble.png", nil,
    { description = "Mossy Cobblestone", hardness = 2, tool = "pickaxe", drops = "mossy_cobble", in_creative = false })

-- the witch's hut keeps one (the block in its floor looks like any other plank)
engine.register_block("witch_floor", 1, 1, 1, "mcl_spruce_planks.png", nil, {
    description = "Spruce Planks", hardness = 2, tool = "axe", drops = "spruce_planks", pick = "spruce_planks",
    in_creative = false,
})
-- ---- the igloo's basement (1.9): a brewing stand with a splash of weakness, and two prisoners ----
engine.register_block("loot_igloo_stand", 1, 1, 1, "mcl_stone_bricks.png", nil,
    { description = "Stand Mark", hardness = 2, drops = "stone_bricks", in_creative = false })
engine.register_abm({ label = "igloo stand", nodenames = { "loot_igloo_stand" }, interval = 1, chance = 1,
    action = function(x, y, z)
        engine.set_block(x, y, z, "brewing_stand")
        local c = containers.at(x, y, z)
        c:resize("bottles", 3)
        c:resize("input", 1)
        c:resize("fuel", 1)
        c:set_stack("bottles", 2, "splash_potion_weakness", 1)
    end })
for mark, mob in pairs({ loot_igloo_villager = "mcl:villager", loot_igloo_zombie = "mcl:zombie_villager" }) do
    engine.register_block(mark, 1, 1, 1, "mcl_stone_bricks.png", nil,
        { description = "Cell Mark", hardness = 2, drops = "stone_bricks", in_creative = false })
    engine.register_abm({ label = mark, nodenames = { mark }, interval = 1, chance = 1,
        action = function(x, y, z)
            engine.set_block(x, y, z, "stone_bricks")
            local e = entities.spawn(mob, x + 0.5, y + 1.05, z + 0.5)
            if e then e:set_persistent(true) end
        end })
end

-- ---- reading the files ----
local function read_json(name)
    local text, why = read_file(name)
    local t = text and json.decode(text)
    if type(t) ~= "table" then print("[Structures] " .. name .. ": " .. tostring(why or "not JSON")) return nil end
    return t
end

local index = read_json("data/structures.json") or {}

for name, t in pairs(index.loot or {}) do
    local entries = {}
    for _, i in ipairs(t.items or {}) do
        entries[#entries + 1] = { item = i.item, weight = i.weight or 1, count = i.count }
    end
    if (engine.get_block_id("loot_" .. name) or 0) == 0 then S.marks(name, { { rolls = t.rolls or { 2, 6 }, entries = entries } }) end
end

-- "mix": a palette name that stands for one of several blocks, picked block by block ("keep" leaves what is there)
local mixes = {}
for name, m in pairs(index.mix or {}) do
    local list, total = {}, 0
    for block, weight in pairs(m.blocks or {}) do list[#list + 1] = { block, weight } end
    table.sort(list, function(a, b) return a[1] < b[1] end)              -- (the same order in every game)
    for _, e in ipairs(list) do total = total + e[2]; e[2] = total end
    mixes[name] = { list = list, total = total, into_air = m.only_into_air }
end

-- A structure block in Data mode, saved in a structure file, marks a spot: when the world builds the structure the
-- marker goes, and its label says what happens there (Minecraft's names). Loaded by a structure block, it stays a block.
--   "chest" / "Chest": the chest under it gets the igloo's / the end city's loot; "Sentry": a shulker; "Elytra": the
--   framed wings.  A mod adds its own:  mcl.data_markers["Name"] = { block = "a block or mark", meta = n, below = "block" }
mcl.data_markers = mcl.data_markers or {}
for label, m in pairs({ chest = { below = "loot_igloo" }, Chest = { below = "loot_end_city" },
                        Sentry = { block = "shulker_mark" }, Elytra = { block = "elytra_mark", meta = 1 } }) do
    mcl.data_markers[label] = mcl.data_markers[label] or m
end
local function read_markers(name, cells)
    local at = {}
    for _, c in ipairs(cells) do at[c[1] .. "," .. c[2] .. "," .. c[3]] = c end
    for _, c in ipairs(cells) do
        if c[4] == "structure_block_data" then
            local values = c[5] and c[5].data and c[5].data.values
            local label = values and tostring(values.sname or "") or ""
            local m = mcl.data_markers[label]
            if not m then print("[Structures] " .. name .. ": no data marker is called '" .. label .. "'") end
            c[4], c[5] = m and m.block or "air", m and m.meta and { meta = m.meta } or nil
            local under = m and m.below and at[c[1] .. "," .. (c[2] - 1) .. "," .. c[3]]
            if under and under[4] == "chest" then under[4] = m.below end
        end
    end
end

local function load_building(entry)
    local name = "data/structures/" .. tostring(entry.file)
    local text, why = read_file(name)
    local s
    if text then s, why = schematics.decode(text) end
    if not s then print("[Structures] " .. name .. ": " .. tostring(why)) return nil end
    for _, block in ipairs(schematics.palette(s)) do
        local real = block:find("^sticky_piston_[a-z]+$") and block .. "_north" or block
        if block ~= "keep" and block ~= "air" and block ~= "arrow_dispenser" and not mixes[block]
           and (engine.get_block_id(real) or 0) == 0 then
            print("[Structures] " .. name .. ": there is no block called '" .. block .. "'")
        end
    end
    local w, h, d = schematics.size(s)
    local cells = {}
    schematics.each(s, function(x, y, z, block, extra)
        if block ~= "keep" then cells[#cells + 1] = { x, y, z, block, extra } end
    end)
    read_markers(name, cells)
    return w, h, d, cells
end

-- ---- turning one block to the way its building faces ----
local FACED = { "torch_wall", "door_", "ladder", "chest", "furnace", "fence_gate", "trapdoor", "stairs", "bed", "button", "lever",
                "repeater", "dispenser", "jack_o_lantern", "carved_pumpkin", "sign", "vine", "jungle_puzzle", "tripwire_hook" }
local function faced(name)
    for _, part in ipairs(FACED) do if name:find(part, 1, true) then return true end end
    return false
end

local function turn_block(block, extra, r)
    local st = extra and extra.st or {}
    local word = st.facing
    local meta = extra and extra.meta
    -- (a build saved in the game keeps these as states, not numbers)
    if block:find("stairs", 1, true) and st.upside_down then meta = (meta or 0) % 4 + 4 end
    if block:find("slab", 1, true) and not meta then meta = st.half == "top" and 1 or st.half == "double" and 2 or nil end
    if st.axis and block:find("log", 1, true) then meta = st.axis == "x" and 1 or st.axis == "z" and 2 or 0 end
    local n = word and FACE_NUMBER[word]
    if block:find("piston", 1, true) then                       -- a piston's direction is part of its name
        local stem, dir = block:match("^(.*)_([a-z]+)$")
        if FACE_NUMBER[dir] then return stem .. "_" .. DIRNAME[(FACE_NUMBER[dir] + r) % 4], meta end
        if n and dir ~= "up" and dir ~= "down" then return block .. "_" .. DIRNAME[(n + r) % 4], meta end
        return block, meta
    end
    if block == "tripwire" then return block, ((n or meta or 0) + r) % 2 end
    if n or faced(block) then
        local rest = meta and meta - meta % 4 or (block:find("door_top$") and 8 or 0)
        n = n or (meta and meta % 4) or ((block:find("door") or block:find("ladder")) and 2 or 0)
        return block, (n + r) % 4 + rest
    end
    if meta and r % 2 == 1 and block:find("log", 1, true) and (meta == 1 or meta == 2) then meta = 3 - meta end
    return block, meta
end

-- ---- one kind of structure ----
local function salt_of(name)
    local n = 0
    for i = 1, #name do n = (n * 31 + name:byte(i)) % 100000 end
    return n
end

mcl.structure_names = mcl.structure_names or {}

local function add(entry)
    local w, h, d, cells = load_building(entry)
    if not w then return end
    local name = tostring(entry.name or entry.file)
    local half = max(w, d) // 2
    local spacing = max(floor(entry.spacing or 512), 2 * half + 24)
    local biomes = {}
    for _, b in ipairs(entry.biomes or {}) do biomes[b] = true end
    local below, check, salt = entry.below or 0, entry.size_check or half, 1000 + salt_of(name)

    local sites, seed = {}, nil
    local function site(rx, rz)
        if seed ~= terrain.seed() then sites, seed = {}, terrain.seed() end
        local key = rx .. "," .. rz
        local s = sites[key]
        if s ~= nil then return s or nil end
        sites[key] = false
        local r = S.stream(rx, rz, salt)
        if r() >= (entry.chance or 1) then return nil end
        local edge = half + 16
        for _ = 1, 16 do
            local x, z = rx * spacing + edge + r(0, max(0, spacing - 2 * edge)), rz * spacing + edge + r(0, max(0, spacing - 2 * edge))
            local here = biomes[terrain.biome(x, z)]
            for dx = -check, check, 2 * check do
                for dz = -check, check, 2 * check do here = here and biomes[terrain.biome(x + dx, z + dz)] end
            end
            if here then
                local low, high = 999, 0
                for dx = -check, check, check do
                    for dz = -check, check, check do
                        local y = terrain.height(x + dx, z + dz)
                        low, high = min(low, y), max(high, y)
                    end
                end
                local village = entry.avoid_villages ~= false and S.village_site(x // S.town, z // S.town)
                if (low > SEA or (entry.wet and low > SEA - 6)) and high - low <= (entry.flat or 6)
                   and not (village and abs(village[1] - x) < 64 + half and abs(village[2] - z) < 64 + half) then
                    local turn = entry.rotate == false and 0 or r(0, 3)
                    local y = low
                    if entry.ground == "door" then               -- level with the ground before its front
                        local dx, dz = turned(0, -(d // 2) - 1, turn)
                        y = max(SEA + 1, terrain.height(x + dx, z + dz))
                    elseif entry.ground == "centre" then y = terrain.height(x, z)
                    elseif entry.ground == "water" then y = max(SEA, high) end       -- (on stilts, clear of the pools)
                    sites[key] = { x, z, y, turn }
                    return sites[key]
                end
            end
        end
    end

    local function make(rx, rz)
        local s = site(rx, rz)
        if not s then return false end
        local x, z, y0, r = table.unpack(s)
        local P = S.plan()
        P.centre = { x, y0, z }
        local run                                               -- blocks alike in a row become one box
        local function flush()
            if not run then return end
            P.box(run.x1, run.y, run.z1, run.x2, run.y, run.z2, run.block,
                  (run.meta or run.air) and { meta = run.meta, where = run.air and "air" or nil } or nil)
            run = nil
        end
        for _, c in ipairs(cells) do
            local du, dv = turned(c[1] - w // 2, c[3] - d // 2, r)
            local wx, wy, wz = x + du, y0 + c[2] - below, z + dv
            local block, extra, air = c[4], c[5], false
            local mix = mixes[block]
            if mix then
                local roll = S.hash(wx, wy, wz, 351) * mix.total
                for _, m in ipairs(mix.list) do if roll < m[2] then block = m[1] break end end
                air = mix.into_air
            end
            if block ~= "keep" then
                local meta
                block, meta = turn_block(block, extra, r)
                if block == "chest" and entry.loot then block = "loot_" .. entry.loot
                elseif block == "arrow_dispenser" then block = "loot_jtrap" end
                if run and run.y == wy and run.block == block and run.meta == meta and run.air == air
                   and ((run.z1 == wz and run.z2 == wz and abs(wx - run.x2) == 1)
                        or (run.x1 == wx and run.x2 == wx and abs(wz - run.z2) == 1)) then
                    run.x2, run.z2 = wx, wz
                else
                    flush()
                    run = { x1 = wx, x2 = wx, y = wy, z1 = wz, z2 = wz, block = block, meta = meta, air = air }
                end
            end
        end
        flush()
        return P
    end

    local names = { name, entry.group }
    mcl.structure_names[name] = true
    if entry.group then mcl.structure_names[entry.group] = true end
    local margin = half + (entry.clear or 2)
    S.add({ key = name .. "@", size = spacing, reach = half + 2, make = make, names = names,
        clearing = function(x, z)
            local s = site(x // spacing, z // spacing)
            return s ~= nil and abs(x - s[1]) <= margin and abs(z - s[2]) <= margin
        end })
end

for _, entry in ipairs(index.structures or {}) do add(entry) end

-- ---- the lever puzzle ----
-- With "far" the lever farthest from the stairs down and "near" the nearest: far on, near on, near off, far off.
local ORDER = { { true, false }, { true, true }, { true, false }, { false, false } }
local puzzles = {}                  -- "x,y,z" -> { x, y, z, r, step, far, near }
engine.register_abm({ label = "temple levers", nodenames = { "jungle_puzzle" }, interval = 0.5, chance = 1,
    action = function(x, y, z, _, meta)
        local k = x .. "," .. y .. "," .. z
        puzzles[k] = puzzles[k] or { x, y, z, (tonumber(meta) or 0) % 4, step = 0, far = false, near = false }
    end })

local function place(p, du, dy, dv)
    local dx, dz = turned(du, dv, p[4])
    return p[1] + dx, p[2] + dy, p[3] + dz
end

local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not (mcl.playing() and mcl.authority()) then puzzles = {} return end
    for k, p in pairs(puzzles) do
        if engine.get_block_name(p[1], p[2], p[3]) ~= "jungle_puzzle" then
            puzzles[k] = nil
        else
            local far = engine.get_block_name(place(p, 1, 1, -1)) == "lever_on"
            local near = engine.get_block_name(place(p, -1, 1, -1)) == "lever_on"
            if far ~= p.far or near ~= p.near then
                p.far, p.near = far, near
                local want = ORDER[p.step + 1]
                if want and want[1] == far and want[2] == near then p.step = p.step + 1
                else p.step = (far and not near) and 1 or 0 end
                if p.step == #ORDER then
                    p.step = 0
                    local x, y, z = place(p, 0, 2, -5)                       -- the torch that holds the piston out
                    if engine.get_block_name(x, y, z) == "rtorch_on" then
                        engine.set_block(x, y, z, "air")
                        mcl.redstone_update(x, y, z)
                        mcl.redstone_update(x, y + 1, z)
                    end
                end
            end
        end
    end
end

-- (1.9) the pyramids' chests draw from two pools
do
    local function e(item, weight, lo, hi) return { item = item, weight = weight, count = lo and { lo, hi or lo } or nil } end
    require("loot").set("mcl:chests/temple", { pools = {
        { rolls = { 2, 4 }, entries = { e("diamond", 5, 1, 3), e("iron_ingot", 15, 1, 5), e("gold_ingot", 15, 2, 7),
            e("emerald", 15, 1, 3), e("bone", 25, 4, 6), e("spider_eye", 25, 1, 3), e("rotten_flesh", 25, 3, 7), e("saddle", 20),
            e("iron_horse_armor", 15), e("golden_horse_armor", 10), e("diamond_horse_armor", 5), e("enchanted_book", 20),
            e("golden_apple", 20), e("enchanted_golden_apple", 2), { empty = true, weight = 15 } } },
        { rolls = 4, entries = { e("bone", 10, 1, 8), e("gunpowder", 10, 1, 8), e("rotten_flesh", 10, 1, 8), e("string", 10, 1, 8),
            e("sand", 10, 1, 8) } },
    } })
end

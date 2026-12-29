-- 1.14: bamboo, scaffolding, the bell, lanterns, the campfire, sweet berry bushes and the jigsaw block.
local furnaces = require("furnaces")
local random, floor = math.random, math.floor
local get = engine.get_block_name
local function tex(n) return "mcl_" .. n .. ".png" end
local function values(x, y, z)
    local d = engine.get_block_data(x, y, z)
    return type(d) == "table" and d.values or {}
end
local function keep(x, y, z, v) engine.set_block_data(x, y, z, v and { values = v } or nil) end
local function pop(item, n, x, y, z) engine.drop_item(item, n, x + 0.5, y + 0.3, z + 0.5) end
local function take(who, item) if not mcl.player_creative(who) then mcl.tell(who, "use_held", item) end end

-- what is clicked, before anything in the hand is used
local clicks = {}
local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    local f = clicks[block]
    if f and f(x, y, z, held, sneaking, repeat_click) then return true end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

-- ---- bamboo ----
local BAMBOO = { bamboo = true, bamboo_leafy = true, bamboo_top = true }
local SOIL = { grass = true, dirt = true, coarse_dirt = true, podzol = true, mycelium = true, sand = true, red_sand = true, gravel = true }
local thin = { { 6.5, 0, 6.5, 9.5, 16, 9.5 } }
local function bamboo(name, words, model, extra)
    local def = { description = words, model = "models/mcl_" .. model .. ".json", hardness = 1, tool = "axe",
                  selection_box = thin, collision_box = thin, drops = "bamboo", waterloggable = false }
    for k, v in pairs(extra or {}) do def[k] = v end
    engine.register_block(name, 1, 1, 1, tex("bamboo_stalk"), nil, def)
end
bamboo("bamboo", "Bamboo", "bamboo")
bamboo("bamboo_leafy", "Bamboo", "bamboo_leafy", { in_creative = false })
bamboo("bamboo_top", "Bamboo", "bamboo_top", { in_creative = false })
bamboo("bamboo_shoot", "Bamboo Shoot", "bamboo_shoot", { in_creative = false, walkable = false, collision_box = false })
furnaces.register_fuel("bamboo", 2.5)
mcl.shaped("stick", 1, { "b", "b" }, { b = "bamboo" })

local function tall(x, y, z)
    local n = 1
    while BAMBOO[get(x, y - n, z)] do n = n + 1 end
    return n
end
-- one more joint on the top of a stalk
local function sprout(x, y, z)
    local name = get(x, y, z)
    if name == "bamboo_shoot" then
        if get(x, y + 1, z) ~= "air" then return false end
        engine.set_block(x, y, z, "bamboo")
        engine.set_block(x, y + 1, z, "bamboo_leafy")
        return true
    end
    local top = y
    while BAMBOO[get(x, top + 1, z)] do top = top + 1 end
    if get(x, top + 1, z) ~= "air" or tall(x, top, z) >= 12 + (x * 5 + z * 11) % 5 then return false end
    engine.set_block(x, top + 1, z, tall(x, top, z) > 2 and "bamboo_top" or "bamboo_leafy")
    if get(x, top, z) == "bamboo_top" then engine.set_block(x, top, z, "bamboo_leafy") end
    if get(x, top - 1, z) == "bamboo_leafy" then engine.set_block(x, top - 1, z, "bamboo") end
    return true
end
engine.register_random_tick({ label = "bamboo grows", nodenames = { "bamboo_shoot", "bamboo", "bamboo_leafy", "bamboo_top" },
    action = function(x, y, z, name)
        if BAMBOO[get(x, y + 1, z)] or engine.get_light_level(x, y + 1, z) < 9 or random(3) > 1 then return end
        sprout(x, y, z)
    end })
mcl.fertile.bamboo_shoot = sprout
for name in pairs(BAMBOO) do mcl.fertile[name] = function(x, y, z) sprout(x, y, z) if random(2) == 1 then sprout(x, y, z) end end end
engine.register_abm({ label = "bamboo needs ground", nodenames = { "bamboo", "bamboo_leafy", "bamboo_top", "bamboo_shoot" },
    interval = 0.5, chance = 1, action = function(x, y, z, name)
        local below = get(x, y - 1, z)
        if below ~= "" and not SOIL[below] and not BAMBOO[below] then
            engine.set_block(x, y, z, "air")
            pop("bamboo", 1, x, y, z)
        end
    end })
engine.register_item_use("bamboo", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or a.y <= u.y or not SOIL[u.name] or get(a.x, a.y, a.z) ~= "air" then return false end
    engine.set_block(a.x, a.y, a.z, "bamboo_shoot")
    engine.swing_hand()
    if not engine.is_creative() then mcl.game_cmd.use_held("bamboo") end
    return true
end)

-- ---- scaffolding: stand on it, climb inside it with Space, sink with Shift ----
local posts = { { 0, 14, 0, 16, 16, 16 } }
engine.register_block("scaffolding", 0, 1, 1, tex("scaffolding_side"), nil, { description = "Scaffolding",
    model = "models/mcl_scaffolding.json", hardness = 0, platform = true, collision_box = posts })
mcl.shaped("scaffolding", 6, { "bsb", "b b", "b b" }, { b = "bamboo", s = "string" })
furnaces.register_fuel("scaffolding", 20)          -- (1.15: two items' worth)
local REACH = 6
local function stands(x, y, z)
    local below = get(x, y - 1, z)
    return below == "" or (below ~= "scaffolding" and engine.is_opaque(x, y - 1, z))
end
-- is there a way, along at most 6 blocks sideways, down to something that holds?
local function held_up(x, y, z)
    local queue, seen, i = { { x, y, z, 0 } }, {}, 1
    seen[x .. "," .. y .. "," .. z] = true
    while queue[i] do
        local c = queue[i]; i = i + 1
        if i > 600 then return true end
        if stands(c[1], c[2], c[3]) then return true end
        for _, d in ipairs({ { 0, -1, 0, 0 }, { 1, 0, 0, 1 }, { -1, 0, 0, 1 }, { 0, 0, 1, 1 }, { 0, 0, -1, 1 } }) do
            local a, b, e, far = c[1] + d[1], c[2] + d[2], c[3] + d[3], c[4] + d[4]
            local k = a .. "," .. b .. "," .. e
            if far <= REACH and not seen[k] and get(a, b, e) == "scaffolding" then
                seen[k] = true
                queue[#queue + 1] = { a, b, e, far }
            end
        end
    end
    return false
end
engine.register_abm({ label = "scaffolding falls", nodenames = { "scaffolding" }, interval = 0.5, chance = 1,
    action = function(x, y, z)
        if not held_up(x, y, z) then
            engine.set_block(x, y, z, "air")
            pop("scaffolding", 1, x, y, z)
        end
    end })
function mcl.world_cmd.scaffold(who, x, y, z)
    if get(x, y, z) ~= "scaffolding" or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    local top = y
    while get(x, top + 1, z) == "scaffolding" do top = top + 1 end
    if get(x, top + 1, z) ~= "air" or top - y > 60 then return end
    engine.set_block(x, top + 1, z, "scaffolding")
    take(who, "scaffolding")
end
clicks.scaffolding = function(x, y, z, held, sneaking, repeated)    -- scaffolding on scaffolding goes up on top
    if held ~= "scaffolding" or sneaking then return false end
    if not repeated then mcl.ask_world("scaffold", x, y, z) end
    return true
end

-- ---- lanterns ----
local hang = { { 5, 1, 5, 11, 10, 11 } }
local sit = { { 5, 0, 5, 11, 9, 11 } }
for name, box in pairs({ lantern = sit, lantern_hanging = hang }) do
    engine.register_block(name, 1, 1, 1, tex("lantern_side"), nil, { description = "Lantern",
        model = "models/mcl_" .. name .. ".json", light = 15, light_color = "#ffc070", hardness = 3.5, tool = "pickaxe",
        selection_box = box, collision_box = box, drops = "lantern", in_creative = name == "lantern" })
end
mcl.shaped("lantern", 1, { "nnn", "ntn", "nnn" }, { n = "iron_nugget", t = "torch" })
local function roof(x, y, z) local n = get(x, y, z); return n == "" or n ~= "air" and (engine.is_opaque(x, y, z) or n:find("fence") or n:find("slab") or n:find("wall")) end
engine.register_item_use("lantern", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
    local below = get(a.x, a.y - 1, a.z)
    local floor_ok = below ~= "air" and below ~= "water"
    local name
    if a.y < u.y and roof(a.x, a.y + 1, a.z) then name = "lantern_hanging"
    elseif floor_ok then name = "lantern"
    elseif roof(a.x, a.y + 1, a.z) then name = "lantern_hanging"
    else return true end
    engine.set_block(a.x, a.y, a.z, name)
    engine.swing_hand()
    if not engine.is_creative() then mcl.game_cmd.use_held("lantern") end
    return true
end)
engine.register_abm({ label = "lantern support", nodenames = { "lantern", "lantern_hanging" }, interval = 0.5, chance = 1,
    action = function(x, y, z, name)
        local held
        if name == "lantern" then local b = get(x, y - 1, z); held = b ~= "air" and b ~= "water" else held = roof(x, y + 1, z) end
        if not held then engine.set_block(x, y, z, "air") pop("lantern", 1, x, y, z) end
    end })

-- ---- the bell ----
local body = { { 4, 4, 4, 12, 13, 12 } }
for name, model in pairs({ bell = "bell", bell_wall = "bell_wall", bell_ceiling = "bell_ceiling" }) do
    engine.register_block(name, 1, 1, 1, tex("bell_side"), nil, { description = "Bell", model = "models/mcl_" .. model .. ".json",
        hardness = 5, tool = "pickaxe", drops = "bell", in_creative = name == "bell",
        rotation = name == "bell_wall" and "facing" or nil })
end
mcl.mounted("bell", "bell", "bell_wall", "bell_ceiling")
local rung, clock = {}, 0
mcl.on_bell = {}                      -- raids listen here: f(x, y, z)
local function ring(x, y, z)
    local k = x .. "," .. y .. "," .. z
    if rung[k] and clock - rung[k] < 0.25 then return end
    rung[k] = clock
    mcl.sound("mcl_made_bell", { x + 0.5, y + 0.6, z + 0.5 }, 1)
    for _, f in ipairs(mcl.on_bell) do f(x, y, z) end
end
mcl.ring_bell = ring
function mcl.world_cmd.ring(who, x, y, z)
    if get(x, y, z):sub(1, 4) == "bell" and mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then
        ring(x, y, z)
        if mcl.stat then mcl.stat(who, "bell_rung") end
    end
end
for _, name in ipairs({ "bell", "bell_wall", "bell_ceiling" }) do
    mcl.redstone_triggers[name] = ring
    clicks[name] = function(x, y, z, held, sneaking, repeated)
        if sneaking and held ~= "" and held ~= "air" then return false end
        if not repeated then mcl.ask_world("ring", x, y, z) end
        return true
    end
end

-- ---- the campfire: light, smoke, four cooking places, and hot to stand in ----
local low = { { 0, 0, 0, 16, 7, 16 } }
engine.register_block("campfire", 1, 1, 1, tex("campfire_log_lit"), nil, { description = "Campfire",
    model = "models/mcl_campfire.json", light = 15, light_color = "#ff9030", hardness = 2, tool = "axe",
    selection_box = low, collision_box = low, drops = "" })
engine.register_block("campfire_out", 1, 1, 1, tex("campfire_log"), nil, { description = "Campfire",
    model = "models/mcl_campfire_out.json", hardness = 2, tool = "axe", selection_box = low, collision_box = low,
    drops = "", in_creative = false })
mcl.shaped("campfire", 1, { " s ", "scs", "lll" }, { s = "stick", c = "coal", l = "oak_log" })
mcl.shaped("campfire", 1, { " s ", "scs", "lll" }, { s = "stick", c = "charcoal", l = "oak_log" })
local COOKS = { beef = "cooked_beef", porkchop = "cooked_porkchop", chicken = "cooked_chicken", mutton = "cooked_mutton",
    rabbit = "cooked_rabbit", fish = "cooked_fish", salmon = "cooked_salmon", potato = "baked_potato", kelp = "dried_kelp" }
local CORNER = { { -0.28, -0.28 }, { 0.28, -0.28 }, { 0.28, 0.28 }, { -0.28, 0.28 } }
local shown = {}
local function unshow(k) if shown[k] and shown[k]:is_alive() then shown[k]:remove() end shown[k] = nil end
local function show(x, y, z, i, item)
    local k = x .. "," .. y .. "," .. z .. ":" .. i
    if not item then return unshow(k) end
    if shown[k] and shown[k]:is_alive() then return end
    local e = entities.spawn("mcl:framed", x + 0.5 + CORNER[i][1], y + 0.5, z + 0.5 + CORNER[i][2])
    if not e then return end
    e:set_model("mcl_framed.geo.json", mcl.pictures[item] or "mcl_apple.png")
    if e.set_rotation then e:set_rotation(90, i * 90) end
    e.dodge_projectile = function() return true end
    shown[k] = e
end
-- (1.16) the soul campfire is a campfire too: blue, twice as hot, and it leaves soul soil
local FIRES = { campfire = true, soul_campfire = true }
local OUT = { campfire_out = "campfire", soul_campfire_out = "soul_campfire" }
mcl.campfires = FIRES
function mcl.world_cmd.campfire(who, x, y, z, item)
    if not (FIRES[get(x, y, z)] or OUT[get(x, y, z)]) or not COOKS[item] or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    local v = values(x, y, z)
    for i = 1, 4 do
        if not v["item" .. i] then
            v["item" .. i], v["left" .. i] = item, 30
            keep(x, y, z, v)
            show(x, y, z, i, item)
            take(who, item)
            if mcl.stat then mcl.stat(who, "campfire") end
            return
        end
    end
end
local function spill(x, y, z, v)
    for i = 1, 4 do
        unshow(x .. "," .. y .. "," .. z .. ":" .. i)
        if v["item" .. i] then pop(v["item" .. i], 1, x, y, z) end
    end
end
function mcl.world_cmd.campfire_out(who, x, y, z, how)
    local name = get(x, y, z)
    if not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    if how == "light" and OUT[name] then
        engine.set_block(x, y, z, OUT[name])
        mcl.sound("fire_flint_and_steel", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
    elseif how == "douse" and FIRES[name] then
        spill(x, y, z, values(x, y, z))
        engine.set_block(x, y, z, name .. "_out")
        mcl.sound("fire_extinguish_flame", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
    end
end
clicks.campfire = function(x, y, z, held, sneaking, repeated)
    if sneaking then return false end
    if held:find("shovel") then if not repeated then mcl.ask_world("campfire_out", x, y, z, "douse") end return true end
    if COOKS[held] then if not repeated then mcl.ask_world("campfire", x, y, z, held) end return true end
    return false
end
clicks.campfire_out = function(x, y, z, held, sneaking, repeated)
    if COOKS[held] and not sneaking then                         -- (1.16: laid on it, to cook once it is lit)
        if not repeated then mcl.ask_world("campfire", x, y, z, held) end
        return true
    end
    if held ~= "flint_and_steel" then return false end
    if not repeated then
        mcl.ask_world("campfire_out", x, y, z, "light")
        if not engine.is_creative() then tools.wear(hotbar.get_active_slot(), 1) end
    end
    return true
end
clicks.soul_campfire, clicks.soul_campfire_out = clicks.campfire, clicks.campfire_out
engine.register_abm({ label = "campfire burns", nodenames = { "campfire", "soul_campfire" }, interval = 1, chance = 1,
    action = function(x, y, z, kind)
        if get(x, y + 1, z) == "water" then
            spill(x, y, z, values(x, y, z))
            engine.set_block(x, y, z, (kind or get(x, y, z)) .. "_out")
            return
        end
        local v, changed = values(x, y, z), false
        for i = 1, 4 do
            local item = v["item" .. i]
            if item then
                changed = true
                v["left" .. i] = v["left" .. i] - 1
                if v["left" .. i] <= 0 then
                    v["item" .. i], v["left" .. i] = nil, nil
                    unshow(x .. "," .. y .. "," .. z .. ":" .. i)
                    pop(COOKS[item], 1, x, y + 0.3, z)
                else
                    show(x, y, z, i, item)
                end
            end
        end
        if changed then keep(x, y, z, v) end
        mcl.tell_all("campfire_smoke", x, y, z, get(x, y - 1, z) == "hay_bale")
    end })
function mcl.game_cmd.campfire_smoke(x, y, z, signal)        -- over hay it makes a signal you can see from far off
    if particles and particles.spawn then
        particles.spawn({ pos = { x + 0.5, y + 0.9, z + 0.5 }, texture = "mcl_campfire_smoke.png", amount = signal and 4 or 2,
            spread = { 0.2, 0.1, 0.2 }, velocity = { 0, signal and 2.2 or 0.9, 0 }, gravity = 0, life = signal and 9 or 3,
            size = 0.45 })
    end
end
local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    if (FIRES[block] or OUT[block]) and mcl.authority() then
        local v = engine.get_block_data(x, y, z)
        spill(x, y, z, type(v) == "table" and v.values or {})
        keep(x, y, z, nil)
        if not mcl.player_creative(player) then
            if block:find("^soul_") then pop("soul_soil", 1, x, y, z) else pop("charcoal", 2, x, y, z) end
        end
    end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end

-- ---- sweet berry bushes ----
local bush = {}
for stage = 0, 3 do
    local name = "sweet_berry_bush_" .. stage
    bush[name] = stage
    engine.register_block(name, 1, 1, 1, tex("sweet_berry_bush_stage" .. stage), nil, { description = "Sweet Berry Bush",
        pattern = "plantlike", walkable = false, transparent = true, cutout = true, hardness = 0, drops = "", in_creative = false })
end
mcl.item("sweet_berries", "Sweet Berries", tex("sweet_berries_item"))
local function ripen(x, y, z)
    local stage = bush[get(x, y, z)]
    if stage and stage < 3 then engine.set_block(x, y, z, "sweet_berry_bush_" .. (stage + 1)) end
end
for name, stage in pairs(bush) do
    if stage < 3 then mcl.fertile[name] = ripen end
    clicks[name] = function(x, y, z, held, sneaking, repeated)
        if stage < 2 or (held == "bone_meal" and stage < 3) then return false end
        if not repeated then mcl.ask_world("berries", x, y, z) end
        return true
    end
end
function mcl.world_cmd.berries(who, x, y, z)
    local stage = bush[get(x, y, z)]
    if not stage or stage < 2 or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    pop("sweet_berries", random(1, 2) + (stage == 3 and 1 or 0), x, y, z)
    engine.set_block(x, y, z, "sweet_berry_bush_1")
    mcl.sound("default_dig_snappy", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
end
engine.register_random_tick({ label = "berries grow", nodenames = { "sweet_berry_bush_0", "sweet_berry_bush_1", "sweet_berry_bush_2" },
    action = function(x, y, z)
        if engine.get_light_level(x, y + 1, z) >= 9 and random(3) == 1 then ripen(x, y, z) end
    end })
engine.register_abm({ label = "berry bush needs soil", nodenames = { "sweet_berry_bush_0", "sweet_berry_bush_1",
    "sweet_berry_bush_2", "sweet_berry_bush_3" }, interval = 0.5, chance = 1, action = function(x, y, z)
        local b = get(x, y - 1, z)
        if b ~= "" and not SOIL[b] then engine.set_block(x, y, z, "air") pop("sweet_berries", 1, x, y, z) end
    end })
mcl.add_food("sweet_berries", 2, 0.4)
engine.register_item_use("sweet_berries", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or a.y <= u.y or not SOIL[u.name] or u.name == "sand" or u.name == "gravel"
        or get(a.x, a.y, a.z) ~= "air" then return false end
    engine.set_block(a.x, a.y, a.z, "sweet_berry_bush_0")
    engine.swing_hand()
    if not engine.is_creative() then mcl.game_cmd.use_held("sweet_berries") end
    return true
end)

-- walking through a grown bush is slow and scratches
local timer = { x = 0, z = 0, hurt = 0, slow = false }
local previous_update = on_update
function on_update(dt, ...)
    clock = clock + dt
    if mcl.playing() and engine.set_player_physics then
        local x, y, z = engine.get_player_position()
        if x then
            local stage = bush[get(floor(x), floor(y + 0.1), floor(z))]
            local slow = stage ~= nil and not engine.is_creative()
            if slow ~= timer.slow then
                timer.slow = slow
                engine.set_player_physics(engine.get_player_name(), slow and { speed = 0.45, jump = 0.6 } or nil)
            end
            local moved = math.abs(x - timer.x) + math.abs(z - timer.z) > 0.003
            timer.x, timer.z = x, z
            timer.hurt = timer.hurt - dt
            if slow and stage > 0 and moved and timer.hurt <= 0 then timer.hurt = 0.5; mcl.damage(1, "You were pricked to death") end
            local under = get(floor(x), floor(y - 0.1), floor(z))
            local here = get(floor(x), floor(y + 0.1), floor(z))
            if (FIRES[under] or FIRES[here]) and timer.hurt <= 0 then
                timer.hurt = 0.5; mcl.damage((under == "soul_campfire" or here == "soul_campfire") and 2 or 1, "You went up in flames")
            end
        end
    end
    if previous_update then return previous_update(dt, ...) end
end

mcl.creative_add("Functional Blocks", { "scaffolding", "lantern", "bell", "campfire" })
mcl.creative_add("Natural Blocks", { "bamboo" })
mcl.creative_add("Food & Drinks", { "sweet_berries" })

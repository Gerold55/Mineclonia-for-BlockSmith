-- 1.9's blocks and food.
local furnaces = require("furnaces")
local containers = require("containers")
-- run `fn(x, y, z, name)` when one of these is dug up
function mcl.on_broken(names, fn)
    local want = {}
    for _, n in pairs(names) do want[n] = true end
    local previous = on_block_broken
    function on_block_broken(x, y, z, name, ...)
        if want[name] then fn(x, y, z, name) end
        if previous then return previous(x, y, z, name, ...) end
    end
end
local random = math.random
local function block(name, texture, def) engine.register_block(name, 1, 1, 1, texture, nil, def) end
local function stone(description, extra)
    local def = { description = description, hardness = 1.5, tool = "pickaxe", needs_tool = true, groups = { stone = 1 } }
    for k, v in pairs(extra or {}) do def[k] = v end
    return def
end

-- ---- purpur and the end's bricks ----
local PILLAR = { top = "mcl_purpur_pillar_top.png", bottom = "mcl_purpur_pillar_top.png", sides = "mcl_purpur_pillar.png" }
block("end_stone_bricks", "mcl_end_stone_bricks.png", stone("End Stone Bricks", { hardness = 3 }))
block("purpur_block", "mcl_purpur_block.png", stone("Purpur Block"))
block("purpur_pillar", PILLAR, stone("Purpur Pillar", { rotation = "axis" }))
block("purpur_slab", "mcl_purpur_block.png", stone("Purpur Slab", { pattern = "slab", transparent = true, hardness = 2, groups = {} }))
mcl.slabs.purpur_slab = true
block("stairs_purpur", "mcl_purpur_block.png", stone("Purpur Stairs", { pattern = "stairs", groups = {} }))
mcl.shaped("end_stone_bricks", 4, { "ee", "ee" }, { e = "end_stone" })
mcl.shaped("purpur_block", 4, { "cc", "cc" }, { c = "popped_chorus_fruit" })
mcl.shaped("purpur_slab", 6, { "bbb" }, { b = "purpur_block" })
mcl.shaped("purpur_pillar", 1, { "s", "s" }, { s = "purpur_slab" })
mcl.shaped("stairs_purpur", 4, { "x  ", "xx ", "xxx" }, { x = "purpur_block" })

-- ---- end rods ----
local function rod(name, model, box, extra)
    local def = { description = "End Rod", model = "models/mcl_" .. model .. ".json", transparent = true, walkable = true,
        hardness = 0, light = 14, light_color = "#f0e0ff", drops = "end_rod", pick = "end_rod", waterloggable = false,
        selection_box = box, collision_box = true }
    for k, v in pairs(extra or {}) do def[k] = v end
    block(name, "mcl_end_rod.png", def)
end
rod("end_rod", "end_rod", { 0.375, 0, 0.375, 0.625, 1, 0.625 })
rod("end_rod_down", "end_rod_down", { 0.375, 0, 0.375, 0.625, 1, 0.625 }, { in_creative = false })
rod("end_rod_wall", "end_rod_wall", { 0.375, 0.375, 0, 0.625, 0.625, 1 }, { in_creative = false, rotation = "facing" })
local FACING = { ["0,-1"] = 0, ["1,0"] = 1, ["0,1"] = 2, ["-1,0"] = 3 }
engine.register_item_use("end_rod", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or not engine.is_replaceable(a.x, a.y, a.z) then return false end
    if a.y > u.y then return false end                        -- (on a floor: placed as usual)
    if a.y < u.y then engine.set_block(a.x, a.y, a.z, "end_rod_down")
    else
        local f = FACING[(a.x - u.x) .. "," .. (a.z - u.z)]
        if not f then return false end
        engine.set_block_meta(a.x, a.y, a.z, "end_rod_wall", f)
    end
    engine.swing_hand()
    if not engine.is_creative() then mcl.game_cmd.use_held("end_rod") end
    return true
end)
particles.register("mcl:rod_spark", { texture = "mcl_end_rod.png", life = 1.6, size = 0.05, size_end = 0.01, glow = true,
    collide = false, gravity = 0.1, color = { 1, 0.95, 1 } })
engine.register_abm({ label = "end rods sparkle", nodenames = { "end_rod", "end_rod_down", "end_rod_wall" }, interval = 2, chance = 6,
    action = function(x, y, z) particles.emit("mcl:rod_spark", { pos = { x + 0.5, y + 0.7, z + 0.5 } }) end })
mcl.shaped("end_rod", 4, { "b", "c" }, { b = "blaze_rod", c = "popped_chorus_fruit" })

-- ---- the grass path ----
block("grass_path", "mcl_grass_path_top.png", { description = "Grass Path", model = "models/mcl_grass_path.json",
    hardness = 0.65, tool = "shovel", drops = "dirt", transparent = true, selection_box = { 0, 0, 0, 1, 0.9375, 1 },
    collision_box = true, collision_height = 0.9375 })
for _, material in ipairs({ "wooden", "stone", "iron", "diamond", "gold" }) do
    local shovel = material .. "_shovel"
    engine.register_item_use(shovel, function(pointed)
        local u = pointed.under
        if not u or u.name ~= "grass" or pointed.repeat_click or engine.get_block_name(u.x, u.y + 1, u.z) ~= "air" then
            return false
        end
        engine.set_block(u.x, u.y, u.z, "grass_path")
        engine.swing_hand()
        mcl.sound("default_dig_crumbly", { u.x + 0.5, u.y + 1, u.z + 0.5 }, 0.8)
        if not engine.is_creative() then tools.wear(hotbar.get_active_slot(), 1) end
        return true
    end)
end
engine.register_abm({ label = "a buried path is dirt", nodenames = { "grass_path" }, interval = 1, chance = 1,
    action = function(x, y, z)
        if engine.is_opaque(x, y + 1, z) then engine.set_block(x, y, z, "dirt") end
    end })

-- ---- frosted ice (what Frost Walker leaves on water): it cracks and is water again ----
for i = 0, 3 do
    block(i == 0 and "frosted_ice" or ("frosted_ice_" .. i), "mcl_frosted_ice_" .. i .. ".png",
        { description = "Frosted Ice", transparent = true, hardness = 0.5, drops = "", in_creative = false,
          slipperiness = 0.98 })
end
engine.register_abm({ label = "frosted ice melts", nodenames = { "frosted_ice", "frosted_ice_1", "frosted_ice_2", "frosted_ice_3" },
    interval = 1, chance = 3,
    action = function(x, y, z, name)
        name = name or engine.get_block_name(x, y, z)
        local i = tonumber(name:match("_(%d)$")) or 0
        engine.set_block(x, y, z, i >= 3 and "water" or ("frosted_ice_" .. (i + 1)))
    end })

-- ---- beetroot ----
mcl.item("beetroot", "Beetroot")
mcl.item("beetroot_seeds", "Beetroot Seeds")
mcl.item("beetroot_soup", "Beetroot Soup")
mcl.stack_size.beetroot_soup = 1
local beets = {}
for i = 0, 3 do
    beets[i] = "beetroot_" .. i
    block(beets[i], "mcl_beetroots_stage" .. i .. ".png", { description = "Beetroot", pattern = "plantlike",
        walkable = false, transparent = true, cutout = true, hardness = 0, drops = "", pick = "beetroot_seeds",
        in_creative = false })
end
engine.register_item_use("beetroot_seeds", function(pointed)
    local u = pointed.under
    if not u or not mcl.is_farmland(u.name) or engine.get_block_name(u.x, u.y + 1, u.z) ~= "air" then return false end
    engine.set_block(u.x, u.y + 1, u.z, beets[0])
    if not engine.is_creative() then mcl.game_cmd.use_held("beetroot_seeds") end
    return true
end)
engine.register_random_tick({ label = "beetroot grows", nodenames = { beets[0], beets[1], beets[2] },
    action = function(x, y, z, name)
        if not mcl.crop_grows(x, y, z) or engine.get_light_level(x, y, z) < 9 or random(3) == 1 then return end
        engine.set_block(x, y, z, beets[tonumber(name:sub(-1)) + 1])
    end })
for i = 0, 2 do
    mcl.fertile[beets[i]] = function(x, y, z) if random() < 0.75 then engine.set_block(x, y, z, beets[i + 1]) end end
end
-- what a broken or washed-away crop leaves (a ripe one: the root and seeds)
local function harvest(x, y, z, name)
    if engine.is_creative() then return end
    if name == beets[3] then
        engine.drop_item("beetroot", 1, x + 0.5, y + 0.3, z + 0.5)
        engine.drop_item("beetroot_seeds", random(1, 3), x + 0.5, y + 0.3, z + 0.5)
    else engine.drop_item("beetroot_seeds", 1, x + 0.5, y + 0.3, z + 0.5) end
end
mcl.on_broken(beets, harvest)
engine.register_abm({ label = "beetroot needs farmland", nodenames = beets, interval = 1, chance = 1,
    action = function(x, y, z, name)
        if not mcl.is_farmland(engine.get_block_name(x, y - 1, z)) then
            name = name or engine.get_block_name(x, y, z)
            engine.set_block(x, y, z, "air")
            harvest(x, y, z, name)
        end
    end })
mcl.shaped("beetroot_soup", 1, { "bbb", "bbb", " w " }, { b = "beetroot", w = "bowl" })
mcl.shapeless("red_dye", 1, { "beetroot" })

-- ---- chorus ----
mcl.item("chorus_fruit", "Chorus Fruit")
mcl.item("popped_chorus_fruit", "Popped Chorus Fruit")
furnaces.register_recipe({ input = "chorus_fruit", output = "popped_chorus_fruit", time = 10 })

-- The plant joins up with what is beside it: 64 shapes (down, up, north, south, west, east).
local SIDES = { { 0, -1, 0 }, { 0, 1, 0 }, { 0, 0, -1 }, { 0, 0, 1 }, { -1, 0, 0 }, { 1, 0, 0 } }
local PLANT, FLOWER = {}, { chorus_flower = true, chorus_flower_dead = true }
local plants = {}
for mask = 0, 63 do
    local name = mask == 3 and "chorus_plant" or ("chorus_plant_" .. mask)
    PLANT[name], plants[#plants + 1] = true, name
    local x1, y1, z1, x2, y2, z2 = 0.25, 0.25, 0.25, 0.75, 0.75, 0.75
    if mask & 1 ~= 0 then y1 = 0 end
    if mask & 2 ~= 0 then y2 = 1 end
    if mask & 4 ~= 0 then z1 = 0 end
    if mask & 8 ~= 0 then z2 = 1 end
    if mask & 16 ~= 0 then x1 = 0 end
    if mask & 32 ~= 0 then x2 = 1 end
    block(name, "mcl_chorus_plant.png", { description = "Chorus Plant", model = "models/mcl_chorus_plant_" .. mask .. ".json",
        transparent = true, waterloggable = false, hardness = 0.4, tool = "axe", drops = "", pick = "chorus_plant",
        in_creative = name == "chorus_plant", selection_box = { x1, y1, z1, x2, y2, z2 }, collision_box = true })
end
for _, f in ipairs({ { "chorus_flower", "Chorus Flower" }, { "chorus_flower_dead", "Dead Chorus Flower" } }) do
    block(f[1], "mcl_" .. f[1] .. ".png", { description = f[2], model = "models/mcl_" .. f[1] .. ".json", transparent = true,
        waterloggable = false, hardness = 0.4, tool = "axe", drops = "chorus_flower", pick = "chorus_flower",
        in_creative = f[1] == "chorus_flower", selection_box = { 0, 0, 0, 1, 1, 1 }, collision_box = true })
end
local function joins(n) return PLANT[n] or FLOWER[n] end
-- the shape a plant at x, y, z should have (`get` reads a block: the world's, or one being grown)
function mcl.chorus_shape(x, y, z, get)
    local mask = 0
    for i, d in ipairs(SIDES) do
        local n = get(x + d[1], y + d[2], z + d[3])
        if joins(n) or (i == 1 and n == "end_stone") then mask = mask | (1 << (i - 1)) end
    end
    return mask == 3 and "chorus_plant" or ("chorus_plant_" .. mask)
end
local function relink(x, y, z)
    local name = engine.get_block_name(x, y, z)
    if not PLANT[name] then return end
    local want = mcl.chorus_shape(x, y, z, engine.get_block_name)
    if want ~= name then engine.set_block(x, y, z, want) end
end
-- held up: by end stone or plant below, or (a branch) by a plant beside it that has something under it
local function upheld(x, y, z)
    local below = engine.get_block_name(x, y - 1, z)
    if below == "end_stone" or PLANT[below] then return true end
    for i = 3, 6 do
        local d = SIDES[i]
        if PLANT[engine.get_block_name(x + d[1], y, z + d[3])] then
            local under = engine.get_block_name(x + d[1], y - 1, z + d[3])
            if under == "end_stone" or PLANT[under] then return true end
        end
    end
    return false
end
local function fruit(x, y, z)
    if not engine.is_creative() and random() < 0.5 then engine.drop_item("chorus_fruit", 1, x + 0.5, y + 0.3, z + 0.5) end
end
mcl.on_broken(plants, function(x, y, z) fruit(x, y, z) for _, d in ipairs(SIDES) do relink(x + d[1], y + d[2], z + d[3]) end end)
engine.register_abm({ label = "chorus holds on", nodenames = plants, interval = 0.5, chance = 1,
    action = function(x, y, z)
        if not upheld(x, y, z) then
            engine.set_block(x, y, z, "air")
            fruit(x, y, z)
        else relink(x, y, z) end
    end })

engine.register_abm({ label = "chorus flowers hold on", nodenames = { "chorus_flower", "chorus_flower_dead" }, interval = 0.5,
    chance = 1,
    action = function(x, y, z)
        if not upheld(x, y, z) then
            engine.set_block(x, y, z, "air")
            if not engine.is_creative() then engine.drop_item("chorus_flower", 1, x + 0.5, y + 0.3, z + 0.5) end
        end
    end })

-- The flower climbs: up, or out to the sides, ageing as it branches, until it dies (Minecraft's rules).
-- `get` and `set` let the world maker grow a whole plant at once.
function mcl.chorus_grow(x, y, z, age, get, set, rng)
    local random = rng or random        -- (the world maker brings its own dice)
    local function open(px, py, pz, from)        -- air, with nothing but `from` beside it
        if get(px, py, pz) ~= "air" then return false end
        for i = 3, 6 do
            local d = SIDES[i]
            if not (from and d[1] == -from[1] and d[3] == -from[3]) and get(px + d[1], py, pz + d[3]) ~= "air" then return false end
        end
        return true
    end
    if age >= 5 or get(x, y + 1, z) ~= "air" then return false end
    local below = get(x, y - 1, z)
    local up, ground = false, false
    if below == "end_stone" then up = true
    elseif PLANT[below] then
        local height = 1
        while height < 5 and PLANT[get(x, y - height - 1, z)] do height = height + 1 end
        if get(x, y - height - 1, z) == "end_stone" then ground = true end
        up = height < 2 or height <= random(1, ground and 5 or 4)
    elseif below == "air" then up = true end
    local grown = {}
    if up and open(x, y + 1, z) and get(x, y + 2, z) == "air" then
        grown[1] = { x, y + 1, z, age }
    elseif age < 4 then
        local tries = random(0, 3) + (ground and 1 or 0)
        for _ = 1, tries do
            local d = SIDES[random(3, 6)]
            local px, pz = x + d[1], z + d[3]
            if open(px, y, pz, d) and get(px, y - 1, pz) == "air" then grown[#grown + 1] = { px, y, pz, age + 1 } end
        end
    end
    if #grown == 0 then set(x, y, z, "chorus_flower_dead") return false end
    set(x, y, z, "chorus_plant")
    for _, g in ipairs(grown) do set(g[1], g[2], g[3], "chorus_flower", g[4]) end
    set(x, y, z, mcl.chorus_shape(x, y, z, get))
    return true, grown
end
engine.register_random_tick({ label = "chorus grows", nodenames = { "chorus_flower" },
    action = function(x, y, z)
        mcl.chorus_grow(x, y, z, tonumber(engine.get_metadata(x, y, z)) or 0, engine.get_block_name, function(px, py, pz, n, age)
            if n == "chorus_flower" then engine.set_block_meta(px, py, pz, n, age or 0)
            else
                engine.set_block(px, py, pz, n)
                for _, d in ipairs(SIDES) do relink(px + d[1], py + d[2], pz + d[3]) end
            end
        end)
    end })

-- eating one throws you somewhere nearby (up to 8 blocks each way), onto something to stand on
function mcl.world_cmd.chorus_eaten(who)
    local x, y, z = mcl.player_pos(who)
    if not x then return end
    local function open(px, py, pz) local n = engine.get_block_name(px, py, pz) return n == "air" or n == "tall_grass" end
    for _ = 1, 16 do
        local px, pz = math.floor(x) + random(-8, 8), math.floor(z) + random(-8, 8)
        local py = math.floor(y) + random(-8, 8)
        for _ = 1, 16 do                                      -- down to the ground under that spot
            if not open(px, py - 1, pz) then break end
            py = py - 1
        end
        local under = engine.get_block_name(px, py - 1, pz)
        if under ~= "air" and under ~= "water" and under ~= "lava" and open(px, py, pz) and open(px, py + 1, pz) then
            mcl.sound("mobs_mc_enderman_teleport_src", { x, y + 1, z }, 0.8)
            if mcl.unseat then mcl.unseat(who) end                         -- (1.10)
            mcl.move_player(who, px + 0.5, py, pz + 0.5)
            mcl.sound("mobs_mc_enderman_teleport_dst", { px + 0.5, py + 1, pz + 0.5 }, 0.8)
            return
        end
    end
end

-- ---- the structure block: save a box of the world under a name, and put it back ----
local schematics = require("schematics")
local FIELDS = { "name", "x", "y", "z", "w", "h", "d" }
local LABEL = { name = "Name", x = "Offset X", y = "Offset Y", z = "Offset Z", w = "Size X", h = "Size Y", d = "Size Z" }
local MODES = { "save", "load", "corner", "data" }
local ALL, IS = { "structure_block" }, { structure_block = true }
for _, m in ipairs(MODES) do ALL[#ALL + 1] = "structure_block_" .. m IS["structure_block_" .. m] = true end
for _, name in ipairs(ALL) do
    local texture = "mcl_" .. name .. ".png"
    containers.register(name, { description = "Structure Block", lists = {}, texture = texture, drops = "",
        in_creative = name == "structure_block", props = { hardness = -1 } })
end
local function read(x, y, z)
    local box = containers.at(x, y, z)
    local t = { sname = "", x = "0", y = "1", z = "0", w = "5", h = "5", d = "5", mode = "save", said = "",
                turn = "0", flip = "none", voids = "off" }                -- (1.10: turning, mirroring, showing the voids)
    for k in pairs(t) do local v = box:get(k) if v and v ~= "" then t[k] = tostring(v) end end
    return t
end
local function may(who) return mcl.player_creative(who) and (mcl.mine(who) or (engine.is_player_operator and engine.is_player_operator(who))) end
local function outline(x, y, z, t)
    if not engine.set_outline then return end
    local ox, oy, oz = x + tonumber(t.x), y + tonumber(t.y), z + tonumber(t.z)
    mcl.tell_all("structure_outline", x, y, z, ox, oy, oz, ox + tonumber(t.w) - 1, oy + tonumber(t.h) - 1, oz + tonumber(t.d) - 1)
end
function mcl.game_cmd.structure_outline(x, y, z, a, b, c, d, e, f)
    local key = "structure:" .. x .. "," .. y .. "," .. z
    engine.set_outline(key, { x = tonumber(a), y = tonumber(b), z = tonumber(c) }, { x = tonumber(d), y = tonumber(e), z = tonumber(f) },
        "#ffffff")
end
-- (1.10) its mode and name float over a structure block
local tags = {}                                             -- "x,y,z" -> the unseen creature carrying the words
local function untag(x, y, z)
    local k = x .. "," .. y .. "," .. z
    if tags[k] and tags[k]:is_alive() then tags[k]:remove() end
    tags[k] = nil
end
entities.register("mcl:structure_tag", {
    hitbox = { 0.05, 0.05 }, health = 1, model = "mcl_framed.geo.json", texture = "mcl_blank.png",
    despawn = true, gravity = false, collides = false, solid = false, knockback = false, drops = {},
    on_punch = function() return true end, on_save = function() return nil end,
})
local function tag(x, y, z, t)
    local k = x .. "," .. y .. "," .. z
    local e = tags[k]
    if not (e and e:is_alive()) then e = entities.spawn("mcl:structure_tag", x + 0.5, y + 0.9, z + 0.5); tags[k] = e end
    if e then e:set_nametag(t.mode:upper() .. (t.sname ~= "" and (": " .. t.sname) or "")) end
end
engine.register_abm({ label = "structure block names", nodenames = ALL, interval = 2, chance = 1, run_at_every_load = true,
    action = function(x, y, z) tag(x, y, z, read(x, y, z)) end })

-- (1.10) while "Air and voids: shown" is on, the air (blue) and the structure voids (red) in the box are outlined
local shown = {}                                            -- "x,y,z" of a structure block -> its outline keys
local function voids(x, y, z, t)
    local key = x .. "," .. y .. "," .. z
    mcl.tell_all("structure_voids_clear", key)
    if t.voids ~= "on" then return end
    local ox, oy, oz = x + tonumber(t.x), y + tonumber(t.y), z + tonumber(t.z)
    local n, air = 0, 0
    for dx = 0, tonumber(t.w) - 1 do for dy = 0, tonumber(t.h) - 1 do for dz = 0, tonumber(t.d) - 1 do
        local name = engine.get_block_name(ox + dx, oy + dy, oz + dz)
        if name == "structure_void" and n < 128 then
            n = n + 1
            mcl.tell_all("structure_void", key, ox + dx, oy + dy, oz + dz, "#ff5555")
        elseif name == "air" and air < 300 then
            air = air + 1
            mcl.tell_all("structure_void", key, ox + dx, oy + dy, oz + dz, "#5599ff")
        end
    end end end
end
function mcl.game_cmd.structure_voids_clear(key)
    for _, k in ipairs(shown[key] or {}) do if engine.clear_outline then engine.clear_outline(k) end end
    shown[key] = nil
end
function mcl.game_cmd.structure_void(key, x, y, z, colour)
    if not engine.set_outline then return end
    local k = "void:" .. x .. "," .. y .. "," .. z
    engine.set_outline(k, { x = tonumber(x), y = tonumber(y), z = tonumber(z) }, { x = tonumber(x), y = tonumber(y), z = tonumber(z) }, colour or "#ff5555")
    shown[key] = shown[key] or {}
    shown[key][#shown[key] + 1] = k
end

-- (1.10) Detect: the box between the corner blocks that carry the same name (this block counts as one)
local function detect(x, y, z, t)
    local x1, y1, z1, x2, y2, z2, found = x, y, z, x, y, z, 0
    for dx = -48, 48 do for dy = -48, 48 do for dz = -48, 48 do
        if engine.get_block_name(x + dx, y + dy, z + dz) == "structure_block_corner" then
            if tostring(containers.at(x + dx, y + dy, z + dz):get("sname") or "") == t.sname then
                found = found + 1
                x1, y1, z1 = math.min(x1, x + dx), math.min(y1, y + dy), math.min(z1, z + dz)
                x2, y2, z2 = math.max(x2, x + dx), math.max(y2, y + dy), math.max(z2, z + dz)
            end
        end
    end end end
    if found == 0 then return "No corner block is named " .. t.sname end
    local w, h, d = x2 - x1 - 1, y2 - y1 - 1, z2 - z1 - 1
    if w < 1 or h < 1 or d < 1 or w > 48 or h > 48 or d > 48 then return "The corners make no box of 1 to 48 a side" end
    t.x, t.y, t.z = tostring(x1 + 1 - x), tostring(y1 + 1 - y), tostring(z1 + 1 - z)
    t.w, t.h, t.d = tostring(w), tostring(h), tostring(d)
    return "Size found from " .. found .. " corner(s)"
end

-- save or load, by hand (Enter) or by redstone
local function go(x, y, z, t)
    local ox, oy, oz = x + tonumber(t.x), y + tonumber(t.y), z + tonumber(t.z)
    if t.sname == "" then return "Give it a name first" end
    if t.mode == "save" then
        local s = schematics.capture({ ox, oy, oz }, { ox + tonumber(t.w) - 1, oy + tonumber(t.h) - 1, oz + tonumber(t.d) - 1 })
        s = schematics.map(s, function(_, _, _, block) if block == "structure_void" then return "keep" end end)
        schematics.save(t.sname, s)
        return "Saved " .. t.sname
    elseif t.mode == "load" then
        local s = schematics.load(t.sname)
        if not s and mcl.datapack_structure then                  -- (1.13) from a data pack
            local why
            s, why = mcl.datapack_structure(t.sname)
            if why then return why end
        end
        if not s then return "Nothing is saved as " .. t.sname end
        if t.flip == "x" or t.flip == "z" then s = schematics.flip(s, t.flip) end
        s = schematics.rotate(s, (tonumber(t.turn) or 0) // 90)
        schematics.place(s, ox, oy, oz, { undo = false })
        if mcl.datapack_fill then mcl.datapack_fill(s, ox, oy, oz) end
        local w, h, d = schematics.size(s)
        t.w, t.h, t.d = tostring(w), tostring(h), tostring(d)
        return "Loaded " .. t.sname
    end
    return ""
end
function mcl.structure_powered(x, y, z)
    local t = read(x, y, z)
    if t.mode ~= "save" and t.mode ~= "load" then return end
    local box = containers.at(x, y, z)
    box:set("said", go(x, y, z, t))
    for k, v in pairs(t) do if k ~= "said" then box:set(k, v) end end
    outline(x, y, z, t)
end

mcl.on_broken(ALL,
    function(x, y, z)
        if engine.clear_outline then engine.clear_outline("structure:" .. x .. "," .. y .. "," .. z) end
        mcl.tell_all("structure_voids_clear", x .. "," .. y .. "," .. z)
        untag(x, y, z)
    end)
function mcl.world_cmd.structure(who, x, y, z, what, text)
    if not IS[engine.get_block_name(x, y, z)] or not may(who) or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    local box, t = containers.at(x, y, z), read(x, y, z)
    for field, value in tostring(text):gmatch("(%a)=([^;]*)") do
        local k = field == "n" and "name" or field
        if k == "name" then t.sname = value:gsub("[^%w_%.%-:/]", ""):sub(1, 40)
        elseif LABEL[k] then
            local n = math.floor(tonumber(value) or tonumber(t[k]))
            local big = k == "w" or k == "h" or k == "d"
            t[k] = tostring(math.max(big and 1 or -48, math.min(48, n)))       -- (1.16: up to 48)
        end
    end
    local said = ""
    if what == "mode" then
        local at = 1
        for i, m in ipairs(MODES) do if m == t.mode then at = i end end
        t.mode = MODES[at % #MODES + 1]
        engine.set_block(x, y, z, "structure_block_" .. t.mode)
    elseif what == "go" then
        said = go(x, y, z, t)
    elseif what == "detect" then
        said = t.sname == "" and "Give it a name first" or detect(x, y, z, t)
    elseif what == "turn" then t.turn = tostring(((tonumber(t.turn) or 0) + 90) % 360)
    elseif what == "flip" then t.flip = ({ none = "x", x = "z", z = "none" })[t.flip] or "none"
    elseif what == "voids" then t.voids = t.voids == "on" and "off" or "on"
    end
    t.said = said
    for k, v in pairs(t) do box:set(k, v) end
    outline(x, y, z, t)
    voids(x, y, z, t)
    tag(x, y, z, t)
end

local typed, field = {}, 1
local function values(state)
    local out = {}
    for _, f in ipairs(FIELDS) do out[f] = typed[f] or state[f == "name" and "sname" or f] end
    return out
end
local function packed(v)
    local t = {}
    for _, f in ipairs(FIELDS) do t[#t + 1] = (f == "name" and "n" or f) .. "=" .. tostring(v[f]) end
    return table.concat(t, ";")
end
-- (1.10) the buttons beside the fields
local BUTTONS = { { "turn", 26 }, { "flip", 38 }, { "detect", 50 }, { "voids", 62 } }
local function button_text(b, state)
    if b == "turn" then return "Turn: " .. (state.turn or "0") end
    if b == "flip" then return "Mirror: " .. (state.flip or "none") end
    if b == "voids" then return state.voids == "on" and "Air/void: shown" or "Air/void: hidden" end
    return "Detect size"
end
local SCREEN = {
    title = "Structure Block", image = "mcl_gui_command.png", tx = 8, ty = 5, h = 166, inv_y = 84, lists = {}, slots = {},
    state = function(x, y, z) return read(x, y, z) end,
    draw = function(x0, y0, k, state)
        local v = values(state)
        ui.draw_text("Mode: " .. (state.mode or "save") .. "  (Tab changes it)", x0 + 11 * k, y0 + 24 * k, k * 0.36, 1, 1, 0.6)
        for i, f in ipairs(FIELDS) do
            local label = (f == "name" and state.mode == "data") and "Data" or LABEL[f]      -- (1.10: a marker's text)
            ui.draw_text(label .. ": " .. (v[f] or "") .. (i == field and "_" or ""), x0 + 11 * k, y0 + (24 + i * 6.4) * k, k * 0.32,
                1, 1, i == field and 0.4 or 1)
        end
        for _, b in ipairs(BUTTONS) do
            ui.draw_rect(x0 + 112 * k, y0 + b[2] * k, 56 * k, 11 * k, 0.45, 0.45, 0.45, 1)
            ui.draw_text(button_text(b[1], state), x0 + 115 * k, y0 + (b[2] + 8) * k, k * 0.3, 1, 1, 1)
        end
        ui.draw_text("Up/Down: field. Enter: " .. (state.mode or "save") .. ". " .. (state.said or ""), x0 + 8 * k, y0 + 80 * k,
            k * 0.3, 0.2, 0.2, 0.2)
    end,
    click = function(mx, my, x0, y0, k, x, y, z)
        local px, py = (mx - x0) / k, (my - y0) / k
        for _, b in ipairs(BUTTONS) do
            if px >= 112 and px < 168 and py >= b[2] and py < b[2] + 11 then
                mcl.ask_world("structure", x, y, z, b[1], packed(values(read(x, y, z))))
                return true
            end
        end
        return false
    end,
    char = function(codepoint)
        local f = FIELDS[field]
        local c = codepoint >= 32 and codepoint < 127 and string.char(codepoint)
        if c and c:find(f == "name" and "[%w_%.%-:/]" or "[%d%-]") then typed[f] = ((typed[f] or "") .. c):sub(1, 40) end
        return true
    end,
    key = function(key, x, y, z)
        local f, state = FIELDS[field], read(x, y, z)
        if key == ui.keys.BACKSPACE then typed[f] = (typed[f] or state[f == "name" and "sname" or f]):sub(1, -2)
        elseif key == ui.keys.UP then field = (field - 2) % #FIELDS + 1
        elseif key == ui.keys.DOWN then field = field % #FIELDS + 1
        elseif key == ui.keys.TAB then mcl.ask_world("structure", x, y, z, "mode", packed(values(state)))
        elseif key == ui.keys.ENTER or key == ui.keys.KP_ENTER then
            mcl.ask_world("structure", x, y, z, "go", packed(values(state)))
        end
        return true
    end,
}
for _, name in ipairs(ALL) do mcl.register_screen(name, SCREEN) end
local previous_click = on_right_click_block
function on_right_click_block(x, y, z, name, held, sneaking, repeat_click, ...)
    if IS[name] and not sneaking then
        if not repeat_click and engine.is_creative() then
            typed, field = {}, 1
            containers.open(x, y, z, name)
        end
        return true
    end
    if previous_click then return previous_click(x, y, z, name, held, sneaking, repeat_click, ...) end
    return false
end

mcl.creative_add("Building Blocks", { "end_stone_bricks", "purpur_block", "purpur_pillar", "purpur_slab", "stairs_purpur" })
mcl.creative_add("Functional Blocks", { "end_rod", "structure_block" })
mcl.creative_add("Natural Blocks", { "grass_path", "chorus_plant", "chorus_flower" })
mcl.creative_add("Food & Drinks", { "beetroot", "beetroot_soup", "chorus_fruit" })
mcl.creative_add("Miscellaneous", { "beetroot_seeds", "popped_chorus_fruit" })

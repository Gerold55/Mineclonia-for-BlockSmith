-- Recipes, tools, crafting table, chests and furnaces.
local containers = require("containers")
local furnaces = require("furnaces")

mcl.recipes = {}

-- rows = { "xx", "x " } with a key, e.g. mcl.shaped("stick", 4, { "p", "p" }, { p = "planks" })
function mcl.shaped(output, count, rows, key)
    local w = 0
    for _, r in ipairs(rows) do w = math.max(w, #r) end
    local cells = {}
    for y, r in ipairs(rows) do
        for x = 1, w do
            local c = r:sub(x, x)
            cells[(y - 1) * w + x] = (c == "" or c == " ") and "" or assert(key[c], "no key for " .. c)
        end
    end
    mcl.recipes[#mcl.recipes + 1] = { output = output, count = count, w = w, h = #rows, cells = cells }
end

-- A recipe that doesn't care where things are put: mcl.shapeless("orange_dye", 2, { "red_dye", "yellow_dye" })
function mcl.shapeless(output, count, items)
    local need = { table.unpack(items) }
    table.sort(need)
    mcl.recipes[#mcl.recipes + 1] = { output = output, count = count, need = table.concat(need, ",") }
end

-- things that do for another in any recipe that doesn't ask for them by name
mcl.alias = {}

local find_exact

-- Two of the same tool or piece of armour make one with the uses of both and 5% over (Beta 1.8). Enchantments are lost.
local function repair(grid, size, metas)
    local name, max, uses, n = nil, 0, 0, 0
    for i = 1, size * size do
        if grid[i] ~= "" then
            n = n + 1
            if n > 2 or (name and grid[i] ~= name) then return end
            name, max = grid[i], tools.max_wear(grid[i]) or 0
            if max <= 0 then return end
            uses = uses + max - (tonumber((metas[i] or ""):match("wear=(%d+)")) or 0)
        end
    end
    if n ~= 2 then return end
    local wear = max - math.min(max, uses + math.floor(max * 0.05))
    return name, 1, wear > 0 and ("wear=" .. wear) or ""
end

-- What a size x size grid of names ("" = empty) makes: output, count, the made item's data (a repair only)
mcl.special_recipes = {}       -- fn(grid, size, metas) -> output, count, data (what a fixed recipe can't say: dyeing)
function mcl.find_recipe(grid, size, metas)
    if metas then
        for _, fn in ipairs(mcl.special_recipes) do
            local out, n, meta = fn(grid, size, metas)
            if out then return out, n, meta end
        end
        local name, one, meta
        if not mcl.no_grid_repair then name, one, meta = repair(grid, size, metas) end
        if name then return name, one, meta end
    end
    local out, count = find_exact(grid, size)
    if out then return out, count end
    local same = {}
    for i = 1, size * size do same[i] = mcl.alias[grid[i]] or grid[i] end
    out, count = find_exact(same, size)
    if out and mcl.exact_only and mcl.exact_only[out] then return end
    return out, count
end

function find_exact(grid, size)
    local x0, y0, x1, y1 = size, size, -1, -1
    for y = 0, size - 1 do
        for x = 0, size - 1 do
            if grid[y * size + x + 1] ~= "" then
                x0, y0 = math.min(x0, x), math.min(y0, y)
                x1, y1 = math.max(x1, x), math.max(y1, y)
            end
        end
    end
    if x1 < 0 then return nil end
    local have = {}
    for i = 1, size * size do if grid[i] ~= "" then have[#have + 1] = grid[i] end end
    table.sort(have)
    have = table.concat(have, ",")
    for _, r in ipairs(mcl.recipes) do
        if r.need == have then return r.output, r.count end
    end
    local w, h = x1 - x0 + 1, y1 - y0 + 1
    for _, r in ipairs(mcl.recipes) do
        if r.w == w and r.h == h then
            local straight, mirrored = true, true
            for y = 0, h - 1 do
                for x = 0, w - 1 do
                    local have = grid[(y0 + y) * size + x0 + x + 1]
                    if have ~= r.cells[y * w + x + 1] then straight = false end
                    if have ~= r.cells[y * w + (w - 1 - x) + 1] then mirrored = false end
                end
            end
            if straight or mirrored then return r.output, r.count end
        end
    end
end

-- Tools
tools.register_tier("wood",    { level = 0, speed = 2, durability = 59,   damage = 0 })
tools.register_tier("stone",   { level = 1, speed = 4, durability = 131,  damage = 1 })
tools.register_tier("iron",    { level = 2, speed = 6, durability = 250,  damage = 2 })
tools.register_tier("diamond", { level = 3, speed = 8, durability = 1561, damage = 3 })
tools.register_tier("gold",    { level = 0, speed = 12, durability = 32,  damage = 0 })     -- quick, and soon gone
tools.register_type("pickaxe", { damage = 2, wear_per_hit = 2 })
tools.register_type("axe",     { damage = 3, wear_per_hit = 2 })
tools.register_type("shovel",  { damage = 1, wear_per_hit = 2 })
tools.register_type("sword",   { damage = 4, wear_per_dig = 2, wear_per_hit = 1 })
tools.register_type("hoe",     { damage = 1, wear_per_hit = 1 })          -- (1.9)

local P, C = "planks", "cobble"
local shapes = {
    pickaxe = { "mmm", " s ", " s " },
    axe     = { "mm", "ms", " s" },
    shovel  = { "m", "s", "s" },
    sword   = { "m", "m", "s" },
    hoe     = { "mm", " s", " s" },
}
local materials = {
    { prefix = "wooden",  tier = "wood",    item = P,            label = "Wooden" },
    { prefix = "stone",   tier = "stone",   item = C,            label = "Stone" },
    { prefix = "iron",    tier = "iron",    item = "iron_ingot", label = "Iron" },
    { prefix = "diamond", tier = "diamond", item = "diamond",    label = "Diamond" },
    { prefix = "gold",    tier = "gold",    item = "gold_ingot", label = "Golden" },
}
for _, m in ipairs(materials) do
    for _, kind in ipairs({ "pickaxe", "axe", "shovel", "sword", "hoe" }) do
        local name = m.prefix .. "_" .. kind
        tools.register{ name = name, type = kind, tier = m.tier, image = "mcl_" .. name .. ".png" }
        engine.override_block(name, { description = m.label .. " " .. kind:sub(1, 1):upper() .. kind:sub(2) })
        mcl.stack_size[name] = 1
        mcl.shaped(name, 1, shapes[kind], { m = m.item, s = "stick" })
    end
end

-- Crafting table: right-click for the 3x3 grid (the screen is in mcl_inventory)
engine.register_block("crafting_table", 1, 1, 1,
    { top = "mcl_crafting_table_top.png", bottom = "mcl_planks.png", sides = "mcl_crafting_table_side.png" },
    nil, { description = "Crafting Table", hardness = 2.5, tool = "axe" })

-- Chests are a 3D model. While one is open (or closing) the block is "chest_open", which is only the box:
-- the lid is a separate model, swung on its hinge.
-- (1.4.6) on the 25th of December chests are wrapped as presents
local today = engine.get_date and engine.get_date()
local CHEST_PICTURE = today and today.month == 12 and today.day == 25 and "mcl_chest_model_gift.png" or "mcl_chest_model.png"
local function chest(name, model, in_creative)
    containers.register(name, {
        description = "Chest", lists = { main = 27 }, texture = CHEST_PICTURE, in_creative = in_creative,
        drops = name ~= "chest" and "chest" or nil,
        props = { model = "models/" .. model .. ".geo.json", rotation = "facing", transparent = true,
                  model_texture = CHEST_PICTURE == "mcl_chest_model_gift.png" and CHEST_PICTURE or nil },
    })
end
chest("chest", "mcl_chest")
chest("chest_open", "mcl_chest_base", false)

local lids = {}          -- "x,y,z" -> a lid that is off its box (in this game)
-- each kind of chest: its open block, the picture on its lid, and lid models not in use (each needs its own, to be at
-- its own angle). Another mod's chest: mcl.register_lid_chest(closed, open, picture)
local KINDS, CLOSED = {}, {}
function mcl.register_lid_chest(closed, open, picture)
    KINDS[closed] = { open = open, picture = picture, spare = {} }
    CLOSED[open] = closed
end
mcl.register_lid_chest("chest", "chest_open", CHEST_PICTURE)
-- swap between the two blocks (keeping what a box holds, and the way it faces)
local function swap_chest(x, y, z, name)
    if name == "chest" or name == "chest_open" then containers.swap(x, y, z, name)
    else engine.set_block_meta(x, y, z, name, (tonumber(engine.get_metadata(x, y, z)) or 0) % 4) end
end
local watchers = {}      -- "x,y,z" -> { x, y, z, who = players with it open }   (where the world runs)
local shutting = {}      -- "x,y,z" -> seconds until the box gets its lid back   (where the world runs)

function mcl.chest_opened(x, y, z) mcl.ask_world("lid", x, y, z, true) end
function mcl.chest_closed(x, y, z) mcl.ask_world("lid", x, y, z, false) end

local function is_chest(name) return (KINDS[name] or CLOSED[name]) ~= nil end
local function kind_of_chest(name) return CLOSED[name] or name end

local function let_go(k, who)
    local w = watchers[k]
    if not w then return end
    w.who[who] = nil
    if next(w.who) then
        local n = 0
        for _ in pairs(w.who) do n = n + 1 end
        if mcl.chest_viewers then mcl.chest_viewers(w.x, w.y, w.z, n) end
        return
    end
    watchers[k] = nil
    if mcl.chest_viewers then mcl.chest_viewers(w.x, w.y, w.z, 0) end
    shutting[k] = { x = w.x, y = w.y, z = w.z, t = 0.35 }
    mcl.tell_all("lid", w.x, w.y, w.z, false, 0)
end

function mcl.world_cmd.lid(who, x, y, z, open)
    local k = x .. "," .. y .. "," .. z
    if not open then let_go(k, who) return end
    local name = engine.get_block_name(x, y, z)
    if not is_chest(name) or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    local meta = engine.get_metadata(x, y, z) or 0
    watchers[k] = watchers[k] or { x = x, y = y, z = z, who = {} }
    watchers[k].who[who] = true
    shutting[k] = nil
    if KINDS[name] then swap_chest(x, y, z, KINDS[name].open) end
    mcl.tell_all("lid", x, y, z, true, meta, kind_of_chest(name))
    if mcl.chest_viewers then
        local n = 0
        for _ in pairs(watchers[k].who) do n = n + 1 end
        mcl.chest_viewers(x, y, z, n)
    end
end

function mcl.game_cmd.lid(x, y, z, open, meta, kind)
    local k = x .. "," .. y .. "," .. z
    local L = lids[k]
    if L then L.target = open and 1 or 0 return end
    if not open or not engine.add_model then return end
    local K = KINDS[kind or "chest"]
    local model = table.remove(K.spare) or engine.load_model("mcl_chest_lid.geo.json", K.picture)
    if not model then return end
    local bone = model:get_bone("lid")
    if bone then bone:set_rotation(0, 0, 0) end
    lids[k] = { x = x, y = y, z = z, model = model, open = 0, target = 1, kind = kind or "chest",
        id = engine.add_model(model, x + 0.5, y, z + 0.5, -90 * (meta % 4)) }
end

local previous_leave = on_player_leave
function on_player_leave(name, ...)
    local held = {}
    for k, w in pairs(watchers) do if w.who[name] then held[#held + 1] = k end end
    for _, k in ipairs(held) do let_go(k, name) end
    if previous_leave then return previous_leave(name, ...) end
end

local previous_update = on_update
function on_update(dt, ...)
    for k, c in pairs(shutting) do
        c.t = c.t - (dt or 0)
        if c.t <= 0 then
            shutting[k] = nil
            local closed = CLOSED[engine.get_block_name(c.x, c.y, c.z)]
            if closed then swap_chest(c.x, c.y, c.z, closed) end
        end
    end
    for k, L in pairs(lids) do
        local name = engine.get_block_name(L.x, L.y, L.z)
        local step = (dt or 0) * 3.5
        L.open = L.target > L.open and math.min(L.target, L.open + step) or math.max(L.target, L.open - step)
        local bone = L.model:get_bone("lid")
        if bone then
            local shut = 1 - L.open
            bone:set_rotation((shut * shut * shut - 1) * 80, 0, 0)     -- quick at first, easing into place
        end
        if not is_chest(name) or (L.open == 0 and L.target == 0 and KINDS[name]) then
            engine.remove_model(L.id)
            local spare = KINDS[L.kind].spare
            spare[#spare + 1] = L.model
            lids[k] = nil
        end
    end
    if previous_update then return previous_update(dt, ...) end
end
-- (a world saved with a chest open)
engine.register_lbm({ name = "mcl:close_chests", nodenames = { "chest_open" }, run_at_every_load = true,
    action = function(x, y, z) if not watchers[x .. "," .. y .. "," .. z] then containers.swap(x, y, z, "chest") end end })
furnaces.register("furnace", {
    description = "Furnace",
    texture = { top = "mcl_furnace_top.png", bottom = "mcl_furnace_top.png", sides = "mcl_furnace_side.png",
                front = "mcl_furnace_front.png" },
    lit_texture = { top = "mcl_furnace_top.png", bottom = "mcl_furnace_top.png", sides = "mcl_furnace_side.png",
                    front = "mcl_furnace_front_on.png" },
    props = { rotation = "facing" },
})
containers.install()
-- (1.9) a lit furnace crackles, now and then (each player's game plays its own)
if particles and particles.register_ambient then
    particles.register_ambient({ nodenames = { "furnace_lit" }, action = function(x, y, z)
        if math.random() < 0.04 then sound.play("fire_fire", { pos = { x + 0.5, y + 0.5, z + 0.5 }, gain = 0.25, pitch = 1.3 }) end
    end })
end

engine.register_block("smooth_stone", 1, 1, 1, "mcl_smooth_stone.png", nil,
    { description = "Smooth Stone", hardness = 2, tool = "pickaxe", needs_tool = true, groups = { stone = 1 } })

for _, r in ipairs({ { "cobble", "stone" }, { "stone", "smooth_stone" }, { "sand", "glass" }, { "iron_ore", "iron_ingot" },
                     { "gold_ore", "gold_ingot" }, { "log", "charcoal" },
                     { "beef", "cooked_beef" }, { "porkchop", "cooked_porkchop" } }) do   -- (mutton and rabbit: mcl_release18)
    furnaces.register_recipe({ input = r[1], output = r[2], time = 10 })
end
furnaces.register_fuel("coal", 80)
furnaces.register_fuel("charcoal", 80)
furnaces.register_fuel("log", 15)
furnaces.register_fuel("planks", 15)
furnaces.register_fuel("stick", 5)

mcl.shaped("planks", 4, { "l" }, { l = "log" })
mcl.shaped("stick", 4, { "p", "p" }, { p = P })
mcl.shaped("crafting_table", 1, { "pp", "pp" }, { p = P })
mcl.shaped("torch", 4, { "c", "s" }, { c = "coal", s = "stick" })
mcl.shaped("torch", 4, { "c", "s" }, { c = "charcoal", s = "stick" })
mcl.shaped("chest", 1, { "ppp", "p p", "ppp" }, { p = P })
mcl.shaped("furnace", 1, { "ccc", "c c", "ccc" }, { c = C })

-- Enchanting (1.0). The enchantments are kept on the item by the engine's tools API (enchantments.*); this says
-- what each one does in Mineclonia and adds the table where they are bought with experience levels.

local containers = require("containers")
local json = require("json")
local floor, max, min, random = math.floor, math.max, math.min, math.random

-- ---- the list ----
-- on = what takes it; weight = how often offered; low/step = the power level I needs, and how much more each level needs
local LIST = {}
local function add(name, def) def.name = name; LIST[#LIST + 1] = def; LIST[name] = def end

local DIGGERS = { pickaxe = true, shovel = true, axe = true, hoe = true }      -- (1.16: hoes too)
local ARMOUR = { helmet = true, chestplate = true, leggings = true, boots = true }
local function set(...) local t = {} for _, v in ipairs({ ... }) do t[v] = true end return t end
local SWORD = set("sword")
-- (1.4.6) "book" = what else takes it from an enchanted book at the anvil (the table never offers it for these)
local function axes(kind) return kind == "axe" end
local function shears(kind) return kind == "shears" end
local function wears_out(_, item) return (tools.max_wear(item) or 0) > 0 end

add("protection",            { title = "Protection", max = 4, on = ARMOUR, weight = 10, low = 1, step = 11 })
add("fire_protection",       { title = "Fire Protection", max = 4, on = ARMOUR, weight = 5, low = 10, step = 8 })
add("blast_protection",      { title = "Blast Protection", max = 4, on = ARMOUR, weight = 2, low = 5, step = 8 })
add("projectile_protection", { title = "Projectile Protection", max = 4, on = ARMOUR, weight = 5, low = 3, step = 6 })
add("feather_falling",       { title = "Feather Falling", max = 4, on = set("boots"), weight = 5, low = 5, step = 6 })
add("respiration",           { title = "Respiration", max = 3, on = set("helmet"), weight = 2, low = 10, step = 10 })
add("sharpness",             { title = "Sharpness", max = 5, on = SWORD, weight = 10, low = 1, step = 11, group = "damage", book = axes })
add("smite",                 { title = "Smite", max = 5, on = SWORD, weight = 5, low = 5, step = 8, group = "damage", book = axes })
add("bane_of_arthropods",    { title = "Bane of Arthropods", max = 5, on = SWORD, weight = 5, low = 5, step = 8, group = "damage", book = axes })
add("knockback",             { title = "Knockback", max = 2, on = SWORD, weight = 5, low = 5, step = 20 })
add("fire_aspect",           { title = "Fire Aspect", max = 2, on = SWORD, weight = 2, low = 10, step = 20 })
add("looting",               { title = "Looting", max = 3, on = SWORD, weight = 2, low = 15, step = 9 })
add("efficiency",            { title = "Efficiency", max = 5, on = DIGGERS, weight = 10, low = 1, step = 10,
                               -- (1.5: only on what the tool is for, not on anything it happens to hit)
                               speed = function(l, ctx)
                                   local d = ctx and ctx.block and engine.get_block_def(ctx.block)
                                   if d and (d.tool or "") == "" then return 1 end
                                   return 1 + (l * l + 1) / 6
                               end, book = shears })
add("silk_touch",            { title = "Silk Touch", max = 1, on = DIGGERS, weight = 1, low = 15, step = 0, group = "drops" })     -- (1.9: not on shears)
add("fortune",               { title = "Fortune", max = 3, on = DIGGERS, weight = 2, low = 15, step = 9, group = "drops" })
add("unbreaking",            { title = "Unbreaking", max = 3, on = set("sword", "pickaxe", "shovel", "axe", "helmet", "chestplate",
                               "leggings", "boots", "bow", "crossbow", "fishing_rod", "trident"), weight = 5, low = 5, step = 8, book = wears_out })
-- (1.9) treasure: only found (chests, fishing, traders), never given by the table
add("mending",               { title = "Mending", max = 1, on = set("sword", "pickaxe", "shovel", "axe", "hoe", "helmet",
                               "chestplate", "leggings", "boots", "bow", "crossbow", "fishing_rod", "trident"), weight = 2, low = 25, step = 25,
                               treasure = true, book = function(_, name) return name == "elytra" or name == "shears" or name == "shield" end })
add("frost_walker",          { title = "Frost Walker", max = 2, on = set("boots"), weight = 2, low = 10, step = 10, treasure = true })
-- (1.11) the two curses: treasure too, so the table never gives them
local function wearable(_, name) return name == "elytra" or name == "carved_pumpkin" or name:find("_head$") ~= nil or name:find("_skull$") ~= nil end
add("binding_curse",         { title = "Curse of Binding", max = 1, on = ARMOUR, weight = 1, low = 25, step = 25, treasure = true,
                               curse = true, book = wearable })
add("vanishing_curse",       { title = "Curse of Vanishing", max = 1, on = set("sword", "pickaxe", "shovel", "axe", "hoe", "helmet",
                               "chestplate", "leggings", "boots", "bow", "crossbow", "fishing_rod", "trident"), weight = 1, low = 25, step = 25,
                               treasure = true, curse = true,
                               book = function(kind, name) return wearable(kind, name) or name == "shears" or name == "shield"
                                   or name == "compass" or name == "clock" or (tools.max_wear(name) or 0) > 0 end })
-- (1.7) the fishing rod's own
add("lure",                  { title = "Lure", max = 3, on = set("fishing_rod"), weight = 2, low = 15, step = 9 })
add("luck_of_the_sea",       { title = "Luck of the Sea", max = 3, on = set("fishing_rod"), weight = 2, low = 15, step = 9 })
-- (1.4.6) the table puts Thorns on chestplates; a book puts it on any armour
add("thorns",                { title = "Thorns", max = 3, on = set("chestplate"), weight = 1, low = 10, step = 20,
                               book = function(kind) return ARMOUR[kind] == true end })

-- (1.8) boots that walk through water: a third of the way back to walking speed for each level
add("depth_strider",         { title = "Depth Strider", max = 3, on = set("boots"), weight = 2, low = 10, step = 10 })
add("soul_speed",            { title = "Soul Speed", max = 3, on = set("boots"), weight = 1, low = 10, step = 10, treasure = true, barter_only = true })

-- (1.13) the trident's own. Riptide goes with neither Loyalty nor Channeling.
add("impaling",              { title = "Impaling", max = 5, on = set("trident"), weight = 2, low = 1, step = 8 })
add("loyalty",               { title = "Loyalty", max = 3, on = set("trident"), weight = 5, low = 12, step = 7, group = "tide_loyalty" })
add("riptide",               { title = "Riptide", max = 3, on = set("trident"), weight = 2, low = 17, step = 7,
                               group = { "tide_loyalty", "tide_channel" } })
add("channeling",            { title = "Channeling", max = 1, on = set("trident"), weight = 1, low = 25, step = 0, group = "tide_channel" })

-- the bow's own (1.1)
add("power",                 { title = "Power", max = 5, on = set("bow"), weight = 10, low = 1, step = 10, bow = {
    modify = function(ctx, level) ctx.damage = ctx.damage * (1 + 0.25 * (level + 1)) end } })
add("punch",                 { title = "Punch", max = 2, on = set("bow"), weight = 2, low = 12, step = 14, bow = {
    on_hit = function(ctx)
        local px, _, pz = mcl.player_pos(ctx.owner)
        if ctx.kind ~= "entity" or not px or not ctx.target.add_velocity then return end
        local ex, _, ez = ctx.target:get_pos()
        local l = max(0.1, math.sqrt((ex - px) ^ 2 + (ez - pz) ^ 2))
        ctx.target:add_velocity((ex - px) / l * 5 * ctx.level, 2, (ez - pz) / l * 5 * ctx.level)
    end } })
-- the crossbow's (1.14)
add("multishot",             { title = "Multishot", max = 1, on = set("crossbow"), weight = 2, low = 20, step = 0, group = "crossbow", crossbow = {
    modify = function(ctx) ctx.pellets = ctx.pellets + 2 end,
    on_shoot = function(ctx, _, shot) ctx.fired = (ctx.fired or 0) + 1; if ctx.fired > 1 then shot.data.no_pickup = true end end } })
add("piercing",              { title = "Piercing", max = 4, on = set("crossbow"), weight = 10, low = 1, step = 10, group = "crossbow", crossbow = {
    modify = function(ctx, level) ctx.pierce = ctx.pierce + level end } })
add("quick_charge",          { title = "Quick Charge", max = 3, on = set("crossbow"), weight = 5, low = 12, step = 20, crossbow = {
    draw_time = function(level) return 1 - 0.2 * level end } })
local set_alight             -- (made with the other burning, below)
add("flame",                 { title = "Flame", max = 1, on = set("bow"), weight = 2, low = 15, step = 0, bow = {
    on_shoot = function(_, _, shot) shot.data.flame = true end,           -- (1.4: its arrows light TNT)
    on_hit = function(ctx)
        if ctx.kind == "entity" then set_alight(ctx.target.id, 5, ctx.owner) else ctx.damage = ctx.damage + 4 end
    end } })
add("infinity",              { title = "Infinity", max = 1, on = set("bow"), weight = 1, low = 18, step = 0, bow = {
    keeps_ammo = function(_, ammo) return ammo == "arrow" end,
    on_shoot = function(_, _, shot) shot.data.no_pickup = true end } })        -- (or arrows would multiply)

local FORTUNE = { coal_ore = true, diamond_ore = true, redstone_ore = true, redstone_ore_lit = true, lapis_ore = true, nether_quartz_ore = true, emerald_ore = true, glowstone = true, nether_gold_ore = true }
for _, e in ipairs(LIST) do
    local d = { title = e.title, max_level = e.max, weight = e.weight, exclusive = e.group, speed = e.speed,
                applies_to = function(tool)
                    return e.on[tool.type] == true or (e.book ~= nil and e.book(tool.type, tool.name) == true)
                end }
    if e.name == "silk_touch" then
        d.on_dig = function(ctx)
                if mcl.silk_own and mcl.silk_own[ctx.block] then return end     -- (1.15: hives answer for themselves)
            if tools.type_of(ctx.tool) == "shears" then return end      -- (mcl_shears says what shears get)
            local count = 1                                   -- (1.3) a double slab is two slabs
            if mcl.slabs and mcl.slabs[ctx.block]
               and (tonumber(engine.get_metadata(ctx.pos.x, ctx.pos.y, ctx.pos.z)) or 0) & 3 == 2 then count = 2 end
            ctx.set_drops({ { (ctx.block:gsub("_lit$", ""):gsub("^redstone_lamp_on$", "redstone_lamp")), count } })
            if ctx.block == "ice" then mcl.ask_world("silked", ctx.pos.x, ctx.pos.y, ctx.pos.z) end     -- (it leaves no water)
        end
    elseif e.name == "fortune" then
        d.on_dig = function(ctx)
            local first = ctx.default_drops[1]
            if ctx.block == "leaves" and math.random() < 0.005 * ctx.level and engine.is_authority() then     -- (1.5: apples)
                engine.drop_item("apple", 1, ctx.pos.x + 0.5, ctx.pos.y + 0.3, ctx.pos.z + 0.5)
            end
            if ctx.block:find("^potatoes") or ctx.block:find("^carrots") then
                mcl.ask_world("lucky_crop", ctx.pos.x, ctx.pos.y, ctx.pos.z, ctx.level)
            end
            -- (1.16) gilded blackstone gives nuggets more often: 14%, 25%, always
            if ctx.block == "gilded_blackstone" and first and first[1] == "gilded_blackstone"
               and math.random() < ((ctx.level >= 3 and 1 or ctx.level == 2 and 0.25 or 1 / 7) - 0.1) / 0.9 then
                ctx.set_drops({ { "gold_nugget", random(2, 5) } })
            end
            if FORTUNE[ctx.block] and first then
                local def = engine.get_block_def(ctx.block)
                ctx.set_drops({ { def and def.drops ~= "" and def.drops or first[1], first[2] * (1 + max(0, random(0, ctx.level + 1) - 1)) } })
            end
        end
    elseif e.name == "unbreaking" then
        d.on_wear = function(ctx) if random() < ctx.level / (ctx.level + 1) then ctx.amount = 0 end end
    end
    if e.bow or e.crossbow then
        local b = { title = e.title, max_level = e.max, types = { e.bow and "bow" or "crossbow" } }
        for k, v in pairs(e.bow or e.crossbow) do b[k] = v end
        ranged.register_enchant(e.name, b)
    else
        enchantments.register(e.name, d)
    end
end

local function read(meta) return enchantments.read(meta or "") or {} end

-- names under an item in the inventory
mcl.tooltip_lines[#mcl.tooltip_lines + 1] = function(stack, lines)
    local mine = read(stack.meta)
    for _, e in ipairs(LIST) do
        if mine[e.name] then
            local text = e.max == 1 and e.title or enchantments.title(e.name, mine[e.name])
            lines[#lines + 1] = e.curse and { text, 1, 0.33, 0.33 } or text      -- (curses in red)
        end
    end
end

-- is this stack under that curse? ("binding" or "vanishing")
function mcl.cursed(stack, which) return stack ~= nil and (read(stack.meta)[which .. "_curse"] or 0) > 0 end

-- ---- what takes what ----
local function kind_of(item)
    local t = tools.type_of(item)
    if t then return t end
    local part = item:match("_(helmet)$") or item:match("_(chestplate)$") or item:match("_(leggings)$") or item:match("_(boots)$")
    return part
end
local function fits(item)
    if item == "book" then return "book" end          -- (1.7) a plain book comes out holding whatever it is given
    local kind = kind_of(item)
    if not kind then return nil end
    for _, e in ipairs(LIST) do if e.on[kind] then return kind end end
end
mcl.enchant_list, mcl.enchant_kind = LIST, fits          -- (the anvil combines them)
-- may a book put this enchantment on this item?
function mcl.enchant_takes(e, item)
    local kind = kind_of(item)
    return e.on[kind or ""] == true or (e.book ~= nil and e.book(kind, item) == true)
end

-- ---- enchanted books (1.4.6): one enchantment, kept on the stack, given to an item at the anvil ----
mcl.item("enchanted_book", "Enchanted Book", "mcl_enchanted_book.png")
mcl.stack_size.enchanted_book = 1
function mcl.book_meta(name, level) return enchantments.with("", name, level) end
-- a book at random: the commoner the enchantment, the likelier; any of its levels
function mcl.random_book_meta()
    local total = 0
    for _, e in ipairs(LIST) do total = total + e.weight end
    local n, i = random(1, total), 0
    repeat i = i + 1; n = n - LIST[i].weight until n <= 0
    local level = random(1, LIST[i].max)
    return mcl.book_meta(LIST[i].name, level), LIST[i], level
end
do                                                         -- every one of them, in the creative inventory
    local all = {}
    for _, e in ipairs(LIST) do
        for level = 1, e.max do all[#all + 1] = "enchanted_book|" .. mcl.book_meta(e.name, level) end
    end
    mcl.creative_add("Ingredients", all)
end

-- ---- Thorns (1.4.6): each piece worn has 15% a level to hurt whoever hurts you, and wears a little for it ----
local thorny = {}                          -- player -> { levels on the four pieces }   (where the world runs)
function mcl.world_cmd.thorns(who, text)
    local t = {}
    for v in tostring(text):gmatch("%d") do if #t < 4 then t[#t + 1] = tonumber(v) end end
    thorny[who] = t
end
function mcl.game_cmd.thorns_wear(mask)
    if not (mcl.armor and mcl.armor.wear) or engine.is_creative() then return end
    for i = 1, 4 do if mask & (1 << (i - 1)) ~= 0 then mcl.armor.wear(i, 2) end end
end
-- `attacker`: an entity's id, or a player's name
function mcl.thorns(victim, attacker)
    local t = thorny[victim]
    if not t or not attacker or attacker == victim then return 0 end
    local most, mask = 0, 0
    for i = 1, 4 do
        if (t[i] or 0) > 0 and random() < 0.15 * t[i] then
            most, mask = max(most, random(1, 4)), mask | (1 << (i - 1))
        end
    end
    if most == 0 then return 0 end
    local vx, vy, vz = mcl.player_pos(victim)
    if vx then mcl.sound("mcl_made_thorns", { vx, vy + 1, vz }, 0.8) end
    if type(attacker) == "number" then
        local e = entities.get(attacker)
        if e then e:damage(most, victim) end
    elseif attacker ~= "" then
        entities.damage_player(attacker, most, "You were killed while trying to hurt " .. victim)
    end
    mcl.tell(victim, "thorns_wear", mask)
    return most
end
-- a fourth thing may be said when a player is hurt: who did it
local hurt = entities.damage_player
function entities.damage_player(name, amount, reason, attacker, ...)
    local r = hurt(name, amount, reason, attacker, ...)
    if attacker and mcl.authority() and not mcl.player_creative(name) then mcl.thorns(name, attacker) end
    return r
end

local attributes = require("attributes")
function mcl.world_cmd.depth(who, level)
    level = math.max(0, math.min(3, tonumber(level) or 0))
    if level > 0 then attributes.add_modifier(who, "base:swim", "mcl:depth_strider", { op = "mul_base", value = 0.32 * level })
    else attributes.remove_modifier(who, "base:swim", "mcl:depth_strider") end
end
local worn_told, depth_told
local previous_thorns = on_update
function on_update(dt, ...)
    if mcl.playing() and mcl.armor and mcl.armor.slot then
        local t = {}
        for i = 1, 4 do
            local s = mcl.armor.slot(i).get()
            t[i] = s and (enchantments.read(s.meta or "").thorns or 0) or 0
        end
        local text = table.concat(t)
        if text ~= (worn_told or "0000") then worn_told = text; mcl.ask_world("thorns", text) end
        local feet = mcl.armor.slot(4).get()
        local depth = feet and (enchantments.read(feet.meta or "").depth_strider or 0) or 0
        if depth ~= depth_told then depth_told = depth; mcl.ask_world("depth", depth) end
    end
    if previous_thorns then return previous_thorns(dt, ...) end
end

-- ---- choosing ----
local function stream(seed)
    local s = (seed * 2654435761) % 4294967296
    return function(lo, hi)
        s = (s * 1664525 + 1013904223) % 4294967296
        return lo + floor((s // 65536) / 65536 * (hi - lo + 1))
    end
end
local function hash_text(s) local h = 0 for i = 1, #s do h = (h * 31 + s:byte(i)) % 1000003 end return h end

-- the three prices for this item at this table, with this many bookshelves
local function prices(seed, item, shelves)
    local r = stream(seed + hash_text(item))
    local base = r(1, 8) + shelves // 2 + r(0, shelves)
    return { max(base // 3, 1), min(30, base * 2 // 3 + 1), min(30, max(base, shelves * 2)) }
end

-- what a price buys
local function choose(seed, item, price, slot)
    local kind = fits(item)
    local r = stream(seed + hash_text(item) * 7 + slot * 101 + price)
    local power = price + r(0, 2)
    local pool = {}
    for _, e in ipairs(LIST) do
        if (e.on[kind] or kind == "book") and not e.treasure then
            local level = 0
            for l = 1, e.max do if e.low + e.step * (l - 1) <= power then level = l end end
            if level > 0 then pool[#pool + 1] = { e = e, level = level } end
        end
    end
    local picked, groups = {}, {}
    while #pool > 0 do
        local total = 0
        for _, c in ipairs(pool) do total = total + c.e.weight end
        local n, i = r(1, total), 0
        repeat i = i + 1; n = n - pool[i].e.weight until n <= 0
        local c = table.remove(pool, i)
        if not (c.e.group and groups[c.e.group]) then
            picked[#picked + 1] = c
            if c.e.group then groups[c.e.group] = true end
            if r(1, 50) > power + 1 then break end      -- (the higher the price, the likelier another)
            power = power // 2
        end
    end
    return picked
end

-- ---- the table ----
containers.register("enchanting_table", {
    description = "Enchantment Table", lists = { item = 1, lapis = 1 }, tool = "pickaxe",
    texture = "mcl_enchanting_table_side.png",
    props = { model = "models/mcl_enchanting_table.json", hardness = 5, needs_tool = true, transparent = true, light = 7,
              waterloggable = false, selection_box = { 0, 0, 0, 1, 0.75, 1 }, collision_box = true, collision_height = 0.75 },
})
mcl.shaped("enchanting_table", 1, { " b ", "dod", "ooo" }, { b = "book", d = "diamond", o = "obsidian" })

-- bookshelves two blocks away (level with the table or one up), with nothing between; fifteen is the most that count
local function shelves(x, y, z)
    local n = 0
    for dx = -2, 2 do
        for dz = -2, 2 do
            if max(math.abs(dx), math.abs(dz)) == 2 then
                for dy = 0, 1 do
                    if engine.get_block_name(x + dx, y + dy, z + dz) == "bookshelf" then
                        local gx = x + (math.abs(dx) == 2 and dx // 2 or dx)
                        local gz = z + (math.abs(dz) == 2 and dz // 2 or dz)
                        if engine.get_block_name(gx, y + dy, gz) == "air" then n = n + 1 end
                    end
                end
            end
        end
    end
    return min(15, n)
end

local used = {}          -- "x,y,z" -> how often this table has been used: new offers each time
local function seed_of(x, y, z) return (x * 73856093 + y * 19349663 + z * 83492791 + (used[x .. "," .. y .. "," .. z] or 0) * 15485863) % 2147483647 end

function mcl.world_cmd.enchant(who, x, y, z, slot)
    if engine.get_block_name(x, y, z) ~= "enchanting_table" or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    if slot ~= 1 and slot ~= 2 and slot ~= 3 then return end
    local box = containers.at(x, y, z)
    local item, count, meta = box:stack("item", 1)
    if not item or count ~= 1 or not fits(item) or next(read(meta)) then return end
    local price = prices(seed_of(x, y, z), item, shelves(x, y, z))[slot]
    -- (1.8) you need the level shown, but it takes only one, two or three of them, and as much lapis
    if not mcl.player_creative(who) then
        local stone, have, data = box:stack("lapis", 1)
        if stone ~= "lapis_lazuli" or have < slot or (experience.get(who) or 0) < price
           or not experience.take_levels(who, slot) then return end
        if have > slot then box:set_stack("lapis", 1, stone, have - slot, data) else box:set_stack("lapis", 1, nil) end
    end
    local got = choose(seed_of(x, y, z), item, price, slot)
    for _, c in ipairs(got) do meta = enchantments.with(meta or "", c.e.name, c.level) end
    if item == "book" and #got > 0 then item = "enchanted_book" end
    box:set_stack("item", 1, item, 1, meta)
    used[x .. "," .. y .. "," .. z] = (used[x .. "," .. y .. "," .. z] or 0) + 1
    mcl.sound("mcl_enchanting_enchant", { x + 0.5, y + 0.8, z + 0.5 }, 0.9)
    if mcl.stat then mcl.stat(who, "enchanted") end
end

local BUTTON_X, BUTTON_Y, BUTTON_W, BUTTON_H = 60, 14, 108, 19
mcl.register_screen("enchanting_table", {
    title = "Enchant", image = "mcl_gui_enchanting.png", tx = 8, ty = 1, h = 166, inv_y = 84,
    lists = { item = 1, lapis = 1 },
    slots = { { "item", 1, 15, 47, accept = function(n) return fits(n) ~= nil end },
              { "lapis", 1, 35, 47, accept = function(n) return n == "lapis_lazuli" end } },
    state = function(x, y, z) return { seed = seed_of(x, y, z), shelves = shelves(x, y, z) } end,
    draw = function(x0, y0, k, state, blit, x, y, z)
        -- (the panel's picture has the one slot: the lapis slot is drawn here)
        if not mcl.open_stack("lapis", 1) then     -- (empty: a blue ground says what goes there)
            ui.draw_rect(x0 + 34 * k, y0 + 46 * k, 18 * k, 18 * k, 0.16, 0.15, 0.14, 1)
            ui.draw_rect(x0 + 35 * k, y0 + 47 * k, 16 * k, 16 * k, 0.2, 0.26, 0.5, 0.55)
        else                                        -- (only the frame, or it would cover the stone)
            ui.draw_rect(x0 + 34 * k, y0 + 46 * k, 18 * k, k, 0.16, 0.15, 0.14, 1)
            ui.draw_rect(x0 + 34 * k, y0 + 63 * k, 18 * k, k, 0.16, 0.15, 0.14, 1)
            ui.draw_rect(x0 + 34 * k, y0 + 46 * k, k, 18 * k, 0.16, 0.15, 0.14, 1)
            ui.draw_rect(x0 + 51 * k, y0 + 46 * k, k, 18 * k, 0.16, 0.15, 0.14, 1)
        end
        ui.draw_text("Bookshelves " .. (state.shelves or 0) .. "/15", x0 + 8 * k, y0 + 76 * k, k * 0.36, 0.85, 0.83, 0.8)
        local stack = mcl.open_stack and mcl.open_stack("item", 1)
        if not stack or not fits(stack.name) or next(read(stack.meta)) then return end
        local level = experience.get()
        local lapis = mcl.open_stack("lapis", 1)
        local have = lapis and lapis.name == "lapis_lazuli" and lapis.count or 0
        local mx, my = ui.get_mouse()
        for i, price in ipairs(prices(state.seed or 0, stack.name, state.shelves or 0)) do
            local bx, by = x0 + BUTTON_X * k, y0 + (BUTTON_Y + (i - 1) * BUTTON_H) * k
            local can = engine.is_creative() or (level >= price and have >= i)
            local over = can and mx >= bx and mx < bx + BUTTON_W * k and my >= by and my < by + BUTTON_H * k
            ui.draw_rect(bx + k, by + k, (BUTTON_W - 2) * k, (BUTTON_H - 2) * k, over and 0.55 or 0.25,
                         over and 0.45 or 0.18, over and 0.75 or 0.12, over and 0.45 or 0.22)
            local first = choose(state.seed or 0, stack.name, price, i)[1]
            local hint = first and (enchantments.title(first.e.name, first.level) .. " . . . ?") or "?"
            ui.draw_text(i .. " lv, " .. i .. " lapis", bx + 5 * k, by + 17 * k, k * 0.24, 0.2, 0.25, 0.55)
            ui.draw_text(hint, bx + 5 * k, by + 13 * k, k * 0.38, can and 0.22 or 0.45, can and 0.14 or 0.4, can and 0.08 or 0.36)
            local text = tostring(price)
            ui.draw_text(text, bx + (BUTTON_W - 5) * k - ui.text_width(text, k * 0.45), by + 14 * k, k * 0.45,
                         can and 0.15 or 0.55, can and 0.55 or 0.15, 0.1)
        end
    end,
    click = function(mx, my, x0, y0, k, x, y, z)
        local bx, by = x0 + BUTTON_X * k, y0 + BUTTON_Y * k
        if mx < bx or mx >= bx + BUTTON_W * k or my < by or my >= by + 3 * BUTTON_H * k then return false end
        mcl.ask_world("enchant", x, y, z, floor((my - by) / (BUTTON_H * k)) + 1)
        return true
    end,
})

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if block == "enchanting_table" and not sneaking then
        if not repeat_click then containers.open(x, y, z, block) end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

-- ---- armour ----
local function worn(part, name)          -- the levels of an enchantment over the pieces worn
    local total = 0
    if not mcl.armor then return 0 end
    for i = 1, 4 do
        if not part or part == i then
            local s = mcl.armor.slot(i).get()
            if s then total = total + (read(s.meta)[name] or 0) end
        end
    end
    return total
end

local damage = mcl.damage
local carry = 0
function mcl.damage(amount, reason, ...)
    reason = reason or ""
    if not mcl.player or mcl.player.dead or engine.is_creative() or amount <= 0 or reason == "You starved" then
        return damage(amount, reason, ...)
    end
    if reason == "You drowned" then
        local breath = worn(1, "respiration")
        if random() < breath / (breath + 1) then return end
        return damage(amount, reason, ...)
    end
    local guard = worn(nil, "protection")
    if reason == "You burned in lava" or reason == "You went up in flames" then guard = guard + 2 * worn(nil, "fire_protection")
    elseif reason == "You fell too far" then guard = guard + 3 * worn(4, "feather_falling")
    elseif reason:find("[Bb]low") or reason:find("xplo") or reason:find("creeper") then guard = guard + 2 * worn(nil, "blast_protection")
    elseif reason == "projectile" or reason:find("rrow") or reason:find("shot") or reason:find("ghast") then
        guard = guard + 2 * worn(nil, "projectile_protection")
    end
    if guard <= 0 then return damage(amount, reason, ...) end
    carry = carry + amount * (1 - min(20, guard) * 0.04)
    local left = floor(carry)
    carry = carry - left
    if left > 0 then return damage(left, reason, ...) end
end

-- ---- swords ----
local UNDEAD = { ["mcl:zoglin"] = true, ["mcl:zombie"] = true, ["mcl:skeleton"] = true, ["mcl:zombie_pigman"] = true,
                 ["mcl:wither_skeleton"] = true, ["mcl:zombie_villager"] = true, ["mcl:wither"] = true }
local BUGS = { ["mcl:spider"] = true, ["mcl:cave_spider"] = true, ["mcl:silverfish"] = true }
mcl.bugs = BUGS                        -- (1.15: bees join them)
local burning, looters = {}, {}          -- id -> { time, tick, by };  id -> { level, until }
function set_alight(id, time, by) burning[id] = { time = time, tick = 1, by = by } end
mcl.set_alight = set_alight
function mcl.is_alight(id) return burning[id] ~= nil end
function mcl.put_out(id) burning[id] = nil end
function mcl.alight_ids()
    local out = {}
    for id in pairs(burning) do out[#out + 1] = id end
    return out
end

-- a guest's hotbar is in their own game: it says what is in its hand
local told_item, told_meta
local carried = {}                        -- player -> { item, meta }
function mcl.world_cmd.held(who, item, meta) carried[who] = { tostring(item), tostring(meta or "") } end
-- the data on what a player holds, as the world knows it
function mcl.held_meta_of(who, item)
    if mcl.mine(who) then
        local slot = hotbar.get_active_slot()
        return hotbar.get_slot(slot) == item and hotbar.get_slot_meta(slot) or nil
    end
    local c = carried[who]
    return c and c[1] == item and c[2] or nil
end

local clock = 0
local hit = entities.get_attack_damage
function entities.get_attack_damage(item, player, id, ...)
    local d, meta
    if mcl.mine(player) then
        meta = hotbar.get_slot_meta(hotbar.get_active_slot())
        if hotbar.get_slot(hotbar.get_active_slot()) ~= item then meta = "" end
        d = hit(item, player, id, ...)
    else
        local c = carried[player]
        meta = c and c[1] == item and c[2] or ""
        d = tools.is_tool(item) and (tools.damage_of(item) or hit(item, player, id, ...)) or hit(item, player, id, ...)
    end
    local mine = read(meta)
    if not next(mine) then return d end
    local e = id and entities.get(id)
    local name = e and e.name
    if (mine.sharpness or 0) > 0 then d = d + 0.5 + 0.5 * mine.sharpness end      -- (1.9)
    if name and UNDEAD[name] then d = d + 2.5 * (mine.smite or 0) end
    if name and BUGS[name] then d = d + 2.5 * (mine.bane_of_arthropods or 0) end
    if name and mcl.aquatic and mcl.aquatic[name] then d = d + 2.5 * (mine.impaling or 0) end      -- (1.13)
    if e and mine.knockback then
        local px, py, pz = mcl.player_pos(player)
        local ex, _, ez = e:get_pos()
        if px and e.add_velocity then
            local l = max(0.1, math.sqrt((ex - px) ^ 2 + (ez - pz) ^ 2))
            mcl.sound("mcl_made_knockback", { ex, py + 1, ez }, 0.8)
            e:add_velocity((ex - px) / l * 5 * mine.knockback, 2, (ez - pz) / l * 5 * mine.knockback)
        end
    end
    if id and mine.fire_aspect then burning[id] = { time = 4 * mine.fire_aspect, tick = 1, by = player } end
    if id and mine.looting then looters[id] = { level = mine.looting, till = clock + 8 } end
    return d
end

-- looting: more from whatever it kills
for name, def in pairs(entities._defs) do
    if name:find("^mcl:") and def.drops and def.health then
        local death = def.on_death
        def.on_death = function(self, killer, ...)
            local l = looters[self.id]
            self.looting = l and l.till >= clock and l.level or 0      -- (for drops a creature makes itself)
            self.was_alight = burning[self.id] ~= nil
            looters[self.id], burning[self.id] = nil, nil
            local keep = death and death(self, killer, ...)
            if not keep and l and l.till >= clock then
                local x, y, z = self:get_pos()
                for _, drop in ipairs(def.drops) do
                    local n = random(0, l.level)
                    if n > 0 then engine.drop_item(drop[1], n, x, y + 0.3, z) end
                end
            end
            return keep
        end
    end
end

local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    clock = clock + (dt or 0)
    if mcl.authority() then
        for id, b in pairs(burning) do
            local e = entities.get(id)
            if not e or b.time <= 0 or not e:get_pos() then burning[id] = nil     -- (gone, however it went)
            else
                b.time, b.tick = b.time - dt, b.tick - dt
                do  -- rain and water put it out
                    local x, y, z = e:get_pos()
                    local at = engine.get_block_name(floor(x), floor(y + 0.1), floor(z))
                    if at == "water" or at == "flowing_water" or (mcl.raining_at and mcl.raining_at(x, y + 1, z)) then b.time = 0 end
                end
                if particles and particles.spawn and b.time > 0 then
                    local x, y, z = e:get_pos()
                    particles.spawn({ pos = { x + random() - 0.5, y + random(), z + random() - 0.5 }, texture = "mcl_crit.png",
                                      color = { 1, 0.5, 0.1 }, life = 0.4, size = 0.08, glow = true, velocity = { 0, 1, 0 }, gravity = 0 })
                end
                if b.tick <= 0 then b.tick = 1; e:damage(1, b.by) end
            end
        end
    elseif engine.is_in_game() then
        local slot = hotbar.get_active_slot()
        local item, meta = hotbar.get_slot(slot) or "", hotbar.get_slot_meta(slot) or ""
        if item ~= told_item or meta ~= told_meta then told_item, told_meta = item, meta; mcl.ask_world("held", item, meta) end
    end
end

-- enchanted things shimmer: in the hotbar, in the screens and in the hand (the engine draws it)
if engine.add_glint_rule then
    engine.add_glint_rule(function(_, meta)
        return meta ~= nil and meta ~= "" and next(enchantments.read(meta)) ~= nil
    end)
end

-- ---- the book over the table ----
-- It floats and turns to whoever is nearest, opens when they come close, and its pages turn for as long as
-- somebody has the table's screen open, so others can see it is in use. Each player's game draws its own.
local FRAMES, FRAME = 8, 0.055          -- leaves in one turn, and how long each shows
local busy = {}                         -- "x,y,z" -> { till, x, z = where the one using it stands }
local clock_now = 0

function mcl.game_cmd.bookuse(x, y, z, ux, uz)
    busy[x .. "," .. y .. "," .. z] = { till = clock_now + 1.2, x = ux, z = uz }
end

local told = 0
local previous_tell = on_update
function on_update(dt, ...)
    clock_now = clock_now + (dt or 0)
    if mcl.playing() and mcl.authority() and clock_now - told > 0.4 then
        told = clock_now
        for _, w in ipairs(mcl.watched("enchanting_table")) do
            local px, _, pz = mcl.player_pos(w.who)
            if px then mcl.tell_all("bookuse", w.x, w.y, w.z, px, pz) end
        end
    end
    if previous_tell then return previous_tell(dt, ...) end
end

if engine.add_model then
    local books, models = {}, {}
    local function model(name)
        if models[name] == nil then models[name] = engine.load_model(name .. ".geo.json", "mcl_enchanting_book.png") or false end
        return models[name]
    end
    local function place(name, b, y)
        local m = model(name)
        return m and engine.add_model(m, b.x + 0.5, y, b.z + 0.5, b.yaw, 0.9) or nil
    end
    local function drop(b)
        if b.id then engine.remove_model(b.id); b.id = nil end
        if b.leaves then for _, id in ipairs(b.leaves) do engine.remove_model(id) end b.leaves = nil end
    end
    -- Each player's game looks round itself for tables (a joined player has no world to be told by).
    local look_in = 0
    local function found(x, y, z)
        local k = x .. "," .. y .. "," .. z
        books[k] = books[k] or { x = x, y = y, z = z, yaw = 0, open = 0, turn = 0 }
    end
    local function look_round(px, py, pz)
        local bx, by, bz = floor(px), floor(py), floor(pz)
        for x = bx - 12, bx + 12 do
            for z = bz - 12, bz + 12 do
                for y = by - 4, by + 5 do
                    if engine.get_block_name(x, y, z) == "enchanting_table" then found(x, y, z) end
                end
            end
        end
    end
    local function animate(dt)
        local px, py, pz
        if engine.is_in_game() then px, py, pz = engine.get_player_position() end
        look_in = look_in - dt
        if px and look_in <= 0 then look_in = 0.7; look_round(px, py, pz) end
        for k, b in pairs(books) do
            local far = not px or math.abs(b.x - px) > 24 or math.abs(b.z - pz) > 24 or math.abs(b.y - py) > 16
            if far or engine.get_block_name(b.x, b.y, b.z) ~= "enchanting_table" then
                drop(b); books[k] = nil
            else
                local use = busy[k]
                if use and use.till < clock_now then busy[k], use = nil, nil end
                local fx, fz = px, pz                     -- who it faces: the one using it, else you
                if use then fx, fz = use.x, use.z end
                local dx, dz = fx - (b.x + 0.5), fz - (b.z + 0.5)
                local near = use ~= nil or (dx * dx + dz * dz < 9 and math.abs(py - b.y) < 3)
                if near then
                    local to = math.deg(math.atan(-dx, -dz))          -- its pages (the -z side) towards them
                    local turn = (to - b.yaw + 180) % 360 - 180
                    b.yaw = b.yaw + turn * min(1, dt * 6)
                else
                    b.yaw = (b.yaw + dt * 20) % 360
                end
                local before = b.open
                b.open = max(0, min(1, b.open + (near and dt or -dt) * 4))
                if before < 1 and b.open >= 1 then b.turn = FRAMES * FRAME end       -- a leaf settles as it opens
                local want = b.open >= 1 and "mcl_book_open" or b.open > 0 and "mcl_book_half" or "mcl_book_shut"
                if b.shape ~= want then drop(b); b.shape = want end
                local y = b.y + 0.55 + math.sin(clock_now * 2) * 0.04
                if not b.id then b.id = place(want, b, y)
                else engine.move_model(b.id, b.x + 0.5, y, b.z + 0.5, b.yaw) end
                -- turning leaves: one after another while the table is in use
                if use and b.turn <= 0 then b.turn = FRAMES * FRAME + 0.12 end
                b.turn = b.turn - dt
                local frame = 0
                if b.open >= 1 and b.turn > 0 and b.turn <= FRAMES * FRAME then
                    frame = min(FRAMES, floor((FRAMES * FRAME - b.turn) / FRAME) + 1)
                end
                if frame > 0 and not b.leaves then
                    b.leaves = {}
                    for i = 1, FRAMES do b.leaves[i] = place("mcl_book_turn" .. i, b, y); engine.set_model_visible(b.leaves[i], false) end
                end
                if b.leaves then
                    for i, id in ipairs(b.leaves) do
                        engine.move_model(id, b.x + 0.5, y, b.z + 0.5, b.yaw)
                        engine.set_model_visible(id, i == frame)
                    end
                end
            end
        end
    end
    local previous = on_update
    function on_update(dt, ...)
        if engine.is_in_game and engine.is_in_game() then animate(dt or 0) end
        if previous then return previous(dt, ...) end
    end
end

-- an enchantment as a table would give it, for those who sell enchanted things (a priest)
function mcl.roll_enchants(item, power, seed)
    local meta = ""
    if not fits(item) then return meta end
    for _, c in ipairs(choose(seed, item, power, 1)) do meta = enchantments.with(meta, c.e.name, c.level) end
    return meta
end

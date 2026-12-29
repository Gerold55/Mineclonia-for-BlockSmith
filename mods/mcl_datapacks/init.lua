-- 1.13's data packs. A pack is a folder or a .zip kept with the world:
--   saves/<world>/data/datapacks/<pack>[.zip]/data/<space>/
--        advancements/<path>.json      structures/<path>.nbt (loaded by a structure block named <space>:<path>)
--        functions/<path>.mcfunction         tags/functions/{tick,load}.json  (space "minecraft")
--        tags/{blocks,items}/<name>.json     recipes/<name>.json              loot_tables/<path>.json
-- /datapack list | enable <pack> | disable <pack>. They are read once; /reload reads them again.
-- With them: ^ coordinates, "teleport ... facing", /data and /bossbar.
local json = require("json")
local furnaces = require("furnaces")
local loot = require("loot")
local floor = math.floor
local COMMANDS, select_any = mcl.commands, mcl.select_any

-- Minecraft's 1.13 names for things this game calls something else
local ALIAS = { oak_planks = "planks", oak_log = "log", cobblestone = "cobble",
    oak_sapling = "sapling", oak_leaves = "leaves",
    grass_block = "grass", oak_stairs = "stairs_wood", cod = "fish", cooked_cod = "cooked_fish",
    tropical_fish = "clownfish", terracotta = "hardened_clay" }
local function exists(n) return n ~= nil and ((engine.get_block_id(n) or 0) ~= 0 or (mcl.pictures or {})[n] ~= nil) end
local function known(name)
    local n = tostring(name or ""):gsub("^minecraft:", ""):gsub("^mcl:", "")
    if exists(n) then return n end
    local colour = n:match("^(.+)_wool$")
    if colour then return "wool_" .. colour end
    return ALIAS[n] or n
end

-- ---- what the packs hold ----
local packs, world                       -- { functions = {}, tags = {}, recipes = {}, loot = {}, names = {} }
local function disabled()
    local out = {}
    for n in tostring(engine.get_shared("datapacks.disabled") or ""):gmatch("[^,]+") do out[n] = true end
    return out
end
local function parse(file)
    local text = engine.read_world_data and engine.read_world_data(file)
    if not text then return nil end
    local t, err = json.decode(text)
    if not t then print("[Data pack] " .. file .. ": " .. tostring(err)) end
    return t
end
local function index()
    local out = { functions = {}, tags = { blocks = {}, items = {}, functions = {}, entity_types = {} }, recipes = {}, loot = {}, names = {},
                  advancements = {}, structures = {}, predicates = {} }
    local off, seen = disabled(), {}
    local files = engine.list_world_data and engine.list_world_data("datapacks") or {}
    table.sort(files)
    for _, f in ipairs(files) do
        local pack, space, rest = f:match("^datapacks/([^/]+)/data/([%w_%.%-]+)/(.+)$")
        if pack then
            if not seen[pack] then seen[pack] = true; out.names[#out.names + 1] = pack end
            if not off[pack] then
                local fn = rest:match("^functions/(.+)%.mcfunction$")
                local kind, tag = rest:match("^tags/([%a_]+)/(.+)%.json$")
                local recipe = rest:match("^recipes/(.+)%.json$")
                local table_ = rest:match("^loot_tables/(.+)%.json$")
                local adv, shape = rest:match("^advancements/(.+)%.json$"), rest:match("^structures/(.+)%.nbt$")
                local predicate = rest:match("^predicates/(.+)%.json$")          -- (1.15)
                if predicate then out.predicates[space .. ":" .. predicate] = f
                elseif adv then out.advancements[space .. ":" .. adv] = f
                elseif shape then out.structures[space .. ":" .. shape] = f
                elseif fn then out.functions[space .. ":" .. fn] = f
                elseif kind and out.tags[kind] then
                    local t, id = parse(f), space .. ":" .. tag
                    if t then
                        local list = out.tags[kind][id]
                        if not list or t.replace then list = {}; out.tags[kind][id] = list end
                        for _, v in ipairs(t.values or {}) do list[#list + 1] = v end
                    end
                elseif recipe then out.recipes[#out.recipes + 1] = f
                elseif table_ then out.loot[space .. ":" .. table_] = f end
            end
        end
    end
    return out
end
local function data()
    local now = engine.get_active_world and engine.get_active_world()
    if not packs or now ~= world then world, packs = now, index() end
    return packs
end
mcl.datapack_function = function(name) return data().functions[name] end
-- (1.15) a data pack's predicate: one condition, or a list that must all hold
mcl.datapack_predicate = function(id)
    id = tostring(id)
    local f = data().predicates[id:find(":") and id or "minecraft:" .. id]
    return f and parse(f) or nil
end

-- ---- tags: the packs' and a few of Minecraft's own ----
local BUILTIN = { logs = { "^log$", "_log$", "_wood$", "^stripped_" }, planks = { "planks$" }, wool = { "^wool" },
    saplings = { "sapling$" }, leaves = { "leaves$" }, sand = { "^sand$", "^red_sand$" }, stone_bricks = { "stonebrick$" },
    doors = { "^door", "_door$" }, buttons = { "button" }, slabs = { "^slab_" }, stairs = { "^stairs_" },
    carpets = { "carpet" }, anvil = { "anvil$" }, fences = { "^fence$", "_fence$" },
    -- (1.15)
    beehives = { "^bee_nest", "^beehive" }, bee_growables = { "^wheat_%d", "^carrots_%d", "^potatoes_%d", "^beetroots_%d", "stem", "sweet_berry_bush" },
    crops = { "^wheat_%d", "^carrots_%d", "^potatoes_%d", "^beetroots_%d", "stem" },
    flowers = { "^dandelion$", "^poppy$", "^blue_orchid$", "^allium$", "^azure_bluet$", "_tulip$", "^oxeye_daisy$", "^cornflower$",
                "^lily_of_the_valley$", "^wither_rose$", "^sunflower", "^lilac", "^rose_bush", "^peony" },
    tall_flowers = { "^sunflower", "^lilac", "^rose_bush", "^peony" }, shulker_boxes = { "shulker_box$" },
    portals = { "portal$", "^end_gateway" }, lectern_books = { "^written_book$", "^writable_book$" },
    -- (1.16)
    beacon_base_blocks = { "^diamond_block$", "^emerald_block$", "^gold_block$", "^iron_block$", "^netherite_block$" },
    beacon_payment_items = { "^diamond$", "^emerald$", "^gold_ingot$", "^iron_ingot$", "^netherite_ingot$" },
    campfires = { "campfire" }, climbable = { "^ladder", "^scaffolding", "vine" }, fire = { "^fire$", "^soul_fire$" },
    fence_gates = { "fence_gate" }, crimson_stems = { "^crimson_stem", "^crimson_hyphae", "^stripped_crimson_[sh]" },
    warped_stems = { "^warped_stem", "^warped_hyphae", "^stripped_warped_[sh]" }, creeper_drop_music_discs = { "^music_disc_[^p]" },
    furnace_materials = { "^cobble$", "^blackstone$" }, stone_tool_materials = { "^cobble$", "^blackstone$" },
    gold_ores = { "^gold_ore$", "^nether_gold_ore$" }, nylium = { "_nylium$" }, wart_blocks = { "wart_block$" },
    guarded_by_piglins = { "^chest", "^trapped_chest", "^ender_chest", "^barrel", "shulker_box$", "^gold_block$", "gold_ore$", "^gilded_blackstone$" },
    hoglin_repellents = { "^nether_portal", "^portal", "^respawn_anchor", "^warped_fungus$" },
    piglin_repellents = { "^soul_campfire", "^soul_fire", "^soul_lantern", "^soul_torch" },
    piglin_loved = { "^gold", "^golden_", "gold_ore$", "^gilded_blackstone$", "^light_weighted_pressure_plate", "^bell", "^glistering_melon", "^enchanted_golden_apple$", "^clock$" },
    pressure_plates = { "pressure_plate" }, stone_pressure_plates = { "^stone_pressure_plate", "^polished_blackstone_pressure_plate" },
    soul_fire_base_blocks = { "^soul_sand$", "^soul_soil$" }, soul_speed_blocks = { "^soul_sand$", "^soul_soil$" },
    wither_summon_base_blocks = { "^soul_sand$", "^soul_soil$" }, strider_warm_blocks = { "^lava" },
    infiniburn_overworld = { "^netherrack$", "^magma_block$" }, infiniburn_nether = { "^netherrack$", "^magma_block$" },
    infiniburn_end = { "^netherrack$", "^magma_block$", "^bedrock$" }, unstable_bottom_center = { "fence_gate" },
    wall_post_override = { "torch", "sign", "banner", "pressure_plate", "^tripwire" }, prevent_mob_spawning_inside = { "rail" },
    logs_that_burn = { "^log$", "^oak_log", "^spruce_", "^birch_log", "^jungle_log", "^acacia_log", "^dark_oak_log" },
    non_flammable_wood = { "^crimson_", "^warped_", "^stripped_crimson_", "^stripped_warped_" },
    impact_projectiles = { "arrow$", "egg$", "fireball$", "snowball$", "trident$", "skull$" } }
local function tagged(kind, id, name, depth)
    id = id:find(":") and id or "minecraft:" .. id
    local list = data().tags[kind][id]
    if not list then
        for _, pat in ipairs(BUILTIN[id:match("^minecraft:(.+)$") or ""] or {}) do
            if name:find(pat) then return true end
        end
        return false
    end
    for _, v in ipairs(list) do
        if v:sub(1, 1) == "#" then
            if (depth or 0) < 8 and tagged(kind, v:sub(2), name, (depth or 0) + 1) then return true end
        elseif known(v) == name then return true end
    end
    return false
end
mcl.tagged = tagged
-- (1.15) tags of creatures and things: "arrows", "beehive_inhabitors" and the packs' own
local ENTITY_TAGS = { arrows = { "arrow", "spectral_arrow" }, beehive_inhabitors = { "bee" },
    skeletons = { "skeleton", "stray", "wither_skeleton" },
    raiders = { "evoker", "pillager", "ravager", "vindicator", "illusioner", "witch" } }
function mcl.entity_tagged(id, name, depth)
    id = tostring(id):gsub("^#", "")
    id = id:find(":") and id or "minecraft:" .. id
    local list = data().tags.entity_types[id] or ENTITY_TAGS[id:match("^minecraft:(.+)$") or ""] or {}
    for _, v in ipairs(list) do
        if v:sub(1, 1) == "#" then
            if (depth or 0) < 8 and mcl.entity_tagged(v, name, (depth or 0) + 1) then return true end
        elseif (v:gsub("^minecraft:", ""):gsub("^mcl:", "")) == name then return true end
    end
    return false
end
local function members(id)                        -- the names in a tag (for recipes)
    local out, have = {}, {}
    local function add(n) if not have[n] and exists(n) then have[n] = true; out[#out + 1] = n end end
    local function walk(t, depth)
        for _, v in ipairs(data().tags.items[t:find(":") and t or "minecraft:" .. t] or {}) do
            if v:sub(1, 1) == "#" then if depth < 8 then walk(v:sub(2), depth + 1) end else add(known(v)) end
        end
    end
    walk(id, 0)
    if #out == 0 then
        for n in pairs(mcl.pictures or {}) do if tagged("items", id, n) then add(n) end end
        table.sort(out)
    end
    return out
end

-- ---- recipes ----
local function add_recipe(r)
    local kind = tostring(r.type):gsub("^minecraft:", "")        -- (packs write it either way)
    local result = r.result
    local out = known(type(result) == "table" and result.item or result)
    local count = type(result) == "table" and tonumber(result.count) or 1
    if not exists(out) then return false, "no item " .. tostring(out) end
    -- an ingredient is { item = }, { tag = } or a list of them: the choices that exist here
    local function choices(i)
        if i and i[1] then i = i[1] end
        if not i then return nil end
        if i.tag then local m = members(i.tag); return #m > 0 and m or nil end
        local n = known(i.item)
        return exists(n) and { n } or nil
    end
    if kind == "smelting" then
        local from = choices(r.ingredient)
        if not from then return false, "unknown ingredient" end
        for _, n in ipairs(from) do
            furnaces.register_recipe({ input = n, output = out, time = (tonumber(r.cookingtime) or 200) / 20 })
        end
        return true
    end
    if kind == "smithing" then                                  -- (1.16: at the smithing table)
        local base, addition = choices(r.base), choices(r.addition)
        if not base or not addition then return false, "unknown ingredient" end
        mcl.pack_smithing = mcl.pack_smithing or {}
        for _, b in ipairs(base) do
            for _, a in ipairs(addition) do mcl.pack_smithing[b .. "+" .. a] = out end
        end
        return true
    end
    if kind == "crafting_shaped" then
        local key, tagkey, list = {}, nil, { false }
        for c, i in pairs(r.key or {}) do
            local m = choices(i)
            if not m then return false, "unknown ingredient" end
            key[c] = m[1]
            if #m > 1 and not tagkey then tagkey, list = c, m end      -- (one tag may be any of its members)
        end
        for _, m in ipairs(list) do
            if m then key[tagkey] = m end
            mcl.shaped(out, count, r.pattern, key)
        end
        return true
    end
    if kind == "crafting_shapeless" then
        local need = {}
        for _, i in ipairs(r.ingredients or {}) do
            local m = choices(i)
            if not m then return false, "unknown ingredient" end
            need[#need + 1] = m[1]
        end
        mcl.shapeless(out, count, need)
        return true
    end
    return false, "recipe type " .. tostring(r.type)
end

-- ---- loot tables: "mcl:chests/dungeon" and the other chests can be replaced ----
local function range(v)
    if type(v) == "table" then return { floor(v.min or 1), floor(v.max or v.min or 1) } end
    return v and floor(v) or nil
end
local function add_loot(id, t)
    mcl.loot_raw = mcl.loot_raw or {}
    mcl.loot_raw[id] = t                                   -- (1.14: mcl_loot114 reads the whole format)
    mcl.loot_known = known
    local pools = {}
    for _, p in ipairs(t.pools or {}) do
        local entries = {}
        for _, en in ipairs(p.entries or {}) do
            if en.type == "empty" or en.type == "minecraft:empty" then
                entries[#entries + 1] = { empty = true, weight = en.weight or 1 }
            else
                local n = known(en.name)
                local count
                for _, f in ipairs(en.functions or {}) do
                    if tostring(f["function"]):find("set_count$") then count = range(f.count) end
                end
                if type(count) == "number" then count = { count, count } end
                if exists(n) then entries[#entries + 1] = { item = n, weight = en.weight or 1, count = count } end
            end
        end
        if #entries > 0 then pools[#pools + 1] = { rolls = range(p.rolls) or 1, entries = entries } end
    end
    if #pools == 0 then return end
    local own = "mcl_datapacks:" .. id:gsub("^[^:]+:", "")        -- (a table of its own: the game's is left as it is)
    if not loot.exists(own) then loot.register(own, { pools = pools }) end
    mcl.loot_replaced = mcl.loot_replaced or {}
    mcl.loot_replaced[id] = own
end

-- ---- the world's game reads them once it is running; guests are sent the recipes ----
local applied_world, applied_shared
local function apply_recipes(list)
    for _, r in ipairs(list) do
        local ok, done, why = pcall(add_recipe, r)
        if not ok or not done then print("[Data pack] recipe skipped: " .. tostring(ok and why or done)) end
    end
    if mcl.recipes_changed then mcl.recipes_changed() end
end
-- these are kept with the world: shared values alone are forgotten when it closes
function mcl.keep_shared(key, value)
    engine.set_shared(key, value)
    mcl.save("shared:" .. key, value)
end
local function restore()
    local function back(key)
        local v = mcl.load("shared:" .. key)
        engine.set_shared(key, v or "")
        return v or ""
    end
    back("bossbars"); back("datapacks.disabled")
    for id in back("mapbanners"):gmatch("[^;]+") do back("mapbanners:" .. id) end
    packs = nil
end
local function apply()
    restore()
    mcl.loot_raw, mcl.loot_replaced = {}, {}
    local d = data()
    mcl.datapack_apply_advancements(d, parse)
    local list = {}
    for _, f in ipairs(d.recipes) do local r = parse(f); if r then list[#list + 1] = r end end
    for id, f in pairs(d.loot) do local t = parse(f); if t then add_loot(id, t) end end
    if mcl.loot_applied then mcl.loot_applied() end
    if #list > 0 then
        apply_recipes(list)
        engine.set_shared("datapacks.recipes", json.encode(list))
    else engine.set_shared("datapacks.recipes", "") end
    local load = d.tags.functions["minecraft:load"]
    for _, name in ipairs(load or {}) do mcl.run_function(name, { 0, 0, 0 }) end
end

local due = 0
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not mcl.playing() then return end
    mcl.datapack_advancement_tick(dt or 0)
    if not mcl.authority() then                       -- a guest: the host's recipes
        local text = engine.get_shared("datapacks.recipes") or ""
        if text ~= "" and applied_shared ~= text then
            applied_shared = text
            apply_recipes(json.decode(text) or {})
        end
        return
    end
    local now = engine.get_active_world and engine.get_active_world() or ""
    if applied_world ~= now then applied_world = now; apply() end
    local tick = data().tags.functions["minecraft:tick"]
    if not tick then due = 0 return end
    due = math.min(due + (dt or 0) * 20, 3)
    while due >= 1 do
        due = due - 1
        for _, name in ipairs(tick) do mcl.run_function(name, { 0, 0, 0 }) end
    end
end

function COMMANDS.datapack(a)
    local d = data()
    local what, name = a[1], a[2]
    local off = disabled()
    if what == "list" or not what then
        local out = {}
        for _, n in ipairs(d.names) do out[#out + 1] = n .. (off[n] and " (disabled)" or "") end
        return true, #out > 0 and ("Data packs: " .. table.concat(out, ", ")) or "There are no data packs"
    end
    if (what ~= "enable" and what ~= "disable") or not name then return false, "datapack list|enable|disable <pack>" end
    local found = false
    for _, n in ipairs(d.names) do found = found or n == name end
    if not found then return false, "Unknown data pack '" .. name .. "'" end
    off[name] = what == "disable" or nil
    local list = {}
    for n in pairs(off) do list[#list + 1] = n end
    mcl.keep_shared("datapacks.disabled", table.concat(list, ","))
    packs = nil
    return true, (what == "disable" and "Disabling" or "Enabling") .. " data pack " .. name .. " (/reload to apply its recipes and loot)"
end

-- ---- ^ coordinates: to the left, up and forward of where you face ----
local function facing_of(at)
    if at.yaw then return math.rad(at.yaw), math.rad(at.pitch or 0) end   -- (/execute facing, rotated)
    local yaw, pitch
    if at.self and at.self.e and at.self.e.get_yaw then yaw, pitch = at.self.e:get_yaw(), 0 end
    if at.who then
        if at.who == engine.get_player_name() and engine.get_player_look then yaw, pitch = engine.get_player_look()
        else
            for _, p in ipairs(entities.get_players()) do if p.name == at.who then yaw, pitch = p.yaw, p.pitch end end
        end
    end
    return math.rad(yaw or 0), math.rad(pitch or 0)
end
local function localise(words, at)
    local i = 1
    while i <= #words do
        if words[i]:sub(1, 1) == "^" and words[i + 1] and words[i + 2] then
            local l, u, f = tonumber(words[i]:sub(2)) or 0, tonumber(words[i + 1]:sub(2)) or 0, tonumber(words[i + 2]:sub(2)) or 0
            local y, p = facing_of(at)
            local x = at[1] + f * math.cos(y) * math.cos(p) + l * math.sin(y) - u * math.cos(y) * math.sin(p)
            local yy = at[2] + f * math.sin(p) + u * math.cos(p)
            local z = at[3] + f * math.sin(y) * math.cos(p) - l * math.cos(y) - u * math.sin(y) * math.sin(p)
            words[i], words[i + 1], words[i + 2] = string.format("%.3f", x), string.format("%.3f", yy), string.format("%.3f", z)
            i = i + 3
        else i = i + 1 end
    end
    return words
end
local run = mcl.run_command
function mcl.run_command(text, at)
    if tostring(text):find("^", 1, true) and not tostring(text):find("^%s*/?execute%s") then
        local words = {}
        for w in tostring(text):gmatch("%S+") do words[#words + 1] = w end
        text = table.concat(localise(words, at), " ")
    end
    return run(text, at)
end

local function number(word, here)
    if not word then return nil end
    if word:sub(1, 1) == "~" then return here + (tonumber(word:sub(2)) or 0) end
    return tonumber(word)
end

-- teleport <who> <x y z> facing <x y z | entity <selector>>
function mcl.game_cmd.look_to(yaw, pitch) engine.set_player_look(yaw, pitch) end
local function teleport(a, at)
    local f
    for i, w in ipairs(a) do if w == "facing" then f = i end end
    if not f then return COMMANDS.tp(a, at) end
    local head = { table.unpack(a, 1, f - 1) }
    local tx, ty, tz
    if a[f + 1] == "entity" then
        local t = select_any(a[f + 2] or "", at)[1]
        if t then tx, ty, tz = t.x, t.y + 1.4, t.z end
    else tx, ty, tz = number(a[f + 1], at[1]), number(a[f + 2], at[2]), number(a[f + 3], at[3]) end
    if not tx then return false, "teleport <who> <x y z> facing <x y z | entity <who>>" end
    local who = select_any(head[1] or "", at)
    local ok, said = COMMANDS.tp(head, at)
    if not ok then return ok, said end
    local x, y, z = number(head[2], at[1]), number(head[3], at[2]), number(head[4], at[3])
    for _, p in ipairs(who) do
        local px, py, pz = x or p.x, y or p.y, z or p.z
        local dx, dy, dz = tx - px, ty - (py + 1.62), tz - pz
        local yaw, pitch = math.deg(math.atan(dz, dx)), math.deg(math.atan(dy, math.sqrt(dx * dx + dz * dz)))
        if p.e then if p.e.set_yaw then p.e:set_yaw(yaw) end
        else mcl.tell(p.name, "look_to", yaw, pitch) end
    end
    return ok, said
end
COMMANDS.teleport = teleport

-- ---- /data get|merge|remove entity|block, and what a creature or block is made of ----
local containers = require("containers")
local snbt = require("snbt")
local TYPES = { Health = "f", Pos = "d", Motion = "d", Rotation = "f", Count = "b", Slot = "b", Saddle = "b", Sheared = "b",
    CustomNameVisible = "b", Color = "b", Tame = "b", ChestedHorse = "b", SelectedItemSlot = "" }
-- the game's own names for a creature's memory -> Minecraft's
local DATA = { saddle = "Saddle", shorn = "Sheared", chest = "ChestedHorse", tame = "Tame", temper = "Temper",
    size = "Size", owner = "Owner", colour = "Color" }
local OF = {}
for k, v in pairs(DATA) do OF[v] = k end
local COLOUR_NUMBER = {}
for i, n in ipairs({ "white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray", "light_gray",
    "cyan", "purple", "blue", "brown", "green", "red", "black" }) do COLOUR_NUMBER[n] = i - 1 end

local function item_tag(name, count, slot)
    return { Slot = slot, id = "minecraft:" .. name, Count = count or 1 }
end
function mcl.entity_nbt(p)
    local e = p.e
    local t = { Pos = snbt.list({ p.x, p.y, p.z }) }
    if not e then                                    -- a player
        t.Dimension = engine.get_player_dimension and engine.get_player_dimension(p.name) or "overworld"
        t.Rotation = snbt.list({ p.yaw or 0, p.pitch or 0 })
        if p.name == engine.get_player_name() then  -- (only this game's own player carries things it can see)
            local inv = snbt.list()
            for i, s in ipairs(mcl.carried_stacks and mcl.carried_stacks() or {}) do inv[#inv + 1] = item_tag(s.name, s.count, i - 1) end
            t.Inventory = inv
            if engine.get_health then t.Health = engine.get_health() end
        end
        return t
    end
    t.id = "minecraft:" .. p.name
    t.Health = e.get_health and e:get_health() or nil
    if e.get_yaw then t.Rotation = snbt.list({ e:get_yaw() or 0, 0 }) end
    if e.get_velocity then
        local x, y, z = e:get_velocity()
        if type(x) == "table" then x, y, z = x.x, x.y, x.z end
        if x then t.Motion = snbt.list({ x / 20, y / 20, z / 20 }) end
    end
    local d = e.data or {}
    if d.name then t.CustomName = json.encode({ text = d.name }); t.CustomNameVisible = 1 end
    for k, v in pairs(d) do
        if type(v) ~= "table" and type(v) ~= "function" and k ~= "name" and k ~= "baby" then
            local key = DATA[k] or k
            if key == "Color" then v = COLOUR_NUMBER[v] or v end
            if type(v) == "boolean" then v = v and 1 or 0 end
            t[key] = v
        end
    end
    t.Age = d.baby and -24000 or 0
    return t
end

-- ---- F3 + I: the command that would make what you look at (Shift: without its data) ----
local function state_text(x, y, z)
    local st = engine.get_block_state and engine.get_block_state(x, y, z)
    if not st then return "" end
    local out = {}
    if st.facing then out[#out + 1] = "facing=" .. st.facing end
    if st.axis then out[#out + 1] = "axis=" .. st.axis end
    if st.upside_down ~= nil then out[#out + 1] = "half=" .. (st.upside_down and "top" or "bottom") end
    if st.half then out[#out + 1] = "type=" .. st.half end
    if st.waterlogged then out[#out + 1] = "waterlogged=true" end
    return #out > 0 and ("[" .. table.concat(out, ",") .. "]") or ""
end
local block_data                                              -- (block_nbt, written below)
-- what the player looks at, within reach: an entity or a block
local function looked_at(who, yaw, pitch)
    local p
    for _, q in ipairs(entities.get_players()) do if q.name == who then p = q end end
    if not p then return end
    yaw, pitch = tonumber(yaw) or p.yaw or 0, tonumber(pitch) or p.pitch or 0   -- (their own game says where they look)
    if who == engine.get_player_name() then
        local x, y, z = engine.get_player_position()
        p = { x = x, y = y, z = z }
    end
    yaw, pitch = math.rad(yaw), math.rad(pitch)
    local o = { p.x, p.y + 1.62, p.z }
    local dir = { math.cos(yaw) * math.cos(pitch), math.sin(pitch), math.sin(yaw) * math.cos(pitch) }
    local block, reach = nil, 6
    for i = 1, 120 do
        local t = i * 0.05
        local x, y, z = floor(o[1] + dir[1] * t), floor(o[2] + dir[2] * t), floor(o[3] + dir[3] * t)
        local name = engine.get_block_name(x, y, z)
        if name and name ~= "air" and name ~= "water" and name ~= "lava" then block, reach = { x, y, z, name }, t break end
    end
    local hit, kind
    for _, e in ipairs(entities.get_all()) do
        local def = e:is_alive() and entities._defs[e.name]
        local box = def and def.hitbox
        if box and box[1] > 0.1 then
            local c = { e:get_pos() }
            local low, high = 0, reach
            for i = 1, 3 do                                   -- the ray against its box, one axis at a time
                local lo = c[i] - (i == 2 and 0 or box[1] / 2)
                local hi = c[i] + (i == 2 and box[2] or box[1] / 2)
                if math.abs(dir[i]) < 1e-6 then
                    if o[i] < lo or o[i] > hi then high = -1 end
                else
                    local a, b = (lo - o[i]) / dir[i], (hi - o[i]) / dir[i]
                    if a > b then a, b = b, a end
                    low, high = math.max(low, a), math.min(high, b)
                end
            end
            if low <= high and low < reach then hit, reach, kind = e, low, e.name:gsub("^mcl:", "") end
        end
    end
    return hit, kind, block
end
local function number_text(n) return (string.format("%.2f", n):gsub("0+$", ""):gsub("%.$", "")) end
function mcl.world_cmd.debug_copy(who, shift, yaw, pitch)
    if not mcl.player_creative(who) then
        if not (engine.is_player_operator and engine.is_player_operator(who)) then shift = true end   -- (no data for others)
    end
    local e, kind, block = looked_at(who, yaw, pitch)
    local text, what
    if e then
        local x, y, z = e:get_pos()
        text = "/summon minecraft:" .. kind .. " " .. number_text(x) .. " " .. number_text(y) .. " " .. number_text(z)
        if not shift then
            local t = mcl.entity_nbt({ name = kind, x = x, y = y, z = z, e = e })
            t.id, t.Pos = nil, nil
            text = text .. " " .. snbt.encode(t, TYPES)
        end
        what = "entity"
    elseif block then
        local x, y, z, name = table.unpack(block)
        text = "/setblock " .. x .. " " .. y .. " " .. z .. " minecraft:" .. name .. state_text(x, y, z)
        local t = not shift and block_data(x, y, z)
        if t then
            t.id, t.x, t.y, t.z = nil, nil, nil, nil
            if next(t) then text = text .. snbt.encode(t, TYPES) end
        end
        what = "block"
    end
    mcl.tell(who, "clipboard", text or "", what or "")
end
function mcl.game_cmd.clipboard(text, what)
    if text == "" then return end
    if engine.set_clipboard then engine.set_clipboard(text) end
    print("[Copied] " .. text)
    chat.send("Copied the " .. what .. "'s command to the clipboard", 1, 1, 0.6)
end
local previous_debug_key = on_debug_key
function on_debug_key(key, shift, ...)
    if key == "i" then
        local yaw, pitch = engine.get_player_look()
        mcl.ask_world("debug_copy", shift and true or false, yaw, pitch)
        return
    end
    if previous_debug_key then return previous_debug_key(key, shift, ...) end
end

-- what /setblock and /summon do with [state] and {data}
function mcl.apply_block_spec(x, y, z, state, data)
    if state and engine.set_block_state then
        local t = {}
        for k, v in state:gmatch("([%a_]+)%s*=%s*([%w_]+)") do
            if k == "facing" or k == "axis" then t[k] = v
            elseif k == "half" then t.upside_down = v == "top"
            elseif k == "type" then t.half = v
            elseif k == "waterlogged" then t.waterlogged = v == "true" end
        end
        engine.set_block_state(x, y, z, t)
    end
    if data then mcl.commands.data({ "merge", "block", tostring(x), tostring(y), tostring(z), data }, { x, y, z }) end
end
function mcl.apply_entity_spec(e, data)
    local t = snbt.decode(data)
    if type(t) == "table" then mcl.apply_entity_nbt(e, t) end
end

-- change a creature: what the game understands is applied, the rest is kept in its memory
local function set_entity(e, patch)
    local d = e.data
    for k, v in pairs(patch) do
        if k == "CustomName" then
            local name = tostring(v)
            local j = name:sub(1, 1) == "{" and json.decode(name)
            if type(j) == "table" then name = tostring(j.text or "") end
            d.name = name ~= "" and name:sub(1, 40) or nil
            e:set_nametag(d.name or "")
        elseif k == "Health" then if tonumber(v) then e:set_health(tonumber(v)) end
        elseif k == "Pos" and tonumber(v[1]) and tonumber(v[2]) and tonumber(v[3]) then e:set_pos(v[1], v[2], v[3])
        elseif k == "Motion" and tonumber(v[1]) and e.set_velocity then e:set_velocity(v[1] * 20, v[2] * 20, v[3] * 20)
        elseif k == "Rotation" and tonumber(v[1]) and e.set_yaw then e:set_yaw(v[1])
        elseif k == "Age" then d.baby = (tonumber(v) or 0) < 0 or nil
        elseif k == "id" or k == "CustomNameVisible" or k == "Pos" or k == "Motion" or k == "Rotation" then
            -- (what it is cannot be changed)
        else
            local key = OF[k] or (not snbt.is_list(v) and type(v) ~= "table" and k)
            if key == "colour" and type(v) == "number" then for n, i in pairs(COLOUR_NUMBER) do if i == v then v = n end end end
            if key then
                if (k == "Saddle" or k == "Sheared" or k == "ChestedHorse" or k == "Tame") then v = (v == 1 or v == true) or nil end
                d[key] = v
            end
        end
    end
    e.shown = nil                                    -- (its looks may have changed)
end

mcl.apply_entity_nbt = set_entity
mcl.known_name = known
local function slots(x, y, z)
    local c = containers.at(x, y, z)
    local n = c:size("main")
    return c, n
end
local function block_nbt(x, y, z)
    local name = engine.get_block_name(x, y, z)
    local data = engine.get_block_data and engine.get_block_data(x, y, z)
    local text = engine.get_block_text and engine.get_block_text(x, y, z)
    if type(text) == "string" and text == "" then text = nil end
    if not (containers.defs[name] or name:find("sign") or (type(data) == "table" and next(data)) or text) then return nil end
    local t = { id = "minecraft:" .. name, x = x, y = y, z = z }
    local c, n = slots(x, y, z)
    if n > 0 then
        local items = snbt.list()
        for i = 1, n do
            local s, count = c:stack("main", i)
            if s then items[#items + 1] = item_tag(s, count, i - 1) end
        end
        t.Items = items
    end
    for k, v in pairs(c:data().values or {}) do if type(v) ~= "table" then t[k] = v end end
    if name:find("sign") then
        local i = 0
        for line in (tostring(type(text) == "table" and table.concat(text, "\n") or text or "") .. "\n"):gmatch("([^\n]*)\n") do
            i = i + 1
            if i <= 4 then t["Text" .. i] = json.encode({ text = line }) end
        end
    end
    return t
end
block_data = block_nbt
local function set_block_nbt(x, y, z, t, old)
    local name = engine.get_block_name(x, y, z)
    local c, n = slots(x, y, z)
    if t.Items or old.Items then
        if n == 0 and containers.defs[name] then
            local want = containers.defs[name].lists.main
            if type(want) == "number" and want > 0 then c:resize("main", want); n = want end
        end
        for i = 1, n do c:set_stack("main", i) end
        for _, it in ipairs(t.Items or {}) do
            local item = known(it.id)
            local slot = (tonumber(it.Slot) or 0) + 1
            if exists(item) and slot >= 1 and slot <= n then c:set_stack("main", slot, item, tonumber(it.Count) or 1) end
        end
    end
    local text, has_text = {}, false
    for i = 1, 4 do
        local v = t["Text" .. i]
        if v ~= nil then
            local s = tostring(v)
            local j = s:sub(1, 1) == "{" and json.decode(s)
            text[i] = type(j) == "table" and tostring(j.text or "") or s
            has_text = true
        else text[i] = "" end
    end
    if name:find("sign") and engine.set_block_text and (has_text or old.Text1) then engine.set_block_text(x, y, z, table.concat(text, "\n")) end
    local fixed = { id = true, x = true, y = true, z = true, Items = true, Text1 = true, Text2 = true, Text3 = true, Text4 = true }
    for k, v in pairs(t) do if not fixed[k] and type(v) ~= "table" then c:set(k, v) end end
    for k in pairs(old) do if not fixed[k] and t[k] == nil then c:set(k, nil) end end
end

local function merged(into, patch)
    for k, v in pairs(patch) do
        if type(v) == "table" and not snbt.is_list(v) and type(into[k]) == "table" and not snbt.is_list(into[k]) then merged(into[k], v)
        else into[k] = v end
    end
    return into
end

function COMMANDS.data(a, at)
    local what, kind = a[1], a[2]
    local use = "data get|merge|remove entity <who> ... , data get|merge|remove block <x y z> ..."
    if (what ~= "get" and what ~= "merge" and what ~= "remove") or (kind ~= "entity" and kind ~= "block") then return false, use end
    local targets, after = {}, 4
    if kind == "block" then
        local x, y, z = number(a[3], at[1]), number(a[4], at[2]), number(a[5], at[3])
        if not (x and y and z) then return false, use end
        x, y, z = floor(x), floor(y), floor(z)
        local t = block_nbt(x, y, z)
        if not t then return false, "The target block is not a block entity" end
        targets[1] = { t = t, x = x, y = y, z = z, label = x .. ", " .. y .. ", " .. z }
        after = 6
    else
        for _, p in ipairs(select_any(a[3] or "", at)) do
            targets[#targets + 1] = { t = mcl.entity_nbt(p), p = p, label = p.e and (p.e.data.name or p.name) or p.name }
        end
        if #targets == 0 then return false, "No entity was found" end
        if what == "get" and #targets > 1 then return false, "Only one entity is allowed, but the selector matches more" end
    end
    local first = targets[1]
    if what == "get" then
        local path, scale = a[after], a[after + 1]
        if not path then return true, first.label .. " has the following data: " .. snbt.encode(first.t, TYPES) end
        local parts = snbt.path(path)
        if not parts then return false, "Bad path " .. path end
        local v, n = snbt.get(first.t, parts)
        if n == 0 then return false, "Found no elements matching " .. path end
        if n > 1 then return false, "Data get accepts only a single NBT value" end
        if scale then
            if type(v) ~= "number" or not tonumber(scale) then return false, "Only a number can be scaled" end
            return true, path .. " on " .. first.label .. " after scale factor of " .. scale .. " is " .. floor(v * tonumber(scale))
        end
        local key = parts[#parts].key or (parts[#parts - 1] and parts[#parts - 1].key)
        return true, first.label .. " has the following data: " .. snbt.encode(v, TYPES, key)
    end
    local rest = table.concat(a, " ", after)
    local patch, parts
    if what == "merge" then
        local why
        patch, why = snbt.decode(rest)
        if type(patch) ~= "table" or snbt.is_list(patch) then return false, "Bad NBT: " .. tostring(why or "a compound {..} is needed") end
    else
        parts = snbt.path(rest)
        if not parts then return false, "data remove ... <path>" end
    end
    local changed = 0
    for _, target in ipairs(targets) do
        local p = target.p
        if not p or p.e then                         -- (players' data can't be changed, as in Minecraft)
            if what == "merge" then
                if p then set_entity(p.e, patch)
                else set_block_nbt(target.x, target.y, target.z, merged(block_nbt(target.x, target.y, target.z), patch), target.t) end
                changed = changed + 1
            else
                local t = p and mcl.entity_nbt(p) or block_nbt(target.x, target.y, target.z)
                if snbt.remove(t, parts) > 0 then
                    if p then
                        local d, top = p.e.data, parts[1].key
                        if top == "CustomName" then d.name = nil; p.e:set_nametag("")
                        elseif top and t[top] == nil then d[OF[top] or top] = nil end
                        p.e.shown = nil
                    else set_block_nbt(target.x, target.y, target.z, t, target.t) end
                    changed = changed + 1
                end
            end
        end
    end
    if changed == 0 then
        if targets[1].p and not targets[1].p.e then return false, "Unable to modify player data" end
        return false, "Nothing changed. The specified properties already have these values"
    end
    if kind == "block" then return true, "Modified block data of " .. first.label end
    return true, changed == 1 and ("Modified entity data of " .. first.label) or ("Modified data of " .. changed .. " entities")
end

mcl.block_nbt, mcl.set_block_nbt = block_nbt, set_block_nbt

-- ---- /bossbar ----
local COLOURS = { white = { 1, 1, 1 }, pink = { 0.93, 0.35, 0.72 }, red = { 0.86, 0.2, 0.2 }, green = { 0.3, 0.85, 0.2 },
    blue = { 0.2, 0.6, 0.95 }, yellow = { 0.93, 0.85, 0.2 }, purple = { 0.6, 0.25, 0.9 } }
local function bars()
    local text = engine.get_shared("bossbars") or ""
    local t = text ~= "" and json.decode(text)
    return type(t) == "table" and t or {}
end
local function keep(list) mcl.keep_shared("bossbars", #list > 0 and json.encode(list) or "") end
function COMMANDS.bossbar(a)
    local what, id = a[1], a[2]
    local list = bars()
    if what == "list" then
        local out = {}
        for _, b in ipairs(list) do out[#out + 1] = b.id end
        return true, #out > 0 and ("Bossbars: " .. table.concat(out, ", ")) or "There are no custom bossbars"
    end
    local at
    for i, b in ipairs(list) do if b.id == id then at = i end end
    if what == "add" then
        if not id then return false, "bossbar add <id> <name>" end
        if at then return false, "A bossbar already exists with the ID '" .. id .. "'" end
        list[#list + 1] = { id = id, name = table.concat(a, " ", 3):gsub('^"(.*)"$', "%1"), value = 0, max = 100,
                            colour = "white", visible = true }
        keep(list)
        return true, "Created custom bossbar " .. id
    end
    if not at then return false, id and ("No bossbar exists with the ID '" .. id .. "'") or "bossbar add|remove|set|get|list" end
    local b = list[at]
    if what == "remove" then table.remove(list, at); keep(list); return true, "Removed custom bossbar " .. id end
    if what == "get" then
        local v = b[a[3] == "max" and "max" or a[3] == "visible" and "visible" or "value"]
        return true, id .. ": " .. tostring(v)
    end
    if what == "set" then
        local field, v = a[3], a[4]
        if field == "value" or field == "max" then
            if not tonumber(v) then return false, "a number is needed" end
            b[field] = math.max(field == "max" and 1 or 0, floor(tonumber(v)))
        elseif field == "name" then b.name = table.concat(a, " ", 4):gsub('^"(.*)"$', "%1")
        elseif field == "color" and COLOURS[v] then b.colour = v
        elseif field == "visible" then b.visible = v == "true"
        else return false, "bossbar set <id> value|max|name|color|visible <what>" end
        keep(list)
        return true, "Updated bossbar " .. id
    end
    return false, "bossbar add|remove|set|get|list"
end

local previous_hud = render_hud
function render_hud(W, H, ...)
    if previous_hud then previous_hud(W, H, ...) end
    if type(W) ~= "number" then W, H = ui.get_window_size() end
    local text = engine.get_shared("bossbars") or ""
    if text == "" then return end
    local k = math.max(1, math.floor(H / 360))
    local y = 34 * k
    for _, b in ipairs(bars()) do
        if b.visible then
            local w, c = 182 * k, COLOURS[b.colour] or COLOURS.white
            local x = math.floor((W - w) / 2)
            local size = 0.45 * k
            ui.draw_text(b.name, (W - ui.text_width(b.name, size)) / 2, y - 10 * k, size, 1, 1, 1)
            ui.draw_rect(x, y, w, 5 * k, c[1] * 0.25, c[2] * 0.25, c[3] * 0.25, 1)
            ui.draw_rect(x, y, w * math.min(1, b.value / b.max), 5 * k, c[1], c[2], c[3], 1)
            y = y + 20 * k
        end
    end
end

-- ---------------------------------------------------------------------------
-- Advancements from packs (Minecraft's JSON), turned into the engine's
-- ---------------------------------------------------------------------------
local function plain(s) return (tostring(s):gsub("^minecraft:", ""):gsub("^mcl:", "")) end
local function words(c)                              -- a title: text, or a text component
    if type(c) == "string" then return c end
    if type(c) ~= "table" then return "" end
    if c[1] then
        local out = {}
        for _, p in ipairs(c) do out[#out + 1] = words(p) end
        return table.concat(out)
    end
    local s = tostring(c.text or c.translate or "")
    for _, p in ipairs(c.extra or {}) do s = s .. words(p) end
    return s
end
local function item_of(i)
    if type(i) ~= "table" then return i and known(i) or nil end
    if i.tag then return "#" .. i.tag end
    local n = i.item or i.block or i.name
    return n and known(n) or nil
end
-- Minecraft's trigger and conditions -> ours
local function criterion(c)
    local t, q = plain(c.trigger or ""), c.conditions or {}
    if t == "tick" then return "dp_tick", {}
    elseif t == "inventory_changed" then
        local need = {}
        for _, i in ipairs(q.items or {}) do need[#need + 1] = item_of(i) end
        return "dp_have", { need = need }
    elseif t == "consume_item" then return "dp_eat", { item = item_of(q.item) }
    elseif t == "placed_block" then return "dp_place", { block = q.block and known(q.block) or item_of(q.item) }
    elseif t == "player_killed_entity" then return "dp_kill", { entity = q.entity and q.entity.type and plain(q.entity.type) }
    elseif t == "location" then
        local l = q.location or q
        local p = l.position or {}
        return "dp_at", { biome = l.biome and plain(l.biome), dimension = l.dimension and plain(l.dimension), x = p.x, y = p.y, z = p.z }
    elseif t == "changed_dimension" then return "dp_dim", { from = q.from and plain(q.from), to = q.to and plain(q.to) }
    elseif t == "slept_in_bed" then return "dp_sleep", {}
    elseif t == "used_totem" then return "dp_totem", {}
    elseif t == "bred_animals" then local k = q.child or q.parent; return "dp_bred", { entity = k and k.type and plain(k.type) }
    elseif t == "tame_animal" then return "dp_tame", {}
    -- (1.16)
    elseif t == "player_generates_container_loot" then
        return "dp_loot", { list = q.loot_table and plain(q.loot_table):gsub("^chests/", "") or nil }
    elseif t == "item_used_on_block" then
        local b = q.location and q.location.block
        return "dp_use_on", { item = item_of(q.item), block = type(b) == "table" and item_of(b.blocks and b.blocks[1] or b.block) or nil }
    elseif t == "player_interacted_with_entity" or t == "thrown_item_picked_up_by_entity" then
        local e = q.entity
        if type(e) == "table" and e[1] then e = e[1].predicate end
        return t == "player_interacted_with_entity" and "dp_interact" or "dp_thrown",
            { item = item_of(q.item), entity = type(e) == "table" and e.type and plain(e.type) or nil }
    end
    return "never", {}, t ~= "impossible" and t or nil
end

local DIMENSION = { overworld = "overworld", the_nether = "mcl:nether", nether = "mcl:nether", the_end = "mcl:end" }
local BIOME = { snowy_tundra = "snowy_plains", badlands = "mesa", dark_forest = "roofed_forest", mushroom_fields = "mushroom_island",
    stone_shore = "stone_beach", snowy_beach = "cold_beach", snowy_taiga = "cold_taiga", wooded_hills = "forest_hills",
    wooded_mountains = "mountains_plus", gravelly_mountains = "mountains_m", giant_tree_taiga = "mega_taiga" }
local function within(want, got)
    if want == nil then return true end
    if type(want) == "number" then return got == want end
    return (want.min == nil or got >= want.min) and (want.max == nil or got <= want.max)
end
local function same(want, got) return want == nil or want == got end
advancements.register_trigger("dp_tick", function() return true end)
advancements.register_trigger("dp_sleep", function() return true end)
advancements.register_trigger("dp_totem", function() return true end)
advancements.register_trigger("dp_tame", function() return true end)
advancements.register_trigger("dp_loot", function(c, d) return c.list == nil or tostring(d.list):find(c.list, 1, true) ~= nil end)
advancements.register_trigger("dp_use_on", function(c, d) return same(c.item, d.item) and same(c.block, d.block) end)
advancements.register_trigger("dp_interact", function(c, d) return same(c.item, d.item) and same(c.entity, d.entity) end)
advancements.register_trigger("dp_thrown", function(c, d) return same(c.item, d.item) and same(c.entity, d.entity) end)
advancements.register_trigger("dp_eat", function(c, d) return same(c.item, d.item) end)
advancements.register_trigger("dp_place", function(c, d) return same(c.block, d.block) end)
advancements.register_trigger("dp_kill", function(c, d) return same(c.entity, d.entity) end)
advancements.register_trigger("dp_bred", function(c, d) return same(c.entity, d.entity) end)
advancements.register_trigger("dp_dim", function(c, d)
    return same(c.from and (DIMENSION[c.from] or c.from), d.from) and same(c.to and (DIMENSION[c.to] or c.to), d.to)
end)
advancements.register_trigger("dp_at", function(c, d)
    return same(c.biome and (BIOME[c.biome] or c.biome), d.biome) and same(c.dimension and (DIMENSION[c.dimension] or c.dimension), d.dimension)
        and within(c.x, d.x) and within(c.y, d.y) and within(c.z, d.z)
end)
advancements.register_trigger("dp_have", function(c, d)
    for _, want in ipairs(c.need or {}) do
        local found = false
        if want:sub(1, 1) == "#" then
            for n in pairs(d.have) do if tagged("items", want:sub(2), n) then found = true break end end
        else found = d.have[want] == true end
        if not found then return false end
    end
    return #(c.need or {}) > 0
end)

local mine = {}                       -- ids of the pack advancements registered now
local wanted = {}                     -- triggers any of them uses
local function register(list)
    for _, id in ipairs(mine) do if advancements.unregister then advancements.unregister(id) end end
    mine, wanted = {}, {}
    for _, a in ipairs(list) do
        local def = a[2]
        def.rewards = def.reward and { callback = function(player, id) mcl.datapack_reward(player, id) end } or nil
        if pcall(advancements.register, a[1], def) then
            mine[#mine + 1] = a[1]
            for _, c in pairs(def.criteria or {}) do wanted[c.trigger] = true end
        end
    end
end

local rewards = {}
function mcl.datapack_apply_advancements(d, read)
    local list, names = {}, {}
    rewards = {}
    for id in pairs(d.advancements) do names[#names + 1] = id end
    table.sort(names)
    for _, id in ipairs(names) do
        local j = read(d.advancements[id])
        if j then
            local show = j.display or {}
            local def = { title = show.title and words(show.title) or id, description = words(show.description),
                icon = show.icon and item_of(show.icon) or "knowledge_book", frame = show.frame, hidden = show.hidden,
                announce = show.show_toast ~= false and show.announce_to_chat ~= false and show.title ~= nil,
                requirements = j.requirements, criteria = {} }
            if j.parent then
                local p = tostring(j.parent)
                local own = "mcl:" .. plain(p)
                def.parent = (p:find("^minecraft:") and advancements.get(own)) and own or p
            end
            for name, c in pairs(j.criteria or {}) do
                local trigger, conditions, unknown = criterion(c)
                if unknown then print("[Data pack] " .. id .. ": the trigger '" .. unknown .. "' is not supported") end
                def.criteria[name] = { trigger = trigger, conditions = conditions }
            end
            if j.rewards then rewards[id] = j.rewards; def.reward = true end
            list[#list + 1] = { id, def }
        end
    end
    engine.set_shared("datapacks.advancements", #list > 0 and json.encode(list) or "")      -- (before the callbacks go in)
    register(list)
end

function mcl.game_cmd.dp_give(item, count) if exists(item) then mcl.give(item, tonumber(count) or 1) end end
function mcl.datapack_reward(player, id)
    local r = rewards[id]
    if not r or not mcl.authority() then return end
    local at = { 0, 0, 0, who = player }
    for _, p in ipairs(entities.get_players()) do if p.name == player then at = { p.x, p.y, p.z, who = player } end end
    if tonumber(r.experience) then mcl.tell(player, "adv_xp", r.experience) end
    for _, name in ipairs(r.loot or {}) do
        local own = (mcl.loot_replaced or {})[name] or ("mcl_datapacks:" .. name:gsub("^[^:]+:", ""))
        for _, s in ipairs(loot.roll(own) or {}) do mcl.tell(player, "dp_give", s.item, s.count) end
    end
    if r.recipes then
        local names = {}
        for _, n in ipairs(r.recipes) do names[#names + 1] = known(n) end
        mcl.tell(player, "recipes", "give", names)
    end
    if r["function"] then mcl.run_function(r["function"], at) end
end

-- deeds: told where the world runs
local function deed(player, trigger, extra)
    if mcl.authority() and player and player ~= "" and wanted[trigger] then advancements.trigger(player, trigger, extra or {}) end
end
function mcl.world_cmd.dp_eat(who, item) deed(who, "dp_eat", { item = tostring(item) }) end
function mcl.world_cmd.dp_have(who, names)
    if type(names) ~= "string" then return end
    local have = {}
    for n in names:gmatch("[^,]+") do have[n] = true end
    deed(who, "dp_have", { have = have })
end
local stat = mcl.stat
function mcl.stat(player, key, n, ...)
    local used = tostring(key):match("^used:(.+)$")
    if used and (player == nil or mcl.mine(player)) then mcl.ask_world("dp_eat", used) end
    return stat(player, key, n, ...)
end
local placed = on_block_placed
function on_block_placed(x, y, z, name, player, ...)
    deed(player, "dp_place", { block = name })
    if placed then return placed(x, y, z, name, player, ...) end
end
local sleep = mcl.world_cmd.sleep
if sleep then function mcl.world_cmd.sleep(who, ...) deed(who, "dp_sleep") return sleep(who, ...) end end
local totem = mcl.world_cmd.totem_used
if totem then function mcl.world_cmd.totem_used(who, ...) deed(who, "dp_totem") return totem(who, ...) end end
if mcl.on_tamed then mcl.on_tamed[#mcl.on_tamed + 1] = function(p) deed(p, "dp_tame") end end
mcl.on_loot_opened = mcl.on_loot_opened or {}
mcl.on_loot_opened[#mcl.on_loot_opened + 1] = function(p, list) deed(p, "dp_loot", { list = tostring(list) }) end
function mcl.world_cmd.dp_use_on(who, item, block) deed(who, "dp_use_on", { item = tostring(item), block = tostring(block) }) end
local use_on = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if not repeat_click and (engine.get_shared("datapacks.advancements") or ""):find("item_used_on_block", 1, true) then
        mcl.ask_world("dp_use_on", held or "", block)
    end
    if use_on then return use_on(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end
registry.on_mods_loaded(function()                                     -- (what a piglin took up off the ground)
    local barter = mcl.on_barter
    function mcl.on_barter(who, piglin, item, ...)
        deed(who, "dp_thrown", { item = tostring(item or "gold_ingot"), entity = "piglin" })
        if barter then return barter(who, piglin, item, ...) end
    end
end)
if mcl.on_bred then mcl.on_bred[#mcl.on_bred + 1] = function(p, kind) deed(p, "dp_bred", { entity = plain(kind):match("^[^|]+") }) end end
local hooked
local function hook_kills()
    if hooked then return end
    hooked = true
    for name, def in pairs(entities._defs) do
        local kind = name:match("^mcl:(.+)$")
        if kind then
            local interact = def.on_right_click
            if interact then
                def.on_right_click = function(self, player, item, ...)
                    deed(player, "dp_interact", { item = tostring(item or ""), entity = kind })
                    return interact(self, player, item, ...)
                end
            end
            local death = def.on_death
            def.on_death = function(self, killer, ...)
                local keep
                if death then keep = death(self, killer, ...) end
                if not keep and type(killer) == "string" then deed(killer, "dp_kill", { entity = kind }) end
                return keep
            end
        end
    end
end

local slow, told, dims, guest_seen = 0, nil, {}, nil
function mcl.datapack_advancement_tick(dt)
    local shared = engine.get_shared("datapacks.advancements") or ""
    if not mcl.authority() then                      -- a guest: the same list, for its screen
        if shared ~= guest_seen then
            guest_seen = shared
            local list = shared ~= "" and json.decode(shared) or {}
            for _, a in ipairs(list) do a[2].reward = nil end
            register(list)
        end
    elseif #mine > 0 then hook_kills() end
    if shared == "" then return end
    slow = slow + dt
    if slow < 0.5 then return end
    slow = 0
    if shared:find("dp_have", 1, true) and mcl.carried_stacks and mcl.mine() then     -- (a server has nobody at it)          -- each game says what its player carries
        local names, seen = {}, {}
        local function add(n) if n and not seen[n] then seen[n] = true; names[#names + 1] = n end end
        for _, s in ipairs(mcl.carried_stacks()) do add(s.name) end
        for i = 1, 4 do local s = mcl.armor and mcl.armor.slot(i).get() if s then add(s.name) end end
        table.sort(names)
        local text = table.concat(names, ",")
        if text ~= "" and text ~= told then told = text; mcl.ask_world("dp_have", text) end
    end
    if not mcl.authority() then return end
    for _, p in ipairs(entities.get_players()) do
        local dim = engine.get_player_dimension and engine.get_player_dimension(p.name) or "overworld"
        if wanted.dp_dim and dims[p.name] and dims[p.name] ~= dim then deed(p.name, "dp_dim", { from = dims[p.name], to = dim }) end
        dims[p.name] = dim
        deed(p.name, "dp_tick")
        if wanted.dp_at then
            local x, y, z = floor(p.x), floor(p.y), floor(p.z)
            deed(p.name, "dp_at", { x = x, y = y, z = z, dimension = dim, biome = dim == "overworld" and biome_at and biome_at(x, z) or nil })
        end
    end
end

-- ---------------------------------------------------------------------------
-- Structures from packs: Minecraft's .nbt files (gzipped NBT)
-- ---------------------------------------------------------------------------
local function read_nbt(bytes)
    local at = 1
    local function u(fmt)
        local v, nxt = string.unpack(fmt, bytes, at)
        at = nxt
        return v
    end
    local function str() return u(">s2") end
    local value
    local function payload(tag, depth)
        if depth > 32 then error("nested too deep") end
        if tag == 1 then return u(">i1") elseif tag == 2 then return u(">i2") elseif tag == 3 then return u(">i4")
        elseif tag == 4 then return u(">i8") elseif tag == 5 then return u(">f") elseif tag == 6 then return u(">d")
        elseif tag == 7 then local n = u(">i4"); at = at + n; return {}
        elseif tag == 8 then return str()
        elseif tag == 9 then
            local of, n, out = u(">i1"), u(">i4"), {}
            if n > 200000 then error("list too long") end
            for i = 1, n do out[i] = payload(of, depth + 1) end
            return out
        elseif tag == 10 then
            local out = {}
            while true do
                local t = u(">i1")
                if t == 0 then return out end
                local key = str()
                out[key] = payload(t, depth + 1)
            end
        elseif tag == 11 or tag == 12 then
            local n, out = u(">i4"), {}
            if n > 200000 then error("array too long") end
            for i = 1, n do out[i] = u(tag == 11 and ">i4" or ">i8") end
            return out
        end
        error("unknown tag " .. tostring(tag))
    end
    local tag = u(">i1")
    if tag ~= 10 then error("not a structure file") end
    str()
    return payload(10, 0)
end

local function block_of(entry)
    local name, props = plain(entry.Name or "air"), entry.Properties or {}
    if name == "air" or name == "cave_air" then return "air" end
    if name == "structure_void" then return "keep" end
    local block = known(name)
    if name == "wall_torch" then block = "torch" end
    if name == "oak_door" then block = "door" end
    if props.half == "upper" then
        for _, try in ipairs({ block .. "_upper", block .. "_top" }) do
            if engine.get_block_id(try) ~= 0 then block = try break end
        end
    elseif props.half == "lower" and engine.get_block_id(block .. "_bottom") ~= 0 then block = block .. "_bottom" end
    if engine.get_block_id(block) == 0 then return "keep", nil, name end
    local st = {}
    if props.facing and props.facing ~= "up" and props.facing ~= "down" then st.facing = props.facing end
    if props.axis then st.axis = props.axis end
    if props.half == "top" or props.half == "bottom" then st.upside_down = props.half == "top" end
    if props.type == "top" or props.type == "bottom" or props.type == "double" then st.half = props.type end
    if props.waterlogged == "true" then st.waterlogged = true end
    return block, next(st) and { st = st } or nil
end

local schematics = require("schematics")
-- the structure saved in a pack as <space>:<path> (a name without a space means "minecraft:"), as a schematic
function mcl.datapack_structure(name)
    local id = tostring(name):find(":") and name or "minecraft:" .. name
    local file = data().structures[id]
    if not file then return nil end
    local bytes = engine.read_world_data(file)
    if not bytes then return nil, "cannot read " .. id end
    if bytes:byte(1) == 0x1f then
        local open, why = engine.decompress(bytes)
        if not open then return nil, id .. ": " .. tostring(why) end
        bytes = open
    end
    local ok, t = pcall(read_nbt, bytes)
    if not ok or type(t.size) ~= "table" or type(t.blocks) ~= "table" then
        return nil, id .. " is not a structure file" .. (ok and "" or " (" .. tostring(t) .. ")")
    end
    local w, h, d = t.size[1], t.size[2], t.size[3]
    if w < 1 or h < 1 or d < 1 or w * h * d > 200000 then return nil, id .. " is too big" end
    local palette = t.palette or (t.palettes and t.palettes[1]) or {}
    local cells, extras, unknown = {}, {}, {}
    for _, b in ipairs(t.blocks) do
        local x, y, z = b.pos[1], b.pos[2], b.pos[3]
        local block, extra, missing = block_of(palette[b.state + 1] or {})
        if missing then unknown[missing] = true end
        if x >= 0 and y >= 0 and z >= 0 and x < w and y < h and z < d then
            cells[x + w * (z + d * y)] = block
            if b.nbt and (b.nbt.Items or b.nbt.LootTable) then
                extra = extra or {}
                extra.data = { dp_items = b.nbt.Items, dp_loot = b.nbt.LootTable }
            end
            extras[x .. "," .. y .. "," .. z] = extra
        end
    end
    local names, index, runs, last = {}, {}, {}, nil
    for i = 0, w * h * d - 1 do
        local n = cells[i] or "keep"
        if not index[n] then index[n] = #names; names[#names + 1] = n end
        if index[n] == last then runs[#runs] = runs[#runs] + 1
        else last = index[n]; runs[#runs + 1] = last; runs[#runs + 1] = 1 end
    end
    for n in pairs(unknown) do print("[Data pack] " .. id .. ": no block " .. n .. " here (left as it was)") end
    return { format = "blocksmith:schematic", version = 1, size = { w, h, d }, palette = names, runs = runs, extras = extras }
end

-- after it is placed: what its chests held
function mcl.datapack_fill(s, ox, oy, oz)
    local containers = require("containers")
    schematics.each(s, function(x, y, z, _, extra)
        local d = extra and extra.data
        if not d or not (d.dp_items or d.dp_loot) then return end
        local c = containers.at(ox + x, oy + y, oz + z)
        if c:size("main") == 0 then pcall(c.resize, c, "main", 27) end
        for _, it in ipairs(d.dp_items or {}) do
            local n = known(it.id)
            if exists(n) then pcall(c.set_stack, c, "main", (it.Slot or 0) + 1, n, it.Count or 1) end
        end
        if d.dp_loot then
            local own = (mcl.loot_replaced or {})[d.dp_loot] or d.dp_loot
            loot.fill(ox + x, oy + y, oz + z, own)
        end
    end)
end

-- typed in the chat
local OURS = { data = true, bossbar = true, datapack = true, teleport = true, loot = true }
for n in pairs(OURS) do
    if chat and chat.register_command then
        chat.register_command(n, "/" .. n .. " ...", "1.13's command (creative)")
    end
end
local previous_command = on_chat_command
function on_chat_command(text, player, is_operator, reply, ...)
    local line = tostring(text):gsub("^/", "")
    local name = line:match("^(%a+)")
    if OURS[name] or (name and COMMANDS[name] and line:find("^", 1, true)) then
        if is_operator or (engine.is_creative() and engine.is_authority()) then
            local who = (player and player ~= "" and player) or engine.get_player_name()
            local at
            for _, p in ipairs(entities.get_players()) do if p.name == who then at = { p.x, p.y, p.z, who = who } end end
            local _, said = mcl.run_command(line, at or { 0, 0, 0 })
            if reply then reply(said or "") elseif chat and chat.send then chat.send(said or "") end
        elseif engine.is_creative() then mcl.ask_world("run_typed", line:sub(1, 200))
        elseif reply then reply("Only operators can use /" .. name) end
        return true
    end
    if previous_command then return previous_command(text, player, is_operator, reply, ...) end
    return false
end

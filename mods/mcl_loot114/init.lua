-- 1.14's loot tables, in Minecraft's own JSON: data packs put them in data/<space>/loot_tables/. A table under blocks/
-- replaces what a block drops, one under entities/ what a mob drops, one under chests/ what a chest holds. /loot rolls
-- any of them (or a block's, a mob's or a fishing rod's own) to a player, the ground, a container or a slot.
local json = require("json")
local containers = require("containers")
local floor, random, min, max = math.floor, math.random, math.min, math.max

local function short(id) return (tostring(id or ""):gsub("^minecraft:", "")) end
local function known(id) return mcl.loot_known and mcl.loot_known(id) or (tostring(id):gsub("^[^:]+:", "")) end

-- ---- which table goes by which name ----
local tables = {}                                           -- "blocks/stone" or "space:path" -> the table
local THEIRS = { ["chests/simple_dungeon"] = "chests/dungeon", ["chests/nether_bridge"] = "chests/fortress",
    ["chests/spawn_bonus_chest"] = "chests/bonus" }
local function reindex()
    tables = {}
    for id, t in pairs(mcl.loot_raw or {}) do
        local space, path = id:match("^([^:]+):(.+)$")
        if space then
            tables[id] = t
            local block = path:match("^blocks/(.+)$")
            if block then tables["blocks/" .. known(block)] = t end
            local mob = path:match("^entities/(.+)$")
            if mob then tables["entities/" .. mob] = t end
            if space == "minecraft" then
                tables["mcl:" .. path] = t
                local ours = THEIRS[path]                    -- (chests this game names differently)
                if ours then tables["mcl:" .. ours] = t end
            end
        end
    end
end
-- the world's game reads the packs; guests are told the block tables, as they dig for themselves
function mcl.loot_applied()
    reindex()
    local blocks = {}
    for k, t in pairs(tables) do if k:find("^blocks/") then blocks[k] = t end end
    engine.set_shared("datapacks.blockloot", next(blocks) and json.encode(blocks) or "")
end
local seen = ""
local function block_table(name)
    if tables["blocks/" .. name] then return tables["blocks/" .. name] end
    if engine.is_authority and engine.is_authority() then return nil end
    local text = engine.get_shared("datapacks.blockloot") or ""
    if text ~= seen then
        seen = text
        for k, t in pairs(text ~= "" and json.decode(text) or {}) do tables[k] = t end
    end
    return tables["blocks/" .. name]
end

-- ---- numbers ----
local function number(v, ctx)
    if type(v) == "number" then return v end
    if type(v) ~= "table" then return 1 end
    if v.type and tostring(v.type):find("binomial") then
        local n = 0
        for _ = 1, floor(v.n or 0) do if random() < (v.p or 0) then n = n + 1 end end
        return n
    end
    local lo, hi = v.min or 0, v.max or v.min or 0
    if lo == floor(lo) and hi == floor(hi) then return random(floor(lo), floor(max(lo, hi))) end
    return lo + random() * (hi - lo)
end
local function within(value, range)
    if range == nil then return true end
    if type(range) ~= "table" then return value == range end
    return (not range.min or value >= range.min) and (not range.max or value <= range.max)
end

-- ---- conditions ----
local function level(ctx, name) return (ctx.enchants or {})[short(name)] or 0 end
local function in_tag(name, tag) return tags and tags.has and tags.has(name, tag) end
local function item_matches(p, ctx)
    if not p then return true end
    local tool = ctx.tool or ""
    if p.stored_enchantments then                            -- (1.15: an enchanted book's own)
        if tool ~= "enchanted_book" then return false end
        for _, e in ipairs(p.stored_enchantments) do
            if not within(level(ctx, e.enchantment), e.levels or { min = 1 }) then return false end
        end
    end
    if p.item and known(p.item) ~= tool then return false end
    if p.tag and not in_tag(tool, short(p.tag)) then return false end
    for _, e in ipairs(p.enchantments or {}) do
        if not within(level(ctx, e.enchantment), e.levels or { min = 1 }) then return false end
    end
    return true
end
-- what the host keeps of a guest's own things (mcl_core: "guest:<name>:<key>")
local function kept(name, key) return engine.get_storage("guest:" .. name .. ":" .. key) or "" end
local function flags_ok(p, ctx)
    local who = ctx.this_entity
    local f = p and p.flags
    if not f then return true end
    local burning = who and who.id and mcl.is_alight and mcl.is_alight(who.id) or false
    if f.is_on_fire ~= nil and f.is_on_fire ~= burning then return false end
    if f.is_baby ~= nil and f.is_baby ~= (who and who.data and who.data.baby and true or false) then return false end
    for _, key in ipairs({ "is_sneaking", "is_sprinting", "is_swimming" }) do
        if f[key] then return false end                     -- (mobs do none of these)
    end
    return true
end

local condition
local function all(list, ctx)
    for _, c in ipairs(list or {}) do if not condition(c, ctx) then return false end end
    return true
end
function condition(c, ctx)
    local kind = short(c.condition)
    if kind == "inverted" then return not condition(c.term or {}, ctx) end
    if kind == "alternative" then
        for _, t in ipairs(c.terms or {}) do if condition(t, ctx) then return true end end
        return false
    end
    if kind == "random_chance" then return random() < (c.chance or 0) end
    if kind == "random_chance_with_looting" then return random() < (c.chance or 0) + level(ctx, "looting") * (c.looting_multiplier or 0) end
    if kind == "killed_by_player" then return ((ctx.killer or "") ~= "") ~= (c.inverse == true) end
    if kind == "survives_explosion" then return not ctx.explosion or random() < 1 / ctx.explosion end
    if kind == "match_tool" then return item_matches(c.predicate, ctx) end
    if kind == "tool_enchantment" then
        for _, e in ipairs(c.enchantments or {}) do
            if not within(level(ctx, e.enchantment), e.levels or { min = 1 }) then return false end
        end
        return true
    end
    if kind == "table_bonus" then
        local chances = c.chances or {}
        return random() < (chances[min(#chances, level(ctx, c.enchantment) + 1)] or 0)
    end
    if kind == "block_state_property" then
        if known(c.block) ~= ctx.block then return false end
        local state = ctx.state or {}
        for k, v in pairs(c.properties or {}) do
            if type(v) == "table" then
                if not within(tonumber(state[k]) or 0, { min = tonumber(v.min), max = tonumber(v.max) }) then return false end
            elseif tostring(state[k]) ~= tostring(v) then return false end
        end
        return true
    end
    if kind == "entity_present" then return ctx.this_entity ~= nil end
    if kind == "entity_properties" then
        local who = c.entity == "killer" and nil or ctx.this_entity
        local p = c.predicate or {}
        if not who then return next(p) == nil end
        local kind_of = who.player and "player" or short(who.name):gsub("^mcl:", ""):gsub("_visual$", "")
        if p.type and tostring(p.type):sub(1, 1) == "#" then            -- (1.15: a tag of kinds)
            if not (mcl.entity_tagged and mcl.entity_tagged(p.type, kind_of)) then return false end
        elseif p.type and short(p.type) ~= kind_of then return false end
        if p.team then                                         -- (1.15)
            local board = mcl.scoreboard
            if not (board and board.member[who.name] == p.team) then return false end
        end
        if p.vehicle then                                      -- (1.16: what it rides)
            local mount
            for _, e in ipairs(entities.in_radius(ctx.pos.x, ctx.pos.y, ctx.pos.z, 4)) do
                if riding and riding.rider(e) == who.name then mount = e end
            end
            if not mount or (p.vehicle.type and short(p.vehicle.type) ~= mount.name:gsub("^mcl:", "")) then return false end
        end
        if p.targeted_entity then                              -- (1.16: what a creature is after)
            local e = who.id and entities.get(who.id)
            local foe = e and (e.foe or e.prey or e.data.foe or (type(e.angry) == "string" and e.angry))
            local kind = type(foe) == "string" and "player" or foe and foe.name and foe.name:gsub("^mcl:", "")
            if not kind or (p.targeted_entity.type and short(p.targeted_entity.type) ~= kind) then return false end
        end
        if p.player then                                       -- (1.15)
            if not who.player then return false end
            local q = p.player
            if q.gamemode and mcl.player_mode(who.name) ~= q.gamemode then return false end
            local own = who.name == engine.get_player_name()
            for _, s in ipairs(q.stats or {}) do
                local t, key = short(s.type), short(s.stat)
                if t ~= "custom" then key = (t == "mined" and "mined:" or t == "used" and "used:" or t == "killed" and "killed:"
                    or t == "picked_up" and "picked:" or t == "broken" and "broken:" or t .. ":") .. key end
                local have
                if own then have = mcl.get_stat and mcl.get_stat(key)
                else                                            -- (a guest's, as the host keeps them for them)
                    have = 0
                    for line in kept(who.name, "mcl:stats"):gmatch("[^\n]+") do
                        local k, n = line:match("^(.-)=([%d%.]+)$")
                        if k == key then have = tonumber(n) end
                    end
                end
                if not (have and within(have, s.value)) then return false end
            end
            for name, want in pairs(q.recipes or {}) do
                local has
                if own then has = mcl.recipe_unlocked and mcl.recipe_unlocked(known(name)) or false
                else has = ("," .. kept(who.name, "mcl:recipes"):gsub("%*", "") .. ","):find("," .. known(name) .. ",", 1, true) ~= nil end
                if has ~= want then return false end
            end
            for name, want in pairs(q.advancements or {}) do
                local id = "mcl:" .. tostring(name):gsub("^[%w_]+:", "")
                if type(want) == "boolean" then
                    if (advancements.has(who.name, id) and true or false) ~= want then return false end
                else
                    for crit, done in pairs(want) do
                        if advancements.has_criterion(who.name, id, crit) ~= done then return false end
                    end
                end
            end
        end
        return flags_ok(p, ctx)
    end
    if kind == "damage_source_properties" then
        local p = c.predicate or {}
        for _, key in ipairs({ "is_lightning", "is_explosion", "is_fire", "is_projectile" }) do
            if p[key] ~= nil and p[key] ~= (ctx.damage == key) then return false end
        end
        return true
    end
    if kind == "weather_check" then
        local rain = sky.get_weather and sky.get_weather() or "clear"
        if c.raining ~= nil and c.raining ~= (rain == "rain" or rain == "thunder") then return false end
        if c.thundering ~= nil and c.thundering ~= (rain == "thunder") then return false end
        return true
    end
    if kind == "location_check" then
        local p, pos = c.predicate or {}, ctx.pos
        if not pos then return false end
        local at = { x = pos.x + (c.offsetX or 0), y = pos.y + (c.offsetY or 0), z = pos.z + (c.offsetZ or 0) }
        if p.position then
            for _, k in ipairs({ "x", "y", "z" }) do if not within(at[k], p.position[k]) then return false end end
        end
        if p.biome and mcl.terrain and mcl.terrain.biome(floor(at.x), floor(at.z)) ~= short(p.biome) then return false end
        if p.dimension and mcl.dimension and short(p.dimension) ~= mcl.dimension() then return false end
        if p.smokey ~= nil then                                -- (1.16: closely above a campfire)
            local smoke = false
            for dy = 0, 5 do
                local n = engine.get_block_name(floor(at.x), floor(at.y) - dy, floor(at.z))
                if n == "campfire" or n == "soul_campfire" then smoke = true end
            end
            if smoke ~= p.smokey then return false end
        end
        local bx, by, bz = floor(at.x), floor(at.y), floor(at.z)
        if p.block then                                        -- (1.15)
            local name = engine.get_block_name(bx, by, bz)
            if p.block.block and name ~= known(p.block.block) then return false end
            if p.block.tag and not (mcl.tagged and mcl.tagged("blocks", p.block.tag, name)) then return false end
            local state = engine.get_block_state and engine.get_block_state(bx, by, bz) or {}
            for k, v in pairs(p.block.state or {}) do
                if type(v) == "table" then
                    if not within(tonumber(state[k]) or 0, { min = tonumber(v.min), max = tonumber(v.max) }) then return false end
                elseif tostring(state[k]) ~= tostring(v) then return false end
            end
        end
        if p.fluid then                                        -- (1.15)
            local name = engine.get_block_name(bx, by, bz):gsub("^flowing_", "")
            local want = short(p.fluid.fluid or p.fluid.tag or ""):gsub("^flowing_", "")
            if want ~= "" and name ~= want then return false end
        end
        if p.light then                                        -- (1.15)
            if not within(engine.get_light_level(bx, by, bz), p.light.light) then return false end
        end
        return true
    end
    if kind == "time_check" then                            -- (1.15: in ticks, 0 at sunrise)
        local ticks = floor((sky.get_time() - 0.25) % 1 * 24000)
        if mcl.day_count and not c.period then ticks = ticks + mcl.day_count() * 24000 end
        if c.period then ticks = ticks % c.period end
        return within(ticks, c.value)
    end
    if kind == "reference" then                             -- (1.15: a predicate by name)
        local other = mcl.datapack_predicate and mcl.datapack_predicate(c.name)
        if not other or (ctx.deep or 0) > 8 then return false end
        ctx.deep = (ctx.deep or 0) + 1
        local held = mcl.check_condition(other, ctx)
        ctx.deep = ctx.deep - 1
        return held
    end
    return false                                            -- (one it does not know holds nothing up)
end

-- one condition, or a list of them
function mcl.check_condition(c, ctx)
    if c[1] then return all(c, ctx) end
    return condition(c, ctx)
end

-- ---- functions ----
local function with_enchant(stack, name, lvl) stack.meta = enchantments.with(stack.meta or "", name, lvl) end
local function fitting(stack, names)
    if not names then
        local book = stack.item == "book" or stack.item == "enchanted_book"
        names = book and enchantments.list() or enchantments.list(stack.item)
    end
    local out = {}
    for _, n in ipairs(names) do
        local def = enchantments.get(short(n))
        if def then out[#out + 1] = { short(n), def.max_level or 1 } end
    end
    return out
end

local roll                                                  -- (the whole table; below)
local function apply(f, stack, ctx, depth)
    local kind = short(f["function"])
    if not all(f.conditions, ctx) then return end
    if kind == "copy_state" then                            -- (1.15: the block's state goes with the item)
        if known(f.block) == ctx.block then
            for _, k in ipairs(f.properties or {}) do
                local v = (ctx.state or {})[k]
                if v ~= nil then stack.meta = tools.with_data(stack.meta or "", "state_" .. k, tostring(v)) end
            end
        end
    elseif kind == "set_count" then stack.count = floor(number(f.count, ctx))
    elseif kind == "set_damage" then
        local def = tools.get and tools.get(stack.item)
        local most = def and def.durability
        if most then stack.meta = tools.with_data(stack.meta or "", "wear", floor(most * (1 - min(1, max(0, number(f.damage, ctx)))))) end
    elseif kind == "apply_bonus" then
        local l = level(ctx, f.enchantment)
        local formula, p = short(f.formula), f.parameters or {}
        if formula == "ore_drops" then
            if l > 0 then stack.count = stack.count * (1 + max(0, random(0, l + 1) - 1)) end
        elseif formula == "uniform_bonus_count" then stack.count = stack.count + random(0, l * (p.bonusMultiplier or 1))
        elseif formula == "binomial_with_bonus_count" then
            for _ = 1, l + (p.extra or 0) do if random() < (p.probability or 0) then stack.count = stack.count + 1 end end
        end
    elseif kind == "looting_enchant" then
        stack.count = stack.count + floor(number(f.count, ctx) * level(ctx, "looting") + 0.5)
        if f.limit and f.limit > 0 then stack.count = min(stack.count, f.limit) end
    elseif kind == "explosion_decay" then
        if ctx.explosion then
            local kept = 0
            for _ = 1, stack.count do if random() < 1 / ctx.explosion then kept = kept + 1 end end
            stack.count = kept
        end
    elseif kind == "limit_count" then
        local l = f.limit or {}
        if type(l) == "number" then stack.count = l
        else stack.count = max(l.min or stack.count, min(l.max or stack.count, stack.count)) end
    elseif kind == "copy_name" then
        local name = ctx.custom_name
        if name and name ~= "" then stack.meta = tools.with_data(stack.meta or "", "name", name) end
    elseif kind == "set_name" then
        local n = f.name
        if type(n) == "table" then n = n.text or n.translate end
        if n then stack.meta = tools.with_data(stack.meta or "", "name", tostring(n)) end
    elseif kind == "set_nbt" then
        for id, lvl in tostring(f.tag):gmatch('id%s*:%s*"?([%w_:]+)"?%s*,%s*lvl%s*:%s*(%d+)') do with_enchant(stack, short(id), tonumber(lvl)) end
    elseif kind == "enchant_randomly" then
        local list = fitting(stack, f.enchantments)
        if #list > 0 then
            local e = list[random(#list)]
            if stack.item == "book" then stack.item = "enchanted_book" end
            with_enchant(stack, e[1], random(1, e[2]))
        end
    elseif kind == "enchant_with_levels" then
        local list, levels = fitting(stack), floor(number(f.levels, ctx))
        if #list > 0 then
            local e = list[random(#list)]
            if stack.item == "book" then stack.item = "enchanted_book" end
            with_enchant(stack, e[1], max(1, min(e[2], floor(levels / 30 * e[2] + 0.5))))
        end
    elseif kind == "furnace_smelt" then
        local r = furnaces and furnaces.recipe_for and furnaces.recipe_for(stack.item)
        if r then stack.item = r.output end
    elseif kind == "set_contents" then
        local inside = {}
        for _, en in ipairs(f.entries or {}) do roll({ pools = { { rolls = 1, entries = { en } } } }, ctx, inside, depth + 1) end
        local parts = {}
        for i, s in ipairs(inside) do parts[i] = { s.item, s.count, s.meta or "" } end
        stack.meta = tools.with_data(stack.meta or "", "contents", json.encode(parts))
    elseif kind == "set_loot_table" then
        stack.meta = tools.with_data(stack.meta or "", "loot", short(f.name))
    elseif kind == "copy_state" or kind == "copy_nbt" then      -- (nothing here keeps what they copy)
    end
end

-- ---- entries ----
local choose
local function candidates(e, ctx, out, depth)                -- the simple entries an entry stands for, right now
    if not all(e.conditions, ctx) then return false end
    local kind = short(e.type)
    if kind == "alternatives" then
        for _, c in ipairs(e.children or {}) do if candidates(c, ctx, out, depth) then return true end end
        return false
    elseif kind == "sequence" then
        for _, c in ipairs(e.children or {}) do if not candidates(c, ctx, out, depth) then return false end end
        return true
    elseif kind == "group" then
        for _, c in ipairs(e.children or {}) do candidates(c, ctx, out, depth) end
        return true
    end
    if kind == "tag" and e.expand then
        for _, n in ipairs(tags and tags.list and tags.list(short(e.name)) or {}) do
            out[#out + 1] = { type = "item", name = n, weight = e.weight, quality = e.quality, functions = e.functions }
        end
        return true
    end
    out[#out + 1] = e
    return true
end
function choose(e, ctx, out, depth, functions)
    local kind, got = short(e.type), {}
    if kind == "item" then
        local item = known(e.name)
        if (engine.get_block_id(item) or 0) ~= 0 then got[1] = { item = item, count = 1 } end
    elseif kind == "tag" then
        for _, n in ipairs(tags and tags.list and tags.list(short(e.name)) or {}) do got[#got + 1] = { item = n, count = 1 } end
    elseif kind == "loot_table" then
        local t = tables[e.name] or tables["mcl:" .. tostring(e.name):gsub("^[^:]+:", "")]
        if t then roll(t, ctx, got, depth + 1)
        else
            for _, s in ipairs(loot.roll("mcl:" .. tostring(e.name):gsub("^[^:]+:", "")) or {}) do got[#got + 1] = { item = s.item, count = s.count } end
        end
    elseif kind == "dynamic" then
        local name = short(e.name)
        if name == "contents" then for _, s in ipairs(ctx.contents or {}) do got[#got + 1] = { item = s.item, count = s.count, meta = s.meta } end
        elseif name == "self" and ctx.block then got[1] = { item = ctx.block, count = 1 } end
    end
    for _, stack in ipairs(got) do
        for _, f in ipairs(e.functions or {}) do apply(f, stack, ctx, depth) end
        for _, f in ipairs(functions or {}) do apply(f, stack, ctx, depth) end
        if stack.count > 0 then out[#out + 1] = stack end
    end
end

function roll(t, ctx, out, depth)
    out, depth = out or {}, depth or 0
    if depth > 8 then return out end
    local mine = {}
    for _, p in ipairs(t.pools or {}) do
        if all(p.conditions, ctx) then
            local rolls = floor(number(p.rolls or 1, ctx) + number(p.bonus_rolls or 0, ctx) * (ctx.luck or 0))
            for _ = 1, rolls do
                local list, total = {}, 0
                for _, e in ipairs(p.entries or {}) do candidates(e, ctx, list, depth) end
                for _, e in ipairs(list) do
                    e._w = max(0, floor((e.weight or 1) + (e.quality or 0) * (ctx.luck or 0)))
                    total = total + e._w
                end
                if total > 0 then
                    local n = random(1, total)
                    for _, e in ipairs(list) do
                        n = n - e._w
                        if n <= 0 then
                            local made = {}
                            choose(e, ctx, made, depth, p.functions)
                            for _, s in ipairs(made) do mine[#mine + 1] = s end
                            break
                        end
                    end
                end
            end
        end
    end
    for _, s in ipairs(mine) do
        for _, f in ipairs(t.functions or {}) do apply(f, s, ctx, depth) end
        if s.count > 0 then out[#out + 1] = s end
    end
    return out
end
mcl.roll_loot_table = roll

local function stacks_as_drops(stacks)
    local out = {}
    for i, s in ipairs(stacks) do
        out[i] = { (s.meta and s.meta ~= "") and (s.item .. "|" .. s.meta) or s.item, s.count }
    end
    return out
end

-- ---- the game's own rolls, replaced where a pack has a table ----
local plain_roll = loot.roll
function loot.roll(target, ctx)
    local path = tostring(target):gsub("^mcl_datapacks:", "")
    local t = tables["mcl:" .. path] or tables[target] or (tostring(target):find("^mcl_datapacks:") and tables["minecraft:" .. path])
    if not t then
        for id, raw in pairs(tables) do if tostring(target):find("^mcl_datapacks:") and id:match(":(.+)$") == path then t = raw break end end
    end
    if not t then return plain_roll(target, ctx) end
    local out = {}
    for _, s in ipairs(roll(t, { luck = ctx and ctx.luck or 0 })) do out[#out + 1] = { item = s.item, count = s.count, meta = s.meta } end
    return out
end

local function held_context(tool)
    local ctx = { tool = tool or "", enchants = {} }
    if engine.is_in_game and hotbar.get_active_slot then
        local slot = hotbar.get_active_slot()
        if hotbar.get_slot(slot) == tool then ctx.enchants = enchantments.read(hotbar.get_slot_meta(slot) or "") or {} end
    end
    ctx.luck = ctx.enchants.fortune or ctx.enchants.looting or 0
    return ctx
end
local function block_context(x, y, z, block, tool)
    local ctx = held_context(tool)
    ctx.block, ctx.pos = block, { x = x, y = y, z = z }
    ctx.state = engine.get_block_state and engine.get_block_state(x, y, z) or {}
    local d = engine.get_block_data and engine.get_block_data(x, y, z)
    ctx.custom_name = type(d) == "table" and d.values and d.values.name or nil
    return ctx
end
local block_drops = loot._block_drops
function loot._block_drops(x, y, z, block, meta, tool)
    local t = block_table(block)
    if not t then return block_drops(x, y, z, block, meta, tool) end
    return stacks_as_drops(roll(t, block_context(x, y, z, block, tool)))
end
local entity_drops = loot._entity_drops
function loot._entity_drops(kind, id, killer)
    local name = tostring(kind):gsub("^.*:", "")
    local t = tables["entities/" .. name]
    if not t then return entity_drops(kind, id, killer) end
    local ctx = held_context(nil)
    ctx.killer, ctx.this_entity = killer, entities.get(id)
    if ctx.this_entity then local x, y, z = ctx.this_entity:get_pos() ctx.pos = { x = x, y = y, z = z } end
    return stacks_as_drops(roll(t, ctx))
end

-- ---- /loot <where> <source> ----
local USAGE = "loot give <players> | spawn <pos> | insert <pos> | replace block <pos> <slot> [n] | replace entity <targets> <slot> [n]"
    .. "  then  loot <table> | kill <targets> | mine <pos> [tool] | fish <table> <pos> [tool]"
local function coord(w, base)
    local rel = tostring(w):match("^~(.*)$")
    if rel then return base + (tonumber(rel) or 0) end
    return tonumber(w)
end
local function position(a, i, at)
    local x, y, z = coord(a[i], at[1]), coord(a[i + 1], at[2]), coord(a[i + 2], at[3])
    if x and y and z then return { floor(x), floor(y), floor(z) } end
end
local function targets(word, at)
    local out = mcl.select_any and mcl.select_any(word or "", at) or {}
    if #out == 0 and word then for _, p in ipairs(entities.get_players()) do if p.name == word then out = { p } end end end
    return out
end
local function from_drops(list)
    local out = {}
    for _, d in ipairs(list or {}) do
        local item, meta = tostring(d[1]):match("^([^|]+)|?(.*)$")
        out[#out + 1] = { item = item, count = d[2], meta = meta }
    end
    return out
end

local function source(a, i, at)
    local what = a[i]
    if what == "loot" and a[i + 1] then
        local id = a[i + 1]:find(":") and a[i + 1] or ("minecraft:" .. a[i + 1])
        local t = tables[id] or tables["mcl:" .. id:gsub("^[^:]+:", "")]
        if t then return roll(t, { pos = { x = at[1], y = at[2], z = at[3] } }) end
        local path = id:gsub("^[^:]+:", "")
        for _, name in ipairs({ "mcl:" .. path, "mcl:chests/" .. path, "mcl:" .. (THEIRS[path] or path) }) do
            local got = plain_roll(name)
            if got then return got end
        end
        return nil, "no such loot table: " .. a[i + 1]
    elseif what == "kill" then
        local out, any = {}, false
        for _, p in ipairs(targets(a[i + 1], at)) do
            local e = p.e
            if e then
                any = true
                local name = tostring(e.name):gsub("^.*:", "")
                local x, y, z = e:get_pos()
                local ctx = { killer = at.who, this_entity = e, pos = { x = x, y = y, z = z } }
                if tables["entities/" .. name] then
                    for _, s in ipairs(roll(tables["entities/" .. name], ctx)) do out[#out + 1] = s end
                else
                    local got = from_drops(entity_drops(e.name, e.id, at.who or ""))
                    if #got == 0 then
                        local def = entities._defs[e.name]
                        for _, d in ipairs(def and def.drops or {}) do
                            local n = random(d[2] or 1, d[3] or d[2] or 1)
                            if n > 0 then got[#got + 1] = { item = d[1], count = n } end
                        end
                    end
                    for _, s in ipairs(got) do out[#out + 1] = s end
                end
            end
        end
        if not any then return nil, "no mob matched" end
        return out
    elseif what == "mine" then
        local p = position(a, i + 1, at)
        if not p then return nil, "mine <x> <y> <z> [tool]" end
        local block = engine.get_block_name(p[1], p[2], p[3])
        if block == "air" then return {} end
        local tool = a[i + 4] and known(a[i + 4]) or ""
        local t = tables["blocks/" .. block]
        if t then
            local ctx = block_context(p[1], p[2], p[3], block, tool)
            ctx.enchants = {}
            return roll(t, ctx)
        end
        local got = block_drops(p[1], p[2], p[3], block, tonumber(engine.get_metadata(p[1], p[2], p[3])) or 0, tool)
        if got then return from_drops(got) end
        local def = registry.get_block and registry.get_block(block) or engine.get_block_def and engine.get_block_def(block)
        local item = def and def.drops
        if item == nil then item = block end
        return item ~= "" and { { item = item, count = 1 } } or {}
    elseif what == "fish" then
        local id = a[i + 1]
        if not id or not position(a, i + 2, at) then return nil, "fish <table> <x> <y> <z> [tool]" end
        local path = id:gsub("^[^:]+:", "")
        local t = tables[id] or tables["mcl:" .. path]
        if t then return roll(t, { tool = a[i + 5] and known(a[i + 5]) or "", luck = 0 }) end
        if path == "gameplay/fishing" then return loot.fish() or {} end
        local got = plain_roll("gameplay:" .. path:gsub("^gameplay/", ""))
        if got then return got end
        return nil, "no such fishing table: " .. id
    end
    return nil, USAGE
end

-- put a stack in a named slot of this player's own things
function mcl.game_cmd.loot_slot(slot, item, count, meta)
    count, meta = tonumber(count) or 1, meta or ""
    local n = tonumber(tostring(slot):match("%.(%d+)$"))
    if slot:find("^hotbar%.") and n then hotbar.set_slot(n + 1, item, count, meta) return end
    if slot == "weapon" or slot == "weapon.mainhand" then hotbar.set_slot(hotbar.get_active_slot(), item, count, meta) return end
    local part = slot == "weapon.offhand" and "offhand" or slot:match("^armor%.(%a+)$")
    local s = part and mcl.armor and mcl.armor.slot(part)
    if s and s.set then s.set({ name = item, count = count, meta = meta }) return end
    mcl.give(item, count, meta)                             -- (inventory.N, or one it cannot reach: given)
end

function mcl.commands.loot(a, at)
    local kind, i = a[1], nil
    local who, pos, slot, many
    if kind == "give" then who, i = targets(a[2], at), 3
    elseif kind == "spawn" or kind == "insert" then pos, i = position(a, 2, at), 5
    elseif kind == "replace" and a[2] == "block" then
        pos, slot, i = position(a, 3, at), a[6], 7
    elseif kind == "replace" and a[2] == "entity" then
        who, slot, i = targets(a[3], at), a[4], 5
    else return false, USAGE end
    if who and #who == 0 then return false, "nobody matched" end
    if (kind == "spawn" or kind == "insert" or a[2] == "block") and not pos then return false, USAGE end
    if kind == "replace" then
        if not slot then return false, USAGE end
        slot = slot:gsub("^slot%.", "")
        if tonumber(a[i]) then many, i = floor(tonumber(a[i])), i + 1 end
    end
    local stacks, why = source(a, i, at)
    if not stacks then return false, why end
    local n = 0
    for _, s in ipairs(stacks) do n = n + s.count end

    if kind == "give" then
        for _, p in ipairs(who) do
            for _, s in ipairs(stacks) do mcl.tell(p.name, "loot_slot", "inventory", s.item, s.count, s.meta or "") end
        end
    elseif kind == "spawn" then
        for _, s in ipairs(stacks) do
            engine.drop_item((s.meta and s.meta ~= "") and (s.item .. "|" .. s.meta) or s.item, s.count, pos[1] + 0.5, pos[2] + 0.5, pos[3] + 0.5)
        end
    elseif kind == "insert" or a[2] == "block" then
        local def = containers.defs[engine.get_block_name(pos[1], pos[2], pos[3])]
        local list = def and def.lists and (def.lists.main and "main" or next(def.lists))
        if not list then return false, "there is no container there" end
        local box = containers.at(pos[1], pos[2], pos[3])
        if box:size(list) == 0 then box:resize(list, def.lists[list]) end
        local size = box:size(list)
        if kind == "insert" then
            for _, s in ipairs(stacks) do
                local left = s.count
                for j = 1, size do
                    if left <= 0 then break end
                    if not box:stack(list, j) then
                        local k = min(left, containers.max_stack(s.item))
                        box:set_stack(list, j, s.item, k, s.meta or "")
                        left = left - k
                    end
                end
            end
        else
            local first = tonumber(slot:match("^container%.(%d+)$"))
            if not first then return false, "a block's slot is container.N" end
            for k = 0, (many or max(1, #stacks)) - 1 do
                local j, s = first + k + 1, stacks[k + 1]
                if j <= size then
                    if s then box:set_stack(list, j, s.item, min(s.count, containers.max_stack(s.item)), s.meta or "")
                    else box:set_stack(list, j, "air", 0) end
                end
            end
        end
    else
        local base, first = slot:match("^([%a%.]-)%.?(%d*)$")
        for _, p in ipairs(who) do
            for k = 0, (many or 1) - 1 do
                local name = tonumber(first) and (base .. "." .. (tonumber(first) + k)) or slot
                local s = stacks[k + 1] or { item = "air", count = 0 }
                if p.e then
                    if name == "weapon.offhand" then p.e:set_offhand_item(s.item == "air" and "" or s.item)
                    elseif name == "weapon" or name == "weapon.mainhand" then p.e:set_held_item(s.item == "air" and "" or s.item) end
                else
                    mcl.tell(p.name, "loot_slot", name, s.item, s.count, s.meta or "")
                end
            end
        end
    end
    return true, "Dropped " .. n .. " item(s)"
end
if chat and chat.register_command then chat.register_command("loot", "/loot <where> <source>", "Rolls loot tables (creative)") end

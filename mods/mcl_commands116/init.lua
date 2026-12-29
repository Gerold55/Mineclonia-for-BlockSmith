-- 1.16's commands and rules: /attribute in Minecraft's form, /locatebiome, /effect on creatures, the two
-- anger rules, and switching game mode with F3+F4 and F3+N.
local floor, max, min = math.floor, math.max, math.min
local COMMANDS = mcl.commands
local snbt = require("snbt")

local function strip(word) return (tostring(word or ""):gsub("^minecraft:", ""):gsub("^mcl:", "")) end
local function targets(word, at) return mcl.select_any(word or "", at) end
local function players(word, at)
    local out = {}
    for _, p in ipairs(targets(word, at)) do if not p.e then out[#out + 1] = p end end
    return out
end
local function label(p)
    if not p.e then return p.name end
    return p.e.data.name or (strip(p.name):sub(1, 1):upper() .. strip(p.name):sub(2):gsub("_", " "))
end

if engine.register_gamerule then
    engine.register_gamerule("forgiveDeadPlayers", "true", "angered neutral creatures calm down when their target dies")
    engine.register_gamerule("universalAnger", "false", "angered neutral creatures attack whoever is nearest")
end
local function rule(name, default)
    local v = engine.get_shared("gamerule." .. name)
    if v == nil or v == "" then return default end
    return v == "true"
end

-- ---------------------------------------------------------------------------
-- Effects on creatures (players' effects are the engine library's)
-- ---------------------------------------------------------------------------
local UNDEAD = {}
for _, n in ipairs({ "zombie", "husk", "drowned", "zombie_villager", "zombie_pigman", "skeleton", "stray", "wither_skeleton",
                     "wither", "phantom", "zoglin", "zombie_horse", "skeleton_horse" }) do UNDEAD["mcl:" .. n] = true end
-- every effect Minecraft has, with the colour of its swirls. As there, some change nothing for a creature
-- (haste, nausea, hunger, night vision, luck...): it still carries them, shows them and can be cleared of them.
local COLOR = {
    speed = { 0.49, 0.69, 0.78 }, slowness = { 0.35, 0.42, 0.51 }, haste = { 0.85, 0.75, 0.26 },
    mining_fatigue = { 0.29, 0.26, 0.09 }, strength = { 0.58, 0.14, 0.14 }, instant_health = { 0.97, 0.14, 0.14 },
    instant_damage = { 0.26, 0.04, 0.04 }, jump_boost = { 0.13, 1, 0.3 }, nausea = { 0.33, 0.11, 0.29 },
    regeneration = { 0.8, 0.36, 0.67 }, resistance = { 0.6, 0.27, 0.23 }, fire_resistance = { 0.89, 0.6, 0.23 },
    water_breathing = { 0.18, 0.32, 0.6 }, invisibility = { 0.5, 0.51, 0.57 }, blindness = { 0.12, 0.12, 0.14 },
    night_vision = { 0.12, 0.12, 0.63 }, hunger = { 0.35, 0.46, 0.33 }, weakness = { 0.28, 0.3, 0.28 },
    poison = { 0.31, 0.58, 0.19 }, wither = { 0.21, 0.16, 0.15 }, health_boost = { 0.97, 0.49, 0.14 },
    absorption = { 0.15, 0.32, 0.65 }, saturation = { 0.97, 0.14, 0.14 }, glowing = { 0.58, 0.63, 0.38 },
    levitation = { 0.81, 1, 1 }, luck = { 0.2, 0.6, 0 }, unluck = { 0.75, 0.64, 0.3 }, slow_falling = { 0.97, 0.94, 0.85 },
    conduit_power = { 0.12, 0.76, 0.67 }, dolphins_grace = { 0.53, 0.64, 0.75 }, bad_omen = { 0.04, 0.38, 0.21 },
    hero_of_the_village = { 0.27, 1, 0.27 },
}

local function number_of(e, id, default)                 -- an attribute set by command or effect, or its usual value
    local a = e.data.attr
    if not a then return default end
    local base = a.base and a.base[id] or default
    local add, mb, mt = 0, 0, 1
    for _, m in pairs(a.mods and a.mods[id] or {}) do
        if m.op == "add" then add = add + m.value
        elseif m.op == "mul_base" then mb = mb + m.value
        else mt = mt * (1 + m.value) end
    end
    return (base + add) * (1 + mb) * mt
end

local function usual_health(e)
    if not e.data.usual_hp then
        local def = entities._defs[e.name] or {}
        e.data.usual_hp = def.health or e:get_max_health()
    end
    return e.data.usual_hp
end

local function level_of(e, id)
    local f = e.data and e.data.effects and e.data.effects[id]
    return f and f.level or 0
end

local function apply_speed(e)
    local f = number_of(e, "movement_speed", 0.25) / 0.25
    f = f * (1 + 0.2 * level_of(e, "speed")) * max(0, 1 - 0.15 * level_of(e, "slowness"))
    e:set_speed_factor(f)
end
local function apply_health(e)
    local v = max(1, number_of(e, "max_health", usual_health(e)))
    e:set_max_health(v)
    if e:get_health() > v then e:set_health(v) end
end

-- what an effect changes for as long as it lasts (also done again when a creature is loaded)
local function hold(e, id)
    local level = level_of(e, id)
    if id == "speed" or id == "slowness" then apply_speed(e)
    elseif id == "glowing" then e:set_glowing(level > 0)
    elseif id == "resistance" then e:set_damage_scale(max(0, 1 - 0.2 * level))
    elseif id == "absorption" then e:set_absorption(4 * level)
    elseif id == "health_boost" then
        e.data.attr = e.data.attr or {}
        e.data.attr.mods = e.data.attr.mods or {}
        local m = e.data.attr.mods.max_health or {}
        e.data.attr.mods.max_health = m
        m["effect:health_boost"] = level > 0 and { op = "add", value = 4 * level } or nil
        apply_health(e)
    elseif id == "invisibility" then
        if level > 0 then
            if not e.data.seen_as then
                local model, texture = e:get_model()
                e.data.seen_as = { model or "", texture or "" }
            end
            local model = e:get_model()
            e:set_model(model, "mcl_nothing.png")           -- (what it wears and holds still shows, as in Minecraft)
        elseif e.data.seen_as then
            e:set_model(e.data.seen_as[1], e.data.seen_as[2])
            e.data.seen_as = nil
        end
    end
end

local function heal(e, n) e:set_health(min(e:get_max_health(), e:get_health() + n)) end

local function effect_step(e, dt)
    local fx = e.data.effects
    if not fx then return end
    e.swirl = (e.swirl or 0) - dt
    local puff = e.swirl <= 0
    if puff then e.swirl = 0.3 end
    local ended = {}
    for id, f in pairs(fx) do
        f.left = f.left - dt
        f.tick = (f.tick or 0) + dt
        if id == "regeneration" then
            if f.tick >= 2.5 / 2 ^ (f.level - 1) and not UNDEAD[e.name] then f.tick = 0; heal(e, 1) end
        elseif id == "poison" then
            if f.tick >= 1.25 / 2 ^ (f.level - 1) and not UNDEAD[e.name] then
                f.tick = 0
                if e:get_health() > 1 then e:damage(min(1, e:get_health() - 1)) end
            end
        elseif id == "wither" then
            if f.tick >= 2 / 2 ^ (f.level - 1) then f.tick = 0; e:damage(1) end
        elseif id == "levitation" then
            local vx, _, vz = e:get_velocity()
            e:set_velocity(vx, 0.9 * f.level + 24 * dt, vz)        -- (and what gravity takes back this step)
        elseif id == "slow_falling" then
            local vx, vy, vz = e:get_velocity()
            if vy < -1 then e:set_velocity(vx, -1, vz) end
        elseif id == "jump_boost" then
            local vx, vy, vz = e:get_velocity()
            if vy > 3 and e.was_down and e:is_moving() then e:set_velocity(vx, vy * (1 + 0.2 * f.level), vz) end
        elseif id == "water_breathing" then
            e.air = nil                                          -- (the ones that can drown start over)
        end
        if not e:is_alive() then return end
        if puff and COLOR[id] and f.show ~= false and particles and particles.spawn then
            local x, y, z = e:get_pos()
            local c = COLOR[id]
            particles.spawn({ pos = { x + math.random() - 0.5, y + math.random() * 1.4, z + math.random() - 0.5 },
                velocity = { 0, 0.3, 0 }, life = 0.8, size = 0.09, size_end = 0.02, color = c, color_end = c, collide = false, gravity = 0 })
        end
        if f.left <= 0 then ended[#ended + 1] = id end
    end
    if fx.jump_boost then e.was_down = e:is_on_ground() end
    for _, id in ipairs(ended) do fx[id] = nil; hold(e, id) end
    if not next(fx) then e.data.effects = nil end
end

local function give_effect(e, id, seconds, level, quiet)
    if not COLOR[id] then return false end
    if id == "instant_health" or id == "instant_damage" then
        local healing = (id == "instant_health") ~= (UNDEAD[e.name] == true)
        if healing then heal(e, 4 * 2 ^ (level - 1)) else e:damage(6 * 2 ^ (level - 1)) end
        return true
    end
    if UNDEAD[e.name] and (id == "poison" or id == "regeneration") then return false end
    e.data.effects = e.data.effects or {}
    local old = e.data.effects[id]
    if old and (old.level > level or (old.level == level and old.left > seconds)) then return false end     -- (the stronger stays)
    e.data.effects[id] = { level = level, left = seconds, show = not quiet }
    hold(e, id)
    return true
end

local function clear_effects(e, id)
    local fx = e.data.effects
    if not fx then return false end
    if id then
        if not fx[id] then return false end
        fx[id] = nil
        hold(e, id)
        if not next(fx) then e.data.effects = nil end
    else
        local all = {}
        for k in pairs(fx) do all[#all + 1] = k end
        e.data.effects = nil
        for _, k in ipairs(all) do hold(e, k) end
    end
    return true
end
mcl.mob_effect = { give = give_effect, clear = clear_effects, level = level_of }

-- a potion's work on a creature (thrown, in a cloud or on an arrow); part = how much of it reached
function mcl.mob_potion(e, p, k, part)
    if not e.data or not e.name or not e.name:find("^mcl:") then return end
    local strong = p.variant == "strong"
    local level = strong and 2 or 1
    if k.heal or k.harm then
        local amount = floor((k.heal or k.harm) * level * part + 0.5)
        if (k.harm ~= nil) ~= (UNDEAD[e.name] == true) then e:damage(amount) else heal(e, amount) end
        return
    end
    if not k.effect then return end
    local seconds = floor((k[p.variant or "time"] or k.time or 0) * part)
    if seconds < 1 then return end
    if p.kind == "weakness" then e.weak = seconds end                  -- (a zombie villager's cure)
    local lv = strong and (k.strong_level or 2) or k.level or 1
    give_effect(e, strip((k.effect:gsub("^base:", ""))), seconds, lv)
    if k.also then give_effect(e, strip((k.also[1]:gsub("^base:", ""))), seconds, strong and k.also[3] or k.also[2]) end
end

local effect = COMMANDS.effect
function COMMANDS.effect(a, at)
    local what = a[1]
    if what ~= "give" and what ~= "clear" then return effect(a, at) end
    local mobs, people = {}, 0
    for _, p in ipairs(targets(a[2] or "@s", at)) do
        if p.e then mobs[#mobs + 1] = p else people = people + 1 end
    end
    if #mobs == 0 then return effect(a, at) end
    local done, said = false, nil
    if people > 0 then done, said = effect(a, at) end                  -- (the players among them)
    local id = a[3] and strip((a[3]:gsub("^base:", "")))
    if what == "clear" then
        local n = 0
        for _, p in ipairs(mobs) do if clear_effects(p.e, id) then n = n + 1 end end
        if n == 0 and not done then return false, "Target has no effects to remove" end
        return true, said or ("Removed effects from " .. (n == 1 and label(mobs[1]) or (n .. " targets")))
    end
    if not id then return false, "effect give <targets> <effect> [seconds] [amplifier] [hideParticles]" end
    if not COLOR[id] then
        if done then return done, said end
        return false, "Unknown effect: " .. id
    end
    local seconds = a[4] == "infinite" and 1e9 or max(1, min(1000000, floor(tonumber(a[4]) or 30)))
    local level = max(1, min(256, floor(tonumber(a[5]) or 0) + 1))
    local n = 0
    for _, p in ipairs(mobs) do if give_effect(p.e, id, seconds, level, a[6] == "true") then n = n + 1 end end
    n = n + people
    if n == 0 then return false, "Unable to apply this effect (the target is immune, or already has a stronger one)" end
    return true, "Applied effect " .. id .. " to " .. (n == 1 and label(mobs[1]) or (n .. " targets"))
end

-- ---------------------------------------------------------------------------
-- /attribute <target> <attribute> get|base|modifier ...
-- ---------------------------------------------------------------------------
-- Minecraft's name -> { ours for players, how many of Minecraft's one of ours is }, and whether creatures have it
local ATTR = {
    ["generic.max_health"] = { player = "max_health", unit = 1, mob = "max_health" },
    ["generic.movement_speed"] = { player = "speed", unit = 0.1, mob = "movement_speed" },
    ["generic.attack_damage"] = { player = "attack_damage", unit = 1 },
    ["generic.knockback_resistance"] = { player = "knockback_resistance", unit = 1 },
    ["generic.luck"] = { player = "luck", unit = 1 },
}
local OPERATIONS = { add = "add", multiply_base = "mul_base", multiply = "mul_total" }

-- (the player's own game keeps its numbers: it is told of each change, as the world's copy is)
function mcl.game_cmd.attribute_set(what, id, source, op, value)
    local me = engine.get_player_name()
    value = tonumber(value)
    if what == "base" then attributes.set_base(me, id, value)
    elseif what == "add" then attributes.add_modifier(me, id, source, { op = op, value = value })
    else attributes.remove_modifier(me, id, source) end
end
local function player_change(who, what, id, source, op, value)
    if not mcl.mine(who) then
        if what == "base" then attributes.set_base(who, id, value)
        elseif what == "add" then attributes.add_modifier(who, id, source, { op = op, value = value })
        else attributes.remove_modifier(who, id, source) end
    end
    mcl.tell(who, "attribute_set", what, id, source or "", op or "", value or 0)
end

local function has_modifier(p, spec, source)
    if p.e then
        local a = p.e.data.attr
        local m = a and a.mods and a.mods[spec.mob] and a.mods[spec.mob][source]
        return m and m.value
    end
    for _, m in ipairs(attributes.modifiers(p.name, spec.player)) do if m.source == source then return m.value end end
end

local function mob_default(p, spec)
    if spec.mob == "max_health" then return usual_health(p.e) end
    return 0.25
end
local function apply_mob(p, spec)
    if spec.mob == "max_health" then
        apply_health(p.e)
    else
        apply_speed(p.e)
    end
end
local function mob_table(e, id, kind)
    e.data.attr = e.data.attr or {}
    e.data.attr[kind] = e.data.attr[kind] or {}
    if kind == "mods" then e.data.attr.mods[id] = e.data.attr.mods[id] or {} end
    return e.data.attr[kind]
end

local USE = "attribute <target> <attribute> get [scale] | base get [scale] | base set <value> | " ..
    "modifier add <uuid> <name> <value> add|multiply|multiply_base | modifier remove <uuid> | modifier value get <uuid> [scale]"

function COMMANDS.attribute(a, at)
    local found = targets(a[1] or "", at)
    local name = strip(a[2])
    local spec = ATTR[name]
    if not a[3] then return false, USE end
    if #found == 0 then return false, "No entity was found" end
    if #found > 1 then return false, "Only one entity is allowed, but the provided selector allows more than one" end
    local p = found[1]
    if not spec or (p.e and not spec.mob) then return false, label(p) .. " has no attribute " .. tostring(a[2]) end
    local function scaled(v, word) return floor(v * (tonumber(word) or 1) * 1000 + 0.5) / 1000 end
    local function total()
        if p.e then return number_of(p.e, spec.mob, mob_default(p, spec)) end
        return attributes.get(p.name, spec.player) * spec.unit
    end
    if a[3] == "get" then
        local v = scaled(total(), a[4])
        return true, "Value of attribute " .. name .. " for entity " .. label(p) .. " is " .. v
    elseif a[3] == "base" and a[4] == "get" then
        local v
        if p.e then local b = p.e.data.attr and p.e.data.attr.base; v = b and b[spec.mob] or mob_default(p, spec)
        else v = attributes.get_base(p.name, spec.player) * spec.unit end
        return true, "Base value of attribute " .. name .. " for entity " .. label(p) .. " is " .. scaled(v, a[5])
    elseif a[3] == "base" and a[4] == "set" then
        local v = tonumber(a[5])
        if not v or v ~= v then return false, USE end
        v = max(name == "generic.max_health" and 1 or 0, min(2048, v))
        if p.e then mob_table(p.e, spec.mob, "base")[spec.mob] = v; apply_mob(p, spec)
        else player_change(p.name, "base", spec.player, nil, nil, v / spec.unit) end
        return true, "Base value for attribute " .. name .. " for entity " .. label(p) .. " set to " .. v
    elseif a[3] == "modifier" and a[4] == "add" then
        local uuid, value, op = a[5], tonumber(a[7]), OPERATIONS[a[8] or ""]
        if not (uuid and a[6] and value and op) then return false, USE end
        local source = "command:" .. uuid
        if has_modifier(p, spec, source) then
            return false, "Modifier " .. uuid .. " is already present on attribute " .. name .. " for entity " .. label(p)
        end
        if p.e then mob_table(p.e, spec.mob, "mods")[spec.mob][source] = { op = op, value = value }; apply_mob(p, spec)
        else player_change(p.name, "add", spec.player, source, op, op == "add" and value / spec.unit or value) end
        return true, "Added modifier " .. uuid .. " to attribute " .. name .. " for entity " .. label(p)
    elseif a[3] == "modifier" and a[4] == "remove" and a[5] then
        local source = "command:" .. a[5]
        if not has_modifier(p, spec, source) then
            return false, "Attribute " .. name .. " for entity " .. label(p) .. " has no modifier " .. a[5]
        end
        if p.e then p.e.data.attr.mods[spec.mob][source] = nil; apply_mob(p, spec)
        else player_change(p.name, "remove", spec.player, source) end
        return true, "Removed modifier " .. a[5] .. " from attribute " .. name .. " for entity " .. label(p)
    elseif a[3] == "modifier" and a[4] == "value" and a[5] == "get" and a[6] then
        local v = has_modifier(p, spec, "command:" .. a[6])
        if not v then return false, "Attribute " .. name .. " for entity " .. label(p) .. " has no modifier " .. a[6] end
        if not p.e then
            for _, m in ipairs(attributes.modifiers(p.name, spec.player)) do
                if m.source == "command:" .. a[6] and m.op == "add" then v = v * spec.unit end
            end
        end
        return true, "Value of modifier " .. a[6] .. " on attribute " .. name .. " for entity " .. label(p) .. " is " .. scaled(v, a[7])
    end
    return false, USE
end

-- ---------------------------------------------------------------------------
-- /locatebiome
-- ---------------------------------------------------------------------------
local OTHER_NAMES = { snowy_tundra = "snowy_plains", badlands = "mesa", dark_forest = "roofed_forest",
    mushroom_fields = "mushroom_island", stone_shore = "stone_beach", snowy_beach = "cold_beach", snowy_taiga = "cold_taiga",
    wooded_hills = "forest_hills", wooded_mountains = "mountains_plus", gravelly_mountains = "mountains_m",
    giant_tree_taiga = "mega_taiga", nether = "nether_wastes" }
function COMMANDS.locatebiome(a, at)
    local want = strip(a[1])
    if want == "" then return false, "locatebiome <biome>" end
    want = OTHER_NAMES[want] or want
    local dim = at.who and engine.get_player_dimension and engine.get_player_dimension(at.who)
        or (dimensions and dimensions.current and dimensions.current()) or "overworld"
    local nether = mcl.nether_biome_names[want] ~= nil
    local known = nether
    for _, b in ipairs(mapgen_biomes or {}) do known = known or b == want end
    if not known then return false, "Unknown biome '" .. tostring(a[1]) .. "'" end
    local sample
    if dim == "mcl:nether" then sample = nether and mcl.nether_biome
    elseif dim == "overworld" then sample = not nether and mcl.terrain and mcl.terrain.biome end
    local fail = "Could not find a biome of type \"" .. want .. "\" within reasonable distance"
    if not sample then return false, fail end
    local x0, z0 = floor(at[1]), floor(at[3])
    local step = 48
    local function hit(x, z) if sample(x, z) == want then return x, z end end
    local fx, fz = hit(x0, z0)
    for ring = 1, floor(6400 / step) do
        if fx then break end
        local r = ring * step
        for o = -r, r, step do
            fx, fz = hit(x0 + o, z0 - r)
            if not fx then fx, fz = hit(x0 + o, z0 + r) end
            if not fx then fx, fz = hit(x0 - r, z0 + o) end
            if not fx then fx, fz = hit(x0 + r, z0 + o) end
            if fx then break end
        end
    end
    if not fx then return false, fail end
    local far = floor(math.sqrt((fx - x0) ^ 2 + (fz - z0) ^ 2) + 0.5)
    return true, "The nearest " .. want .. " is at [" .. fx .. ", ~, " .. fz .. "] (" .. far .. " blocks away)"
end

-- ---------------------------------------------------------------------------
-- Anger: forgiveDeadPlayers and universalAnger
-- ---------------------------------------------------------------------------
local function nearest_attackable(self)
    local x, y, z = self:get_pos()
    local best, far = nil, 16 * 16
    for _, p in ipairs(entities.get_players()) do
        local d = (p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2
        if d < far and not mcl.player_creative(p.name) then best, far = p.name, d end
    end
    return best
end
-- kind -> the player it is after (nil: nobody), pointing it at another, calming it
local ANGRY = {
    ["mcl:piglin"] = { who = function(s) return (s.anger or 0) > 0 and s.foe or nil end,
                       turn = function(s, n) s.foe = n end, calm = function(s) s.anger, s.foe = 0, nil end },
    ["mcl:zombie_pigman"] = { who = function(s) return (s.anger or 0) > 0 and s.foe or nil end,
                              calm = function(s) s.anger, s.foe = 0, nil end },
    ["mcl:bee"] = { who = function(s) return s.data.angry and s.data.foe or nil end,
                    turn = function(s, n) s.data.foe = n end, calm = function(s) s.data.angry, s.data.foe = nil, nil end },
    ["mcl:iron_golem"] = { who = function(s) return type(s.angry) == "string" and s.angry or nil end,
                           turn = function(s, n) s.angry = n end, calm = function(s) s.angry = nil end },
    ["mcl:wolf"] = { who = function(s) return type(s.angry) == "string" and s.angry or nil end,
                     turn = function(s, n) s.angry = n end, calm = function(s) s.angry = nil end },
    ["mcl:dolphin"] = { who = function(s) return s.angry and s.angry.who or nil end,
                        turn = function(s, n) s.angry.who = n end, calm = function(s) s.angry = nil end },
}
local angry_now = {}                                  -- the ones seen angry, to calm if their target dies
function mcl.world_cmd.died_116(who)
    if not rule("forgiveDeadPlayers", true) then return end
    for s, how in pairs(angry_now) do
        if not s:is_alive() then angry_now[s] = nil
        elseif how.who(s) == who then how.calm(s); s:stop(); angry_now[s] = nil end
    end
end
local was_dead = false
local before_died = on_update
function on_update(dt, ...)
    if before_died then before_died(dt, ...) end
    local dead = engine.is_in_game() and mcl.player and mcl.player.dead or false
    if dead and not was_dead then mcl.ask_world("died_116") end
    was_dead = dead
end

-- lava and fire hurt whatever isn't made for them (and sets it alight); Fire Resistance stops both
local PROOF = {}
for _, n in ipairs({ "blaze", "ghast", "magma_cube", "zombie_pigman", "strider", "wither", "wither_skeleton", "zoglin",
                     "ender_dragon", "vex" }) do PROOF["mcl:" .. n] = true end
local function scorch(e, dt)
    e.heat = (e.heat or 0) - dt
    if e.heat > 0 then return end
    e.heat = 0.5
    local x, y, z = e:get_pos()
    local n = engine.get_block_name(floor(x), floor(y + 0.1), floor(z))
    local lava = n == "lava" or n == "flowing_lava"
    if not (lava or n == "fire" or n == "soul_fire") or level_of(e, "fire_resistance") > 0 then return end
    if mcl.set_alight then mcl.set_alight(e.id, lava and 15 or 8) end
    e:damage(lava and 4 or 1)
end

-- every creature: its effects run, its command-set numbers come back after a load, its anger follows the rules.
-- What it hits a player for while it acts is made more by Strength and less by Weakness.
local acting                                             -- the creature whose turn it is
registry.on_mods_loaded(function()
    local hurt = entities.damage_player
    function entities.damage_player(name, amount, reason, ...)
        if acting and acting.data.effects and not tostring(reason):find("xplo") then
            amount = (tonumber(amount) or 1) + 3 * level_of(acting, "strength") - 4 * level_of(acting, "weakness")
            if amount <= 0 then return end
        end
        return hurt(name, amount, reason, ...)
    end
    -- (fire and lava can't hurt what resists them; only their slow burn does damage to creatures here)
    local set_alight = mcl.set_alight
    if set_alight then
        function mcl.set_alight(id, ...)
            local e = entities.get(id)
            if e and level_of(e, "fire_resistance") > 0 then return end
            return set_alight(id, ...)
        end
    end
    for name, def in pairs(entities._defs) do
        local step = def.on_step
        if step and name:sub(1, 4) == "mcl:" then
            local how = ANGRY[name]
            local lives = mcl.summonable and mcl.summonable[name:sub(5)]
            def.on_step = function(self, dt, ...)
                if not self.restored116 then
                    self.restored116 = true
                    local d = self.data
                    if d and d.attr then apply_health(self); apply_speed(self) end
                    for id in pairs(d and d.effects or {}) do hold(self, id) end
                end
                if how then
                    local who = how.who(self)
                    if who then
                        angry_now[self] = how
                        self.anger_check = (self.anger_check or 0) - dt
                        if how.turn and self.anger_check <= 0 and rule("universalAnger", false) then
                            self.anger_check = 1
                            local other = nearest_attackable(self)
                            if other and other ~= who then how.turn(self, other) end
                        end
                    end
                end
                if self.data and self.data.effects then
                    if self.data.effects.fire_resistance and mcl.put_out then mcl.put_out(self.id) end
                    effect_step(self, dt)
                    if not self:is_alive() then return end
                end
                if lives and not PROOF[name] and mcl.authority() then
                    scorch(self, dt)
                    if not self:is_alive() then return end
                end
                acting = self.data and self or nil
                local r = step(self, dt, ...)
                acting = nil
                return r
            end
        end
    end
end)

-- ---------------------------------------------------------------------------
-- Item frames: /summon item_frame, /give item_frame{EntityTag:{..}}, /data on one
-- ---------------------------------------------------------------------------
local function yes(v) return v == true or (tonumber(v) or 0) ~= 0 end
local function coord(t, base)
    if not t then return nil end
    if t:sub(1, 1) == "~" then return base + (tonumber(t:sub(2)) or 0) end
    return tonumber(t)
end
local function values_of(x, y, z)
    local d = engine.get_block_data(x, y, z)
    return type(d) == "table" and d.values or {}
end
-- Facing, as Minecraft numbers it: 0 down, 1 up, 2 north, 3 south, 4 west, 5 east
local WALL = { [2] = 0, [3] = 2, [4] = 3, [5] = 1 }          -- -> the block's own turn
local FACING = { [0] = 2, [1] = 5, [2] = 3, [3] = 4 }

local function frame_nbt(x, y, z)
    local frame = mcl.is_frame(engine.get_block_name(x, y, z))
    local v = values_of(x, y, z)
    local t = { id = "minecraft:item_frame", x = x, y = y, z = z, Invisible = frame.invisible and 1 or 0,
                Fixed = frame.fixed and 1 or 0, ItemRotation = tonumber(v.turn) or 0,
                Facing = frame.side == "floor" and 1 or frame.side == "ceiling" and 0
                         or FACING[(tonumber(engine.get_metadata(x, y, z)) or 0) % 4] }
    if v.item then t.Item = { id = "minecraft:" .. v.item, Count = 1 } end
    return t
end

local function change_frame(x, y, z, patch)
    local name = engine.get_block_name(x, y, z)
    local frame = mcl.is_frame(name)
    local v = values_of(x, y, z)
    local item, meta, turn = v.item, v.meta or "", tonumber(v.turn) or 0
    if patch.Item ~= nil then
        local id = type(patch.Item) == "table" and patch.Item.id
        item, meta = nil, ""
        if id and id ~= "minecraft:air" then
            item = mcl.known_name(id)
            if (engine.get_block_id(item) or 0) == 0 then return false, "Unknown item " .. tostring(id) end
        end
    end
    if patch.ItemRotation ~= nil then turn = floor(tonumber(patch.ItemRotation) or 0) % 8 end
    local invisible, fixed = frame.invisible, frame.fixed
    if patch.Invisible ~= nil then invisible = yes(patch.Invisible) end
    if patch.Fixed ~= nil then fixed = yes(patch.Fixed) end
    local to = mcl.frame_name(frame.side, invisible, fixed)
    if to ~= name then
        if frame.side == "wall" then engine.set_block_meta(x, y, z, to, tonumber(engine.get_metadata(x, y, z)) or 0)
        else engine.set_block(x, y, z, to) end
    end
    engine.set_block_data(x, y, z, item and { values = { item = item, meta = meta, turn = turn } } or nil)
    mcl.frame_show(x, y, z)
    return true
end

-- the frames a word like @e[type=item_frame,distance=..5,limit=1,sort=nearest] means, nearest first
local function frames_near(word, at)
    local kind = word:match("^@[ea]?%[.-type=([%w_:]+)")
    if not kind or strip(kind) ~= "item_frame" then return nil end
    local far = tonumber(word:match("distance=%.%.([%d%.]+)")) or tonumber(word:match("[%[,]r=(%d+)")) or 8
    far = min(16, far)
    local found, r = {}, math.ceil(far)
    local px, py, pz = floor(at[1]), floor(at[2]), floor(at[3])
    for x = px - r, px + r do for y = py - r, py + r do for z = pz - r, pz + r do
        if mcl.is_frame(engine.get_block_name(x, y, z)) then
            local d = math.sqrt((x + 0.5 - at[1]) ^ 2 + (y + 0.5 - at[2]) ^ 2 + (z + 0.5 - at[3]) ^ 2)
            if d <= far then found[#found + 1] = { x = x, y = y, z = z, d = d } end
        end
    end end end
    table.sort(found, function(p, q) return p.d < q.d end)
    local most = tonumber(word:match("limit=(%d+)")) or tonumber(word:match("[%[,]c=(%d+)"))
    while most and #found > most do found[#found] = nil end
    return found
end

local data = COMMANDS.data
function COMMANDS.data(a, at)
    local what, kind = a[1], a[2]
    local frames, after
    if kind == "block" then
        local x, y, z = coord(a[3], at[1]), coord(a[4], at[2]), coord(a[5], at[3])
        if x and y and z and mcl.is_frame(engine.get_block_name(floor(x), floor(y), floor(z))) then
            frames, after = { { x = floor(x), y = floor(y), z = floor(z) } }, 6
        end
    elseif kind == "entity" then frames, after = frames_near(a[3] or "", at), 4 end
    if not frames or (what ~= "get" and what ~= "merge" and what ~= "remove") then return data(a, at) end
    if #frames == 0 then return false, "No entity was found" end
    if what == "get" then
        if #frames > 1 then return false, "Only one entity is allowed, but the selector matches more" end
        local f = frames[1]
        local t = frame_nbt(f.x, f.y, f.z)
        if a[after] then
            local path = snbt.path(a[after])
            local v, n = snbt.get(t, path or {})
            if not path or n == 0 then return false, "Found no elements matching " .. a[after] end
            t = v
        end
        return true, "Item Frame has the following data: " .. (type(t) == "table" and snbt.encode(t) or tostring(t))
    end
    local patch
    if what == "merge" then
        patch = snbt.decode(table.concat(a, " ", after))
        if type(patch) ~= "table" then return false, "Bad NBT: a compound {..} is needed" end
    else
        if a[after] ~= "Item" then return false, "Only an item frame's Item can be removed" end
        patch = { Item = {} }
    end
    for _, f in ipairs(frames) do
        local done, why = change_frame(f.x, f.y, f.z, patch)
        if not done then return false, why end
    end
    return true, "Modified data of " .. #frames .. (#frames == 1 and " item frame" or " item frames")
end

local summon = COMMANDS.summon
function COMMANDS.summon(a, at)
    if strip(a[1]) ~= "item_frame" then return summon(a, at) end
    local x, y, z = coord(a[2], at[1]) or at[1], coord(a[3], at[2]) or (at[2] + 1), coord(a[4], at[3]) or at[3]
    x, y, z = floor(x), floor(y), floor(z)
    local nbt = a[5] and snbt.decode(table.concat(a, " ", 5))
    nbt = type(nbt) == "table" and nbt or {}
    if not engine.is_replaceable(x, y, z) then return false, "There is something there already" end
    local facing = tonumber(nbt.Facing)
    local function wall(f)                  -- is there something behind a frame facing this way?
        local b = ({ [2] = { 0, 1 }, [3] = { 0, -1 }, [4] = { 1, 0 }, [5] = { -1, 0 } })[f]
        return engine.is_opaque(x + b[1], y, z + b[2])
    end
    if not facing then                      -- against whatever is there
        for _, f in ipairs({ 2, 3, 4, 5 }) do if wall(f) then facing = f break end end
        facing = facing or (engine.is_opaque(x, y - 1, z) and 1 or engine.is_opaque(x, y + 1, z) and 0 or 2)
    end
    local side = facing == 1 and "floor" or facing == 0 and "ceiling" or "wall"
    local held
    if side == "floor" then held = engine.is_opaque(x, y - 1, z)
    elseif side == "ceiling" then held = engine.is_opaque(x, y + 1, z)
    else held = WALL[facing] ~= nil and wall(facing) end
    if not held and not yes(nbt.Fixed) then return false, "An item frame needs something to hang on (or Fixed:1b)" end
    local name = mcl.frame_name(side, yes(nbt.Invisible), yes(nbt.Fixed))
    if side == "wall" then engine.set_block_meta(x, y, z, name, WALL[facing] or 0) else engine.set_block(x, y, z, name) end
    local done, why = change_frame(x, y, z, { Item = nbt.Item, ItemRotation = nbt.ItemRotation })
    if not done then return false, why end
    return true, "Summoned new Item Frame"
end

local give = COMMANDS.give
function COMMANDS.give(a, at)
    local item = tostring(a[2] or ""):gsub("^minecraft:", "")
    local kind, tag = item:match("^([%w_]+)(%b{})$")
    kind = kind or item
    if kind ~= "item_frame" and kind ~= "item_frame_item" then return give(a, at) end
    local nbt = tag and snbt.decode(tag)
    local set = type(nbt) == "table" and type(nbt.EntityTag) == "table" and nbt.EntityTag or {}
    local flags = (yes(set.Invisible) and "invisible " or "") .. (yes(set.Fixed) and "fixed" or "")
    if flags == "" then return give({ a[1], "item_frame_item", a[3] }, at) end
    local who = players(a[1], at)
    if #who == 0 then return false, "No player was found" end
    local n = max(1, min(64, floor(tonumber(a[3]) or 1)))
    local meta = tools.with_data("", "frame", flags)         -- (words, not numbers: those would be enchantments)
    for _, p in ipairs(who) do mcl.tell(p.name, "give", "item_frame_item", n, meta) end
    return true, "Gave " .. n .. " item frame" .. (n == 1 and "" or "s")
end

-- ---------------------------------------------------------------------------
-- Typed in the chat
-- ---------------------------------------------------------------------------
local MINE = { attribute = true, locatebiome = true, give = true, summon = true }
local function may(who)
    return mcl.mine(who) and engine.is_creative() or mcl.player_creative(who)
        or (engine.is_player_operator and engine.is_player_operator(who)) or false
end
function mcl.world_cmd.run116(who, text)
    text = tostring(text)
    local word = text:match("^/?(%a+)")
    if not MINE[word or ""] or not may(who) then return end
    for _, p in ipairs(entities.get_players()) do
        if p.name == who then
            local _, said = mcl.run_command(text, { p.x, p.y, p.z, who = who })
            if said and said ~= "" then mcl.tell(who, "say", said) end
        end
    end
end
local before_typed = on_chat_command
function on_chat_command(text, player, is_operator, reply, ...)
    local word = tostring(text):match("^/?(%a+)")
    local java = word == "locatebiome"
    if (word == "give" or word == "summon") and tostring(text):find("item_frame[%w_]*[%s{]") or
       word == "give" and tostring(text):find("item_frame{") then java = true end
    if word == "attribute" then                       -- (1.6's own form, on the held item, stays as it was)
        local third = tostring(text):match("^/?%a+%s+%S+%s+%S+%s+(%a+)")
        java = third == "get" or third == "base" or third == "modifier"
    end
    if java and (engine.is_creative() or is_operator) and engine.get_player_name() ~= "" then
        mcl.ask_world("run116", tostring(text):sub(1, 256))
        return true
    end
    if before_typed then return before_typed(text, player, is_operator, reply, ...) end
    return false
end
if chat and chat.register_command then
    chat.register_command("locatebiome", "/locatebiome <biome>", "Says where the nearest one is (creative)")
end

-- ---------------------------------------------------------------------------
-- F3+F4 (the game mode switcher) and F3+N (spectator and back)
-- ---------------------------------------------------------------------------
local MODES = { { "creative", "Creative Mode" }, { "survival", "Survival Mode" },
                { "adventure", "Adventure Mode" }, { "spectator", "Spectator Mode" } }
local previous_mode, picking = nil, nil
local function mode_now() return engine.get_game_mode() or "survival" end
local function may_switch()
    return (engine.is_authority == nil or engine.is_authority())
        or (engine.is_player_operator and engine.is_player_operator(engine.get_player_name()))
end
local function switch(to)
    local now = mode_now()
    if to == now then return end
    if not may_switch() then chat.send("You do not have permission to switch game modes", 1, 0.4, 0.4) return end
    previous_mode = now
    on_chat_command("/gamemode " .. to)
end
local before_key = on_debug_key
function on_debug_key(key, shift, ...)
    if key == "n" then
        switch(mode_now() == "spectator" and (previous_mode or "creative") or "spectator")
        return true
    elseif key == "f4" then
        if picking then picking = picking % #MODES + 1
        else
            local want = previous_mode or (mode_now() == "creative" and "survival" or "creative")
            for i, m in ipairs(MODES) do if m[1] == want then picking = i end end
            picking = picking or 1
        end
        return true
    elseif key == "release" then
        if picking then local to = MODES[picking][1]; picking = nil; switch(to) end
        return true
    end
    if before_key then return before_key(key, shift, ...) end
    return false
end
local before_hud = render_hud
function render_hud(W, H, ...)
    if before_hud then before_hud(W, H, ...) end
    if not picking then return end
    local k = max(1, floor(H / 360))
    local cell, w = 36 * k, 36 * k * #MODES + 12 * k
    local x, y = floor((W - w) / 2), floor(H / 2 - 60 * k)
    ui.draw_rect(x, y, w, 70 * k, 0.05, 0.05, 0.05, 0.85)
    ui.draw_text(MODES[picking][2], x + 8 * k, y + 14 * k, k * 0.8, 1, 1, 1, 1)
    local ICONS = { creative = "grass", survival = "iron_sword", adventure = "map", spectator = "ender_pearl" }
    for i, m in ipairs(MODES) do
        local cx = x + 6 * k + (i - 1) * cell
        local on = i == picking
        ui.draw_rect(cx + 2 * k, y + 20 * k, cell - 4 * k, cell - 4 * k, on and 0.8 or 0.25, on and 0.8 or 0.25, on and 0.8 or 0.25, 0.9)
        ui.draw_block_icon(ICONS[m[1]], cx + 6 * k, y + 24 * k, cell - 12 * k)
    end
    ui.draw_text("[ F4 ] Next", x + 8 * k, y + 64 * k, k * 0.6, 0.5, 0.9, 1, 1)
end

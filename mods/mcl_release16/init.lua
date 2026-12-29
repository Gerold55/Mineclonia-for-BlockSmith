-- 1.6: hay bales, blocks of coal, hardened and stained clay, and carpets.
local furnaces = require("furnaces")
local function block(name, texture, def) engine.register_block(name, 1, 1, 1, texture, nil, def) end
local function words(c) return (c:gsub("_", " "):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end)) end

block("hay_bale", { top = "mcl_hay_top.png", bottom = "mcl_hay_top.png", sides = "mcl_hay_side.png" },
    { description = "Hay Bale", hardness = 0.5, rotation = "axis" })                       -- (lies down, like a log)
mcl.shaped("hay_bale", 1, { "www", "www", "www" }, { w = "wheat" })
mcl.shapeless("wheat", 9, { "hay_bale" })

block("coal_block", "mcl_coal_block.png", { description = "Block of Coal", hardness = 5, tool = "pickaxe",
    needs_tool = true, groups = { stone = 1 } })
mcl.shaped("coal_block", 1, { "ccc", "ccc", "ccc" }, { c = "coal" })
mcl.shapeless("coal", 9, { "coal_block" })
furnaces.register_fuel("coal_block", 800)                                                  -- eighty things

local function clay(name, description, texture)
    block(name, texture, { description = description, hardness = 1.25, tool = "pickaxe", needs_tool = true,
        groups = { stone = 1 } })
end
clay("hardened_clay", "Hardened Clay", "mcl_hardened_clay.png")
furnaces.register_recipe({ input = "clay", output = "hardened_clay", time = 10 })

local stained, carpets = {}, {}
for _, c in ipairs(mcl.colours) do
    local s = "stained_clay_" .. c
    stained[#stained + 1] = s
    clay(s, words(c) .. " Hardened Clay", "mcl_" .. s .. ".png")
    mcl.shaped(s, 8, { "hhh", "hdh", "hhh" }, { h = "hardened_clay", d = c .. "_dye" })

    local k = "carpet_" .. c
    carpets[#carpets + 1] = k
    carpets[k] = true
    block(k, "mcl_wool_" .. c .. ".png", { description = words(c) .. " Carpet", model = "models/mcl_carpet_" .. c .. ".json",
        hardness = 0.1, transparent = true, cutout = true, selection_box = { 0, 0, 0, 1, 0.0625, 1 },
        walkable = true, collision_box = true, collision_height = 0.0625 })
    mcl.shaped(k, 3, { "ww" }, { w = "wool_" .. c })
    furnaces.register_fuel(k, 3.35)
end

-- A carpet lies on whatever is under it, and comes up when that goes.
local function lift(x, y, z, player)
    local name = engine.get_block_name(x, y, z)
    if not carpets[name] then return end
    engine.set_block(x, y, z, "air")
    if not (player and mcl.player_creative(player)) then engine.drop_item(name, 1, x + 0.5, y + 0.2, z + 0.5) end
end
local placed = on_block_placed
function on_block_placed(x, y, z, name, player, ...)
    if carpets[name] and engine.get_block_name(x, y - 1, z) == "air" then
        engine.set_block(x, y, z, "air")
        if not mcl.player_creative(player) then mcl.tell(player, "give", name, 1) end
        return
    end
    if placed then return placed(x, y, z, name, player, ...) end
end
local broken = on_block_broken
function on_block_broken(x, y, z, name, meta, player, ...)
    if mcl.authority() then lift(x, y + 1, z, player) end
    if broken then return broken(x, y, z, name, meta, player, ...) end
end
engine.register_abm({ label = "carpets need something under them", nodenames = carpets, interval = 0.5, chance = 1,
    action = function(x, y, z)
        if engine.get_block_name(x, y - 1, z) == "air" then lift(x, y, z) end
    end })

mcl.creative_add("Building Blocks", { "coal_block", "hardened_clay" })
mcl.creative_add("Colored Blocks", stained)
mcl.creative_add("Colored Blocks", carpets)
mcl.creative_add("Natural Blocks", { "hay_bale" })

-- ---- 1.6's status effects ----
local floor, random, min, max = math.floor, math.random, math.min, math.max
effects.register("mcl:health_boost", { title = "Health Boost", color = { 0.97, 0.49, 0.14 },
    icon = "mcl_effect_health_boost.png" })
effects.register("mcl:saturation", { title = "Saturation", color = { 0.97, 0.14, 0.14 }, tick_every = 0.05,
    icon = "mcl_effect_saturation.png",
    on_tick = function(c)
        local P = mcl.player
        if c.player == engine.get_player_name() and P.food < 20 then mcl.body:eat(c.level, c.level * 2) end
    end })
-- half again as long between the hearts Regeneration gives back
effects.override("base:regeneration", { tick_every = 2.5 })

-- ---- attributes (1.6): health boost and what items carry change the player's numbers ----
local boost_t, told = 0, ""
local function boosts(dt)
    boost_t = boost_t + dt
    if boost_t < 0.25 then return end
    boost_t = 0
    local P, me = mcl.player, engine.get_player_name()
    local boost = effects.has(nil, "mcl:health_boost")
    if boost then attributes.add_modifier(me, "max_health", "health_boost", { op = "add", value = 4 * boost })
    else attributes.remove_modifier(me, "max_health", "health_boost") end
    local metas = {}
    if hotbar.get_slot(hotbar.get_active_slot()) ~= "" then metas[1] = hotbar.get_slot_meta(hotbar.get_active_slot()) or "" end
    for i = 1, 4 do local s = mcl.armor.slot(i).get(); if s then metas[#metas + 1] = s.meta or "" end end
    attributes.apply_items(me, "items", metas)
    local top = max(1, floor(attributes.get(me, "max_health")))
    if P.max_hp ~= top then
        P.max_hp = top
        if P.hp > top then P.hp = top end
    end
    -- what the world needs to know of a joined player's: how hard they hit and how hard they are to push
    if not mcl.authority() then
        local add, mul = 0, 1
        for _, m in ipairs(attributes.modifiers(me, "attack_damage")) do
            if m.op == "add" then add = add + m.value else mul = mul * (1 + m.value) end
        end
        local kb = attributes.get(me, "knockback_resistance")
        local now = add .. " " .. mul .. " " .. kb
        if now ~= told then told = now; mcl.ask_world("attrs", add, mul, kb) end
    end
end
function mcl.world_cmd.attrs(who, add, mul, kb)
    add, mul, kb = tonumber(add) or 0, tonumber(mul) or 1, tonumber(kb) or 0
    attributes.add_modifier(who, "attack_damage", "joined:add", { op = "add", value = max(-100, min(100, add)) })
    attributes.add_modifier(who, "attack_damage", "joined:mul", { op = "mul_total", value = max(-1, min(20, mul - 1)) })
    attributes.add_modifier(who, "knockback_resistance", "joined:kb", { op = "add", value = max(0, min(1, kb)) })
end
local damage_of = entities.get_attack_damage
function entities.get_attack_damage(item, player, ...)
    local d = damage_of(item, player, ...)
    local add, mul = 0, 1
    for _, m in ipairs(attributes.modifiers(player, "attack_damage")) do
        if m.op == "add" then add = add + m.value else mul = mul * (1 + m.value) end
    end
    return max(0, (d + add) * mul)
end
if engine.push_player then
    local push = engine.push_player
    function engine.push_player(name, x, y, z, ...)
        local keep = 1 - (attributes.get(name, "knockback_resistance") or 0)
        return push(name, x * keep, y * keep, z * keep, ...)
    end
end
mcl.tooltip_lines[#mcl.tooltip_lines + 1] = function(stack, lines)
    for _, m in ipairs(attributes.item_modifiers(stack.meta)) do lines[#lines + 1] = attributes.describe_modifier(m) end
end
chat.register_command("attribute", "/attribute <name> <add|mul_base|mul_total> <value>, or clear, or list",
    "Puts an attribute modifier on the held item (creative)")

-- Respiration also clears your sight under water
local sight = 0
local function see_underwater()
    if not (underwater and underwater.set_visibility and mcl.armor and mcl.armor.slot) then return end
    local s = mcl.armor.slot(1).get()
    local level = s and enchantments.read(s.meta or "").respiration or 0
    if level ~= sight then
        sight = level
        underwater.set_visibility(48 + 20 * level, 20 + 14 * level)
    end
end

-- ---- what a weapon does and what a potion gives, in their tooltips ----
local TIER = { wooden = 0, stone = 1, iron = 2, diamond = 3, gold = 0, netherite = 4 }
local BASE = { sword = 4, axe = 3, pickaxe = 2, shovel = 1 }
mcl.tooltip_lines[#mcl.tooltip_lines + 1] = function(stack, lines)
    local tier, kind = tostring(stack.name or ""):match("^(%a+)_(%a+)$")
    if mcl.weapon_lines and mcl.weapon_lines(stack, lines) then return end          -- (1.9 says it its own way)
    if BASE[kind or ""] and TIER[tier or ""] then lines[#lines + 1] = "+" .. (BASE[kind] + TIER[tier]) .. " Attack Damage" end
    local potion = mcl.potion_line and mcl.potion_line(stack.name)
    if potion then lines[#lines + 1] = potion end
end
-- swords dig nothing in creative
for _, t in ipairs({ "wooden", "stone", "iron", "gold", "diamond" }) do
    if (engine.get_block_id(t .. "_sword") or 0) > 0 then engine.override_block(t .. "_sword", { creative_dig = false }) end
end
-- flint and steel wears from lighting TNT
local tnt_click = on_right_click_block
function on_right_click_block(x, y, z, name, held, sneaking, repeat_click, ...)
    if name == "tnt" and held == "flint_and_steel" and not repeat_click and not engine.is_creative() then
        tools.wear(hotbar.get_active_slot(), 1)
    end
    if tnt_click then return tnt_click(x, y, z, name, held, sneaking, repeat_click, ...) end
    return false
end

-- ---- regional difficulty: the longer players stay in a place, the better equipped what comes there ----
local lived, lived_t, dirty = nil, 0, 0
local function chunk_key(x, z) return floor(x / 16) .. "," .. floor(z / 16) end
local function load_lived()
    lived = {}
    for k, v in (engine.get_storage("mcl:lived") or ""):gmatch("([%-%d]+,[%-%d]+):(%d+)") do lived[k] = tonumber(v) end
end
function mcl.regional(x, z)                        -- 1 in new country, 2 after fifty hours there
    if not lived then return 1 end
    return 1 + min(1, (lived[chunk_key(x, z)] or 0) / (50 * 3600))
end
local function dwell(dt)
    lived_t = lived_t + dt
    if lived_t < 10 then return end
    if not lived then load_lived() end
    local seen = {}
    for _, p in ipairs(entities.get_players()) do
        local k = chunk_key(p.x, p.z)
        if not seen[k] then seen[k] = true; lived[k] = (lived[k] or 0) + floor(lived_t) end
    end
    lived_t, dirty = 0, dirty + 1
    if dirty >= 6 then
        dirty = 0
        local out = {}
        for k, v in pairs(lived) do if v >= 60 then out[#out + 1] = k .. ":" .. v end end
        engine.set_storage("mcl:lived", table.concat(out, " "))
    end
end

-- ---- zombies call for help, and spiders sometimes turn up with a potion in them (on a hard game) ----
local function hard() return difficulty and difficulty.get and difficulty.get() == "hard" end
local hurt_hook = on_entity_hurt
function on_entity_hurt(id, kind, damage, attacker, ...)
    if kind == "mcl:zombie" and attacker and attacker ~= "" and hard() then
        local e = entities.get(id)
        local a = e and e:is_alive() and attributes.of(e)
        if a and not e.data.reinforce then e.data.reinforce = true; a.set_base("spawn_reinforcements", random() * 0.1) end
        if a and random() < a.get("spawn_reinforcements") then
            local x, y, z = e:get_pos()
            for _ = 1, 30 do
                local ax, az = floor(x) + random(-12, 12), floor(z) + random(-12, 12)
                local ay = floor(y) + random(-3, 3)
                if engine.get_block_name(ax, ay, az) == "air" and engine.get_block_name(ax, ay + 1, az) == "air"
                   and engine.is_opaque(ax, ay - 1, az) then
                    mcl.placing = true
                    local more = entities.spawn("mcl:zombie", ax + 0.5, ay + 0.05, az + 0.5)
                    mcl.placing = nil
                    if more then mcl.hurt_by(more, attacker) end
                    break
                end
            end
        end
    end
    if hurt_hook then return hurt_hook(id, kind, damage, attacker, ...) end
end

local BOONS = { "speed", "strength", "regeneration", "invisibility" }
local spiders
local function boon_spiders()
    spiders = entities._defs and entities._defs["mcl:spider"]
    if not spiders then return end
    local step = spiders.on_step
    spiders.on_step = function(self, dt)
        local d = self.data
        if d.boon == nil then d.boon = hard() and random() < 0.1 and BOONS[random(#BOONS)] or false end
        if d.boon == "invisibility" and not self.faded then
            self.faded = true
            self:set_model("", "mcl_spider_invisible.png")                -- only its eyes
        elseif d.boon == "regeneration" then
            self.mend = (self.mend or 0) + dt
            if self.mend >= 2.5 then self.mend = 0; if self:get_health() < 16 then self:set_health(self:get_health() + 1) end end
        end
        step(self, dt)
        if d.boon == "speed" and self:path_state() == "following" then
            local vx, vy, vz = self:get_velocity()
            if vx * vx + vz * vz < 16 then self:set_velocity(vx * 1.4, vy, vz * 1.4) end
        end
    end
end
-- (a strong one's bite is worse)
local bite = entities.damage_player
function entities.damage_player(name, amount, reason, attacker, ...)
    if type(attacker) == "number" then
        local e = entities.get(attacker)
        if e and e.name == "mcl:spider" and e.data.boon == "strength" then amount = amount + 3 end
    end
    return bite(name, amount, reason, attacker, ...)
end

-- ---- the commands: /spreadplayers and /playsound ----
chat.register_command("spreadplayers", "/spreadplayers <x> <z> <apart> <range>",
    "Scatters everybody round a spot, on the ground and apart (creative)")
chat.register_command("playsound", "/playsound <name> [source] [volume] [pitch]", "Plays one of the game's sounds to you")
function mcl.world_cmd.spread(who, x, z, apart, range)
    if not mcl.player_creative(who) or not x or not z or not apart or not range then return end
    range = max(1, min(10000, range))
    apart = max(0, min(range, apart))
    local placed = {}
    for _, p in ipairs(entities.get_players()) do
        local px, pz
        for _ = 1, 40 do
            px, pz = x + (random() * 2 - 1) * range, z + (random() * 2 - 1) * range
            local clear = true
            for _, q in ipairs(placed) do if (q[1] - px) ^ 2 + (q[2] - pz) ^ 2 < apart * apart then clear = false end end
            if clear then break end
        end
        placed[#placed + 1] = { px, pz }
        -- the highest thing to stand on there, built blocks too (ground not loaded yet: the land's own height)
        local bx, bz = floor(px), floor(pz)
        local land = get_surface_height and get_surface_height(bx, bz) or floor(p.y)
        local h
        for y = min(255, max(land, floor(p.y)) + 64), land, -1 do
            local n = engine.get_block_name(bx, y, bz)
            if n and n ~= "air" and n ~= "" then h = y break end
        end
        mcl.move_player(p.name, bx + 0.5, (h or land) + 1.1, bz + 0.5)
    end
    mcl.tell(who, "say", "Spread " .. #placed .. " player(s)")
end
function mcl.game_cmd.say(text) chat.send(text, 1, 1, 0.6) end
local chat_before = on_chat_command
function on_chat_command(text, ...)
    local x, z, apart, range = text:match("^/?spreadplayers%s+(-?%d+)%s+(-?%d+)%s+(%d+)%s+(%d+)%s*$")
    if x then mcl.ask_world("spread", tonumber(x), tonumber(z), tonumber(apart), tonumber(range)) return true end
    local verb = text:match("^/?attribute%s*(.*)$")
    if verb then
        if not engine.is_creative() then return true end
        local slot, me = hotbar.get_active_slot(), engine.get_player_name()
        if verb == "list" or verb == "" then
            for _, id in ipairs({ "max_health", "speed", "attack_damage", "knockback_resistance" }) do
                chat.send(id .. " = " .. string.format("%.2f", attributes.get(me, id)), 1, 1, 0.6)
            end
            return true
        end
        if hotbar.get_slot(slot) == "" then chat.send("Hold an item first", 1, 0.5, 0.5) return true end
        if verb == "clear" then hotbar.set_slot_meta(slot, tools.with_data(hotbar.get_slot_meta(slot) or "", "attr", nil)) return true end
        local id, op, value = verb:match("^([%w_:]+)%s+([%w_]+)%s+(-?[%d%.]+)%s*$")
        if id and attributes.describe(id) and (op == "add" or op == "mul_base" or op == "mul_total") and tonumber(value) then
            hotbar.set_slot_meta(slot, attributes.with_item(hotbar.get_slot_meta(slot) or "", id, op, tonumber(value)))
        else chat.send("/attribute <name> <add|mul_base|mul_total> <value>", 1, 0.5, 0.5) end
        return true
    end
    local name, rest = text:match("^/?playsound%s+([%w_%.:]+)%s*(.*)$")
    if name then
        if not engine.is_creative() then return true end
        -- (1.9) which volume slider it goes by
        local SOURCES = { master = "master", music = "music", record = "ambient", weather = "ambient", ambient = "ambient",
            block = "effects", hostile = "effects", neutral = "effects", player = "effects", voice = "effects" }
        local source, after = rest:match("^(%a+)%s*(.*)$")
        if source and not SOURCES[source] then chat.send("Sources: master music record weather block hostile neutral player ambient voice", 1, 0.5, 0.5) return true end
        local gain, pitch = (after or rest):match("^([%d%.]*)%s*([%d%.]*)")
        if sound.exists(name) then sound.play(name, { gain = tonumber(gain) or 1, pitch = tonumber(pitch), group = SOURCES[source] })
        else chat.send("No sound called " .. name, 1, 0.5, 0.5) end
        return true
    end
    if chat_before then return chat_before(text, ...) end
    return false
end

local update_before = on_update
function on_update(dt, ...)
    if mcl.playing() then
        if not spiders then boon_spiders() end
        boosts(dt)
        see_underwater()
        if mcl.authority() then dwell(dt) end
    else lived, spiders = nil, spiders end
    if update_before then return update_before(dt, ...) end
end

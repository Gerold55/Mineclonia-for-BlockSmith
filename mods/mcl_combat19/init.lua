-- 1.9's combat: the attack cooldown, sweep attacks, the new weapon damage and shields.
local attributes = require("attributes")
local CHARGED = 0.9           -- criticals and sweeps need the swing this far recovered

-- ---- how fast each thing swings (attacks a second), and what it hits for ----
local speed_of = {}                                        -- item -> swings a second
if engine.set_attack_speed then
    engine.set_attack_speed("", 4)
    local SPEED = {
        sword   = { wooden = 1.6, stone = 1.6, iron = 1.6, golden = 1.6, gold = 1.6, diamond = 1.6, netherite = 1.6 },
        axe     = { wooden = 0.8, stone = 0.8, iron = 0.9, golden = 1.0, gold = 1.0, diamond = 1.0, netherite = 1.0 },
        pickaxe = { wooden = 1.2, stone = 1.2, iron = 1.2, gold = 1.2, diamond = 1.2, netherite = 1.2 },
        shovel  = { wooden = 1.0, stone = 1.0, iron = 1.0, gold = 1.0, diamond = 1.0, netherite = 1.0 },
        hoe     = { wooden = 1.0, stone = 2.0, iron = 3.0, gold = 1.0, diamond = 4.0, netherite = 4.0 },
    }
    for kind, speeds in pairs(SPEED) do
        for material, speed in pairs(speeds) do
            speed_of[material .. "_" .. kind] = speed
            engine.set_attack_speed(material .. "_" .. kind, speed)
        end
    end
end

-- what 1.9 adds to each tool's old damage (axes hit much harder, hoes no longer do)
local ADD = {
    wooden_axe = 4, stone_axe = 5, iron_axe = 4, gold_axe = 4, diamond_axe = 3, netherite_axe = 3,
    wooden_shovel = 1.5, stone_shovel = 1.5, iron_shovel = 1.5, gold_shovel = 1.5, diamond_shovel = 1.5, netherite_shovel = 1.5,
    stone_hoe = -1, iron_hoe = -2, diamond_hoe = -3, netherite_hoe = -4,
}
local function short(item) return (tostring(item or ""):gsub("^mcl:", "")) end
local function scale(charge) charge = math.max(0, math.min(1, charge or 1)) return 0.2 + charge * charge * 0.8 end

-- ---- sweeping ----
particles.register("mcl:sweep", { texture = "mcl_sweep.png", life = 0.18, size = 1.6, size_end = 1.8, gravity = 0, drag = 0 })
local STILL = { painting = true, item_frame = true, armor_stand = true, end_crystal = true, leash_knot = true }
local function living(e)
    local n = e.name or ""
    if n == "__item" or STILL[n:gsub("^mcl:", "")] or n:find("cart") or n:find("boat") then return false end
    local def = entities._defs and entities._defs[n]
    return def ~= nil and (def.health or def.max_health) ~= nil
end
local function sweep(player, target)
    local t = entities.get(target)
    if not t then return end
    local x, y, z = t:get_pos()
    particles.emit("mcl:sweep", { pos = { x, y + 0.9, z } })
    mcl.sound("mcl_made_sweep", { x, y + 1, z }, 0.7)
    for _, o in ipairs(entities.in_radius(x, y, z, 1.6)) do
        if o.id ~= target and living(o) then o:damage(1, player) end
    end
end

local hit = entities.get_attack_damage
function entities.get_attack_damage(item, player, id, charge, ...)
    local d = hit(item, player, id, charge, ...)
    if type(d) ~= "number" then return d end
    charge = charge or 1
    local name = short(item)
    d = d + (ADD[name] or 0)
    if id and charge >= CHARGED and name:find("_sword$") and not (criticals and criticals.falling and criticals.falling(player)) then
        sweep(player, id)
    end
    return math.max(0, d * scale(charge))
end

-- ---- shields ----
-- a shield is a thick board with an iron rim and a grip behind, not a flat picture
mcl.item("shield", "Shield", "mcl_shield.png", {
    item_model = "models/mcl_shield.geo.json", model_texture = "mcl_shield_model.png",
    item_display = {
        first_person = { scale = 1.7, translation = { 0.1, -0.58, -0.02 }, rotation = { 0, 8, -5 } },
        third_person = { scale = 1.35, translation = { 0.06, 0.24, -0.22 }, rotation = { 0, -35, -18 } },
        third_person_raised = { scale = 1.35, translation = { -0.14, 0.34, -0.32 }, rotation = { 0, 8, 90 } },
    },
})
mcl.stack_size.shield = 1
mcl.shaped("shield", 1, { "pip", "ppp", " p " }, { p = "planks", i = "iron_ingot" })
local DURABILITY = 336
local tool_max = tools.max_wear
function tools.max_wear(name) return name == "shield" and DURABILITY or tool_max(name) end

local RAISE = 0.25                     -- a shield takes a quarter of a second to come up
local holding = {}                     -- player -> { yaw, left }: who has one up (where the world runs)
function mcl.world_cmd.blocking(who, on, yaw)
    if on == "1" or on == true then
        holding[who] = { yaw = tonumber(yaw) or 0, left = 0.6 }
        attributes.add_modifier(who, "base:speed", "mcl:shield", { op = "mul_total", value = -0.6 })
    else
        holding[who] = nil
        attributes.remove_modifier(who, "base:speed", "mcl:shield")
    end
end

-- does a raised shield stop something coming from x, z? (only from in front)
function mcl.shield_blocks(who, x, z)
    local s = holding[who]
    if not s or not x then return false end
    local px, _, pz = mcl.player_pos(who)
    if not px then return false end
    local a = math.rad(s.yaw)
    return (x - px) * math.cos(a) + (z - pz) * math.sin(a) > 0
end
local function blocked(who, amount)
    mcl.tell(who, "shield_hit", amount)
    local x, y, z = mcl.player_pos(who)
    if x then mcl.sound("mcl_bows_hit_other", { x, y + 1, z }, 1.0, 0.7) end
end

local hurt = entities.damage_player
function entities.damage_player(name, amount, reason, attacker, from, ...)
    if holding[name] and mcl.authority() then
        local x, z
        if from then x, z = from.x or from[1], from.z or from[3]
        elseif type(attacker) == "number" then
            local e = entities.get(attacker)
            if e then local ex, _, ez = e:get_pos() x, z = ex, ez end
        end
        if mcl.shield_blocks(name, x, z) then
            blocked(name, amount)
            local e = type(attacker) == "number" and entities.get(attacker)
            local held = e and e.data and e.data.gear and e.data.gear.hand
            if e and (e.wields_axe or (held and held:find("_axe$"))) then                        -- (1.11)
                holding[name] = nil
                mcl.tell(name, "shield_down")
            end
            return "blocked"          -- (all of it: whoever struck leaves out what a landed blow would add)
        end
    end
    return hurt(name, amount, reason, attacker, from, ...)
end

local axe_eff = {}                       -- who -> the Efficiency on the axe in their hand (their game says)
function mcl.world_cmd.axe_eff(who, level) axe_eff[who] = math.max(0, math.min(5, tonumber(level) or 0)) end
local eff_told = 0
local before_eff = on_update
function on_update(dt, ...)
    if mcl.playing() and engine.is_in_game() then
        local item, _, meta = hotbar.get_slot(hotbar.get_active_slot())
        local level = item and item:find("_axe$") and (enchantments.read(meta or "").efficiency or 0) or 0
        if level ~= eff_told then eff_told = level; mcl.ask_world("axe_eff", level) end
    end
    if before_eff then return before_eff(dt, ...) end
end

-- other players' blows: the shield stops them too, and an axe knocks it down for five seconds
local pvp = require("pvp")
pvp.filter(function(attacker, victim, info)
    local ax, _, az = mcl.player_pos(attacker)
    if holding[victim] and mcl.shield_blocks(victim, ax, az) then
        blocked(victim, 4)
        -- (1.9) a chance: a quarter, a twentieth more for each level of Efficiency, and three quarters more on the run
        local input = engine.player_input and engine.player_input(attacker)
        local chance = 0.25 + 0.05 * (axe_eff[attacker] or 0) + ((input and input.sprint) and 0.75 or 0)
        if short(info and info.item):find("_axe$") and math.random() < chance then
            holding[victim] = nil
            mcl.tell(victim, "shield_down")
        end
        return false
    end
end)
pvp.modify(function(h, attacker, victim, info)
    local name = short(info.item)
    h.damage = math.max(0, ((h.damage or 1) + (ADD[name] or 0)) * scale(info.charge))
end)

-- the player's own side
local up, down_for, told, posed = 0, 0, 0, false
function mcl.game_cmd.shield_down()
    down_for = 5
    if hotbar.set_cooldown then hotbar.set_cooldown("shield", 5) end
    mcl.sound("default_tool_breaks", nil, 0.6, 1.4)
end
function mcl.game_cmd.shield_hit(amount)
    amount = tonumber(amount) or 0
    if engine.is_creative() or amount < 3 then return end
    local wear = math.floor(amount) + 1
    local function worn(meta)
        local used = (tonumber(tostring(meta):match("wear=(%d+)")) or 0) + wear
        local rest = tostring(meta):gsub("wear=%d+,?", ""):gsub(",$", "")
        if used >= DURABILITY then return nil end
        return "wear=" .. used .. (rest ~= "" and "," .. rest or "")
    end
    local off, count, meta = hotbar.get_offhand()
    if off == "shield" then
        local m = worn(meta)
        if m then hotbar.set_offhand("shield", 1, m) else hotbar.set_offhand("") mcl.sound("default_tool_breaks", nil, 0.8) end
        return
    end
    local slot = hotbar.get_active_slot()
    local item, _, m0 = hotbar.get_slot(slot)
    if item == "shield" then
        local m = worn(m0)
        if m then hotbar.set_slot(slot, "shield", 1, m) else hotbar.set_slot(slot, "air", 0) mcl.sound("default_tool_breaks", nil, 0.8) end
    end
end
engine.register_item_release("shield", function() end)      -- (so holding the button on it is a hold)

local CHARGES = { bow = true, fishing_rod = true }
local function have_shield()
    local item = hotbar.get_slot(hotbar.get_active_slot())
    if item == "shield" then return true, false end
    if hotbar.get_offhand() == "shield" and not CHARGES[item] then return true, true end
    return false
end
local previous_update = on_update
function on_update(dt, ...)
    if mcl.playing() then
        down_for = math.max(0, down_for - dt)
        local has, off = have_shield()
        local holds = has and down_for <= 0 and (engine.get_item_hold and engine.get_item_hold() or 0) >= RAISE
        told = told - dt
        if holds and (told <= 0 or up == 0) then
            told = 0.1
            mcl.ask_world("blocking", "1", engine.get_player_state().yaw)
        elseif not holds and up == 1 then
            mcl.ask_world("blocking", "0")
        end
        up = holds and 1 or 0
        if holds then
            posed = true
            engine.set_first_person_offset(-0.16, 0.24, 0.02, 0, 0, 0, off)
            if engine.set_held_item_raised then engine.set_held_item_raised(true, off) end
        elseif posed then
            posed = false
            if engine.set_held_item_raised then
                engine.set_held_item_raised(false)
                engine.set_held_item_raised(false, true)
            end
            engine.set_first_person_offset()
            engine.set_first_person_offset(0, 0, 0, 0, 0, 0, true)
        end
    end
    if engine.is_authority() then                  -- (someone who left, or whose game stopped saying)
        for who, s in pairs(holding) do
            s.left = s.left - dt
            if s.left <= 0 then mcl.world_cmd.blocking(who, "0") end
        end
    end
    if previous_update then return previous_update(dt, ...) end
end

-- ---- (1.9) what a weapon or a piece of armour does, under its name ----
local function number(n) return (string.format("%.1f", n):gsub("%.0$", "")) end
mcl.tooltip_lines[#mcl.tooltip_lines + 1] = function(stack, lines)
    local name = short(stack.name)
    local piece = mcl.armor.info(name)
    if piece and (piece.points or 0) > 0 then lines[#lines + 1] = "+" .. piece.points .. " Armor" end
end
-- (written where the old "+N Attack Damage" line was)
function mcl.weapon_lines(stack, lines)
    local name = short(stack.name)
    local speed = speed_of[name]
    local damage = speed and entities.get_attack_damage(stack.name, engine.get_player_name())
    if not damage then return false end
    lines[#lines + 1] = "When in main hand:"
    lines[#lines + 1] = " " .. number(speed) .. " Attack Speed"
    lines[#lines + 1] = " " .. number(damage) .. " Attack Damage"
    return true
end

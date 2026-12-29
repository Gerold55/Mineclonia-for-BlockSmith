-- Brewing (1.0): glass and water bottles, the ingredients, the brewing stand, drinkable and splash potions.
-- The effects themselves are the engine's (lualib/effects.lua); this adds the ones it lacks and the items.

local containers = require("containers")
local consumables = require("consumables")
local floor = math.floor

-- ---- effects ----
effects.register("mcl:strength", { title = "Strength", color = { 0.7, 0.16, 0.16 } })
effects.register("mcl:weakness", { title = "Weakness", color = { 0.42, 0.45, 0.42 }, harmful = true })
effects.register("mcl:fire_resistance", { title = "Fire Resistance", color = { 0.9, 0.6, 0.23 } })
effects.register("mcl:night_vision", { title = "Night Vision", color = { 0.12, 0.12, 0.63 } })          -- (1.4)
effects.register("mcl:invisibility", { title = "Invisibility", color = { 0.5, 0.51, 0.57 } })           -- (1.4)
effects.register("mcl:water_breathing", { title = "Water Breathing", color = { 0.18, 0.32, 0.6 } })        -- (1.7)

-- ---- items ----
mcl.item("glass_bottle", "Glass Bottle")
mcl.item("water_bottle", "Water Bottle")
mcl.shaped("glass_bottle", 3, { "g g", " g " }, { g = "glass" })
mcl.item("blaze_rod", "Blaze Rod")
mcl.item("blaze_powder", "Blaze Powder")
mcl.shaped("blaze_powder", 2, { "r" }, { r = "blaze_rod" })
mcl.item("spider_eye", "Spider Eye")
mcl.item("fermented_spider_eye", "Fermented Spider Eye")
mcl.shapeless("fermented_spider_eye", 1, { "spider_eye", "mushroom_brown", "sugar" })
mcl.item("ghast_tear", "Ghast Tear")
mcl.item("magma_cream", "Magma Cream")
mcl.shapeless("magma_cream", 1, { "blaze_powder", "slime_ball" })
mcl.item("glistering_melon", "Glistering Melon")
mcl.shaped("glistering_melon", 1, { "nnn", "nmn", "nnn" }, { n = "gold_nugget", m = "melon_slice" })
mcl.stack_size.water_bottle = 1
mcl.item("dragon_breath", "Dragon's Breath")

-- ---- the potions ----
-- effect = what it does; time, long, strong = seconds (long with redstone, strong = level II with glowstone)
local KINDS = {
    awkward = { title = "Awkward Potion" }, mundane = { title = "Mundane Potion" }, thick = { title = "Thick Potion" },
    healing = { title = "Potion of Healing", heal = 4, strong = 0 },
    harming = { title = "Potion of Harming", harm = 6, strong = 0 },
    regeneration = { title = "Potion of Regeneration", effect = "base:regeneration", time = 45, long = 90, strong = 22 },
    swiftness = { title = "Potion of Swiftness", effect = "base:speed", time = 180, long = 480, strong = 90, move = true },
    slowness = { title = "Potion of Slowness", effect = "base:slowness", time = 90, long = 240, move = true },
    poison = { title = "Potion of Poison", effect = "base:poison", time = 45, long = 90, strong = 21 },
    strength = { title = "Potion of Strength", effect = "mcl:strength", time = 180, long = 480, strong = 90 },
    weakness = { title = "Potion of Weakness", effect = "mcl:weakness", time = 90, long = 240 },
    fire_resistance = { title = "Potion of Fire Resistance", effect = "mcl:fire_resistance", time = 180, long = 480 },
    night_vision = { title = "Potion of Night Vision", effect = "mcl:night_vision", time = 180, long = 480 },
    invisibility = { title = "Potion of Invisibility", effect = "mcl:invisibility", time = 180, long = 480, move = true },
    water_breathing = { title = "Potion of Water Breathing", effect = "mcl:water_breathing", time = 180, long = 480 },
    leaping = { title = "Potion of Leaping", effect = "base:jump_boost", time = 180, long = 480, strong = 90, move = true },   -- (1.8)
    -- 1.9: thrown water, the potion nothing brews, and luck (only in creative)
    water = { title = "Water Bottle" },
    luck = { title = "Potion of Luck", effect = "mcl:luck", time = 300 },
    uncraftable = { title = "Uncraftable Potion" },
    -- 1.13: two effects at once (the Turtle Master), and falling like a feather
    turtle_master = { title = "Potion of the Turtle Master", effect = "base:slowness", level = 4, strong_level = 6,
                      also = { "mcl:resistance", 3, 4 }, time = 20, long = 40, strong = 20, move = true },
    slow_falling = { title = "Potion of Slow Falling", effect = "base:slow_falling", time = 90, long = 240, move = true },
}
mcl.potion_kinds = KINDS
local ORDER = { "awkward", "mundane", "thick", "healing", "harming", "regeneration", "swiftness", "slowness", "poison",
                "strength", "weakness", "fire_resistance", "night_vision", "invisibility",
                "water_breathing", "leaping", "water", "luck", "uncraftable", "turtle_master", "slow_falling" }
local FORMS = { false, true, "lingering" }          -- drunk, thrown, and (1.9) thrown leaving a cloud
effects.register("mcl:luck", { title = "Luck", color = { 0.2, 0.6, 0.0 } })
local potions = {}           -- item name -> { kind, long, strong, splash }
mcl.potions = potions

local function minutes(s) return string.format("%d:%02d", s // 60, s % 60) end
local function prefix(form) return form == "lingering" and "lingering_" or (form and "splash_" or "") end
local function item_name(kind, variant, form) return prefix(form) .. "potion_" .. kind .. (variant and "_" .. variant or "") end

for _, kind in ipairs(ORDER) do
    local k = KINDS[kind]
    for _, variant in ipairs({ false, "long", "strong" }) do
        if not variant or k[variant] then
            for _, splash in ipairs(FORMS) do
                if kind ~= "water" or splash then          -- (the bottle you drink is "water_bottle")
                    local name = item_name(kind, variant or nil, splash)
                    local title = (splash == "lingering" and "Lingering " or (splash and "Splash " or "")) .. k.title
                        .. (variant == "strong" and " II" or "")
                    if k.effect then
                        local t = k[variant or "time"]
                        title = title .. " (" .. minutes(splash == "lingering" and t // 4 or t) .. ")"
                    end
                    local image = "mcl_" .. prefix(splash) .. "potion_" .. kind .. ".png"
                    mcl.item(name, title, image)
                    mcl.stack_size[name] = 1
                    potions[name] = { kind = kind, variant = variant or nil, splash = splash and true or false,
                                      lingering = splash == "lingering" or nil }
                end
            end
        end
    end
end

do
    local list = { "water_bottle" }
    for _, kind in ipairs(ORDER) do
        for _, splash in ipairs(FORMS) do
            for _, variant in ipairs({ false, "long", "strong" }) do
                local n = item_name(kind, variant or nil, splash)
                if potions[n] then list[#list + 1] = n end
            end
        end
    end
    mcl.creative_add("Food & Drinks", list)
end

-- what a potion does to this player, in their own game; part = how much of it reached them (a splash further off)
local function apply(name, part)
    local p = potions[name]
    local k = p and KINDS[p.kind]
    if not k or not mcl.player or mcl.player.dead then return end
    local level = p.variant == "strong" and (k.strong_level or 2) or (k.level or 1)
    if k.heal then
        mcl.heal(floor(k.heal * level * part + 0.5))
    elseif k.harm then
        mcl.damage(floor(k.harm * level * part + 0.5), "You were killed by magic")
    elseif k.effect then
        local time = floor(k[p.variant or "time"] * part)
        if time < 1 then return end
        effects.apply(nil, k.effect, { level = level, duration = time, source = "potion" })
        if k.move then mcl.ask_world("potion_move", k.effect, level, time) end     -- (the world moves a guest)
        if k.also then
            effects.apply(nil, k.also[1], { level = p.variant == "strong" and k.also[3] or k.also[2], duration = time, source = "potion" })
        end
    end
end
mcl.apply_potion = apply
if mcl.unarmoured then mcl.unarmoured["You were killed by magic"] = true end

function mcl.world_cmd.potion_move(who, effect, level, time)
    if mcl.mine(who) or (effect ~= "base:speed" and effect ~= "base:slowness" and effect ~= "base:jump_boost" and effect ~= "mcl:invisibility" and effect ~= "mcl:levitation" and effect ~= "base:slow_falling") then return end
    effects.apply(who, effect, { level = math.min(6, tonumber(level) or 1), duration = math.min(600, tonumber(time) or 1) })
end
function mcl.game_cmd.splashed(name, part) apply(name, tonumber(part) or 1) end

-- fire resistance: no harm from lava and fire
local damage = mcl.damage
function mcl.damage(amount, reason, ...)
    if (reason == "You burned in lava" or reason == "You went up in flames") and effects.has(nil, "mcl:fire_resistance") then return end
    return damage(amount, reason, ...)
end

-- strength and weakness change what your blows do. They are worked out where the world runs, so a guest says what they have.
local buffs, told = {}, ""
local function bonus_now()
    return (effects.has(nil, "mcl:strength") or 0) * 3 - (effects.has(nil, "mcl:weakness") or 0) * 4
end
function mcl.world_cmd.buffs(who, bonus) buffs[who] = tonumber(bonus) or 0 end
local hit = entities.get_attack_damage
function entities.get_attack_damage(item, player, id, ...)
    local d = hit(item, player, id, ...)
    local b = mcl.mine(player) and bonus_now() or buffs[player] or 0
    return math.max(0, d + b)
end

-- night vision lifts the darkness; invisibility hides the body. Each player's own game does both.
local seeing, unseen = false, 0
local function senses()
    local playing = engine.is_in_game()
    local state = playing and effects.has(nil, "mcl:conduit_power") and engine.get_player_state and engine.get_player_state()
    local night = playing and (effects.has(nil, "mcl:night_vision") ~= nil or (state and state.head_fluid == "water") or false)
    if night ~= seeing and sky.set_min_light then seeing = night; sky.set_min_light(night and 0.85 or 0.02) end
    local gone = playing and effects.has(nil, "mcl:invisibility") ~= nil
    if engine.set_player_hidden then
        -- team mates who may still see them (mcl_scoreboard) keep the skin and are told who to hide it from;
        -- the team's option can change while the potion still works
        local seers = gone and engine.get_shared and engine.get_shared("mcl:seers:" .. engine.get_player_name()) or ""
        local state = not gone and 0 or (seers ~= "" and 2 or 1)
        if state ~= unseen then
            unseen = state
            engine.set_player_hidden(gone, state == 2)
            if mcl.ask_world then mcl.ask_world("unseen", state == 2) end
        end
    end
end

local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if engine.is_server and engine.is_server() then return end
    senses()
    if mcl.authority() or not engine.is_in_game() then told = "" return end
    local now = tostring(bonus_now())
    if now ~= told then told = now; mcl.ask_world("buffs", now) end
end

-- ---- drinking: hold right-click, like eating; the bottle comes back ----
local function mouth() local x, y, z = engine.get_player_position() return { x, y + 1.4, z } end
local function swap_bottle(slot, item, give)
    if engine.is_creative() then return end
    local name, count = hotbar.get_slot(slot)
    if name ~= item then return end
    if count <= 1 then hotbar.set_slot(slot, give, 1)
    else
        hotbar.set_slot(slot, name, count - 1)
        if mcl.give(give, 1) > 0 then local x, y, z = engine.get_player_position() engine.drop_item(give, 1, x, y + 1, z) end
    end
end
local drinks = { "water_bottle" }
for name, p in pairs(potions) do if not p.splash then drinks[#drinks + 1] = name end end
for _, name in ipairs(drinks) do
    consumables.register(name, {
        seconds = 1.6, crumbs = false,
        can_use = function() return not mcl.player.dead end,
        on_bite = function() mcl.sound("mcl_hunger_bite", mouth(), 0.3, 1.5) end,
        on_finish = function(item, slot)
            apply(item, 1)
            swap_bottle(slot, item, "glass_bottle")
            if mcl.stat then mcl.stat(nil, "used:" .. item) end
        end,
    })
end

-- ---- filling a bottle: from water, or a third of a full cauldron ----
engine.register_item_use("glass_bottle", function(pointed)
    if mcl.cauldron_use and pointed.under and mcl.cauldron_use(pointed, "glass_bottle") then return true end
    local f = pointed.fluid
    if not f or pointed.repeat_click or engine.get_block_name(f.x, f.y, f.z) ~= "water" then
        if not pointed.repeat_click then mcl.ask_world("breath") end      -- (1.9: dragon's breath, if you stand by it)
        return false
    end
    swap_bottle(hotbar.get_active_slot(), "glass_bottle", "water_bottle")
    mcl.sound("mcl_potions_bottle_fill", { f.x + 0.5, f.y + 0.8, f.z + 0.5 }, 0.8)
    engine.swing_hand()
    return true
end)

-- ---- splash potions: thrown; everyone within four blocks gets them, the less the further off ----
local UNDEAD = { ["mcl:zombie"] = true, ["mcl:skeleton"] = true, ["mcl:zombie_pigman"] = true,
                 ["mcl:wither_skeleton"] = true, ["mcl:zombie_villager"] = true, ["mcl:wither"] = true }
local function splash(name, x, y, z)
    local p = potions[name]
    local k = p and KINDS[p.kind]
    mcl.sound("mcl_potions_breaking_glass", { x, y, z }, 0.7)
    if not k then return end
    if p.lingering then                                    -- (1.9) what it held hangs in the air
        if mcl.effect_cloud then mcl.effect_cloud(x, y, z, name) end
        return
    end
    if p.kind ~= "water" then                              -- (1.11) a creeper carries it to its blast
        for _, e in ipairs(entities.in_radius(x, y, z, 4)) do if e.name == "mcl:creeper" then e.splashed = name end end
    end
    if p.kind == "water" then                              -- (1.9) puts out fires, and hurts what hates water
        for dx = -1, 1 do for dy = -1, 1 do for dz = -1, 1 do
            local bx, by, bz = math.floor(x) + dx, math.floor(y) + dy, math.floor(z) + dz
            if engine.get_block_name(bx, by, bz) == "fire" then engine.set_block(bx, by, bz, "air") end
        end end end
        for _, e in ipairs(entities.in_radius(x, y, z, 4)) do
            if mcl.put_out then mcl.put_out(e.id) end
            if e.name == "mcl:blaze" or e.name == "mcl:enderman" then e:damage(1) end
        end
        return
    end
    for _, pl in ipairs(entities.get_players()) do
        local dx, dy, dz = pl.x - x, pl.y + 0.9 - y, pl.z - z
        local d = math.sqrt(dx * dx + dy * dy + dz * dz)
        if d < 4 then mcl.tell(pl.name, "splashed", name, d < 1 and 1 or 1 - d / 4) end
    end
    -- creatures feel only the instant ones (for the undead, healing harms and harming does nothing)
    local level = p.variant == "strong" and 2 or 1
    for _, e in ipairs(entities.in_radius(x, y, z, 4)) do
        if p.kind == "weakness" then e.weak = p.variant == "long" and 240 or 90 end   -- (a zombie villager's cure)
        if p.kind == "poison" and not UNDEAD[e.name] and e.name and e.name:find("^mcl:") and mcl.poison_mob then
            mcl.poison_mob(e, level == 2 and 12 or 25)
        end
        if UNDEAD[e.name] then
            if k.heal then e:damage(k.heal * level) end
        elseif k.harm and e.name and e.name:find("^mcl:") then
            e:damage(k.harm * level)
        end
    end
end

for name, p in pairs(potions) do
    if p.splash then
        ranged.register_projectile("mcl:" .. name, {
            entity = { model = "mcl_ball.geo.json", texture = "mcl_" .. (p.lingering and "lingering_" or "splash_") .. "potion_" .. p.kind .. ".png", hitbox = { 0.25, 0.25 } },
            size = 0.12, gravity = 18, drag = 0.01, damage = 0, speed = 14, lifetime = 10,
            on_hit_entity = function(body, mob, info) if info and info.pos then splash(name, info.pos.x, info.pos.y, info.pos.z) end end,
            on_hit_player = function(body, player, info) if info and info.pos then splash(name, info.pos.x, info.pos.y, info.pos.z) end end,
            on_hit_block = function(body, pos, info) local at = info and info.pos or pos; if at then splash(name, at.x, at.y, at.z) end end,
        })
        ranged.register_throwable(name, { projectile = "mcl:" .. name, speed = 14, cooldown = 0.4, spread = 1, consume = true,
            on_shoot = function(_, shot) mcl.sound("mcl_throwing_throw", shot.pos, 0.6) end })
    end
end

-- ---- recipes: what an ingredient turns a bottle into ----
local BASE = { awkward = { glistering_melon = "healing", ghast_tear = "regeneration", magma_cream = "fire_resistance",
                           sugar = "swiftness", spider_eye = "poison", blaze_powder = "strength", golden_carrot = "night_vision",
                           pufferfish = "water_breathing", rabbit_foot = "leaping",
                           turtle_helmet = "turtle_master", phantom_membrane = "slow_falling" } }
local CORRUPT = { swiftness = "slowness", fire_resistance = "slowness", healing = "harming", poison = "harming", strength = "weakness",
                  night_vision = "invisibility", leaping = "slowness" }

local function brew(bottle, ingredient)
    if bottle == "water_bottle" then
        if ingredient == "gunpowder" then return "splash_potion_water" end
        if ingredient == "nether_wart" then return "potion_awkward" end
        if ingredient == "redstone" then return "potion_mundane" end
        if ingredient == "glowstone_dust" then return "potion_thick" end
        if ingredient == "fermented_spider_eye" then return "potion_weakness" end
        return nil
    end
    local p = potions[bottle]
    if not p then return nil end
    local k = KINDS[p.kind]
    local function named(kind, variant, splash)
        local name = item_name(kind, variant, splash)
        return potions[name] and name or item_name(kind, nil, splash)
    end
    local form = p.lingering and "lingering" or p.splash
    if ingredient == "gunpowder" then return not p.splash and item_name(p.kind, p.variant, true) or nil end
    if ingredient == "dragon_breath" then
        return p.splash and not p.lingering and item_name(p.kind, p.variant, "lingering") or nil
    end
    if p.kind == "water" or p.kind == "uncraftable" or p.kind == "luck" then return nil end
    if ingredient == "redstone" then return k.long and p.variant ~= "long" and named(p.kind, "long", form) or nil end
    if ingredient == "glowstone_dust" then return k.strong and p.variant ~= "strong" and named(p.kind, "strong", form) or nil end
    if ingredient == "fermented_spider_eye" then
        local to = CORRUPT[p.kind]
        return to and named(to, p.variant, form) or nil
    end
    local to = BASE[p.kind] and BASE[p.kind][ingredient]
    return to and item_name(to, nil, form) or nil
end
mcl.brew = brew

local INGREDIENTS = { nether_wart = true, redstone = true, glowstone_dust = true, fermented_spider_eye = true, gunpowder = true,
                      glistering_melon = true, ghast_tear = true, magma_cream = true, sugar = true, spider_eye = true, blaze_powder = true, golden_carrot = true,
                      pufferfish = true, rabbit_foot = true, dragon_breath = true, turtle_helmet = true, phantom_membrane = true }
local function is_bottle(n) return n == "water_bottle" or potions[n] ~= nil end

-- ---- the stand ----
local TIME = 20
containers.register("brewing_stand", {
    description = "Brewing Stand", lists = { bottles = 3, input = 1, fuel = 1 }, tool = "pickaxe",
    texture = "mcl_brewing_stand.png",
    props = { model = "models/mcl_brewing_stand.json", inventory_image = "mcl_brewing_stand_item.png", hardness = 0.5,
              transparent = true, cutout = true, light = 1, waterloggable = false,
              selection_box = { 0.0625, 0, 0.0625, 0.9375, 0.875, 0.9375 } },
})
mcl.shaped("brewing_stand", 1, { " r ", "ccc" }, { r = "blaze_rod", c = "cobble" })

local brewing = {}          -- "x,y,z" -> { time, ingredient }
local function key(x, y, z) return x .. "," .. y .. "," .. z end

-- one second of the stand at x, y, z
local function step(x, y, z)
    local box = containers.at(x, y, z)
    local k = key(x, y, z)
    for list, n in pairs({ bottles = 3, input = 1, fuel = 1 }) do      -- (a stand from before 1.9 has no fuel slot yet)
        if box:size(list) == 0 then box:resize(list, n) end
    end
    local ing = box:stack("input", 1)
    local any = false
    if ing then for i = 1, 3 do local b = box:stack("bottles", i); if b and brew(b, ing) then any = true end end end
    if not any then brewing[k] = nil return end
    -- (1.9) it burns blaze powder: one lasts twenty brews
    local charge = tonumber(box:get("charge")) or 0
    if charge <= 0 then
        local fuel, n = box:stack("fuel", 1)
        if fuel ~= "blaze_powder" then brewing[k] = nil return end
        if n > 1 then box:set_stack("fuel", 1, fuel, n - 1) else box:set_stack("fuel", 1) end
        charge = 20
        box:set("charge", tostring(charge))
    end
    local s = brewing[k]
    if not s or s.ingredient ~= ing then s = { time = 0, ingredient = ing }; brewing[k] = s end
    s.time = s.time + 1
    if s.time < TIME then return end
    brewing[k] = nil
    box:set("charge", tostring(charge - 1))
    for i = 1, 3 do
        local b = box:stack("bottles", i)
        local out = b and brew(b, ing)
        if out then box:set_stack("bottles", i, out, 1) end
    end
    local _, count = box:stack("input", 1)
    if count > 1 then box:set_stack("input", 1, ing, count - 1) else box:set_stack("input", 1) end
    mcl.sound("mcl_brewing_complete", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
end
engine.register_abm({ label = "brewing", nodenames = { "brewing_stand" }, interval = 1, chance = 1,
    action = function(x, y, z) step(x, y, z) end })

mcl.register_screen("brewing_stand", {
    title = "Brewing Stand", image = "mcl_gui_brewing.png", tx = 8, ty = 5, h = 166, inv_y = 84,
    lists = { bottles = 3, input = 1, fuel = 1 },
    slots = { { "input", 1, 79, 17, accept = function(n) return INGREDIENTS[n] == true end },
              { "fuel", 1, 17, 17, accept = function(n) return n == "blaze_powder" end },
              { "bottles", 1, 56, 51, accept = is_bottle }, { "bottles", 2, 79, 58, accept = is_bottle },
              { "bottles", 3, 102, 51, accept = is_bottle } },
    state = function(x, y, z)
        local s = brewing[key(x, y, z)]
        return { done = s and s.time / TIME or 0, charge = tonumber(containers.at(x, y, z):get("charge")) or 0 }
    end,
    draw = function(x0, y0, k, state)
        local charge = tonumber(state.charge) or 0               -- (the fuel left, in the groove under the bubbles)
        if charge > 0 then ui.draw_rect(x0 + 60 * k, y0 + 44 * k, 18 * k * charge / 20, 4 * k, 0.93, 0.62, 0.18, 1) end
        local done = tonumber(state.done) or 0
        if done <= 0 then return end
        ui.draw_rect(x0 + 97 * k, y0 + 16 * k, 3 * k, 28 * k * done, 0.95, 0.95, 0.95, 1)
        for i = 0, 3 do                                          -- bubbles
            local up = (ui.get_time() * 1.4 + i / 4) % 1
            ui.draw_rect(x0 + (65 + (i % 2) * 5) * k, y0 + (41 - up * 24) * k, 2 * k, 2 * k, 0.75, 0.85, 1, 1 - up)
        end
    end,
})

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if block == "brewing_stand" and not sneaking then
        if not repeat_click then containers.open(x, y, z, block) end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

-- what a potion gives, for its tooltip (1.6)
function mcl.potion_line(name)
    local p = potions[name]
    local k = p and KINDS[p.kind]
    if not k then return nil end
    local level = p.variant == "strong" and 2 or 1
    if k.heal then return "Restores " .. (k.heal * level) .. " health" end
    if p.lingering and k.effect then return (k.title:gsub("^Potion of ", "")) .. " (cloud)" end
    if k.harm then return "Deals " .. (k.harm * level) .. " damage" end
    if not k.effect then return "No Effects" end
    return (k.title:gsub("^Potion of ", "")) .. (level > 1 and " II" or "")
end

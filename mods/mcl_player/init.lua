-- Health, hunger, air, damage, death and respawning. Creative takes no damage.
local kit = require("ui_kit")

mcl.player = { hp = 20, food = 20, air = 10, dead = false }
local P = mcl.player
local body = vitals.new(P)            -- saturation, exhaustion and golden hearts (the engine's vitals library)
mcl.body = body
local world, peak, spawned
local timer = { lava = 0, drown = 0, save = 0 }
local can_sprint = true

local function save()
    mcl.save("mcl:player", string.format("%.0f %.0f %.0f %.2f %.2f %.0f", P.hp, P.food, P.dead and 1 or 0,
                                         P.saturation, P.exhaustion, P.absorption))
    if mcl.effects_text then mcl.save("mcl:effects", mcl.effects_text()) end
end

local MODES = { survival = "survival", s = "survival", creative = "creative", c = "creative",
                adventure = "adventure", a = "adventure", spectator = "spectator", sp = "spectator" }
local function set_mode(mode)
    if engine.set_game_mode(mode) and mcl.authority() then engine.set_storage("world:game_mode", mode) end
end
-- creative and spectator: nothing hurts, nothing is used up
local function untouchable() return engine.game_mode_can("invulnerable") end
local function hardcore() return engine.get_game_mode() == "hardcore" end

local function floor_of(n) return math.floor(n + 0.5) end
local show_death             -- (the world was left on the death screen)
local function enter_world()
    local kept = {}
    for word in mcl.load("mcl:player"):gmatch("%S+") do kept[#kept + 1] = tonumber(word) end
    body:reset()
    P.hp, P.food, P.air, P.dead = floor_of(kept[1] or 20), floor_of(kept[2] or 20), 10, false
    P.saturation, P.exhaustion = kept[4] or 5, kept[5] or 0
    local left_dead = kept[3] == 1 or P.hp <= 0
    if left_dead then body:reset(); P.dead = true end          -- (the death screen comes back)
    if mcl.effects_restore then mcl.effects_restore(mcl.load("mcl:effects")) end
    P.absorption = floor_of(kept[6] or 0)       -- (after the effects: clearing them drops the golden hearts)
    peak, spawned = nil, false
    if mcl.authority() then       -- (a guest's mode is the host's to say)
        local mode = engine.get_storage("world:game_mode")
        if mode ~= "hardcore" then mode = MODES[mode] or "survival" end
        -- a hardcore world whose player has died is only there to be looked at
        if mode == "hardcore" and mcl.load("mcl:hardcore_dead") == "1" then mode = "spectator" end
        engine.set_game_mode(mode)
    end
    show_death = nil
    if mcl.load("mcl:hardcore_dead") == "1" then
        P.dead = false
        mcl.ask_world("hardcore_over")
    elseif P.dead then show_death = true end
end

local function spawn_point()
    local x, y, z = mcl.load("mcl:spawn"):match("^(%S+) (%S+) (%S+)")
    if x then return tonumber(x), tonumber(y), tonumber(z) end
end

function mcl.set_spawn(x, y, z) mcl.save("mcl:spawn", x .. " " .. y .. " " .. z) end

mcl.restored[#mcl.restored + 1] = enter_world

local death_open, delete_world
local function respawn()
    body:reset()
    P.air, P.dead, peak = 10, false, nil
    local x, y, z = spawn_point()
    -- (1.16) a respawn anchor's point is in the Nether, and works while the anchor has a charge
    local anchored = mcl.load("mcl:spawn"):find(" anchor$") ~= nil
    if x and anchored then
        engine.respawn_player(x + 0.5, y + 1.1, z + 0.5, "mcl:nether")
        mcl.ask_world("anchor_respawned", x, y, z)
    elseif x then engine.respawn_player(x, y, z, "overworld") end
    save()
    mcl.ask_world("respawned")
end

-- hardcore: no way back. You may look round as a spectator, or delete the world.
local over                    -- (this death was a hardcore one)
local function game_over()
    body:reset()
    P.air, P.dead, peak = 10, false, nil
    save()
    if mcl.authority() then engine.set_game_mode("spectator") end
end

-- the death screen (lualib/death_screen.lua draws it; what it says and does is here)
local screen = require("death_screen")

-- "Sam was slain by Zombie": the line under the title, from what hurt
local TOLD = {
    ["You were squished too much"] = "was squished too much",
    ["You fell too far"] = "fell from a high place", ["You landed badly"] = "fell from a high place",
    ["You drowned"] = "drowned", ["You starved"] = "starved to death", ["You burned in lava"] = "tried to swim in lava",
    ["You went up in flames"] = "went up in flames", ["You were struck by lightning"] = "was struck by lightning",
    ["You fell out of the world"] = "fell out of the world", ["You were pricked to death"] = "was pricked to death",
    ["You were poisoned"] = "was killed by magic", ["You were killed by magic"] = "was killed by magic",
    ["You were stung to death"] = "was stung to death", ["You withered away"] = "withered away",        -- (1.13) ["You breathed the dragon's breath"] = "was killed by dragon breath",
    ["You were hurt"] = "was killed", ["You died"] = "died",
}
-- (1.5) what you were doing when it happened: who you had just been fighting, and what you fell from
local clock, foe, climbed = 0, nil, nil
local vine_heard
local ESCAPING = {
    ["You burned in lava"] = "tried to swim in lava while trying to escape %s",
    ["You went up in flames"] = "was burnt to a crisp whilst fighting %s",
    ["You were pricked to death"] = "walked into a cactus while trying to escape %s",
    ["You fell too far"] = "was doomed to fall by %s",
    ["You landed badly"] = "was doomed to fall by %s",
    ["You drowned"] = "drowned whilst trying to escape %s",
    ["You fell out of the world"] = "didn't want to live in the same world as %s",        -- (1.13)
}
local function title(t) return (t:gsub("(%a)([%w']*)", function(x, y) return x:upper() .. y end)) end
local function foe_of(reason)
    return reason:match("^An? (.-) got you$") or reason:match("^The (.-) got you$") or reason:match("^An? (.-) struck you$")
end
local function death_line(reason)
    local who = engine.get_player_name and engine.get_player_name() or "Player"
    reason = tostring(reason or "")
    local told = TOLD[reason]
    local hurting = reason:match("^You were killed while trying to hurt (.+)$")
    if ESCAPING[reason] and foe and clock - foe[2] < 5 then
        told = ESCAPING[reason]:format(title(foe[1]))
    elseif (reason == "You fell too far" or reason == "You landed badly") and climbed and clock - climbed[2] < 3 then
        told = climbed[1] == "vine" and "fell off some vines" or "fell off a ladder"
    elseif hurting then told = "was killed trying to hurt " .. title(hurting)
    end
    if not told and (reason:find("^was slain by ") or reason:find("^was shot by ") or reason:find("^was impaled by ")) then
        told = reason                                                                        -- (already worded)
    end
    if reason:find("blown up by a bed") then told = "was killed by [Intentional Game Design]" end      -- (1.13)
    if not told then
        local by = reason:match("^An? (.-) got you$") or reason:match("^The (.-) got you$")
                   or reason:match("^An? (.-) struck you$")
        local blast = reason:match("^You were blown up by an? (.+)$") or reason:match("^You were blown up by (.+)$")
                      or reason:match("^an? (.+)$")
        if reason:match("^was blown up") then                  -- (explosions word their own)
            local source = reason:match("^was blown up by an? (.+)$") or reason:match("^was blown up by (.+)$")
            told = source and "was blown up by " .. title(source) or "blew up"
        elseif by then told = "was slain by " .. title(by)
        elseif blast then told = "was blown up by " .. title(blast)
        else told = "was killed" end
    end
    return who .. " " .. told
end

local function closed(chosen)
    if delete_world then engine.quit_to_menu() return end
    if chosen == "Title Screen" or not P.dead then return end       -- (left dead: the screen is there on return)
    if over then game_over() else respawn() end
end

function death_open(reason)
    if not over and engine.get_shared("gamerule.doImmediateRespawn") == "true" then respawn() return end   -- (1.15)
    local buttons = {}
    if not over then
        buttons[1] = { label = "Respawn" }
    else
        buttons[1] = { label = "Spectate World" }
        if mcl.authority() then              -- (the world is the host's to delete; asked twice, it can't be undone)
            buttons[2] = { label = "Delete World", action = function(b)
                if b.label == "Delete World" then b.label = "Really delete?" return false end
                delete_world = engine.get_active_world()
            end }
        end
    end
    buttons[#buttons + 1] = { label = "Title Screen", action = function()
        if not delete_world then engine.quit_to_menu() end
    end }
    screen.open({ title = over and "Game Over!" or "You Died!",
        lines = { death_line(reason), "Every death is a lesson." }, buttons = buttons, on_close = closed })
end

-- armour takes 4% off per point, but not from a fall, drowning or hunger
local unarmoured = { ["You were squished too much"] = true, ["You fell too far"] = true, ["You drowned"] = true, ["You starved"] = true, ["You were poisoned"] = true }
mcl.unarmoured = unarmoured
local carry = 0        -- (health is whole hearts' halves: the fractions armour leaves are added up)
local resisted = 0                    -- what Resistance has not yet let through
-- (1.15) the game rules that turn a kind of hurt off
local RULE_OF = { ["You fell too far"] = "fallDamage", ["You landed badly"] = "fallDamage", ["You drowned"] = "drowningDamage",
    ["You burned in lava"] = "fireDamage", ["You went up in flames"] = "fireDamage", ["You discovered the floor was lava"] = "fireDamage" }
function mcl.damage(amount, reason)
    local rule = RULE_OF[reason]
    if rule and engine.get_shared("gamerule." .. rule) == "false" then return end
    if P.dead or untouchable() or (P.guard or 0) > 0 or amount <= 0 then return end      -- (guard: just changed dimension)
    if foe_of(tostring(reason)) then foe = { foe_of(tostring(reason)), clock } end     -- (even if armour takes it all)
    if mcl.armor and mcl.armor.hit and not unarmoured[reason] then mcl.armor.hit(amount, tostring(reason)) end
    if mcl.armor and not unarmoured[reason] and mcl.armor.points() > 0 then
        -- 1.9: a heavy blow gets through more of it; toughness (diamond) holds it off
        local points, tough = mcl.armor.points(), mcl.armor.toughness and mcl.armor.toughness() or 0
        local worth = math.min(20, math.max(points / 5, points - amount / (2 + tough / 4)))
        carry = carry + amount * (1 - worth / 25)
        amount = math.floor(carry)
        carry = carry - amount
        if amount <= 0 then return end
    end
    if effects.has(nil, "mcl:resistance") and reason ~= "You starved" and not tostring(reason):find("out of the world", 1, true) then
        resisted = resisted + amount * math.max(0, 1 - 0.2 * (tonumber(effects.has(nil, "mcl:resistance")) or 1))   -- a fifth a level
        amount = math.floor(resisted)
        resisted = resisted - amount
        if amount <= 0 then return end
    end
    if reason ~= "You starved" then body:exhaust(0.1) end
    local left = body:soak(math.floor(amount + 0.5))          -- golden hearts go first
    P.hp = math.max(0, P.hp - left)
    if mcl.stat then
        mcl.stat(nil, "damage_taken", math.floor(amount + 0.5))
        if P.hp <= 0 then mcl.stat(nil, "deaths") mcl.stat(nil, "death:" .. (reason or "You were hurt")) end
    end
    if mcl.sounds then
        local r = tostring(reason)
        local burnt = r:find("flames") or r:find("burn") or r:find("lava") or r:find("fire")
        mcl.sounds.play(r == "You fell too far" and "player_falling_damage" or r == "You drowned" and "mcl_made_drown"
                        or burnt and "mcl_made_burn" or "player_damage", 0.8)
    end
    if P.hp > 0 then save() return end
    for _, saves in ipairs(mcl.death_savers or {}) do       -- (1.11: a totem) fn(reason) -> true: not dead after all
        if saves(reason) then save() return end
    end
    P.dead = true
    over = hardcore()
    if over then                                    -- remembered at once, so quitting here doesn't bring you back
        mcl.save("mcl:hardcore_dead", "1")
        mcl.ask_world("hardcore_over")
    end
    mcl.close_screen()
    local x, y, z = engine.get_player_position()
    effects.clear()
    mcl.ask_world("died", x, y + 0.5, z)
    local function full(s) return (s.meta and s.meta ~= "") and (s.name .. "|" .. s.meta) or s.name end
    local keep = engine.get_shared("gamerule.keepInventory") == "true"                 -- (1.4's game rule)
    for _, s in ipairs(keep and {} or mcl.take_everything()) do engine.drop_item(full(s), s.count, x, y + 0.5, z) end
    if mcl.armor and not keep then
        for _, s in ipairs(mcl.armor.take_all()) do engine.drop_item(full(s), s.count, x, y + 0.5, z) end
    end
    save()
    mcl.save("mcl:death_reason", reason or "You were hurt")
    death_open(reason or "You were hurt")
end

function mcl.world_cmd.hardcore_over(who)
    if not mcl.mine(who) and mcl.player_mode(who) == "hardcore" then engine.set_player_mode(who, "spectator") end
end

-- (1.5) set alight by a burning zombie
function mcl.game_cmd.ablaze(seconds)
    if P.dead or (effects.has and effects.has(nil, "mcl:fire_resistance")) then return end
    if engine.is_creative() then return end
    P.fire = math.max(P.fire or 0, math.min(15, tonumber(seconds) or 4))
end

-- (1.5) creative players hit and use creatures from a block further off
local reach_set
local previous_reach = on_update
function on_update(dt, ...)
    if engine.set_entity_reach and mcl.playing() then
        local want = engine.is_creative() and 5 or 4.5
        if want ~= reach_set then reach_set = want engine.set_entity_reach(want) end
    else reach_set = nil end
    if previous_reach then return previous_reach(dt, ...) end
end

function mcl.heal(amount)
    if P.dead or P.hp >= (P.max_hp or 20) then return end
    P.hp = math.min(P.max_hp or 20, P.hp + amount)
    save()
end

-- raw chicken and rotten flesh can leave you hungry
local BAD_FOOD = { chicken = 0.3, rotten_flesh = 0.8 }

function mcl.eat(points, saturation)
    if P.food >= 20 then return false end
    body:eat(points, saturation)
    save()
    return true
end

-- drunk rather than eaten (1.15: honey): it goes down on a full stomach too
function mcl.drink_food(points, saturation)
    body:eat(points, saturation)
    save()
end

-- cookies (Beta 1.4): wheat, a cocoa bean, wheat
mcl.item("cookie", "Cookie")
mcl.shaped("cookie", 8, { "wcw" }, { w = "wheat", c = "cocoa_beans" })

-- ---- eating: hold right-click (Beta 1.8) ----
local consumables = require("consumables")
local FOOD = { bread = 5, beef = 3, cooked_beef = 8, porkchop = 3, cooked_porkchop = 8, chicken = 2, cooked_chicken = 6,
               rotten_flesh = 4, cookie = 2, melon_slice = 2, apple = 4, beetroot = 1, beetroot_soup = 6, chorus_fruit = 4, mushroom_stew = 6, golden_apple = 4, enchanted_golden_apple = 4,
               mutton = 2, cooked_mutton = 6, rabbit = 3, cooked_rabbit = 5, rabbit_stew = 10,
               fish = 2, cooked_fish = 5, salmon = 2, cooked_salmon = 6, clownfish = 1, pufferfish = 1,
               dried_kelp = 1, carrot = 3, golden_carrot = 6, potato = 1, baked_potato = 5, poisonous_potato = 2, pumpkin_pie = 8 }
-- how long each one lasts: the saturation it gives (Minecraft's numbers)
local SATURATION = { bread = 6, beef = 1.8, cooked_beef = 12.8, porkchop = 1.8, cooked_porkchop = 12.8, chicken = 1.2,
                     cooked_chicken = 7.2, rotten_flesh = 0.8, cookie = 0.4, melon_slice = 1.2, apple = 2.4,
                     beetroot = 1.2, beetroot_soup = 7.2, chorus_fruit = 2.4,
                     mushroom_stew = 7.2, golden_apple = 9.6, enchanted_golden_apple = 9.6, fish = 0.4, cooked_fish = 6, mutton = 1.2, cooked_mutton = 9.6, rabbit = 1.8, cooked_rabbit = 6, rabbit_stew = 12,
                     salmon = 0.4, cooked_salmon = 9.6, clownfish = 0.2, pufferfish = 0.2,
                     dried_kelp = 0.6, carrot = 3.6, golden_carrot = 14.4, potato = 0.6, baked_potato = 6, poisonous_potato = 1.2, pumpkin_pie = 4.8 }

local function mouth()
    local x, y, z = engine.get_player_position()
    return { x, y + 1.4, z }
end

local EXTRA, ALWAYS = {}, {}
local function eaten(name, slot, count)
    local _, _, meta = hotbar.get_slot(slot)
    if name == "golden_apple" or name == "enchanted_golden_apple" then   -- food and healing
        body:eat(FOOD[name], SATURATION[name])
        if name == "golden_apple" then             -- (1.9's numbers)
            effects.apply(nil, "base:regeneration", { level = 2, duration = 5 })
        else
            effects.apply(nil, "base:regeneration", { level = 2, duration = 20 })
            effects.apply(nil, "mcl:resistance", { duration = 300 })
            effects.apply(nil, "mcl:fire_resistance", { duration = 300 })
        end
        effects.apply(nil, "mcl:absorption", { duration = 120 })
        body:absorb(name == "golden_apple" and 4 or 16)
        save()
    elseif name == "chorus_fruit" then mcl.eat(FOOD[name], SATURATION[name])     -- (eaten full or not)
    elseif not mcl.eat(FOOD[name], SATURATION[name]) and not engine.is_creative() then return end
    mcl.sound("mcl_hunger_eat", mouth(), 0.8)
    if engine.is_creative() then count = 2 end                 -- (1.15: eaten in creative, and kept)
    local extra = EXTRA[name]
    if extra and extra.after then extra.after(name, meta) end
    if extra and extra.leaves then hotbar.set_slot(slot, extra.leaves, 1) return end
    if name == "pufferfish" then                    -- (1.7) a bad idea
        effects.apply(nil, "base:poison", { level = 4, duration = 60 })
        effects.apply(nil, "mcl:hunger", { level = 3, duration = 15 })
        effects.apply(nil, "mcl:nausea", { duration = 15 })
    end
    if name == "poisonous_potato" and math.random() < 0.6 then effects.apply(nil, "base:poison", { duration = 5 }) end
    if mcl.stat then mcl.stat(nil, "used:" .. name) end
    if BAD_FOOD[name] and math.random() < BAD_FOOD[name] then effects.apply(nil, "mcl:hunger", { duration = 30 }) end
    if name == "chorus_fruit" then mcl.ask_world("chorus_eaten") end
    if name == "mushroom_stew" or name == "rabbit_stew" or name == "beetroot_soup" then hotbar.set_slot(slot, "bowl", 1)          -- the bowl is left in your hand
    elseif count > 1 then hotbar.set_slot(slot, name, count - 1) else hotbar.set_slot(slot, "air", 0) end
end

local function edible(name)
    consumables.register(name, {
        can_use = function()                        -- a golden apple can be eaten on a full stomach
            return not P.dead and (engine.is_creative() or not untouchable()) and (engine.is_creative() or ALWAYS[name] or name == "golden_apple" or name == "enchanted_golden_apple" or name == "chorus_fruit" or P.food < 20)
        end,
        on_bite = function() mcl.sound("mcl_hunger_bite", mouth(), 0.6, 0.9 + math.random() * 0.2) end,
        on_finish = eaten,
        seconds = name == "dried_kelp" and 0.865 or nil,      -- (1.13: eaten in half the time)
        on_stop = function() can_sprint = nil end,  -- hunger decides again whether you may sprint
    })
end
for name in pairs(FOOD) do edible(name) end

-- foods other mods add: opts.always (eaten on a full stomach), opts.after(name, meta), opts.leaves (what is left in the hand)
function mcl.add_food(name, points, saturation, opts)
    FOOD[name], SATURATION[name], EXTRA[name] = points, saturation, opts
    if opts and opts.always then ALWAYS[name] = true end
    edible(name)
end

-- the pop of picking something up
if events and events.on then
    local last = 0
    events.on("before_pick_up", function()
        local now = ui and ui.get_time and ui.get_time() or os.clock()
        if now - last > 0.1 then last = now; mcl.sound("item_drop_pickup", nil, 0.5) end
    end)
end

-- mobs hurt the player through this
local previous_action = on_server_action
function on_server_action(action, a, b, ...)
    if action == "damage" then
        -- hardcore is hard: creatures hit half as hard again
        mcl.damage((tonumber(a) or 1) * (hardcore() and 1.5 or 1), b ~= "" and b or "You were hurt")
        return true
    end
    if previous_action then return previous_action(action, a, b, ...) end
    return false
end

function mcl.exhaust(amount) body:exhaust(amount) end
mcl.game_cmd.exhaust = mcl.exhaust
-- the world sees the blocks broken and the hits landed: the one who did it gets tired
if events then
    events.on("block_broken", function(e)
        if mcl.authority() and type(e.player) == "string" and e.player ~= "" then mcl.tell(e.player, "exhaust", 0.005) end
    end)
    events.on("entity_hurt", function(e)
        if mcl.authority() and type(e.attacker) == "string" and e.attacker ~= "" then mcl.tell(e.attacker, "exhaust", 0.1) end
    end)
end

local last_at
local function step(dt)
    local p = engine.get_player_state()
    if not p or P.dead then return end

    if not spawned and p.on_ground then
        spawned = true
        if not spawn_point() then mcl.set_spawn(p.x, p.y + 0.1, p.z) end
        if (engine.get_storage("mcl:world_spawn") or "") == "" then        -- what compasses point to
            engine.set_storage("mcl:world_spawn", p.x .. " " .. p.z)
        end
    end

    if last_at and (math.abs(p.x - last_at[1]) > 8 or math.abs(p.y - last_at[2]) > 8 or math.abs(p.z - last_at[3]) > 8) then
        peak = nil
    end
    last_at = { p.x, p.y, p.z }

    local at = engine.get_block_name(math.floor(p.x), math.floor(p.y + 0.1), math.floor(p.z))
    local on_ladder = at == "ladder" or at == "vine" or at == "scaffolding" or at:find("_vines") ~= nil
    if not on_ladder and at:find("trapdoor", 1, true) then            -- (1.9) an open one carries a ladder on up
        local bx, by, bz = math.floor(p.x), math.floor(p.y + 0.1), math.floor(p.z)
        if engine.get_block_name(bx, by - 1, bz) == "ladder" and mcl.trapdoor_over_ladder
           and mcl.trapdoor_over_ladder(bx, by, bz) then on_ladder = true end
    end
    if p.feet_fluid == "water" and not timer.wet and p.vy < -3 then mcl.sound("watersplash", nil, 0.6) end
    timer.wet = p.feet_fluid == "water"
    if on_ladder and not p.flying then
        -- climb by walking into it (W) or with Space; Shift holds on; otherwise slide down
        local forward = ui and ui.keys and ui.keys.W and ui.is_key_down(ui.keys.W)
        local want = (p.jumping or forward) and 2.4 or p.sneaking and (at == "scaffolding" and -2.4 or 0) or math.max(p.vy, -3)
        engine.add_player_velocity(0, want - p.vy, 0)
    end

    -- Older engine builds throw the player through the world if, while rising, the feet are a hair below a ledge
    -- (top of a ladder, a jump onto a block): step up onto that height first. Too small a hop to see.
    local top = math.ceil(p.y * 2) / 2                      -- the next block or slab height
    local rising = p.vy > 0 or (on_ladder and (p.jumping or (ui.keys and ui.is_key_down(ui.keys.W))))
    if rising and not p.flying and top > p.y and top - p.y < 0.025
        and not require("riding")._active[engine.get_player_name()] and not mcl.seats[engine.get_player_name()]
        and not engine.is_opaque(math.floor(p.x), math.floor(top + 1.79), math.floor(p.z))
        and engine.set_player_position(p.x, top + 0.001, p.z) then
        engine.add_player_velocity(0, math.max(p.vy, 0), 0)     -- (moving the player stops them)
    end

    if untouchable() then peak, P.fire = nil, nil return end

    -- fire and cactus spines
    timer.hot = (timer.hot or 0) - dt
    if timer.hot <= 0 then
        local head = engine.get_block_name(math.floor(p.x), math.floor(p.y + 1.2), math.floor(p.z))
        if at == "soul_fire" or head == "soul_fire" then             -- (1.16: soul fire burns twice as hard)
            timer.hot = 0.5; mcl.damage(2, "You went up in flames")
        elseif at == "fire" or head == "fire" then
            timer.hot = 0.5; mcl.damage(1, "You went up in flames")
        else
            for _, d in ipairs({ { 0.38, 0 }, { -0.38, 0 }, { 0, 0.38 }, { 0, -0.38 } }) do
                local x, z = math.floor(p.x + d[1]), math.floor(p.z + d[2])
                if engine.get_block_name(x, math.floor(p.y + 0.1), z) == "cactus"
                   or engine.get_block_name(x, math.floor(p.y + 1.2), z) == "cactus" then
                    timer.hot = 0.5; mcl.damage(1, "You were pricked to death") break
                end
            end
        end
    end

    clock = clock + dt
    if on_ladder then
        local here = engine.get_block_name(math.floor(p.x), math.floor(p.y + 0.2), math.floor(p.z))
        climbed = { here:find("vine") and "vine" or "ladder", clock }
        -- (1.16) vines rustle as they are climbed
        if here:find("vine") and math.abs(p.vy) > 0.5 and clock - (vine_heard or 0) > 0.45 then
            vine_heard = clock
            mcl.sound("default_grass_footstep", { p.x, p.y, p.z }, 0.5)
        end
    end

    -- falling
    local stuck = false                                     -- (1.15: sliding down the side of honey is no fall)
    if not p.on_ground and p.vy < 0 and p.vy > -1.6 then
        for _, d in ipairs({ { 0.38, 0 }, { -0.38, 0 }, { 0, 0.38 }, { 0, -0.38 } }) do
            for _, up in ipairs({ 0.1, 1.0 }) do
                if engine.get_block_name(math.floor(p.x + d[1]), math.floor(p.y + up), math.floor(p.z + d[2])) == "honey_block" then stuck = true end
            end
        end
    end
    if stuck then
        peak = p.y
        mcl.honey_slide = (mcl.honey_slide or 0) + dt
        if mcl.honey_slide > 0.5 then mcl.honey_slide = -0.5; mcl.ask_world("honey_slide", p.x, p.y, p.z) end
    elseif p.flying or on_ladder or p.feet_fluid or (mcl.in_web and mcl.in_web(p.x, p.y, p.z)) then
        peak = nil
    elseif effects.has(nil, "base:slow_falling") then       -- (1.13: a feather's fall hurts nobody)
        peak = nil
    elseif p.gliding then                                   -- (1.9) gliding gently is no fall; a steep dive still is
        peak = p.vy > -12 and p.y or math.max(peak or p.y, p.y)
    elseif p.on_ground then
        -- (1.8) a slime block takes the fall out of it, unless you land sneaking
        local i = engine.player_input and engine.player_input(engine.get_player_name())
        local slimy = engine.get_block_name(math.floor(p.x), math.floor(p.y - 0.1), math.floor(p.z)) == "slime_block"
            and not (i and i.sneak)
        local spring = effects.has(nil, "base:jump_boost") or 0            -- (1.8) a block less per level
        local under = engine.get_block_name(math.floor(p.x), math.floor(p.y - 0.1), math.floor(p.z))
        local soft = (under == "hay_bale" or under == "honey_block") and 0.2 or (mcl.is_bed and mcl.is_bed(under) and 0.5) or 1   -- (1.9; 1.12 beds)
        if peak and peak - p.y > 3.5 + spring and not slimy then mcl.damage((peak - p.y - 3 - spring) * soft, "You fell too far") end
        if peak and peak - p.y > 3 then mcl.ask_world("fall_dust", p.x, p.y, p.z, peak - p.y) end
        peak = nil
    elseif (p.vy or 0) > 0 and peak and peak - p.y > 3.5 and mcl.is_bed
        and (mcl.is_bed(engine.get_block_name(math.floor(p.x), math.floor(p.y - 0.1), math.floor(p.z)))
             or mcl.is_bed(engine.get_block_name(math.floor(p.x), math.floor(p.y - 0.6), math.floor(p.z)))) then
        mcl.damage((peak - p.y - 3) * 0.5, "You fell too far")        -- (1.12: a bed softens it, and throws you back up)
        peak = p.y
    elseif spawned then
        peak = math.max(peak or p.y, p.y)
    end

    if p.feet_fluid == "lava" or p.head_fluid == "lava" then
        timer.lava = timer.lava - dt
        if timer.lava <= 0 then timer.lava = 0.5; mcl.damage(4, "You burned in lava") end
    else timer.lava = 0 end

    -- (1.2) on fire: it goes on burning after you step out, until water or rain puts it out
    local in_lava = p.feet_fluid == "lava" or p.head_fluid == "lava"
    local head_in = engine.get_block_name(math.floor(p.x), math.floor(p.y + 1.2), math.floor(p.z))
    local in_fire = at == "fire" or at == "soul_fire" or head_in == "fire" or head_in == "soul_fire"
    if in_lava then P.fire = 15 elseif in_fire then P.fire = math.max(P.fire or 0, 8) end
    if P.fire and tostring(at):match("^cauldron_%d$") then
        P.fire = nil
        mcl.ask_world("douse", math.floor(p.x), math.floor(p.y + 0.2), math.floor(p.z))
    end
    if P.fire then
        if (p.feet_fluid and not in_lava) or (mcl.raining_at and mcl.raining_at(p.x, p.y + 1, p.z)) or P.dead then
            P.fire = nil
        else
            P.fire = P.fire > dt and P.fire - dt or nil
            timer.burn = (timer.burn or 1) - dt
            if timer.burn <= 0 then
                timer.burn = 1
                if not (in_lava or in_fire) then mcl.damage(1, "You went up in flames") end
            end
            timer.flames = (timer.flames or 0) - dt
            if timer.flames <= 0 then timer.flames = 0.25; mcl.ask_world("burning") end
        end
    end

    if p.head_fluid == "water" and not effects.has(nil, "mcl:water_breathing") and not effects.has(nil, "mcl:conduit_power") then
        timer.drown = timer.drown + dt
        if timer.drown >= 1.5 then
            timer.drown = 0
            if P.air > 0 then P.air = P.air - 1 else mcl.damage(2, "You drowned") end
        end
    else                                        -- (1.13: the air comes back a bubble at a time, not all at once)
        timer.drown = 0
        if P.air < 10 then
            timer.gasp = (timer.gasp or 0) + dt
            while timer.gasp >= 0.375 and P.air < 10 do timer.gasp, P.air = timer.gasp - 0.375, P.air + 1 end
        else timer.gasp = 0 end
    end

    -- moving about is tiring: sprinting and jumping most, standing still not at all
    local was = timer.was
    if was and not p.flying and not mcl.seats[engine.get_player_name()] then
        local far = math.sqrt((p.x - was[1]) ^ 2 + (p.z - was[2]) ^ 2)
        if far < 3 then
            if p.feet_fluid == "water" then body:exhaust(0.01 * far)
            elseif p.sprinting then body:exhaust(0.1 * far) end
        end
        if was[3] and not p.on_ground and p.vy > 3 and not on_ladder and not p.feet_fluid then
            body:exhaust(p.sprinting and 0.2 or 0.05)
        end
    end
    timer.was = { p.x, p.z, p.on_ground }

    -- on Peaceful hunger comes back and wounds close by themselves
    if difficulty.peaceful() then
        timer.calm = (timer.calm or 0) + dt
        if timer.calm >= 1 then
            timer.calm = 0
            body:eat(1, 1)
            if P.hp < (P.max_hp or 20) then P.hp = P.hp + 1 end
        end
    end

    -- healing from a full stomach; starving stops at half health on Easy, half a heart on Normal, and kills on Hard
    local level = difficulty.get()
    body:tick(dt, {
        starve_floor = (hardcore() or level == "hard") and 0 or level == "easy" and 10 or 1,
        starve = function(n) mcl.damage(n, "You starved") end,
        natural = engine.get_shared("gamerule.naturalRegeneration") ~= "false",
    })

    local sprint_ok = P.food > 6 and not (mcl.blinded and mcl.blinded())      -- (1.11 mansions: no running blind)
    if sprint_ok ~= can_sprint then
        can_sprint = sprint_ok
        engine.set_player_controls{ sprint = sprint_ok }
    end

    timer.save = timer.save + dt
    if timer.save > 5 then timer.save = 0; save() end
end

local previous_update = on_update
function on_update(dt, ...)
    local w = engine.get_active_world and engine.get_active_world()
    if engine.is_in_game() and w then
        if w ~= world then world = w; enter_world() end
        if not (engine.is_paused and engine.is_paused()) then step(math.min(dt, 0.1)) end
    else
        world = nil
    end
    if previous_update then return previous_update(dt, ...) end
end

-- ---- HUD ----
local ICONS = "mcl_icons.png"
local function icon(u, v, x, y, size)
    ui.draw_image(ICONS, x, y, size, size, u / 256, v / 256, (u + 9) / 256, (v + 9) / 256)
end

-- where each picture is on the icon sheet; poisoned, withered, golden and hungry ones included
local SPRITES = {
    image = ICONS, sheet = 256, size = 9,
    heart = { empty = { 16, 0 }, blink = { 25, 0 }, full = { 52, 0 }, half = { 61, 0 }, flash_full = { 70, 0 }, flash_half = { 79, 0 },
              variants = { poison = { full = { 88, 0 }, half = { 97, 0 }, flash_full = { 106, 0 }, flash_half = { 115, 0 } },
                           wither = { full = { 124, 0 }, half = { 133, 0 }, flash_full = { 142, 0 }, flash_half = { 151, 0 } } } },
    absorb = { full = { 160, 0 }, half = { 169, 0 } },
    food = { empty = { 16, 27 }, full = { 52, 27 }, half = { 61, 27 },
             variants = { hunger = { empty = { 133, 27 }, full = { 88, 27 }, half = { 97, 27 } } } },
}

local had_air, popped = 10, 0
local previous_hud = render_hud
function render_hud(W, H, ...)
    if previous_hud then previous_hud(W, H, ...) end
    if untouchable() then return end
    if P.air < had_air then popped = ui.get_time() end
    had_air = P.air
    local hx, hy, hw = hotbar.get_rect(W, H)
    local s = math.max(14, math.floor(hw / 24))
    local bar = math.max(5, math.floor(hw * 5 / 182))        -- the experience bar, between the hotbar and the hearts
    local px = hw / 182                                      -- one pixel of the hotbar's picture, on screen
    local by = math.floor(hy - bar - 3 * px)                 -- clear of the hotbar and its selection frame
    local mount = mcl.mount_hud
    if mount and mount.saddled then                          -- (1.6) the jump gauge takes the experience bar's place
        ui.draw_image(ICONS, hx, by, hw, bar, 0, 84 / 256, 182 / 256, 89 / 256)
        if mount.charge > 0 then ui.draw_image(ICONS, hx, by, hw * mount.charge, bar, 0, 89 / 256, 182 * mount.charge / 256, 94 / 256) end
    else
        experience.draw_bar(hx, by, hw, bar, { image = ICONS,
            empty = { 0, 64 / 256, 182 / 256, 69 / 256 }, full = { 0, 69 / 256, 182 / 256, 74 / 256 } })
    end
    local y = math.floor(by - s - 2 * px)                    -- hearts and hunger sit above the bar
    local armor = mcl.armor and mcl.armor.points() or 0       -- (no bar until something is worn)
    local over = y - s - 2 - body:extra_height(s)             -- (armour goes above any golden hearts)
    for i = 0, 9 do
        if armor > 0 then
            icon(armor >= i * 2 + 2 and 34 or armor == i * 2 + 1 and 25 or 16, 9, hx + i * s, over, s)
        end
        local fx = hx + hw - (i + 1) * s
        if P.air < 10 and i < P.air then icon(16, 18, fx, y - s - 2, s)
        elseif P.air < 10 and i == P.air and ui.get_time() - popped < 0.25 then icon(25, 18, fx, y - s - 2, s) end   -- popping
    end
    body:draw_hearts(hx, y, s, { sprites = SPRITES,
        row = hardcore() and 45 or 0,                        -- (hardcore hearts look different)
        variant = effects.has(nil, "mcl:wither") and "wither" or effects.has(nil, "base:poison") and "poison" or nil,
        wave = effects.has(nil, "base:regeneration") ~= nil })
    if mount then                                            -- (1.6) your mount's health where the hunger was
        for i = 0, math.ceil(mount.max / 2) - 1 do
            local fx, fy = hx + hw - (i % 10 + 1) * s, y - math.floor(i / 10) * (s + 1)
            icon(52, 9, fx, fy, s)
            if mount.hp >= i * 2 + 2 then icon(88, 9, fx, fy, s) elseif mount.hp == i * 2 + 1 then icon(97, 9, fx, fy, s) end
        end
    else
        body:draw_food(hx + hw, y, s, { sprites = SPRITES, variant = effects.has(nil, "mcl:hunger") and "hunger" or nil })
    end
end

-- ---- commands ----
chat.register_command("gamemode", "/gamemode survival|creative|adventure|spectator", "Changes your game mode")
local previous_chat = on_chat_command
function on_chat_command(text, ...)
    local mode = text:match("^/?gamemode%s+(%a+)%s*$") or text:match("^/?gm%s+(%a+)%s*$")     -- (with a name: the engine's)
    if mode then
        local say = function(line) chat.send(line, 1, 1, 0.6) end
        if hardcore() or (mcl.authority() and engine.get_storage("world:game_mode") == "hardcore") then
            say("A hardcore world's game mode can't be changed")
        elseif not MODES[mode] then say("Usage: /gamemode survival|creative|adventure|spectator")
        else set_mode(MODES[mode]) end
        return true
    end
    if previous_chat then return previous_chat(text, ...) end
    return false
end

-- Adventure: hands only. Doors, levers, chests and the rest work; hoes, shovels and the like do nothing.
local wrapped
local function wrap_clicks()
    wrapped = true
    local click = on_right_click_block
    if not click then return end
    function on_right_click_block(x, y, z, block, held, ...)
        if engine.get_game_mode() == "adventure" then held = "air" end
        return click(x, y, z, block, held, ...)
    end
end
local previous_frame = on_update
function on_update(dt, ...)
    if not wrapped and mcl.playing() then wrap_clicks() end
    if show_death and engine.is_in_game() then
        show_death, over = nil, false
        local why = mcl.load("mcl:death_reason")
        death_open(why ~= "" and why or "You died")
    end
    if delete_world and not engine.is_in_game() then         -- (the world has been closed: now it can go)
        engine.delete_world(delete_world)
        delete_world = nil
    end
    if previous_frame then return previous_frame(dt, ...) end
end

-- Nothing is picked up while dead, so what you carried stays where you fell
local previous_pickup = can_pick_up_item
function can_pick_up_item(item, count)
    if P.dead then return false end
    if previous_pickup then return previous_pickup(item, count) end
    return true
end

-- ---- the player's body: the classic blocky figure wearing Pixel Perfection's skin ----
-- Seen in third person (F5), in the inventory and, as your arm, in first person.
-- A skin the player picks on the Skins screen replaces the picture.
local MODEL, SKIN = "models/mcl_player.geo.json", "mcl_player_skin.png"

-- The model has both Steve's 4-wide arms and Alex's 3-wide ones; the ones not wanted are put far out of sight.
-- A skin called "Alex", or any whose name ends in "_slim", has the slim ones.
function mcl.slim_skin(name)
    name = tostring(name or ""):lower()
    return name == "alex" or name:sub(-5) == "_slim"
end
function mcl.set_arms(model, slim)
    for _, side in ipairs({ "arm_right", "arm_left" }) do
        local wide, thin = model:get_bone(side .. "_wide"), model:get_bone(side .. "_slim")
        -- (hidden, not just moved away: the first-person arm is drawn at rest, which would bring both back)
        if wide then wide:set_visible(not slim) end
        if thin then thin:set_visible(slim) end
    end
end
local function own_slim() return mcl.slim_skin(engine.get_skin and engine.get_skin()) end

local function load_body()
    local ok, m = pcall(engine.load_model, MODEL, SKIN)
    if ok and m and (not m.is_loaded or m:is_loaded()) then mcl.set_arms(m, false); return m end
    print("[mcl_player] the player model did not load")
end

g_PlayerModelFile = MODEL
g_PlayerSkinPath = engine.find_texture(SKIN)
g_PlayerModel = load_body()
if g_PlayerModel then mcl.set_arms(g_PlayerModel, own_slim()) end

-- whose arms are slim is told round, so everyone sees everyone as they chose
local slim_players, arms_wait = {}, 0
function mcl.world_cmd.arms(who, slim)
    slim = slim == true or nil
    if slim_players[who] ~= slim then slim_players[who] = slim end
    for name in pairs(slim_players) do mcl.tell(who, "arms", name, true) end     -- and this one hears of the rest
    mcl.tell_all("arms", who, slim == true)
end
function mcl.game_cmd.arms(name, slim) slim_players[name] = slim or nil end

-- the Skins screen's turning figure wears the arms of the skin it is showing
if ui.draw_player_preview and not ui.mcl_arms then
    local preview = ui.draw_player_preview
    ui.mcl_arms = true
    ui.draw_player_preview = function(x, y, w, h, yaw, skin, ...)
        if g_PlayerModel and mcl.set_arms then mcl.set_arms(g_PlayerModel, mcl.slim_skin(skin or engine.get_skin())) end
        return preview(x, y, w, h, yaw, skin, ...)
    end
end
if engine.set_first_person_arm then engine.set_first_person_arm({ right = "arm_right", left = "arm_left" }) end

local function turn(model, bone, x, y, z)
    local b = model:get_bone(bone)
    if b then b:set_rotation(x, y or 0, z or 0) end
end

-- arms and legs swing as you walk; "amount" eases in and out so they don't snap
local function pose(model, state, dt, speed, pitch, swing)
    local want = math.min(1, speed / 4.3)
    state.amount = state.amount + (want - state.amount) * math.min(1, dt * 10)
    state.phase = state.phase + dt * (4 + 4 * math.min(1.4, speed / 4.3))
    state.time = state.time + dt
    local s = math.sin(state.phase) * 45 * state.amount
    local sway = math.sin(state.time * 1.6) * 2 + 2                -- arms drift a little when standing
    local hit = swing and math.sin(swing * math.pi) * 80 or 0      -- digging and hitting
    turn(model, "leg_right", s)
    turn(model, "leg_left", -s)
    turn(model, "arm_right", -s - hit, 0, sway)
    turn(model, "arm_left", s, 0, -sway)
    turn(model, "head", -math.max(-80, math.min(80, pitch or 0)))
end

-- both arms raised along the look while a bow is drawn
local function aim(model, pitch)
    local up = -90 - math.max(-80, math.min(80, pitch or 0))
    turn(model, "arm_right", up, -5, 0)
    turn(model, "arm_left", up, 30, 0)
end

-- ---- sitting in a boat or minecart ----
-- How far the body drops so the hips rest on the seat (blocks), and one stroke of the oars (seconds, the same
-- as the boat's "row" animation).
local SEAT_DROP, STROKE = -0.5, 1.2
-- a minecart is short: sit this far back (blocks) so the legs stay inside it
local CART_BACK = 0.3
local riding = require("riding")

-- Only the game that runs the world knows who is riding what: it tells the others.
local seats = {}          -- player -> { name = entity kind, stroke, yaw = the way it points, look = the way they face }
mcl.seats = seats
function mcl.game_cmd.seat(who, kind, stroke, heading, look)
    if kind == "" then seats[who] = nil return end
    seats[who] = { name = kind, stroke = stroke, yaw = heading, look = look,
                   get_yaw = function() return heading end }
end

local told, seat_timer = {}, 0
local function step5(a) return math.floor(a / 5 + 0.5) * 5 end
local function tell_seats()
    local now = {}
    for who, v in pairs(riding._active or {}) do
        if v:is_alive() and v.rider then
            local look = 0
            if mcl.mine(who) then look = engine.get_player_look()
            else local i = engine.player_input(who) look = i and i.yaw or 0 end
            now[who] = { v.name, v.stroke or "", step5(v.name == "mcl:boat" and v.yaw or v:get_yaw() or 0), step5(look) }
        end
    end
    for who, t in pairs(now) do
        local key = table.concat(t, ",")
        if told[who] ~= key then told[who] = key; mcl.tell_all("seat", who, t[1], t[2], t[3], t[4]) end
    end
    for who in pairs(told) do
        if not now[who] then told[who] = nil; mcl.tell_all("seat", who, "", "", 0, 0) end
    end
end
local previous_seat_update = on_update
function on_update(dt, ...)
    seat_timer = seat_timer + (dt or 0)
    if seat_timer >= 0.1 and mcl.playing() and mcl.authority() then seat_timer = 0; tell_seats() end
    if previous_seat_update then return previous_seat_update(dt, ...) end
end

local function vehicle()
    if not mcl.authority() then return seats[engine.get_player_name()] end
    local v = riding._active and riding._active[engine.get_player_name()]
    if v and v:is_alive() and v.rider then return v end
end

mcl.vehicle = vehicle          -- what this player is riding, if anything (the statistics count the distance)

local function sit(model, v, state, dt, pitch, yaw)
    local boat, pig = v.name == "mcl:boat", v.name == "mcl:pig"
    local horse = v.name == "mcl:horse" or v.name == "mcl:donkey" or v.name == "mcl:mule" or v.name:find("_horse$") ~= nil
    yaw = yaw or engine.get_player_look()
    local heading = boat and v.yaw or v:get_yaw() or yaw
    if not boat and not pig and not horse then         -- track runs both ways: sit facing the end you are looking towards
        if math.abs((yaw - heading + 180) % 360 - 180) > 90 then heading = heading + 180 end
    end
    local turned = (yaw - heading + 180) % 360 - 180      -- how far the head is turned from the body
    local head = math.max(-85, math.min(85, turned))

    local root = model:get_bone("root")
    if root then
        local back, a = (boat or pig or horse) and 0 or CART_BACK, math.rad(turned)     -- behind the way the body faces
        root:set_position(-back * math.sin(a), SEAT_DROP, back * math.cos(a))
        root:set_rotation(0, -turned, 0)                  -- the body stays facing the way the vehicle does
    end
    turn(model, "head", -math.max(-80, math.min(80, pitch or 0)), head, 0)
    local spread = horse and 38 or pig and 34 or 12                    -- astride an animal
    turn(model, "leg_right", (pig or horse) and -68 or -84, spread, 0)
    turn(model, "leg_left", (pig or horse) and -68 or -84, -spread, 0)

    if boat and v.stroke and v.stroke ~= "idle" then
        state.row = (state.row or 0) + dt
        local a = state.row / STROKE * 2 * math.pi
        -- reach forward, pull back, lift and go again
        local x, out = -58 - 28 * math.cos(a), 6 + 6 * math.sin(a)
        local right = v.stroke == "row" or v.stroke == "row_right"
        local left = v.stroke == "row" or v.stroke == "row_left"
        turn(model, "arm_right", right and x or -40, 0, right and out or 6)
        turn(model, "arm_left", left and x or -40, 0, left and -out or -6)
    else
        state.row = 0
        local x = boat and -40 or (pig or horse) and -35 or -72      -- hands on the oars, the saddle, or above the cart's rim
        turn(model, "arm_right", x, 0, 6)
        turn(model, "arm_left", x, 0, -6)
    end
end

local function stand(model)
    local root = model:get_bone("root")
    if root then root:set_position(0, 0, 0); root:set_rotation(0, 0, 0) end
    turn(model, "leg_right", 0); turn(model, "leg_left", 0)
end

-- (1.13) sprint-swimming: the whole body lies flat, tipped the way the swimmer looks; arms stroke, legs kick
local swimmers = {}                              -- name -> the pitch they swim at
local function swim(model, state, dt, pitch)
    state.swim = (state.swim or 0) + dt
    local down = math.max(-80, math.min(80, pitch or 0))
    local tip = 90 - down * 0.9                  -- 90: flat; looking down tips the head under further
    local a = math.rad(tip)
    local root = model:get_bone("root")
    if root then                                 -- turned about the middle of the body, not the feet
        root:set_position(0, 0.35 - 0.9 * math.cos(a), 0.9 * math.sin(a))
        root:set_rotation(-tip, 0, 0)
    end
    local kick = math.sin(state.swim * 9) * 22
    turn(model, "leg_right", kick)
    turn(model, "leg_left", -kick)
    local s = (state.swim * 0.75) % 1            -- one stroke: reach ahead, sweep out and back
    local reach = 180 - 150 * math.sin(s * math.pi)
    local out = 70 * math.sin(s * math.pi)
    turn(model, "arm_right", reach, 0, out)
    turn(model, "arm_left", reach, 0, -out)
    turn(model, "head", math.min(80, tip * 0.8))
end

local mine = { amount = 0, phase = 0, time = 0 }
local told_swim, told_pitch = false, 0
local function own_swim()                        -- tell the world when this player starts, stops or turns
    local st = engine.get_player_state and engine.get_player_state()
    local on = st and st.swimming and true or false
    local _, pitch = engine.get_player_look()
    if on ~= told_swim or (on and math.abs((pitch or 0) - told_pitch) > 8) then
        told_swim, told_pitch = on, pitch or 0
        mcl.ask_world("swim_pose", on, told_pitch)
    end
    return on
end
local before_swim = on_update
function on_update(dt, ...)
    if engine.is_in_game and engine.is_in_game() and engine.get_player_state then own_swim() end
    if before_swim then return before_swim(dt, ...) end
end
function mcl.world_cmd.swim_pose(who, on, pitch)
    mcl.tell_all("swim_pose", who, on == true, math.max(-90, math.min(90, tonumber(pitch) or 0)))
end
function mcl.game_cmd.swim_pose(name, on, pitch) swimmers[name] = on and (pitch or 0) or nil end

function update_player_animation(dt, is_moving, pitch)
    if not g_PlayerModel then return end
    local slim = own_slim()
    mcl.set_arms(g_PlayerModel, slim)
    arms_wait = arms_wait - dt
    if arms_wait <= 0 or slim ~= (slim_players[engine.get_player_name()] == true) then
        arms_wait = 3
        slim_players[engine.get_player_name()] = slim or nil
        mcl.ask_world("arms", slim)
    end
    local swing = engine.get_swing and engine.get_swing()
    if type(swing) ~= "number" or swing <= 0 or swing >= 1 then swing = nil end
    local v = vehicle()
    if v then
        mine.sitting, mine.amount = true, 0
        sit(g_PlayerModel, v, mine, dt, pitch)
        return
    end
    if mine.sitting then mine.sitting = nil; stand(g_PlayerModel) end
    local st = engine.get_player_state and engine.get_player_state()
    if st and st.swimming then
        mine.swimming = true
        swim(g_PlayerModel, mine, dt, pitch)
        return
    end
    if mine.swimming then mine.swimming = nil; stand(g_PlayerModel) end
    pose(g_PlayerModel, mine, dt, is_moving and 4.3 or 0, pitch, swing)
    if ranged and ranged.bows and hotbar and (engine.get_item_hold and engine.get_item_hold() or 0) > 0
       and ranged.bows[hotbar.get_slot(hotbar.get_active_slot())] then aim(g_PlayerModel, pitch) end
    -- (1.2.1) seen from outside, the head follows a turn a moment late, so its side shows
    local look = engine.get_player_look()
    local third = engine.get_camera_mode and engine.get_camera_mode() ~= "first"
    if not third or not mine.head then mine.head = look end
    local behind = (mine.head - look + 180) % 360 - 180
    behind = math.max(-60, math.min(60, behind)) * math.exp(-10 * math.min(dt, 0.1))
    mine.head = look + behind
    if third then turn(g_PlayerModel, "head", -math.max(-80, math.min(80, pitch or 0)), behind, 0) end
end

-- other players in multiplayer
local others, states = nil, {}
function get_remote_player_model()
    others = others or load_body()
    return others
end
function update_remote_player_animation(model, info)
    local id = info.id or 0
    states[id] = states[id] or { amount = 0, phase = 0, time = 0 }
    local v = info.name and seats[info.name]
    mcl.set_arms(model, slim_players[info.name] == true)
    if v then
        states[id].amount = 0
        sit(model, v, states[id], info.dt or 0, 0, v.look)
        return
    end
    stand(model)
    if swimmers[info.name] then swim(model, states[id], info.dt or 0, swimmers[info.name]) return end
    pose(model, states[id], info.dt or 0, info.speed or 0, 0)
    if (info.draw or 0) > 0 and ranged and ranged.bows[info.held] then aim(model, 0) end
end

-- (1.9) a jump clears a block and a quarter: each player's game asks the world, once a world
function mcl.world_cmd.jump_height(who)
    attributes.add_modifier(who, "base:jump", "mcl:jump_height", { op = "mul_base", value = 0.052 })
end
local asked_for
local before_jump = on_update
function on_update(dt, ...)
    local w = engine.is_in_game and engine.is_in_game() and engine.get_active_world and engine.get_active_world()
    if w and w ~= asked_for and mcl.playing() then asked_for = w; mcl.ask_world("jump_height")
    elseif not w then asked_for = nil end
    if before_jump then return before_jump(dt, ...) end
end

-- (1.9) nothing hurts for a moment after going to another dimension
events.on("dimension_change", function() P.guard = 3 end)
events.on("update", function(e) if P.guard then P.guard = P.guard > (e.dt or 0) and P.guard - (e.dt or 0) or nil end end)

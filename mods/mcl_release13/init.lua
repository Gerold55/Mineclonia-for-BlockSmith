-- The smaller changes that came with 1.3.
local containers = require("containers")
local furnaces = require("furnaces")
local random = math.random

mcl.stack_size.bucket, mcl.stack_size.oak_sign = 16, 16

for _, kind in ipairs({ "pickaxe", "axe", "shovel", "sword", "hoe" }) do       -- wooden tools burn
    furnaces.register_fuel("wooden_" .. kind, 10)
end

-- ---- experience from furnaces: when what was smelted is taken out ----
local XP = { iron_ingot = 0.7, gold_ingot = 1, diamond = 1, redstone = 0.7, lapis_lazuli = 0.2, coal = 0.1, emerald = 1,
             glass = 0.1, stone = 0.1, brick = 0.3, charcoal = 0.15, green_dye = 0.2, nether_brick_item = 0.1,
             cooked_beef = 0.35, cooked_porkchop = 0.35, cooked_chicken = 0.35, cooked_fish = 0.35, cooked_salmon = 0.35 }
local waiting = {}          -- "x,y,z" -> { x, y, z, points, count = in the output slot }
if furnaces.on_smelt then
    furnaces.on_smelt(function(x, y, z, _, output, n)
        local key = x .. "," .. y .. "," .. z
        local w = waiting[key] or { x, y, z, points = 0, count = 0 }
        local _, have = containers.at(x, y, z):stack("output", 1)
        w.points, w.count = w.points + (XP[output] or 0.1) * n, have or n
        waiting[key] = w
    end)
end

local since = 0
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not (mcl.playing() and mcl.authority()) then waiting = {} return end
    since = since + (dt or 0)
    if since < 0.25 then return end
    since = 0
    for key, w in pairs(waiting) do
        local name = engine.get_block_name(w[1], w[2], w[3])
        if not (name:find("furnace") or name:find("smoker")) then
            -- (1.16: broken with things still to be paid for: the experience comes out of it)
            local points = math.floor(w.points) + (random() < w.points % 1 and 1 or 0)
            if points > 0 then experience.drop(w[1] + 0.5, w[2] + 0.5, w[3] + 0.5, points) end
            waiting[key] = nil
        else
            local _, have = containers.at(w[1], w[2], w[3]):stack("output", 1)
            have = have or 0
            if have < w.count then                                   -- some was taken: pay for that much
                local due = w.points * (w.count - have) / w.count
                local points = math.floor(due) + (random() < due % 1 and 1 or 0)
                if points > 0 then experience.drop(w[1] + 0.5, w[2] + 1.1, w[3] + 0.5, points) end
                w.points, w.count = w.points - due, have
                if have == 0 then waiting[key] = nil end
            end
        end
    end
end

-- ...and from breaking a monster spawner
events.on("block_broken", function(e)
    if e.block == "spawner" and engine.is_authority() and not mcl.player_creative(e.player) then
        experience.drop(e.x + 0.5, e.y + 0.3, e.z + 0.5, random(15, 43))
    end
end)

-- ---- cauldrons fill slowly in the rain ----
local NEXT = { cauldron = "cauldron_1", cauldron_1 = "cauldron_2", cauldron_2 = "cauldron_3" }
engine.register_abm({ label = "rain fills cauldrons", nodenames = { "cauldron", "cauldron_1", "cauldron_2" },
    interval = 10, chance = 6, action = function(x, y, z)
        local name = engine.get_block_name(x, y, z)
        if NEXT[name] and mcl.raining_at(x, y + 1, z) then engine.set_block(x, y, z, NEXT[name]) end
    end })

-- ---- a portal in the Overworld now and then lets a zombie pigman through ----
engine.register_abm({ label = "portals leak", nodenames = { "nether_portal" }, interval = 15, chance = 300,
    action = function(x, y, z)
        if (mcl.in_nether and mcl.in_nether()) or difficulty.peaceful() then return end
        if random() > (difficulty.get() == "hard" and 1 or difficulty.get() == "normal" and 0.66 or 0.33) then return end
        if engine.get_block_name(x, y - 1, z) ~= "obsidian" then return end            -- (stand on the frame's floor)
        entities.spawn("mcl:zombie_pigman", x + 0.5, y, z + 0.5)
    end })

-- ---- commands ----
if chat and chat.register_command and events and events.on then
    chat.register_command("seed", "/seed", "Shows the world's seed")
    chat.register_command("toggledownfall", "/toggledownfall", "Starts or stops the rain")
    events.on("chat_command", function(e)
        local word = tostring(e and e.text or ""):gsub("^/", ""):match("^(%S+)")
        if word ~= "seed" and word ~= "toggledownfall" then return end
        if e.handle then e:handle() end
        local say = e.reply or function(t) chat.send(t, 1, 1, 0.6) end
        if word == "seed" then say("Seed: " .. tostring(mapgen_seed())) return end
        if not mcl.authority() and not engine.is_creative() then say("Only the host, or someone in creative, can change the weather") return end
        mcl.ask_world("weather", mcl.weather() == "clear" and "rain" or "clear")
        say("Toggled the weather")
    end)
end

-- ---- arrows: whoever is hit knows who shot (a skeleton's stray arrow starts a fight) ----
local arrow = ranged.projectiles["mcl:arrow"]
if arrow then
    local before = arrow.on_hit_entity
    arrow.on_hit_entity = function(body, target, info)
        local d = body.data
        mcl.hurt_by(target, (d.owner_id and entities.get(d.owner_id)) or (d.owner ~= "skeleton" and d.owner) or nil)
        if before then return before(body, target, info) end
    end
end

-- ---- /defaultgamemode: the game mode players who join this world start in ----
local MODES = { survival = "survival", s = "survival", ["0"] = "survival", creative = "creative", c = "creative",
                ["1"] = "creative", adventure = "adventure", a = "adventure", ["2"] = "adventure",
                spectator = "spectator", sp = "spectator" }
if chat and chat.register_command and events and events.on then
    chat.register_command("defaultgamemode", "/defaultgamemode <survival|creative|adventure|spectator>",
        "Sets the game mode joining players start in")
    events.on("chat_command", function(e)
        local word, rest = tostring(e and e.text or ""):gsub("^/", ""):match("^(%S+)%s*(%S*)")
        if word ~= "defaultgamemode" then return end
        if e.handle then e:handle() end
        local say = e.reply or function(t) chat.send(t, 1, 1, 0.6) end
        local mode = MODES[rest]
        if not mode then say("Use /defaultgamemode survival, creative, adventure or spectator") return end
        if not mcl.authority() then say("Only the host can set the default game mode") return end
        engine.set_storage("mcl:default_mode", mode)
        say("Players who join will start in " .. mode)
    end)
end
local hello = mcl.world_cmd.hello
function mcl.world_cmd.hello(who, ...)
    local mode = engine.get_storage("mcl:default_mode") or ""
    if mode ~= "" and not mcl.mine(who) and engine.get_storage("world:game_mode") ~= "hardcore" then
        engine.set_player_mode(who, mode)          -- (the host's game hands a joiner the world's mode each time)
    end
    if not mcl.mine(who) and engine.set_player_operator and engine.get_storage("mcl:lan_cheats") == "1" then
        engine.set_player_operator(who, true)
    end
    return hello(who, ...)
end

-- ---- rain drips through leaves (each game draws its own) ----
if particles and particles.spawn then
    local wait = 0
    local tick = on_update
    function on_update(dt, ...)
        if tick then tick(dt, ...) end
        wait = wait + (dt or 0)
        if wait < 0.2 or not mcl.playing() then return end
        wait = 0
        if mcl.weather() == "clear" then return end
        local px, py, pz = engine.get_player_position()
        px, py, pz = math.floor(px), math.floor(py), math.floor(pz)
        local found = 0
        for _ = 1, 120 do
            local x, y, z = px + random(-10, 10), py + random(-2, 10), pz + random(-10, 10)
            if engine.get_block_name(x, y, z):find("leaves$") and engine.get_block_name(x, y - 1, z) == "air"
               and mcl.raining_at(x, y + 1, z) then
                particles.spawn({ pos = { x + random(), y - 0.05, z + random() }, texture = "mcl_drip.png", amount = 1,
                    spread = { 0, 0, 0 }, velocity = { 0, -0.2, 0 }, gravity = 9, life = 1.1, size = 0.08 })
                found = found + 1
                if found >= 6 then break end
            end
        end
    end
end

-- ---- far fewer slimes in a superflat world ----
do
    local def = entities._defs and entities._defs["mcl:slime"]
    if def then
        local spawned = def.on_spawn
        def.on_spawn = function(self, data)
            if not data and world_flat_code and world_flat_code() ~= "" and random() < 0.8 then self:remove() return end
            if spawned then return spawned(self, data) end
        end
    end
end

-- ---- pick block on things that aren't blocks: mobs give their spawn egg, boats and minecarts themselves ----
function mcl.game_cmd.pick(item)
    if engine.is_creative() then
        for i = 1, hotbar.get_slot_count() do
            if hotbar.get_slot(i) == item then hotbar.set_active_slot(i) return end
        end
        local slot = hotbar.get_active_slot()
        local here = hotbar.get_slot(slot)
        if here ~= "" and here ~= "air" then
            for i = 1, hotbar.get_slot_count() do
                local n = hotbar.get_slot(i)
                if n == "" or n == "air" then slot = i break end
            end
        end
        hotbar.set_slot(slot, item, 1)
        hotbar.set_active_slot(slot)
    elseif on_pick_block then
        on_pick_block(0, 0, 0, item, 0, item)          -- (survival: only what you are carrying)
    end
end
registry.on_mods_loaded(function()
    local gives = { ["mcl:boat"] = "boat", ["mcl:minecart"] = "minecart", ["mcl:chest_minecart"] = "chest_minecart",
                    ["mcl:furnace_minecart"] = "furnace_minecart" }
    for name, def in pairs(entities._defs or {}) do
        local kind = name:match("^mcl:(.+)$")
        local item = gives[name] or (kind and engine.get_block_id("spawn_egg_" .. kind) ~= 0 and "spawn_egg_" .. kind)
        if item then def.on_entity_pick = function(_, player) mcl.tell(player, "pick", item) end end
    end
end)

-- ---- holding the button on things that break at once: no pause between them ----
if engine.set_dig_delay then engine.set_dig_delay(0.25, 0) end

-- ---- cracks on blocks someone else is digging, or a zombie is breaking down ----
function mcl.game_cmd.crack(key, x, y, z, progress)
    if engine.set_block_crack then engine.set_block_crack(key, x, y, z, progress, 0.6) end
end
function mcl.world_cmd.digging(who, x, y, z, progress)
    if type(x) ~= "number" or type(progress) ~= "number" or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5, 10) then return end
    for _, p in ipairs(entities.get_players()) do
        if p.name ~= who then mcl.tell(p.name, "crack", "dig " .. who, x, y, z, progress) end
    end
end
do
    local wait = 0
    local tick = on_update
    function on_update(dt, ...)
        if tick then tick(dt, ...) end
        wait = wait - (dt or 0)
        if wait > 0 or not engine.get_dig_progress or not engine.is_in_game() or (engine.is_server and engine.is_server()) then return end
        wait = 0.2
        if sky and sky.set_stars then sky.set_stars(0.06, 1.25, 0.6) end     -- (1.3: smaller, brighter stars)
        if engine.set_icon_turn then
            engine.set_icon_turn(engine.get_ui_setting("block_icons") or "left")
            for _, name in ipairs({ "furnace", "dispenser" }) do engine.set_icon_turn(180, name) end   -- fronts are on -Z
            for _, name in ipairs(mcl.stair_blocks) do engine.set_icon_turn(90, name) end             -- (1.9)
        end
        local progress, x, y, z = engine.get_dig_progress()
        if progress and progress > 0 then mcl.ask_world("digging", x, y, z, progress) end
    end
end

-- ---- the debug screen's three new values, and the height of the eyes ----
do
    local more = get_debug_lines
    function get_debug_lines(x, y, z)
        local lines = more and more(x, y, z) or {}
        local _, py = engine.get_player_position()
        local state = engine.get_player_state and engine.get_player_state()
        lines[#lines + 1] = string.format("y: %.5f (feet)  %.5f (eyes)", py, py + 1.62)
        lines[#lines + 1] = string.format("ws: %.3f  fs: %.3f  g: %s", 0.1, 0.05, tostring(state and state.on_ground == true))
        return lines
    end
end

-- ---- the cracks in a block being broken ----
if engine.set_dig_crack_texture then engine.set_dig_crack_texture("mcl_cracks.png", 10) end

-- the stairs, for their icons
mcl.stair_blocks = {}
registry.on_mods_loaded(function()
    for _, name in ipairs(engine.list_blocks()) do
        if name:find("^stairs_") or name:find("_stairs$") then mcl.stair_blocks[#mcl.stair_blocks + 1] = name end
    end
end)

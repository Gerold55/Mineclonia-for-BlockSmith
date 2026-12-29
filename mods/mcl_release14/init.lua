-- Minecraft 1.4's blocks and food: carrots and potatoes, pumpkin pie, cobblestone walls, flower pots, item
-- frames, the carrot on a stick, and the 1.4 commands. (The anvil, beacon, heads, command block and the new
-- creatures each have their own mod.)
local furnaces = require("furnaces")
local floor, random = math.floor, math.random

local function get(x, y, z) return engine.get_block_name(x, y, z) end

-- ---- food ----
mcl.item("carrot", "Carrot")
mcl.item("golden_carrot", "Golden Carrot")
mcl.item("potato", "Potato")
mcl.item("baked_potato", "Baked Potato")
mcl.item("poisonous_potato", "Poisonous Potato")
mcl.item("pumpkin_pie", "Pumpkin Pie")
mcl.shaped("golden_carrot", 1, { "nnn", "ncn", "nnn" }, { n = "gold_nugget", c = "carrot" })
mcl.shapeless("pumpkin_pie", 1, { "pumpkin", "egg", "sugar" })
furnaces.register_recipe({ input = "potato", output = "baked_potato", time = 10 })

-- ---- crops: four stages, planted on farmland with the thing they give ----
local CROPS = { carrot = "Carrots", potato = "Potatoes" }
local crop_of = {}
for item, title in pairs(CROPS) do
    local plural = item == "carrot" and "carrots" or "potatoes"
    local stages = {}
    for i = 0, 3 do
        stages[i] = plural .. "_" .. i
        crop_of[stages[i]] = { item = item, stage = i, stages = stages }
        engine.register_block(stages[i], 1, 1, 1, "mcl_" .. plural .. "_" .. i .. ".png", nil, {
            description = title, pattern = "plantlike", walkable = false, transparent = true, cutout = true,
            hardness = 0, drops = "", pick = item, in_creative = false,
            selection_box = { 0, 0, 0, 1, 0.25 + i * 0.2, 1 },
        })
    end
    engine.register_item_use(item, function(pointed)
        local u = pointed.under
        if not u or not mcl.is_farmland(u.name) or get(u.x, u.y + 1, u.z) ~= "air" then return false end
        engine.set_block(u.x, u.y + 1, u.z, stages[0])
        if not engine.is_creative() then mcl.game_cmd.use_held(item) end
        return true
    end)
    engine.register_random_tick({
        label = plural .. " grow", nodenames = { stages[0], stages[1], stages[2] },
        action = function(x, y, z, name)
            if not mcl.crop_grows(x, y, z) or engine.get_light_level(x, y, z) < 9 then return end
            local c = crop_of[name]
            if c and random(2) == 1 then engine.set_block(x, y, z, c.stages[c.stage + 1]) end
        end,
    })
    for i = 0, 2 do
        mcl.fertile[stages[i]] = function(x, y, z) engine.set_block(x, y, z, stages[math.min(3, i + random(1, 2))]) end
    end
end

-- ---- walls: a post that joins walls, fences and whole blocks, too tall to jump ----
local function sides(arm) return { north = arm, east = arm, south = arm, west = arm } end
for name, w in pairs({ cobble_wall = { "cobble", "mcl_cobble.png", "cobble", "Cobblestone Wall" },
                       mossy_cobble_wall = { "mossy", "mcl_mossy_cobble.png", "mossy_cobble", "Mossy Cobblestone Wall" } }) do
    local model = "models/mcl_" .. w[1] .. "_wall_"
    engine.register_block(name, 1, 1, 1, w[2], nil, {
        description = w[4], hardness = 2, tool = "pickaxe", needs_tool = true, groups = { stone = 1 },
        model = model .. "post.json", connect_models = sides(model .. "arm.json"), item_model = model .. "item.json",
        connects_to = { "solid", "fence" }, joins = "fence", transparent = true, waterloggable = false,
        selection_box = { 0.25, 0, 0.25, 0.75, 1, 0.75 }, collision_box = true, collision_height = 1.5, selection_arms = true,
    })
    mcl.shaped(name, 6, { "ccc", "ccc" }, { c = w[3] })
end

-- ---- the flower pot ----
local POTTED = { dandelion = true, poppy = true, mushroom_brown = true, mushroom_red = true, sapling = true,
                 birch_sapling = true, spruce_sapling = true, jungle_sapling = true, dead_bush = true, fern = true,
                 cactus = true }
local pot_of = { flower_pot = "" }
mcl.item("flower_pot_item", "Flower Pot", "mcl_flower_pot.png")
mcl.shaped("flower_pot_item", 1, { "b b", " b " }, { b = "brick_item" })
local function pot(name, plant)
    pot_of[name] = plant
    engine.register_block(name, 1, 1, 1, "mcl_flower_pot_block.png", nil, {
        description = "Flower Pot", model = "models/mcl_" .. (plant == "" and "pot" or "pot_" .. plant) .. ".json",
        walkable = false, transparent = true, cutout = true, hardness = 0, drops = "", in_creative = false,
        pick = plant ~= "" and plant or "flower_pot_item", selection_box = { 0.3, 0, 0.3, 0.7, 0.4, 0.7 },
        waterloggable = false,
    })
end
pot("flower_pot", "")
for plant in pairs(POTTED) do pot("flower_pot_" .. plant, plant) end

engine.register_item_use("flower_pot_item", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or a.y ~= u.y + 1 or not engine.is_replaceable(a.x, a.y, a.z)
       or not mcl.holds(a.x, u.y, a.z) then return false end
    engine.set_block(a.x, a.y, a.z, "flower_pot")
    if not engine.is_creative() then mcl.game_cmd.use_held("flower_pot_item") end
    return true
end)

function mcl.world_cmd.plant_pot(who, x, y, z, item)
    if get(x, y, z) ~= "flower_pot" or not POTTED[item] or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    engine.set_block(x, y, z, "flower_pot_" .. item)
    if not mcl.player_creative(who) then mcl.tell(who, "use_held", item) end
end

-- ---- item frames: on a wall, one thing to look at ----
-- The frame is a block that faces out of its wall; what it holds is in the block's data, shown by a small
-- creature of its own that hangs in front of it.
local BEHIND = { [0] = { 0, 1 }, [1] = { -1, 0 }, [2] = { 0, -1 }, [3] = { 1, 0 } }
mcl.item("item_frame_item", "Item Frame", "mcl_item_frame.png")
mcl.shaped("item_frame_item", 1, { "sss", "sls", "sss" }, { s = "stick", l = "leather" })
-- (1.13) frames lie on floors and hang under ceilings too. (1.16) each can be Invisible (only what it holds
-- shows) and Fixed (not turned, emptied, knocked off or blown up; creative players can still break it): the
-- block's name says which, so it stays through saving, and every player sees the same.
local FRAMES = {}                        -- block name -> { side, flat, invisible, fixed }
local FRAME_NAMES = {}
local SIDES = { wall = "", floor = "_floor", ceiling = "_ceiling" }
local BOXES = { wall = { 0.125, 0.125, 0.875, 0.875, 0.875, 1 }, floor = { 0.125, 0, 0.125, 0.875, 0.125, 0.875 },
                ceiling = { 0.125, 0.875, 0.125, 0.875, 1, 0.875 } }
function mcl.frame_name(side, invisible, fixed)
    return "item_frame" .. SIDES[side] .. (invisible and "_hidden" or "") .. (fixed and "_fixed" or "")
end
for _, side in ipairs({ "wall", "floor", "ceiling" }) do
    for _, invisible in ipairs({ false, true }) do
        for _, fixed in ipairs({ false, true }) do
            local name = mcl.frame_name(side, invisible, fixed)
            FRAMES[name] = { side = side, invisible = invisible, fixed = fixed,
                             flat = side == "floor" and -1 or side == "ceiling" and 1 or nil }
            FRAME_NAMES[#FRAME_NAMES + 1] = name
            engine.register_block(name, 1, 1, 1, "mcl_item_frame_block.png", nil, {
                description = "Item Frame", model = "models/mcl_item_frame" .. SIDES[side] .. (invisible and "_hidden" or "") .. ".json",
                rotation = side == "wall" and "facing" or nil, walkable = false, transparent = true, cutout = true,
                hardness = fixed and -1 or 0, drops = "", pick = "item_frame_item", in_creative = false,
                selection_box = BOXES[side], waterloggable = false,
            })
        end
    end
end
local function is_frame(n) return FRAMES[n] ~= nil end
mcl.is_frame, mcl.frame_names = function(n) return FRAMES[n] end, FRAME_NAMES
engine.register_item_use("item_frame_item", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or not engine.is_opaque(u.x, u.y, u.z)
       or not engine.is_replaceable(a.x, a.y, a.z) then return false end
    local _, _, tag = hotbar.get_slot(hotbar.get_active_slot())      -- (a frame given with EntityTag keeps it)
    local flags = tools.read_data(tag or "").frame or ""
    local invisible, fixed = flags:find("invisible") ~= nil, flags:find("fixed") ~= nil
    if a.y ~= u.y then
        engine.set_block(a.x, a.y, a.z, mcl.frame_name(a.y > u.y and "floor" or "ceiling", invisible, fixed))
        mcl.sound("mcl_made_frame_place", { a.x + 0.5, a.y + 0.5, a.z + 0.5 }, 0.8)
        if not engine.is_creative() then mcl.game_cmd.use_held("item_frame_item") end
        return true
    end
    local f = ({ ["0,-1"] = 0, ["1,0"] = 1, ["0,1"] = 2, ["-1,0"] = 3 })[(a.x - u.x) .. "," .. (a.z - u.z)]
    if not f then return false end
    engine.set_block_meta(a.x, a.y, a.z, mcl.frame_name("wall", invisible, fixed), f)
    mcl.sound("mcl_made_frame_place", { a.x + 0.5, a.y + 0.5, a.z + 0.5 }, 0.8)
    if not engine.is_creative() then mcl.game_cmd.use_held("item_frame_item") end
    return true
end)

local function framed(x, y, z)
    local d = engine.get_block_data(x, y, z)
    local v = type(d) == "table" and d.values or {}
    return v.item, v.meta or ""
end
local function key(x, y, z) return x .. "," .. y .. "," .. z end
local shown = {}                        -- frame -> the creature showing its item

entities.register("mcl:framed", {
    hitbox = { 0.1, 0.1 }, health = 1, model = "mcl_framed.geo.json", texture = "mcl_apple.png",
    despawn = true, gravity = false, collides = false, solid = false, knockback = false, drops = {},
    on_punch = function() return true end,
})

local function hide(x, y, z)
    local k = key(x, y, z)
    if shown[k] and shown[k]:is_alive() then shown[k]:remove() end
    shown[k] = nil
end
local function show(x, y, z)
    local item, meta = framed(x, y, z)
    local k = key(x, y, z)
    if not item then hide(x, y, z) return end
    local turn = tonumber(((engine.get_block_data(x, y, z) or {}).values or {}).turn) or 0
    local map = mcl.is_map and mcl.is_map(item) and mcl.map_id(meta)   -- (1.7: a map fills the whole block face)
    if map then mcl.map_framed(map, meta) end
    local angle = map and (turn % 4) * 90 or turn * 45
    local frame = FRAMES[get(x, y, z)]
    if not frame then hide(x, y, z) return end
    local flat = frame.flat
    if shown[k] and shown[k]:is_alive() then
        if shown[k].set_rotation then shown[k]:set_rotation(flat and 90 * flat or 0, angle) end
        return
    end
    local b = flat and { 0, 1 } or BEHIND[(tonumber(engine.get_metadata(x, y, z)) or 0) % 4]
    local out = map and 0.362 or 0.3        -- (a map lies just in front of the frame)
    local e
    if flat then e = entities.spawn("mcl:framed", x + 0.5, y + 0.5 + flat * (map and 0.43 or 0.36), z + 0.5)
    else e = entities.spawn("mcl:framed", x + 0.5 + b[1] * out, y + 0.5, z + 0.5 + b[2] * out) end
    if not e then return end
    if map then e:set_model("mcl_framed_map.geo.json", "@map:" .. map)
    else e:set_model("mcl_framed.geo.json", mcl.pictures[item] or "mcl_apple.png") end
    local name = tools.read_data(meta or "").name          -- (1.7) its name shows with it
    if name and name ~= "" then e:set_nametag(name) end
    e:look_at(x + 0.5 - b[1] * 4, z + 0.5 - b[2] * 4)
    if e.set_rotation then e:set_rotation(flat and 90 * flat or 0, angle) end
    e.dodge_projectile = function() return true end
    shown[k] = e
end

local function empty_frame(x, y, z, give_to)
    local item, meta = framed(x, y, z)
    if not item then return false end
    engine.set_block_data(x, y, z, nil)
    hide(x, y, z)
    mcl.sound("mcl_made_frame_remove", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
    if not (give_to and mcl.player_creative(give_to)) then
        engine.drop_item(meta ~= "" and (item .. "|" .. meta) or item, 1, x + 0.5, y + 0.3, z + 0.5)
    end
    return true
end

-- (1.8) a right click on a full frame turns what is in it an eighth
function mcl.world_cmd.turn_frame(who, x, y, z)
    local item, meta = framed(x, y, z)
    local frame = FRAMES[get(x, y, z)]
    if not frame or frame.fixed or not item or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    local turn = tonumber(((engine.get_block_data(x, y, z) or {}).values or {}).turn) or 0
    engine.set_block_data(x, y, z, { values = { item = item, meta = meta, turn = (turn + 1) % 8 } })
    mcl.sound("mcl_made_frame_turn", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
    show(x, y, z)
end

function mcl.world_cmd.frame(who, x, y, z, item, meta)
    local frame = FRAMES[get(x, y, z)]
    if frame and frame.fixed then return end
    if is_frame(get(x, y, z)) and framed(x, y, z) then return mcl.world_cmd.turn_frame(who, x, y, z) end
    if not is_frame(get(x, y, z)) or framed(x, y, z) or item == "" or item == "air"
       or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    engine.set_block_data(x, y, z, { values = { item = item, meta = meta or "" } })
    if not mcl.player_creative(who) then mcl.tell(who, "use_held", item) end
    mcl.sound("mcl_made_frame_add", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
    show(x, y, z)
end

-- what commands read and change: a frame's item, its turn, and the two flags
function mcl.frame_show(x, y, z) hide(x, y, z) show(x, y, z) end
engine.register_abm({ label = "item frames", nodenames = FRAME_NAMES, interval = 1, chance = 1,
    run_at_every_load = true,
    action = function(x, y, z, name, meta)
        local b = BEHIND[(tonumber(meta) or 0) % 4]
        local frame = FRAMES[name]
        if not frame then return end
        local flat = frame.flat
        local held = frame.fixed
        if held then show(x, y, z) return end
        if flat then held = engine.is_opaque(x, y + flat, z) else held = engine.is_opaque(x + b[1], y, z + b[2]) end
        if not held then           -- its wall has gone
            empty_frame(x, y, z)
            engine.set_block(x, y, z, "air")
            engine.drop_item("item_frame_item", 1, x + 0.5, y + 0.3, z + 0.5)
            return
        end
        show(x, y, z)
    end })

local lucky = {}
function mcl.world_cmd.lucky_crop(who, x, y, z, level) lucky[x .. "," .. y .. "," .. z] = math.max(0, math.min(3, tonumber(level) or 0)) end
local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    if mcl.authority() then
        local keep = not mcl.player_creative(player)
        local function drop(item, n) engine.drop_item(item, n, x + 0.5, y + 0.3, z + 0.5) end
        local c = crop_of[block]
        if c and keep then
            if c.stage == 3 then
                -- (1.5) Fortune gets more potatoes (and carrots) up: the digger's game says so as it breaks
                local key = x .. "," .. y .. "," .. z
                local more = lucky[key] and random(0, lucky[key]) or 0
                lucky[key] = nil
                drop(c.item, random(c.item == "carrot" and 2 or 1, 4) + more)
                if c.item == "potato" and random(50) == 1 then drop("poisonous_potato", 1) end
            else drop(c.item, 1) end
        end
        if pot_of[block] and keep then
            drop("flower_pot_item", 1)
            if pot_of[block] ~= "" then drop(pot_of[block], 1) end
        end
        if is_frame(block) then
            -- (hitting a frame that holds something takes the thing out and leaves the frame)
            if FRAMES[block].fixed then                     -- (only a creative player gets this far)
                empty_frame(x, y, z, player)
            elseif framed(x, y, z) then
                empty_frame(x, y, z, player)
                engine.set_block_meta(x, y, z, block, tonumber(meta) or 0)
            else
                mcl.sound("mcl_made_frame_break", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
                if keep then drop("item_frame_item", 1) end
            end
        end
    end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end

-- (1.11) and the plant can be taken out again
function mcl.world_cmd.unpot(who, x, y, z)
    local plant = pot_of[get(x, y, z)]
    if not plant or plant == "" or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    engine.set_block(x, y, z, "flower_pot")
    engine.drop_item(plant, 1, x + 0.5, y + 0.6, z + 0.5)
end

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if not sneaking then
        if (pot_of[block] or "") ~= "" then
            if not repeat_click then mcl.ask_world("unpot", x, y, z) end
            return true
        end
        if block == "flower_pot" and POTTED[held or ""] then
            if not repeat_click then mcl.ask_world("plant_pot", x, y, z, held) end
            return true
        end
        if is_frame(block) then
            if not repeat_click then
                local _, _, meta = hotbar.get_slot(hotbar.get_active_slot())      -- (the world turns a full one)
                mcl.ask_world("frame", x, y, z, held or "", meta or "")
            end
            return true
        end
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

-- ---- the carrot on a stick: a saddled pig goes where its rider looks while it is held ----
tools.register_type("carrot_stick", { damage = 0 })
tools.register{ name = "carrot_on_a_stick", type = "carrot_stick", durability = 25, speed = 1, image = "mcl_carrot_on_a_stick.png" }
engine.override_block("carrot_on_a_stick", { description = "Carrot on a Stick" })
mcl.stack_size.carrot_on_a_stick = 1
mcl.shaped("carrot_on_a_stick", 1, { "r ", " c" }, { r = "fishing_rod", c = "carrot" })

local held_by = {}
function mcl.world_cmd.holding_stick(who, on) held_by[who] = on == true or nil end
function mcl.world_cmd.pig_boost(who) if held_by[who] then held_by[who] = "boost" end end
function mcl.game_cmd.wear_stick(uses)
    local slot = hotbar.get_active_slot()
    if hotbar.get_slot(slot) == "carrot_on_a_stick" and not engine.is_creative() then
        tools.wear(slot, uses)
        if hotbar.get_slot(slot) ~= "carrot_on_a_stick" then hotbar.set_slot(slot, "fishing_rod", 1) end   -- the carrot's eaten
    end
end

-- without the stick the pig goes where it pleases; with it, on towards where you look
function mcl.steer_pig(pig, rider, inp, dt)
    local state = held_by[rider]
    if not state then
        return { yaw = pig:get_yaw() or 0, sneak = inp.sneak, forward = false }
    end
    if state == "boost" then
        held_by[rider], pig.boost = true, 3
        mcl.tell(rider, "wear_stick", 7)
    end
    dt = dt or 0
    pig.boost = math.max(0, (pig.boost or 0) - dt)
    pig.gnaw = (pig.gnaw or 0) + dt
    if pig.gnaw >= 8 then pig.gnaw = 0; mcl.tell(rider, "wear_stick", 1) end
    return { yaw = inp.yaw, sneak = inp.sneak, jump = inp.jump, forward = true, sprint = pig.boost > 0 }
end

local told, was_down = nil, false
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not engine.is_in_game or not engine.is_in_game() or (engine.is_server and engine.is_server()) then return end
    local holding = hotbar.get_slot(hotbar.get_active_slot()) == "carrot_on_a_stick"
    if holding ~= told then told = holding; mcl.ask_world("holding_stick", holding) end
    local down = holding and ui and ui.is_mouse_down and ui.is_mouse_down(1) or false
    if down and not was_down then mcl.ask_world("pig_boost") end
    was_down = down
end

-- ---- 1.4's commands: /spawnpoint and /difficulty by number (/clear and /gamerule are the engine's) ----
local previous_chat = on_chat_command
function on_chat_command(text, ...)
    local cmd, rest = text:match("^/?(%a+)%s*(.*)$")
    local function say(m) chat.send(tostring(m)) end
    if cmd == "difficulty" and rest == "lock" then            -- (1.8: held for this world from then on)
        if not mcl.authority() then say("Only the host can lock the difficulty.")
        elseif (mcl.load("mcl:difficulty_lock") or "") ~= "" then say("The difficulty is already locked.")
        else
            local now = difficulty.get()
            mcl.save("mcl:difficulty_lock", now)
            difficulty.set(now)
            say("Difficulty locked to " .. difficulty.title(now))
        end
        return true
    elseif cmd == "difficulty" and rest:match("^[0-3]$") then
        if mcl.authority() then difficulty.set(({ "peaceful", "easy", "normal", "hard" })[tonumber(rest) + 1])
        else say("Only the host can change the difficulty.") end
        return true
    elseif cmd == "spawnpoint" then
        local x, y, z = rest:match("(-?%d+)%s+(-?%d+)%s+(-?%d+)%s*$")
        if not x then x, y, z = engine.get_player_position() end
        x, y, z = floor(tonumber(x)), floor(tonumber(y)), floor(tonumber(z))
        mcl.set_spawn(x, y, z)
        say("Spawn point set to " .. x .. " " .. y .. " " .. z)
        return true
    end
    if previous_chat then return previous_chat(text, ...) end
    return false
end

mcl.creative_add("Building Blocks", { "cobble_wall", "mossy_cobble_wall" })
mcl.creative_add("Functional Blocks", { "flower_pot_item", "item_frame_item" })
mcl.creative_add("Food & Drinks", { "carrot", "golden_carrot", "potato", "baked_potato", "poisonous_potato", "pumpkin_pie" })
mcl.creative_add("Tools", { "carrot_on_a_stick" })

-- 1.4: a zombie a player kills rarely leaves a carrot or a potato
do
    local def = entities._defs and entities._defs["mcl:zombie"]
    if def then
        local died = def.on_death
        def.on_death = function(self, killer, ...)
            for _, p in ipairs(entities.get_players()) do
                if p.name == killer and math.random() < 0.025 and engine.get_shared("gamerule.doMobLoot") ~= "false" then
                    local x, y, z = self:get_pos()
                    engine.drop_item(math.random(2) == 1 and "carrot" or "potato", 1, x, y + 0.5, z)
                end
            end
            if died then return died(self, killer, ...) end
        end
    end
end

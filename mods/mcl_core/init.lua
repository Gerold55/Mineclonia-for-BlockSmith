-- Mineclonia's basic blocks. Textures: Pixel Perfection (see textures/CREDITS.md).

engine.register_block("air", 0, 0, 0, nil, nil, {
    transparent = true, walkable = false, selectable = false,
})

local function block(name, texture, def)
    engine.register_block(name, 1, 1, 1, texture, nil, def)
end

block("stone", "mcl_stone.png", {
    description = "Stone", hardness = 1.5, tool = "pickaxe", needs_tool = true,
    groups = { stone = 1 },
})
block("cobble", "mcl_cobble.png", {
    description = "Cobblestone", hardness = 2.0, tool = "pickaxe", needs_tool = true,
    groups = { stone = 1 },
})
block("dirt", "mcl_dirt.png", {
    description = "Dirt", hardness = 0.5, tool = "shovel", groups = { dirt = 1, soil = 1 },
})
block("sand", "mcl_sand.png", {
    description = "Sand", hardness = 0.5, tool = "shovel", gravity = true,
})
block("gravel", "mcl_gravel.png", {
    description = "Gravel", hardness = 0.6, tool = "shovel", gravity = true,
})
block("bedrock", "mcl_bedrock.png", { description = "Bedrock", hardness = -1 })

-- The colour tints the grey grass top and the fringe on the sides
engine.register_block("grass", 120, 190, 80,
    { top = "mcl_grass_top.png", bottom = "mcl_dirt.png", sides = "mcl_dirt.png" },
    { sides = "mcl_grass_side_overlay.png" },
    { description = "Grass Block", hardness = 0.6, tool = "shovel", tint = true,
      groups = { dirt = 1, soil = 1 } })

block("log", { top = "mcl_log_top.png", bottom = "mcl_log_top.png", sides = "mcl_log.png" }, {
    description = "Log", hardness = 2.0, tool = "axe", rotation = "axis", groups = { tree = 1 },
})
block("planks", "mcl_planks.png", {
    description = "Planks", hardness = 2.0, tool = "axe", groups = { wood = 1 },
})
engine.register_block("leaves", 80, 160, 55, "mcl_leaves.png", nil, {
    description = "Leaves", hardness = 0.2, tint = true, transparent = true, cutout = true,
    groups = { leaves = 1 },
})

if engine.set_fluid_settling then engine.set_fluid_settling(true) end   -- no air pockets left in seas and lakes

-- Water. The engine already knows how the "water" fluid flows; these are its two blocks.
-- The pictures are grey; the colour is a tint, which (1.13) each biome may change (mcl_mapgen's get_water_tint).
engine.register_block("water", 15 / 255, 68 / 255, 173 / 255, "mcl_water.png", nil, {
    description = "Water", transparent = true, walkable = false, selectable = false,
    animation = 0.1, tint = true, biome_tint = "water",
})
engine.register_block("flowing_water", 15 / 255, 68 / 255, 173 / 255, "mcl_water_flow.png", nil, {
    description = "Flowing Water", transparent = true, walkable = false, selectable = false,
    animation = 0.1, in_creative = false, tint = true, biome_tint = "water",
})

-- ---------------------------------------------------------------------------
-- Shared game table
-- ---------------------------------------------------------------------------
mcl = mcl or {}
-- the picture of every block and item registered from here on (item frames show it)
mcl.pictures = mcl.pictures or {}
do
    local register = engine.register_block
    engine.register_block = function(name, r, g, b, texture, tint, def, ...)
        local picture = def and def.inventory_image
        if not picture then picture = type(texture) == "table" and (texture.front or texture.sides or texture.side or texture.top) or texture end
        if type(picture) == "string" then mcl.pictures[name] = picture end
        return register(name, r, g, b, texture, tint, def, ...)
    end
end
if registry and registry.allow_namespace then registry.allow_namespace("mcl") end    -- the game's own prefix, shared by its mods
mcl.stack_size = {}                 -- item -> how many fit in a slot (64 if not listed)
function mcl.max_stack(item) return mcl.stack_size[item] or 64 end

-- ---------------------------------------------------------------------------
-- Playing together. The host (or server) runs the world; a player who joined has only their own hands,
-- inventory and screens. mcl.ask_world(cmd, ...) runs mcl.world_cmd[cmd](player, ...) where the world is;
-- mcl.tell(player, cmd, ...) runs mcl.game_cmd[cmd](...) in that player's game. Arguments: no nils.
-- ---------------------------------------------------------------------------
local json = require("json")
mcl.world_cmd, mcl.game_cmd = {}, {}

local function me() return engine.get_player_name() end
function mcl.authority() return not engine.is_authority or engine.is_authority() end
local function server() return engine.is_server and engine.is_server() end
function mcl.playing() return server() or (engine.is_in_game and engine.is_in_game()) end      -- is a world running?
function mcl.mine(player) return not server() and (not player or player == "" or player == me()) end

-- which game mode a player is in: "survival", "creative", "adventure", "spectator" or "hardcore"
function mcl.player_mode(player)
    if mcl.mine(player) then return engine.get_game_mode and engine.get_game_mode() or "survival" end
    return engine.get_player_mode and engine.get_player_mode(player) or "survival"
end
if engine.register_game_mode then engine.register_game_mode("hardcore", { from = "survival", title = "Hardcore Mode" }) end
-- Peaceful, Easy, Normal, Hard (the engine's difficulty library); a hardcore world is always Hard
difficulty.enable({ default = "normal" })
difficulty.lock(function()
    if not mcl.authority() then return end
    if engine.get_game_mode() == "hardcore" then return "hard" end
    local held = mcl.load and mcl.load("mcl:difficulty_lock")            -- (1.8: /difficulty lock, this world only)
    if held and held ~= "" then return held end
end)
do
    local foes = {}
    for _, n in ipairs({ "zombie", "skeleton", "creeper", "spider", "cave_spider", "slime", "magma_cube", "silverfish",
                         "ghast", "blaze", "enderman", "zombie_pigman" }) do foes[#foes + 1] = "mcl:" .. n end
    difficulty.register_hostile(foes)
end
function mcl.player_creative(player)
    if mcl.mine(player) then return engine.is_creative() end
    return engine.get_player_mode(player) == "creative"
end
function mcl.player_pos(player)
    if mcl.mine(player) then return engine.get_player_position() end
    for _, p in ipairs(entities.get_players()) do if p.name == player then return p.x, p.y, p.z end end
end
function mcl.near(player, x, y, z, reach)
    local px, py, pz = mcl.player_pos(player)
    if not px then return false end
    local dx, dy, dz = px - x, py + 1 - y, pz - z
    return dx * dx + dy * dy + dz * dz <= (reach or 8) ^ 2
end
function mcl.move_player(player, x, y, z)
    if mcl.mine(player) then engine.set_player_position(x, y, z) else engine.teleport_player(player, x, y, z) end
end

local function run(list, cmd, ...)
    local f = list[cmd]
    if not f then return end
    local ok, err = pcall(f, ...)
    if not ok then print("[Mineclonia] " .. tostring(cmd) .. ": " .. tostring(err)) end
end
function mcl.ask_world(cmd, ...)
    if mcl.authority() then run(mcl.world_cmd, cmd, me(), ...)
    else engine.send_to_server("mcl", json.encode({ cmd, ... })) end
end
function mcl.tell(player, cmd, ...)
    if mcl.mine(player) then run(mcl.game_cmd, cmd, ...)
    elseif engine.send_to_player then engine.send_to_player(player, "mcl", json.encode({ cmd, ... })) end
end
function mcl.tell_all(cmd, ...)
    run(mcl.game_cmd, cmd, ...)
    if cmd == "say" and server() then return end       -- (a server's chat.send has reached everybody already)
    if engine.send_to_all then engine.send_to_all("mcl", json.encode({ cmd, ... })) end
end

local previous_message = on_mod_message
function on_mod_message(name, channel, data, ...)
    if channel == "mcl" then
        local t = json.decode(data)
        if type(t) == "table" then run(mcl.world_cmd, t[1], name, table.unpack(t, 2)) end
        return
    end
    if previous_message then return previous_message(name, channel, data, ...) end
end
local previous_server_message = on_server_message
function on_server_message(channel, data, ...)
    if channel == "mcl" then
        local t = not mcl.authority() and json.decode(data)     -- (the host has already run it)
        if t then run(mcl.game_cmd, t[1], table.unpack(t, 2)) end
        return
    end
    if previous_server_message then return previous_server_message(channel, data, ...) end
end

-- A guest's game has no world to save in, so the host keeps what is theirs (by player name).
-- mcl.load(key) / mcl.save(key, text) work the same for host and guest.
local KEPT = { ["mcl:player"] = true, ["mcl:inv"] = true, ["mcl:armor"] = true, ["mcl:spawn"] = true,
               ["mcl:hotbar"] = true, ["mcl:held"] = true, ["mcl:stats"] = true,
               ["mcl:effects"] = true, ["mcl:ender"] = true, ["mcl:hardcore_dead"] = true, ["mcl:got_map"] = true,
               ["mcl:recipes"] = true }
local mine, ready, unsent = {}, false, {}
mcl.restored = {}            -- functions to run when a guest's things have arrived

function mcl.load(key)
    if mcl.authority() then return engine.get_storage(key) or "" end
    return mine[key] or ""
end
function mcl.save(key, value)
    if mcl.authority() then engine.set_storage(key, value)
    elseif ready and mine[key] ~= value then mine[key] = value; unsent[key] = value end
end

function mcl.world_cmd.hello(who)
    if mcl.mine(who) then return end
    local t = {}
    for key in pairs(KEPT) do t[key] = engine.get_storage("guest:" .. who .. ":" .. key) or "" end
    t["mcl:world_spawn"] = engine.get_storage("mcl:world_spawn") or ""
    t["mcl:seed"] = mapgen_seed and tostring(mapgen_seed()) or ""
    t["mcl:flat"] = world_flat_code and world_flat_code() or ""
    t["mcl:large"] = world_is_large and world_is_large() and "1" or ""
    t["mcl:amplified"] = world_is_amplified and world_is_amplified() and "1" or ""
    t["mcl:custom"] = world_custom_code and world_custom_code() or ""
    t["mcl:starting_map"] = engine.get_storage("world:starting_map") or ""
    mcl.tell(who, "restore", json.encode(t))
end
function mcl.world_cmd.keep(who, key, value)
    if not mcl.mine(who) and KEPT[key] and type(value) == "string" then
        engine.set_storage("guest:" .. who .. ":" .. key, value)
    end
end

local function hotbar_text()
    local t = {}
    for i = 1, hotbar.get_slot_count() do
        local name, count, meta = hotbar.get_slot(i)
        t[i] = (name and name ~= "" and name ~= "air" and count > 0) and (name .. " " .. count .. " " .. (meta or "")) or ""
    end
    return table.concat(t, "\n")
end

function mcl.game_cmd.restore(data)
    local t = json.decode(data)
    if ready or type(t) ~= "table" then return end
    mine, ready = t, true
    -- the same seed as the host, so biomes (snow, rain, deserts, /locate) are where the host has them
    if tonumber(t["mcl:seed"]) and set_world_seed then set_world_seed(tonumber(t["mcl:seed"])) end
    if set_world_flat then set_world_flat(t["mcl:flat"] or "") end
    if set_world_large then set_world_large(t["mcl:large"] == "1") end
    if set_world_amplified then set_world_amplified(t["mcl:amplified"] == "1") end
    if set_world_custom then set_world_custom(t["mcl:custom"] or "") end
    if (mine["mcl:hotbar"] or "") ~= "" then
        local i = 0
        for line in (mine["mcl:hotbar"] .. "\n"):gmatch("(.-)\n") do
            i = i + 1
            local name, count, meta = line:match("^(%S+) (%d+) ?(.*)$")
            if i <= hotbar.get_slot_count() then
                if name then hotbar.set_slot(i, name, tonumber(count), meta) else hotbar.set_slot(i, "air", 0) end
            end
        end
    end
    for _, f in ipairs(mcl.restored) do f() end
end

local ask_timer, send_timer = 1, 0
local previous_keep_update = on_update
function on_update(dt, ...)
    if engine.is_in_game() and not mcl.authority() then
        if not ready then
            ask_timer = ask_timer + (dt or 0)
            if ask_timer >= 1 then ask_timer = 0; mcl.ask_world("hello") end
        else
            send_timer = send_timer + (dt or 0)
            if send_timer >= 0.5 then
                send_timer = 0
                mcl.save("mcl:hotbar", hotbar_text())
                for key, value in pairs(unsent) do mcl.ask_world("keep", key, value); unsent[key] = nil end
            end
        end
    end
    if previous_keep_update then return previous_keep_update(dt, ...) end
end

-- one of what is in this player's hand is used up
function mcl.game_cmd.use_held(item)
    local slot = hotbar.get_active_slot()
    local name, count = hotbar.get_slot(slot)
    if name ~= item then return end
    if count > 1 then hotbar.set_slot(slot, name, count - 1) else hotbar.set_slot(slot, "air", 0) end
end

local function play(name, pos, gain, pitch)
    if sound and sound.play and sound.exists(name) then
        sound.play(name, { pos = pos, gain = gain or 1, pitch = pitch, max_distance = 24 })
    end
end
mcl.game_cmd.sound = function(name, x, y, z, gain, pitch) play(name, { x, y, z }, gain, pitch > 0 and pitch or nil) end

-- A game sound by name, at pos ({x, y, z}) or at the player's ears. Quiet if the sound isn't there.
-- A sound in the world, made where the world runs, is heard by the players near it too.
function mcl.sound(name, pos, gain, pitch)
    mcl.sounded = (mcl.sounded or 0) + 1
    if pos and pos.x then pos = { pos.x, pos.y, pos.z } end        -- (the arrows give it that way)
    if pos and engine.send_to_player and mcl.authority() and entities and entities.get_players then
        for _, p in ipairs(entities.get_players()) do
            if not mcl.mine(p.name) and (p.x - pos[1]) ^ 2 + (p.y - pos[2]) ^ 2 + (p.z - pos[3]) ^ 2 < 24 * 24 then
                mcl.tell(p.name, "sound", name, pos[1], pos[2], pos[3], gain or 1, pitch or 0)
            end
        end
    end
    if sound and sound.play and sound.exists(name) then
        sound.play(name, { pos = pos, gain = gain or 1, pitch = pitch, max_distance = 24 })
    end
end

-- the base explosives ask for "explosion" and "fuse": give them Mineclonia's
if sound and sound.play then
    local ALIAS = { explosion = "tnt_explode", fuse = "tnt_ignite" }
    local play = sound.play
    sound.play = function(name, opts)
        if ALIAS[name] and not sound.exists(name) then name = ALIAS[name] end
        local at = opts and opts.pos
        if at and at[1] then                            -- the engine wants { x=, y=, z= }
            local copy = {}
            for k, v in pairs(opts) do copy[k] = v end
            copy.pos = { x = at[1], y = at[2], z = at[3] }
            opts = copy
        end
        return play(name, opts)
    end
end

-- An item: something held and used, never placed
function mcl.item(name, description, image, extra)
    local def = { description = description, inventory_image = image or ("mcl_" .. name .. ".png") }
    for k, v in pairs(extra or {}) do def[k] = v end
    engine.register_block(name, 1, 1, 1, def.inventory_image, nil, def)
end

-- Ores
block("coal_ore", "mcl_coal_ore.png", { description = "Coal Ore", hardness = 3, tool = "pickaxe",
    needs_tool = true, drops = "coal", groups = { stone = 1, ore = 1 } })
block("iron_ore", "mcl_iron_ore.png", { description = "Iron Ore", hardness = 3, tool = "pickaxe",
    needs_tool = true, harvest_level = 1, groups = { stone = 1, ore = 1 } })
block("gold_ore", "mcl_gold_ore.png", { description = "Gold Ore", hardness = 3, tool = "pickaxe",
    needs_tool = true, harvest_level = 2, groups = { stone = 1, ore = 1 } })
block("diamond_ore", "mcl_diamond_ore.png", { description = "Diamond Ore", hardness = 3, tool = "pickaxe",
    needs_tool = true, harvest_level = 2, drops = "diamond", groups = { stone = 1, ore = 1 } })

engine.override_block("stone", { drops = "cobble" })
engine.override_block("grass", { drops = "dirt" })

block("glass", "mcl_glass.png", { description = "Glass", hardness = 0.3, transparent = true,
    cutout = true, drops = "" })

-- 3D, as in Minecraft: standing on the floor, or leaning out from a wall ("torch_wall", meta = the way it faces)
local function torch_block(name, model, box, extra)
    local def = { description = "Torch", model = model, walkable = false, transparent = true, cutout = true,
        light = 14, light_color = "#ffc070", hardness = 0, waterloggable = false, selection_box = box }
    for k, v in pairs(extra or {}) do def[k] = v end
    engine.register_block(name, 1, 1, 1, "mcl_torch.png", nil, def)
end
torch_block("torch", "models/mcl_torch.json", { 0.3, 0, 0.3, 0.7, 0.75, 0.7 })
torch_block("torch_wall", "models/mcl_torch_wall.json", { 0.3, 0.2, 0.45, 0.7, 0.95, 1 },
    { rotation = "facing", drops = "torch", pick = "torch", in_creative = false })

local BEHIND = { [0] = { 0, 1 }, [1] = { -1, 0 }, [2] = { 0, -1 }, [3] = { 1, 0 } }     -- the wall, by facing
local FACING = { ["0,-1"] = 0, ["1,0"] = 1, ["0,1"] = 2, ["-1,0"] = 3 }                  -- the wall's outward side
local function wall_holds(x, y, z) return engine.is_opaque(x, y, z) end

-- does this block have a full top to stand things on? A solid one, or (1.3) a top or double slab
if explosions and explosions.settings then explosions.settings.harm = 2 end   -- (Java's blast damage)
function mcl.holds(x, y, z)
    if engine.is_opaque(x, y, z) then return true end
    return mcl.slabs ~= nil and mcl.slabs[engine.get_block_name(x, y, z)] == true
       and (tonumber(engine.get_metadata(x, y, z)) or 0) & 3 ~= 0
end

engine.register_item_use("torch", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
    local side = a.y == u.y and FACING[(a.x - u.x) .. "," .. (a.z - u.z)]
    if a.y < u.y then return true end                           -- nothing hangs from a ceiling
    if not side then return false end                           -- on the floor: placed as usual
    if not wall_holds(u.x, u.y, u.z) then return true end
    engine.set_block_meta(a.x, a.y, a.z, "torch_wall", side)
    engine.swing_hand()
    if not engine.is_creative() then mcl.game_cmd.use_held("torch") end
    return true
end)

-- it drops off when what held it goes
engine.register_abm({ label = "torches need holding", nodenames = { "torch", "torch_wall" }, interval = 1, chance = 1,
    action = function(x, y, z)
        local held
        if engine.get_block_name(x, y, z) == "torch" then
            held = engine.get_block_name(x, y - 1, z) ~= "air"
        else
            local b = BEHIND[(tonumber(engine.get_metadata(x, y, z)) or 0) % 4]
            held = wall_holds(x + b[1], y, z + b[2])
        end
        if not held then
            engine.set_block(x, y, z, "air")
            engine.drop_item("torch", 1, x + 0.5, y + 0.3, z + 0.5)
        end
    end })

-- Lava and how it flows
block("lava", "mcl_lava.png", { description = "Lava", walkable = false, selectable = false,
    light = 15, light_color = "#ff8020", animation = 0.15 })
block("flowing_lava", "mcl_lava_flow.png", { description = "Flowing Lava", walkable = false,
    selectable = false, light = 15, light_color = "#ff8020", animation = 0.15, in_creative = false })
engine.register_fluid{ name = "lava", source = "lava", flowing = "flowing_lava",
    spread = 3, tick = 1.5, infinite = false, slope_distance = 2,
    tick_in = { ["mcl:nether"] = 0.5 } }                -- (1.5: quicker down there)
if engine.set_fluid_push then                         -- flowing water and lava carry creatures and things, as in Minecraft
    engine.set_fluid_push("water", 1.39)
    engine.set_fluid_push("lava", 0.47, { ["mcl:nether"] = 1.39 })
end
block("obsidian", "mcl_obsidian.png", { description = "Obsidian", hardness = 50, tool = "pickaxe",
    needs_tool = true, harvest_level = 3 })
engine.register_fluid_reaction{ fluid = "lava", touching = "water",
    source_becomes = "obsidian", flowing_becomes = "stone" }

-- Items
mcl.item("stick", "Stick")
mcl.item("coal", "Coal")
mcl.item("charcoal", "Charcoal")
mcl.item("iron_ingot", "Iron Ingot")
mcl.item("gold_ingot", "Gold Ingot")
mcl.item("diamond", "Diamond")

-- Things set down by an item's own code (doors, dust, seeds, a hoed field, a poured bucket) made no noise: the
-- engine only sounds the blocks it places itself. So: if using an item changed a block and played nothing,
-- play that block's placing sound.
local register_use = engine.register_item_use
function engine.register_item_use(item, fn)
    return register_use(item, function(pointed, ...)
        if engine.get_game_mode and engine.get_game_mode() == "adventure" then return false end   -- (it changes nothing there)
        local cells = {}
        for _, k in ipairs({ "above", "under", "fluid" }) do
            local c = pointed and pointed[k]
            if c then cells[#cells + 1] = { c, engine.get_block_name(c.x, c.y, c.z) } end
        end
        local before = mcl.sounded or 0
        local used = fn(pointed, ...)
        if used ~= true or (mcl.sounded or 0) ~= before or not (mcl.sounds and mcl.sounds.sets) then return used end
        for _, cell in ipairs(cells) do
            local c, was = cell[1], cell[2]
            local now = engine.get_block_name(c.x, c.y, c.z)
            if now ~= was then
                local at = { c.x + 0.5, c.y + 0.5, c.z + 0.5 }
                if now == "air" then                       -- a bucket filled
                    if was == "water" then mcl.sound("mcl_sounds_dug_water", at, 0.6)
                    elseif was == "lava" then mcl.sound("default_place_node_lava", at, 0.6) else goto next end
                else
                    local set = mcl.sounds.sets[mcl.sounds.material(now) or "stone"]
                    local s = set and set.place
                    if s then mcl.sound(s.name, at, s.gain) end
                end
                break
            end
            ::next::
        end
        return used
    end)
end

-- Things other mods want to hear about (achievements and statistics). Set up here so that every mob, whichever
-- mod registers it after this one, reports its death and the hits it takes from players.
mcl.on_mob_death, mcl.on_mob_hit, mcl.on_tamed, mcl.on_ghast_returned = {}, {}, {}, {}
function mcl.fire(list, ...)
    for _, f in ipairs(list) do
        local ok, err = pcall(f, ...)
        if not ok then print("[Mineclonia] " .. tostring(err)) end
    end
end
local MOBS = { pig = true, cow = true, sheep = true, chicken = true, squid = true, slime = true, zombie = true,
               skeleton = true, creeper = true, spider = true, wolf = true, ghast = true, zombie_pigman = true }
local register_entity = entities.register
function entities.register(name, def)
    local kind = name:match("^mcl:(.+)$")
    if kind and MOBS[kind] then
        local death, punch = def.on_death, def.on_punch
        def.on_death = function(self, killer, ...)
            local keep = death and death(self, killer, ...)
            if not keep and killer and killer ~= "" then mcl.fire(mcl.on_mob_death, self, kind, killer) end
            return keep
        end
        def.on_punch = function(self, player, item, damage, ...)
            local keep = punch and punch(self, player, item, damage, ...)
            if not keep and player and player ~= "" and tonumber(damage) then mcl.fire(mcl.on_mob_hit, player, damage) end
            return keep
        end
    end
    return register_entity(name, def)
end

-- (1.9) a tamed animal's death is told to its owner
function mcl.game_cmd.pet_died(text) if chat and chat.send then chat.send(tostring(text), 1, 1, 1) end end
function mcl.pet_died(self, word, killer)
    local owner = self.data and self.data.owner
    if not owner then return end
    local by = ""
    if type(killer) == "string" and killer ~= "" then by = " by " .. killer
    elseif type(killer) == "table" and killer.name then by = " by a " .. killer.name:gsub("^mcl:", ""):gsub("_", " ") end
    mcl.tell(owner, "pet_died", "Your " .. word .. (by ~= "" and " was slain" .. by or " died"))
end

function mcl.game_cmd.wear_held(uses)
    if not engine.is_creative() then tools.wear(hotbar.get_active_slot(), tonumber(uses) or 1) end
end

-- (1.9) nothing comes into being on glass or leaves (every spawn rule of the game asks this as well)
local add_rule = entities.register_spawn
function entities.register_spawn(rule)
    local own = rule.can_spawn
    rule.can_spawn = function(x, y, z)
        local below = engine.get_block_name(x, y - 1, z) or ""
        if below:find("glass") or below:find("leaves") then return false end
        return not own or own(x, y, z)
    end
    return add_rule(rule)
end

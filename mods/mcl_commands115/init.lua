-- 1.15's commands: predicates, command storage, /spectate and the new game rules.
local snbt = require("snbt")
local floor = math.floor
local COMMANDS = mcl.commands

-- ---- game rules ----
if engine.register_gamerule then
    engine.register_gamerule("doInsomnia", "true", "phantoms come for those who do not sleep")
    engine.register_gamerule("doImmediateRespawn", "false", "players respawn at once, with no death screen")
    engine.register_gamerule("doPatrolSpawning", "true", "pillager patrols come by")
    engine.register_gamerule("doTraderSpawning", "true", "wandering traders come by")
end

-- ---- predicates: does a data pack's condition hold for this one, or here? ----
function mcl.predicate_holds(id, who, at)
    local c = mcl.datapack_predicate and mcl.datapack_predicate(id)
    if not c then return false end
    local ctx = { enchants = {}, tool = "", pos = { x = at[1], y = at[2], z = at[3] } }
    if who then
        ctx.pos = { x = who.x, y = who.y, z = who.z }
        if who.e then
            local e = who.e
            ctx.this_entity = { name = who.name, id = e.id, data = e.data }
        else
            ctx.this_entity = { name = who.name, player = true }
            ctx.tool = mcl.held_of and mcl.held_of(who.name) or ""
            ctx.enchants = enchantments.read(mcl.held_meta_of and mcl.held_meta_of(who.name) or "") or {}
        end
    end
    return mcl.check_condition(c, ctx) and true or false
end
local function myself(at)                                     -- whoever is running it, if anybody
    if at.self then return at.self end
    return at.who and mcl.select_players(at.who, at)[1] or nil
end

-- ---- command storage: /data ... storage <id>, kept with the world ----
local function id_of(word) return word:find(":") and word or "minecraft:" .. word end
local function load_store(id)
    local text = mcl.load("mcl:storage:" .. id) or ""
    local t = text ~= "" and snbt.decode(text) or nil
    return type(t) == "table" and t or {}
end
local function save_store(id, t) mcl.save("mcl:storage:" .. id, next(t) and snbt.encode(t) or "") end
local function set_path(t, parts, value)
    for i = 1, #parts - 1 do
        local k = parts[i].key
        if not k then return false end
        if type(t[k]) ~= "table" then t[k] = {} end
        t = t[k]
    end
    local k = parts[#parts] and parts[#parts].key
    if not k then return false end
    t[k] = value
    return true
end
local function merged(into, patch)
    for k, v in pairs(patch) do
        if type(v) == "table" and not snbt.is_list(v) and type(into[k]) == "table" and not snbt.is_list(into[k]) then merged(into[k], v)
        else into[k] = v end
    end
    return into
end

local data = COMMANDS.data
function COMMANDS.data(a, at)
    local what, kind = a[1], a[2]
    if kind ~= "storage" then return data(a, at) end
    local use = "data get|merge|remove storage <id> ..."
    if not a[3] then return false, use end
    local id = id_of(a[3])
    local t = load_store(id)
    if what == "get" then
        if not a[4] then return true, "Storage " .. id .. " has the following contents: " .. snbt.encode(t) end
        local parts = snbt.path(a[4])
        if not parts then return false, "Bad path " .. a[4] end
        local v, n = snbt.get(t, parts)
        if n == 0 then return false, "Found no elements matching " .. a[4] end
        if a[5] then
            if type(v) ~= "number" or not tonumber(a[5]) then return false, "Only a number can be scaled" end
            return true, a[4] .. " in storage " .. id .. " after scale factor of " .. a[5] .. " is " .. floor(v * tonumber(a[5]))
        end
        return true, "Storage " .. id .. " has the following contents: " .. snbt.encode(v)
    elseif what == "merge" then
        local patch = snbt.decode(table.concat(a, " ", 4))
        if type(patch) ~= "table" or snbt.is_list(patch) then return false, "Bad NBT: a compound {..} is needed" end
        save_store(id, merged(t, patch))
        return true, "Modified storage " .. id
    elseif what == "remove" then
        local parts = snbt.path(table.concat(a, " ", 4))
        if not parts or snbt.remove(t, parts) == 0 then return false, "Nothing changed" end
        save_store(id, t)
        return true, "Modified storage " .. id
    end
    return false, use
end

-- ---- /execute if|unless predicate <id> [run ..], execute store result|success storage <id> <path> <type> <scale> run .. ----
local execute = COMMANDS.execute
function COMMANDS.execute(a, at)
    if (at.depth or 0) >= 4 then return false, "execute goes too deep" end
    local function run(from)
        local next_at = { at[1], at[2], at[3], who = at.who, self = at.self, depth = (at.depth or 0) + 1 }
        return mcl.run_command(table.concat(a, " ", from), next_at)
    end
    if a[1] == "if" or a[1] == "unless" then
        if a[2] ~= "predicate" or not a[3] then return false, "execute if|unless predicate <id> [run <command>]" end
        local holds = mcl.predicate_holds(a[3], myself(at), at)
        if holds ~= (a[1] == "if") then return false, "Test failed" end
        if a[4] == "run" and a[5] then return run(5) end
        return true, "Test passed"
    end
    if a[1] == "store" then
        local how, id, path, kind, scale = a[2], a[4], a[5], a[6], tonumber(a[7])
        if (how ~= "result" and how ~= "success") or a[3] ~= "storage" or not (id and path and kind and scale) or a[8] ~= "run" or not a[9] then
            return false, "execute store result|success storage <id> <path> byte|short|int|long|float|double <scale> run <command>"
        end
        local parts = snbt.path(path)
        if not parts then return false, "Bad path " .. path end
        local done, said = run(9)
        local n = done and 1 or 0
        if how == "result" and done then
            -- (the number the command answered with: the last one in what it said)
            for found in tostring(said):gmatch("%-?%d+%.?%d*") do n = tonumber(found) or n end
        end
        n = n * scale
        if kind ~= "float" and kind ~= "double" then n = floor(n) end
        local t = load_store(id_of(id))
        if set_path(t, parts, n) then save_store(id_of(id), t) end
        return done, said
    end
    return execute(a, at)
end

-- ---- /spectate [<target>] [<player>]: watch through another's eyes, in spectator mode ----
local watching, tick = {}, 0
function COMMANDS.spectate(a, at)
    local who = a[2] and mcl.select_players(a[2], at)[1] or (not a[2] and myself(at))
    if not who or who.e then return false, "spectate [<target>] [<player>]" end
    if mcl.player_mode(who.name) ~= "spectator" then return false, who.name .. " is not in spectator mode" end
    if not a[1] then
        watching[who.name] = nil
        return true, "No longer spectating"
    end
    local t = mcl.select_any(a[1], at)
    if #t ~= 1 then return false, #t == 0 and "No entity was found" or "Only one entity is allowed" end
    t = t[1]
    if t.name == who.name and not t.e then return false, "Cannot spectate yourself" end
    watching[who.name] = t.e and { id = t.e.id } or { player = t.name }
    mcl.tell(who.name, "spectate_begin")
    return true, "Now spectating " .. (t.e and (t.e.data.name or t.name:gsub("^mcl:", "")) or t.name)
end

function mcl.game_cmd.spectate_begin() mcl.spectating = { grace = 0.5 } end
function mcl.game_cmd.spectate_at(x, y, z, yaw, pitch)
    if not mcl.spectating then return end
    engine.teleport_player(engine.get_player_name(), x, y, z)
    if yaw and engine.set_player_look then engine.set_player_look(yaw, pitch or 0) end
end
function mcl.game_cmd.spectate_end() mcl.spectating = nil end
function mcl.world_cmd.spectate_stop(who) watching[who] = nil mcl.tell(who, "spectate_end") end

local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    local s = mcl.spectating                                  -- (this game's own player: sneaking steps out)
    if s then
        s.grace = s.grace - (dt or 0)
        local p = engine.get_player_state()
        local shift = ui and ui.is_key_down and ui.is_key_down(340)      -- (flying: sneak is "go down")
        if (shift or (p and p.sneaking)) and s.grace <= 0 then
            mcl.spectating = nil
            mcl.ask_world("spectate_stop")
        end
    end
    if not next(watching) or not mcl.authority() then return end
    tick = tick + (dt or 0)
    if tick < 0.05 then return end
    tick = 0
    for name, w in pairs(watching) do
        local x, y, z, yaw, pitch
        if w.id then
            local e = entities.get(w.id)
            if e and e:is_alive() then
                x, y, z = e:get_pos()
                yaw = e.get_yaw and e:get_yaw()
            end
        else
            for _, p in ipairs(entities.get_players()) do
                if p.name == w.player then x, y, z, yaw, pitch = p.x, p.y, p.z, p.yaw, p.pitch end
            end
        end
        if not x or mcl.player_mode(name) ~= "spectator" then
            watching[name] = nil
            mcl.tell(name, "spectate_end")
        else
            mcl.tell(name, "spectate_at", x, y, z, yaw, pitch)
        end
    end
end

-- typed in the chat
if chat and chat.register_command then
    chat.register_command("spectate", "/spectate [<target>] [<player>]", "Watch through another's eyes (spectator mode)")
end
local previous_command = on_chat_command
function on_chat_command(text, player, is_operator, reply, ...)
    local line = tostring(text):gsub("^/", "")
    if line == "spectate" or line:find("^spectate%s") then
        if is_operator or (engine.is_authority() and (engine.is_creative() or mcl.player_mode(engine.get_player_name()) == "spectator")) then
            local who = (player and player ~= "" and player) or engine.get_player_name()
            local x, y, z = engine.get_player_position()
            local at = { x, y, z, who = who }                    -- (spectators are in nobody's list)
            for _, p in ipairs(entities.get_players()) do if p.name == who then at = { p.x, p.y, p.z, who = who } end end
            local _, said = mcl.run_command(line, at)
            if reply then reply(said or "") elseif chat and chat.send then chat.send(said or "") end
        elseif reply then reply("Only operators can use /spectate") end
        return true
    end
    if previous_command then return previous_command(text, player, is_operator, reply, ...) end
    return false
end

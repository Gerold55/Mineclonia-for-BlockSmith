-- 1.12's functions. A function is a text file of commands, one a line (no slash needed; # starts a comment), kept
-- with the world:   saves/<world>/data/functions/<space>/<path>.mcfunction   and called by  <space>:<path>.
--   /function <name> [if|unless <selector>]     in the chat, a command block or another function
--   /gamerule gameLoopFunction <name>           run it every tick
-- The files are read once; /reload reads them again. They run where the world runs.
local floor = math.floor
local cache = {}            -- name -> { lines } or false
local world

local function path_of(name)
    local space, path = tostring(name):match("^([%w_%.%-]+):([%w_%./%-]+)$")
    if not space then return nil end
    return "functions/" .. space .. "/" .. path .. ".mcfunction"
end
local function read(name)
    if engine.get_active_world and engine.get_active_world() ~= world then world, cache = engine.get_active_world(), {} end
    if cache[name] ~= nil then return cache[name] end
    local file = path_of(name)
    local text = file and engine.read_world_data and engine.read_world_data(file)
    if not text and mcl.datapack_function then            -- (1.13: or one of a data pack's)
        local packed = mcl.datapack_function(name)
        text = packed and engine.read_world_data(packed)
    end
    if not text then cache[name] = false return false end
    local lines = {}
    for line in text:gmatch("[^\r\n]+") do
        local line = line:match("^%s*(.-)%s*$"):gsub("^/", "")    -- (Lua 5.5: the loop's own name can't be given a new value)
        if line ~= "" and line:sub(1, 1) ~= "#" then lines[#lines + 1] = line end
    end
    cache[name] = lines
    return lines
end
local function all_names()
    local out = {}
    for _, f in ipairs(engine.list_world_data and engine.list_world_data("functions") or {}) do
        local space, path = f:match("^functions/([^/]+)/(.+)%.mcfunction$")
        if space then out[#out + 1] = space .. ":" .. path end
    end
    return out
end

local function limit() return tonumber(engine.get_shared("gamerule.maxCommandChainLength")) or 65536 end

-- is anybody (or anything) matched? (@p @a @r @s @e and names, as the other commands take them)
local function found(sel, at) return #mcl.select_any(sel, at) > 0 end

-- run a function: a function it calls runs there and then, before the lines after it
local running = false
local queue
local function call(name, at)
    local lines = read(name)
    if not lines then return false, "Unknown function " .. tostring(name) end
    local item = {}
    for i, line in ipairs(lines) do item[i] = { line, at } end
    if running then                                  -- called from inside one: goes to the front
        for i = #item, 1, -1 do table.insert(queue, 1, item[i]) end
        return true, ""
    end
    running, queue = true, item
    local done, most = 0, limit()
    local ok, err = pcall(function()
        while #queue > 0 and done < most do
            local q = table.remove(queue, 1)
            done = done + 1
            mcl.run_command(q[1], q[2])
        end
    end)
    running, queue = false, nil
    if not ok then print("[Function] " .. tostring(err)) end
    return true, "Executed " .. done .. " command(s) from function '" .. name .. "'"
end
mcl.run_function = call

local commands = {}
function commands.function_(words, at)
    local name, how, sel = words[1], words[2], words[3]
    if not name then return false, "function <name> [if|unless <selector>]" end
    if how then
        if (how ~= "if" and how ~= "unless") or not sel then return false, "function <name> [if|unless <selector>]" end
        if found(sel, at) ~= (how == "if") then return false, "Function not run" end
    end
    return call(name, at)
end

-- 1.14's /schedule: "schedule function <name> <time>[t|s|d]" and "schedule clear <name>"
local later, elapsed = {}, 0
function commands.schedule(words, at)
    if words[1] == "clear" then                               -- (1.15: says how many went)
        local n = 0
        for i = #later, 1, -1 do
            if later[i].name == words[2] then table.remove(later, i) n = n + 1 end
        end
        return n > 0, n > 0 and ("Removed " .. n .. " schedule(s) with id " .. words[2]) or "nothing scheduled by that name"
    end
    local name, when = words[2], words[3] or ""
    local n, unit = when:match("^([%d%.]+)([tsd]?)$")
    if words[1] ~= "function" or not name or not tonumber(n) then
        return false, "schedule function <name> <time>[t|s|d] [append|replace]  or  schedule clear <name>"
    end
    local day = sky.get_day_length and sky.get_day_length() or 1200
    local seconds = tonumber(n) * (unit == "s" and 1 or unit == "d" and day or 0.05)
    local mode = words[4] or "replace"                        -- (1.15: append keeps the ones already waiting)
    if mode ~= "append" and mode ~= "replace" then return false, "append or replace" end
    if mode == "replace" then
        for i = #later, 1, -1 do if later[i].name == name then table.remove(later, i) end end
    end
    later[#later + 1] = { name = name, left = seconds, at = { at[1], at[2], at[3] } }
    return true, "Scheduled function '" .. name .. "' in " .. when
end
do
    local tick = on_update
    function on_update(dt, ...)
        if tick then tick(dt, ...) end
        if not next(later) or not mcl.authority() then return end
        local due
        for _, s in ipairs(later) do s.left = s.left - (dt or 0) end
        for i = #later, 1, -1 do
            local s = later[i]
            if s.left <= 0 then due = due or {} table.insert(due, 1, { s.name, s.at }) table.remove(later, i) end
        end
        for _, d in ipairs(due or {}) do call(d[1], d[2]) end
    end
end

-- mcl.run_command knows the command block's own commands; anything else goes the way a typed command would
local run = mcl.run_command
function mcl.run_command(text, at)
    local words = {}
    for w in tostring(text):gsub("^%s*/", ""):gmatch("%S+") do words[#words + 1] = w end
    if words[1] == "function" or words[1] == "schedule" then
        local f = words[1] == "function" and commands.function_ or commands.schedule
        table.remove(words, 1)
        return f(words, at)
    end
    local ok, said = run(text, at)
    if ok or not tostring(said):find("^unknown command") or not on_chat_command then return ok, said end
    local line = tostring(text):gsub("^%s*/", "")
    if at.who then line = line:gsub("@s", at.who) end
    local who = at.who or engine.get_player_name()
    local reply = nil
    if on_chat_command(line, who, true, function(t) reply = t end) then return true, reply or "" end
    return false, said
end

-- typed in the chat
if chat and chat.register_command then
    chat.register_command("function", "/function <name> [if|unless <selector>]", "Runs a file of commands (creative)")
    chat.register_command("schedule", "/schedule function <name> <time> | clear <name>", "Runs a function later (creative)")
end
function mcl.world_cmd.run_function(who, text)
    if not mcl.player_creative(who) or not (mcl.mine(who) or (engine.is_player_operator and engine.is_player_operator(who))) then return end
    for _, p in ipairs(entities.get_players()) do
        if p.name == who then
            local _, said = mcl.run_command(tostring(text), { p.x, p.y, p.z, who = who })
            mcl.tell(who, "say", said or "")
        end
    end
end
local previous_command = on_chat_command
function on_chat_command(text, player, is_operator, reply, ...)
    local line = tostring(text):gsub("^/", "")
    if line == "function" or line:find("^function%s") or line == "schedule" or line:find("^schedule%s") then
        if is_operator or (engine.is_creative() and engine.is_authority()) then
            local who = (player and player ~= "" and player) or engine.get_player_name()
            local at
            for _, p in ipairs(entities.get_players()) do if p.name == who then at = { p.x, p.y, p.z, who = who } end end
            local _, said = mcl.run_command(line, at or { 0, 0, 0 })
            if reply then reply(said or "") elseif chat and chat.send then chat.send(said or "") end
        elseif engine.is_creative() then
            mcl.ask_world("run_function", line:sub(1, 200))
        elseif reply then reply("Only operators can run functions") end
        return true
    end
    if previous_command then return previous_command(text, player, is_operator, reply, ...) end
    return false
end

-- Tab completes the function's name
local previous_complete = on_chat_complete
function on_chat_complete(words, word, ...)
    local out = previous_complete and previous_complete(words, word, ...)
    if words and words[1] == "function" then
        out = out or {}
        if #words == 1 then for _, n in ipairs(all_names()) do out[#out + 1] = n end
        elseif #words == 2 then out[#out + 1] = "if" out[#out + 1] = "unless" end
    end
    return out
end

-- gameLoopFunction: once a tick (twenty a second), where the world runs
local due = 0
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    local name = mcl.authority() and engine.get_shared and engine.get_shared("gamerule.gameLoopFunction") or ""
    if name == "" or name == "default" or not mcl.playing() then due = 0 return end
    due = math.min(due + (dt or 0) * 20, 3)          -- (a slow frame doesn't pile ticks up without end)
    while due >= 1 do
        due = due - 1
        call(name, { 0, 0, 0 })
    end
end

-- The command block (1.4): give it a command (a player in creative does), and redstone power runs it.
-- It takes the selectors @p (nearest), @a (everyone), @r (one at random) with [r=, rm=, c=, m=, x=, y=, z=].
-- Also here: what the game rules of 1.4 do to this game.
local containers = require("containers")
local floor, random, sqrt = math.floor, math.random, math.sqrt

local function rule(name) return engine.get_shared("gamerule." .. name) ~= "false" end
mcl.rule = rule

-- ---- selectors ----
local MODES = { ["0"] = "survival", ["1"] = "creative", ["2"] = "adventure" }
local function select_players(word, at)
    local players = entities.get_players()
    if word:match("^@s") then word = at.who or "" end                  -- (yourself; a command block is nobody)
    local everything = word:match("^@e(.*)$")
    if everything then
        local t = everything:match("type=([^,%]]+)")
        if t then t = t:gsub("minecraft:", ""); if t ~= "player" and t:sub(1, 1) ~= "!" or t == "!player" then return {} end end
        word = "@a" .. everything
    end
    local kind, args = word:match("^@([par])(.*)$")
    if not kind then
        for _, p in ipairs(players) do if p.name:lower() == word:lower() then return { p } end end
        -- (a spectator is in nobody's list, but can still name themselves)
        if at.who and word == at.who then return { { name = at.who, x = at[1], y = at[2], z = at[3] } } end
        return {}
    end
    local a = {}
    for k, v in args:gmatch("(%w+)=(-?[%w%.]+)") do a[k] = v end
    a.c = a.c or a.limit
    if a.distance then
        local low, high = a.distance:match("^([%d%.]*)%.%.([%d%.]*)$")
        a.rm, a.r = tonumber(low) and low or a.rm, tonumber(high) and high or a.r
    end
    local x, y, z = tonumber(a.x) or at[1], tonumber(a.y) or at[2], tonumber(a.z) or at[3]
    local list = {}
    for _, p in ipairs(players) do
        local d = sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2)
        if (not a.r or d <= tonumber(a.r)) and (not a.rm or d >= tonumber(a.rm))
           and (not a.m or mcl.player_mode(p.name) == (MODES[a.m] or a.m)) then
            list[#list + 1] = { p = p, d = d }
        end
    end
    table.sort(list, function(l, r) return l.d < r.d end)
    local n = tonumber(a.c) or (kind == "a" and #list or 1)
    local out = {}
    if kind == "r" then
        while #out < n and #list > 0 do out[#out + 1] = table.remove(list, random(#list)).p end
    else
        for i = 1, math.min(n, #list) do out[#out + 1] = list[i].p end
    end
    return out
end
mcl.select_players = select_players

-- (1.12) everything a selector names: players, and creatures and things too with @e
-- [type=cow or type=!cow, name=, r=, rm=, c= (less than 0: the farthest), x=, y=, z=]. A creature comes as
-- { name = its kind, x, y, z, e = the entity }.
local UNSEEN_THINGS = { illusion = true }
local function select_any(word, at)
    if word:match("^@s") and at.self then
        local e = at.self.e
        if not e:is_alive() then return {} end
        return { at.self }
    end
    local args = word:match("^@e(.*)$")
    if not args then return select_players(word, at) end
    local a = {}
    for k, v in args:gmatch("(%w+)=([^,%]]+)") do a[k] = v end
    a.c = a.c or a.limit                                     -- (1.13's words for c= and r= / rm=)
    if a.distance then
        local low, high = a.distance:match("^([%d%.]*)%.%.([%d%.]*)$")
        a.rm, a.r = tonumber(low) and low or a.rm, tonumber(high) and high or a.r
    end
    local x, y, z = tonumber(a.x) or at[1], tonumber(a.y) or at[2], tonumber(a.z) or at[3]
    local kind, neg = a.type, false
    if kind then
        neg = kind:sub(1, 1) == "!"
        kind = kind:gsub("^!", ""):gsub("^minecraft:", ""):gsub("^mcl:", "")
    end
    local list = {}
    local function take(entry, what, named)
        local d = sqrt((entry.x - x) ^ 2 + (entry.y - y) ^ 2 + (entry.z - z) ^ 2)
        if kind then
            local is = kind:sub(1, 1) == "#" and mcl.entity_tagged and mcl.entity_tagged(kind, what) or what == kind
            if is == neg then return end
        end
        if a.name and (named == a.name:gsub("^!", "")) == (a.name:sub(1, 1) == "!") then return end
        if (a.r and d > (tonumber(a.r) or 0)) or (a.rm and d < (tonumber(a.rm) or 0)) then return end
        list[#list + 1] = { p = entry, d = d }
    end
    for _, p in ipairs(entities.get_players()) do take(p, "player", p.name) end
    for _, e in ipairs(entities.get_all()) do
        local what = tostring(e.name):gsub("^mcl:", ""):gsub("_visual$", "")   -- (a flying arrow is "arrow")
        if e:is_alive() and not UNSEEN_THINGS[what] then
            local ex, ey, ez = e:get_pos()
            take({ name = what, x = ex, y = ey, z = ez, e = e }, what, e.data and e.data.name or "")
        end
    end
    local n = tonumber(a.c)
    table.sort(list, function(l, r) if n and n < 0 then return l.d > r.d end return l.d < r.d end)
    local out = {}
    for i = 1, math.min(n and math.abs(n) or #list, #list) do out[#out + 1] = list[i].p end
    return out
end
-- (1.13) nbt={...} and nbt=!{...} in any selector: matched against mcl.entity_nbt (mcl_datapacks)
local snbt = require("snbt")
mcl.selector_filters = {}          -- key -> function(entry, value) -> does it pass
local function with_nbt(base)
    return function(word, at)
        local head, args = tostring(word):match("^(@%a)%[(.*)%]$")
        if not head then return base(word, at) end
        local extra = args:find("nbt=", 1, true) or args:find("predicate=", 1, true)
        for key in args:gmatch("([%a_]+)%s*=") do extra = extra or mcl.selector_filters[key] or key == "sort" end
        if not extra then return base(word, at) end
        local tests, rest, count, asked, filters, sort = {}, {}, nil, {}, {}, nil
        for _, piece in ipairs(snbt.split(args)) do
            local key, value = piece:match("^%s*([%a_]+)%s*=%s*(.-)%s*$")
            local text = piece:match("^nbt%s*=%s*(.+)$")
            if text then
                local no = text:sub(1, 1) == "!"
                local pattern = snbt.decode(no and text:sub(2) or text)
                if type(pattern) ~= "table" then return {} end
                tests[#tests + 1] = { pattern, no }
            elseif piece:match("^predicate%s*=") then                -- (1.15: a data pack's predicate)
                local id = piece:match("=%s*(.+)$") or ""
                asked[#asked + 1] = { id:gsub("^!", ""), id:sub(1, 1) == "!" }
            elseif key == "sort" then sort = value
            elseif mcl.selector_filters[key] then filters[#filters + 1] = { mcl.selector_filters[key], value }
            elseif piece:match("^c%s*=") or piece:match("^limit%s*=") then count = tonumber(piece:match("=%s*(-?%d+)"))
            else rest[#rest + 1] = piece end
        end
        -- everybody the rest of it names, then the test, then how many
        local every = head ~= "@s"
        if every then rest[#rest + 1] = "c=" .. ((count and count < 0) and -100000 or 100000) end
        local out = {}
        for _, p in ipairs(base(#rest > 0 and (head .. "[" .. table.concat(rest, ",") .. "]") or head, at)) do
            local nbt, ok = mcl.entity_nbt and mcl.entity_nbt(p) or {}, true
            for _, t in ipairs(tests) do if snbt.matches(t[1], nbt) == t[2] then ok = false break end end
            for _, t in ipairs(asked) do
                if not ok then break end
                if (mcl.predicate_holds and mcl.predicate_holds(t[1], p, at) or false) == t[2] then ok = false end
            end
            for _, t in ipairs(filters) do
                if not ok then break end
                ok = t[1](p, t[2]) and true or false
            end
            if ok then out[#out + 1] = p end
        end
        if sort == "random" or (head == "@r" and #filters > 0) then
            for i = #out, 2, -1 do local j = random(i) out[i], out[j] = out[j], out[i] end
        elseif sort == "furthest" then
            for i = 1, floor(#out / 2) do out[i], out[#out - i + 1] = out[#out - i + 1], out[i] end
        end
        local most = count and math.abs(count) or ((head == "@p" or head == "@r") and 1) or #out
        while #out > most do table.remove(out) end
        return out
    end
end
select_players = with_nbt(select_players)
mcl.select_players = select_players
select_any = with_nbt(select_any)
mcl.select_any = select_any

local function names(list)
    local t = {}
    for _, p in ipairs(list) do t[#t + 1] = p.name end
    if #t > 6 then return #t .. " of them" end
    return table.concat(t, ", ")
end
local function move(p, x, y, z)
    if p.e then p.e:set_pos(x, y, z) p.e:stop() else engine.teleport_player(p.name, x, y, z) end
end
local function coord(word, here)
    if not word then return nil end
    if word:sub(1, 1) == "~" then return here + (tonumber(word:sub(2)) or 0) end
    return tonumber(word)
end

function mcl.game_cmd.say(text) chat.send(tostring(text), 1, 1, 1) end
function mcl.game_cmd.slain() mcl.damage(1000, "You were killed") end
function mcl.game_cmd.cleared() mcl.clear_inventory() end

-- ---- what it can run: returns how it went ----
local COMMANDS = {}
mcl.commands = COMMANDS            -- (other mods add theirs: function(words, at) -> done, what to say)
function COMMANDS.say(a, at) mcl.tell_all("say", "[@] " .. table.concat(a, " ")) return true, "said" end
function COMMANDS.give(a, at)
    local who = select_players(a[1] or "", at)
    local item, n = a[2], math.max(1, math.min(64, tonumber(a[3]) or 1))
    local tag = item and item:match("%b{}$")                    -- (item{Enchantments:[{id:protection,lvl:4}]})
    if tag then item = item:sub(1, -#tag - 1) end
    item = item and item:gsub("^minecraft:", "")
    if #who == 0 then return false, "nobody matched" end
    if not item or (engine.get_block_id(item) or 0) == 0 then return false, "no such item" end
    local meta = ""
    for id, lvl in tostring(tag or ""):gmatch('id%s*:%s*"?([%w_:]+)"?%s*,%s*lvl%s*:%s*(%d+)') do
        local id = id:gsub("^minecraft:", "")          -- (Lua 5.5: a loop's own name can't be given a new value)
        if enchantments.exists(id) then meta = enchantments.with(meta, id, math.min(32767, tonumber(lvl))) end
    end
    for _, p in ipairs(who) do mcl.tell(p.name, "give", item, n, meta) end
    return true, "gave " .. n .. " " .. item .. " to " .. names(who)
end
function COMMANDS.tp(a, at)
    local who = select_any(a[1] or "", at)
    if #who == 0 then return false, "nobody matched" end
    local x, y, z
    if #a >= 4 then x, y, z = coord(a[2], at[1]), coord(a[3], at[2]), coord(a[4], at[3])
    else
        local to = select_any(a[2] or "", at)[1]
        if to then x, y, z = to.x, to.y, to.z end
    end
    if not (x and y and z) then return false, "tp <who> <x y z | player>" end
    for _, p in ipairs(who) do move(p, x, y, z) end
    return true, "moved " .. names(who)
end
-- (1.10) /teleport <who> <x> <y> <z> [yaw pitch]: like /tp, but ~ counts from whoever runs it, and it can turn them
function COMMANDS.teleport(a, at)
    local who = select_any(a[1] or "", at)
    if #who == 0 then return false, "nobody matched" end
    local x, y, z = coord(a[2], at[1]), coord(a[3], at[2]), coord(a[4], at[3])
    local yaw, pitch = tonumber(a[5]), tonumber(a[6])
    if not (x and y and z) then return false, "teleport <who> <x y z> [yaw pitch]" end
    for _, p in ipairs(who) do
        move(p, x, y, z)
        -- (Minecraft counts yaw from south; the engine's -90 is north)
        if yaw and p.e then p.e:set_yaw(yaw + 90) elseif yaw then mcl.tell(p.name, "face", yaw + 90, -(pitch or 0)) end
    end
    return true, "teleported " .. names(who)
end
function mcl.game_cmd.face(yaw, pitch)
    if engine.set_player_look then engine.set_player_look(tonumber(yaw), tonumber(pitch)) end
end
function COMMANDS.kill(a, at)
    local who = select_any(a[1] or "@p", at)
    for _, p in ipairs(who) do
        if p.e then
            p.e:damage(1000000)
            if p.e:is_alive() and (p.e:get_health() or 0) > 0 then p.e:remove() end     -- (boats, paintings...)
        else mcl.tell(p.name, "slain") end
    end
    return #who > 0, "killed " .. names(who)
end
function COMMANDS.clear(a, at)
    local who = select_players(a[1] or "@p", at)
    for _, p in ipairs(who) do mcl.tell(p.name, "cleared") end
    return #who > 0, "cleared " .. names(who)
end
function COMMANDS.summon(a, at)
    local kind = a[1] or ""
    if not mcl.summonable[kind] then return false, "no such creature" end
    local x, y, z = coord(a[2], at[1]) or at[1], coord(a[3], at[2]) or (at[2] + 1), coord(a[4], at[3]) or at[3]
    return entities.spawn("mcl:" .. kind, x, y, z) ~= nil, "summoned " .. kind
end
local TIMES = { day = 0.25, noon = 0.5, night = 0.75, midnight = 0.0 }
function COMMANDS.time(a)
    local t = a[1] == "set" and (TIMES[a[2] or ""] or (tonumber(a[2]) and (tonumber(a[2]) / 24000 + 0.25) % 1))
    if not t then return false, "time set day|noon|night|midnight|<ticks>" end
    sky.set_time(t)
    return true, "time set"
end
function COMMANDS.weather(a)
    if not ({ clear = 1, rain = 1, thunder = 1 })[a[1] or ""] then return false, "weather clear|rain|thunder" end
    mcl.set_weather(a[1], a[2])
    return true, "weather " .. a[1]
end
function COMMANDS.difficulty(a)
    local d = ({ ["0"] = "peaceful", ["1"] = "easy", ["2"] = "normal", ["3"] = "hard" })[a[1] or ""] or a[1]
    if not ({ peaceful = 1, easy = 1, normal = 1, hard = 1 })[d or ""] then return false, "difficulty 0-3" end
    difficulty.set(d)
    return true, "difficulty " .. d
end
local SEARGE = { "Ask for help on twitter", "Contact helpdesk for help", "Have you tried turning it off and on again?",
    "Oh my god, it's full of stats", "Scoreboard deleted, commands blocked", "Sorry, no help today", "Yolo",
    "/achievement take achievement.understandCommands @p", "/deop @p", "/kill @p[name=!Searge]", "/testfornoob @p",
    "/trigger warning" }
function COMMANDS.help() return true, "Searge says: " .. SEARGE[random(#SEARGE)] end         -- (1.9: in a command block)
function COMMANDS.gamemode(a, at)
    local mode = ({ ["0"] = "survival", ["1"] = "creative", ["2"] = "adventure", survival = "survival", creative = "creative",
                    adventure = "adventure", spectator = "spectator" })[a[1] or ""]
    local who = select_players(a[2] or "@p", at)
    if not mode or #who == 0 or not engine.set_player_mode then return false, "gamemode <mode> <who>" end
    for _, p in ipairs(who) do
        if mcl.mine(p.name) and engine.set_game_mode then engine.set_game_mode(mode)      -- (this game's own player)
        else engine.set_player_mode(p.name, mode) end
        mcl.tell(p.name, "say", "Your game mode has been updated to " .. mode:sub(1, 1):upper() .. mode:sub(2) .. " Mode")   -- (1.9)
    end
    return true, names(who) .. " now " .. mode
end
function COMMANDS.xp(a, at)
    local text, levels = tostring(a[1] or ""):match("^(%-?%d+)([lL]?)$")
    local n = tonumber(text)
    local who = select_players(a[2] or "@p", at)
    if not n or #who == 0 then return false, "xp <points>|<levels>L <who>" end
    for _, p in ipairs(who) do
        if levels ~= "" then experience.add_levels(p.name, math.max(-10000, math.min(n, 10000)))
        else experience.add(p.name, math.max(0, math.min(n, 100000))) end
    end
    return true, "gave " .. n .. (levels ~= "" and " levels" or " experience")
end

-- ---- (1.5) /effect and /testfor ----
local function effect_id(n)
    for _, id in ipairs({ n, "mcl:" .. n, "base:" .. n }) do
        if n and effects.get_def(id) then return id end
    end
end
function COMMANDS.effect(a, at)
    if a[1] == "clear" and not a[2] then a = { "@s", "clear" } end          -- (1.15: yourself, if nobody is named)
    local who = select_players(a[1] or "", at)
    if #who == 0 then return false, "nobody matched" end
    if a[2] == "clear" then
        for _, p in ipairs(who) do effects.clear(p.name) end
        return true, "cleared the effects of " .. names(who)
    end
    local id = effect_id(a[2])
    if not id then return false, "effect <who> <name> [seconds] [amplifier]" end
    local seconds = math.max(0, math.min(1000000, tonumber(a[3]) or 30))
    local level = math.max(0, math.min(255, floor(tonumber(a[4]) or 0))) + 1
    for _, p in ipairs(who) do
        if seconds == 0 then effects.remove(p.name, id)
        else effects.apply(p.name, id, { duration = seconds, level = level }) end
    end
    return true, (seconds == 0 and "took " or "gave ") .. a[2] .. (seconds == 0 and " from " or " to ") .. names(who)
end
function COMMANDS.testfor(a, at)
    local who = select_any(a[1] or "", at)
    return #who > 0, #who > 0 and ("found " .. names(who)) or "nobody matched"
end

mcl.move_selected = move

function mcl.run_command(text, at)
    local words = {}
    words = require("snbt").words((tostring(text):gsub("^%s*/", "")))     -- (spaces inside {..} and [..] stay)
    local name = table.remove(words, 1)
    local f = name and COMMANDS[name]
    if not f then return false, name and ("Unknown or incomplete command, see below for error: " .. name .. "<--[HERE]") or "" end
    local ok, done, said = pcall(f, words, at)
    if not ok then print("[Command] " .. tostring(done)) return false, "that went wrong" end
    return done, said
end

-- ---- (1.4) the same selectors typed in the chat: "/give @a apple 3", "/tp @r ~ ~5 ~", "/kill @p[r=20]" ----
function mcl.world_cmd.run_typed(who, text)
    if not mcl.player_creative(who) or not (mcl.mine(who) or (engine.is_player_operator and engine.is_player_operator(who))) then return end
    for _, p in ipairs(entities.get_players()) do
        if p.name == who then
            local _, said = mcl.run_command(tostring(text), { p.x, p.y, p.z, who = who })
            mcl.tell(who, "say", said or "")
        end
    end
end
-- (1.8's commands work on the world itself: typed, they need no selector)
local WORLDLY = { fill = true, clone = true, testforblocks = true,
                  replaceitem = true, title = true, particle = true, execute = true, worldborder = true, teleport = true }
local before_typed = on_chat_command
function on_chat_command(text, ...)
    local name, rest = tostring(text):match("^/?(%a+)%s+(.+)$")
    if name and COMMANDS[name] and (rest:find("@[parse]") or WORLDLY[name]) and engine.is_creative()
       and (not engine.is_authority or engine.is_authority()) then
        mcl.ask_world("run_typed", tostring(text):sub(1, 200))
        return true
    end
    if before_typed then return before_typed(text, ...) end
    return false
end

-- ---- the block ----
local function read(x, y, z)
    local d = engine.get_block_data and engine.get_block_data(x, y, z)
    local v = type(d) == "table" and d.values or {}
    return tostring(v.command or ""), tostring(v.last or "")
end

-- (1.9) three kinds (impulse, repeat, chain), each plain or conditional. They face any of six ways.
local KINDS = { command_block = { "impulse", false, "mcl_command" }, command_block_cond = { "impulse", true, "mcl_command" },
    repeat_command_block = { "repeat", false, "mcl_repeat_command" }, repeat_command_block_cond = { "repeat", true, "mcl_repeat_command" },
    chain_command_block = { "chain", false, "mcl_chain_command" }, chain_command_block_cond = { "chain", true, "mcl_chain_command" } }
local TITLES = { impulse = "Command Block", ["repeat"] = "Repeating Command Block", chain = "Chain Command Block" }
local function block_of(mode, conditional)
    return (mode == "impulse" and "" or mode .. "_") .. "command_block" .. (conditional and "_cond" or "")
end
mcl.command_blocks = KINDS

for name, k in pairs(KINDS) do
    local side = k[3] .. (k[2] and "_conditional.png" or "_side.png")
    containers.register(name, {
        description = TITLES[k[1]], lists = {}, in_creative = false, drops = "",
        texture = { top = side, bottom = side, sides = side, side = side, front = k[3] .. "_front.png", back = k[3] .. "_back.png",
            east = side:gsub("%.png", "_east.png"), west = side:gsub("%.png", "_west.png") },
        props = { hardness = -1, rotation = "facing_all",           -- (1.6: not dug out in survival)
                  animation = { frame_time = 0.05, frames = { { 0, 2.0 }, { 1, 0.25 }, { 0, 0.5 }, { 1, 0.05 } } } },
    })
end

local function flag(x, y, z, k) return containers.at(x, y, z):get(k) end
local function always(x, y, z) local v = flag(x, y, z, "always") return v == true or tostring(v) == "1" end
local function on_power(x, y, z) return always(x, y, z) or mcl.redstone_powered(x, y, z) end

-- the step from a block the way it faces (meta 0..3 north/east/south/west as placed, 4 up, 5 down)
local AHEAD = { [0] = { 0, 0, -1 }, { 1, 0, 0 }, { 0, 0, 1 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 } }
local function ahead(x, y, z)
    local d = AHEAD[(tonumber(engine.get_metadata(x, y, z)) or 0) % 8] or AHEAD[0]
    return x + d[1], y + d[2], z + d[3]
end
-- did the command block behind this one (pointing the same way) work last time?
local function behind_worked(x, y, z)
    local d = AHEAD[(tonumber(engine.get_metadata(x, y, z)) or 0) % 8] or AHEAD[0]
    local bx, by, bz = x - d[1], y - d[2], z - d[3]
    if not KINDS[engine.get_block_name(bx, by, bz)] then return false end
    return tostring(flag(bx, by, bz, "success") or 0) == "1"
end

local function execute(x, y, z)
    local k = KINDS[engine.get_block_name(x, y, z)]
    if not k then return end
    local box = containers.at(x, y, z)
    if k[2] and not behind_worked(x, y, z) then box:set("success", 0) return end      -- conditional, and it didn't
    local command = read(x, y, z)
    if command == "" then box:set("success", 0) return end
    local ok, said = mcl.run_command(command, { x + 0.5, y + 0.5, z + 0.5 })
    box:set("last", said or "")
    box:set("success", ok and 1 or 0)      -- (what a comparator reads)
    if rule("commandBlockOutput") then
        local speaker = mcl.block_title and mcl.block_title(x, y, z) or "@"        -- (1.5: its own name, renamed)
        for _, p in ipairs(entities.get_players()) do
            if mcl.player_creative(p.name) then mcl.tell(p.name, "say", "[" .. speaker .. "] " .. (said or "")) end
        end
    end
end
-- run this one, then every chain block it points into (at most maxCommandChainLength in a go)
local function run(x, y, z)
    execute(x, y, z)
    local seen = {}
    for _ = 1, tonumber(engine.get_shared("gamerule.maxCommandChainLength")) or 65536 do
        x, y, z = ahead(x, y, z)
        local k = KINDS[engine.get_block_name(x, y, z)]
        local key = x .. "," .. y .. "," .. z
        if not k or k[1] ~= "chain" or seen[key] then return end
        seen[key] = true
        if on_power(x, y, z) then execute(x, y, z) end
    end
end
mcl.run_command_block = run

for name, k in pairs(KINDS) do
    -- (a chain block waits to be pointed at; a repeating one is run by its own clock below)
    mcl.redstone_triggers[name] = function(x, y, z)
        if k[1] == "impulse" and not always(x, y, z) then run(x, y, z) end
    end
    if k[1] == "repeat" then
        engine.register_abm({ label = "repeating " .. name, nodenames = { name }, interval = 0.05, chance = 1, run_at_every_load = true,
            action = function(x, y, z) if mcl.authority() and on_power(x, y, z) then run(x, y, z) end end })
    end
end

local function may_edit(who, x, y, z)
    if not KINDS[engine.get_block_name(x, y, z)] or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return false end
    if not mcl.player_creative(who) then return false end
    return mcl.mine(who) or (engine.is_player_operator and engine.is_player_operator(who))
end
function mcl.world_cmd.set_command(who, x, y, z, text)
    if not may_edit(who, x, y, z) then return end
    containers.at(x, y, z):set("command", tostring(text):sub(1, 200))
    if KINDS[engine.get_block_name(x, y, z)][1] == "impulse" and always(x, y, z) then run(x, y, z) end
end
-- the three buttons of its screen: mode, condition, and whether it needs redstone
function mcl.world_cmd.command_setting(who, x, y, z, what)
    if not may_edit(who, x, y, z) then return end
    local k = KINDS[engine.get_block_name(x, y, z)]
    local mode, conditional = k[1], k[2]
    if what == "always" then
        containers.at(x, y, z):set("always", always(x, y, z) and 0 or 1)
        if mode == "impulse" and always(x, y, z) then run(x, y, z) end
        return
    end
    if what == "mode" then mode = ({ impulse = "chain", chain = "repeat", ["repeat"] = "impulse" })[mode]
    elseif what == "conditional" then conditional = not conditional
    else return end
    containers.swap(x, y, z, block_of(mode, conditional))
    mcl.tell(who, "command_screen", x, y, z)
end

local typed
local BUTTONS = { { "mode", 8, 52 }, { "conditional", 62, 52 }, { "always", 116, 52 } }
local function labels(x, y, z)
    local k = KINDS[engine.get_block_name(x, y, z)] or KINDS.command_block
    return { mode = ({ impulse = "Impulse", chain = "Chain", ["repeat"] = "Repeat" })[k[1]],
             conditional = k[2] and "Conditional" or "Uncondit.", always = always(x, y, z) and "Always on" or "Redstone" }
end
local screen = {
    title = "Command Block", image = "mcl_gui_command.png", tx = 8, ty = 5, h = 166, inv_y = 84,
    lists = {}, slots = {},
    state = function(x, y, z)
        local c, l = read(x, y, z)
        local st = labels(x, y, z)
        st.command, st.last = c, l
        return st
    end,
    draw = function(x0, y0, k, state)
        local text = (typed or state.command or "") .. "_"
        local row, line = 0, ""
        for ch in text:gmatch(".") do
            if ui.text_width(line .. ch, k * 0.4) > 154 * k then
                ui.draw_text(line, x0 + 11 * k, y0 + (32 + row * 9) * k, k * 0.4, 1, 1, 1)
                row, line = row + 1, ""
            end
            line = line .. ch
        end
        ui.draw_text(line, x0 + 11 * k, y0 + (32 + row * 9) * k, k * 0.4, 1, 1, 1)
        for _, b in ipairs(BUTTONS) do
            ui.draw_rect(x0 + b[2] * k, y0 + 63 * k, b[3] * k, 13 * k, 0.45, 0.45, 0.45, 1)
            ui.draw_text(state[b[1]] or "", x0 + (b[2] + 3) * k, y0 + 72 * k, k * 0.32, 1, 1, 1)
        end
        ui.draw_rect(x0 + 130 * k, y0 + 4 * k, 38 * k, 12 * k, 0.45, 0.45, 0.45, 1)
        ui.draw_text("Done", x0 + 141 * k, y0 + 13 * k, k * 0.34, 1, 1, 1)
        ui.draw_text(state.last or "", x0 + 8 * k, y0 + 82 * k, k * 0.32, 0.2, 0.2, 0.2)
    end,
    click = function(mx, my, x0, y0, k, x, y, z)
        local px, py = (mx - x0) / k, (my - y0) / k
        local text = typed or read(x, y, z)
        if px >= 130 and px < 168 and py >= 4 and py < 16 then
            mcl.ask_world("set_command", x, y, z, text)
            mcl.close_screen()
            return true
        end
        for _, b in ipairs(BUTTONS) do
            if px >= b[2] and px < b[2] + b[3] and py >= 63 and py < 76 then
                mcl.ask_world("set_command", x, y, z, text)
                mcl.ask_world("command_setting", x, y, z, b[1])
                return true
            end
        end
        return false
    end,
    char = function(codepoint)
        if typed and #typed < 200 and codepoint >= 32 and codepoint < 127 then typed = typed .. string.char(codepoint) end
        return true
    end,
    key = function(key, x, y, z)
        typed = typed or read(x, y, z)
        if key == ui.keys.BACKSPACE then typed = typed:sub(1, -2)
        elseif key == ui.keys.TAB then
            -- finish the command's name
            local start = typed:match("^/?(%a+)$")
            if start then
                local names = {}
                for n in pairs(COMMANDS) do if n:sub(1, #start) == start then names[#names + 1] = n end end
                table.sort(names)
                if names[1] then typed = names[1] .. " " end
            end
        elseif key == ui.keys.ENTER or key == ui.keys.KP_ENTER then
            mcl.ask_world("set_command", x, y, z, typed)
            mcl.close_screen()
        end
        return true
    end,
}
for name in pairs(KINDS) do mcl.register_screen(name, screen) end
-- its block changed under an open screen (a mode button): show the new one
function mcl.game_cmd.command_screen(x, y, z)
    local name = engine.get_block_name(x, y, z)
    if KINDS[name] then containers.open(x, y, z, name) end
end

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if KINDS[block] and not sneaking then
        if not repeat_click and engine.is_creative() then
            typed = read(x, y, z)
            containers.open(x, y, z, block)
        end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

-- ---- the cart with a command block: the same screen, opened by a right click on the cart ----
local cart_id, cart_text, cart_fresh
function mcl.world_cmd.set_cart(who, id, text)
    if not mcl.player_creative(who) or not (mcl.mine(who) or (engine.is_player_operator and engine.is_player_operator(who))) then return end
    local x, y, z = mcl.player_pos(who)
    if not x then return end
    for _, c in ipairs(entities.in_radius(x, y, z, 8, "mcl:command_block_minecart")) do
        if c.id == id then c.data.command = tostring(text):sub(1, 200) return end
    end
end
local function cart_scale(W, H) return math.max(1, math.floor(math.min(W / 200, H / 180))) end
mcl.register_window("cart_command", {
    title = "Command Block Minecart", tx = 8, ty = 5, h = 166, inv_y = 84,
    render = function(W, H)
        cart_fresh = nil
        local k = cart_scale(W, H)
        local x0, y0 = math.floor((W - 176 * k) / 2), math.floor((H - 100 * k) / 2)
        ui.draw_rect(0, 0, W, H, 0, 0, 0, 0.55)
        ui.draw_rect(x0, y0, 176 * k, 100 * k, 0.78, 0.78, 0.78, 1)
        ui.draw_rect(x0 + 7 * k, y0 + 20 * k, 162 * k, 62 * k, 0.05, 0.05, 0.05, 1)
        ui.draw_text("Command Block Minecart", x0 + 8 * k, y0 + 14 * k, k * 0.4, 0.2, 0.2, 0.2)
        local row, line = 0, ""
        for ch in ((cart_text or "") .. "_"):gmatch(".") do
            if ui.text_width(line .. ch, k * 0.4) > 154 * k then
                ui.draw_text(line, x0 + 11 * k, y0 + (31 + row * 10) * k, k * 0.4, 1, 1, 1)
                row, line = row + 1, ""
            end
            line = line .. ch
        end
        ui.draw_text(line, x0 + 11 * k, y0 + (31 + row * 10) * k, k * 0.4, 1, 1, 1)
        ui.draw_text("Enter saves, Escape leaves it as it was.", x0 + 8 * k, y0 + 93 * k, k * 0.34, 0.2, 0.2, 0.2)
    end,
    key = function(key, action)
        if not cart_id or key == ui.keys.ESCAPE then return false end
        if action == ui.actions.RELEASE then return true end
        if key == ui.keys.BACKSPACE then cart_text = cart_text:sub(1, -2)
        elseif key == ui.keys.ENTER or key == ui.keys.KP_ENTER then
            mcl.ask_world("set_cart", cart_id, cart_text)
            mcl.close_screen()
        end
        return true
    end,
    closed = function() cart_id = nil end,
})
function mcl.game_cmd.cart_screen(id, command)
    mcl.open_window("cart_command")
    if mcl.window_open("cart_command") then cart_id, cart_text, cart_fresh = id, tostring(command), true end
end
local previous_cart_char = on_char_input
function on_char_input(code, ...)
    if cart_id and mcl.window_open("cart_command") then
        if not cart_fresh and code >= 32 and code < 127 and #cart_text < 200 then cart_text = cart_text .. string.char(code) end
        return
    end
    if previous_cart_char then return previous_cart_char(code, ...) end
end

-- ---- /w: a word to one player ----
function mcl.world_cmd.whisper(who, to, text)
    for _, p in ipairs(entities.get_players()) do
        if p.name:lower() == tostring(to):lower() then
            mcl.tell(p.name, "say", who .. " whispers to you: " .. tostring(text):sub(1, 200))
            mcl.tell(who, "say", "You whisper to " .. p.name .. ": " .. tostring(text):sub(1, 200))
            return
        end
    end
    mcl.tell(who, "say", "There's nobody called " .. tostring(to))
end
local previous_chat = on_chat_command
function on_chat_command(text, ...)
    local to, words = tostring(text):match("^/?w%s+(%S+)%s+(.+)$")
    if to then mcl.ask_world("whisper", to, words) return true end
    if previous_chat then return previous_chat(text, ...) end
    return false
end

-- ---- game rules ----
-- doTileDrops / doMobLoot: nothing falls while the block or creature goes
local function without_drops(fn, ...)
    local drop = engine.drop_item
    engine.drop_item = function() end
    local ok, r = pcall(fn, ...)
    engine.drop_item = drop
    if not ok then error(r, 0) end
    return r
end
local previous_broken = on_block_broken
if previous_broken then
    function on_block_broken(...)
        if rule("doTileDrops") then return previous_broken(...) end
        return without_drops(previous_broken, ...)
    end
end
local previous_dig = on_dig_block
function on_dig_block(...)
    local handled = previous_dig and previous_dig(...)
    if not rule("doTileDrops") then return true end
    return handled
end
for name, def in pairs(entities._defs) do
    if name:find("^mcl:") then
        local death = def.on_death
        if death then
            def.on_death = function(...)
                if rule("doMobLoot") then return death(...) end
                return without_drops(death, ...)
            end
        end
    end
end
if loot and loot._entity_drops then
    local entity_drops = loot._entity_drops
    loot._entity_drops = function(kind, ...)
        if not rule("doMobLoot") and tostring(kind):find("^mcl:") then return {} end
        return entity_drops(kind, ...)
    end
end

do
-- 1.8's commands: /fill, /clone, /testforblocks, /replaceitem, /title, /particle,
-- /execute and /worldborder. (/blockdata, /entitydata, /stats and /trigger work on Minecraft's saved data tags,
-- which this game does not have.)
local json = require("json")
local floor, abs = math.floor, math.abs
local COMMANDS, select_players = mcl.commands, mcl.select_players
local LIMIT = 32768                        -- blocks one command may touch

local function coord(word, here)
    if not word then return nil end
    if word:sub(1, 1) == "~" then return here + (tonumber(word:sub(2)) or 0) end
    return tonumber(word)
end
local function cell(a, i, at)
    local x, y, z = coord(a[i], at[1]), coord(a[i + 1], at[2]), coord(a[i + 2], at[3])
    if x and y and z then return { floor(x), floor(y), floor(z) } end
end
local function known(name) return name == "air" or (name ~= nil and (engine.get_block_id(name) or 0) ~= 0) end
local function get(x, y, z) return engine.get_block_name(x, y, z) end
local function meta(x, y, z) return tonumber(engine.get_metadata(x, y, z)) or 0 end
local function put(x, y, z, name, m)
    if (m or 0) ~= 0 then engine.set_block_meta(x, y, z, name, m) else engine.set_block(x, y, z, name) end
    if mcl.redstone_update then mcl.redstone_update(x, y, z) end
end
local function box(a, b)
    local lo = { math.min(a[1], b[1]), math.min(a[2], b[2]), math.min(a[3], b[3]) }
    local hi = { math.max(a[1], b[1]), math.max(a[2], b[2]), math.max(a[3], b[3]) }
    return lo, hi, (hi[1] - lo[1] + 1) * (hi[2] - lo[2] + 1) * (hi[3] - lo[3] + 1)
end
local function each(lo, hi, fn)
    for x = lo[1], hi[1] do for y = lo[2], hi[2] do for z = lo[3], hi[3] do fn(x, y, z) end end end
end

function COMMANDS.fill(a, at)
    local p, q, name, how, only = cell(a, 1, at), cell(a, 4, at), a[7], a[8] or "replace", a[9]
    if not p or not q or not known(name) then return false, "fill <x y z> <x y z> <block> [replace|keep|hollow|outline|destroy]" end
    local lo, hi, n = box(p, q)
    if n > LIMIT then return false, "too many blocks (" .. n .. ", at most " .. LIMIT .. ")" end
    local done = 0
    each(lo, hi, function(x, y, z)
        local edge = x == lo[1] or x == hi[1] or y == lo[2] or y == hi[2] or z == lo[3] or z == hi[3]
        local old, new = get(x, y, z), name
        if how == "keep" and old ~= "air" then return end
        if how == "replace" and only and old ~= only then return end
        if how == "outline" and not edge then return end
        if how == "hollow" and not edge then new = "air" end
        if how == "destroy" and old ~= "air" then engine.drop_item(old, 1, x + 0.5, y + 0.3, z + 0.5) end
        if old ~= new then put(x, y, z, new); done = done + 1 end
    end)
    return done > 0, "filled " .. done .. " blocks"
end

local function compare(lo, hi, to, masked)
    local n = 0
    local same = true
    each(lo, hi, function(x, y, z)
        local name = get(x, y, z)
        if masked and name == "air" then return end
        local ox, oy, oz = to[1] + x - lo[1], to[2] + y - lo[2], to[3] + z - lo[3]
        if get(ox, oy, oz) ~= name or meta(ox, oy, oz) ~= meta(x, y, z) then same = false end
        n = n + 1
    end)
    return same, n
end
function COMMANDS.testforblocks(a, at)
    local p, q, to = cell(a, 1, at), cell(a, 4, at), cell(a, 7, at)
    if not (p and q and to) then return false, "testforblocks <x y z> <x y z> <to x y z> [masked]" end
    local lo, hi, n = box(p, q)
    if n > LIMIT then return false, "too many blocks" end
    local same, count = compare(lo, hi, to, a[10] == "masked")
    return same, same and (count .. " blocks match") or "they differ"
end

function COMMANDS.clone(a, at)
    local p, q, to, mask, mode = cell(a, 1, at), cell(a, 4, at), cell(a, 7, at), a[10] or "replace", a[11] or "normal"
    if not (p and q and to) then return false, "clone <x y z> <x y z> <to x y z> [replace|masked] [normal|move]" end
    local lo, hi, n = box(p, q)
    if n > LIMIT then return false, "too many blocks" end
    local copy = {}                       -- read it all first: the two boxes may overlap
    each(lo, hi, function(x, y, z)
        local data = engine.get_block_data and engine.get_block_data(x, y, z)
        copy[#copy + 1] = { x - lo[1], y - lo[2], z - lo[3], get(x, y, z), meta(x, y, z), data }
    end)
    if mode == "move" then each(lo, hi, function(x, y, z) put(x, y, z, "air") end) end
    local done = 0
    for _, c in ipairs(copy) do
        if not (mask == "masked" and c[4] == "air") then
            local x, y, z = to[1] + c[1], to[2] + c[2], to[3] + c[3]
            put(x, y, z, c[4], c[5])
            if type(c[6]) == "table" and next(c[6]) and engine.set_block_data then engine.set_block_data(x, y, z, c[6]) end
            done = done + 1
        end
    end
    return done > 0, "cloned " .. done .. " blocks"
end

-- ---- /replaceitem <who> <slot> <item> [count]: slot is slot.hotbar.0-8 or slot.armor.head|chest|legs|feet ----
function mcl.game_cmd.replace_item(slot, item, n)
    local k = tonumber(slot:match("^slot%.hotbar%.(%d)$"))
    if k then hotbar.set_slot(k + 1, item, item == "air" and 0 or n) return end
    local part = ({ head = "head", chest = "torso", legs = "legs", feet = "feet" })[slot:match("^slot%.armor%.(%a+)$") or ""]
    local s = part and mcl.armor and mcl.armor.slot(part)
    if s then
        if item == "air" then s.set(nil) else s.set({ name = item, count = 1, meta = "" }) end
    end
end
function COMMANDS.replaceitem(a, at)
    if a[1] == "entity" then table.remove(a, 1) end
    local who = select_players(a[1] or "", at)
    local slot, item = a[2] or "", (a[3] or ""):gsub("^minecraft:", "")
    if #who == 0 then return false, "nobody matched" end
    if not (slot:match("^slot%.hotbar%.[0-8]$") or slot:match("^slot%.armor%.%a+$")) or not known(item) then
        return false, "replaceitem <who> slot.hotbar.N|slot.armor.part <item> [count]"
    end
    for _, p in ipairs(who) do mcl.tell(p.name, "replace_item", slot, item, math.max(1, math.min(64, tonumber(a[4]) or 1))) end
    return true, "replaced"
end

-- ---- /title <who> title|subtitle|clear|times ----
local pending = {}                         -- who -> { sub, fade_in, stay, fade_out }
function COMMANDS.title(a, at)
    local who = select_players(a[1] or "", at)
    local what = a[2]
    if #who == 0 or not hud or not hud.title then return false, "nobody matched" end
    local text = table.concat(a, " ", 3)
    for _, p in ipairs(who) do
        local set = pending[p.name] or {}
        pending[p.name] = set
        if what == "title" then
            hud.title(p.name, text, set.sub or "", { duration = set.stay or 3.5, fade_in = set.fade_in, fade_out = set.fade_out })
            set.sub = nil
        elseif what == "subtitle" then set.sub = text
        elseif what == "times" then
            set.fade_in, set.stay, set.fade_out = (tonumber(a[3]) or 10) / 20, (tonumber(a[4]) or 70) / 20, (tonumber(a[5]) or 20) / 20
        elseif what == "clear" or what == "reset" then
            pending[p.name] = nil
            hud.title(p.name, "", "", { duration = 0.05 })
        else return false, "title <who> title|subtitle|times|clear" end
    end
    return true, "title " .. what
end

-- ---- /particle <name> <x y z> [count] ----
local PARTICLES = { flame = "particle_flame.png", smoke = "mcl_smoke_particle.png", heart = "mcl_heart_particle.png",
                    note = "mcl_note_particle.png", portal = "mcl_portal_particle_1.png" }
function mcl.game_cmd.particle(name, x, y, z, n, of)
    -- (1.9) "block <name>" / "item <name>": bits of that block's or item's own picture
    local dust = name == "fallingdust"
    local texture = PARTICLES[name] or ((name == "block" or name == "item" or dust) and mcl.pictures[of or ""])
    if not (particles and particles.spawn and texture) then return end
    for _ = 1, n do
        particles.spawn({ pos = { x + math.random() - 0.5, y + math.random() - 0.5, z + math.random() - 0.5 },
                          velocity = { (math.random() - 0.5) * (dust and 0.1 or 1), dust and 0 or math.random(), (math.random() - 0.5) * (dust and 0.1 or 1) },
                          gravity = dust and 6 or 0, collide = dust, texture = texture, size = dust and 0.08 or 0.15,
                          life = 1 + math.random() })
    end
end
function COMMANDS.particle(a, at)
    local p = cell(a, 2, at)
    local kind = a[1] or ""
    local use = "particle flame|smoke|heart|note|portal|block|item|fallingdust <x y z> [count] [player] [block or item]"
    local bits = kind == "block" or kind == "item" or kind == "fallingdust"
    if not (PARTICLES[kind] or bits) or not p then return false, use end
    local who, of = a[6], a[7]
    if bits and not mcl.pictures[of or ""] then return false, use end
    local n = math.max(1, math.min(100, tonumber(a[5]) or 8))
    if who and who ~= "@a" then
        local list = select_players(who, at)
        if #list == 0 then return false, "nobody matched" end
        for _, pl in ipairs(list) do mcl.tell(pl.name, "particle", kind, p[1] + 0.5, p[2] + 0.5, p[3] + 0.5, n, of or "") end
    else mcl.tell_all("particle", kind, p[1] + 0.5, p[2] + 0.5, p[3] + 0.5, n, of or "") end
    return true, "shown"
end

-- ---- /execute <who> <x y z> <command ...>: run it as each of them, from where they are ----
function COMMANDS.execute(a, at)
    local who = select_any(a[1] or "", at)
    if #who == 0 then return false, "nobody matched" end
    if (at.depth or 0) >= 4 then return false, "execute goes too deep" end
    local rest = table.concat(a, " ", 5)
    if rest == "" then return false, "execute <who> <x y z> <command>" end
    local done, said = false, ""
    for _, p in ipairs(who) do
        local x, y, z = coord(a[2], p.x), coord(a[3], p.y), coord(a[4], p.z)
        if not (x and y and z) then return false, "execute <who> <x y z> <command>" end
        local ok, what = mcl.run_command(rest, { x, y, z, who = not p.e and p.name or nil, self = p.e and p or nil, depth = (at.depth or 0) + 1 })
        done, said = done or ok, what
    end
    return done, said
end

-- ---- /worldborder: a square nobody can walk out of ----
local border                                -- { x, z, size }; false when there is none
local function read_border()
    if border == nil then
        local saved = mcl.load("mcl:border") or ""
        local ok, b = pcall(json.decode, saved ~= "" and saved or "{}")
        border = ok and type(b) == "table" and b.size and b or false
    end
    return border
end
function COMMANDS.worldborder(a, at)
    local b = read_border() or { x = 0, z = 0 }
    local what = a[1]
    if what == "set" and tonumber(a[2]) then b.size = tonumber(a[2])
    elseif what == "add" and tonumber(a[2]) then b.size = (b.size or 60000) + tonumber(a[2])
    elseif what == "center" and coord(a[2], at[1]) and coord(a[3], at[3]) then b.x, b.z = coord(a[2], at[1]), coord(a[3], at[3])
    elseif what == "get" then return b.size ~= nil, b.size and ("the border is " .. b.size .. " across") or "there is no border"
    elseif what == "off" then b.size = nil
    else return false, "worldborder set|add <size> | center <x z> | get | off" end
    if b.size then b.size = math.max(1, math.min(60000, b.size)) end
    border = b.size and b or false
    mcl.save("mcl:border", json.encode(b))
    return true, b.size and ("border " .. b.size .. " across, at " .. floor(b.x) .. " " .. floor(b.z)) or "border removed"
end
function mcl.game_cmd.border_wall(x, y, z, along_x)
    if not (particles and particles.spawn) then return end
    for i = -5, 5 do
        particles.spawn({ pos = { x + (along_x and i or 0), y + math.random() * 3, z + (along_x and 0 or i) }, gravity = 0,
                          velocity = { 0, 0.4, 0 }, texture = "mcl_portal_particle_1.png", size = 0.2, life = 0.8 })
    end
end
local since, shown = 0, 0
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not (mcl.playing() and mcl.authority()) then border = nil return end
    since, shown = since + (dt or 0), shown + (dt or 0)
    if since < 0.1 then return end
    since = 0
    local b = read_border()
    if not b then return end
    local half, wall = b.size / 2, shown >= 0.5
    if wall then shown = 0 end
    for _, p in ipairs(entities.get_players()) do
        local x = math.max(b.x - half + 0.3, math.min(b.x + half - 0.3, p.x))
        local z = math.max(b.z - half + 0.3, math.min(b.z + half - 0.3, p.z))
        if x ~= p.x or z ~= p.z then mcl.move_player(p.name, x, p.y, z) end
        if wall then
            if abs(abs(p.x - b.x) - half) < 6 then
                mcl.tell(p.name, "border_wall", b.x + (p.x > b.x and half or -half), p.y, p.z, false)
            end
            if abs(abs(p.z - b.z) - half) < 6 then
                mcl.tell(p.name, "border_wall", p.x, p.y, b.z + (p.z > b.z and half or -half), true)
            end
        end
    end
end
end

-- (1.8) /gamerule doEntityDrops: whether carts, boats, frames, paintings and stands leave themselves behind
local after_rules = on_chat_command
function on_chat_command(text, ...)
    local value = tostring(text):match("^/?gamerule%s+doEntityDrops%s*(%a*)%s*$")
    if value and (not engine.is_authority or engine.is_authority()) then
        if value == "true" or value == "false" then
            mcl.save("mcl:entity_drops", value)
            engine.set_shared("gamerule.doEntityDrops", value)
        end
        chat.send("doEntityDrops = " .. (rule("doEntityDrops") and "true" or "false"))
        return true
    end
    if after_rules then return after_rules(text, ...) end
    return false
end
local applied
local rules_update = on_update
function on_update(dt, ...)
    if rules_update then rules_update(dt, ...) end
    local w = mcl.playing() and mcl.authority() and engine.get_active_world and engine.get_active_world()
    if w ~= applied then
        applied = w
        if w then engine.set_shared("gamerule.doEntityDrops", mcl.load("mcl:entity_drops")) end
    end
end
for _, name in ipairs({ "mcl:minecart", "mcl:chest_minecart", "mcl:furnace_minecart", "mcl:tnt_minecart", "mcl:hopper_minecart",
                        "mcl:boat", "mcl:painting", "mcl:framed", "mcl:armor_stand" }) do
    local def = entities._defs[name]
    local punch = def and def.on_punch
    if punch then
        def.on_punch = function(...)
            if rule("doEntityDrops") then return punch(...) end
            return without_drops(punch, ...)
        end
    end
end

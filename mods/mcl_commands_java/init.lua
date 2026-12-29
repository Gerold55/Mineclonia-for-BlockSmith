-- SPDX-License-Identifier: LGPL-2.1-or-later
-- The commands Java Edition 1.15 has that were missing or took an older form: /me, /msg, /tag, /team,
-- /trigger, /enchant, /experience, /effect give|clear, /time, /replaceitem, /clear <item>, /give, /list,
-- /help, /spreadplayers, /stopsound, /forceload, /data modify, the whole /execute and the selectors'
-- tag=, team=, scores=, level=, gamemode= and sort=. They work from command blocks and functions, and
-- typed in the chat.
local floor, max, min, random = math.floor, math.max, math.min, math.random
local snbt = require("snbt")
local json = require("json")
local containers = require("containers")
local COMMANDS, S = mcl.commands, mcl.scoreboard

local function strip(word) return (tostring(word or ""):gsub("^minecraft:", ""):gsub("^mcl:", "")) end
local function coord(word, here)
    if not word then return nil end
    if word:sub(1, 1) == "~" then
        if word == "~" then return here end
        local off = tonumber(word:sub(2))
        return off and here + off
    end
    return tonumber(word)
end
local function is_coord(word) return word ~= nil and (word:find("^[~%^]") or tonumber(word)) and true or false end
local function any(word, at) return mcl.select_any(word or "", at) end
local function players(word, at)
    local out = {}
    for _, p in ipairs(any(word, at)) do if not p.e then out[#out + 1] = p end end
    return out
end
local function name_of(p)
    if not p.e then return p.name end
    return p.e.data.name or (p.name:sub(1, 1):upper() .. p.name:sub(2):gsub("_", " "))
end
local function names(list)
    local t = {}
    for _, p in ipairs(list) do t[#t + 1] = name_of(p) end
    if #t > 6 then return #t .. " entities" end
    return table.concat(t, ", ")
end
local function count_of(list) return #list == 1 and name_of(list[1]) or (#list .. " targets") end
-- who is running the command: an entry like a selector's, or nil (a command block)
local function myself(at)
    if at.self then return at.self end
    if at.who then
        for _, p in ipairs(entities.get_players()) do if p.name == at.who then return p end end
    end
end
local function sender(at)
    local m = myself(at)
    return m and name_of(m) or "@"
end
-- words that name people, in a message, become their names (as Minecraft does in /say)
local function spoken(a, from, at)
    local out = {}
    for i = from, #a do
        local w = a[i]
        if w:find("^@[parse]") then
            local who = any(w, at)
            if #who > 0 then w = names(who) end
        end
        out[#out + 1] = w
    end
    return table.concat(out, " ")
end

-- ---- chat ----
function COMMANDS.say(a, at)
    if #a == 0 then return false, "say <message>" end
    local text = "[" .. sender(at) .. "] " .. spoken(a, 1, at)
    mcl.tell_all("say", text)
    print("[Chat] " .. text)
    return true, ""
end
function COMMANDS.me(a, at)
    if #a == 0 then return false, "me <action>" end
    mcl.tell_all("say", "* " .. sender(at) .. " " .. spoken(a, 1, at))
    return true, ""
end
local function msg(a, at)
    local who = players(a[1], at)
    if #who == 0 then return false, "No player was found" end
    if #a < 2 then return false, "msg <player> <message>" end
    local text = spoken(a, 2, at)
    local from = myself(at)
    for _, p in ipairs(who) do
        mcl.tell(p.name, "said", sender(at) .. " whispers to you: " .. text, 0.66, 0.66, 0.66)
        if from and not from.e then mcl.tell(from.name, "said", "You whisper to " .. p.name .. ": " .. text, 0.66, 0.66, 0.66) end
    end
    return true, ""
end
COMMANDS.msg, COMMANDS.tell, COMMANDS.w = msg, msg, msg
function COMMANDS.list()
    local out = {}
    for _, p in ipairs(entities.get_players()) do out[#out + 1] = p.name end
    return true, "There are " .. #out .. " players online: " .. table.concat(out, ", ")
end
function COMMANDS.help(a)
    local out = {}
    for n in pairs(COMMANDS) do out[#out + 1] = "/" .. (n == "function_" and "function" or n) end
    table.sort(out)
    return true, "Commands (" .. #out .. "): " .. table.concat(out, " ")
end
-- (these are for operators: a command block's level is not high enough, in Minecraft too)
for _, n in ipairs({ "ban", "ban-ip", "banlist", "debug", "deop", "kick", "op", "pardon", "pardon-ip", "publish",
                     "save-all", "save-off", "save-on", "setidletimeout", "stop", "whitelist" }) do
    if not COMMANDS[n] then
        COMMANDS[n] = function() return false, "/" .. n .. " needs an operator: a command block can't run it (as in Minecraft)" end
    end
end

-- ---- tags ----
local function player_tags(name)
    local out = {}
    for t in tostring(mcl.load("mcl:tags:" .. name) or ""):gmatch("[^,]+") do out[t] = true end
    return out
end
local function tags_of(p)
    if not p.e then return player_tags(p.name) end
    local out = {}
    for t in tostring(p.e.data.tags or ""):gmatch("[^,]+") do out[t] = true end
    return out
end
local function keep_tags(p, set)
    local list = {}
    for t in pairs(set) do list[#list + 1] = t end
    table.sort(list)
    local text = table.concat(list, ",")
    if p.e then p.e.data.tags = text ~= "" and text or nil else mcl.save("mcl:tags:" .. p.name, text) end
end
function COMMANDS.tag(a, at)
    local who = any(a[1], at)
    if #who == 0 then return false, "No entity was found" end
    local what, tag = a[2], a[3]
    if what == "list" then
        local all, out = {}, {}
        for _, p in ipairs(who) do for t in pairs(tags_of(p)) do all[t] = true end end
        for t in pairs(all) do out[#out + 1] = t end
        table.sort(out)
        return true, count_of(who) .. " has " .. #out .. " tags: " .. table.concat(out, ", ")
    end
    if (what ~= "add" and what ~= "remove") or not tag or not tag:find("^[%w_%.%+%-]+$") then
        return false, "tag <targets> add|remove <name>, or tag <targets> list"
    end
    local n = 0
    for _, p in ipairs(who) do
        local set = tags_of(p)
        if what == "add" and not set[tag] then set[tag] = true keep_tags(p, set) n = n + 1
        elseif what == "remove" and set[tag] then set[tag] = nil keep_tags(p, set) n = n + 1 end
    end
    if n == 0 then return false, what == "add" and "Target either already has the tag or has too many tags" or "Target does not have this tag" end
    return true, (what == "add" and "Added tag '" or "Removed tag '") .. tag .. "' " .. (what == "add" and "to " or "from ") .. count_of(who)
end

-- ---- teams (kept with the scoreboard's) ----
local function team_of(p)
    S.load()
    if not p.e then return S.member[p.name] end
    return p.e.data.team
end
function COMMANDS.team(a, at)
    S.load()
    local what, name = a[1], a[2]
    local function old(...) return COMMANDS.scoreboard({ "teams", ... }, at) end
    if what == "list" then return old("list", name) end
    if what == "add" then
        local title = a[3] and table.concat(a, " ", 3)
        if title and title:sub(1, 1) == "{" then local j = json.decode(title) title = type(j) == "table" and j.text or title end
        return old("add", name, title and tostring(title):gsub('^"(.*)"$', "%1"))
    end
    if what == "remove" or what == "empty" then return old(what, name) end
    if what == "join" then
        if not S.teams[name or ""] then return false, "Unknown team '" .. tostring(name) .. "'" end
        local who = a[3] and any(a[3], at) or { myself(at) }
        if #who == 0 and a[3] and not a[3]:find("^@") then who = { { name = a[3] } } end
        if #who == 0 then return false, "No entity was found" end
        for _, p in ipairs(who) do
            if p.e then p.e.data.team = name else S.member[p.name] = name end
        end
        S.changed()
        return true, "Added " .. count_of(who) .. " to team [" .. name .. "]"
    end
    if what == "leave" then
        local who = a[2] and any(a[2], at) or { myself(at) }
        if #who == 0 then return false, "No entity was found" end
        for _, p in ipairs(who) do
            if p.e then p.e.data.team = nil else S.member[p.name] = nil end
        end
        S.changed()
        return true, "Removed " .. count_of(who) .. " from any team"
    end
    if what == "modify" then
        local option, value = a[3], a[4]
        if option == "displayName" and value then
            local t = S.teams[name or ""]
            if not t then return false, "Unknown team" end
            local text = table.concat(a, " ", 4)
            if text:sub(1, 1) == "{" then local j = json.decode(text) text = type(j) == "table" and j.text or text end
            t.title = tostring(text):gsub('^"(.*)"$', "%1"):sub(1, 32)
            S.changed()
            return true, "Updated the name of team [" .. name .. "]"
        end
        if option == "prefix" or option == "suffix" then
            local t = S.teams[name or ""]
            if not t then return false, "Unknown team '" .. tostring(name) .. "'" end
            local text = table.concat(a, " ", 4)
            if text:sub(1, 1) == "{" then local j = json.decode(text) text = type(j) == "table" and j.text or text end
            t[option] = tostring(text):gsub('^"(.*)"$', "%1"):gsub("|", ""):sub(1, 16)
            S.changed()
            return true, "Updated the " .. option .. " of team [" .. name .. "]"
        end
        local CHOICES = { nametagVisibility = { always = true, never = true, hideForOtherTeams = true, hideForOwnTeam = true },
                          collisionRule = { always = true, never = true, pushOtherTeams = true, pushOwnTeam = true } }
        if CHOICES[option or ""] then
            local t = S.teams[name or ""]
            if not t then return false, "Unknown team '" .. tostring(name) .. "'" end
            if not CHOICES[option][value or ""] then
                local list = {}
                for k in pairs(CHOICES[option]) do list[#list + 1] = k end
                table.sort(list)
                return false, "team modify <team> " .. option .. " " .. table.concat(list, "|")
            end
            t[option] = value
            S.changed()
            return true, "Updated " .. option .. " of team [" .. name .. "] to " .. value
        end
        local key = ({ color = "color", friendlyFire = "friendlyfire", seeFriendlyInvisibles = "seeFriendlyInvisibles" })[option or ""]
        if not key then return false, "team modify <team> color|friendlyFire|seeFriendlyInvisibles|displayName|prefix|suffix|nametagVisibility|collisionRule <value>" end
        return old("option", name, key, value)
    end
    return false, "team add|remove|join|leave|empty|list|modify ..."
end

-- ---- /trigger <objective> [add|set <n>] ----
function COMMANDS.trigger(a, at)
    local m = myself(at)
    if not m or m.e then return false, "A player is needed to run this command here" end
    S.load()
    local o = S.objectives[a[1] or ""]
    if not o or o.criteria ~= "trigger" then return false, "You can only trigger objectives of type 'trigger'" end
    local key = m.name .. "\n" .. a[1]
    if not S.enabled[key] then return false, "You can't trigger this objective yet" end
    local v, n = S.get(m.name, a[1]) or 0, a[3] and tonumber(a[3])
    if a[2] == "add" and n then v = v + floor(n)
    elseif a[2] == "set" and n then v = floor(n)
    elseif not a[2] then v = v + 1
    else return false, "trigger <objective> [add|set <value>]" end
    S.enabled[key] = nil
    S.set(m.name, a[1], v)
    return true, "Triggered [" .. o.title .. "]"
end

-- ---- selectors: tag=, team=, scores=, level=, gamemode= ----
local function negated(value)
    if value:sub(1, 1) == "!" then return value:sub(2), true end
    return value, false
end
local function in_range(n, text)
    local low, high = text:match("^(-?%d*)%.%.(-?%d*)$")
    if not low then return n == tonumber(text) end
    return (low == "" or n >= tonumber(low)) and (high == "" or n <= tonumber(high))
end
mcl.selector_filters.tag = function(p, value)
    local tag, no = negated(value)
    local set = tags_of(p)
    if tag == "" then return (next(set) == nil) ~= no end
    return (set[tag] == true) ~= no
end
mcl.selector_filters.team = function(p, value)
    local team, no = negated(value)
    local mine = team_of(p)
    if team == "" then return (mine == nil) ~= no end
    return (mine == team) ~= no
end
mcl.selector_filters.scores = function(p, value)
    local who = p.e and name_of(p) or p.name
    for obj, range in value:gmatch("([%w_%.:%-%+]+)%s*=%s*(-?[%d%.]+)") do
        local v = S.get(who, obj)
        if not v or not in_range(v, range) then return false end
    end
    return true
end
mcl.selector_filters.level = function(p, value)
    return not p.e and in_range(experience.get(p.name) or 0, value)
end
mcl.selector_filters.gamemode = function(p, value)
    local mode, no = negated(value)
    return not p.e and (mcl.player_mode(p.name) == mode) ~= no
end

-- ---- /enchant <targets> <enchantment> [level] ----
local function enchant_def(id)
    for _, e in ipairs(mcl.enchant_list) do if e.name == id then return e end end
end
local ENCHANT_ALIAS = { binding_curse = "binding_curse", vanishing_curse = "vanishing_curse", sweeping = "sweeping_edge" }
function mcl.game_cmd.enchant(id, level)
    local slot = hotbar.get_active_slot()
    local item, n = hotbar.get_slot(slot)
    local e = enchant_def(id)
    if not item or item == "" or item == "air" or (n or 0) < 1 then return chat.send("You are not holding an item", 1, 0.35, 0.35) end
    if not e or not mcl.enchant_takes(e, item) then return chat.send(item .. " cannot support that enchantment", 1, 0.35, 0.35) end
    hotbar.set_slot(slot, item, n, enchantments.with(hotbar.get_slot_meta(slot) or "", id, level))
end
function COMMANDS.enchant(a, at)
    local who = players(a[1], at)
    if #who == 0 then return false, "No player was found" end
    local id = strip(a[2])
    id = ENCHANT_ALIAS[id] or id
    local e = enchant_def(id)
    if not e then return false, "Unknown enchantment '" .. id .. "'" end
    local level = floor(tonumber(a[3]) or 1)
    if level < 1 or level > e.max then return false, level .. " is higher than the maximum level of " .. e.max .. " supported by that enchantment" end
    for _, p in ipairs(who) do mcl.tell(p.name, "enchant", id, level) end
    return true, "Applied enchantment " .. e.title .. " to " .. count_of(who) .. "'s item"
end

-- ---- /experience (and /xp) ----
local old_xp = COMMANDS.xp
function COMMANDS.experience(a, at)
    local what = a[1]
    if what ~= "add" and what ~= "set" and what ~= "query" then
        if old_xp then return old_xp(a, at) end
        return false, "experience add|set|query <targets> ..."
    end
    local who = players(a[2], at)
    if #who == 0 then return false, "No player was found" end
    if what == "query" then
        if #who > 1 then return false, "Only one player is allowed" end
        local level, into = experience.get(who[1].name)
        if a[3] == "levels" then return true, who[1].name .. " has " .. floor(level or 0) .. " experience levels" end
        if a[3] == "points" then return true, who[1].name .. " has " .. floor(into or 0) .. " experience points" end
        return false, "experience query <player> points|levels"
    end
    local n, unit = tonumber(a[3]), a[4] or "points"
    if not n or (unit ~= "points" and unit ~= "levels") then return false, "experience " .. what .. " <targets> <amount> [points|levels]" end
    n = floor(max(-1000000, min(1000000, n)))
    if what == "set" and n < 0 then return false, "The amount must not be negative" end
    for _, p in ipairs(who) do
        local level, into, _, total = experience.get(p.name)
        level, into, total = level or 0, into or 0, total or 0
        if unit == "levels" then
            experience.add_levels(p.name, what == "add" and n or n - level)
        elseif what == "set" then experience.set(p.name, max(0, total - into + n))
        else experience.set(p.name, max(0, total + n)) end
    end
    return true, (what == "add" and ("Gave " .. n .. " experience " .. unit .. " to ") or ("Set experience " .. unit .. " to " .. n .. " on ")) .. count_of(who)
end
COMMANDS.xp = COMMANDS.experience

-- ---- /effect give|clear ----
local old_effect = COMMANDS.effect
function COMMANDS.effect(a, at)
    local what = a[1]
    if what ~= "give" and what ~= "clear" then return old_effect(a, at) end
    local who = players(a[2] or "@s", at)
    if #who == 0 then return false, "No player was found (effects from commands go on players)" end
    local function find(word)
        local id = strip(word)
        for _, n in ipairs({ id, "mcl:" .. id, "base:" .. id }) do if effects.get_def(n) then return n end end
    end
    if what == "clear" then
        if a[3] then
            local id = find(a[3])
            if not id then return false, "Unknown effect '" .. a[3] .. "'" end
            for _, p in ipairs(who) do effects.remove(p.name, id) end
            return true, "Removed effect " .. strip(a[3]) .. " from " .. count_of(who)
        end
        for _, p in ipairs(who) do effects.clear(p.name) end
        return true, "Removed every effect from " .. count_of(who)
    end
    local id = find(a[3])
    if not id then return false, "Unknown effect '" .. tostring(a[3]) .. "'" end
    local seconds = max(1, min(1000000, floor(tonumber(a[4]) or 30)))
    local level = max(0, min(255, floor(tonumber(a[5]) or 0))) + 1
    for _, p in ipairs(who) do effects.apply(p.name, id, { duration = seconds, level = level, particles = a[6] ~= "true" }) end
    return true, "Applied effect " .. strip(a[3]) .. " to " .. count_of(who)
end

-- ---- time, difficulty ----
local old_time = COMMANDS.time
function COMMANDS.time(a, at)
    local ticks = floor(((sky.get_time() - 0.25) % 1) * 24000 + 0.5) % 24000
    if a[1] == "query" then
        local day = sky.get_day and floor(sky.get_day()) or 0
        local v = a[2] == "daytime" and ticks or a[2] == "gametime" and day * 24000 + ticks or a[2] == "day" and day
        if not v then return false, "time query daytime|gametime|day" end
        return true, "The time is " .. v
    end
    if a[1] == "add" then
        local n, unit = tostring(a[2] or ""):match("^([%d%.]+)([tsd]?)$")
        n = tonumber(n)
        if not n then return false, "time add <amount>[t|s|d]" end
        n = floor(n * (unit == "s" and 20 or unit == "d" and 24000 or 1))
        sky.add_time(n / 1000)                                       -- (1000 ticks make an hour)
        return true, "Set the time to " .. (ticks + n) % 24000
    end
    return old_time(a, at)
end
local old_difficulty = COMMANDS.difficulty
function COMMANDS.difficulty(a, at)
    if not a[1] then
        local now = difficulty.get and difficulty.get()
        return true, "The difficulty is " .. tostring(now or "normal")
    end
    return old_difficulty(a, at)
end

-- ---- leaving out who means yourself ----
local teleport = COMMANDS.teleport
function COMMANDS.teleport(a, at)
    local bare = a[1] and (#a == 1 or (is_coord(a[1]) and is_coord(a[2]) and is_coord(a[3])))
    if bare then
        if not myself(at) then return false, "A player or creature is needed: teleport <targets> <x> <y> <z>" end
        table.insert(a, 1, "@s")
    end
    return teleport(a, at)
end
local tp = COMMANDS.tp
function COMMANDS.tp(a, at)
    local bare = a[1] and (#a == 1 or (#a == 3 and is_coord(a[1])))
    if bare and myself(at) then table.insert(a, 1, "@s") end
    return tp(a, at)
end
local gamemode = COMMANDS.gamemode
function COMMANDS.gamemode(a, at)
    if a[1] and not a[2] and myself(at) then a[2] = "@s" end
    return gamemode(a, at)
end

-- ---- /give more than a stack; /clear <targets> [item] [most] ----
local give = COMMANDS.give
function COMMANDS.give(a, at)
    local count = floor(tonumber(a[3]) or 1)
    if count <= 64 then return give(a, at) end
    local left, done, said = min(count, 6400), false, ""
    while left > 0 do
        done, said = give({ a[1], a[2], tostring(min(64, left)) }, at)
        if not done then return done, said end
        left = left - 64
    end
    return true, "Gave " .. min(count, 6400) .. " " .. strip(a[2]) .. " to " .. count_of(players(a[1], at))
end
function mcl.game_cmd.clear_item(item, most)
    local n = mcl.remove_item(item, tonumber(most))
    if most == 0 then chat.send("Found " .. n .. " matching items") end
end
local clear = COMMANDS.clear
function COMMANDS.clear(a, at)
    if not a[2] then return clear(a, at) end
    local who = players(a[1], at)
    if #who == 0 then return false, "No player was found" end
    local item = mcl.known_name(a[2])
    if (engine.get_block_id(item) or 0) == 0 then return false, "Unknown item '" .. a[2] .. "'" end
    for _, p in ipairs(who) do mcl.tell(p.name, "clear_item", item, tonumber(a[3]) or -1) end
    return true, "Removed " .. item .. " from " .. count_of(who)
end

-- ---- /replaceitem entity|block ----
function mcl.game_cmd.offhand_item(item, n)
    if item == "air" then hotbar.set_offhand("") else hotbar.set_offhand(item, n, "") end
end
function mcl.game_cmd.inventory_item(slot, item, n) mcl.set_inventory(slot, item, n) end
local old_replace = COMMANDS.replaceitem
function COMMANDS.replaceitem(a, at)
    local use = "replaceitem entity <targets> <slot> <item> [count], or replaceitem block <x y z> container.<n> <item> [count]"
    if a[1] == "block" then
        local x, y, z = coord(a[2], at[1]), coord(a[3], at[2]), coord(a[4], at[3])
        if not (x and y and z) then return false, use end
        x, y, z = floor(x), floor(y), floor(z)
        local def = containers.defs[engine.get_block_name(x, y, z)]
        local list = def and def.lists and (def.lists.main and "main" or next(def.lists))
        if not list then return false, "That position is not a container" end
        local n = tonumber(tostring(a[5]):match("^s?l?o?t?%.?container%.(%d+)$"))
        local item = mcl.known_name(a[6])
        if not n then return false, use end
        if item ~= "air" and (engine.get_block_id(item) or 0) == 0 then return false, "Unknown item '" .. tostring(a[6]) .. "'" end
        local box = containers.at(x, y, z)
        if box:size(list) == 0 then box:resize(list, def.lists[list]) end
        if n >= box:size(list) then return false, "The container has no slot " .. n end
        if item == "air" then box:set_stack(list, n + 1, "", 0, "")
        else box:set_stack(list, n + 1, item, max(1, min(64, floor(tonumber(a[7]) or 1))), "") end
        return true, "Replaced a slot at " .. x .. ", " .. y .. ", " .. z
    end
    if a[1] ~= "entity" then return old_replace(a, at) end
    local who = players(a[2], at)
    if #who == 0 then return false, "No player was found" end
    local slot = tostring(a[3] or ""):gsub("^slot%.", "")
    local item = mcl.known_name(a[4])
    local n = max(1, min(64, floor(tonumber(a[5]) or 1)))
    if item ~= "air" and (engine.get_block_id(item) or 0) == 0 then return false, "Unknown item '" .. tostring(a[4]) .. "'" end
    local kind, num = slot:match("^(%a+)%.(%d+)$")
    for _, p in ipairs(who) do
        if slot == "weapon.offhand" then mcl.tell(p.name, "offhand_item", item, n)
        elseif kind == "inventory" or kind == "container" then
            num = tonumber(num)
            if num > 26 then return false, "Unknown slot '" .. slot .. "'" end
            mcl.tell(p.name, "inventory_item", num, item, n)
        elseif (kind == "hotbar" and tonumber(num) <= 8) or slot == "weapon" or slot == "weapon.mainhand"
            or slot:find("^armor%.%a+$") then
            if item == "air" then mcl.tell(p.name, "replace_item", slot:find("^armor") and ("slot." .. slot) or ("slot.hotbar." .. (num or 0)), "air", 0)
            else mcl.tell(p.name, "loot_slot", slot, item, n, "") end
        else return false, "Unknown slot '" .. slot .. "'" end
    end
    return true, "Replaced a slot on " .. count_of(who)
end

-- ---- /spreadplayers <x> <z> <spreadDistance> <maxRange> <respectTeams> <targets> ----
function COMMANDS.spreadplayers(a, at)
    local x, z = coord(a[1], at[1]), coord(a[2], at[3])
    local apart, range = tonumber(a[3]), tonumber(a[4])
    local under                                               -- (1.16: "under <maxHeight>" keeps them below it)
    if a[5] == "under" then
        under = tonumber(a[6])
        if not under then return false, "spreadplayers <x> <z> <spreadDistance> <maxRange> under <maxHeight> <respectTeams> <targets>" end
        table.remove(a, 5) table.remove(a, 5)
    end
    local teams, targets = a[5] == "true", a[6]
    if a[5] ~= "true" and a[5] ~= "false" then targets, teams = a[5], false end
    if not (x and z and apart and range and targets) or apart < 0 or range < apart + 1 then
        return false, "spreadplayers <x> <z> <spreadDistance> <maxRange> <respectTeams> <targets>"
    end
    range = min(range, 10000)
    local who = any(targets, at)
    if #who == 0 then return false, "No entity was found" end
    local placed, spot_of = {}, {}
    for _, p in ipairs(who) do
        local key = teams and team_of(p)
        local spot = key and spot_of[key]
        if not spot then
            for _ = 1, 60 do
                spot = { x + (random() * 2 - 1) * range, z + (random() * 2 - 1) * range }
                local clear_of = true
                for _, q in ipairs(placed) do if (q[1] - spot[1]) ^ 2 + (q[2] - spot[2]) ^ 2 < apart * apart then clear_of = false end end
                if clear_of then break end
            end
            placed[#placed + 1] = spot
            if key then spot_of[key] = spot end
        end
        local bx, bz = floor(spot[1]), floor(spot[2])
        local land = get_surface_height and get_surface_height(bx, bz) or floor(p.y)
        local h
        for y = min(255, max(land, floor(p.y)) + 64), 1, -1 do
            local n = engine.get_block_name(bx, y, bz)
            if n and n ~= "air" and n ~= "" then h = y break end
        end
        local to = max(h or land, h and 0 or land) + 1
        if under then                                         -- the highest floor with room for them, not above that
            local function open(yy) local n = engine.get_block_name(bx, yy, bz) return n == "air" or n == "" or n == nil end
            to = nil
            for yy = floor(min(255, under)), 1, -1 do
                if open(yy) and open(yy + 1) and not open(yy - 1) and engine.get_block_name(bx, yy - 1, bz) ~= "lava" then to = yy break end
            end
        end
        if to then mcl.move_selected(p, bx + 0.5, to, bz + 0.5) end
    end
    return true, "Spread " .. #who .. " entities around " .. floor(x) .. ", " .. floor(z)
end

-- ---- /stopsound <targets> [source] [sound] ----
local SOURCES = { music = "music", record = "music", ambient = "ambient", weather = "ambient", block = "effects",
    hostile = "effects", neutral = "effects", player = "effects", voice = "effects", master = "" }
function mcl.game_cmd.stop_sounds(group, name)
    if sound and sound.stop_all then sound.stop_all(group, name) end
    if group == "music" or group == "" then if sound and sound.stop_music then sound.stop_music(0.2) end end
end
function COMMANDS.stopsound(a, at)
    local who = players(a[1], at)
    if #who == 0 then return false, "No player was found" end
    local group = ""
    if a[2] and a[2] ~= "*" then
        group = SOURCES[a[2]]
        if not group then return false, "Unknown source '" .. a[2] .. "'" end
    end
    local name = a[3] and strip(a[3]):gsub("%.", "_") or ""
    for _, p in ipairs(who) do mcl.tell(p.name, "stop_sounds", group, name) end
    return true, name ~= "" and ("Stopped sound '" .. a[3] .. "'") or "Stopped all sounds"
end

-- ---- /forceload add|remove|query: chunks that stay loaded ----
function COMMANDS.forceload(a, at)
    if not (chunks and chunks.force_load) then return false, "This game cannot keep chunks loaded" end
    local what = a[1]
    local function forced()
        local out = {}
        for _, t in ipairs(chunks.list()) do if t.key:find("^mcl:forceload:") then out[#out + 1] = t end end
        return out
    end
    if what == "query" then
        if a[2] then
            local x, z = coord(a[2], at[1]), coord(a[3], at[3])
            if not (x and z) then return false, "forceload query [<x> <z>]" end
            local yes = chunks.is_forced(x, z)
            return yes, "Chunk at " .. floor(x / 16) .. ", " .. floor(z / 16) .. (yes and " is" or " is not") .. " marked for force loading"
        end
        local out = {}
        for _, t in ipairs(forced()) do out[#out + 1] = "[" .. floor(t.x / 16) .. ", " .. floor(t.z / 16) .. "]" end
        return #out > 0, #out > 0 and ("Forced chunks: " .. table.concat(out, ", ")) or "No chunks are force loaded"
    end
    if what == "remove" and a[2] == "all" then
        for _, t in ipairs(forced()) do chunks.release(t.key) end
        return true, "Unmarked all force loaded chunks"
    end
    if what ~= "add" and what ~= "remove" then return false, "forceload add|remove <x> <z> [<x> <z>], query, or remove all" end
    local x1, z1 = coord(a[2], at[1]), coord(a[3], at[3])
    if not (x1 and z1) then return false, "forceload " .. what .. " <x> <z> [<x> <z>]" end
    local x2, z2 = coord(a[4], at[1]) or x1, coord(a[5], at[3]) or z1
    local cx1, cx2 = floor(min(x1, x2) / 16), floor(max(x1, x2) / 16)
    local cz1, cz2 = floor(min(z1, z2) / 16), floor(max(z1, z2) / 16)
    if (cx2 - cx1 + 1) * (cz2 - cz1 + 1) > 256 then return false, "Too many chunks (at most 256)" end
    local n = 0
    for cx = cx1, cx2 do for cz = cz1, cz2 do
        local key = "mcl:forceload:" .. cx .. ":" .. cz
        if what == "add" then if chunks.force_load(key, cx * 16 + 8, cz * 16 + 8, 0) then n = n + 1 end
        elseif chunks.release(key) then n = n + 1 end
    end end
    if n == 0 then return false, "No chunks were " .. (what == "add" and "marked" or "unmarked") end
    return true, (what == "add" and "Marked " or "Unmarked ") .. n .. " chunk(s) " .. (what == "add" and "to be" or "from being") .. " force loaded"
end

-- ---- /data modify ----
local function id_of(word) return word:find(":") and word or "minecraft:" .. word end
-- one side of a modify: the whole tree of a block, an entity or a storage, how many words it took,
-- and how to write it back
local function tree(a, i, at)
    local kind = a[i]
    if kind == "storage" then
        if not a[i + 1] then return nil, "data: a storage id is needed" end
        local key = "mcl:storage:" .. id_of(a[i + 1])
        local text = mcl.load(key) or ""
        local t = text ~= "" and snbt.decode(text) or nil
        t = type(t) == "table" and t or {}
        return t, i + 2, function() mcl.save(key, next(t) and snbt.encode(t) or "") end, "storage " .. id_of(a[i + 1])
    elseif kind == "block" then
        local x, y, z = coord(a[i + 1], at[1]), coord(a[i + 2], at[2]), coord(a[i + 3], at[3])
        if not (x and y and z) then return nil, "data: <x> <y> <z> is needed" end
        x, y, z = floor(x), floor(y), floor(z)
        local t = mcl.block_nbt(x, y, z)
        if not t then return nil, "The target block is not a block entity" end
        local before = mcl.block_nbt(x, y, z)
        return t, i + 4, function() mcl.set_block_nbt(x, y, z, t, before) end, "block " .. x .. ", " .. y .. ", " .. z
    elseif kind == "entity" then
        local who = any(a[i + 1], at)
        if #who ~= 1 then return nil, #who == 0 and "No entity was found" or "Only one entity is allowed" end
        local p = who[1]
        local t = mcl.entity_nbt(p)
        return t, i + 2, p.e and function(top) mcl.apply_entity_nbt(p.e, { [top] = t[top] }) end or nil, name_of(p)
    end
    return nil, "data: block, entity or storage"
end
local function walk(t, parts)                       -- the table holding the last part of a path, and its key
    for i = 1, #parts do
        local key = parts[i].key
        if not key then
            local n = parts[i].index
            if not n then return nil end
            key = n < 0 and #t + n + 1 or n + 1
        end
        if i == #parts then return t, key end
        if type(t[key]) ~= "table" then t[key] = {} end
        t = t[key]
    end
end
local data = COMMANDS.data
function COMMANDS.data(a, at)
    if a[1] ~= "modify" then return data(a, at) end
    local use = "data modify block|entity|storage <target> <path> append|prepend|insert <i>|merge|set value <value> | from <source> <path>"
    local t, i, write, label = tree(a, 2, at)
    if not t then return false, i end
    if not write then return false, "Unable to modify player data" end
    local parts = a[i] and snbt.path(a[i])
    if not parts then return false, use end
    local op, index = a[i + 1], nil
    i = i + 2
    if op == "insert" then index, i = tonumber(a[i]), i + 1 end
    if not ({ append = 1, prepend = 1, insert = 1, merge = 1, set = 1 })[op or ""] or (op == "insert" and not index) then return false, use end
    local value
    if a[i] == "value" then
        value = snbt.decode(table.concat(a, " ", i + 1))
    elseif a[i] == "from" then
        local from, j = tree(a, i + 1, at)
        if not from then return false, j end
        if a[j] then
            local path = snbt.path(a[j])
            local found, n = snbt.get(from, path or {})
            if not path or n == 0 then return false, "Found no elements matching " .. a[j] end
            value = found
        else value = from end
        if type(value) == "table" then value = snbt.decode(snbt.encode(value)) end      -- (a copy of it)
    end
    if value == nil then return false, use end
    local into, key = walk(t, parts)
    if not into then return false, "Bad path " .. a[i] end
    if op == "set" then into[key] = value
    elseif op == "merge" then
        if type(value) ~= "table" or snbt.is_list(value) then return false, "Expected object" end
        if type(into[key]) ~= "table" then into[key] = {} end
        for k, v in pairs(value) do into[key][k] = v end
    else
        local list = into[key]
        if list == nil then list = snbt.list() into[key] = list end
        if type(list) ~= "table" or not (snbt.is_list(list) or #list > 0 or next(list) == nil) then return false, "Expected list" end
        local n = op == "append" and #list + 1 or op == "prepend" and 1 or (index < 0 and #list + index + 2 or index + 1)
        if n < 1 or n > #list + 1 then return false, "List index out of range" end
        table.insert(list, n, value)
    end
    write(parts[1].key)
    return true, "Modified data of " .. label
end

-- ---- /execute ----
local CHAIN = { as = true, at = true, positioned = true, rotated = true, facing = true, align = true, anchored = true,
                ["in"] = true, ["if"] = true, unless = true, store = true, run = true }
local DIMENSIONS = { overworld = "overworld", the_nether = "mcl:nether", nether = "mcl:nether", the_end = "mcl:end", ["end"] = "mcl:end" }
local function rotation_of(p)                 -- engine degrees
    if p.e then return p.e:get_yaw() or 0, 0 end
    if p.name == engine.get_player_name() and engine.get_player_look then return engine.get_player_look() end
    return p.yaw or 0, p.pitch or 0
end
local function eyes(p) return p.e and 0.9 or 1.62 end
local function copy(c)
    local n = {}
    for k, v in pairs(c) do n[k] = v end
    n.stores = { table.unpack(c.stores) }
    return n
end
local function at_of(c)
    return { c.x, c.y, c.z, who = c.who, self = c.self, yaw = c.yaw, pitch = c.pitch, depth = c.depth }
end
-- x y z from here: numbers, ~ offsets, or ^left ^up ^forward
local function point(a, i, c)
    local w1, w2, w3 = a[i], a[i + 1], a[i + 2]
    if not (w1 and w2 and w3) then return nil end
    if w1:sub(1, 1) == "^" then
        local l, u, f = tonumber(w1:sub(2)) or 0, tonumber(w2:sub(2)) or 0, tonumber(w3:sub(2)) or 0
        local yaw, pitch = c.yaw, c.pitch
        if not yaw then
            local m = myself(at_of(c))
            if m then yaw, pitch = rotation_of(m) end
        end
        local y, p = math.rad(yaw or 90), math.rad(pitch or 0)
        local up = c.anchor == "eyes" and c.self_eyes or 0
        return c.x + f * math.cos(y) * math.cos(p) + l * math.sin(y) - u * math.cos(y) * math.sin(p),
               c.y + up + f * math.sin(p) + u * math.cos(p),
               c.z + f * math.sin(y) * math.cos(p) - l * math.cos(y) - u * math.sin(y) * math.sin(p)
    end
    local x, y, z = coord(w1, c.x), coord(w2, c.y), coord(w3, c.z)
    if x and y and z then return x, y, z end
end
local function block_is(x, y, z, word)
    local name, state = tostring(word):match("^([^%[{]+)(.*)$")
    if not name then return false end
    local here = engine.get_block_name(x, y, z)
    if name:sub(1, 1) == "#" then                                     -- (a block tag)
        return here ~= "air" and mcl.tagged ~= nil and mcl.tagged("blocks", name:sub(2), here)
    end
    return here == mcl.known_name(name) and (state == "" or here ~= "air")
end
-- a condition starting at a[i] -> passes, how many it found, the word after it (or nil, why)
local function condition(a, i, c)
    local kind = a[i]
    if kind == "entity" then
        local n = #any(a[i + 1], at_of(c))
        return n > 0, n, i + 2
    elseif kind == "block" then
        local x, y, z = point(a, i + 1, c)
        if not x or not a[i + 4] then return nil, "execute if block <x y z> <block>" end
        local ok = block_is(floor(x), floor(y), floor(z), a[i + 4])
        return ok, ok and 1 or 0, i + 5
    elseif kind == "blocks" then
        local x1, y1, z1 = point(a, i + 1, c)
        local x2, y2, z2 = point(a, i + 4, c)
        local x, y, z = point(a, i + 7, c)
        local mode = a[i + 10]
        if not (x1 and x2 and x) or (mode ~= "all" and mode ~= "masked") then return nil, "execute if blocks <begin> <end> <destination> all|masked" end
        x1, y1, z1, x2, y2, z2 = floor(x1), floor(y1), floor(z1), floor(x2), floor(y2), floor(z2)
        local lx, ly, lz = min(x1, x2), min(y1, y2), min(z1, z2)
        local sx, sy, sz = math.abs(x2 - x1), math.abs(y2 - y1), math.abs(z2 - z1)
        if (sx + 1) * (sy + 1) * (sz + 1) > 32768 then return nil, "Too many blocks in the specified area" end
        local n = 0
        for dx = 0, sx do for dy = 0, sy do for dz = 0, sz do
            local from = engine.get_block_name(lx + dx, ly + dy, lz + dz)
            if mode == "all" or from ~= "air" then
                local bx, by, bz = floor(x) + dx, floor(y) + dy, floor(z) + dz
                if engine.get_block_name(bx, by, bz) ~= from
                   or engine.get_metadata(bx, by, bz) ~= engine.get_metadata(lx + dx, ly + dy, lz + dz) then
                    return false, 0, i + 11
                end
                n = n + 1
            end
        end end end
        return true, n, i + 11
    elseif kind == "data" then
        local t, j = tree(a, i + 1, at_of(c))
        local path = type(j) == "number" and a[j] and snbt.path(a[j])
        if not t then return false, 0, i + (a[i + 1] == "block" and 6 or 4) end
        if not path then return nil, "execute if data block|entity|storage <target> <path>" end
        local _, n = snbt.get(t, path)
        return n > 0, n, j + 1
    elseif kind == "predicate" then
        if not a[i + 1] then return nil, "execute if predicate <id>" end
        local ok = mcl.predicate_holds(a[i + 1], myself(at_of(c)), at_of(c))
        return ok, ok and 1 or 0, i + 2
    elseif kind == "score" then
        S.load()
        local at = at_of(c)
        local function holder(w)
            if w and w:find("^@") then local f = any(w, at)[1] return f and name_of(f) end
            return w
        end
        local v = S.get(holder(a[i + 1]) or "", a[i + 2] or "")
        local op = a[i + 3]
        if op == "matches" and a[i + 4] then
            local ok = v ~= nil and in_range(v, a[i + 4])
            return ok, ok and 1 or 0, i + 5
        end
        local w = S.get(holder(a[i + 4]) or "", a[i + 5] or "")
        local tests = { ["<"] = function(x, y) return x < y end, ["<="] = function(x, y) return x <= y end,
            ["="] = function(x, y) return x == y end, [">="] = function(x, y) return x >= y end, [">"] = function(x, y) return x > y end }
        if not tests[op or ""] then return nil, "execute if score <target> <objective> <|<=|=|>=|> <source> <objective>, or matches <range>" end
        local ok = v ~= nil and w ~= nil and tests[op](v, w)
        return ok, ok and 1 or 0, i + 6
    end
    return nil, "execute if block|blocks|data|entity|predicate|score ..."
end
-- where a result goes: returns the word after it and a function taking the number
local function store(a, i, c)
    local how, kind = a[i], a[i + 1]
    if how ~= "result" and how ~= "success" then return nil, "execute store result|success ..." end
    local at = at_of(c)
    local put, after
    if kind == "score" then
        local who, obj = a[i + 2], a[i + 3]
        S.load()
        if not S.objectives[obj or ""] then return nil, "Unknown scoreboard objective '" .. tostring(obj) .. "'" end
        local list = {}
        if who and who:find("^@") then for _, p in ipairs(any(who, at)) do list[#list + 1] = name_of(p) end
        elseif who then list = { who } end
        put = function(n) for _, w in ipairs(list) do S.set(w, obj, floor(n)) end end
        after = i + 4
    elseif kind == "bossbar" then
        local id, field = a[i + 2], a[i + 3]
        if field ~= "value" and field ~= "max" then return nil, "execute store ... bossbar <id> value|max" end
        put = function(n) COMMANDS.bossbar({ "set", id, field, tostring(floor(n)) }, at) end
        after = i + 4
    else
        local t, j, write = tree(a, i + 1, at)
        if not t then return nil, j end
        local path, numtype, scale = a[j] and snbt.path(a[j]), a[j + 1], tonumber(a[j + 2])
        if not (write and path and numtype and scale) then return nil, "execute store ... <path> byte|short|int|long|float|double <scale>" end
        put = function(n)
            n = n * scale
            if numtype ~= "float" and numtype ~= "double" then n = floor(n) end
            local fresh, _, write2 = tree(a, i + 1, at)
            if not fresh then return end
            local into, key = walk(fresh, path)
            if into then into[key] = n write2(path[1].key) end
        end
        after = j + 3
    end
    return after, function(done, said)
        local n = done and 1 or 0
        if how == "result" and done then for found in tostring(said):gmatch("%-?%d+%.?%d*") do n = tonumber(found) or n end end
        put(n)
    end
end
local function chain(a, i, c)
    local sub = a[i]
    local function each(list, apply)
        local done, said = false, ""
        for _, p in ipairs(list) do
            local n = copy(c)
            local nxt = apply(n, p)
            local ok, what = chain(a, nxt, n)
            done, said = done or ok, what
        end
        return done, said
    end
    if sub == "run" then
        if not a[i + 1] then return false, "execute ... run <command>" end
        local done, said = mcl.run_command(table.concat(a, " ", i + 1), at_of(c))
        for _, s in ipairs(c.stores) do s(done, said) end
        return done, said
    elseif sub == "as" then
        return each(any(a[i + 1], at_of(c)), function(n, p)
            n.self, n.who, n.self_eyes = p.e and p or nil, not p.e and p.name or nil, eyes(p)
            return i + 2
        end)
    elseif sub == "at" then
        return each(any(a[i + 1], at_of(c)), function(n, p)
            n.x, n.y, n.z = p.x, p.y, p.z
            n.yaw, n.pitch = rotation_of(p)
            return i + 2
        end)
    elseif sub == "positioned" then
        if a[i + 1] == "as" then
            return each(any(a[i + 2], at_of(c)), function(n, p) n.x, n.y, n.z = p.x, p.y, p.z return i + 3 end)
        end
        local x, y, z = point(a, i + 1, c)
        if not x then return false, "execute positioned <x y z> | positioned as <targets>" end
        c.x, c.y, c.z, c.anchor = x, y, z, nil
        return chain(a, i + 4, c)
    elseif sub == "rotated" then
        if a[i + 1] == "as" then
            return each(any(a[i + 2], at_of(c)), function(n, p) n.yaw, n.pitch = rotation_of(p) return i + 3 end)
        end
        -- (Minecraft counts yaw from south and pitch downwards; the engine from east and upwards)
        local yaw = coord(a[i + 1], (c.yaw or 90) - 90)
        local pitch = coord(a[i + 2], -(c.pitch or 0))
        if not (yaw and pitch) then return false, "execute rotated <yaw> <pitch> | rotated as <targets>" end
        c.yaw, c.pitch = yaw + 90, -pitch
        return chain(a, i + 3, c)
    elseif sub == "facing" then
        local function turn(n, x, y, z)
            local up = n.anchor == "eyes" and n.self_eyes or 0
            local dx, dy, dz = x - n.x, y - (n.y + up), z - n.z
            n.yaw, n.pitch = math.deg(math.atan(dz, dx)), math.deg(math.atan(dy, math.sqrt(dx * dx + dz * dz)))
        end
        if a[i + 1] == "entity" then
            local feature = a[i + 3]
            if feature ~= "eyes" and feature ~= "feet" then return false, "execute facing entity <targets> eyes|feet" end
            return each(any(a[i + 2], at_of(c)), function(n, p)
                turn(n, p.x, p.y + (feature == "eyes" and eyes(p) or 0), p.z)
                return i + 4
            end)
        end
        local x, y, z = point(a, i + 1, c)
        if not x then return false, "execute facing <x y z> | facing entity <targets> eyes|feet" end
        turn(c, x, y, z)
        return chain(a, i + 4, c)
    elseif sub == "align" then
        local axes = a[i + 1] or ""
        if not axes:find("^[xyz]+$") then return false, "execute align <axes>" end
        if axes:find("x") then c.x = floor(c.x) end
        if axes:find("y") then c.y = floor(c.y) end
        if axes:find("z") then c.z = floor(c.z) end
        return chain(a, i + 2, c)
    elseif sub == "anchored" then
        if a[i + 1] ~= "eyes" and a[i + 1] ~= "feet" then return false, "execute anchored eyes|feet" end
        c.anchor = a[i + 1]
        local m = myself(at_of(c))
        c.self_eyes = m and eyes(m) or 0
        return chain(a, i + 2, c)
    elseif sub == "in" then
        local dim = DIMENSIONS[strip(a[i + 1])]
        if not dim then return false, "Unknown dimension '" .. tostring(a[i + 1]) .. "'" end
        local now = dimensions.current and dimensions.current() or "overworld"
        if now == "" then now = "overworld" end
        if dim == now or not dimensions.run_in then
            if dim ~= now then return false, "That dimension cannot be reached from here" end
            return chain(a, i + 2, c)
        end
        local done, said = false, "That dimension cannot be reached from here"
        dimensions.run_in(dim, function() done, said = chain(a, i + 2, c) end)
        return done, said
    elseif sub == "if" or sub == "unless" then
        local ok, n, after = condition(a, i + 1, c)
        if ok == nil then return false, n end
        local pass = ok == (sub == "if")
        if not a[after] then
            local said = pass and ("Test passed" .. (sub == "if" and n > 0 and (", count: " .. n) or "")) or "Test failed"
            for _, s in ipairs(c.stores) do s(pass, said) end
            return pass, said
        end
        if not pass then
            for _, s in ipairs(c.stores) do s(false, "0") end
            return false, "Test failed"
        end
        return chain(a, after, c)
    elseif sub == "store" then
        local after, put = store(a, i + 1, c)
        if not after then return false, put end
        c.stores[#c.stores + 1] = put
        return chain(a, after, c)
    end
    return false, "execute as|at|positioned|rotated|facing|align|anchored|in|if|unless|store ... run <command>"
end
local old_execute = COMMANDS.execute
function COMMANDS.execute(a, at)
    if (at.depth or 0) >= 8 then return false, "execute goes too deep" end
    if not CHAIN[a[1] or ""] then return old_execute(a, at) end          -- (the 1.8 form)
    local m = at.self
    return chain(a, 1, { x = at[1], y = at[2], z = at[3], who = at.who, self = m, yaw = at.yaw, pitch = at.pitch,
                         depth = (at.depth or 0) + 1, stores = {} })
end

-- ---- /locate, /particle, /summon: what a command block still lacked ----
function COMMANDS.locate(a, at)
    local said = mcl.locate_text(a[1] or "", at[1], at[3])
    return said:find("^Located") ~= nil, said
end
local particle = COMMANDS.particle
function COMMANDS.particle(a, at)
    if a[1] then a[1] = strip(a[1]) end
    return particle(a, at)
end
local summon = COMMANDS.summon
local THINGS = {
    tnt = function(x, y, z) explosions.prime(floor(x), floor(y), floor(z), { power = 4, breaks_blocks = true, fuse = 4, drops = 1 }) end,
    lightning_bolt = function(x, y, z) mcl.strike(floor(x), floor(y), floor(z)) end,
    experience_orb = function(x, y, z, nbt) experience.drop(x, y, z, max(1, floor(tonumber(nbt.Value) or 1))) end,
    item = function(x, y, z, nbt)
        local stack = type(nbt.Item) == "table" and nbt.Item or {}
        local name = mcl.known_name(stack.id)
        if (engine.get_block_id(name) or 0) == 0 then return "summon item <x y z> {Item:{id:\"minecraft:stone\",Count:1b}}" end
        engine.drop_item(name, max(1, min(64, floor(tonumber(stack.Count) or 1))), x, y, z)
    end,
    arrow = function(x, y, z, nbt)
        local m = type(nbt.Motion) == "table" and nbt.Motion or { 0, -0.1, 0 }
        local dx, dy, dz = tonumber(m[1]) or 0, tonumber(m[2]) or 0, tonumber(m[3]) or 0
        local speed = math.sqrt(dx * dx + dy * dy + dz * dz)
        if speed == 0 then dy, speed = -1, 1 end
        ranged.shoot("mcl:arrow", "", { x, y, z }, { dx / speed, dy / speed, dz / speed }, { speed = max(1, speed * 20), spread = 0 })
    end,
    falling_block = function(x, y, z, nbt)
        local state = type(nbt.BlockState) == "table" and nbt.BlockState or {}
        local name = mcl.known_name(state.Name or "sand")
        if (engine.get_block_id(name) or 0) == 0 then return "Unknown block " .. tostring(state.Name) end
        engine.set_block(floor(x), floor(y), floor(z), name)
    end,
}
function COMMANDS.summon(a, at)
    local kind = strip(a[1])
    local make = THINGS[kind]
    if not make then return summon(a, at) end
    local x, y, z = coord(a[2], at[1]) or at[1], coord(a[3], at[2]) or (at[2] + 1), coord(a[4], at[3]) or at[3]
    local nbt = a[5] and snbt.decode(table.concat(a, " ", 5))
    local why = make(x, y, z, type(nbt) == "table" and nbt or {})
    if why then return false, why end
    return true, "Summoned new " .. kind
end

-- ---- typed in the chat ----
local ANYONE = { me = true, msg = true, tell = true, w = true, list = true, trigger = true }
local BUILDERS = { say = true, tag = true, team = true, enchant = true, experience = true, xp = true, effect = true,
                   execute = true, replaceitem = true, spreadplayers = true, forceload = true, stopsound = true, data = true }
local function may(who)
    return mcl.mine(who) and engine.is_creative() or mcl.player_creative(who)
        or (engine.is_player_operator and engine.is_player_operator(who)) or false
end
function mcl.world_cmd.run_java(who, text)
    text = tostring(text)
    local word = text:match("^/?([%a%-]+)")
    if not COMMANDS[word or ""] or not (ANYONE[word] or may(who)) then return end
    for _, p in ipairs(entities.get_players()) do
        if p.name == who then
            local _, said = mcl.run_command(text, { p.x, p.y, p.z, who = who })
            if said and said ~= "" then mcl.tell(who, "say", said) end
        end
    end
end
local previous = on_chat_command
function on_chat_command(text, player, is_operator, reply, ...)
    local word = tostring(text):match("^/?([%a%-]+)")
    -- (a player's own game: a server's console has no body to run these from)
    if word and (ANYONE[word] or (BUILDERS[word] and (engine.is_creative() or is_operator))) and engine.get_player_name() ~= "" then
        mcl.ask_world("run_java", tostring(text):sub(1, 256))
        return true
    end
    if previous then return previous(text, player, is_operator, reply, ...) end
    return false
end
if chat and chat.register_command then
    for _, c in ipairs({
        { "me", "/me <action>", "Says what you are doing" }, { "msg", "/msg <player> <message>", "A private message" },
        { "tag", "/tag <targets> add|remove|list [name]", "Marks players and creatures (creative)" },
        { "team", "/team add|remove|join|leave|empty|list|modify ...", "Teams (creative)" },
        { "trigger", "/trigger <objective> [add|set <n>]", "Uses a trigger objective" },
        { "enchant", "/enchant <targets> <enchantment> [level]", "Enchants what they hold (creative)" },
        { "experience", "/experience add|set|query <targets> ...", "Experience (creative)" },
        { "forceload", "/forceload add|remove|query ...", "Keeps chunks loaded (creative)" },
        { "stopsound", "/stopsound <targets> [source] [sound]", "Stops sounds (creative)" },
        { "list", "/list", "Who is here" },
    }) do chat.register_command(c[1], c[2], c[3]) end
end

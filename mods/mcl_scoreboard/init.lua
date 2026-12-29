-- The scoreboard (1.5): /scoreboard objectives, players and teams. Kept with the world by whoever runs it; what
-- is on show goes to everyone as shared values, and each player's screen draws it.
local floor, max, min = math.floor, math.max, math.min
local S = { objectives = {}, order = {}, scores = {}, display = {}, teams = {}, member = {} }
mcl.scoreboard = S

local CRITERIA = { trigger = true, dummy = true, deathCount = true, playerKillCount = true, totalKillCount = true, health = true }
local COLORS = { black = "000000", dark_blue = "0000aa", dark_green = "00aa00", dark_aqua = "00aaaa", dark_red = "aa0000",
    dark_purple = "aa00aa", gold = "ffaa00", gray = "aaaaaa", dark_gray = "555555", blue = "5555ff", green = "55ff55",
    aqua = "55ffff", red = "ff5555", light_purple = "ff55ff", yellow = "ffff55", white = "ffffff", reset = "" }
local SLOT_NAMES = { sidebar = true, list = true, belowName = true }

-- ---- keeping it (where the world runs) ----
local loaded = false
local function enc(v) return (tostring(v):gsub("[%%\t\n|]", function(c) return ("%%%02x"):format(c:byte()) end)) end
local function dec(v) return (v:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
local function save()
    local out = {}
    local function row(...)
        local t = { ... }
        for i = 1, #t do t[i] = enc(t[i]) end
        out[#out + 1] = table.concat(t, "\t")
    end
    for _, n in ipairs(S.order) do row("o", n, S.objectives[n].criteria, S.objectives[n].title) end
    for who, list in pairs(S.scores) do for obj, v in pairs(list) do row("s", who, obj, v) end end
    for slot, obj in pairs(S.display) do row("d", slot, obj) end
    for name, t in pairs(S.teams) do
        row("t", name, t.title, t.color, t.friendlyfire and "1" or "0", t.seeFriendlyInvisibles and "1" or "0",
            t.prefix or "", t.suffix or "", t.nametagVisibility or "always", t.collisionRule or "always")
    end
    for who, team in pairs(S.member) do row("m", who, team) end
    engine.set_storage("mcl:scoreboard", table.concat(out, "\n"))
end
local function load()
    if loaded then return end
    loaded = true
    for line in (engine.get_storage("mcl:scoreboard") or ""):gmatch("[^\n]+") do
        local t = {}
        for f in (line .. "\t"):gmatch("([^\t]*)\t") do t[#t + 1] = dec(f) end
        if t[1] == "o" then S.objectives[t[2]] = { criteria = t[3], title = t[4] } S.order[#S.order + 1] = t[2]
        elseif t[1] == "s" then S.scores[t[2]] = S.scores[t[2]] or {} S.scores[t[2]][t[3]] = tonumber(t[4]) or 0
        elseif t[1] == "d" then S.display[t[2]] = t[3]
        elseif t[1] == "t" then S.teams[t[2]] = { title = t[3], color = t[4], friendlyfire = t[5] == "1", seeFriendlyInvisibles = t[6] == "1",
            prefix = t[7] or "", suffix = t[8] or "", nametagVisibility = t[9] or "always", collisionRule = t[10] or "always" }
        elseif t[1] == "m" then S.member[t[2]] = t[3] end
    end
end

-- ---- what everyone sees ----
local styled = {}                 -- player -> true: has a coloured name or a line under it
local function colour_of(who)
    local t = S.teams[S.member[who] or ""]
    return t and COLORS[t.color] or ""
end
local function entries(obj, players_only)
    local out = {}
    if players_only then
        for _, p in ipairs(entities.get_players()) do out[#out + 1] = { p.name, (S.scores[p.name] or {})[obj] or 0 } end
    else
        for who, list in pairs(S.scores) do if list[obj] then out[#out + 1] = { who, list[obj] } end end
    end
    table.sort(out, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1]:lower() < b[1]:lower() end)
    return out
end
local function panel(slot, players_only)
    local obj = S.display[slot]
    local o = obj and S.objectives[obj]
    if not o then return "" end
    local rows = { enc(o.title) }
    for i, e in ipairs(entries(obj, players_only)) do
        if i > 15 then break end
        rows[#rows + 1] = enc(e[1]) .. "\t" .. e[2] .. "\t" .. colour_of(e[1])
    end
    return table.concat(rows, "\n")
end
local invisible = {}
local function publish()
    if not engine.set_shared then return end
    engine.set_shared("mcl:sb_sidebar", panel("sidebar"))
    engine.set_shared("mcl:sb_list", panel("list", true))
    local health = false
    for _, o in pairs(S.objectives) do if o.criteria == "health" then health = true end end
    engine.set_shared("mcl:sb_health", health and "1" or "")
    local below = S.display.belowName and S.objectives[S.display.belowName]
    local now = {}
    for _, p in ipairs(entities.get_players()) do
        local c = colour_of(p.name)
        local under = below and (((S.scores[p.name] or {})[S.display.belowName] or 0) .. " " .. below.title) or ""
        -- (team options: words round the name, and who gets to see the tag at all)
        local t = S.teams[S.member[p.name] or ""]
        local label, unseen = "", ""
        if t then
            if (t.prefix or "") ~= "" or (t.suffix or "") ~= "" then label = (t.prefix or "") .. p.name .. (t.suffix or "") end
            local rule = t.nametagVisibility or "always"
            if rule ~= "always" then
                unseen = ","
                for _, other in ipairs(entities.get_players()) do
                    local mate = S.member[other.name] == S.member[p.name]
                    if rule == "never" or (rule == "hideForOtherTeams" and not mate) or (rule == "hideForOwnTeam" and mate) then
                        unseen = unseen .. other.name .. ","
                    end
                end
            end
        end
        if c ~= "" or under ~= "" or label ~= "" or unseen ~= "" then
            now[p.name] = true
            local value = c .. "|" .. under
            if label ~= "" or unseen ~= "" then value = value .. "|" .. label:gsub("|", "") .. "|" .. unseen end
            engine.set_shared("nametag:" .. p.name, value)
        end
    end
    for who in pairs(styled) do if not now[who] then engine.set_shared("nametag:" .. who, "") end end
    styled = now
    -- the collision rule, on creatures that joined a team
    local RULE = { never = "never", pushOwnTeam = "own", pushOtherTeams = "others" }
    for _, e in ipairs(entities.get_all()) do
        local name = e.data and e.data.team
        local t = name and S.teams[name]
        if t or (e.data and e.data.pushed_by_rule) then
            e:set_push_rule(name or "", t and RULE[t.collisionRule] or "always")
            e.data.pushed_by_rule = t and RULE[t.collisionRule] and true or nil
        end
    end
    -- who still sees a team mate that drank invisibility (the team option seeFriendlyInvisibles)
    for _, p in ipairs(entities.get_players()) do
        local t = S.member[p.name] and S.teams[S.member[p.name]]
        local seers = ""
        if t and t.seeFriendlyInvisibles then
            seers = ","
            for who, team in pairs(S.member) do if team == S.member[p.name] then seers = seers .. who .. "," end end
        end
        engine.set_shared("mcl:seers:" .. p.name, seers)
        engine.set_shared("unseen:" .. p.name, invisible[p.name] and seers or "")
    end
end
local dirty = false
local function changed() save() dirty = true end

local function score(who, obj, v)
    S.scores[who] = S.scores[who] or {}
    S.scores[who][obj] = v
end
local function count(criteria, who, amount)
    load()
    for n, o in pairs(S.objectives) do
        if o.criteria == criteria then score(who, n, ((S.scores[who] or {})[n] or 0) + amount) changed() end
    end
end

-- (1.7) statistics and advancements as criteria
function mcl.world_cmd.stat_report(who, text)
    for key, n in tostring(text):gmatch("([^;=]+)=(%d+)") do count("stat." .. key, who, tonumber(n)) end
end
advancements.on_grant(function(player, id)
    local short = tostring(id):match("^mcl:(.+)$")
    if short then count("achievement." .. short, player, 1) end
end)

-- ---- the command ----
local function targets(word, at)
    if not word then return {} end
    if word == "*" then
        local out = {}
        for who in pairs(S.scores) do out[#out + 1] = who end
        return out
    end
    if word:sub(1, 1) == "@" then
        local out = {}
        for _, p in ipairs(mcl.select_players(word, at)) do out[#out + 1] = p.name end
        return out
    end
    return { word }               -- any name can have a score, player or not
end

local function objectives(a)
    local what = a[2]
    if what == "list" then
        local out = {}
        for _, n in ipairs(S.order) do out[#out + 1] = n .. " (" .. S.objectives[n].criteria .. ")" end
        return true, #out > 0 and table.concat(out, ", ") or "no objectives"
    elseif what == "add" then
        local n, c = a[3], a[4] or "dummy"
        if not n or #n > 16 then return false, "objectives add <name up to 16 letters> <criteria> [title]" end
        if not (CRITERIA[c] or c:find("^stat%.[%a_:]+$") or c:find("^achievement%.[%a_/]+$") or c:find("^minecraft%.[%a_]+:[%a_%.:]+$")) then return false, "criteria: dummy, deathCount, playerKillCount, totalKillCount, health, stat.<name>, achievement.<name>" end
        if S.objectives[n] then return false, "there is one called " .. n .. " already" end
        local title = #a > 4 and table.concat(a, " ", 5) or n
        S.objectives[n] = { criteria = c, title = title:sub(1, 32) }
        S.order[#S.order + 1] = n
        changed()
        return true, "added objective " .. n
    elseif what == "remove" then
        local n = a[3]
        if not S.objectives[n or ""] then return false, "no such objective" end
        S.objectives[n] = nil
        for i, o in ipairs(S.order) do if o == n then table.remove(S.order, i) break end end
        for _, list in pairs(S.scores) do list[n] = nil end
        for slot, o in pairs(S.display) do if o == n then S.display[slot] = nil end end
        changed()
        return true, "removed " .. n
    elseif what == "setdisplay" then
        local slot, n = a[3] == "below_name" and "belowName" or a[3], a[4]
        if not SLOT_NAMES[slot or ""] then return false, "setdisplay sidebar|list|belowName [objective]" end
        if n and not S.objectives[n] then return false, "no such objective" end
        S.display[slot] = n
        changed()
        return true, n and (slot .. " shows " .. n) or (slot .. " cleared")
    end
    if what == "modify" then
        local o = S.objectives[a[3] or ""]
        if not o then return false, "no such objective" end
        if a[4] == "displayname" and a[5] then
            local text = table.concat(a, " ", 5)
            local j = text:sub(1, 1) == "{" and require("json").decode(text)
            o.title = tostring(type(j) == "table" and j.text or text):gsub('^"(.*)"$', "%1"):sub(1, 32)
            changed()
            return true, "Changed the display name of " .. a[3]
        end
        return false, "objectives modify <objective> displayname <name>"
    end
    return false, "objectives list|add|remove|setdisplay|modify"
end

local function players(a, at)
    local what = a[2]
    if what == "list" then
        local who = targets(a[3], at)[1]
        local out = {}
        if who then
            for obj, v in pairs(S.scores[who] or {}) do out[#out + 1] = obj .. ": " .. v end
            return true, #out > 0 and (who .. " - " .. table.concat(out, ", ")) or (who .. " has no scores")
        end
        for n in pairs(S.scores) do out[#out + 1] = n end
        return true, #out > 0 and table.concat(out, ", ") or "nobody has a score"
    end
    local who = targets(a[3], at)
    if #who == 0 then return false, "players set|add|remove|reset|get|operation|enable|list <who> ..." end
    if what == "get" then
        local v = (S.scores[who[1]] or {})[a[4] or ""]
        if not v then return false, "Can't get the value of " .. tostring(a[4]) .. " for " .. who[1] .. "; none is set" end
        return true, who[1] .. " has " .. a[4] .. " " .. v
    end
    if what == "enable" then
        local o = S.objectives[a[4] or ""]
        if not o or o.criteria ~= "trigger" then return false, "Enable only works on trigger-objectives" end
        for _, w in ipairs(who) do S.enabled[w .. "\n" .. a[4]] = true end
        return true, "Enabled trigger " .. a[4] .. " for " .. table.concat(who, ", ")
    end
    if what == "operation" then
        local obj, op, obj2 = a[4], a[5], a[7]
        local from = targets(a[6], at)
        if not (S.objectives[obj or ""] and S.objectives[obj2 or ""]) then return false, "no such objective" end
        local ops = { ["+="] = function(x, y) return x + y end, ["-="] = function(x, y) return x - y end,
            ["*="] = function(x, y) return x * y end, ["/="] = function(x, y) return y ~= 0 and floor(x / y) or x end,
            ["%="] = function(x, y) return y ~= 0 and x % y or x end, ["="] = function(_, y) return y end,
            ["<"] = min, [">"] = max, ["><"] = function(_, y) return y end }
        if not ops[op or ""] or #from == 0 then
            return false, "players operation <who> <objective> += -= *= /= %= = < > >< <source> <objective>"
        end
        local last
        for _, w in ipairs(who) do
            for _, f in ipairs(from) do
                local x, y = (S.scores[w] or {})[obj] or 0, (S.scores[f] or {})[obj2] or 0
                last = ops[op](x, y)
                score(w, obj, last)
                if op == "><" then score(f, obj2, x) end
            end
        end
        changed()
        return true, "Set " .. obj .. " for " .. table.concat(who, ", ") .. " to " .. last
    end
    if what == "reset" then
        for _, w in ipairs(who) do
            if a[4] then if S.scores[w] then S.scores[w][a[4]] = nil end else S.scores[w] = nil end
        end
        changed()
        return true, "reset " .. table.concat(who, ", ")
    end
    local obj, n = a[4], tonumber(a[5])
    if not S.objectives[obj or ""] then return false, "no such objective" end
    if S.objectives[obj].criteria == "health" then return false, "health cannot be changed by hand" end
    if not n or n ~= floor(n) then return false, "a whole number, please" end
    if what ~= "set" and what ~= "add" and what ~= "remove" then return false, "players set|add|remove|reset|list" end
    for _, w in ipairs(who) do
        local old = (S.scores[w] or {})[obj] or 0
        score(w, obj, what == "set" and n or what == "add" and old + n or old - n)
    end
    changed()
    return true, what .. " " .. obj .. " " .. n .. " for " .. table.concat(who, ", ")
end

local function teams(a, at)
    local what, name = a[2], a[3]
    local t = S.teams[name or ""]
    if what == "list" then
        local out = {}
        if t then
            for who, team in pairs(S.member) do if team == name then out[#out + 1] = who end end
            return true, #out > 0 and table.concat(out, ", ") or (name .. " is empty")
        end
        for n in pairs(S.teams) do out[#out + 1] = n end
        return true, #out > 0 and table.concat(out, ", ") or "no teams"
    elseif what == "add" then
        if not name or #name > 16 then return false, "teams add <name> [title]" end
        if t then return false, "there is a team " .. name .. " already" end
        S.teams[name] = { title = #a > 3 and table.concat(a, " ", 4) or name, color = "reset", friendlyfire = true,
                          seeFriendlyInvisibles = true }
        changed()
        return true, "added team " .. name
    elseif what == "remove" or what == "empty" then
        if not t then return false, "no such team" end
        for who, team in pairs(S.member) do if team == name then S.member[who] = nil end end
        if what == "remove" then S.teams[name] = nil end
        changed()
        return true, what .. "d " .. name
    elseif what == "join" then
        if not t then return false, "no such team" end
        local who = #a > 3 and targets(a[4], at) or targets("@p", at)
        for _, w in ipairs(who) do S.member[w] = name end
        changed()
        return #who > 0, table.concat(who, ", ") .. " joined " .. name
    elseif what == "leave" then
        local who = targets(name or "@p", at)
        for _, w in ipairs(who) do S.member[w] = nil end
        changed()
        return #who > 0, table.concat(who, ", ") .. " left their team"
    elseif what == "option" then
        if not t then return false, "no such team" end
        local key, v = a[4], a[5]
        if key == "color" and COLORS[v or ""] then t.color = v
        elseif (key == "friendlyfire" or key == "seeFriendlyInvisibles") and (v == "true" or v == "false") then t[key] = v == "true"
        else return false, "option <team> color <name> | friendlyfire true|false | seeFriendlyInvisibles true|false" end
        changed()
        return true, name .. " " .. key .. " is " .. v
    end
    return false, "teams list|add|remove|empty|join|leave|option"
end

-- (the newer commands: /trigger, /team, selectors by score, execute store)
S.enabled = {}                                 -- "who\nobjective" -> may /trigger it now
function S.get(who, obj) load() return (S.scores[who] or {})[obj] end
function S.set(who, obj, v) load() if not S.objectives[obj] then return false end score(who, obj, v) changed() return true end
function S.load() load() end
function S.changed() changed() end

function mcl.commands.scoreboard(a, at)
    load()
    local group = a[1]
    if group == "objectives" then return objectives(a)
    elseif group == "players" then return players(a, at)
    elseif group == "teams" then return teams(a, at) end
    return false, "scoreboard objectives|players|teams ..."
end

function mcl.world_cmd.scoreboard(who, text)
    if not (mcl.player_creative(who) or mcl.mine(who) or (engine.is_player_operator and engine.is_player_operator(who))) then return end
    for _, p in ipairs(entities.get_players()) do
        if p.name == who then
            local _, said = mcl.run_command("scoreboard " .. tostring(text), { p.x, p.y, p.z, who = who })
            mcl.tell(who, "say", "[Scoreboard] " .. (said or ""))
        end
    end
end
if chat and chat.register_command then
    chat.register_command("scoreboard", "/scoreboard objectives|players|teams ...", "Scores and teams")
end
local previous_chat = on_chat_command
function on_chat_command(text, ...)
    local rest = tostring(text):match("^/?scoreboard%s*(.*)$")
    if rest then mcl.ask_world("scoreboard", rest:sub(1, 200)) return true end
    if previous_chat then return previous_chat(text, ...) end
    return false
end

-- ---- 1.14: /teammsg (and /tm) say something to your own team only ----
function mcl.world_cmd.teammsg(who, text)
    load()
    local t = S.member[who]
    if not t then mcl.tell(who, "say", "You must be on a team to message your team") return end
    for _, p in ipairs(entities.get_players()) do
        if S.member[p.name] == t then
            mcl.tell(p.name, "say", "-> [" .. S.teams[t].title .. "] <" .. who .. "> " .. tostring(text):sub(1, 200))
        end
    end
end
if chat and chat.register_command then
    chat.register_command("teammsg", "/teammsg <message>", "Talk to your team")
    chat.register_command("tm", "/tm <message>", "Talk to your team")
end
do
    local before = on_chat_command
    function on_chat_command(text, player, ...)
        local line = tostring(text):gsub("^/", "")
        local msg = line:match("^teammsg%s+(.+)$") or line:match("^tm%s+(.+)$")
        if msg then
            if player and player ~= "" and mcl.authority() then mcl.world_cmd.teammsg(player, msg)
            else mcl.ask_world("teammsg", msg:sub(1, 200)) end
            return true
        end
        if before then return before(text, player, ...) end
        return false
    end
end

-- ---- what is counted by itself ----
local hit_by = {}                 -- victim -> { shooter, when }
local clock = 0
local function team_mates(a, b) return S.member[a] and S.member[a] == S.member[b] end
if ranged then
    ranged.can_hit_player = function(owner, victim)
        load()
        if team_mates(owner, victim) and not S.teams[S.member[owner]].friendlyfire then return false end
        return true
    end
    ranged.on_player_hit = function(owner, victim)
        for _, p in ipairs(entities.get_players()) do
            if p.name == owner then
                hit_by[victim] = { owner, clock }
                if mcl.thorns and not mcl.player_creative(victim) then mcl.thorns(victim, owner) end   -- (arrows too)
            end
        end
    end
end
-- ---- players hitting players (on unless a team forbids it) ----
-- what each player's weapon was renamed to at an anvil: their own game says so, for "using <name>"
local weapon = {}
function mcl.world_cmd.wielding(who, item, name, sharp, knock, fire)
    local function level(v, most) return math.max(0, math.min(most, math.floor(tonumber(v) or 0))) end
    weapon[who] = { item = item, name = (type(name) == "string" and name ~= "") and name:sub(1, 40) or nil,
                    sharp = level(sharp, 5), knock = level(knock, 2), fire = level(fire, 2) }
end
local pvp = require("pvp")
if tools and tools.get then
    pvp.modify(function(hit, attacker, victim, info)
        local t = tools.get((info.item:gsub("^mcl:", "")))  or tools.get(info.item)
        if t and t.damage then hit.damage = t.damage end
        local w = weapon[attacker]
        if w and w.item == info.item then
            hit.damage = hit.damage + math.floor(1.25 * w.sharp + 0.5)      -- (as against creatures)
            hit.knockback = (hit.knockback or 0) * (1 + w.knock)
            hit.burn = w.fire > 0 and w.fire * 4 or nil
            if w.name then hit.reason = hit.reason .. " using [" .. w.name .. "]" end
        end
    end)
end
pvp.filter(function(attacker, victim)
    load()
    if team_mates(attacker, victim) and not S.teams[S.member[attacker]].friendlyfire then return false end
end)
pvp.on_hurt(function(attacker, victim, hit)
    hit_by[victim] = { attacker, clock }
    if hit.burn then mcl.tell(victim, "ablaze", hit.burn) end
    mcl.tell(attacker, "weapon_wear")
    if mcl.thorns then mcl.thorns(victim, attacker) end          -- their armour may hit back
end)
function mcl.game_cmd.weapon_wear()                    -- a sword wears from hitting a player too
    if engine.is_creative() or not (tools and tools.wear) then return end
    local slot = hotbar.get_active_slot()
    local item = hotbar.get_slot(slot)
    if tools.type_of(item) then tools.wear(slot, 1) end
end
pvp.install()
if ranged then
    ranged.hit_reason = function(owner)
        if owner == "skeleton" then return "was shot by Skeleton" end
        for _, p in ipairs(entities.get_players()) do
            if p.name == owner then
                local w = weapon[owner]
                return "was shot by " .. owner .. (w and w.item:find("bow") and " using [" .. w.name .. "]" or "")
            end
        end
    end
end

-- an invisible player, for the team mates who may still see them
function mcl.world_cmd.unseen(who, on)
    invisible[who] = on or nil
    load()
    changed()
    publish()
end

local before_died = mcl.world_cmd.died
function mcl.world_cmd.died(who, ...)
    count("deathCount", who, 1)
    local h = hit_by[who]
    if h and clock - h[2] < 1 and h[1] ~= who then
        count("playerKillCount", h[1], 1)
        count("totalKillCount", h[1], 1)
    end
    hit_by[who] = nil
    if before_died then return before_died(who, ...) end
end
mcl.on_mob_death[#mcl.on_mob_death + 1] = function(_, _, killer)
    for _, p in ipairs(entities.get_players()) do
        if p.name == killer then count("totalKillCount", killer, 1) return end
    end
end
function mcl.world_cmd.sb_health(who, hp)
    load()
    if type(hp) ~= "number" then return end
    for n, o in pairs(S.objectives) do
        if o.criteria == "health" and (S.scores[who] or {})[n] ~= hp then score(who, n, hp) changed() end
    end
end

local since, told, told_at = 0, nil, 0
local held = ""
local previous_update = on_update
function on_update(dt, ...)
    clock = clock + dt
    if mcl.playing() then
        since = since + dt
        if since >= 0.5 then
            since = 0
            if engine.is_authority() then
                load()
                if dirty or next(S.objectives) or next(S.teams) then publish() dirty = false end
            end
            -- the name on the weapon in hand, when it changes
            if mcl.ask_world and hotbar.get_active_slot and tools and tools.get_data then
                local slot = hotbar.get_active_slot()
                local item = hotbar.get_slot and hotbar.get_slot(slot) or ""
                if type(item) == "table" then item = item.name or "" end
                local name = item ~= "" and tools.get_data(slot, "name") or ""
                local e = item ~= "" and enchantments.read(hotbar.get_slot_meta(slot) or "") or {}
                local key = table.concat({ item, name, e.sharpness or 0, e.knockback or 0, e.fire_aspect or 0 }, "\0")
                if key ~= held then
                    held = key
                    mcl.ask_world("wielding", item, name, e.sharpness, e.knockback, e.fire_aspect)
                end
            end
            -- health scores come from each player's own game
            if engine.get_shared("mcl:sb_health") == "1" and mcl.player then
                if mcl.player.hp ~= told or clock - told_at > 3 then
                    told, told_at = mcl.player.hp, clock
                    mcl.ask_world("sb_health", told)
                end
            end
        end
    else loaded, since = false, 0
        S.objectives, S.order, S.scores, S.display, S.teams, S.member = {}, {}, {}, {}, {}, {}
        styled, told, hit_by = {}, nil, {}
    end
    if previous_update then return previous_update(dt, ...) end
end

-- ---- on the screen ----
local holding_tab = false
local previous_key = on_key
function on_key(key, action, ...)
    if key == 258 then holding_tab = action ~= 0 end                  -- Tab: the player list
    if previous_key then return previous_key(key, action, ...) end
end

local function read(shared)
    local text = engine.get_shared(shared) or ""
    if text == "" then return nil end
    local title, rows = nil, {}
    for line in text:gmatch("[^\n]+") do
        if not title then title = dec(line)
        else
            local who, v, c = line:match("^([^\t]*)\t([^\t]*)\t(.*)$")
            if who then rows[#rows + 1] = { dec(who), v, c } end
        end
    end
    return title, rows
end
local function rgb(c)
    local n = tonumber(c, 16)
    if not n then return 1, 1, 1 end
    return (n >> 16) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255
end
local function draw(title, rows, x, y, w, k)
    local lh = 12 * k
    ui.draw_rect(x, y, w, lh, 0, 0, 0, 0.55)
    ui.draw_text(title, x + (w - ui.text_width(title, k * 0.34)) / 2, y + 2 * k, k * 0.34, 1, 1, 1)
    for i, row in ipairs(rows) do
        local ry = y + i * lh
        ui.draw_rect(x, ry, w, lh, 0, 0, 0, 0.4)
        ui.draw_text(row[1], x + 3 * k, ry + 2 * k, k * 0.34, rgb(row[3]))
        ui.draw_text(row[2], x + w - 3 * k - ui.text_width(row[2], k * 0.34), ry + 2 * k, k * 0.34, 1, 0.33, 0.33)
    end
end
local function width_of(title, rows, k)
    local w = ui.text_width(title, k * 0.34)
    for _, r in ipairs(rows) do w = max(w, ui.text_width(r[1] .. "   " .. r[2], k * 0.34)) end
    return w + 8 * k
end
local previous_hud = render_hud
function render_hud(W, H, ...)
    if previous_hud then previous_hud(W, H, ...) end
    local k = max(1, H / 360)
    local title, rows = read("mcl:sb_sidebar")
    if title and #rows > 0 then
        local w = width_of(title, rows, k)
        draw(title, rows, W - w - 3 * k, H / 2 - (#rows + 1) * 6 * k, w, k)
    end
    if holding_tab then
        local t, list = read("mcl:sb_list")
        if t then
            local w = max(120 * k, width_of(t, list, k))
            draw(t, list, (W - w) / 2, H * 0.4, w, k)          -- (under the player list at the top)
        end
    end
end
mcl.commands.sb = mcl.commands.scoreboard

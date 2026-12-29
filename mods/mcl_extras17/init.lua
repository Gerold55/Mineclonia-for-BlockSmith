-- The Update that Changed the World (1.7), the parts that are neither blocks nor land: /setblock, /testforblock,
-- /setworldspawn, /summon anywhere, /tellraw, /setidletimeout, "/time set day" and "night" as in
-- Minecraft, and the new advancements (told to everybody in the chat).
local json = require("json")
local floor, format = math.floor, string.format

-- (a command block asks as nobody: what it is told is kept for its answer)
local box_said, box_at
local function tell(who, text)
    if who == "" then box_said = text else mcl.tell(who, "said", text) end
end
function mcl.game_cmd.said(text, r, g, b) chat.send(tostring(text), r or 1, g or 1, b or 0.6) end

-- "~", "~3", "-12"
local function coord(word, here)
    local off = word:match("^~(.*)$")
    if off then return here + (off == "" and 0 or tonumber(off) or 0) end
    return tonumber(word)
end
local function place_of(who, a, b, c)
    local x, y, z
    if who == "" then x, y, z = table.unpack(box_at or {}) else x, y, z = mcl.player_pos(who) end
    if not x then return end
    x, y, z = coord(a, x), coord(b, y), coord(c, z)
    if x and y and z then return floor(x), floor(y), floor(z) end
end
local function full_block(name)
    name = tostring(name):gsub("^minecraft:", "")
    if name == "air" or engine.get_block_def(name) then return name end
end

-- ---- the commands, run where the world runs (creative players only) ----
local commands = {}
function commands.setblock(who, a)
    local x, y, z = place_of(who, a[1], a[2], a[3])
    -- (1.13) minecraft:name[state=..]{data}
    local spec = table.concat(a, " ", 4)
    local word, rest = spec:match("^([^%s%[{]+)(.*)$")
    local block = word and full_block(word)
    if not x or not block then return tell(who, "Use /setblock x y z block") end
    local state, after = rest:match("^(%b[])%s*(.*)$")
    rest = after or rest
    local data = rest:match("^%s*(%b{})")
    engine.set_block(x, y, z, block, tonumber(rest:match("^%s*(%d+)")))
    if (state or data) and mcl.apply_block_spec then mcl.apply_block_spec(x, y, z, state, data) end
    tell(who, "Block placed")
end
function commands.testforblock(who, a)
    local x, y, z = place_of(who, a[1], a[2], a[3])
    local block = a[4] and full_block(a[4])
    if not x or not block then return tell(who, "Use /testforblock x y z block") end
    local there = engine.get_block_name(x, y, z)
    if there == block then tell(who, format("Found %s at %d, %d, %d", block, x, y, z))
    else tell(who, format("The block at %d, %d, %d is %s (expected %s)", x, y, z, tostring(there), block)) end
end
function commands.setworldspawn(who, a)
    local x, y, z = place_of(who, a[1] or "~", a[2] or "~", a[3] or "~")
    if not x then return tell(who, "Use /setworldspawn [x y z]") end
    engine.set_storage("mcl:world_spawn", format("%d %d", x, z))
    engine.set_storage("mcl:set_spawn", format("%d %d %d", x, y, z))
    mcl.tell_all("world_spawn", x + 0.5, y + 0.1, z + 0.5, true)
    tell(who, format("World spawn is now %d, %d, %d", x, y, z))
end
function commands.summon(who, a)
    local kind, x, y, z = a[1] and a[1]:gsub("^minecraft:", ""), place_of(who, a[2] or "~2", a[3] or "~1", a[4] or "~")
    -- (1.13) a number with a point is that very spot, a whole one the middle of its block
    local function spot(word, whole, mid) return word and tonumber(word) and word:find("%.") and tonumber(word) or whole + mid end
    local e = kind and x and entities.spawn("mcl:" .. kind, spot(a[2], x, 0.5), spot(a[3], y, 0), spot(a[4], z, 0.5))
    if not e then return tell(who, "Nothing called " .. tostring(kind) .. " can be summoned") end
    -- (1.10) a fifth word after a skeleton: what it holds in its off hand, and so shoots
    local arrow = a[5]
    if arrow and arrow:sub(1, 1) == "{" then
        if mcl.apply_entity_spec then mcl.apply_entity_spec(e, table.concat(a, " ", 5)) end
    elseif arrow and (kind == "skeleton" or kind == "stray") and (arrow == "spectral_arrow" or arrow:find("^tipped_arrow_[%w_]+$")) then
        e.data.offhand = arrow
    end
end

-- tellraw: the words of a JSON message ({"text":"..","color":"..","extra":[..]}, or a list of those)
local COLOURS = { red = { 1, 0.35, 0.35 }, dark_red = { 0.66, 0, 0 }, gold = { 1, 0.66, 0 }, yellow = { 1, 1, 0.35 },
    green = { 0.35, 1, 0.35 }, dark_green = { 0, 0.66, 0 }, aqua = { 0.35, 1, 1 }, blue = { 0.4, 0.4, 1 },
    light_purple = { 1, 0.35, 1 }, dark_purple = { 0.66, 0, 0.66 }, gray = { 0.66, 0.66, 0.66 },
    dark_gray = { 0.35, 0.35, 0.35 }, white = { 1, 1, 1 }, black = { 0, 0, 0 } }
-- the pieces of a message, each with the colour, click and hover it has or takes from the one around it
local function colour(c)                           -- a name, or (1.16) "#rrggbb"
    if type(c) ~= "string" then return nil end
    local r, g, b = c:match("^#(%x%x)(%x%x)(%x%x)$")
    if r then return { tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255 } end
    return COLOURS[c]
end
local function pieces(part, from, who, out)
    if type(part) == "string" or type(part) == "number" then
        out[#out + 1] = { text = tostring(part), color = from.color, click = from.click, hover = from.hover }
        return
    end
    if type(part) ~= "table" then return end
    if part[1] ~= nil then                     -- a list: the rest take after the first
        local first = type(part[1]) == "table" and part[1] or nil
        local like = first and { color = colour(first.color) or from.color, click = from.click, hover = from.hover } or from
        for _, p in ipairs(part) do pieces(p, like, who, out) end
        return
    end
    local click, hover = part.clickEvent, part.hoverEvent
    local mine = { color = colour(part.color) or from.color, click = from.click, hover = from.hover }
    if type(click) == "table" and click.value then mine.click = { action = tostring(click.action), value = tostring(click.value) } end
    if type(hover) == "table" and hover.action == "show_text" then
        local seen = {}
        pieces(hover.value or hover.contents, {}, who, seen)
        local text = ""
        for _, p in ipairs(seen) do text = text .. p.text end
        mine.hover = text
    elseif type(hover) == "table" and hover.action == "show_item" then       -- (1.16's "contents")
        local c = type(hover.contents) == "table" and hover.contents or { id = hover.contents }
        local id = tostring(c.id or "air"):gsub("^minecraft:", "")
        mine.hover = (engine.get_block_def and (engine.get_block_def(id) or {}).description or id)
            .. (tonumber(c.count) and tonumber(c.count) > 1 and (" x" .. c.count) or "")
    elseif type(hover) == "table" and hover.action == "show_entity" and type(hover.contents) == "table" then
        local c = hover.contents
        local kind = tostring(c.type or "entity"):gsub("^minecraft:", "")
        mine.hover = (type(c.name) == "string" and c.name .. " - " or "") .. kind .. (c.id and (" - " .. tostring(c.id)) or "")
    end
    local text = part.text or part.translate
    if part.selector and mcl.select_any then
        local at = box_at or { mcl.player_pos(who) }
        local names = {}
        for _, p in ipairs(mcl.select_any(tostring(part.selector), { at[1] or 0, at[2] or 0, at[3] or 0, who = who ~= "" and who or nil })) do
            names[#names + 1] = p.e and (p.e.data.name or p.name) or p.name
        end
        text = table.concat(names, ", ")
    elseif type(part.score) == "table" and mcl.scoreboard then
        local name = tostring(part.score.name or "")
        if name == "@s" or name == "*" then name = who end
        text = tostring(mcl.scoreboard.get(name, tostring(part.score.objective or "")) or "")
    end
    if text then out[#out + 1] = { text = tostring(text), color = mine.color, click = mine.click, hover = mine.hover } end
    for _, p in ipairs(part.extra or {}) do pieces(p, mine, who, out) end
end
function mcl.game_cmd.rich(text)
    local parts = json.decode(text)
    if type(parts) ~= "table" then return end
    if chat.send_parts then return chat.send_parts(parts) end
    local all = ""
    for _, p in ipairs(parts) do all = all .. p.text end
    chat.send(all)
end
local function tellraw(who, target, raw)
    local ok, data = pcall(json.decode, raw)
    if not ok or data == nil then return tell(who, "That is not a JSON message") end
    for _, p in ipairs(entities.get_players()) do
        if target == "@a" or target == p.name or ((target == "@p" or target == "@s") and p.name == who) then
            local out = {}
            pieces(data, { color = COLOURS.white }, p.name, out)
            if #out > 0 then mcl.tell(p.name, "rich", json.encode(out)) end
        end
    end
end

local idle_minutes = tonumber(engine.get_storage and engine.get_storage("mcl:idle_timeout") or "") or 0
function commands.setidletimeout(who, a)
    local n = tonumber(a[1])
    if not n or n < 0 then return tell(who, "Use /setidletimeout <minutes> (0 = never)") end
    idle_minutes = floor(n)
    engine.set_storage("mcl:idle_timeout", tostring(idle_minutes))
    tell(who, idle_minutes == 0 and "Idle players are left alone" or
        format("Joined players idle for %d minutes are sent away", idle_minutes))
end

function mcl.world_cmd.cmd17(who, line)
    if type(line) ~= "string" or not (mcl.mine(who) or mcl.player_creative(who)) then return end
    local word, rest = line:match("^(%a+)%s*(.-)%s*$")
    if word == "tellraw" then
        local target, raw = rest:match("^(%S+)%s+(.+)$")
        if not target then return tell(who, "Use /tellraw <player|@a> <json>") end
        return tellraw(who, target, raw)
    end
    local a = {}
    a = require("snbt").words(rest)
    if commands[word] then commands[word](who, a) end
end

-- the same commands from a command block
for _, word in ipairs({ "setblock", "testforblock", "setworldspawn", "tellraw", "summon" }) do
    local own = mcl.commands[word]
    mcl.commands[word] = function(a, at)
        -- (the short forms of /summon stay the command block's own)
        if word == "summon" and own and not a[2] then return own(a, at) end
        box_said, box_at = nil, { at[1], at[2], at[3] }
        if word == "tellraw" then
            if a[1] then tellraw("", a[1], table.concat(a, " ", 2)) end
        else commands[word]("", a) end
        local said = box_said or "done"
        box_at = nil
        return not said:find("^Use /") and not said:find("^Nothing"), said
    end
end

local HELP = {
    { "setblock", "/setblock <x> <y> <z> <block>", "Puts a block down (creative)" },
    { "testforblock", "/testforblock <x> <y> <z> <block>", "Says whether that block is there (creative)" },
    { "setworldspawn", "/setworldspawn [x y z]", "Where new players start (creative)" },
    { "tellraw", "/tellraw <player|@a> <json>", "Says a formatted message (creative)" },
    { "setidletimeout", "/setidletimeout <minutes>", "Sends away joined players who stay idle (creative)" },
}
for _, h in ipairs(HELP) do chat.register_command(h[1], h[2], h[3]) end

local previous_chat = on_chat_command
function on_chat_command(text, player, ...)
    local word, rest = tostring(text):gsub("^/", ""):match("^(%a+)%s*(.-)%s*$")
    -- (a full /summon with a place; the short ones are answered by the creatures' own command)
    local placed_summon = word == "summon" and rest:match("^[%a_]+%s+[~%-%d]")
    if (commands[word] or word == "tellraw") and word ~= "summon" or placed_summon then
        if engine.is_creative() then mcl.ask_world("cmd17", word .. " " .. rest) else chat.send("Creative only", 1, 0.5, 0.5) end
        return true
    end
    -- Minecraft's own times of day: day is tick 1000, night 13000
    local when = word == "time" and rest:match("^set%s+(%a+)$")
    if (when == "day" or when == "night") and mcl.authority() and sky.set_time then
        sky.set_time(when == "day" and 1000 / 24000 or 13000 / 24000, true)
        chat.send("Set the time to " .. when, 1, 1, 0.6)
        return true
    end
    if previous_chat then return previous_chat(text, player, ...) end
    return false
end

-- ---- where the world's spawn was put ----
function mcl.game_cmd.world_spawn(x, y, z, now)
    if not now and (mcl.load("mcl:spawn") or "") ~= "" then return end
    mcl.set_spawn(x, y, z)
end
local hello = mcl.world_cmd.hello
function mcl.world_cmd.hello(who, ...)
    local x, y, z = (engine.get_storage("mcl:set_spawn") or ""):match("^(%S+) (%S+) (%S+)")
    if x and not mcl.mine(who) then mcl.tell(who, "world_spawn", x + 0.5, y + 0.1, z + 0.5) end
    return hello(who, ...)
end

-- ---- idle players ----
local seen, idle_t = {}, 0
local before = on_update
function on_update(dt, ...)
    if before then before(dt, ...) end
    idle_t = idle_t + (dt or 0)
    if idle_t < 5 then return end
    local passed = idle_t
    idle_t = 0
    if idle_minutes <= 0 or not engine.kick_player or not mcl.authority() then return end
    for _, p in ipairs(entities.get_players()) do
        local mark = format("%.1f %.1f %.1f %.0f %.0f", p.x, p.y, p.z, p.yaw or 0, p.pitch or 0)
        local s = seen[p.name]
        if not s or s.mark ~= mark then seen[p.name] = { mark = mark, t = 0 }
        else
            s.t = s.t + passed
            if s.t >= idle_minutes * 60 and not mcl.mine(p.name) then
                seen[p.name] = nil
                engine.kick_player(p.name, "You have been idle for too long")
            end
        end
    end
end

-- ---- advancements: told to everybody ----
advancements.on_grant(function(player, id, d)
    if not tostring(id):find("^mcl:") or not d.announce then return end
    if engine.get_shared("gamerule.announceAdvancements") == "false" then return end
    local what = d.frame == "challenge" and "%s has completed the challenge [%s]" or d.frame == "goal" and "%s has reached the goal [%s]" or "%s has made the advancement [%s]"
    for _, p in ipairs(entities.get_players()) do
        if p.name ~= player then
            mcl.tell(p.name, "said", format(what, player, d.title or id), 0.55, 1, 0.55)
        end
    end
end)
mcl.on_bred[#mcl.on_bred + 1] = function(player, kind)
    mcl.stat(player, "animals_bred")
end

-- Adventuring Time: thirty-eight biomes, seen by this player's own game
local BIOMES = {}
for name in ([[beach birch_forest birch_forest_hills cold_beach cold_taiga cold_taiga_hills deep_ocean desert
    desert_hills mountains mountains_plus forest forest_hills frozen_river ice_mountains snowy_plains jungle jungle_edge
    jungle_hills jungle_bamboo jungle_bamboo_hills mega_taiga mega_taiga_hills mesa mesa_plateau mesa_plateau_f mushroom_island mushroom_shore ocean plains
    river roofed_forest savanna savanna_plateau stone_beach swamp taiga taiga_hills]]):gmatch("%S+") do
    BIOMES[#BIOMES + 1] = name
end
mcl.adventuring_biomes = BIOMES

local look_t = 0
local scanning = on_update
function on_update(dt, ...)
    if scanning then scanning(dt, ...) end
    if not mcl.playing() or (engine.is_server and engine.is_server()) then return end   -- (a player's own game)
    look_t = look_t + (dt or 0)
    if look_t < 1 then return end
    look_t = 0
    if not biome_at or (mcl.in_nether and mcl.in_nether()) then return end
    if engine.get_player_dimension and engine.get_player_dimension(engine.get_player_name()) == "mcl:end" then return end
    local x, _, z = engine.get_player_position()
    local here = biome_at(floor(x), floor(z))
    if mcl.get_stat("biome:" .. here) == 0 then mcl.count_stat("biome:" .. here) end
end

-- ---- baby monsters, and now and then one riding a chicken (1.7) ----
local random = math.random
for _, kind in ipairs({ "zombie", "zombie_villager", "zombie_pigman" }) do
    local def = entities._defs and entities._defs["mcl:" .. kind]
    if def then
        local step = def.on_step
        def.on_step = function(self, dt, ...)
            if not self.data.rolled17 then
                self.data.rolled17 = true
                if not self.data.baby and kind ~= "zombie_villager" and random() < 0.05 then
                    self.data.baby = true
                    self:set_scale(0.5, true)
                end
                if self.data.baby and random() < 0.05 then
                    local x, y, z = self:get_pos()
                    if entities.spawn("mcl:chicken", x, y, z) then self.data.on_chicken = true end
                end
            end
            if self.data.on_chicken and not self:get_attached() then
                local x, y, z = self:get_pos()
                local mount
                for _, c in ipairs(entities.in_radius(x, y, z, 2, "mcl:chicken")) do
                    if #c:get_children() == 0 then mount = c break end
                end
                if mount then self:attach_to(mount, 0, 0.25, 0, false) else self.data.on_chicken = nil end
            end
            return step(self, dt, ...)
        end
    end
end
local chicken = entities._defs and entities._defs["mcl:chicken"]
if chicken then
    local step = chicken.on_step
    chicken.on_step = function(self, dt, ...)
        if #self:get_children() > 0 then            -- its rider knows the way
            local x, y, z = self:get_pos()
            local name, px, py, pz = mcl.prey(self, 24, dt)
            if name and self:distance_to(px, py, pz) > 1.2 then
                self.plan = (self.plan or 0) - dt
                if self.plan <= 0 then
                    self.plan = 0.5
                    if not self:go_to(px, py, pz, 2.2) then self:walk_to(px, pz, 2.2, 1) end
                end
                return
            end
        end
        return step(self, dt, ...)
    end
end

-- ---- witches: anywhere it is dark, not only at home; now and then one leaves a water breathing potion ----
entities.register_spawn({ name = "mcl:witch", max_light = 7, when = "any", chance = 0.008, group = { 1, 1 }, max_nearby = 1 })
mcl.on_mob_death[#mcl.on_mob_death + 1] = function(mob, kind)
    if kind == "witch" and random() < 0.03 then
        local x, y, z = mob:get_pos()
        engine.drop_item("potion_water_breathing", 1, x, y + 0.5, z)
    end
end

-- ---- a sheep named jeb_ turns every colour ----
local RAINBOW = { "white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray", "light_gray", "cyan",
    "purple", "blue", "brown", "green", "red", "black" }
local sheep = entities._defs and entities._defs["mcl:sheep"]
if sheep then
    local step = sheep.on_step
    sheep.on_step = function(self, dt, ...)
        local r = step(self, dt, ...)
        if self.data.name == "jeb_" and not self.data.shorn and self:is_alive() then
            self.party = (self.party or 0) + dt
            local n = floor(self.party / 1.25) % #RAINBOW + 1
            if n ~= self.hue then
                self.hue = n
                self:set_model(self.data.baby and "sheep_baby.geo.json" or "sheep.geo.json",
                    n == 1 and "mcl_sheep.png" or "mcl_sheep_" .. RAINBOW[n] .. ".png")
            end
        elseif self.hue then
            self.hue, self.shown = nil, nil           -- (its own colour again)
        end
        return r
    end
end

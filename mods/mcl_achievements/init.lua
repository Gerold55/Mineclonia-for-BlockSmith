-- Statistics are each player's own, kept like their inventory (the host keeps a guest's).

local kit = require("ui_kit")

-- ---------------------------------------------------------------------------
-- The achievements
-- ---------------------------------------------------------------------------
-- (1.12) the achievements are gone: mcl_advancements has the advancements. This file keeps the statistics.

-- ---------------------------------------------------------------------------
-- Statistics: name -> number. "mined:stone", "used:torch", "crafted:planks", "killed:zombie", "death:You drowned"
-- and plain ones like "jumps". Distances are in blocks, "time" in seconds.
-- ---------------------------------------------------------------------------
local stats, waiting = {}, {}          -- waiting: counted before the world's numbers had arrived
local loaded, dirty = false, false

local function add_to(t, key, n) t[key] = (t[key] or 0) + n end

local reported = {}                    -- (1.7) what the scoreboard has not heard of yet
local function count(key, n)
    add_to(loaded and stats or waiting, key, n or 1)
    if not key:find("^biome:") then add_to(reported, key, n or 1) end
    dirty = true
end
mcl.count_stat = count
local report_t = 0
local reporting = on_update
function on_update(dt, ...)
    if reporting then reporting(dt, ...) end
    report_t = report_t + (dt or 0)
    if report_t < 5 then return end
    report_t = 0
    local out = {}
    for k, v in pairs(reported) do
        if v >= 1 then out[#out + 1] = k .. "=" .. math.floor(v); reported[k] = v % 1 > 0 and v % 1 or nil end
    end
    if #out > 0 and mcl.playing() then mcl.ask_world("stat_report", table.concat(out, ";")) end
end

local function load_stats()
    stats = {}
    for line in mcl.load("mcl:stats"):gmatch("[^\n]+") do
        local key, n = line:match("^(.-)=([%d%.]+)$")
        if key then stats[key] = tonumber(n) end
    end
    for key, n in pairs(waiting) do add_to(stats, key, n) end
    waiting, loaded = {}, true
end

local function save_stats()
    if not (loaded and dirty) then return end
    local lines = {}
    for key, n in pairs(stats) do lines[#lines + 1] = key .. "=" .. (math.floor(n * 10 + 0.5) / 10) end
    table.sort(lines)
    mcl.save("mcl:stats", table.concat(lines, "\n"))
    dirty = false
end

mcl.restored[#mcl.restored + 1] = load_stats

-- counted by whichever game saw it, kept by the player's own
function mcl.stat(player, key, n)
    if key == "deaths" and mcl.mine(player) then stats.since_death = 0; waiting.since_death = nil end
    if mcl.mine(player) then count(key, n)
    elseif player and player ~= "" then mcl.tell(player, "stat", key, n or 1) end
end
function mcl.game_cmd.stat(key, n) count(key, n) end
function mcl.get_stat(key) return stats[key] or 0 end

-- ---- what happens where the world runs ----
local function short(name) return (tostring(name):match("^([^|]+)") or ""):gsub("^.*:", "") end

local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    if player and player ~= "" then mcl.stat(player, "mined:" .. short(block)) end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end
local previous_placed = on_block_placed
function on_block_placed(x, y, z, block, player, ...)
    if player and player ~= "" then mcl.stat(player, "used:" .. short(block)) end
    if previous_placed then return previous_placed(x, y, z, block, player, ...) end
end

mcl.on_mob_death[#mcl.on_mob_death + 1] = function(mob, kind, killer) mcl.stat(killer, "killed:" .. kind) end
mcl.on_mob_hit[#mcl.on_mob_hit + 1] = function(player, damage) mcl.stat(player, "damage_dealt", damage) end

local sleep = mcl.world_cmd.sleep
function mcl.world_cmd.sleep(who, ...)
    mcl.stat(who, "slept")
    return sleep(who, ...)
end
local juke = mcl.world_cmd.juke
function mcl.world_cmd.juke(who, x, y, z, disc, ...)
    if disc and disc ~= "" then mcl.stat(who, "disc") end
    return juke(who, x, y, z, disc, ...)
end

local bite = mcl.world_cmd.bite
function mcl.world_cmd.bite(who, ...) mcl.stat(who, "cake") return bite(who, ...) end
local note = mcl.world_cmd.note
function mcl.world_cmd.note(who, x, y, z, tune, ...)
    mcl.stat(who, tune and "note_tuned" or "note_played")
    return note(who, x, y, z, tune, ...)
end
local previous_picked = on_item_picked_up
function on_item_picked_up(player, item, n, ...)
    mcl.stat(player, "picked:" .. short(item), n)
    if previous_picked then return previous_picked(player, item, n, ...) end
end
tools.register_on_break(function(_, name) count("broken:" .. short(name)) end)

-- ---- what this player's own game sees ----
local last, ground, save_in, world = nil, true, 0, nil

local function move(p, dt)
    local v = mcl.vehicle()
    local kind = v and v.name
    if last then
        local dx, dy, dz = p.x - last.x, p.y - last.y, p.z - last.z
        local flat = math.sqrt(dx * dx + dz * dz)
        if flat < 8 and math.abs(dy) < 8 then          -- (further in one frame is a teleport)
            if kind == "mcl:boat" then count("boat", flat)
            elseif kind == "mcl:pig" then count("pig", flat)
            elseif kind then count("cart", flat)
            elseif engine.is_flying and engine.is_flying() then count("flown", flat)
            elseif p.sprinting then count("sprinted", flat)
            elseif p.sneaking then count("sneaked", flat)
            else count("walked", flat) end
        end
    end
    last = { x = p.x, y = p.y, z = p.z }
    if ground and not p.on_ground and p.jumping and not kind then count("jumps") end
    ground = p.on_ground
end

local previous_update = on_update
function on_update(dt, ...)
    local w = engine.is_in_game() and engine.get_active_world and engine.get_active_world()
    if w then
        if w ~= world then
            world, last, loaded = w, nil, false
            if mcl.authority() then load_stats() end       -- (a guest's arrive with their things)
        end
        if not (engine.is_paused and engine.is_paused()) then
            local p = engine.get_player_state()
            if p and not mcl.player.dead then
                count("time", dt)
                if loaded then count("since_death", dt) end
                move(p, dt)
            else last = nil end
        end
        save_in = save_in + dt
        if save_in >= 2 then save_in = 0 save_stats() end
    elseif world then
        world, loaded, waiting, stats = nil, false, {}, {}
    end
    if previous_update then return previous_update(dt, ...) end
end

-- ---------------------------------------------------------------------------
-- The two screens, laid out like Minecraft's. Sizes are in "GUI pixels", k screen pixels each.
-- ---------------------------------------------------------------------------
local function gui_scale(W, H) return math.max(1, math.floor(math.min(W / 320, H / 240))) end
local cap
local function text_scale(k, size)
    cap = cap or ui.text_height(1)
    if not cap or cap <= 0 then cap = 14 end
    return 7 * k * (size or 1) / cap
end
local function width(t, k, size) return ui.text_width(t, text_scale(k, size)) end
local function text(t, x, y, k, col, size, shadow)          -- y is the top of the capitals
    local sc, by = text_scale(k, size), y + 7 * k * (size or 1)
    col = col or { 1, 1, 1 }
    if shadow ~= false then ui.draw_text(t, x + k, by + k, sc, col[1] * 0.25, col[2] * 0.25, col[3] * 0.25, 1) end
    ui.draw_text(t, x, by, sc, col[1], col[2], col[3], 1)
end
local function middle(t, cx, y, k, col, size) text(t, math.floor(cx - width(t, k, size) / 2), y, k, col, size) end
local function inside(f, x, y, w, h) return f.mx >= x and f.mx < x + w and f.my >= y and f.my < y + h end
local function clicked(f, x, y, w, h)
    local p = f.input.press
    return p and p.button == "left" and inside(f, x, y, w, h)
end
local function done_button(f, x, y, k)
    local w, h = 200 * k, 20 * k
    local over = inside(f, x, y, w, h)
    ui.draw_button(x, y, w, h, over and "hover" or "normal")
    local r, g, b = ui.get_button_text_color(over)
    middle("Done", x + w / 2, y + 6.5 * k, k, { r, g, b })
    if clicked(f, x, y, w, h) then f:close() end
end

-- ---- statistics ----
local function distance(n)
    return n >= 1000 and ("%.2f km"):format(n / 1000) or ("%.2f m"):format(n)
end
local function duration(n)
    if n >= 3600 then return ("%.2f h"):format(n / 3600) end
    if n >= 60 then return ("%.2f min"):format(n / 60) end
    return ("%.2f s"):format(n)
end
local function whole(n) return tostring(math.floor(n + 0.5)) end
local function points(n) return ("%.2f"):format(n) end
local function mob_kills()
    local n = 0
    for key, v in pairs(stats) do if key:sub(1, 7) == "killed:" then n = n + v end end
    return n
end

local GENERAL = {        -- in the order of their names, as Minecraft lists them
    { "opened:barrel", "Barrels Opened" }, { "bell_rung", "Bells Rung" }, { "cake", "Cake Slices Eaten" }, { "opened:chest", "Chests Opened" }, { "opened:table", "Crafting Table Uses" },
    { "damage_dealt", "Damage Dealt", points }, { "damage_taken", "Damage Taken", points },
    { "disc", "Discs Played" }, { "opened:dispenser", "Dispensers Searched" },
    { "boat", "Distance by Boat", distance }, { "cart", "Distance by Minecart", distance },
    { "pig", "Distance by Pig", distance }, { "sneaked", "Distance Crouched", distance },
    { "flown", "Distance Flown", distance }, { "sprinted", "Distance Sprinted", distance },
    { "walked", "Distance Walked", distance }, { "fish_caught", "Fish Caught" }, { "opened:furnace", "Furnaces Used" },
    { "opened:blast_furnace", "Interactions with Blast Furnace" }, { "campfire", "Interactions with Campfire" },
    { "opened:cartography_table", "Interactions with Cartography Table" }, { "lectern", "Interactions with Lectern" },
    { "opened:anvil", "Interactions with Anvil" }, { "opened:grindstone", "Interactions with Grindstone" }, { "opened:loom", "Interactions with Loom" }, { "opened:smoker", "Interactions with Smoker" },
    { "opened:stonecutter", "Interactions with Stonecutter" },
    { "dropped", "Items Dropped" }, { "jumps", "Jumps" }, { "mob_kills", "Mob Kills" },
    { "note_played", "Note Blocks Played" }, { "note_tuned", "Note Blocks Tuned" }, { "deaths", "Number of Deaths" },
    { "raid_trigger", "Raids Triggered" }, { "raid_win", "Raids Won" }, { "since_death", "Since Last Death", duration }, { "talked_villager", "Talked to Villagers" },
    { "time", "Time Played", duration }, { "slept", "Times Slept in a Bed" }, { "traded", "Traded with Villagers" },
}
local COLUMNS = { { "mined:", "Mined" }, { "broken:", "Broken" }, { "crafted:", "Crafted" },
                  { "used:", "Used" }, { "picked:", "Picked Up" }, { "dropped:", "Dropped" } }
local MOBS = { { "chicken", "Chicken" }, { "cow", "Cow" }, { "creeper", "Creeper" }, { "ghast", "Ghast", "A ghast got you" },
               { "pig", "Pig" }, { "sheep", "Sheep" }, { "skeleton", "Skeleton" }, { "slime", "Slime", "A slime got you" },
               { "spider", "Spider", "A spider got you" }, { "squid", "Squid" }, { "wolf", "Wolf", "A wolf got you" },
               { "zombie", "Zombie", "A zombie got you" },
               { "zombie_pigman", "Zombified Piglin", "A zombified piglin got you" } }

local function item_name(n)
    local ok, d = pcall(engine.get_block_description, n)
    if ok and type(d) == "string" and d ~= "" then return d end
    return (n:gsub("_", " "):gsub("(%a)(%w*)", function(a, b) return a:upper() .. b end))
end

local function item_list()
    local seen, out = {}, {}
    for key in pairs(stats) do
        for _, c in ipairs(COLUMNS) do
            if key:sub(1, #c[1]) == c[1] then
                local n = key:sub(#c[1] + 1)
                if not seen[n] then seen[n] = true; out[#out + 1] = n end
            end
        end
    end
    table.sort(out, function(a, b) return item_name(a) < item_name(b) end)
    return out
end

local WHITE, GREY, DIM = { 1, 1, 1 }, { 0.66, 0.66, 0.66 }, { 0.45, 0.45, 0.45 }
local STAT_TABS = { "General", "Items", "Mobs" }

local function draw_stats(f, state)
    local W, H, x0, y0 = f.W, f.H, f.cx, f.cy
    local k = gui_scale(W, H)
    local top, bottom = y0 + 24 * k, y0 + H - 33 * k
    ui.draw_rect(x0, y0, W, H, 0, 0, 0, 0.45)
    ui.draw_rect(x0, bottom, W, y0 + H - bottom, 0, 0, 0, 0.6)          -- (the hotbar is behind)
    ui.draw_rect(x0, top, W, bottom - top, 0, 0, 0, 0.3)
    ui.draw_rect(x0, top, W, k, 0.75, 0.8, 0.9, 0.55)
    ui.draw_rect(x0, bottom, W, k, 0.75, 0.8, 0.9, 0.55)
    -- the tabs
    local tw = math.min(130 * k, math.floor((W - 16 * k) / 3))
    local tx = x0 + math.floor((W - tw * 3) / 2)
    for i, name in ipairs(STAT_TABS) do
        local x, on = tx + (i - 1) * tw, state.tab == i
        local y = y0 + (on and 2 or 5) * k
        local h = top - y
        ui.draw_rect(x + k, y, tw - 2 * k, h, 0, 0, 0, on and 0.25 or 0.7)
        local e = (on or inside(f, x, y, tw, h)) and 1 or 0.6
        ui.draw_rect(x + k, y, tw - 2 * k, k, 0.75 * e, 0.8 * e, 0.9 * e, 1)
        ui.draw_rect(x + k, y, k, h, 0.75 * e, 0.8 * e, 0.9 * e, 1)
        ui.draw_rect(x + tw - 2 * k, y, k, h, 0.75 * e, 0.8 * e, 0.9 * e, 1)
        middle(name, x + tw / 2, y + (on and 7 or 6) * k, k, on and WHITE or GREY)
        if on then
            local uw = width(name, k)
            ui.draw_rect(math.floor(x + (tw - uw) / 2), top - 3 * k, uw, k, 1, 1, 1, 1)
        end
        if clicked(f, x, y, tw, h) then state.tab, state.scroll = i, 0 end
    end

    -- the list
    local items = state.tab == 2 and item_list() or nil
    local row = state.tab == 1 and 14 * k or state.tab == 2 and 20 * k or 40 * k
    local n = state.tab == 1 and #GENERAL or state.tab == 2 and #items or #MOBS
    local head = state.tab == 2 and 16 * k or 0
    local ly, lh = top + 3 * k + head, bottom - top - 5 * k - head
    local most = math.max(0, n * row - lh)
    local lw = math.min(300 * k, W - 40 * k)
    local lx = x0 + math.floor((W - lw) / 2)
    local bar_x = lx + lw + 6 * k
    if f.input.scroll ~= 0 then state.scroll = state.scroll - f.input.scroll * 18 * k end
    if most > 0 and clicked(f, bar_x, ly, 8 * k, lh) then state.drag = true end
    if state.drag then
        if ui.is_mouse_down("left") then
            local thumb = math.max(20 * k, lh * lh / (n * row))
            state.scroll = (f.my - ly - thumb / 2) / math.max(1, lh - thumb) * most
        else state.drag = nil end
    end
    state.scroll = math.max(0, math.min(most, math.floor(state.scroll)))

    local num_x = lx + lw - 240 * k          -- Items: six columns, 40 wide each
    if items then
        for c, col in ipairs(COLUMNS) do
            local x = num_x + c * 40 * k
            text(col[2], x - width(col[2], k, 0.7), top + 7 * k, k, GREY, 0.7)
        end
        if n == 0 then middle("Nothing yet", x0 + W / 2, ly + 20 * k, k, GREY) end
    end
    local hover
    ui.push_clip(x0, ly, W, lh)
    for i = 1, n do
        local y = ly + (i - 1) * row - state.scroll
        if y + row > ly and y < ly + lh then
            local col = i % 2 == 1 and WHITE or GREY
            if state.tab == 1 then
                local g = GENERAL[i]
                local v = g[1] == "mob_kills" and mob_kills() or stats[g[1]] or 0
                local shown = (g[3] or whole)(v)
                local w = math.min(220 * k, lw)
                local x = x0 + math.floor((W - w) / 2)
                text(g[2], x, y + 3 * k, k, col)
                text(shown, x + w - width(shown, k), y + 3 * k, k, col)
            elseif items then
                local name = items[i]
                ui.draw_rect(lx, y + k, 18 * k, 18 * k, 0.55, 0.55, 0.55, 0.5)
                ui.draw_block_icon(name, lx + k, y + 2 * k, 16 * k)
                for c, kind in ipairs(COLUMNS) do
                    local v = stats[kind[1] .. name]
                    local shown = v and whole(v) or "-"
                    text(shown, num_x + c * 40 * k - width(shown, k), y + 7 * k, k, v and col or DIM)
                end
                if inside(f, lx, y, 18 * k, row) then hover = item_name(name) end
            else
                local m = MOBS[i]
                local x = x0 + math.floor((W - math.min(280 * k, lw)) / 2)
                local mine, theirs = stats["killed:" .. m[1]], m[3] and stats["death:" .. m[3]]
                local low = m[2]:lower()
                text(m[2], x, y + 3 * k, k, WHITE)
                text(mine and ("You killed %s %s"):format(whole(mine), low) or ("You have never killed " .. low),
                     x + 10 * k, y + 15 * k, k, mine and GREY or DIM)
                text(theirs and ("You were killed by %s %s time(s)"):format(low, whole(theirs))
                     or ("You have never been killed by " .. low), x + 10 * k, y + 26 * k, k, theirs and GREY or DIM)
            end
        end
    end
    ui.pop_clip()
    if most > 0 then
        local thumb = math.max(20 * k, math.floor(lh * lh / (n * row)))
        local ty = ly + math.floor((lh - thumb) * state.scroll / most)
        ui.draw_rect(bar_x, ly, 6 * k, lh, 0, 0, 0, 1)
        ui.draw_rect(bar_x, ty, 6 * k, thumb, 0.5, 0.5, 0.5, 1)
        ui.draw_rect(bar_x, ty, 5 * k, thumb - k, 0.75, 0.75, 0.75, 1)
    end
    done_button(f, x0 + math.floor((W - 200 * k) / 2), y0 + H - 27 * k, k)
    if hover then
        local w = width(hover, k) + 8 * k
        ui.draw_rect(f.mx + 8 * k, f.my - 12 * k, w, 15 * k, 0.06, 0, 0.1, 0.95)
        text(hover, f.mx + 12 * k, f.my - 8 * k, k)
    end
end

local stats_form = kit.form{ id = "mcl:stats", fullscreen = true, dim = false, draw = draw_stats }
function mcl.open_stats() stats_form:open({ tab = 1, scroll = 0 }) end

-- (for mcl_advancements' screen)
mcl.gui = { scale = gui_scale, text = text, width = width, middle = middle, inside = inside, clicked = clicked, done_button = done_button }

pause_menu.add_button({ label = "Statistics", action = function()
    if engine.resume then engine.resume() end
    mcl.open_stats()
end })

chat.register_command("stats", "/stats", "Shows your statistics")
local previous_chat = on_chat_command
function on_chat_command(t, ...)
    if t:match("^/?stats%s*$") then mcl.open_stats() return true end
    if previous_chat then return previous_chat(t, ...) end
    return false
end

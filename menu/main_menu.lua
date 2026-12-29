-- Mineclonia's title screen: the logo with its splash, Singleplayer / Multiplayer / Mods, a row of small
-- square buttons, then Options and Quit Game side by side.
-- It runs after mods/base/main_menu.lua and replaces only the layout and drawing; the base hooks still
-- handle drawing order and clicks, so what other mods put around them keeps working.

local M = main_menu
local floor, max, min = math.floor, math.max, math.min

local function inside(mx, my, r) return r and mx >= r.x and mx < r.x + r.w and my >= r.y and my < r.y + r.h end
local function rect(x, y, w, h, r, g, b, a) if w > 0 and h > 0 then ui.draw_rect(x, y, w, h, r, g, b, a or 1) end end

local cap1
local function scale_for(cap)
    cap1 = cap1 or max(0.01, ui.text_height(1))
    return cap / cap1
end
local function width_of(s, cap) return ui.text_width(s, scale_for(cap)) end
local function text(s, x, y, cap, r, g, b)
    local sc, o = scale_for(cap), max(1, floor(cap / 7))
    ui.draw_text(s, floor(x) + o, floor(y) + o, sc, r * 0.22, g * 0.22, b * 0.22, 1)
    ui.draw_text(s, floor(x), floor(y), sc, r, g, b, 1)
end
local function label_of(b)
    return (lang and lang.t_or and b.label_key and lang.t_or(b.label_key, b.label)) or b.label or b.id
end

-- ---------------------------------------------------------------------------
-- Which buttons go where. Buttons other mods add are kept: unknown big ones become
-- full-width rows, unknown small ones join the square buttons.
-- ---------------------------------------------------------------------------
local WIDE  = { singleplayer = 1, multiplayer = 2, mods = 3 }
local SMALL = { language = 1, texturepacks = 2, skins = 3 }
local PAIR  = { settings = 1, quit = 2 }

local picking = false      -- the "change game" list is open

local function sorted()
    local wide, small, pair, seen = {}, {}, {}, {}
    local function take(b)
        if seen[b.id] or b.id == "credits" then return end   -- the engine has no credits screen
        seen[b.id] = true
        if PAIR[b.id] then pair[PAIR[b.id]] = b
        elseif SMALL[b.id] then small[#small + 1] = b
        elseif WIDE[b.id] then wide[#wide + 1] = b
        elseif b.icon then small[#small + 1] = b
        else wide[#wide + 1] = b end
    end
    for _, b in ipairs(M.buttons) do take(b) end
    for _, b in ipairs(M.top_right) do take(b) end
    table.sort(wide, function(a, b) return (WIDE[a.id] or 9) < (WIDE[b.id] or 9) end)
    table.sort(small, function(a, b) return (SMALL[a.id] or 9) < (SMALL[b.id] or 9) end)
    if not (engine.product and engine.product()) then      -- (a single-game build has nothing to change to)
        small[#small + 1] = { id = "games", label = "Change Game", action = function() picking = not picking end }
    end
    return wide, small, pair
end

-- ---------------------------------------------------------------------------
-- Layout, in "interface pixels" (u) like the classic title screen
-- ---------------------------------------------------------------------------
function M.layout(W, H, list, sel)
    local u = max(1, floor(min(W / 320, H / 230)))
    local L = { W = W, H = H, u = u, tiles = {}, shown = 0, others = 0, buttons = {}, top_right = {}, items = {} }
    local wide, small, pair = sorted()

    local bw, bh, gap = 200 * u, 20 * u, 4 * u
    local rows = #wide + 2
    local stack = rows * bh + (rows - 1) * gap + 4 * u
    local top = floor(max(H * 0.40, min(H * 0.45, H - stack - 18 * u)))
    if top + stack > H - 14 * u then top = H - 14 * u - stack end
    local x, y = floor((W - bw) / 2), top

    local function add(b, r) r.b = b; L.items[#L.items + 1] = r end
    for _, b in ipairs(wide) do add(b, { x = x, y = y, w = bw, h = bh }); y = y + bh + gap end

    local n = #small
    local sx = floor((W - (n * bh + (n - 1) * gap)) / 2)
    for i, b in ipairs(small) do add(b, { x = sx + (i - 1) * (bh + gap), y = y, w = bh, h = bh, icon = true }) end
    y = y + bh + gap + 4 * u

    local half = floor((bw - gap) / 2)
    if pair[1] then add(pair[1], { x = x, y = y, w = half, h = bh, name = "Options..." }) end
    if pair[2] then add(pair[2], { x = x + bw - half, y = y, w = half, h = bh, name = "Quit Game" }) end

    local g = list[sel]
    local lw = min(256 * u, W * 0.9)
    local lh = lw * 120 / 960
    if g and g.header ~= "" then
        local iw, ih = ui.get_image_size(g.header)
        if iw and ih then lh = lw * ih / iw end
    end
    L.logo = { x = floor((W - lw) / 2), y = floor(max(4 * u, (top - lh) * 0.45)), w = lw, h = lh }

    -- the list of games, above the square buttons
    L.picks = {}
    if picking then
        local ph = 16 * u
        local py = (L.items[#wide + 1].y) - #list * (ph + u) - 3 * u
        for i = 1, #list do
            L.picks[i] = { x = floor((W - 150 * u) / 2), y = py + (i - 1) * (ph + u), w = 150 * u, h = ph }
        end
    end

    L.foot_cap, L.foot_margin = 7 * u, 2 * u
    L.foot_base = H - 3 * u
    -- nothing for the base script's own lists: clicks are handled by the items below
    L.sel = sel
    return L
end

-- ---------------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------------
local ICONS = {   -- 10x10 pixel pictures: . empty, a letter = a colour
    language = { "...bbbb...", ".bbggbbbb.", ".bgggbbgb.", "bbbggbbggb", "bbbbgbbbgb", "bggbbbbbbb", "bgggbbggbb", ".bggbbggb.", ".bbbbbbbb.", "...bbbb..." },
    texturepacks = { "gggg.dddd.", "gggg.dddd.", "gggg.dddd.", "gggg.dddd.", "..........", "ssss.bbbb.", "ssss.bbbb.", "ssss.bbbb.", "ssss.bbbb.", ".........." },
    skins = { "...wwww...", "...wkwk...", "...wwww...", "wwwwwwwwww", "wwwwwwwwww", "...wwww...", "...wwww...", "...w..w...", "...w..w...", "...w..w..." },
    games = { "..........", "..wwwwww..", ".wwwwwwww.", "wwkwwwwwww", "wkkkwwwrww", "wwkwwwwwgw", "wwwwwwwwww", "www....www", "ww......ww", ".........." },
    online = { "....gg....", "....gg....", "....gg....", ".gggggggg.", "..gggggg..", "...gggg...", "....gg....", "w........w", "w........w", "wwwwwwwwww" },
}
local COLOURS = { b = { 0.25, 0.45, 0.85 }, g = { 0.35, 0.72, 0.30 }, d = { 0.58, 0.41, 0.28 }, s = { 0.62, 0.62, 0.65 },
                  w = { 0.95, 0.95, 0.95 }, k = { 0.10, 0.10, 0.12 }, r = { 0.85, 0.25, 0.22 } }

local function draw_icon(id, r, u)
    local art = ICONS[id]
    if not art then return false end
    local p = max(1, floor(r.h * 0.62 / 10))
    local x, y = floor(r.x + (r.w - p * 10) / 2), floor(r.y + (r.h - p * 10) / 2)
    for row, line in ipairs(art) do
        for col = 1, #line do
            local c = COLOURS[line:sub(col, col)]
            if c then rect(x + (col - 1) * p, y + (row - 1) * p, p, p, c[1], c[2], c[3]) end
        end
    end
    return true
end

local function button(r, hov)
    if not ui.draw_button(r.x, r.y, r.w, r.h, hov and "hover" or "normal") then
        rect(r.x, r.y, r.w, r.h, hov and 0.45 or 0.32, hov and 0.45 or 0.32, hov and 0.55 or 0.32)
    end
end

function M.draw_bar() end        -- no top bar: the game list is behind its own button

-- The splash is tilted like the classic one. ui.draw_text can't turn, so each letter is cut from
-- splash_font.png (16 x 16 letters) and drawn turned with ui.draw_image.
local ADVANCE = "43566663455626266566666666225656766666666466666666666666666464663666665662653666666646666665257"      -- how far each letter from space to ~ moves on, in eighths of a letter's height
local TILT = -20          -- degrees; negative rises to the right

local function advance(code) return tonumber(ADVANCE:sub(code - 31, code - 31), 16) or 4 end

local function tilted(s, cx, cy, size, font, r, g, b)
    local ca, sa = math.cos(math.rad(TILT)), math.sin(math.rad(TILT))
    local p, total = size / 8, 0
    for i = 1, #s do total = total + advance(s:byte(i)) end
    local function pass(dx, dy, cr, cg, cb)
        local along = -total / 2
        for i = 1, #s do
            local c = s:byte(i)
            if c > 32 and c < 127 then
                local d = (along + 4) * p                       -- the letter's middle, along the slope
                local u, v = (c % 16) / 16, (c // 16) / 16
                ui.draw_image(font, cx + d * ca - size / 2 + dx, cy + d * sa - size / 2 + dy, size, size,
                    { u0 = u, v0 = v, u1 = u + 1 / 16, v1 = v + 1 / 16, rotation = TILT, tint = { cr, cg, cb, 1 } })
            end
            along = along + advance(c)
        end
    end
    pass(p, p, r * 0.25, g * 0.25, b * 0.25)    -- its shadow
    pass(0, 0, r, g, b)
end

local function length(s)
    local n = 0
    for i = 1, #s do n = n + advance(s:byte(i)) end
    return n
end

local splash_text
function M.draw_logo(W, H, L, g)
    local r, u = L.logo, L.u
    if g and g.header ~= "" then ui.draw_image(g.header, r.x, r.y, r.w, r.h) end
    if g and g.header ~= "" and g.splashes and #g.splashes > 0 then
        splash_text = splash_text or g.splashes[math.random(#g.splashes)]
        local font = g.header:gsub("header%.png$", "splash_font.png")
        local t = ui.get_time and ui.get_time() or 0
        -- long lines are drawn smaller so they stay about as wide as short ones
        local size = math.min(9 * u, 110 * u * 8 / math.max(1, length(splash_text)))
        size = size * (1 + 0.08 * math.abs(math.sin(t * 5.6)))
        tilted(splash_text, r.x + r.w * 0.86, r.y + r.h * 0.92, size, font, 1.00, 1.00, 0.20)
    end
end

function M.draw_buttons(W, H, L, g, mx, my)
    local u, tip = L.u, nil
    local over_list = false
    for _, p in ipairs(L.picks) do if inside(mx, my, p) then over_list = true end end

    for _, r in ipairs(L.items) do
        local hov = not over_list and inside(mx, my, r)
        button(r, hov)
        if hov then
            ui.set_cursor("hand")
            if narrator and narrator.hover then narrator.hover(r.b.id, label_of(r.b)) end
        end
        if r.icon then
            local first = label_of(r.b):sub(1, 1)
            if not draw_icon(r.b.id, r, u) then text(first, r.x + (r.w - width_of(first, 8 * u)) / 2, r.y + 14 * u, 8 * u, 1, 1, 1) end
            if hov then tip = { s = label_of(r.b), r = r } end
        else
            local s, cap = r.name or label_of(r.b), 8 * u
            local tw = width_of(s, cap)
            if tw > r.w - 8 * u then cap = cap * (r.w - 8 * u) / tw; tw = r.w - 8 * u end
            local c = hov and { 1, 1, 0.63 } or { 1, 1, 1 }
            text(s, r.x + (r.w - tw) / 2, r.y + (r.h + cap) / 2, cap, c[1], c[2], c[3])
        end
    end

    local list = (menu.get_menu_games or menu.get_games)()
    if #L.picks > 0 then
        local a, z = L.picks[1], L.picks[#L.picks]
        rect(a.x - 3 * u, a.y - 3 * u, a.w + 6 * u, z.y + z.h - a.y + 6 * u, 0, 0, 0, 0.85)
        for i, p in ipairs(L.picks) do
            local hov = inside(mx, my, p)
            button(p, hov)
            if hov then ui.set_cursor("hand") end
            local s = list[i].title ~= "" and list[i].title or list[i].folder
            text(s, p.x + (p.w - width_of(s, 7 * u)) / 2, p.y + (p.h + 7 * u) / 2, 7 * u, 1, 1, i == L.sel and 0.4 or 1)
        end
    elseif tip then
        local cap = 7 * u
        local tw = width_of(tip.s, cap)
        local x, y = floor(tip.r.x + (tip.r.w - tw) / 2), tip.r.y - cap - 6 * u
        rect(x - 3 * u, y - u, tw + 6 * u, cap + 5 * u, 0.06, 0.02, 0.10, 0.94)
        text(tip.s, x, y + cap + u, cap, 1, 1, 1)
    end
end

M.CREDITS = {                       -- { line, size (a heading is larger and yellow) }
    { "Mineclonia", 1.6 },
    { "A Gerold55 game, written from scratch for the BlockSmith engine" },
    { "Inspired by Mineclonia for Luanti, and by Minecraft" },
    { "Textures", 1.1 },
    { "Pixel Perfection by XSSheep and contributors, CC BY-SA" },
    { "Engine", 1.1 },
    { "BlockSmith, by Gerold55 (LGPL-2.1-or-later)" },
    { "Sounds and music", 1.1 },
    { "See the CREDITS and LICENSE files beside them in the game's folders" },
}
function M.draw_footer(W, H, L, g, mx, my)
    local u, cap = L.u, L.foot_cap
    text("Mineclonia", L.foot_margin, L.foot_base, cap, 1, 1, 1)
    local credit = "Pixel Perfection by XSSheep, CC BY-SA"
    local small = cap * 0.75
    local cx, cw = W - width_of(credit, small) - L.foot_margin, width_of(credit, small)
    text(credit, cx, L.foot_base, small, 1, 1, 1)
    -- (1.12) clicking it shows the credits
    M.credit_rect = { x = cx, y = L.foot_base - small, w = cw, h = small * 2.4 }
    if inside(mx, my, M.credit_rect) then ui.set_cursor("hand") rect(cx, L.foot_base + small * 1.25, cw, max(1, u), 1, 1, 1, 0.8) end
    if M.showing_credits then
        rect(0, 0, W, H, 0, 0, 0, 0.92)
        local y = H * 0.14
        for _, line in ipairs(M.CREDITS) do
            text(line[1], (W - width_of(line[1], cap * (line[2] or 0.85))) / 2, y, cap * (line[2] or 0.85), 1, 1, line[2] and 0.4 or 1)
            y = y + cap * (line[2] or 0.85) * 2.1
        end
        text("Click anywhere to go back", (W - width_of("Click anywhere to go back", small)) / 2, H - small * 4, small, 0.7, 0.7, 0.7)
    end

    L.update_rect = nil
    local info = engine.get_update_info and engine.get_update_info() or {}
    if info.available or info.required then
        local s = "Update available: " .. tostring(info.latest)
        local y = L.foot_base - cap * 1.8
        L.update_rect = { x = L.foot_margin, y = y - cap, w = width_of(s, cap), h = cap * 1.6 }
        text(s, L.foot_margin, y, cap, 1, 0.8, 0.3)
    end
end

-- Clicks on this screen's own buttons. The base handler is still asked first: what
-- other mods wrapped around it gets the click, and it handles the update notice.
local base_click = handle_main_menu_click
function handle_main_menu_click(mx, my, W, H)
    if M.showing_credits then M.showing_credits = false return true end
    if inside(mx, my, M.credit_rect) then M.showing_credits, picking = true, false return true end
    if base_click and base_click(mx, my, W, H) then return true end
    local L = M.last
    if not L or not L.items then return false end
    for i, p in ipairs(L.picks) do
        if inside(mx, my, p) then picking = false; menu.select_game(i); return true end
    end
    for _, r in ipairs(L.items) do
        if inside(mx, my, r) then
            local action = r.b.action
            if r.b.id ~= "games" then picking = false end
            if type(action) == "function" then action() else engine.menu_action(action) end
            return true
        end
    end
    picking = false
    return false
end

-- ---- title music ----
-- menu/music/menu.ogg loops while the title screen (and its other screens) is up. The world's own music
-- (mods/mcl_music) takes over in game. Swap the file for another .ogg to change it.
if sound and sound.play_music then
    local track
    for _, path in ipairs({ "games/mineclonia/menu/music/menu.ogg", "../../games/mineclonia/menu/music/menu.ogg" }) do
        if sound.exists(path) then track = path break end
    end
    local footer = M.draw_footer
    function M.draw_footer(...)                       -- (drawn every frame the title screen shows)
        if track and sound.get_music() ~= track then sound.play_music(track, { fade = 2, loop = true, gain = 0.7 }) end
        return footer(...)
    end
    local previous_changed = on_menu_game_changed
    function on_menu_game_changed(folder, ...)        -- another game was picked: ours stops
        if folder ~= "mineclonia" and track and sound.get_music() == track then sound.stop_music(1) end
        if previous_changed then return previous_changed(folder, ...) end
    end
end


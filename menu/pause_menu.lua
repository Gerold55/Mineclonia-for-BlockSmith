-- Mineclonia's pause menu, laid out like Minecraft's Game menu. It only draws and takes clicks through
-- pause_menu.render / pause_menu.click, so buttons and screens that other mods add keep working.

local floor = math.floor

local function tr(s)
    if type(s) == "string" and lang and lang.gettext then return lang.gettext(s) end
    return s
end

local cap1
local function sc(cap) cap1 = cap1 or math.max(0.01, ui.text_height(1)); return cap / cap1 end
local function centred(s, cx, y, cap, r, g, b)          -- y is the baseline; with Minecraft's drop shadow
    local scale, o = sc(cap), math.max(1, floor(cap / 7))
    local x = floor(cx - ui.text_width(s, scale) / 2)
    ui.draw_text(s, x + o, floor(y) + o, scale, r * 0.22, g * 0.22, b * 0.22, 1)
    ui.draw_text(s, x, floor(y), scale, r, g, b, 1)
end

-- what the engine calls them, and what Minecraft does
local NAMES = { ["Host Game"] = "Open to LAN", ["Stop Hosting"] = "Close to LAN", ["Quit to Title"] = "Save and Quit to Title" }

local function layout(W, H, ctx)
    local k = math.max(1, math.min(4, floor(math.min(W / 320, H / 240) * 2) / 2))
    local by_name, others = {}, {}
    for _, b in ipairs(ctx.extra or {}) do
        if b.label == "Advancements" or b.label == "Statistics" or b.label == "Skins..." then by_name[b.label] = b
        else others[#others + 1] = b end
    end
    local rows = { { ctx.back }, { gap = 20 } }
    local function row(a, b)                     -- two half-width buttons, or one across when its partner is missing
        if a and b then rows[#rows + 1] = { a, b } elseif a or b then rows[#rows + 1] = { a or b } end
    end
    row(by_name["Advancements"], by_name["Statistics"])
    row(ctx.options, by_name["Skins..."])
    for i = 1, #others, 2 do row(others[i], others[i + 1]) end
    if product_has("multiplayer") then row(ctx.host) end
    rows[#rows + 1] = { gap = 8 }
    row(ctx.quit)

    local height = 0
    for _, r in ipairs(rows) do height = height + (r.gap or 24) end
    local y = floor((H - height * k) / 2 + 10 * k)
    local L = { k = k, items = {}, title_y = y - 14 * k }
    for _, r in ipairs(rows) do
        if r.gap then
            y = y + r.gap * k
        else
            local w = #r == 2 and 98 or 200
            for i, b in ipairs(r) do
                L.items[#L.items + 1] = { b = b, x = floor(W / 2 - 100 * k + (i - 1) * 102 * k), y = y, w = floor(w * k), h = floor(20 * k) }
            end
            y = y + 24 * k
        end
    end
    L.bottom = y
    return L
end

local function inside(mx, my, r) return mx >= r.x and mx < r.x + r.w and my >= r.y and my < r.y + r.h end

pause_menu = pause_menu or {}

-- Open to LAN: Minecraft 1.3's page first, to choose how friends join
local LAN_MODES = { "survival", "creative", "adventure", "spectator" }
local lan, seen = nil, 0             -- the page's choices while it is showing

local function lan_context(ctx)
    local function button(label, action) return { label = label, action = action } end
    local start = ctx.host
    local rows = {
        button("Game Mode: " .. lan.mode:gsub("^%l", string.upper), function()
            for i, m in ipairs(LAN_MODES) do if m == lan.mode then lan.mode = LAN_MODES[i % #LAN_MODES + 1] return end end
        end),
        button("Allow Cheats: " .. (lan.cheats and "ON" or "OFF"), function() lan.cheats = not lan.cheats end),
        button("Start LAN World", function()
            engine.set_storage("mcl:default_mode", lan.mode)
            engine.set_storage("mcl:lan_cheats", lan.cheats and "1" or "0")
            lan = nil
            start.action()
        end),
    }
    return { back = rows[1], options = rows[2], host = rows[3], quit = button("Cancel", function() lan = nil end) }
end

local function page(ctx)
    local t = ui.get_time()
    if t - seen > 0.5 then lan = nil end           -- (the menu was closed meanwhile)
    seen = t
    return lan and lan_context(ctx) or ctx
end

function pause_menu.render(W, H, ctx)
    ctx = page(ctx)
    local L = layout(W, H, ctx)
    local k, cap = L.k, 7.5 * L.k
    local mx, my = ui.get_mouse()
    ui.draw_rect(0, 0, W, H, 0.06, 0.06, 0.06, 0.62)
    centred(tr(lan and "LAN World" or "Game Menu"), W / 2, L.title_y, cap, 1, 1, 1)
    for _, it in ipairs(L.items) do
        local b = it.b
        local hover = not b.disabled and inside(mx, my, it)
        local state = b.disabled and "disabled" or hover and "hover" or "normal"
        if not ui.draw_button(it.x, it.y, it.w, it.h, state) then
            local v = hover and 0.48 or b.disabled and 0.18 or 0.34
            ui.draw_rect(it.x, it.y, it.w, it.h, v, v, v, 1)
        end
        local label = tr(NAMES[b.label] or b.label or "")
        local g = b.disabled and 0.6 or 1
        centred(label, it.x + it.w / 2, it.y + (it.h + cap) / 2, cap, g, g, hover and 0.63 or g)
        if hover then
            ui.set_cursor("hand")
            if narrator and narrator.hover then narrator.hover("pause:" .. label, label .. ", " .. narrator.word("button")) end
        end
    end
    if ctx.status then
        local r, g, b = 0.75, 0.75, 0.75
        if ctx.is_error then r, g, b = 1, 0.45, 0.4 end
        centred(ctx.status, W / 2, L.bottom + 8 * k, 6 * k, r, g, b)
    end
end

function pause_menu.click(mx, my, W, H, ctx)
    local shown = page(ctx)
    for _, it in ipairs(layout(W, H, shown).items) do
        if inside(mx, my, it) and not it.b.disabled and it.b.action then
            if it.b == ctx.host and not lan and it.b.label == "Host Game" then
                local was = engine.get_storage("mcl:default_mode")
                lan = { mode = was ~= "" and was or "survival", cheats = engine.get_storage("mcl:lan_cheats") == "1" }
                return true
            end
            it.b.action()
            return true
        end
    end
    return false
end

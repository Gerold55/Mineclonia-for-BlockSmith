-- Mineclonia's Options screen, laid out like Minecraft's: a short Options page of buttons, and a page each for
-- video, sound, controls, language, accessibility and online settings. Used from the title screen and the pause
-- menu, for this game only. If anything here fails, the base Settings screen takes over.

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local base = {
    render = render_settings, click = handle_settings_click, scroll = handle_settings_scroll, key = handle_settings_key,
    mouse = handle_settings_mouse, char = handle_settings_char, opened = on_settings_opened, settab = settings_set_tab,
}

local te = (function()
    local ok, m = pcall(require, "textedit")
    if ok then return m end
end)()

local S = { page = "main", back = {}, scroll = 0, hits = {}, drag = nil, waiting = nil, editing = nil, text = "",
            msg = nil, pick = nil, binds = {}, video = {}, sound = {}, client = {}, rows_max = 0, broken = false }

local function tr(s)
    if type(s) == "string" and lang and lang.gettext then return lang.gettext(s) end
    return s
end
local function clamp(v, lo, hi) return max(lo, min(hi, v)) end
local function inside(mx, my, r) return mx >= r.x and mx < r.x + r.w and my >= r.y and my < r.y + r.h end
local function rect(x, y, w, h, r, g, b, a)
    if w > 0 and h > 0 then ui.draw_rect(floor(x), floor(y), ceil(w), ceil(h), r, g, b, a or 1) end
end
local cap1
local function sc(cap) cap1 = cap1 or max(0.01, ui.text_height(1)); return cap / cap1 end
local function tw(s, cap) return ui.text_width(s, sc(cap)) end
local function put(s, x, y, cap, r, g, b)          -- y is the baseline; with Minecraft's drop shadow
    local o = max(1, floor(cap / 7))
    ui.draw_text(s, floor(x) + o, floor(y) + o, sc(cap), r * 0.22, g * 0.22, b * 0.22, 1)
    ui.draw_text(s, floor(x), floor(y), sc(cap), r, g, b, 1)
end
local function centred(s, cx, y, cap, r, g, b) put(s, cx - tw(s, cap) / 2, y, cap, r, g, b) end
local function fit(s, w, cap)
    if tw(s, cap) <= w then return s end
    while #s > 1 and tw(s .. "...", cap) > w do s = s:sub(1, -2) end
    return s .. "..."
end

-- ===========================================================================
-- THE SETTINGS
-- ===========================================================================
local LABELS = {
    fov = "FOV", render_distance = "Render Distance", vsync = "VSync", renderer = "Graphics API", main_hand = "Main Hand",
    view_bobbing = "View Bobbing", auto_jump = "Auto-Jump", toggle_sneak = "Toggle Sneak", toggle_sprint = "Toggle Sprint", brightness = "Brightness", light_quality = "Shaders", bloom = "Bloom",
    bloom_amount = "Bloom Amount", sun_shine = "Sun Shine", filmic = "Filmic Look", mirrors = "Mirrors",
    water_reflections = "Water Reflections", anisotropic = "Anisotropic", anti_aliasing = "Anti-Aliasing",
    waving = "Waving Plants", ambient_occlusion = "Smooth Lighting", auto_performance = "Auto Performance",
    distant_detail = "Distant Detail", connected_glass = "Connected Glass", leaves = "Leaves", particles = "Particles",
    clouds = "Clouds", items_3d = "3D Items", max_fps = "Max Framerate", graphics_preset = "Graphics", udp_input = "Network Input",
    volume_master = "Master Volume", volume_music = "Music", volume_effects = "Blocks & Effects",
    volume_ambient = "Weather & Ambience",
    chat_scale = "Text Size", chat_width = "Width", chat_lines = "Lines When Open", chat_opacity = "Opacity",
    chat_spacing = "Line Spacing", chat_delay = "Chat Delay (0.1 s)", entity_distance = "Entity Distance",
}
local NOTES = {
    render_distance = "How far you can see. Lower is faster.",
    max_fps = "The frame limit while VSync is off. Click the bar to set it.",
    brightness = "Moody: dark places stay dark. Bright: easier to see in caves.",
    ambient_occlusion = "Soft shading in the corners where blocks meet.",
    renderer = "Takes effect after a restart.",
}
-- the engine only lets these change from a click, so their sliders are set by clicking, not dragging
local CLICK_ONLY = { max_fps = true, bloom_amount = true, sun_shine = true }
local VIDEO_ORDER = { "render_distance", "max_fps", "vsync", "brightness", "view_bobbing", "auto_jump", "toggle_sneak", "toggle_sprint", "main_hand", "anti_aliasing",
    "anisotropic", "ambient_occlusion", "clouds", "particles", "leaves", "connected_glass", "items_3d", "distant_detail",
    "entity_distance", "auto_performance", "renderer" }
local SHADERS = { "light_quality", "waving", "bloom", "bloom_amount", "sun_shine", "filmic", "mirrors", "water_reflections" }

local function refresh()
    S.binds = (engine.get_keybinds and engine.get_keybinds()) or {}
    S.modbinds = {}
    for _, b in ipairs((engine.get_mod_keybinds and engine.get_mod_keybinds()) or {}) do S.modbinds[#S.modbinds + 1] = b end
    if keybinds and keybinds.list then for _, b in ipairs(keybinds.list()) do S.modbinds[#S.modbinds + 1] = b end end
    S.video, S.sound = {}, {}
    for _, s in ipairs((engine.get_video_settings and engine.get_video_settings()) or {}) do
        if s.id:find("^volume_") then S.sound[s.id] = s else S.video[s.id] = s end
    end
    S.client = (engine.get_client_settings and engine.get_client_settings()) or {}
    S.preset = nil
    if engine.get_graphics_presets then
        local opts, current = {}, ""
        for _, p in ipairs(engine.get_graphics_presets()) do
            opts[#opts + 1] = { label = p.name, value = p.name, values = p.values }
            if p.matches then current = p.name end
        end
        S.preset = { id = "graphics_preset", options = opts, value = current, unset = "Custom",
            note = "Sets view distance, leaves, particles, clouds and shaders together." }
    end
end

-- saves a setting through the right engine function; false + why when it is refused
local function set_value(item, value)
    if item.id == "graphics_preset" then
        local failed
        for _, o in ipairs(item.options) do
            if o.value == value then
                for id, v in pairs(o.values) do
                    local ok, err = engine.set_video_setting(id, v)
                    if ok == false and id ~= "light_quality" and id ~= "bloom" and id ~= "filmic" and id ~= "water_reflections" then failed = err end
                end
            end
        end
        if failed then return false, failed end
        return true
    end
    if item.set then return item.set(value) end
    if item.gp and ControllerSettings then return ControllerSettings.set(item, value) end
    if item.client then return engine.set_client_setting(item.id, value) end
    return engine.set_video_setting(item.id, value)
end
local function change(item, value)
    local ok, err = set_value(item, value)
    if ok == false then S.msg = err or "That can't be changed here." return false end
    item.value, S.msg = value, nil
    return true
end

local function is_switch(item)
    if item.kind == "switch" or item.kind == "toggle" then return true end
    return not item.options and item.min and item.max - item.min == 1
end

local function value_text(item)
    local v = item.value
    if item.options then
        for _, o in ipairs(item.options) do if o.value == v then return tr(o.label) end end
        return tostring((v ~= "" and v) or item.unset or "Default")
    end
    if item.id == "main_hand" then return v ~= 0 and "Left" or "Right" end
    if is_switch(item) then return (v ~= 0) and "ON" or "OFF" end
    if item.id == "fov" then return v == 70 and "Normal" or (v >= 110 and "Quake Pro") or tostring(v) end
    if item.id == "render_distance" then return v .. " chunks" end
    if item.id == "max_fps" then return v >= 260 and "Unlimited" or (v .. " fps") end
    if item.id == "anisotropic" then return v <= 0 and "OFF" or ((2 << (v - 1)) .. "x") end
    if item.id == "anti_aliasing" then return ({ [0] = "OFF", "FXAA", "FXAA High" })[v] or tostring(v) end
    if item.id == "brightness" then return v <= 0 and "Moody" or v >= 100 and "Bright" or v == 50 and "Default" or (v .. "%") end
    if tostring(item.id):find("^volume_") then return v == 0 and "OFF" or (v .. "%") end
    if item.percent or item.id == "bloom_amount" or item.id == "sun_shine" then return v .. "%" end
    return tostring(v) .. (item.suffix or "")
end
local function caption(item)
    return tr(item.label or LABELS[item.id] or item.id) .. ": " .. value_text(item)
end

-- ===========================================================================
-- PAGES: each is a list of rows; a row is one full-width cell or two half ones
-- ===========================================================================
local function open(page)
    S.back[#S.back + 1] = S.page
    S.page, S.scroll, S.waiting, S.editing, S.msg, S.drag = page, 0, nil, nil, nil, nil
end
local function back()
    S.page = table.remove(S.back) or "main"
    S.scroll, S.waiting, S.editing, S.msg, S.drag = 0, nil, nil, nil, nil
    refresh()
end
local function done()
    if S.editing then S.editing = nil end
    if S.page == "main" then engine.close_settings() else back() end
end

-- pairs cells up into rows of two
local function grid(rows, cells)
    for i = 1, #cells, 2 do rows[#rows + 1] = { cells[i], cells[i + 1], two = true } end
end
local function head(rows, text) rows[#rows + 1] = { { head = text } } end
local function client_cells(category)
    local cells = {}
    for _, s in ipairs(S.client) do if s.category == category then cells[#cells + 1] = { item = s } end end
    return cells
end
local KNOWN = { video = true, sound = true, controls = true, accessibility = true, server = true, player = true, controller = true }

local function leave_settings_for(find)        -- close Options, then press a button of the screen underneath
    local action = find()
    if not action then return end
    engine.close_settings()
    action()
end
local function skins_action()
    local in_game = engine.is_in_game and engine.is_in_game()
    -- (mods add to the pause menu's `extra` list, to the title screen's `buttons`)
    local list = in_game and pause_menu and pause_menu.extra or (not in_game and main_menu and main_menu.buttons)
    for _, b in ipairs(list or {}) do
        if b.id == "skins" or b.label == "Skins..." then return b.action end
    end
end

local PAGES = {}

function PAGES.main()
    local in_game = engine.is_in_game and engine.is_in_game()
    local rows = {}
    grid(rows, { S.video.fov and { item = S.video.fov } or { gap = true }, { label = "Online...", go = "online" } })
    rows[#rows + 1] = { { gap = true }, small = true }
    local cells = {
        { label = "Skin Customization...", fn = function() leave_settings_for(skins_action) end, off = not skins_action() },
        { label = "Music & Sounds...", go = "sound" },
        { label = "Video Settings...", go = "video" },
        { label = "Controls...", go = "controls" },
        { label = "Chat Settings...", go = "chat", off = not S.video.chat_scale },
        { label = "Language...", go = "language" },
        { label = "Resource Packs...", off = not engine.list_texture_packs, fn = function() S.packs = nil; open("packs") end },
        { label = "Shader Packs...", off = not engine.list_shader_packs, fn = function() S.shaders = nil; open("shaders") end },
        { label = "Accessibility Settings...", go = "accessibility" },
    }
    for i = #cells, 1, -1 do                              -- (a single-game build may have neither kind of pack)
        local label = cells[i].label
        if (label == "Resource Packs..." and not product_has("texture_packs"))
           or (label == "Shader Packs..." and not product_has("shader_packs")) then table.remove(cells, i) end
    end
    if ControllerSettings and ControllerSettings.present() then cells[#cells + 1] = { label = "Controller Settings...", go = "controller" } end
    for _, s in ipairs(S.client) do
        if not KNOWN[s.category] then cells[#cells + 1] = { label = "Mod Settings...", go = "mods" } break end
    end
    grid(rows, cells)
    return "Options", rows
end

function PAGES.chat()
    local rows, cells = {}, {}
    for _, id in ipairs({ "chat_scale", "chat_width", "chat_lines", "chat_opacity", "chat_spacing", "chat_delay" }) do
        if S.video[id] then cells[#cells + 1] = { item = S.video[id] } end
    end
    grid(rows, cells)
    return "Chat Settings", rows
end

function PAGES.video()
    local rows = {}
    if S.preset then rows[#rows + 1] = { { item = S.preset } } end
    local cells = {}
    for _, id in ipairs(VIDEO_ORDER) do
        if id == "ambient_occlusion" and S.video.smooth_lighting and S.video[id] then
            -- Minecraft's three levels, made of the engine's two switches
            local soft, ao = S.video.smooth_lighting, S.video[id]
            cells[#cells + 1] = { item = { id = "smooth_level", label = "Smooth Lighting",
                value = soft.value == 0 and 0 or (ao.value == 0 and 1 or 2),
                options = { { label = "OFF", value = 0 }, { label = "Minimum", value = 1 }, { label = "Maximum", value = 2 } },
                set = function(v)
                    local ok, err = engine.set_video_setting("smooth_lighting", v > 0 and 1 or 0)
                    if ok == false then return false, err end
                    ok, err = engine.set_video_setting("ambient_occlusion", v == 2 and 1 or 0)
                    if ok == false then return false, err end
                    soft.value, ao.value = v > 0 and 1 or 0, v == 2 and 1 or 0
                    return true
                end } }
        elseif S.video[id] then cells[#cells + 1] = { item = S.video[id] } end
    end
    if hud and hud.set_user_scale then
        cells[#cells + 1] = { item = { id = "hud_scale", label = "HUD Size", min = 50, max = 300, step = 10, percent = true,
            value = floor(((hud.get_user_scale and hud.get_user_scale()) or 1) * 100 + 0.5),
            set = function(v) hud.set_user_scale(v / 100) return true end } }
    end
    if engine.set_icon_turn and engine.get_ui_setting then
        local side = engine.get_ui_setting("block_icons") == "right" and "right" or "left"
        cells[#cells + 1] = { item = { id = "block_icons", label = "Block Icons", value = side,
            options = { { label = "Front Left", value = "left" }, { label = "Front Right", value = "right" } },
            set = function(v)
                engine.set_ui_setting("block_icons", v)
                engine.set_icon_turn(v)
                return true
            end } }
    end
    if engine.set_model_replacement and engine.get_ui_setting then
        local shape = engine.get_ui_setting("mcl_horse_model") == "classic" and "classic" or "new"
        cells[#cells + 1] = { item = { id = "horse_model", label = "Horse Model", value = shape,
            options = { { label = "New", value = "new" }, { label = "Classic", value = "classic" } },
            set = function(v) engine.set_ui_setting("mcl_horse_model", v) return true end } }
    end
    grid(rows, cells)
    head(rows, "Shaders")
    cells = {}
    for _, id in ipairs(SHADERS) do if S.video[id] then cells[#cells + 1] = { item = S.video[id] } end end
    for _, c in ipairs(client_cells("video")) do cells[#cells + 1] = c end
    grid(rows, cells)
    return "Video Settings", rows
end

function PAGES.sound()
    local rows = {}
    if S.sound.volume_master then rows[#rows + 1] = { { item = S.sound.volume_master } } end
    local cells = {}
    for _, id in ipairs({ "volume_music", "volume_effects", "volume_ambient" }) do
        if S.sound[id] then cells[#cells + 1] = { item = S.sound[id] } end
    end
    grid(rows, cells)
    if engine.get_audio_devices then
        local dev = engine.get_audio_devices() or {}
        local opts = { { label = "Same as game sound", value = "" } }
        for _, name in ipairs(dev.outputs or {}) do opts[#opts + 1] = { label = (name:gsub("^OpenAL Soft on ", "")), value = name } end
        head(rows, "Voice Chat")
        rows[#rows + 1] = { { item = { id = "voice_output", label = "Voice Output", options = opts, value = dev.voice_output or "",
            picker = true, note = "Where other players' voices play.", set = function(v) return engine.set_voice_output_device(v) end } } }
    end
    grid(rows, client_cells("sound"))
    return "Music & Sound Options", rows
end

function PAGES.controls()
    local rows, counts = {}, {}
    for _, b in ipairs(S.binds) do counts[b.key] = (counts[b.key] or 0) + 1 end
    for _, b in ipairs(S.modbinds) do counts[b.key] = (counts[b.key] or 0) + 1 end
    local by_action, used = {}, {}
    for _, b in ipairs(S.binds) do by_action[b.action] = b end
    local function add(b)
        used[b.action] = true
        rows[#rows + 1] = { { bind = b, clash = counts[b.key] > 1 } }
    end
    for _, sec in ipairs({
        { "Movement", { "forward", "back", "left", "right", "jump", "sneak", "sprint" } },
        { "Gameplay", { "pick_block", "drop", "swap_offhand", "inventory" } },
        { "Multiplayer", { "chat", "command", "player_list" } },
        { "Miscellaneous", { "third_person", "hide_hud", "debug_info" } },
        { "Hotbar", { "hotbar1", "hotbar2", "hotbar3", "hotbar4", "hotbar5", "hotbar6", "hotbar7", "hotbar8", "hotbar9" } },
    }) do
        head(rows, sec[1])
        for _, a in ipairs(sec[2]) do if by_action[a] then add(by_action[a]) end end
    end
    local others = {}
    for _, b in ipairs(S.binds) do if not used[b.action] then others[#others + 1] = b end end
    for _, b in ipairs(S.modbinds) do others[#others + 1] = b end
    if #others > 0 then
        head(rows, "Mod Controls")
        for _, b in ipairs(others) do add(b) end
    end
    grid(rows, client_cells("controls"))
    return "Controls", rows, { { label = "Reset Keys", fn = function()
        engine.reset_keybinds()
        if keybinds and keybinds.reset then keybinds.reset() end
        S.waiting = nil
        refresh()
    end } }
end

function PAGES.controller()
    local rows = {}
    if ControllerSettings then
        for _, sec in ipairs(ControllerSettings.sections()) do
            head(rows, sec.title)
            local cells = {}
            for _, it in ipairs(sec.items) do
                if it.options then it.picker = true end
                cells[#cells + 1] = { item = it }
            end
            grid(rows, cells)
        end
    end
    return "Controller Settings", rows, { { label = "Reset", fn = function() if ControllerSettings then ControllerSettings.reset() end end } }
end

function PAGES.language()
    local cells = {}
    for _, l in ipairs((lang and lang.list and lang.list()) or {}) do
        local using = lang.get and lang.get() == l.code
        cells[#cells + 1] = { label = (using and "> " .. l.name .. " <") or l.name, lit = using,
                              fn = function() if lang.set then lang.set(l.code) end end }
    end
    local rows = {}
    for _, c in ipairs(cells) do rows[#rows + 1] = { c } end
    return "Language", rows
end

local function switch_item(id, label, on, set, note)
    return { id = id, label = label, kind = "switch", value = on and 1 or 0, set = set, note = note }
end

function PAGES.accessibility()
    local rows, cells = {}, {}
    if narrator and narrator.settings then
        local ns = narrator.settings()
        local function narr(key) return function(v) return narrator.player_set(key, v) end end
        cells[#cells + 1] = { item = switch_item("narrator", "Narrator", ns.enabled, narr("enabled"),
            not ns.available and "No speech voice was found on this computer." or nil) }
        cells[#cells + 1] = { item = { id = "narrator_mode", label = "Narrate", value = ns.mode, set = narr("mode"), options = {
            { label = "All", value = "all" }, { label = "Menus", value = "ui" }, { label = "Chat", value = "chat" },
            { label = "Events", value = "events" } } } }
        cells[#cells + 1] = { item = { id = "narrator_rate", label = "Speech Rate", min = -10, max = 10, step = 1, value = ns.rate, set = narr("rate") } }
        cells[#cells + 1] = { item = { id = "narrator_volume", label = "Speech Volume", min = 0, max = 100, step = 5, value = ns.volume,
            percent = true, set = narr("volume") } }
        local voices = narrator.voices()
        if #voices > 0 then
            local opts = { { label = "Default", value = "" } }
            for _, v in ipairs(voices) do opts[#opts + 1] = { label = v, value = v } end
            cells[#cells + 1] = { item = { id = "narrator_voice", label = "Voice", options = opts, value = ns.voice, picker = true, set = narr("voice") } }
        end
        cells[#cells + 1] = { label = "Try the Voice", fn = function()
            narrator.say(narrator.tr("narrator.test"), { force = true, category = "ui", interrupt = true })
        end }
    end
    cells[#cells + 1] = { item = switch_item("voice_mic", "Mods May Use Mic",
        engine.get_ui_setting and engine.get_ui_setting("voice_mic") == "1",
        function(v) engine.set_ui_setting("voice_mic", v ~= 0 and "1" or "0") return true end,
        "Lets mods (voice chat) use your microphone.") }
    for _, c in ipairs(client_cells("accessibility")) do cells[#cells + 1] = c end
    grid(rows, cells)
    return "Accessibility Settings", rows
end

local function text_cell(id, label, value, max_len, allowed, set, extra)
    local c = { text = { id = id, label = label, value = value, max = max_len, allowed = allowed, set = set } }
    for k, v in pairs(extra or {}) do c.text[k] = v end
    return c
end

function PAGES.online()
    local rows = {}
    head(rows, "Player")
    rows[#rows + 1] = { text_cell("name", "Player Name", engine.get_player_name() or "", 16, "^[%w_%-]$",
        function(v) return engine.set_player_name(v) end, { note = "Letters, numbers, _ and -" }) }
    rows[#rows + 1] = { text_cell("password", "Server Password", "", 64, "^[ -~]$",
        function(v) if v == "" then return true end return engine.set_player_password(v) end,
        { secret = true, is_set = engine.has_player_password and engine.has_player_password(),
          note = "Protects your name on servers. Only a hash of it is kept." }) }
    head(rows, "When You Host")
    local sv = (engine.get_server_settings and engine.get_server_settings()) or {}
    local function server(id) return function(v) return engine.set_server_setting(id, tostring(v)) end end
    rows[#rows + 1] = { text_cell("motd", "Description", sv.motd or "", 200, "^[ -~]$", server("motd")) }
    rows[#rows + 1] = { text_cell("port", "Port", tostring(sv.port or 30000), 5, "^%d$", server("port")) }
    rows[#rows + 1] = { { item = { id = "max_players", label = "Max Players", min = 2, max = 200, step = 1,
        value = sv.max_players or 50, set = server("max_players") } } }
    head(rows, "Joining")
    local cells = { { item = switch_item("auto_server_mods", "Run Server Mods",
        (engine.get_ui_setting and engine.get_ui_setting("auto_server_mods")) ~= "0",
        function(v) engine.set_ui_setting("auto_server_mods", v ~= 0 and "1" or "0") return true end,
        "ON: a server's mods are downloaded and run when you join, without asking.") } }
    if S.video.udp_input then cells[#cells + 1] = { item = S.video.udp_input } end
    for _, c in ipairs(client_cells("server")) do cells[#cells + 1] = c end
    for _, c in ipairs(client_cells("player")) do cells[#cells + 1] = c end
    grid(rows, cells)
    return "Online Options", rows
end

-- Several resource packs at once: the ones in use, the one that wins on top, then the rest. Changes show straight
-- away, in the world too.
local function use_packs(ids)
    local ok, err
    if engine.set_texture_packs then ok, err = engine.set_texture_packs(ids)
    else ok, err = engine.set_texture_pack(ids[1] or "") end             -- (an engine without stacking: one at a time)
    S.msg, S.packs = (ok == false) and err or nil, nil
end

function PAGES.packs()
    if not S.packs then                        -- (reading the folders: only when something changed)
        S.packs = { used = {}, free = {} }
        for _, p in ipairs(engine.list_texture_packs()) do
            if p.id ~= "" then
                local order = p.order or (p.active and 1) or 0
                if order > 0 then S.packs.used[order] = p else S.packs.free[#S.packs.free + 1] = p end
            end
        end
    end
    local used, free = S.packs.used, S.packs.free
    local function ids()
        local t = {}
        for i, p in ipairs(used) do t[i] = p.id end
        return t
    end
    local rows = {}
    head(rows, "In Use (top wins)")
    for i, p in ipairs(used) do
        rows[#rows + 1] = { { pack = p, buttons = {
            { label = "Up", off = i == 1, fn = function() local t = ids(); t[i - 1], t[i] = t[i], t[i - 1]; use_packs(t) end },
            { label = "Down", off = i == #used, fn = function() local t = ids(); t[i + 1], t[i] = t[i], t[i + 1]; use_packs(t) end },
            { label = "Remove", fn = function() local t = ids(); table.remove(t, i); use_packs(t) end } } } }
    end
    rows[#rows + 1] = { { pack = { title = "Default", description = "The game's own textures." }, buttons = {} } }
    head(rows, "Available")
    for _, p in ipairs(free) do
        rows[#rows + 1] = { { pack = p, buttons = { { label = "Add", fn = function()
            local t = ids()
            if engine.set_texture_packs then table.insert(t, 1, p.id) else t = { p.id } end
            use_packs(t)
        end } } } }
    end
    if #free == 0 then head(rows, "No other packs found") end
    return "Resource Packs", rows, {
        { label = "Open Pack Folder", fn = function() engine.open_texture_packs_folder() end },
        { label = "Refresh", fn = function() S.packs = nil end } }
end

-- Shader packs: pick one, and set whatever it offers
function PAGES.shaders()
    if not S.shaders then
        local id, why = engine.get_shader_pack()
        S.shaders = { list = engine.list_shader_packs(), id = id, why = why, options = engine.get_shader_pack_options() }
    end
    local d, rows = S.shaders, {}
    local function use(id)
        local ok, why = engine.set_shader_pack(id)
        S.shaders, S.msg = nil, (ok == false) and why or nil
    end
    rows[#rows + 1] = { { pack = { title = "None", description = "The game's own look." }, buttons = {
        { label = d.id == "" and "In Use" or "Use", off = d.id == "", fn = function() use("") end } } } }
    for _, p in ipairs(d.list) do
        local used = p.id == d.id
        local who = p.author ~= "" and (" (by " .. p.author .. ")") or ""
        rows[#rows + 1] = { { pack = { id = p.id, title = p.title, description = p.description .. who }, buttons = {
            { label = not used and "Use" or (p.active and "In Use" or "Retry"), off = used and p.active, fn = function() use(p.id) end } } } }
    end
    if #d.list == 0 then head(rows, "No shader packs found") end
    if d.id ~= "" and d.why ~= "" then
        head(rows, "This pack did not load")
        head(rows, (d.why:match("[^\n]*")):sub(1, 70))
    end
    local cells = {}
    for _, o in ipairs(d.options) do
        local item
        if o.toggle then
            item = { id = "sp_" .. o.id, label = o.label, kind = "toggle", value = o.value > 0.5 and 1 or 0,
                     set = function(v) S.shaders = nil return engine.set_shader_pack_option(o.id, v) end }
        else
            item = { id = "sp_" .. o.id, label = o.label, min = 0, max = 100, step = 5, percent = true, click_only = true,
                     value = math.floor((o.value - o.min) / (o.max - o.min) * 100 + 0.5) }
            item.set = function(v) o.value = o.min + (o.max - o.min) * v / 100 return engine.set_shader_pack_option(o.id, o.value) end
        end
        cells[#cells + 1] = { item = item }
    end
    if #cells > 0 then head(rows, "Pack Settings"); grid(rows, cells) end
    return "Shader Packs", rows, {
        { label = "Open Pack Folder", fn = function() engine.open_shader_packs_folder() end },
        { label = "Refresh", fn = function() S.shaders = nil end } }
end

function PAGES.mods()
    local cells = {}
    for _, s in ipairs(S.client) do if not KNOWN[s.category] then cells[#cells + 1] = { item = s } end end
    local rows = {}
    grid(rows, cells)
    return "Mod Settings", rows
end

function PAGES.pick()                -- a long list of choices: one button each
    local item = S.pick
    local rows = {}
    for _, o in ipairs((item and item.options) or {}) do
        rows[#rows + 1] = { { label = (o.value == item.value) and ("> " .. tr(o.label) .. " <") or tr(o.label), lit = o.value == item.value,
                              off = o.disabled, fn = function() if change(item, o.value) then back() end end } }
    end
    return (item and (item.label or LABELS[item.id])) or "Choose", rows
end

-- ===========================================================================
-- DRAWING
-- ===========================================================================
local function hit(r, fn) S.hits[#S.hits + 1] = { x = r.x, y = r.y, w = r.w, h = r.h, fn = fn } end

local function button_back(r, state)
    if not ui.draw_button(r.x, r.y, r.w, r.h, state) then
        local v = state == "hover" and 0.48 or state == "disabled" and 0.18 or 0.34
        rect(r.x, r.y, r.w, r.h, v, v, v, 1)
        rect(r.x, r.y, r.w, 2, 1, 1, 1, 0.2)
        rect(r.x, r.y + r.h - 2, r.w, 2, 0, 0, 0, 0.4)
    end
end
local function button(r, label, u, mx, my, off, lit)
    local hov = not off and inside(mx, my, r)
    button_back(r, off and "disabled" or hov and "hover" or "normal")
    local cap = 7.5 * u
    label = fit(tr(label), r.w - 6 * u, cap)
    local g = off and 0.6 or 1
    centred(label, r.x + r.w / 2, r.y + (r.h + cap) / 2, cap, g, g, (hov or lit) and 0.63 or g)
    if hov then
        ui.set_cursor("hand")
        if narrator and narrator.hover then narrator.hover("opt:" .. label, label) end
    end
    return hov
end

local function slider(r, item, u, mx, my, down)
    local hov = inside(mx, my, r)
    if S.drag == item.id then
        if down then
            local t = clamp((mx - r.x - 4 * u) / (r.w - 8 * u), 0, 1)
            local v = item.min + floor(t * (item.max - item.min) / item.step + 0.5) * item.step
            if v ~= item.value then change(item, v) end
        else
            S.drag = nil
        end
    end
    button_back(r, "disabled")
    local t = (item.max > item.min) and clamp((item.value - item.min) / (item.max - item.min), 0, 1) or 0
    button_back({ x = floor(r.x + t * (r.w - 8 * u)), y = r.y, w = 8 * u, h = r.h }, (hov or S.drag == item.id) and "hover" or "normal")
    local cap = 7.5 * u
    local s = fit(caption(item), r.w - 6 * u, cap)
    centred(s, r.x + r.w / 2, r.y + (r.h + cap) / 2, cap, 1, 1, (hov or S.drag == item.id) and 0.63 or 1)
    if hov and narrator and narrator.hover then narrator.hover("opt:" .. item.id, s) end
    hit(r, function(x)
        if CLICK_ONLY[item.id] or item.click_only then
            local p = clamp((x - r.x - 4 * u) / (r.w - 8 * u), 0, 1)
            change(item, item.min + floor(p * (item.max - item.min) / item.step + 0.5) * item.step)
        else
            S.drag = item.id
        end
    end)
end

local function setting(r, item, u, mx, my, down)
    if item.options then
        if button(r, caption(item), u, mx, my) then S.tip = item.note or NOTES[item.id] end
        hit(r, function()
            if item.picker or #item.options > 4 then S.pick = item; open("pick") return end
            local at = 0
            for i, o in ipairs(item.options) do if o.value == item.value then at = i end end
            for k = 1, #item.options do                           -- the next one this computer can run
                local o = item.options[(at + k - 1) % #item.options + 1]
                if not o.disabled then change(item, o.value) break end
            end
            refresh()
        end)
    elseif is_switch(item) or item.id == "main_hand" then
        if button(r, caption(item), u, mx, my) then S.tip = item.note or NOTES[item.id] end
        hit(r, function() change(item, (item.value ~= 0) and 0 or 1); refresh() end)
    elseif item.min then
        slider(r, item, u, mx, my, down)
        if inside(mx, my, r) then S.tip = item.note or NOTES[item.id] end
    end
end

local function field(r, t, u, mx, my)
    local cap = 7.5 * u
    put(tr(t.label), r.x, r.y + (r.h + cap) / 2, cap, 1, 1, 1)
    local f = { x = r.x + r.w - 190 * u, y = r.y, w = 190 * u, h = r.h }
    local editing = S.editing and S.editing.id == t.id
    rect(f.x, f.y, f.w, f.h, editing and 1 or 0.62, editing and 1 or 0.62, editing and 1 or 0.62, 1)
    rect(f.x + u, f.y + u, f.w - 2 * u, f.h - 2 * u, 0, 0, 0, 1)
    local shown, dim = "", false
    if editing then
        shown = t.secret and string.rep("*", #S.text) or S.text
        while #shown > 0 and tw(shown, cap) > f.w - 14 * u do shown = shown:sub(2) end
        if (ui.get_time() * 2) % 2 < 1 then shown = shown .. "_" end
    elseif t.secret then shown, dim = t.is_set and "********" or "Not set", not t.is_set
    else shown, dim = fit(tostring(t.value), f.w - 10 * u, cap), t.value == "" end
    put(shown, f.x + 5 * u, f.y + (f.h + cap) / 2, cap, dim and 0.6 or 1, dim and 0.6 or 1, dim and 0.6 or 1)
    if inside(mx, my, r) then S.tip = editing and "Press Enter to save." or t.note end
    hit(f, function() S.editing, S.text, S.waiting = t, t.secret and "" or tostring(t.value), nil end)
end

local function set_bind(action, key)
    local gid = tostring(action):match("^gamemod:(.+)$")
    if gid and keybinds and keybinds.set then return keybinds.set(gid, key) end
    local mod, id = tostring(action):match("^mod:([^/]+)/(.+)$")
    if mod and engine.set_mod_keybind then return engine.set_mod_keybind(mod, id, key) end
    return engine.set_keybind(action, key)
end

local function bind_row(r, c, u, mx, my)
    local b, cap = c.bind, 7.5 * u
    put(fit(tr(b.label or b.action), r.w - 140 * u, cap), r.x, r.y + (r.h + cap) / 2, cap, 1, 1, 1)
    local waiting = S.waiting == b.action
    local k = { x = r.x + r.w - 130 * u, y = r.y, w = 80 * u, h = r.h }
    local hov = inside(mx, my, k)
    button_back(k, hov and "hover" or "normal")
    local label = waiting and "> ??? <" or tostring(b.key_name or b.key)
    label = fit(label, k.w - 4 * u, cap)
    centred(label, k.x + k.w / 2, k.y + (k.h + cap) / 2, cap, 1, waiting and 1 or (c.clash and 0.35 or 1), waiting and 0.33 or (c.clash and 0.35 or 1))
    if hov then ui.set_cursor("hand") end
    if waiting then S.tip = "Press a key or mouse button. Escape cancels."
    elseif c.clash and hov then S.tip = "Another control uses this key too." end
    hit(k, function() S.waiting, S.editing = (not waiting) and b.action or nil, nil end)
    local x = { x = r.x + r.w - 46 * u, y = r.y, w = 46 * u, h = r.h }
    local changed = b.default_key ~= nil and b.key ~= b.default_key
    button(x, "Reset", u, mx, my, not changed)
    if changed then hit(x, function() set_bind(b.action, b.default_key); S.waiting = nil; refresh() end) end
end

local function pack_row(r, c, u, mx, my)
    local p, cap = c.pack, 7.5 * u
    local x = r.x + r.w
    for i = #c.buttons, 1, -1 do
        local b = c.buttons[i]
        local w = (#b.label > 4 and 50 or 36) * u
        x = x - w
        local br = { x = x, y = r.y, w = w, h = r.h }
        button(br, b.label, u, mx, my, b.off)
        if not b.off then hit(br, b.fn) end
        x = x - 2 * u
    end
    local name = fit((p.title ~= "" and p.title) or p.id, x - r.x - 4 * u, cap)
    put(name, r.x, r.y + (r.h + cap) / 2, cap, 1, 1, 1)
    if inside(mx, my, { x = r.x, y = r.y, w = x - r.x, h = r.h }) and p.description and p.description ~= "" then
        S.tip = p.description
    end
end

local function draw(W, H)
    local u = max(1, floor(min(W / 330, H / 240)))
    local mx, my, down = ui.get_mouse()
    S.hits, S.tip = {}, nil
    if S.page == "controller" and ControllerSettings and ControllerSettings.tick then ControllerSettings.tick() end
    local page = PAGES[S.page] or PAGES.main
    local title, rows, extra = page()
    local in_game = engine.is_in_game and engine.is_in_game()
    rect(0, 0, W, H, 0, 0, 0, in_game and 0.62 or 0.40)

    local top, bottom = floor(30 * u), floor(H - 32 * u)
    local main = S.page == "main"
    if not main then                                       -- the darker band the list scrolls in
        rect(0, top, W, bottom - top, 0, 0, 0, 0.42)
        rect(0, top, W, u, 0, 0, 0, 0.6); rect(0, top - u, W, u, 1, 1, 1, 0.22)
        rect(0, bottom - u, W, u, 0, 0, 0, 0.6); rect(0, bottom, W, u, 1, 1, 1, 0.22)
    end
    centred(tr(title), W / 2, 18 * u, 8 * u, 1, 1, 1)

    local bw, bh, gap = 310 * u, 20 * u, 4 * u
    local x0 = floor((W - bw) / 2)
    local y = main and floor(max(34 * u, H / 6)) or top + 5 * u
    -- how far the list can scroll: the last rows just fill it
    local fits, used = #rows, 0
    for i = #rows, 1, -1 do
        used = used + (rows[i].small and 2 * gap or bh + gap)
        if used > bottom - top - 6 * u then break end
        fits = i - 1
    end
    S.rows_max = main and 0 or fits
    S.scroll = clamp(S.scroll, 0, S.rows_max)

    for i = S.scroll + 1, #rows do
        local row = rows[i]
        local h = row.small and gap or bh
        if y + h > bottom - 2 * u then break end
        for col = 1, 2 do
            local c = row[col]
            if c and not c.gap then
                local half = (bw - 10 * u) / 2
                local r = { x = floor(x0 + (col - 1) * (half + 10 * u)), y = y, w = floor(row.two and half or bw), h = bh }
                if c.head then centred(tr(c.head), W / 2, y + bh - 6 * u, 7.5 * u, 1, 1, 0.63)
                elseif c.item then setting(r, c.item, u, mx, my, down)
                elseif c.text then field(r, c.text, u, mx, my)
                elseif c.bind then bind_row(r, c, u, mx, my)
                elseif c.pack then pack_row(r, c, u, mx, my)
                else
                    if button(r, c.label, u, mx, my, c.off, c.lit) then S.tip = c.note end
                    if c.off then if inside(mx, my, r) then S.tip = c.note end
                    else hit(r, function() if c.go then open(c.go) else c.fn() end end) end
                end
            end
        end
        y = y + h + gap
    end

    if S.rows_max > 0 then
        local track = bottom - top
        local thumb = max(16 * u, track * (#rows - S.rows_max) / #rows)
        local bx = x0 + bw + 8 * u
        rect(bx, top, 4 * u, track, 0, 0, 0, 0.8)
        rect(bx, top + (track - thumb) * S.scroll / S.rows_max, 4 * u, thumb, 0.6, 0.6, 0.6, 1)
    end

    -- Done (and the page's own button beside it)
    local fy = H - 26 * u
    local buttons = {}
    for _, e in ipairs(extra or {}) do buttons[#buttons + 1] = e end
    buttons[#buttons + 1] = { label = "Done", fn = done }
    local w = (#buttons == 1) and 200 * u or math.min(150 * u, (W - 6 * u * (#buttons + 1)) / #buttons)
    local x = floor((W - (#buttons * w + (#buttons - 1) * 8 * u)) / 2)
    for _, b in ipairs(buttons) do
        local r = { x = x, y = fy, w = w, h = bh }
        button(r, b.label, u, mx, my)
        hit(r, b.fn)
        x = x + w + 8 * u
    end

    local note = S.msg or S.tip
    if note then                                           -- a tooltip by the pointer
        local cap = 6.5 * u
        local lines, line = {}, ""
        for word in tr(note):gmatch("%S+") do
            local try = line == "" and word or (line .. " " .. word)
            if tw(try, cap) > 180 * u and line ~= "" then lines[#lines + 1] = line; line = word else line = try end
        end
        lines[#lines + 1] = line
        local wide = 0
        for _, l in ipairs(lines) do wide = max(wide, tw(l, cap)) end
        local ph = #lines * cap * 1.5 + 6 * u
        local px = clamp(mx + 8 * u, 4 * u, W - wide - 10 * u)
        local py = (my + 12 * u + ph > H) and (my - ph - 6 * u) or (my + 12 * u)
        rect(px - 4 * u, py, wide + 8 * u, ph, 0.06, 0.02, 0.10, 0.95)
        rect(px - 3 * u, py + u, wide + 6 * u, u, 0.35, 0.15, 0.65, 1)
        for i, l in ipairs(lines) do put(l, px, py + 3 * u + i * cap * 1.5 - 2 * u, cap, 1, S.msg and 0.45 or 1, S.msg and 0.4 or 1) end
    end
end

-- ===========================================================================
-- THE HOOKS (each falls back to the base screen if this one ever breaks)
-- ===========================================================================
local function guard(fn, fallback, ...)
    if not S.broken then
        local ok, result = pcall(fn, ...)
        if ok then return result end
        S.broken = true
        print("[Mineclonia] the Options screen failed (" .. tostring(result) .. "): using the base screen")
        if base.opened then base.opened() end
    end
    return fallback and fallback(...)
end

function render_settings(W, H) return guard(draw, base.render, W, H) end

function handle_settings_click(mx, my, W, H)
    return guard(function()
        if S.editing then                                  -- clicking elsewhere saves what was typed
            local t = S.editing
            S.editing = nil
            local ok, err = t.set(S.text)
            if ok == false then S.msg = err end
            refresh()
        end
        S.msg = nil
        for i = #S.hits, 1, -1 do
            local h = S.hits[i]
            if inside(mx, my, h) then h.fn(mx, my) break end
        end
        S.hits = {}                                        -- (the next frame makes them anew)
        return true
    end, base.click, mx, my, W, H)
end

function handle_settings_scroll(dy)
    return guard(function() S.scroll = clamp(S.scroll - (dy > 0 and 1 or dy < 0 and -1 or 0), 0, S.rows_max) end, base.scroll, dy)
end

function handle_settings_key(key, action, mods)
    return guard(function()
        local press = action == ui.actions.PRESS
        if S.editing then
            if not press and action ~= ui.actions.REPEAT then return true end
            if key == ui.keys.ESCAPE then S.editing = nil
            elseif key == ui.keys.ENTER or key == ui.keys.KP_ENTER then
                local ok, err = S.editing.set(S.text)
                if ok == false then S.msg = err else S.editing, S.msg = nil, nil; refresh() end
            elseif key == ui.keys.BACKSPACE then S.text = S.text:sub(1, -2) end
            return true
        end
        if S.waiting then
            if not press then return true end
            if key ~= ui.keys.ESCAPE then
                local ok, err = set_bind(S.waiting, key)
                S.msg = (ok == false) and err or nil
            end
            S.waiting = nil
            refresh()
            return true
        end
        if key == ui.keys.ESCAPE and S.page ~= "main" then
            if press then back() end
            return true
        end
        return false                                       -- Escape on the first page closes Options
    end, base.key, key, action, mods)
end

function handle_settings_mouse(code)
    return guard(function()
        if not S.waiting then return false end
        local ok, err = set_bind(S.waiting, code)
        S.msg = (ok == false) and err or nil
        S.waiting = nil
        refresh()
        return true
    end, base.mouse, code)
end

function handle_settings_char(codepoint, ch)
    return guard(function()
        local t = S.editing
        if not t or not ch or ch == "" then return false end
        if ch:match(t.allowed) and #S.text < t.max then S.text = S.text .. ch end
        return true
    end, base.char, codepoint, ch)
end

function on_settings_opened()
    S.page, S.back, S.scroll, S.waiting, S.editing, S.msg, S.drag, S.pick, S.broken = "main", {}, 0, nil, nil, nil, nil, nil, false
    S.packs = nil
    if ControllerSettings and ControllerSettings.cancel_rebind then ControllerSettings.cancel_rebind() end
    guard(refresh)
end

function settings_set_tab(id)
    local page = ({ video = "video", sound = "sound", controls = "controls", controller = "controller", accessibility = "accessibility",
                    language = "language", player = "online", server = "online" })[id]
    if not page then return false end
    S.page, S.back, S.scroll = page, { "main" }, 0
    return true
end

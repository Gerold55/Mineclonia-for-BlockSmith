-- 1.12: saved toolbars and the tutorial hints. Both are the player's own, on this computer, for every world
-- (kept with engine.set_ui_setting).
local function setting(k) return engine.get_ui_setting and engine.get_ui_setting(k) end
local function keep(k, v) if engine.set_ui_setting then engine.set_ui_setting(k, v) end end
local function pack(v) return (v:gsub("~", "~t"):gsub("=", "~e"):gsub("#", "~h")) end
local function unpack_(v) return (v:gsub("~e", "="):gsub("~h", "#"):gsub("~t", "~")) end
local function slot_key(bar, i) return "mcl_bar_" .. bar .. "_" .. i end
local SLOTS = 9

local function save_bar(bar)
    local any = false
    for i = 1, SLOTS do
        local name, _, meta = hotbar.get_slot(i)
        local v = nil
        if name and name ~= "" and name ~= "air" then
            v = pack((meta and meta ~= "") and (name .. "|" .. meta) or name)
            if #v > 64 then v = pack(name) end              -- (too much written on it: the plain item)
            any = true
        end
        keep(slot_key(bar, i), v)
    end
    return any
end
local function load_bar(bar)
    local got = {}
    for i = 1, SLOTS do
        local v = setting(slot_key(bar, i))
        if v then got[i] = unpack_(v) end
    end
    if not next(got) then return false end
    for i = 1, SLOTS do
        local name, meta = (got[i] or ""):match("^([^|]*)|?(.*)$")
        if name and name ~= "" and engine.get_block_id(name) ~= 0 then hotbar.set_slot(i, name, 1, meta) else hotbar.set_slot(i, "air", 0) end
    end
    return true
end

-- the creative tab: a row for each toolbar; an empty one shows a sheet of paper saying how to fill it
function mcl.toolbar_items()
    local out = {}
    for bar = 1, 9 do
        local row, any = {}, false
        for i = 1, SLOTS do
            local v = setting(slot_key(bar, i))
            row[i] = v and unpack_(v) or false
            if v then any = true end
        end
        if not any then row[bar] = "paper|toolbar=" .. bar end
        for i = 1, SLOTS do out[#out + 1] = row[i] end
    end
    return out
end
mcl.tooltip_lines[#mcl.tooltip_lines + 1] = function(stack, lines)
    local bar = tostring(stack.meta or ""):match("^toolbar=(%d)$")
    if bar then lines[#lines + 1] = "Save your hotbar here with " .. mcl.toolbar_key_names[1] .. " + " .. bar end
end

local save_key, load_key
mcl.toolbar_key_names = { "C", "X" }
if keybinds and keybinds.register and ui and ui.keys and type(ui.keys.C) == "number" then     -- (a server has no keys)
    save_key = keybinds.register("toolbar_save", { label = "Save Toolbar (+ 1-9)", default = ui.keys.C, category = "Creative" }, function() end)
    load_key = keybinds.register("toolbar_load", { label = "Load Toolbar (+ 1-9)", default = ui.keys.X, category = "Creative" }, function() end)
end
function mcl.toolbar_key_held()
    if not engine.is_creative() then return nil end
    if save_key and ui.is_key_down(save_key.key()) then return "save" end
    if load_key and ui.is_key_down(load_key.key()) then return "load" end
end

local note, note_t = nil, 0
local slot_before, restore = nil, nil
-- a number pressed while the save or load key is down (from the game, or the creative screen)
function mcl.toolbar_number(bar)
    local how = mcl.toolbar_key_held()
    if not how then return false end
    local save_name, load_name = save_key and save_key.name() or "C", load_key and load_key.name() or "X"
    mcl.toolbar_key_names = { save_name, load_name }
    restore = slot_before                                    -- (the number was for the toolbar, not the hand)
    if how == "save" then
        note = save_bar(bar) and ("Item hotbar saved (restore with " .. load_name .. " + " .. bar .. ")") or ("Toolbar " .. bar .. " cleared")
    else note = load_bar(bar) and ("Toolbar " .. bar .. " loaded") or ("Toolbar " .. bar .. " is empty") end
    note_t = 2.5
    return true
end
local previous_key = on_key
function on_key(key, action, ...)
    if action == ui.actions.PRESS then
        local bar = key - ui.keys["1"] + 1
        if bar >= 1 and bar <= 9 then mcl.toolbar_number(bar) end
    end
    if previous_key then return previous_key(key, action, ...) end
end
local function toolbar_keys()
    if restore then hotbar.set_active_slot(restore) restore = nil end
    if not mcl.toolbar_key_held() then slot_before = nil
    elseif not slot_before then slot_before = hotbar.get_active_slot() end
end

-- ---- first steps (survival), top right until each is done ----
local STEPS = {
    { "Move about", "Walk with W A S D, jump with Space", "grass" },
    { "Find a tree", "Go up to a tree trunk", "log" },
    { "Punch the tree", "Hold the left button on the trunk", "log" },
    { "Open your inventory", "Press E", "chest" },
    { "Craft wooden planks", "Put the wood in the crafting squares", "planks" },
}
local step = nil                 -- 1..5; 6 = done
local walked, last, look_t = 0, nil, 0
local function has(pattern)
    for _, s in ipairs(mcl.carried_stacks()) do if s.name:find(pattern) then return true end end
    return false
end
local function done(n) step = n + 1 keep("mcl_tutorial", tostring(step)) end
local function tutorial(dt)
    if not step then step = tonumber(setting("mcl_tutorial")) or 1 end
    if step > #STEPS or engine.is_creative() then return end
    if has("planks") then done(#STEPS) return end
    local x, y, z = engine.get_player_position()
    if not x then return end
    if step == 1 then
        if last then
            local d = math.sqrt((x - last[1]) ^ 2 + (z - last[2]) ^ 2)
            if d < 2 then walked = walked + d end
        end
        last = { x, z }
        if walked > 6 then done(1) end
    elseif step == 2 then
        look_t = look_t - dt
        if look_t <= 0 then
            look_t = 0.5
            for dx = -2, 2 do for dz = -2, 2 do
                if engine.get_block_name(math.floor(x) + dx, math.floor(y) + 1, math.floor(z) + dz):find("log") then done(2) return end
            end end
        end
    elseif step == 3 and has("log") then done(3)
    elseif step == 4 and engine.is_inventory_open() then done(4) end
end

local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not engine.is_in_game() or (engine.is_server and engine.is_server()) then return end
    note_t = math.max(0, note_t - (dt or 0))
    toolbar_keys()
    if not (engine.is_paused and engine.is_paused()) then tutorial(dt or 0) end
end

-- a toast has the corner to itself while it shows (the hint comes back after it)
local function toast_showing()
    if not (hud and hud.list) then return false end
    for _, p in pairs(hud.list()) do
        local piece = type(p) == "table" and p or (hud.get and hud.get(p))
        if piece and piece.position == "top_right" then return true end
    end
    return false
end

local previous_hud = render_hud
function render_hud(W, H, ...)
    if previous_hud then previous_hud(W, H, ...) end
    local s = math.max(1, math.floor(math.min(W / 320, H / 240)))
    if note_t > 0 and note then
        local sc = s * 0.4
        ui.draw_text(note, (W - ui.text_width(note, sc)) / 2, H - 52 * s, sc, 1, 1, 1, math.min(1, note_t))
    end
    if step and step <= #STEPS and not engine.is_creative() and not engine.is_inventory_open() and not toast_showing() then
        local t = STEPS[step]
        local w, h = math.max(160 * s, ui.text_width(t[2], s * 0.34) + 40 * s), 32 * s
        local x, y = W - w - 4 * s, 4 * s
        ui.draw_rect(x, y, w, h, 0.08, 0.08, 0.1, 0.85)
        ui.draw_rect_outline(x, y, w, h, s, 0.7, 0.7, 0.75, 1)
        ui.draw_block_icon(t[3], x + 6 * s, y + 7 * s, 18 * s)
        ui.draw_text(t[1], x + 30 * s, y + 13 * s, s * 0.4, 1, 0.95, 0.4, 1)
        ui.draw_text(t[2], x + 30 * s, y + 26 * s, s * 0.34, 1, 1, 1, 1)
    end
end

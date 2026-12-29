-- Mineclonia's Create New World, laid out like Minecraft's: Game, World and More tabs over two buttons.
-- The engine still does the work (text boxes, the Mods list, flat world layers, making the world): see
-- world_select.create in mods/base/world_select.lua.

local floor, min, max = math.floor, math.min, math.max
local TABS = { "Game", "World", "More" }

local function tr(s)
    if type(s) == "string" and lang and lang.gettext then return lang.gettext(s) end
    return s
end
local cap1
local function sc(cap) cap1 = cap1 or max(0.01, ui.text_height(1)); return cap / cap1 end
local function words(s, x, y, cap, r, g, b, a)            -- y is the baseline; with Minecraft's drop shadow
    local scale, o = sc(cap), max(1, floor(cap / 7))
    ui.draw_text(s, floor(x) + o, floor(y) + o, scale, r * 0.22, g * 0.22, b * 0.22, a or 1)
    ui.draw_text(s, floor(x), floor(y), scale, r, g, b, a or 1)
end
local function centred(s, cx, y, cap, r, g, b, a) words(s, cx - ui.text_width(s, sc(cap)) / 2, y, cap, r, g, b, a) end
local function inside(mx, my, r) return mx >= r.x and mx < r.x + r.w and my >= r.y and my < r.y + r.h end

-- ---- movement ----
local tab, tab_from, slide = 1, 1, 1          -- slide: 0 just switched .. 1 settled
local marker = 1                              -- where the line under the tabs is, in tabs
local shown = 0                               -- fade in of the whole screen
local glow, last, dt = {}, 0, 0
local function ease(v, to, rate) return v + (to - v) * min(1, dt * rate) end
local preset = 1
local function clock()
    local now = ui.get_time()
    if now - last > 0.25 then preset = 1; shown, tab, slide, marker, glow = 0, 1, 1, 1, {} end      -- (the screen was just opened)
    dt, last = max(0, min(0.05, now - last)), now
    shown, slide, marker = ease(shown, 1, 14), ease(slide, 1, 13), ease(marker, tab, 16)
end
local function switch(api, to)
    if to == tab then return end
    tab_from, tab, slide = tab, to, 0
    api.state.focus = to == 1 and "name" or nil
end

-- ---- what is on the screen ----
local picked, pick          -- (below)
local customising = false
local rules_page = false       -- (1.16) Create World > More > Game Rules
local GAME_RULES = {           -- { rule, label, default }
    { "keepInventory", "Keep Inventory", "false" }, { "doMobSpawning", "Mob Spawning", "true" },
    { "mobGriefing", "Mob Griefing", "true" }, { "doMobLoot", "Mob Loot", "true" },
    { "doTileDrops", "Block Drops", "true" }, { "doFireTick", "Fire Spreads", "true" },
    { "naturalRegeneration", "Healing", "true" }, { "fallDamage", "Fall Damage", "true" },
    { "fireDamage", "Fire Damage", "true" }, { "drowningDamage", "Drowning", "true" },
    { "doDaylightCycle", "Day Cycle", "true" }, { "doWeatherCycle", "Weather Cycle", "true" },
    { "announceAdvancements", "Advancements", "true" }, { "commandBlockOutput", "Command Output", "true" },
    { "doLimitedCrafting", "Recipe Lock", "false" }, { "forgiveDeadPlayers", "Forgive Dead", "true" },
    { "universalAnger", "Universal Anger", "false" }, { "doInsomnia", "Phantoms", "true" },
    { "doImmediateRespawn", "Instant Respawn", "false" }, { "doPatrolSpawning", "Patrols", "true" },
    { "doTraderSpawning", "Traders", "true" },
}
local NUMBER_RULES = {         -- typed in; left empty they keep the usual value
    { "randomTickSpeed", "Random Tick Speed", "3" }, { "maxEntityCramming", "Entity Cramming", "24" },
    { "maxCommandChainLength", "Command Chain Limit", "65536" },
}
-- ---- 1.8: the Customized world type's settings. They are choices like the difficulty, shown on their own page ----
local function ch(id, label, default, list)
    local choices = {}
    for _, c in ipairs(list) do choices[#choices + 1] = { id = c[1], label = tr(c[2]) } end
    return { id = id, label = label, default = default, choices = choices }
end
local ONOFF = { { "on", "ON" }, { "off", "OFF" } }
local AMOUNT = { { "normal", "Normal" }, { "many", "Many" }, { "none", "None" }, { "few", "Few" } }
local CUSTOM = {
    ch("c_sea", "Sea Level", "62", { { "62", "Normal" }, { "70", "70" }, { "80", "80" }, { "90", "90" },
                                     { "32", "32" }, { "48", "48" } }),
    ch("c_height", "Land Height", "normal", { { "normal", "Normal" }, { "high", "Tall" }, { "flat", "Nearly flat" }, { "low", "Low" } }),
    ch("c_biomes", "Biome Size", "normal", { { "normal", "Normal" }, { "large", "Large" }, { "huge", "Huge" }, { "small", "Small" } }),
    ch("c_caves", "Caves", "on", ONOFF), ch("c_ravines", "Ravines", "on", ONOFF),
    ch("c_dungeons", "Dungeons", "normal", AMOUNT), ch("c_ores", "Ores", "normal", AMOUNT),
    ch("c_stones", "Granite & co", "normal", AMOUNT), ch("c_lava", "Lava Seas", "off", { { "off", "OFF" }, { "on", "ON" } }),
    ch("c_villages", "Villages", "on", ONOFF), ch("c_mineshafts", "Mineshafts", "on", ONOFF),
    ch("c_strongholds", "Strongholds", "on", ONOFF), ch("c_temples", "Temples", "on", ONOFF),
    ch("c_monuments", "Monuments", "on", ONOFF),
}
-- ---- 1.13: the Buffet world type: a shape of world, all of one biome ----
local BUFFET_BIOMES = {
    { "plains", "Plains" },
    { "sunflower_plains", "Sunflower Plains" },
    { "forest", "Forest" },
    { "forest_hills", "Wooded Hills" },
    { "flower_forest", "Flower Forest" },
    { "birch_forest", "Birch Forest" },
    { "birch_forest_m", "Tall Birch Forest" },
    { "roofed_forest", "Dark Forest" },
    { "taiga", "Taiga" },
    { "taiga_m", "Taiga Mountains" },
    { "mega_taiga", "Giant Tree Taiga" },
    { "mega_spruce_taiga", "Giant Spruce Taiga" },
    { "cold_taiga", "Snowy Taiga" },
    { "snowy_plains", "Snowy Tundra" },
    { "ice_mountains", "Snowy Mountains" },
    { "ice_spikes", "Ice Spikes" },
    { "mountains", "Mountains" },
    { "mountains_plus", "Wooded Mountains" },
    { "mountains_m", "Gravelly Mountains" },
    { "desert", "Desert" },
    { "desert_hills", "Desert Hills" },
    { "desert_m", "Desert Lakes" },
    { "savanna", "Savanna" },
    { "savanna_plateau", "Savanna Plateau" },
    { "savanna_m", "Shattered Savanna" },
    { "mesa", "Badlands" },
    { "mesa_plateau", "Badlands Plateau" },
    { "mesa_plateau_f", "Wooded Badlands" },
    { "mesa_bryce", "Eroded Badlands" },
    { "jungle", "Jungle" },
    { "jungle_hills", "Jungle Hills" },
    { "jungle_edge", "Jungle Edge" },
    { "jungle_m", "Modified Jungle" },
    { "swamp", "Swamp" },
    { "swamp_m", "Swamp Hills" },
    { "river", "River" },
    { "frozen_river", "Frozen River" },
    { "beach", "Beach" },
    { "cold_beach", "Snowy Beach" },
    { "stone_beach", "Stone Shore" },
    { "mushroom_island", "Mushroom Fields" },
    { "mushroom_shore", "Mushroom Field Shore" },
    { "ocean", "Ocean" },
    { "deep_ocean", "Deep Ocean" },
    { "warm_ocean", "Warm Ocean" },
    { "lukewarm_ocean", "Lukewarm Ocean" },
    { "deep_lukewarm_ocean", "Deep Lukewarm Ocean" },
    { "cold_ocean", "Cold Ocean" },
    { "deep_cold_ocean", "Deep Cold Ocean" },
    { "frozen_ocean", "Frozen Ocean" },
    { "deep_frozen_ocean", "Deep Frozen Ocean" },
}
local STYLE = ch("c_style", "World", "surface", { { "surface", "Surface" }, { "caves", "Caves" }, { "floating", "Floating Islands" } })
local BIOME = ch("c_buffet", "Biome", "plains", BUFFET_BIOMES)
local biome_page = 0
local PRESETS = {
    { "Default", {} },
    { "Water World", { c_sea = "90" } },
    { "Dry Land", { c_sea = "32" } },
    { "Cave Delight", { c_dungeons = "many", c_ores = "many", c_height = "high" } },
    { "Good Luck", { c_lava = "on", c_height = "high", c_sea = "48" } },
}

local function layout(api, W, H)
    local k = max(1, min(4, floor(min(W / 320, H / 240) * 2) / 2))
    local L = { k = k, head = floor(30 * k), foot = floor(36 * k), buttons = {}, texts = {}, fields = {} }
    local s = api.state
    local cx, cw = floor(W / 2), floor(210 * k)
    local x = cx - floor(cw / 2)
    local y = L.head + floor(16 * k)
    local function button(id, label, action, opts)
        opts = opts or {}
        local b = { id = id, x = opts.x or x, y = y, w = opts.w or cw, h = floor(20 * k), label = label,
                    action = action, off = opts.off }
        L.buttons[#L.buttons + 1] = b
        return b
    end
    local function text(str, cap, grey, gap)
        L.texts[#L.texts + 1] = { str, x, y + cap * k, cap * k, grey }
        y = y + floor((cap + (gap or 4)) * k)
    end
    local function field(which, placeholder)
        L.fields[#L.fields + 1] = { which = which, placeholder = placeholder, x = x, y = y, w = cw, h = floor(20 * k) }
        y = y + floor(26 * k)
    end

    if tab == 1 then
        text(tr("World Name"), 7, true, 5)
        field("name", tr("New World"))
        local modes = api.modes()
        if #modes > 0 then
            local at = 1
            for i, m in ipairs(modes) do if m.id == s.game_mode then at = i end end
            y = y + floor(6 * k)
            button("mode", tr("Game Mode") .. ": " .. modes[at].label, function() s.game_mode = modes[at % #modes + 1].id end)
            y = y + floor(26 * k)
            text(modes[at].text, 6.5, true)
        end
        for _, c in ipairs(api.world_choices and api.world_choices() or {}) do
            if not c.id:find("^c_") then
            local held = c.id == "difficulty" and s.game_mode == "hardcore"
            y = y + floor(2 * k)
            button("pick_" .. c.id, c.label .. ": " .. (held and tr("Hard") or c.value_label), function() api.cycle_choice(c.id) end,
                   { off = held })
            y = y + floor(23 * k)
            if not held and c.text then text(c.text, 6.5, true) end
            end
        end
    elseif tab == 2 and customising == "buffet" then
        y = L.head + floor(2 * k)
        local _, style = picked(api, "c_style")
        button("style", tr("World") .. ": " .. tr(style and style.value_label or ""), function() api.cycle_choice("c_style") end)
        y = y + floor(22 * k)
        local now = picked(api, "c_buffet")
        local per, col_w = 12, floor((cw - 4 * k) / 2)
        local pages = math.ceil(#BUFFET_BIOMES / per)
        for n = 1, per do
            local b = BUFFET_BIOMES[biome_page * per + n]
            if b then
                local col = (n - 1) % 2
                button("biome_" .. b[1], (now == b[1] and "> " or "") .. tr(b[2]) .. (now == b[1] and " <" or ""),
                       function() pick(api, "c_buffet", b[1]) end, { x = x + col * (col_w + floor(4 * k)), w = col_w })
                L.buttons[#L.buttons].h = floor(15 * k)
            end
            if n % 2 == 0 then y = y + floor(16 * k) end
        end
        y = y + floor(3 * k)
        local half = floor((cw - 4 * k) / 2)
        button("more", tr("More Biomes") .. " (" .. (biome_page + 1) .. "/" .. pages .. ")", function() biome_page = (biome_page + 1) % pages end,
               { w = half })
        button("done", tr("Done"), function() customising = false end, { x = x + cw - half, w = half })
    elseif tab == 2 and customising then
        y = L.head + floor(4 * k)
        button("preset", tr("Preset") .. ": " .. tr(PRESETS[preset][1]), function()
            preset = preset % #PRESETS + 1
            for _, c in ipairs(CUSTOM) do pick(api, c.id, PRESETS[preset][2][c.id] or c.default) end
        end)
        y = y + floor(22 * k)
        local half = floor((cw - 4 * k) / 2)
        for i, c in ipairs(CUSTOM) do
            local right = i % 2 == 0
            local _, now = picked(api, c.id)
            button("set_" .. c.id, tr(c.label) .. ": " .. (now and now.value_label or ""), function() api.cycle_choice(c.id) end,
                   { x = right and x + cw - half or x, w = half })
            L.buttons[#L.buttons].h = floor(16 * k)
            if right or i == #CUSTOM then y = y + floor(17 * k) end
        end
        y = y + floor(2 * k)
        button("done", tr("Done"), function() customising = false end)
    elseif tab == 2 then
        local flat = s.world_type == "superflat"
        -- World Type goes round: Default, Superflat, Large Biomes, Amplified (those two are options of a default world)
        local opts, large, amp = {}, nil, nil
        for _, o in ipairs(api.world_options()) do
            if o.id == "large_biomes" then large = o elseif o.id == "amplified" then amp = o else opts[#opts + 1] = o end
        end
        local is_large = not flat and large ~= nil and large.on
        local is_amp = not flat and amp ~= nil and amp.on
        local custom = not flat and picked(api, "c_type") == "customized"
        local buffet = not flat and picked(api, "c_type") == "buffet"
        button("type", tr("World Type") .. ": " .. (flat and tr("Superflat") or custom and tr("Customized") or buffet and tr("Buffet") or is_amp and tr("AMPLIFIED")
            or is_large and tr("Large Biomes") or tr("Default")), function()
            local function set(o, id, on) if o and o.on ~= on then api.toggle_option(id) end end
            local function types(l, a) set(large, "large_biomes", l); set(amp, "amplified", a) end
            if flat then s.world_type = "default"; types(true, false)
            elseif custom then pick(api, "c_type", "buffet")
            elseif buffet then
                pick(api, "c_type", "default")
                if api.can_flat() then s.world_type = "superflat" else types(true, false) end
            elseif is_large then types(false, true)
            elseif is_amp then types(false, false); pick(api, "c_type", "customized")
            elseif api.can_flat() then s.world_type = "superflat"
            else types(true, false) end
        end, { off = not (api.can_flat() or large) })
        if is_amp then text(tr("Just for fun! Requires a beefy computer."), 6.5, true) y = y + floor(8 * k) end
        y = y + floor(24 * k)
        if custom or buffet then
            button("custom", tr("Customize") .. "...", function() customising = buffet and "buffet" or true end)
            y = y + floor(24 * k)
        end
        if flat then
            local n, biome = api.flat_summary()
            button("flat", tr("Customize") .. "  (" .. n .. " " .. tr("layers") .. ", " .. biome .. ")", api.customize_flat)
            y = y + floor(24 * k)
        end
        y = y + floor(6 * k)
        text(tr("Seed for the World Generator"), 7, true, 5)
        field("seed", tr("Leave blank for a random seed"))
        y = y + floor(4 * k)
        local half = floor((cw - 4 * k) / 2)
        for i, o in ipairs(opts) do
            local right = i % 2 == 0
            button("opt_" .. o.id, o.label .. ": " .. (o.on and tr("ON") or tr("OFF")), function() api.toggle_option(o.id) end,
                   { x = right and x + cw - half or x, w = half })
            if right or i == #opts then y = y + floor(24 * k) end
        end
    elseif rules_page then
        local wide = floor(min(W - 8 * k, 480 * k))
        local col = floor((wide - 12 * k) / 4)
        text(tr("Game Rules"), 7, true, 5)
        for i, r in ipairs(GAME_RULES) do
            local c = (i - 1) % 4
            local on = (api.rule(r[1]) or r[3]) == "true"
            button("rule_" .. r[1], tr(r[2]) .. ": " .. (on and tr("ON") or tr("OFF")), function()
                local to = on and "false" or "true"
                api.set_rule(r[1], to ~= r[3] and to or nil)
            end, { x = cx - floor(wide / 2) + c * (col + 4 * k), w = col })
            L.buttons[#L.buttons].h = floor(16 * k)
            if c == 3 or i == #GAME_RULES then y = y + floor(17 * k) end
        end
        y = y + floor(2 * k)
        local third = floor((wide - 8 * k) / 3)
        for i, r in ipairs(NUMBER_RULES) do
            local bx = cx - floor(wide / 2) + (i - 1) * (third + 4 * k)
            L.texts[#L.texts + 1] = { tr(r[2]), bx, y + 6 * k, 6 * k, true }
            L.fields[#L.fields + 1] = { which = "rule:" .. r[1], placeholder = r[3], x = bx, y = y + floor(9 * k), w = third, h = floor(16 * k) }
        end
        y = y + floor(28 * k)
        button("done", tr("Done"), function() rules_page = false end)
    else
        local n = api.mod_changes()
        if product_has("mods") then button("mods", tr("Mods") .. "..." .. (n > 0 and ("  (" .. n .. " " .. tr("changed") .. ")") or ""), api.open_mods,
               { off = not api.has_mods })
        y = y + floor(28 * k)
        text(tr("Choose which mods this world runs."), 6.5, true)
        y = y + floor(14 * k)
        end
        text(tr("WorldEdit lets you build and //save your own village houses."), 6.5, true)
        y = y + floor(16 * k)
        button("rules", tr("Game Rules") .. "...", function() rules_page = true end)
        y = y + floor(28 * k)
    end

    local bw, gap = floor(150 * k), floor(8 * k)
    y = H - floor(28 * k)
    button("create", tr("Create New World"), api.create, { x = cx - bw - gap // 2, w = bw })
    button("cancel", tr("Cancel"), api.cancel, { x = cx + gap // 2, w = bw })

    local tw = floor(min(100 * k, (W - 8 * k) / 3))
    L.tabs = {}
    for i, name in ipairs(TABS) do
        L.tabs[i] = { x = cx - floor(tw * 1.5) + (i - 1) * tw, y = floor(6 * k), w = tw, h = L.head - floor(6 * k), name = tr(name) }
    end
    return L
end

local function draw(api, W, H, mx, my)
    clock()
    local L = layout(api, W, H)
    local k, head, foot = L.k, L.head, L.foot
    ui.draw_rect(0, 0, W, H, 0.09, 0.085, 0.08, 0.985)
    ui.draw_rect(0, 0, W, head, 0.02, 0.02, 0.02, 0.75)
    ui.draw_rect(0, head, W, max(1, floor(k / 2)), 1, 1, 1, 0.18)
    ui.draw_rect(0, H - foot, W, max(1, floor(k / 2)), 1, 1, 1, 0.18)
    ui.draw_rect(0, H - foot + max(1, floor(k / 2)), W, foot, 0.02, 0.02, 0.02, 0.75)

    for i, t in ipairs(L.tabs) do
        local over = inside(mx, my, t)
        glow["tab" .. i] = ease(glow["tab" .. i] or 0, over and 1 or 0, 14)
        ui.draw_rect(t.x + k, t.y, t.w - 2 * k, t.h, 1, 1, 1, (i == tab and 0.10 or 0) + glow["tab" .. i] * 0.08)
        local v = i == tab and 1 or 0.65 + glow["tab" .. i] * 0.3
        centred(t.name, t.x + t.w / 2, t.y + t.h / 2 + 3.5 * k, 7 * k, v, v, v)
        if over then ui.set_cursor("hand") end
    end
    local first = L.tabs[1]
    ui.draw_rect(first.x + (marker - 1) * first.w + 8 * k, head - 2 * k, first.w - 16 * k, 2 * k, 1, 1, 1, 0.95)

    local away = (1 - slide) * 26 * k * (tab > tab_from and 1 or -1)       -- the new page slides in from its side
    local function moved(r) return { x = floor(r.x + away), y = r.y, w = r.w, h = r.h } end
    for _, t in ipairs(L.texts) do
        local v = t[5] and 0.68 or 1
        words(t[1], t[2] + away, t[3], t[4], v, v, v, slide)
    end
    for _, f in ipairs(L.fields) do api.field(moved(f), f.which, f.placeholder, k, sc(7 * k)) end
    for _, b in ipairs(L.buttons) do
        local footer = b.id == "create" or b.id == "cancel"
        local r = footer and b or moved(b)
        local over = not b.off and inside(mx, my, r)
        glow[b.id] = ease(glow[b.id] or 0, over and 1 or 0, 14)
        local g = glow[b.id]
        local lift = floor(g * k + 0.5)                                    -- a button rises a little under the mouse
        local y = r.y - lift
        if not ui.draw_button(r.x, y, r.w, r.h, b.off and "disabled" or g > 0.5 and "hover" or "normal") then
            local v = b.off and 0.18 or 0.34
            ui.draw_rect(r.x, y, r.w, r.h, v, v, v, 1)
        end
        if g > 0.01 then
            ui.draw_rect(r.x + k, y + k, r.w - 2 * k, r.h - 2 * k, 1, 1, 1, g * 0.07)
            ui.draw_rect(r.x, y + r.h, r.w, lift, 0, 0, 0, 0.45)
        end
        local v = b.off and 0.6 or 1
        centred(b.label, r.x + r.w / 2, y + (r.h + 7 * k) / 2, 7 * k, v, v, v - g * 0.37)
        if over then
            ui.set_cursor("hand")
            if narrator and narrator.hover then narrator.hover("create:" .. b.id, b.label .. ", " .. narrator.word("button")) end
        end
    end
    if slide < 0.99 then ui.draw_rect(0, head + 2, W, H - head - foot - 4, 0.09, 0.085, 0.08, (1 - slide) * 0.8) end
    if api.state.message then centred(api.state.message, W / 2, H - foot - 6 * k, 6.5 * k, 1, 0.45, 0.4) end
    if shown < 0.99 then ui.draw_rect(0, 0, W, H, 0, 0, 0, (1 - shown) * 0.8) end
end

local function click(api, mx, my, W, H)
    local L = layout(api, W, H)
    for i, t in ipairs(L.tabs) do
        if inside(mx, my, t) then switch(api, i) return end
    end
    for _, f in ipairs(L.fields) do
        if inside(mx, my, f) then api.focus(f.which, mx, f, L.k, sc(7 * L.k)) return end
    end
    for _, b in ipairs(L.buttons) do
        if not b.off and inside(mx, my, b) then b.action() return end
    end
end

local function key(api, code)
    if code == 258 then                      -- Tab: the next page
        switch(api, tab % #TABS + 1)
        return true
    end
    return false
end

world_select = world_select or {}
world_select.choices = {}
if difficulty then world_select.choices[1] = difficulty.choice("normal") end
world_select.choices[#world_select.choices + 1] = ch("c_type", "World", "default",
    { { "default", "Default" }, { "customized", "Customized" }, { "buffet", "Buffet" } })
world_select.choices[#world_select.choices + 1] = STYLE
world_select.choices[#world_select.choices + 1] = BIOME
for _, c in ipairs(CUSTOM) do world_select.choices[#world_select.choices + 1] = c end

-- what is picked now, and picking a particular one (the screen only knows how to go round)
picked = function(api, id)
    for _, c in ipairs(api.world_choices()) do if c.id == id then return c.value, c end end
end
pick = function(api, id, value)
    for _ = 1, 64 do
        if picked(api, id) == value then return end
        api.cycle_choice(id)
    end
end
world_select.create = { draw = draw, click = click, key = key }

-- =========================================================================================================
-- SELECT WORLD, laid out like Minecraft's: a title and search box, the worlds, two rows of buttons
-- =========================================================================================================
local lit, list_last, list_dt = {}, 0, 0
local clicked, clicked_at = nil, 0

local function list_layout(api, W, H)
    local k = max(1, min(4, floor(min(W / 320, H / 240) * 2) / 2))
    local L = { k = k, head = floor(44 * k), foot = floor(54 * k), buttons = {}, rows = {} }
    local cx = floor(W / 2)
    L.search = { x = cx - floor(100 * k), y = floor(19 * k), w = floor(200 * k), h = floor(18 * k) }

    local rw, rh, gap = floor(min(270 * k, W - 20 * k)), floor(36 * k), floor(3 * k)
    local top = L.head + floor(5 * k)
    local visible = max(1, floor((H - L.foot - top - 2 * k) / (rh + gap)))
    local worlds = api.worlds()
    api.state.visible = visible
    api.state.scroll = max(0, min(api.state.scroll, #worlds - visible))
    L.total, L.visible = #worlds, visible
    for i = 1, visible do
        local w = worlds[i + api.state.scroll]
        if w then L.rows[#L.rows + 1] = { x = cx - rw // 2, y = top + (i - 1) * (rh + gap), w = rw, h = rh, world = w } end
    end
    L.barX = cx + rw // 2 + floor(6 * k)
    L.top, L.bottom = L.head, H - L.foot

    local none = api.selected() == nil
    local function button(id, label, action, x, y, w, off)
        L.buttons[#L.buttons + 1] = { id = id, label = label, action = action, x = x, y = y, w = w, h = floor(20 * k), off = off }
    end
    local g = floor(4 * k)
    local wide, narrow = floor(150 * k), floor(72 * k)
    local x, y1, y2 = cx - (wide * 2 + g) // 2, H - floor(49 * k), H - floor(25 * k)
    button("play", tr("Play Selected World"), api.play, x, y1, wide, none)
    button("new", tr("Create New World"), api.new_world, x + wide + g, y1, wide)
    local small = { { "mods", tr("Mods"), api.world_mods, none }, { "delete", tr("Delete"), api.delete, none },
                    { "recreate", tr("Re-Create"), api.recreate, none }, { "back", tr("Back"), api.back } }
    local step = (wide * 2 + g - narrow) / 3
    for i, b in ipairs(small) do
        if b[1] ~= "mods" or product_has("mods") then button(b[1], b[2], b[3], x + floor((i - 1) * step + 0.5), y2, narrow, b[4]) end
    end
    return L
end

local function list_draw(api, W, H, mx, my)
    local now = ui.get_time()
    if now - list_last > 0.25 then lit = {} end
    list_dt, list_last = max(0, min(0.05, now - list_last)), now
    local function glowing(id, on)
        local v = lit[id] or 0
        v = v + ((on and 1 or 0) - v) * min(1, list_dt * 14)
        lit[id] = v
        return v
    end
    local L = list_layout(api, W, H)
    local k = L.k
    ui.draw_rect(0, 0, W, H, 0, 0, 0, 0.45)
    ui.draw_rect(0, L.top, W, L.bottom - L.top, 0, 0, 0, 0.45)                  -- the list sits in a darker band
    local line = max(1, floor(k / 2))
    ui.draw_rect(0, L.top - line, W, line, 1, 1, 1, 0.2)
    ui.draw_rect(0, L.bottom, W, line, 1, 1, 1, 0.2)
    centred(tr("Select World"), W / 2, floor(13 * k), 7 * k, 1, 1, 1)
    api.field(L.search, "search", tr("Search"), k, sc(7 * k))

    local chosen = api.selected()
    for _, r in ipairs(L.rows) do
        local w = r.world
        local over = inside(mx, my, r)
        local g = glowing("row:" .. w.name, over)
        if chosen and chosen.name == w.name then
            ui.draw_rect(r.x - line, r.y - line, r.w + 2 * line, r.h + 2 * line, 0.75, 0.75, 0.75, 1)
            ui.draw_rect(r.x, r.y, r.w, r.h, 0, 0, 0, 1)
        elseif g > 0.01 then
            ui.draw_rect(r.x, r.y, r.w, r.h, 1, 1, 1, g * 0.09)
        end
        local ih, iw = r.h - floor(4 * k), floor((r.h - 4 * k) * 16 / 9)
        local ix, iy = r.x + floor(2 * k), r.y + floor(2 * k)
        api.thumbnail(w, ix, iy, iw, ih)
        if over then                                                            -- a play arrow over the picture
            ui.draw_rect(ix, iy, iw, ih, 1, 1, 1, 0.25 * g)
            local on = inside(mx, my, { x = ix, y = iy, w = iw, h = ih })
            local tall, ax = floor(14 * k), ix + floor(iw / 2 - 5 * k)
            for i = 0, floor(10 * k) - 1 do
                local h = floor(tall * (1 - i / (10 * k)))
                ui.draw_rect(ax + i, iy + floor((ih - h) / 2), 1, h, 1, 1, on and 0.45 or 1, g)
            end
            ui.set_cursor("hand")
            if narrator and narrator.hover then narrator.hover("world:" .. w.name, w.name) end
        end
        local tx = ix + iw + floor(5 * k)
        local name = w.name
        while #name > 1 and ui.text_width(name, sc(7 * k)) > r.x + r.w - tx - 4 * k do name = name:sub(1, -2) end
        words(name, tx, r.y + floor(11 * k), 7 * k, 1, 1, 1)
        words(tr("Last played") .. ": " .. tostring(w.played or "-"), tx, r.y + floor(22 * k), 6 * k, 0.55, 0.55, 0.55)
        local mode = w.game_mode and api.mode_name(w.game_mode)
        words((mode and (mode .. " " .. tr("Mode") .. ", ") or "") .. tr("Seed") .. ": " .. tostring(w.seed or "-"),
              tx, r.y + floor(32 * k), 6 * k, 0.55, 0.55, 0.55)
    end
    if L.total == 0 then
        centred(api.world_count() == 0 and tr("No worlds yet") or tr("No worlds match your search"), W / 2,
                (L.top + L.bottom) / 2, 7 * k, 0.7, 0.7, 0.7)
    end
    if L.total > L.visible then
        local h = L.bottom - L.top
        local th = max(floor(16 * k), floor(h * L.visible / L.total))
        ui.draw_rect(L.barX, L.top, 4 * k, h, 0, 0, 0, 0.8)
        ui.draw_rect(L.barX, L.top + floor((h - th) * api.state.scroll / (L.total - L.visible)), 4 * k, th, 0.65, 0.65, 0.65, 1)
    end

    for _, b in ipairs(L.buttons) do
        local over = not b.off and inside(mx, my, b)
        local g = glowing(b.id, over)
        local y = b.y - floor(g * k + 0.5)
        if not ui.draw_button(b.x, y, b.w, b.h, b.off and "disabled" or g > 0.5 and "hover" or "normal") then
            local v = b.off and 0.18 or 0.34
            ui.draw_rect(b.x, y, b.w, b.h, v, v, v, 1)
        end
        if g > 0.01 then ui.draw_rect(b.x + k, y + k, b.w - 2 * k, b.h - 2 * k, 1, 1, 1, g * 0.07) end
        local v = b.off and 0.6 or 1
        centred(b.label, b.x + b.w / 2, y + (b.h + 7 * k) / 2, 7 * k, v, v, v - g * 0.37)
        if over then
            ui.set_cursor("hand")
            if narrator and narrator.hover then narrator.hover("list:" .. b.id, b.label .. ", " .. narrator.word("button")) end
        end
    end
    if api.state.message then centred(api.state.message, W / 2, L.bottom - 4 * k, 6.5 * k, 1, 0.45, 0.4) end
end

local function list_click(api, mx, my, W, H)
    local L = list_layout(api, W, H)
    if inside(mx, my, L.search) then api.focus("search", mx, L.search, L.k, sc(7 * L.k)) return end
    api.state.focus = nil
    for _, b in ipairs(L.buttons) do
        if not b.off and inside(mx, my, b) then b.action() return end
    end
    for _, r in ipairs(L.rows) do
        if inside(mx, my, r) then
            local now = ui.get_time()
            local again = clicked == r.world.name and now - clicked_at < 0.35
            clicked, clicked_at = r.world.name, now
            api.select(r.world.name)
            local iw = floor((r.h - 4 * L.k) * 16 / 9)
            if again or mx < r.x + 2 * L.k + iw then api.play() end
            return
        end
    end
end

world_select.list = { draw = list_draw, click = list_click }

-- The beacon (1.4). Stand it on a pyramid of iron, gold, emerald or diamond blocks under the open sky: it
-- sends up a beam and gives everyone near the power chosen in its screen, paid for with one ingot or gem.
-- A taller pyramid (up to four layers) reaches further and offers more.
local containers = require("containers")
local floor, min, max = math.floor, math.min, math.max

mcl.item("nether_star", "Nether Star")
mcl.stack_size.nether_star = 64

local METAL = { iron_block = true, gold_block = true, emerald_block = true, diamond_block = true, netherite_block = true }
local PAYMENT = { iron_ingot = true, gold_ingot = true, emerald = true, diamond = true, netherite_ingot = true }
-- the powers, and the pyramid each needs
local POWERS = {
    { id = "base:speed", title = "Speed", tier = 1 }, { id = "base:haste", title = "Haste", tier = 1 },
    { id = "mcl:resistance", title = "Resistance", tier = 2 }, { id = "base:jump_boost", title = "Jump Boost", tier = 2 },
    { id = "mcl:strength", title = "Strength", tier = 3 },
}

local function tiers(x, y, z)
    local n = 0
    for t = 1, 4 do
        for dx = -t, t do
            for dz = -t, t do
                if not METAL[engine.get_block_name(x + dx, y - t, z + dz)] then return n end
            end
        end
        n = t
    end
    return n
end

local function open_sky(x, y, z)
    for yy = y + 1, 255 do
        if engine.is_opaque(x, yy, z) and engine.get_block_name(x, yy, z) ~= "bedrock" then return false end
    end
    return true
end

mcl.on_full_beacon = mcl.on_full_beacon or {}            -- (who stands by a beacon on four layers)
containers.register("beacon", {
    description = "Beacon", lists = { pay = 1 }, tool = "pickaxe", texture = "mcl_beacon_glass.png",
    props = { model = "models/mcl_beacon.json", hardness = 3, transparent = true, cutout = true, light = 15,
              waterloggable = false, selection_box = { 0, 0, 0, 1, 1, 1 }, collision_box = true },
})
mcl.shaped("beacon", 1, { "ggg", "gsg", "ooo" }, { g = "glass", s = "nether_star", o = "obsidian" })
mcl.creative_add("Functional Blocks", { "beacon" })
mcl.creative_add("Ingredients", { "nether_star" })

local function state(x, y, z)
    local box = containers.at(x, y, z)
    local t = tiers(x, y, z)
    return { tiers = t, sky = open_sky(x, y, z), primary = box:get("primary", ""), secondary = box:get("secondary", "") }
end

mcl.beacon_tiers = tiers
function mcl.world_cmd.beacon(who, x, y, z, primary, secondary)
    if engine.get_block_name(x, y, z) ~= "beacon" or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    local t = tiers(x, y, z)
    local first
    for _, p in ipairs(POWERS) do if p.id == primary and p.tier <= t then first = p end end
    if not first then return end
    if secondary ~= "" and not (t >= 4 and (secondary == "base:regeneration" or secondary == primary)) then return end
    local box = containers.at(x, y, z)
    local item, count, meta = box:stack("pay", 1)
    if not item or not PAYMENT[item] then return end
    if count > 1 then box:set_stack("pay", 1, item, count - 1, meta) else box:set_stack("pay", 1, nil) end
    box:set("primary", primary)
    box:set("secondary", secondary)
    mcl.sound("default_place_node_metal", { x + 0.5, y + 0.5, z + 0.5 }, 1, 1.6)
end

-- ---- what it gives ----
local function near_players(x, z, reach)
    local out = {}
    for _, p in ipairs(entities.get_players()) do
        if math.abs(p.x - x) <= reach and math.abs(p.z - z) <= reach then out[#out + 1] = p end
    end
    return out
end

engine.register_abm({ label = "beacons", nodenames = { "beacon" }, interval = 4, chance = 1, run_at_every_load = true,
    action = function(x, y, z)
        local s = state(x, y, z)
        if s.tiers < 1 or not s.sky then return end
        if s.tiers >= 4 then
            for _, p in ipairs(near_players(x, z, 10)) do mcl.fire(mcl.on_full_beacon, p.name) end
        end
        for _, p in ipairs(near_players(x, z, 128)) do mcl.tell(p.name, "beacon_beam", x, y, z) end
        if s.primary == "" then return end
        local reach = 10 + 10 * s.tiers          -- 20, 30, 40, 50 (1.5)
        local time = 9 + 2 * s.tiers
        for _, p in ipairs(near_players(x, z, reach)) do
            local twice = s.secondary == s.primary
            effects.apply(p.name, s.primary, { duration = time, level = twice and 2 or 1 })
            if s.secondary == "base:regeneration" then effects.apply(p.name, s.secondary, { duration = time, level = 1 }) end
        end
    end })

-- ---- the beam: each player's game draws its own ----
local beams, clock = {}, 0                     -- "x,y,z" -> { x, y, z, till, pieces }
local PIECE, TOP = 8, 160
function mcl.game_cmd.beacon_beam(x, y, z)
    local k = x .. "," .. y .. "," .. z
    beams[k] = beams[k] or { x = x, y = y, z = z, pieces = {} }
    beams[k].till = clock + 6
end

-- two layers: a bright core and a see-through glow round it
local LAYERS = { { file = "beacon_beam.geo.json" }, { file = "beacon_glow.geo.json", tint = { 0.85, 0.9, 1, 0.3 } } }
local function drop_beam(k)
    for _, p in ipairs(beams[k].pieces) do engine.remove_model(p) end
    beams[k] = nil
end

-- (1.8) stained glass in the beam colours it from there up; more glass mixes the colours
local GLASS = { white = { 1, 1, 1 }, orange = { 0.85, 0.5, 0.2 }, magenta = { 0.7, 0.3, 0.85 }, light_blue = { 0.4, 0.6, 0.85 },
    yellow = { 0.9, 0.9, 0.2 }, lime = { 0.5, 0.8, 0.1 }, pink = { 0.95, 0.5, 0.65 }, gray = { 0.3, 0.3, 0.3 },
    light_gray = { 0.6, 0.6, 0.6 }, cyan = { 0.3, 0.5, 0.6 }, purple = { 0.5, 0.25, 0.7 }, blue = { 0.2, 0.3, 0.7 },
    brown = { 0.4, 0.3, 0.2 }, green = { 0.4, 0.5, 0.2 }, red = { 0.75, 0.2, 0.2 }, black = { 0.1, 0.1, 0.1 } }
local function spans_of(b)               -- { from, to, colour or nil } up the beam
    local now = ui and ui.get_time and ui.get_time() or clock
    if b.spans and now - b.looked < 1 then return b.spans end
    local out, from, colour = {}, b.y + 1, nil
    for y = b.y + 1, TOP - 1 do
        local c = engine.get_block_name(b.x, y, b.z):match("^glass_pane_(.+)$") or engine.get_block_name(b.x, y, b.z):match("^glass_(.+)$")
        local rgb = c and GLASS[c]
        if rgb and #out < 8 then
            if y > from then out[#out + 1] = { from, y, colour } end
            from = y
            colour = colour and { (colour[1] + rgb[1]) / 2, (colour[2] + rgb[2]) / 2, (colour[3] + rgb[3]) / 2 } or rgb
        end
    end
    out[#out + 1] = { from, TOP, colour }
    b.spans, b.looked = out, now
    return out
end

local haste = 1
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not engine.is_in_game or not engine.is_in_game() or (engine.is_server and engine.is_server()) then
        for _, b in pairs(beams) do b.pieces = {} end
        beams = {}
        return
    end
    clock = clock + (dt or 0)
    -- Haste from a beacon: digging goes a fifth faster for each level
    local level = effects.has(nil, "base:haste") or (effects.has(nil, "mcl:conduit_power") and 1) or 0     -- (1.13)
    local want = 1 + 0.2 * level
    if want ~= haste and engine.set_dig_speed then haste = want; engine.set_dig_speed(want) end
    if not engine.add_model then return end
    for k, b in pairs(beams) do
        if b.till < clock or engine.get_block_name(b.x, b.y, b.z) ~= "beacon" then
            drop_beam(k)
        else
            local n, spin = 0, (clock * 60) % 360
            local spans = spans_of(b)
            for li, layer in ipairs(LAYERS) do
                if layer.model == nil then layer.model = engine.load_model(layer.file, "mcl_beacon_beam.png") or false end
                if layer.model then
                    for _, span in ipairs(spans) do
                        local from = span[1]
                        while from < span[2] do
                            local long = math.min(PIECE, span[2] - from)
                            local y = from + long / 2
                            from = from + long
                            n = n + 1
                            if not b.pieces[n] then b.pieces[n] = engine.add_model(layer.model, b.x + 0.5, y, b.z + 0.5, spin) end
                            engine.move_model(b.pieces[n], b.x + 0.5, y, b.z + 0.5, spin)
                            if engine.set_model_transform then
                                local c = span[3]
                                local tint = c and { c[1], c[2], c[3], li == 1 and 0.85 or 0.3 } or layer.tint
                                engine.set_model_transform(b.pieces[n], { pitch = -90, stretch = { 1, 1, long }, glow = true,
                                    translucent = tint ~= nil, tint = tint })
                            end
                        end
                    end
                end
            end
            for k2 = #b.pieces, n + 1, -1 do engine.remove_model(b.pieces[k2]); b.pieces[k2] = nil end
        end
    end
end

-- ---- the screen ----
local choice = { primary = "", secondary = "" }
local BUTTONS = 26                              -- height of each row of buttons
local function buttons(x0, y0, k, t)
    local out = {}
    for i, p in ipairs(POWERS) do
        local col, row = (i - 1) % 3, floor((i - 1) / 3)
        out[#out + 1] = { x = x0 + (14 + col * 52) * k, y = y0 + (18 + row * 15) * k, w = 50 * k, h = 13 * k,
                          label = p.title, set = "primary", value = p.id, on = t >= p.tier }
    end
    out[#out + 1] = { x = x0 + 14 * k, y = y0 + 52 * k, w = 60 * k, h = 13 * k, label = "Regenerate",
                      set = "secondary", value = "base:regeneration", on = t >= 4 }
    out[#out + 1] = { x = x0 + 76 * k, y = y0 + 52 * k, w = 40 * k, h = 13 * k, label = "Twice",
                      set = "secondary", value = "twice", on = t >= 4 }
    out[#out + 1] = { x = x0 + 118 * k, y = y0 + 68 * k, w = 44 * k, h = 13 * k, label = "Done", done = true, on = t >= 1 }
    return out
end

mcl.register_screen("beacon", {
    title = "Beacon", image = "mcl_gui_beacon.png", tx = 8, ty = 4, h = 166, inv_y = 84,
    closed = function(x, y, z) mcl.ask_world("beacon_eject", x, y, z) end,           -- (1.9)
    lists = { pay = 1 },
    slots = { { "pay", 1, 92, 66, accept = function(n) return PAYMENT[n] == true end } },
    state = state,
    draw = function(x0, y0, k, s, blit)
        local t = s.tiers or 0
        ui.draw_text("Pyramid " .. t .. "/4" .. (s.sky == false and " - needs open sky" or ""), x0 + 14 * k, y0 + 79 * k,
                     k * 0.36, 0.2, 0.2, 0.2)
        local primary = choice.primary ~= "" and choice.primary or s.primary
        local secondary = choice.secondary ~= "" and (choice.secondary == "twice" and primary or choice.secondary) or s.secondary
        for _, b in ipairs(buttons(x0, y0, k, t)) do
            local picked = (b.set == "primary" and b.value == primary)
                or (b.set == "secondary" and (b.value == "twice" and secondary == primary and primary ~= "" or b.value == secondary))
            ui.draw_rect(b.x, b.y, b.w, b.h, picked and 0.25 or 0.35, picked and 0.6 or 0.35, picked and 0.75 or 0.38,
                         b.on and 1 or 0.4)
            ui.draw_text(b.label, b.x + 3 * k, b.y + 9.5 * k, k * 0.34, b.on and 1 or 0.65, b.on and 1 or 0.65, b.on and 1 or 0.65)
        end
    end,
    click = function(mx, my, x0, y0, k, x, y, z)
        local s = (engine.get_block_data and engine.get_block_data(x, y, z)) or { values = {} }
        for _, b in ipairs(buttons(x0, y0, k, 4)) do
            if mx >= b.x and mx < b.x + b.w and my >= b.y and my < b.y + b.h then
                if b.done then
                    local primary = choice.primary ~= "" and choice.primary or (s.values.primary or "")
                    local secondary = choice.secondary == "twice" and primary or choice.secondary
                    mcl.ask_world("beacon", x, y, z, primary, secondary)
                else
                    choice[b.set] = b.value
                end
                return true
            end
        end
        return false
    end,
})

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if block == "beacon" and not sneaking then
        if not repeat_click then choice = { primary = "", secondary = "" }; containers.open(x, y, z, block) end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

function mcl.world_cmd.beacon_eject(who, x, y, z)
    if engine.get_block_name(x, y, z) ~= "beacon" or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    local box = containers.at(x, y, z)
    local item, count = box:stack("pay", 1)
    if not item then return end
    box:set_stack("pay", 1, nil)
    engine.drop_item(item, count, x + 0.5, y + 1.2, z + 0.5)
end

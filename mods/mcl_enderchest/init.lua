-- The ender chest (1.3): 27 slots that are yours alone, the same in every ender chest, in every dimension.
-- What is in it is kept with your own things (not with the block), so breaking the chest loses nothing.
local SIZE = 27
for _, b in ipairs({ { "ender_chest", "mcl_ender_chest" }, { "ender_chest_open", "mcl_ender_chest_base", true } }) do
    engine.register_block(b[1], 1, 1, 1, "mcl_ender_chest_model.png", nil, {
        description = "Ender Chest", model = "models/" .. b[2] .. ".geo.json", rotation = "facing", transparent = true,
        hardness = 22.5, tool = "pickaxe", needs_tool = true, drops = "", pick = "ender_chest", light = 7,
        light_color = "#70e0c0", in_creative = not b[3],
    })
    -- it breaks into its obsidian (with Silk Touch you get the chest itself: mcl_enchanting)
    loot.set("block:" .. b[1], { { "obsidian", 8, 8 } })
end
mcl.register_lid_chest("ender_chest", "ender_chest_open", "mcl_ender_chest_model.png")
mcl.shaped("ender_chest", 1, { "ooo", "oeo", "ooo" }, { o = "obsidian", e = "ender_eye" })
registry.on_mods_loaded(function() mcl.creative_add("Functional Blocks", { "ender_chest" }) end)

-- ---- what is yours ----
local items, at = {}, nil
local function read()
    items = {}
    for i, name, count, meta in (mcl.load("mcl:ender") or ""):gmatch("(%d+) (%S+) (%d+) ?([^\n]*)") do
        items[tonumber(i)] = { name = name, count = tonumber(count), meta = meta }
    end
end
local function write()
    local t = {}
    for i = 1, SIZE do
        local s = items[i]
        if s then t[#t + 1] = i .. " " .. s.name .. " " .. s.count .. " " .. (s.meta or "") end
    end
    mcl.save("mcl:ender", table.concat(t, "\n"))
end
function mcl.ender_items() read() return items end

mcl.register_window("ender", {
    title = "Ender Chest", tx = 8, ty = 6, image = "mcl_gui_chest.png", h = 167, inv_y = 85,
    layout = function(add)
        for i = 1, SIZE do
            add(8 + ((i - 1) % 9) * 18, 18 + (i - 1) // 9 * 18,
                { get = function() return items[i] end, set = function(s) items[i] = s; write() end })
        end
    end,
    closed = function()
        mcl.sound("default_chest_close", { at[1] + 0.5, at[2] + 0.5, at[3] + 0.5 }, 0.7)
        mcl.chest_closed(at[1], at[2], at[3])
    end,
})

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if not sneaking and (block == "ender_chest" or block == "ender_chest_open") then
        if not repeat_click then
            read()
            mcl.open_window("ender")
            if mcl.window_open("ender") then
                at = { x, y, z }
                mcl.sound("default_chest_open", { x + 0.5, y + 0.5, z + 0.5 }, 0.7)
                mcl.chest_opened(x, y, z)
            end
        end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end
engine.register_lbm({ name = "mcl:close_ender_chests", nodenames = { "ender_chest_open" }, run_at_every_load = true,
    action = function(x, y, z) engine.set_block_meta(x, y, z, "ender_chest", (tonumber(engine.get_metadata(x, y, z)) or 0) % 4) end })

-- purple sparks drifting round it
if particles and particles.register_ambient then
    particles.register_ambient({ nodenames = { "ender_chest", "ender_chest_open" }, action = function(x, y, z)
        for _ = 1, 2 do
            local a, r = math.random() * 6.28, 0.6 + math.random() * 0.5
            local ox, oz = math.cos(a) * r, math.sin(a) * r
            particles.spawn({ pos = { x + 0.5 + ox, y + 0.2 + math.random() * 0.9, z + 0.5 + oz },
                velocity = { -ox * 0.6, math.random() * 0.2, -oz * 0.6 }, gravity = 0, life = 1.1, size = 0.08,
                texture = "mcl_portal_particle_" .. math.random(4) .. ".png", glow = true, color = { 0.6, 0.2, 0.75 } })
        end
    end })
end

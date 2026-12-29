-- 1.16 Nether Update: netherite and the other new items.
local furnaces = require("furnaces")
local attributes = require("attributes")
local floor = math.floor

mcl.fireproof = mcl.fireproof or {}        -- dropped items that fire and lava can't take
for _, n in ipairs({ "netherite_scrap", "netherite_ingot", "netherite_block", "ancient_debris" }) do mcl.fireproof[n] = true end

mcl.item("netherite_scrap", "Netherite Scrap", "mcl_netherite_scrap.png")
mcl.item("netherite_ingot", "Netherite Ingot", "mcl_netherite_ingot.png")
furnaces.register_recipe({ input = "ancient_debris", output = "netherite_scrap", time = 10 })
mcl.shapeless("netherite_ingot", 1, { "netherite_scrap", "netherite_scrap", "netherite_scrap", "netherite_scrap",
    "gold_ingot", "gold_ingot", "gold_ingot", "gold_ingot" })
mcl.shaped("netherite_block", 1, { "iii", "iii", "iii" }, { i = "netherite_ingot" })
mcl.shapeless("netherite_ingot", 9, { "netherite_block" })

-- ---- tools: made at the smithing table from diamond ones ----
tools.register_tier("netherite", { level = 4, speed = 9, durability = 2031, damage = 4 })
mcl.smithing = mcl.smithing or {}          -- what a netherite ingot turns into what
local tool_names = {}
for _, kind in ipairs({ "pickaxe", "axe", "shovel", "sword", "hoe" }) do
    local name = "netherite_" .. kind
    tools.register{ name = name, type = kind, tier = "netherite", image = "mcl_" .. name .. ".png" }
    engine.override_block(name, { description = "Netherite " .. kind:sub(1, 1):upper() .. kind:sub(2) })
    mcl.stack_size[name] = 1
    mcl.smithing["diamond_" .. kind] = name
    mcl.fireproof[name] = true
    tool_names[#tool_names + 1] = name
end
local armour_names = {}
for _, part in ipairs({ "helmet", "chestplate", "leggings", "boots" }) do
    mcl.smithing["diamond_" .. part] = "netherite_" .. part
    mcl.fireproof["netherite_" .. part] = true
    armour_names[#armour_names + 1] = "netherite_" .. part
end

-- ---- the warped fungus on a stick (the strider's carrot: mcl_piglins) ----
tools.register_type("fungus_stick", { damage = 0 })
tools.register{ name = "warped_fungus_on_a_stick", type = "fungus_stick", durability = 100, speed = 1,
    image = "mcl_warped_fungus_on_a_stick.png" }
engine.override_block("warped_fungus_on_a_stick", { description = "Warped Fungus on a Stick" })
mcl.stack_size.warped_fungus_on_a_stick = 1
mcl.shaped("warped_fungus_on_a_stick", 1, { "r ", " w" }, { r = "fishing_rod", w = "warped_fungus" })

-- ---- the lodestone compass ----
mcl.item("lodestone_compass", "Lodestone Compass", "mcl_compass_16.png", { in_creative = false })
mcl.stack_size.lodestone_compass = 64
local function target_of(meta)
    local x, y, z, dim = tostring(meta or ""):match("d%.lode=(%-?%d+)_(%-?%d+)_(%-?%d+)_([%w:]+)")
    if x then return tonumber(x), tonumber(y), tonumber(z), dim end
end
mcl.tooltip_lines[#mcl.tooltip_lines + 1] = function(stack, lines)
    if stack.name ~= "lodestone_compass" then return end
    local x, y, z = target_of(stack.meta)
    if x then lines[#lines + 1] = "Lodestone: " .. x .. ", " .. y .. ", " .. z end
end
-- which way the needle goes: to its lodestone, or round and round (another dimension, or the stone gone)
function mcl.lodestone_frame(meta)
    local x, y, z, dim = target_of(meta)
    local here = dimensions.current()
    if not x or here ~= dim or (engine.get_block_name(x, y, z) ~= "lodestone" and engine.get_block_name(x, y, z) ~= "") then
        return floor(ui.get_time() * 23) % 32
    end
    local px, _, pz = engine.get_player_position()
    local bearing = math.deg(math.atan(z + 0.5 - pz, x + 0.5 - px))
    return (16 + floor((bearing - engine.get_player_look()) % 360 / 11.25 + 0.5)) % 32
end
mcl.live_icon.lodestone_compass = function(slot)
    return string.format("mcl_compass_%02d.png", mcl.lodestone_frame(slot and hotbar.get_slot_meta(slot) or ""))
end

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, name, held, sneaking, repeat_click, ...)
    if name == "lodestone" and (held == "compass" or held == "lodestone_compass") then
        if not repeat_click then
            local slot = hotbar.get_active_slot()
            local data = tools.with_data(hotbar.get_slot_meta(slot) or "", "lode", x .. "_" .. y .. "_" .. z .. "_" .. dimensions.current())
            local _, count = hotbar.get_slot(slot)
            count = count or 1
            if held == "compass" and count > 1 then
                if not engine.is_creative() then hotbar.set_slot(slot, "compass", count - 1) end
                mcl.give("lodestone_compass", 1, data)
            else
                hotbar.set_slot(slot, "lodestone_compass", count, data)
            end
            mcl.sound("mcl_made_lodestone", { x + 0.5, y + 0.5, z + 0.5 }, 0.9)
            if mcl.on_lodestone_use then mcl.on_lodestone_use() end
            engine.swing_hand()
        end
        return true
    end
    if previous_click then return previous_click(x, y, z, name, held, sneaking, repeat_click, ...) end
    return false
end

-- ---- Soul Speed: quicker than usual over soul sand and soul soil, at the boots' expense ----
local SOUL = { soul_sand = true, soul_soil = true }
local told, walked, lx, lz = 0, 0, nil, nil
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not mcl.playing() or (engine.is_server and engine.is_server()) then return end
    local me = engine.get_player_name()
    local x, y, z = engine.get_player_position()
    local under = engine.get_block_name(floor(x), floor(y - 0.2), floor(z))
    local boots = mcl.armor.slot(4).get()
    local level = boots and (enchantments.read(boots.meta or "").soul_speed or 0) or 0
    local factor = 0
    if level > 0 and SOUL[under] then
        factor = 0.3 + 0.105 * level           -- (Minecraft's 1.3 + 0.105 a level; mcl_nether lets the drag go)
    end
    if factor ~= told then
        told = factor
        if factor > 0 then attributes.add_modifier(me, "base:speed", "mcl:soul_speed", { op = "mul_base", value = factor })
        else attributes.remove_modifier(me, "base:speed", "mcl:soul_speed") end
    end
    if factor > 0 then
        if lx then walked = walked + math.min(1, math.sqrt((x - lx) ^ 2 + (z - lz) ^ 2)) end
        if walked >= 1 then
            walked = walked - 1
            if math.random() < 0.04 and not engine.is_creative() then mcl.armor.wear(4, 1) end
            if particles and particles.spawn then
                particles.spawn({ pos = { x, y + 0.1, z }, texture = "mcl_soul_fire_flame.png", amount = 2,
                    spread = { 0.25, 0.05, 0.25 }, velocity = { 0, 0.6, 0 }, gravity = 0, life = 0.8, size = 0.18, glow = true })
            end
        end
    end
    lx, lz = x, z

    -- netherite holds its ground: a tenth less knockback a piece
    local n = 0
    for i = 1, 4 do
        local s = mcl.armor.slot(i).get()
        if s and s.name:find("^netherite_") then n = n + 1 end
    end
    if n ~= (mcl.netherite_worn or 0) then
        mcl.netherite_worn = n
        if n > 0 then attributes.add_modifier(me, "knockback_resistance", "mcl:netherite", { op = "add", value = 0.1 * n })
        else attributes.remove_modifier(me, "knockback_resistance", "mcl:netherite") end
    end
end

-- ---- dropped items burn in fire and lava; netherite (and the like) doesn't ----
local function burns(n) return n == "fire" or n == "soul_fire" or n:find("^lava") ~= nil end
local clock = 0
local tick = on_update
function on_update(dt, ...)
    if tick then tick(dt, ...) end
    if not mcl.authority() then return end
    clock = clock + (dt or 0)
    if clock < 0.5 then return end
    clock = 0
    local seen = {}                          -- (dropped items are found by looking round each player)
    for _, p in ipairs(entities.get_players()) do
        for _, it in ipairs(entities.items_near(p.x, p.y, p.z, 48)) do
            if not seen[it.id] and not mcl.fireproof[(it.item:match("^[^|]+"))]
               and burns(engine.get_block_name(floor(it.x), floor(it.y + 0.1), floor(it.z))) then
                entities._remove(it.id)
                mcl.sound("fire_extinguish_flame", { it.x, it.y, it.z }, 0.3, 1.6)
            end
            seen[it.id] = true
        end
    end
end

registry.on_mods_loaded(function()
    mcl.creative_add("Tools", { "netherite_pickaxe", "netherite_axe", "netherite_shovel", "netherite_hoe", "warped_fungus_on_a_stick" })
    mcl.creative_add("Combat", { "netherite_sword", "netherite_helmet", "netherite_chestplate", "netherite_leggings", "netherite_boots" })
    mcl.creative_add("Ingredients", { "netherite_scrap", "netherite_ingot" })
end)

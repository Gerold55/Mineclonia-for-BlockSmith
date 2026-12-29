-- 1.16 Nether Update: the blocks. (Netherite and the other items are in mcl_netherite, the mobs in mcl_piglins,
-- the new biomes and structures in mcl_nethergen.)
local furnaces = require("furnaces")
local loot = loot or require("loot")

local function get(x, y, z) return engine.get_block_name(x, y, z) end
local function meta(x, y, z) return tonumber(engine.get_metadata(x, y, z)) or 0 end
local function tex(n) return "mcl_" .. n .. ".png" end
local function block(name, texture, def) engine.register_block(name, 1, 1, 1, texture, nil, def) end
local function stone(description, extra)
    local def = { description = description, hardness = 1.5, tool = "pickaxe", needs_tool = true, groups = { stone = 1 } }
    for k, v in pairs(extra or {}) do def[k] = v end
    return def
end
local function capped(name, top, side) return { top = tex(top), bottom = tex(top), sides = tex(side or name) } end
local function silky(player) return mcl.holds_shears and mcl.holds_shears(player) end

local listed = { wood = {}, stone = {}, nature = {}, work = {} }
local function show(tab, name) listed[tab][#listed[tab] + 1] = name return name end

-- ---------------------------------------------------------------------------
-- Crimson and warped wood. It doesn't burn: no fuel, no charcoal, fire leaves it alone
-- ---------------------------------------------------------------------------
local STRIP = {}
for _, w in ipairs({ { "crimson", "Crimson" }, { "warped", "Warped" } }) do
    local k, label = w[1], w[2]
    local stem, hyphae = k .. "_stem", k .. "_hyphae"
    local s_stem, s_hyphae = "stripped_" .. stem, "stripped_" .. hyphae
    local planks = k .. "_planks"
    local function log(name, textures, words)
        block(show("wood", name), textures, { description = words, hardness = 2, tool = "axe", rotation = "axis",
            groups = { tree = 1 } })
    end
    log(stem, capped(stem, stem .. "_top", stem), label .. " Stem")
    log(hyphae, tex(stem), label .. " Hyphae")
    log(s_stem, capped(s_stem, s_stem .. "_top", s_stem), "Stripped " .. label .. " Stem")
    log(s_hyphae, tex(s_stem), "Stripped " .. label .. " Hyphae")
    STRIP[stem], STRIP[hyphae] = s_stem, s_hyphae
    mcl.shaped(hyphae, 3, { "ll", "ll" }, { l = stem })
    mcl.shaped(s_hyphae, 3, { "ll", "ll" }, { l = s_stem })
    block(show("wood", planks), tex(planks), { description = label .. " Planks", hardness = 2, tool = "axe", groups = { wood = 1 } })
    mcl.alias[planks] = "planks"
    for _, from in ipairs({ stem, hyphae, s_stem, s_hyphae }) do mcl.shaped(planks, 4, { "l" }, { l = from }) end
    local slab, stairs = k .. "_slab", "stairs_" .. k
    block(show("wood", slab), tex(planks), { description = label .. " Slab", pattern = "slab", transparent = true,
        hardness = 2, tool = "axe", groups = { wood = 1 } })
    mcl.slabs[slab] = true
    mcl.shaped(slab, 6, { "xxx" }, { x = planks })
    block(show("wood", stairs), tex(planks), { description = label .. " Stairs", pattern = "stairs", hardness = 2,
        tool = "axe", groups = { wood = 1 } })
    mcl.shaped(stairs, 4, { "x  ", "xx ", "xxx" }, { x = planks })
    for _, n in ipairs({ "_fence", "_fence_gate", "_door", "_trapdoor", "_button", "_pressure_plate", "_sign" }) do show("wood", k .. n) end
end

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, name, held, sneaking, repeat_click, ...)
    local to = STRIP[name]
    if to and held:find("_axe$") and not sneaking then
        if not repeat_click then
            engine.set_block_meta(x, y, z, to, meta(x, y, z))
            mcl.sound("mcl_sounds_dug_wood", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
            if not engine.is_creative() then mcl.game_cmd.wear_held(1) end
        end
        return true
    end
    if previous_click then return previous_click(x, y, z, name, held, sneaking, repeat_click, ...) end
    return false
end

-- ---------------------------------------------------------------------------
-- Nylium, wart blocks, shroomlight
-- ---------------------------------------------------------------------------
for _, k in ipairs({ { "crimson", "Crimson" }, { "warped", "Warped" } }) do
    local name = k[1] .. "_nylium"
    block(show("nature", name), { top = tex(name), bottom = tex("netherrack"), sides = tex(name .. "_side") },
        stone(k[2] .. " Nylium", { hardness = 0.4, drops = "netherrack" }))
end
block(show("nature", "warped_wart_block"), tex("warped_wart_block"), { description = "Warped Wart Block", hardness = 1, tool = "hoe" })
block(show("nature", "shroomlight"), tex("shroomlight"), { description = "Shroomlight", hardness = 1, tool = "hoe",
    light = 15, light_color = "#ffb070" })

-- ---------------------------------------------------------------------------
-- Fungi, roots, sprouts
-- ---------------------------------------------------------------------------
local SOIL = { crimson_nylium = true, warped_nylium = true, soul_soil = true, dirt = true, grass = true,
               coarse_dirt = true, podzol = true, mycelium = true, farmland = true, farmland_wet = true }
local PLANTS = {}
local function plant(name, words, drops)
    PLANTS[name] = true
    block(show("nature", name), tex(name), { description = words, pattern = "plantlike", walkable = false, transparent = true,
        cutout = true, hardness = 0, drops = drops, waterloggable = false,
        selection_box = { 0.1, 0, 0.1, 0.9, 0.8, 0.9 } })
end
plant("crimson_fungus", "Crimson Fungus")
plant("warped_fungus", "Warped Fungus")
plant("crimson_roots", "Crimson Roots")
plant("warped_roots", "Warped Roots")
plant("nether_sprouts", "Nether Sprouts", "")          -- (only shears take them)
mcl.nether_plants, mcl.nether_soil = PLANTS, SOIL

-- ---------------------------------------------------------------------------
-- Weeping vines hang down, twisting vines stand up; both can be climbed
-- ---------------------------------------------------------------------------
local VINES = { weeping_vines = -1, twisting_vines = 1 }
for kind, way in pairs(VINES) do
    local words = kind == "weeping_vines" and "Weeping Vines" or "Twisting Vines"
    for _, part in ipairs({ kind, kind .. "_plant" }) do
        block(part, tex(part), { description = words, pattern = "plantlike", walkable = false, transparent = true,
            cutout = true, hardness = 0, drops = "", waterloggable = false, in_creative = false,
            selection_box = { 0.1, 0, 0.1, 0.9, 1, 0.9 } })
    end
    mcl.item(kind, words, tex(kind))
    show("nature", kind)
end
local function vine_kind(n) return n:match("^(weeping_vines)") or n:match("^(twisting_vines)") end
local function can_hold(x, y, z, kind)                -- the block a vine grows from
    local n = get(x, y - VINES[kind], z)
    return vine_kind(n) == kind or (n ~= "air" and engine.is_opaque(x, y - VINES[kind], z))
end
function mcl.grow_vine(x, y, z)                       -- one block longer from the tip (x, y, z)
    local kind = vine_kind(get(x, y, z))
    if not kind then return false end
    local way = VINES[kind]
    while vine_kind(get(x, y + way, z)) == kind do y = y + way end
    if get(x, y + way, z) ~= "air" then return false end
    engine.set_block(x, y, z, kind .. "_plant")
    engine.set_block(x, y + way, z, kind)
    return true
end
for kind, way in pairs(VINES) do
    engine.register_item_use(kind, function(pointed)
        local u, a = pointed.under, pointed.above
        if not u or not a or pointed.repeat_click or get(a.x, a.y, a.z) ~= "air" then return false end
        if not can_hold(a.x, a.y, a.z, kind) then return true end
        if vine_kind(get(a.x, a.y - way, a.z)) == kind then engine.set_block(a.x, a.y - way, a.z, kind .. "_plant") end
        engine.set_block(a.x, a.y, a.z, kind)
        engine.swing_hand()
        if not engine.is_creative() then mcl.game_cmd.use_held(kind) end
        return true
    end)
    engine.register_abm({ label = kind .. " hold on and grow", nodenames = { kind, kind .. "_plant" }, interval = 0.5, chance = 1,
        action = function(x, y, z, name)
            if not can_hold(x, y, z, kind) then
                engine.set_block(x, y, z, "air")
                if math.random() < 0.33 then engine.drop_item(kind, 1, x + 0.5, y + 0.3, z + 0.5) end
            elseif name == kind and math.random() < 0.007 and get(x, y + way, z) == "air" then
                mcl.grow_vine(x, y, z)
            elseif name == kind .. "_plant" and vine_kind(get(x, y + way, z)) ~= kind then
                engine.set_block(x, y, z, kind)                   -- (the end was taken off: this is the end now)
            end
        end })
end

-- what a plant or vine leaves when broken by hand or shears
local previous_broken = on_block_broken
function on_block_broken(x, y, z, name, m, player, ...)
    if mcl.authority() and not mcl.player_creative(player) then
        local vine = vine_kind(name)
        if vine and (silky(player) or math.random() < 0.33) then engine.drop_item(vine, 1, x + 0.5, y + 0.3, z + 0.5) end
        if name == "nether_sprouts" and silky(player) then engine.drop_item(name, 1, x + 0.5, y + 0.3, z + 0.5) end
    end
    if mcl.authority() and PLANTS[get(x, y + 1, z)] then
        local above = get(x, y + 1, z)
        engine.set_block(x, y + 1, z, "air")
        if above ~= "nether_sprouts" then engine.drop_item(above, 1, x + 0.5, y + 1.3, z + 0.5) end
    end
    if previous_broken then return previous_broken(x, y, z, name, m, player, ...) end
end
local previous_placed = on_block_placed
function on_block_placed(x, y, z, name, player, ...)
    if PLANTS[name] and not SOIL[get(x, y - 1, z)] then
        engine.set_block(x, y, z, "air")
        if not mcl.player_creative(player) then mcl.tell(player, "give", name, 1) end
        return
    end
    if previous_placed then return previous_placed(x, y, z, name, player, ...) end
end

-- ---------------------------------------------------------------------------
-- Huge fungi: a stem four to thirteen high under a wart cap with shroomlights in it
-- ---------------------------------------------------------------------------
local HUGE = { crimson_fungus = { "crimson_stem", "nether_wart_block", "crimson_nylium" },
               warped_fungus = { "warped_stem", "warped_wart_block", "warped_nylium" } }
-- set(x, y, z, name) places one block, free(x, y, z) says whether it may (world generation passes its own)
function mcl.huge_fungus(kind, x, y, z, set, free, random)
    local f = HUGE[kind]
    if not f then return false end
    random = random or math.random
    set = set or engine.set_block
    free = free or function(a, b, c) local n = get(a, b, c) return n == "air" or PLANTS[n] == true end
    local tall = random(4, 9)
    if random(1, 12) == 1 then tall = math.min(13, tall * 2) end
    for dy = 1, tall do if not free(x, y + dy, z) then return false end end
    local radius = tall > 6 and 3 or 2
    for dy = tall - radius - 1, tall do
        local top = dy == tall
        local r = top and radius - 1 or radius
        for dx = -r, r do
            for dz = -r, r do
                local edge = math.abs(dx) == r or math.abs(dz) == r
                local corner = math.abs(dx) == r and math.abs(dz) == r
                -- the cap: a shell with a closed top, ragged along its lower rim
                if (top or edge) and not (corner and random() < 0.6) and (dy >= tall - 1 or random() < 0.7)
                   and free(x + dx, y + dy, z + dz) then
                    local light = not corner and random() < 0.07
                    set(x + dx, y + dy, z + dz, light and "shroomlight" or f[2])
                    if kind == "crimson_fungus" and dy < tall - 1 and random() < 0.12 then       -- weeping vines under the rim
                        local len = random(1, 3)
                        for k = 1, len do
                            if not free(x + dx, y + dy - k, z + dz) then break end
                            set(x + dx, y + dy - k, z + dz, k == len and "weeping_vines" or "weeping_vines_plant")
                        end
                    end
                end
            end
        end
    end
    for dy = 0, tall - 1 do set(x, y + dy, z, f[1]) end
    return true
end

-- ---- bone meal ----
for kind, f in pairs(HUGE) do
    mcl.fertile[kind] = function(x, y, z)
        if get(x, y - 1, z) == f[3] and math.random() < 0.4 then mcl.huge_fungus(kind, x, y, z) end
    end
    mcl.fertile_if[kind] = function() return true end
end
local SPREAD = {
    crimson_nylium = { { "crimson_roots", 87 }, { "crimson_fungus", 11 }, { "warped_fungus", 2 } },
    warped_nylium = { { "warped_roots", 50 }, { "nether_sprouts", 35 }, { "warped_fungus", 12 }, { "crimson_fungus", 3 } },
}
for nylium, list in pairs(SPREAD) do
    mcl.fertile[nylium] = function(x, y, z)
        for _ = 1, 40 do
            local gx, gy, gz = x + math.random(-3, 3), y + math.random(-1, 1), z + math.random(-3, 3)
            if (get(gx, gy, gz) == "crimson_nylium" or get(gx, gy, gz) == "warped_nylium") and get(gx, gy + 1, gz) == "air" then
                local roll = math.random(100)
                for _, e in ipairs(list) do
                    roll = roll - e[2]
                    if roll <= 0 then engine.set_block(gx, gy + 1, gz, e[1]) break end
                end
            end
        end
        if nylium == "warped_nylium" and math.random() < 0.3 and get(x, y + 1, z) == "air" then
            engine.set_block(x, y + 1, z, "twisting_vines")
        end
    end
end
local function nylium_by(x, y, z)
    local found = {}
    for dx = -1, 1 do for dy = -1, 1 do for dz = -1, 1 do
        local n = get(x + dx, y + dy, z + dz)
        if n == "crimson_nylium" or n == "warped_nylium" then found[#found + 1] = n end
    end end end
    return found
end
mcl.fertile.netherrack = function(x, y, z)
    local found = nylium_by(x, y, z)
    if #found > 0 then engine.set_block(x, y, z, found[math.random(#found)]) end
end
mcl.fertile_if.netherrack = function(x, y, z) return #nylium_by(x, y, z) > 0 and not engine.is_opaque(x, y + 1, z) end
for _, v in ipairs({ "weeping_vines", "weeping_vines_plant", "twisting_vines", "twisting_vines_plant" }) do
    mcl.fertile[v] = function(x, y, z) for _ = 1, math.random(1, 5) do if not mcl.grow_vine(x, y, z) then break end end end
end
-- nylium with something solid on it goes back to netherrack
engine.register_abm({ label = "nylium needs air", nodenames = { "crimson_nylium", "warped_nylium" }, interval = 10, chance = 4,
    action = function(x, y, z) if engine.is_opaque(x, y + 1, z) then engine.set_block(x, y, z, "netherrack") end end })

-- ---------------------------------------------------------------------------
-- Basalt, blackstone and the new bricks
-- ---------------------------------------------------------------------------
block(show("stone", "basalt"), capped("basalt", "basalt_top", "basalt_side"),
    stone("Basalt", { hardness = 1.25, rotation = "axis" }))
block(show("stone", "polished_basalt"), capped("polished_basalt", "polished_basalt_top", "polished_basalt_side"),
    stone("Polished Basalt", { hardness = 1.25, rotation = "axis" }))
mcl.shaped("polished_basalt", 4, { "bb", "bb" }, { b = "basalt" })
block(show("stone", "blackstone"), capped("blackstone", "blackstone_top", "blackstone"), stone("Blackstone"))
block(show("stone", "polished_blackstone"), tex("polished_blackstone"), stone("Polished Blackstone", { hardness = 2 }))
block(show("stone", "chiseled_polished_blackstone"), tex("chiseled_polished_blackstone"), stone("Chiseled Polished Blackstone"))
block(show("stone", "polished_blackstone_bricks"), tex("polished_blackstone_bricks"), stone("Polished Blackstone Bricks"))
block(show("stone", "cracked_polished_blackstone_bricks"), tex("cracked_polished_blackstone_bricks"),
    stone("Cracked Polished Blackstone Bricks"))
block(show("stone", "chiseled_nether_bricks"), tex("chiseled_nether_bricks"), stone("Chiseled Nether Bricks", { hardness = 2 }))
block(show("stone", "cracked_nether_bricks"), tex("cracked_nether_bricks"), stone("Cracked Nether Bricks", { hardness = 2 }))
block(show("stone", "quartz_bricks"), tex("quartz_bricks"), stone("Quartz Bricks", { hardness = 0.8 }))
mcl.shaped("polished_blackstone", 4, { "bb", "bb" }, { b = "blackstone" })
mcl.shaped("polished_blackstone_bricks", 4, { "bb", "bb" }, { b = "polished_blackstone" })
mcl.shaped("chiseled_polished_blackstone", 1, { "s", "s" }, { s = "polished_blackstone_slab" })
mcl.shaped("chiseled_nether_bricks", 1, { "s", "s" }, { s = "nether_brick_slab" })
mcl.shaped("quartz_bricks", 4, { "qq", "qq" }, { q = "quartz_block" })
furnaces.register_recipe({ input = "polished_blackstone_bricks", output = "cracked_polished_blackstone_bricks", time = 10 })
furnaces.register_recipe({ input = "nether_bricks", output = "cracked_nether_bricks", time = 10 })
-- (their slabs, stairs and walls are made in mcl_village_blocks with the rest)
for _, n in ipairs({ "blackstone_slab", "stairs_blackstone", "blackstone_wall", "polished_blackstone_slab",
    "stairs_polished_blackstone", "polished_blackstone_wall", "polished_blackstone_brick_slab",
    "stairs_polished_blackstone_brick", "polished_blackstone_brick_wall", "polished_blackstone_button",
    "polished_blackstone_pressure_plate" }) do show("stone", n) end
mcl.shaped("polished_blackstone_button", 1, { "b" }, { b = "polished_blackstone" })
mcl.shaped("polished_blackstone_pressure_plate", 1, { "bb" }, { b = "polished_blackstone" })
-- blackstone stands in for cobblestone in the furnace and the stone tools
mcl.shaped("furnace", 1, { "bbb", "b b", "bbb" }, { b = "blackstone" })
for tool, rows in pairs({ sword = { "b", "b", "s" }, pickaxe = { "bbb", " s ", " s " }, axe = { "bb", "bs", " s" },
    shovel = { "b", "s", "s" }, hoe = { "bb", " s", " s" } }) do
    mcl.shaped("stone_" .. tool, 1, rows, { b = "blackstone", s = "stick" })
end

local CUT = mcl.stonecutter_recipes or {}
local function cut(from, to, n)
    CUT[from] = CUT[from] or {}
    CUT[from][#CUT[from] + 1] = { to, n or 1 }
end
cut("basalt", "polished_basalt")
cut("nether_bricks", "chiseled_nether_bricks")
cut("quartz_block", "quartz_bricks")
for _, f in ipairs({ "polished_blackstone", "chiseled_polished_blackstone", "polished_blackstone_bricks" }) do cut("blackstone", f) end
cut("polished_blackstone", "chiseled_polished_blackstone") cut("polished_blackstone", "polished_blackstone_bricks")
for _, f in ipairs({ { "blackstone", "blackstone_slab", "stairs_blackstone", "blackstone_wall" },
    { "polished_blackstone", "polished_blackstone_slab", "stairs_polished_blackstone", "polished_blackstone_wall" },
    { "polished_blackstone_bricks", "polished_blackstone_brick_slab", "stairs_polished_blackstone_brick", "polished_blackstone_brick_wall" } }) do
    for _, from in ipairs({ f[1], f[1] ~= "blackstone" and "blackstone" or nil }) do
        cut(from, f[2], 2) cut(from, f[3]) cut(from, f[4])
    end
end

block(show("stone", "gilded_blackstone"), tex("gilded_blackstone"), stone("Gilded Blackstone", { drops = "gilded_blackstone" }))
block(show("stone", "crying_obsidian"), tex("crying_obsidian"), stone("Crying Obsidian", { hardness = 50, harvest_level = 3,
    light = 10, light_color = "#8030ff", blast_resistance = 1200 }))
block(show("stone", "ancient_debris"), capped("ancient_debris", "ancient_debris_top", "ancient_debris_side"),
    stone("Ancient Debris", { hardness = 30, harvest_level = 3, blast_resistance = 1200 }))
block(show("stone", "netherite_block"), tex("netherite_block"), stone("Block of Netherite", { hardness = 50, harvest_level = 3,
    blast_resistance = 1200 }))
block(show("stone", "nether_gold_ore"), tex("nether_gold_ore"), stone("Nether Gold Ore", { hardness = 3, drops = "gold_nugget",
    groups = { stone = 1, ore = 1 } }))
loot.set("block:nether_gold_ore", { { "gold_nugget", 2, 6 } })
furnaces.register_recipe({ input = "nether_gold_ore", output = "gold_ingot", time = 10 })

-- gilded blackstone: one time in ten, 2 to 5 nuggets instead of itself (mcl_enchanting: Fortune makes it likelier)
loot.register("block:gilded_blackstone", { pools = { { entries = {
    { item = "gilded_blackstone", weight = 9 }, { item = "gold_nugget", count = { 2, 5 }, weight = 1 } } } } })

-- ---------------------------------------------------------------------------
-- Chain
-- ---------------------------------------------------------------------------
block(show("work", "chain"), tex("chain"), { description = "Chain", model = "models/mcl_chain.json", hardness = 5,
    tool = "pickaxe", needs_tool = true, transparent = true, cutout = true, rotation = "axis", waterloggable = false,
    selection_box = { 0.406, 0, 0.406, 0.594, 1, 0.594 }, collision_box = true, item_texture = tex("chain_item") })
mcl.shaped("chain", 1, { "n", "i", "n" }, { n = "iron_nugget", i = "iron_ingot" })

-- ---------------------------------------------------------------------------
-- Soul soil, soul fire and the blue lights
-- ---------------------------------------------------------------------------
local SOUL_BASE = { soul_sand = true, soul_soil = true }
block(show("nature", "soul_soil"), tex("soul_soil"), { description = "Soul Soil", hardness = 0.5, tool = "shovel" })
block("soul_fire", tex("soul_fire_0"), { description = "Soul Fire", pattern = "plantlike", walkable = false, selectable = true,
    transparent = true, cutout = true, hardness = 0, drops = "", light = 10, light_color = "#40d0ff", hazard = true,
    animation = { frame_time = 0.08 }, in_creative = false })
engine.register_abm({ label = "fire on soul ground burns blue", nodenames = { "fire" }, interval = 0.25, chance = 1,
    action = function(x, y, z)
        if SOUL_BASE[get(x, y - 1, z)] then engine.set_block(x, y, z, "soul_fire") end
    end })
engine.register_abm({ label = "soul fire needs soul ground", nodenames = { "soul_fire" }, interval = 0.5, chance = 1,
    action = function(x, y, z)
        if not SOUL_BASE[get(x, y - 1, z)] then engine.set_block(x, y, z, "air") end
    end })

local function torch(name, model, box, extra)
    local def = { description = "Soul Torch", model = model, walkable = false, transparent = true, cutout = true,
        light = 10, light_color = "#60d8ff", hardness = 0, waterloggable = false, selection_box = box }
    for k, v in pairs(extra or {}) do def[k] = v end
    block(name, tex("soul_torch"), def)
end
torch(show("work", "soul_torch"), "models/mcl_soul_torch.json", { 0.3, 0, 0.3, 0.7, 0.75, 0.7 })
torch("soul_torch_wall", "models/mcl_soul_torch_wall.json", { 0.3, 0.2, 0.45, 0.7, 0.95, 1 },
    { rotation = "facing", drops = "soul_torch", pick = "soul_torch", in_creative = false })
for _, soul in ipairs({ "soul_sand", "soul_soil" }) do
    for _, coal in ipairs({ "coal", "charcoal" }) do
        mcl.shaped("soul_torch", 4, { "c", "s", "u" }, { c = coal, s = "stick", u = soul })
    end
end
local BEHIND = { [0] = { 0, 1 }, [1] = { -1, 0 }, [2] = { 0, -1 }, [3] = { 1, 0 } }
local FACING = { ["0,-1"] = 0, ["1,0"] = 1, ["0,1"] = 2, ["-1,0"] = 3 }
engine.register_item_use("soul_torch", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
    local side = a.y == u.y and FACING[(a.x - u.x) .. "," .. (a.z - u.z)]
    if a.y < u.y then return true end
    if not side then return false end
    if not engine.is_opaque(u.x, u.y, u.z) then return true end
    engine.set_block_meta(a.x, a.y, a.z, "soul_torch_wall", side)
    engine.swing_hand()
    if not engine.is_creative() then mcl.game_cmd.use_held("soul_torch") end
    return true
end)
engine.register_abm({ label = "soul torches need holding", nodenames = { "soul_torch", "soul_torch_wall" }, interval = 1, chance = 1,
    action = function(x, y, z, name)
        local held
        if name == "soul_torch" then held = get(x, y - 1, z) ~= "air"
        else local b = BEHIND[meta(x, y, z) % 4]; held = engine.is_opaque(x + b[1], y, z + b[2]) end
        if not held then engine.set_block(x, y, z, "air") engine.drop_item("soul_torch", 1, x + 0.5, y + 0.3, z + 0.5) end
    end })

local hang, sit = { { 5, 1, 5, 11, 10, 11 } }, { { 5, 0, 5, 11, 9, 11 } }
for name, box in pairs({ soul_lantern = sit, soul_lantern_hanging = hang }) do
    block(name, tex("soul_lantern_side"), { description = "Soul Lantern", model = "models/mcl_" .. name .. ".json", light = 10,
        light_color = "#60d8ff", hardness = 3.5, tool = "pickaxe", selection_box = box, collision_box = box,
        drops = "soul_lantern", in_creative = name == "soul_lantern", item_texture = tex("soul_lantern_item") })
end
show("work", "soul_lantern")
mcl.shaped("soul_lantern", 1, { "nnn", "ntn", "nnn" }, { n = "iron_nugget", t = "soul_torch" })
local function roof(x, y, z)
    local n = get(x, y, z)
    return n == "" or n ~= "air" and (engine.is_opaque(x, y, z) or n:find("fence") or n:find("slab") or n:find("wall") or n == "chain")
end
engine.register_item_use("soul_lantern", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
    local below = get(a.x, a.y - 1, a.z)
    local floor_ok = below ~= "air" and below ~= "water"
    local name
    if a.y < u.y and roof(a.x, a.y + 1, a.z) then name = "soul_lantern_hanging"
    elseif floor_ok then name = "soul_lantern"
    elseif roof(a.x, a.y + 1, a.z) then name = "soul_lantern_hanging"
    else return true end
    engine.set_block(a.x, a.y, a.z, name)
    engine.swing_hand()
    if not engine.is_creative() then mcl.game_cmd.use_held("soul_lantern") end
    return true
end)
engine.register_abm({ label = "soul lantern support", nodenames = { "soul_lantern", "soul_lantern_hanging" }, interval = 0.5, chance = 1,
    action = function(x, y, z, name)
        local held
        if name == "soul_lantern" then local b = get(x, y - 1, z); held = b ~= "air" and b ~= "water" else held = roof(x, y + 1, z) end
        if not held then engine.set_block(x, y, z, "air") engine.drop_item("soul_lantern", 1, x + 0.5, y + 0.3, z + 0.5) end
    end })

-- the soul campfire (cooking and the rest are the campfire's own: mcl_village_things)
local low = { { 0, 0, 0, 16, 7, 16 } }
block("soul_campfire", tex("soul_campfire_log_lit"), { description = "Soul Campfire", model = "models/mcl_soul_campfire.json",
    light = 10, light_color = "#60d8ff", hardness = 2, tool = "axe", selection_box = low, collision_box = low, drops = "",
    item_texture = tex("soul_campfire_item") })
block("soul_campfire_out", tex("campfire_log"), { description = "Soul Campfire", model = "models/mcl_campfire_out.json",
    hardness = 2, tool = "axe", selection_box = low, collision_box = low, drops = "", in_creative = false })
show("work", "soul_campfire")
for _, soul in ipairs({ "soul_sand", "soul_soil" }) do
    for _, log in ipairs({ "oak_log", "crimson_stem", "warped_stem" }) do
        mcl.shaped("soul_campfire", 1, { " s ", "sxs", "lll" }, { s = "stick", x = soul, l = log })
    end
end
for _, log in ipairs({ "crimson_stem", "warped_stem" }) do
    for _, coal in ipairs({ "coal", "charcoal" }) do
        mcl.shaped("campfire", 1, { " s ", "scs", "lll" }, { s = "stick", c = coal, l = log })
    end
end

-- ---------------------------------------------------------------------------
-- Lodestone, respawn anchor, target
-- ---------------------------------------------------------------------------
block(show("work", "lodestone"), capped("lodestone", "lodestone_top", "lodestone_side"), stone("Lodestone", { hardness = 3.5 }))
mcl.shaped("lodestone", 1, { "bbb", "bnb", "bbb" }, { b = "chiseled_stone_bricks", n = "netherite_ingot" })

local ANCHOR = {}
for n = 0, 4 do
    local name = n == 0 and "respawn_anchor" or "respawn_anchor_" .. n
    ANCHOR[name] = n
    block(name, { top = tex(n == 0 and "respawn_anchor_top_off" or "respawn_anchor_top"), bottom = tex("respawn_anchor_bottom"),
        sides = tex("respawn_anchor_side" .. n) }, stone("Respawn Anchor", { hardness = 50, harvest_level = 3,
        light = ({ [0] = 0, 3, 7, 11, 15 })[n], light_color = "#b060ff", drops = "respawn_anchor", pick = "respawn_anchor",
        in_creative = n == 0, blast_resistance = 1200 }))
    if n == 0 then show("work", name) end
end
mcl.respawn_anchors = ANCHOR
mcl.shaped("respawn_anchor", 1, { "ooo", "ggg", "ooo" }, { o = "crying_obsidian", g = "glowstone" })
local function anchor_name(n) return n == 0 and "respawn_anchor" or "respawn_anchor_" .. n end
function mcl.anchor_charge(x, y, z)                       -- -> true if it took one (also the dispenser's way)
    local n = ANCHOR[get(x, y, z)]
    if not n or n >= 4 then return false end
    engine.set_block(x, y, z, anchor_name(n + 1))
    mcl.sound("mcl_made_anchor_charge", { x + 0.5, y + 0.5, z + 0.5 }, 0.9, 1 + n * 0.08)
    return true
end
function mcl.world_cmd.anchor(who, x, y, z, how)
    local n = ANCHOR[get(x, y, z)]
    if not n or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    if how == "charge" then
        if mcl.anchor_charge(x, y, z) then
            if not mcl.player_creative(who) then mcl.tell(who, "use_held", "glowstone") end
            if n + 1 == 4 and mcl.stat then mcl.stat(who, "anchor_full") end
        end
    elseif how == "use" and n > 0 then
        if dimensions.current() ~= "mcl:nether" then          -- anywhere else it blows up, like a bed in the Nether
            engine.set_block(x, y, z, "air")
            explosions.explode({ x = x + 0.5, y = y + 0.5, z = z + 0.5 }, { power = 5, breaks_blocks = true, fire = true, by = who })
        else
            mcl.tell(who, "anchor_spawn", x, y, z)
        end
    end
end
function mcl.game_cmd.anchor_spawn(x, y, z)
    local set = x .. " " .. y .. " " .. z .. " anchor"
    if mcl.load("mcl:spawn") ~= set then
        mcl.save("mcl:spawn", set)
        mcl.sound("mcl_made_anchor_set", { x + 0.5, y + 0.5, z + 0.5 }, 0.9)
        hud.actionbar(engine.get_player_name(), "Respawn point set", 3)
    end
end
-- a respawn takes a charge; with none left (or the anchor gone) the next one is at the world's spawn
function mcl.world_cmd.anchor_respawned(who, x, y, z)
    dimensions.run_in("mcl:nether", function()
    local n = ANCHOR[get(x, y, z)]
    if n and n > 0 then
        engine.set_block(x, y, z, anchor_name(n - 1))
        mcl.sound("mcl_made_anchor_deplete", { x + 0.5, y + 0.5, z + 0.5 }, 0.9)
    else mcl.tell(who, "anchor_lost") end
    end)
end
function mcl.game_cmd.anchor_lost()
    hud.actionbar(engine.get_player_name(), "Your respawn anchor was out of charge or missing", 4)
    mcl.ask_world("lost_anchor")
end
function mcl.world_cmd.lost_anchor(who)
    local sx, sz = (engine.get_storage("mcl:world_spawn") or ""):match("^(%S+) (%S+)")
    sx, sz = math.floor(tonumber(sx) or 0), math.floor(tonumber(sz) or 0)
    dimensions.run_in("overworld", function()
        dimensions.load_area("overworld", sx, sz, 2)
        local y = 120
        while y > 1 and (get(sx, y, sz) == "air" or get(sx, y, sz) == "") do y = y - 1 end
        mcl.tell(who, "back_to_world_spawn", sx, y + 1, sz)
    end)
end
function mcl.game_cmd.back_to_world_spawn(x, y, z)
    mcl.set_spawn(x + 0.5, y + 0.1, z + 0.5)
    engine.respawn_player(x + 0.5, y + 0.1, z + 0.5, "overworld")
end

mcl.block_clicks = mcl.block_clicks or {}
local previous_anchor_click = on_right_click_block
function on_right_click_block(x, y, z, name, held, sneaking, repeat_click, ...)
    local n = ANCHOR[name]
    if n and not (sneaking and held ~= "" and held ~= "air") then
        if held == "glowstone" and n < 4 then
            if not repeat_click then mcl.ask_world("anchor", x, y, z, "charge") engine.swing_hand() end
            return true
        elseif n > 0 then
            if not repeat_click then mcl.ask_world("anchor", x, y, z, "use") engine.swing_hand() end
            return true
        end
    end
    if previous_anchor_click then return previous_anchor_click(x, y, z, name, held, sneaking, repeat_click, ...) end
    return false
end

-- the target: a shot gives a signal, stronger the nearer the middle
block(show("work", "target"), capped("target", "target_top", "target_side"), { description = "Target", hardness = 0.5, tool = "hoe" })
block("target_hit", capped("target_hit", "target_top", "target_side"), { description = "Target", hardness = 0.5, tool = "hoe",
    drops = "target", pick = "target", in_creative = false })
mcl.shaped("target", 1, { " r ", "rhr", " r " }, { r = "redstone", h = "hay_bale" })
mcl.redstone_add("target", { kind = "detector", on = false, attach = "floor" })
mcl.redstone_add("target_hit", { kind = "detector", on = true, analog = 0, attach = "floor" })
local lit = {}                                             -- "x,y,z" -> seconds left
function mcl.target_hit(x, y, z, px, py, pz, owner, arrow)
    if get(x, y, z) ~= "target" and get(x, y, z) ~= "target_hit" then return end
    local dx, dy, dz = math.abs(px - x - 0.5), math.abs(py - y - 0.5), math.abs(pz - z - 0.5)
    local off = dx + dy + dz - math.max(dx, dy, dz)               -- (the two across the face that was hit)
    local across = math.max(math.min(dx, dy), math.min(math.max(dx, dy), dz))
    local strength = math.max(1, math.min(15, math.ceil(15 * (1 - across / 0.5))))
    engine.set_block_meta(x, y, z, "target_hit", strength)
    lit[x .. "," .. y .. "," .. z] = { x, y, z, left = arrow and 1 or 0.4 }
    mcl.redstone_update(x, y, z)
    if owner and owner ~= "" and mcl.stat then mcl.stat(owner, "target_hit", 1) end
    if owner and owner ~= "" and strength >= 15 and mcl.on_bullseye then mcl.on_bullseye(owner, x, y, z) end
    return off
end
local previous_update = on_update
function on_update(dt, ...)
    for k, t in pairs(lit) do
        t.left = t.left - (dt or 0)
        if t.left <= 0 then
            lit[k] = nil
            if get(t[1], t[2], t[3]) == "target_hit" then
                engine.set_block(t[1], t[2], t[3], "target")
                mcl.redstone_update(t[1], t[2], t[3])
            end
        end
    end
    if previous_update then return previous_update(dt, ...) end
end

registry.on_mods_loaded(function()
    -- anything thrown or shot at a target counts
    for name, def in pairs(ranged.projectiles) do
        local hit = def.on_hit_block
        def.on_hit_block = function(body, pos, info, ...)
            if info and info.block and info.block:find("^target") then
                local p = info.pos or pos
                mcl.target_hit(pos.x, pos.y, pos.z, p.x, p.y, p.z, info.owner, name:find("arrow") or name:find("trident"))
            end
            if hit then return hit(body, pos, info, ...) end
        end
    end
    mcl.creative_add("Building Blocks", listed.wood)
    mcl.creative_add("Building Blocks", listed.stone)
    mcl.creative_add("Natural Blocks", listed.nature)
    mcl.creative_add("Functional Blocks", listed.work)
end)

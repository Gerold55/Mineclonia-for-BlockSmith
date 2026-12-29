-- 1.14: the new slabs, stairs, walls, wooden signs, flowers and dyes.
local furnaces = require("furnaces")
local loot = loot or require("loot")

local function stone(description, extra)
    local def = { description = description, hardness = 1.5, tool = "pickaxe", needs_tool = true, groups = { stone = 1 } }
    for k, v in pairs(extra or {}) do def[k] = v end
    return def
end
local function block(name, texture, def) engine.register_block(name, 1, 1, 1, texture, nil, def) end
local function unmake(output, match)                -- forget a recipe an older update had
    for i = #mcl.recipes, 1, -1 do
        local r = mcl.recipes[i]
        if r.output == output and (not match or match(r)) then table.remove(mcl.recipes, i) end
    end
end
local added = {}
local function listed(name) added[#added + 1] = name return name end

-- ---- sandstone: 1.2's "smooth" one is Cut Sandstone now; the really smooth one is baked ----
block(listed("sandstone_smooth"), "mcl_sandstone_top.png", stone("Smooth Sandstone", { hardness = 2 }))
furnaces.register_recipe({ input = "sandstone", output = "sandstone_smooth", time = 10 })
local red_cut = { top = "mcl_red_sandstone_top.png", bottom = "mcl_red_sandstone_top.png", sides = "mcl_cut_red_sandstone.png" }
block(listed("cut_red_sandstone"), red_cut, stone("Cut Red Sandstone", { hardness = 0.8 }))
unmake("smooth_red_sandstone")                      -- (only the furnace makes it now)
mcl.shaped("cut_red_sandstone", 4, { "ss", "ss" }, { s = "red_sandstone" })

-- ---- slabs and stairs ----
local SAND = { top = "mcl_sandstone_top.png", bottom = "mcl_sandstone_top.png", sides = "mcl_smooth_sandstone.png" }
-- { block it is made of, texture, name in words, slab id, stairs id }
for _, s in ipairs({
    { "stone", "mcl_stone.png", "Stone", "plain_stone_slab", "stairs_stone" },
    { "andesite", "mcl_andesite.png", "Andesite", "andesite_slab", "stairs_andesite" },
    { "polished_andesite", "mcl_polished_andesite.png", "Polished Andesite", "polished_andesite_slab", "stairs_polished_andesite" },
    { "diorite", "mcl_diorite.png", "Diorite", "diorite_slab", "stairs_diorite" },
    { "polished_diorite", "mcl_polished_diorite.png", "Polished Diorite", "polished_diorite_slab", "stairs_polished_diorite" },
    { "granite", "mcl_granite.png", "Granite", "granite_slab", "stairs_granite" },
    { "polished_granite", "mcl_polished_granite.png", "Polished Granite", "polished_granite_slab", "stairs_polished_granite" },
    { "mossy_stone_bricks", "mcl_mossy_stone_bricks.png", "Mossy Stone Brick", "mossy_stone_brick_slab", "stairs_mossy_stone_brick" },
    { "mossy_cobble", "mcl_mossy_cobble.png", "Mossy Cobblestone", "mossy_cobble_slab", "stairs_mossy_cobble" },
    { "sandstone_smooth", "mcl_sandstone_top.png", "Smooth Sandstone", "smooth_sandstone_slab", "stairs_smooth_sandstone" },
    { "smooth_sandstone", SAND, "Cut Sandstone", "cut_sandstone_slab" },
    { "smooth_red_sandstone", "mcl_red_sandstone_top.png", "Smooth Red Sandstone", "smooth_red_sandstone_slab", "stairs_smooth_red_sandstone" },
    { "cut_red_sandstone", red_cut, "Cut Red Sandstone", "cut_red_sandstone_slab" },
    { "smooth_quartz", "mcl_quartz_bottom.png", "Smooth Quartz", "smooth_quartz_slab", "stairs_smooth_quartz" },
    { "red_nether_bricks", "mcl_red_nether_bricks.png", "Red Nether Brick", "red_nether_brick_slab", "stairs_red_nether_brick" },
    { "blackstone", "mcl_blackstone.png", "Blackstone", "blackstone_slab", "stairs_blackstone" },                 -- (1.16)
    { "polished_blackstone", "mcl_polished_blackstone.png", "Polished Blackstone", "polished_blackstone_slab", "stairs_polished_blackstone" },
    { "polished_blackstone_bricks", "mcl_polished_blackstone_bricks.png", "Polished Blackstone Brick", "polished_blackstone_brick_slab", "stairs_polished_blackstone_brick" },
    { "end_stone_bricks", "mcl_end_stone_bricks.png", "End Stone Brick", "end_stone_brick_slab", "stairs_end_stone_brick" } }) do
    local from, texture, words, slab, stairs = s[1], s[2], s[3], s[4], s[5]
    block(listed(slab), texture, stone(words .. " Slab", { pattern = "slab", transparent = true, hardness = 2, groups = {} }))
    mcl.slabs[slab] = true
    mcl.shaped(slab, 6, { "xxx" }, { x = from })
    if stairs then
        block(listed(stairs), texture, stone(words .. " Stairs", { pattern = "stairs", groups = {} }))
        mcl.shaped(stairs, 4, { "x  ", "xx ", "xxx" }, { x = from })
    end
end
-- the old stone slab is the Smooth Stone Slab, and is made of smooth stone
unmake("stone_slab")
mcl.shaped("stone_slab", 6, { "sss" }, { s = "smooth_stone" })

-- ---- walls ----
local function sides(arm) return { north = arm, east = arm, south = arm, west = arm } end
for _, w in ipairs({
    { "brick", "bricks", "mcl_bricks.png", "Brick" }, { "andesite", "andesite", "mcl_andesite.png", "Andesite" },
    { "diorite", "diorite", "mcl_diorite.png", "Diorite" }, { "granite", "granite", "mcl_granite.png", "Granite" },
    { "prismarine", "prismarine", "mcl_prismarine_wall.png", "Prismarine" },
    { "stone_brick", "stone_bricks", "mcl_stone_bricks.png", "Stone Brick" },
    { "mossy_stone_brick", "mossy_stone_bricks", "mcl_mossy_stone_bricks.png", "Mossy Stone Brick" },
    { "sandstone", "sandstone", "mcl_sandstone.png", "Sandstone" },
    { "red_sandstone", "red_sandstone", "mcl_red_sandstone.png", "Red Sandstone" },
    { "nether_brick", "nether_bricks", "mcl_nether_bricks.png", "Nether Brick" },
    { "blackstone", "blackstone", "mcl_blackstone.png", "Blackstone" },
    { "polished_blackstone", "polished_blackstone", "mcl_polished_blackstone.png", "Polished Blackstone" },
    { "polished_blackstone_brick", "polished_blackstone_bricks", "mcl_polished_blackstone_bricks.png", "Polished Blackstone Brick" },
    { "red_nether_brick", "red_nether_bricks", "mcl_red_nether_bricks.png", "Red Nether Brick" },
    { "end_stone_brick", "end_stone_bricks", "mcl_end_stone_bricks.png", "End Stone Brick" } }) do
    local name, model = listed(w[1] .. "_wall"), "models/mcl_" .. w[1] .. "_wall_"
    block(name, w[3], { description = w[4] .. " Wall", hardness = 2, tool = "pickaxe", needs_tool = true, groups = { stone = 1 },
        model = model .. "post.json", connect_models = sides(model .. "arm.json"), item_model = model .. "item.json",
        connects_to = { "solid", "fence" }, joins = "fence", transparent = true, waterloggable = false,
        selection_box = { 0.25, 0, 0.25, 0.75, 1, 0.75 }, collision_box = true, collision_height = 1.5, selection_arms = true })
    mcl.shaped(name, 6, { "xxx", "xxx" }, { x = w[2] })
end

-- ---- a sign of every wood; dyes colour their writing ----
engine.override_block("oak_sign", { description = "Oak Sign" })
mcl.exact_only = mcl.exact_only or {}
mcl.exact_only.oak_sign = true                      -- (oak planks only, not any wood)
for _, w in ipairs({ { "birch", "Birch" }, { "spruce", "Spruce" }, { "jungle", "Jungle" }, { "acacia", "Acacia" },
                     { "dark_oak", "Dark Oak" }, { "crimson", "Crimson" }, { "warped", "Warped" } }) do
    local name = w[1] .. "_sign"
    signs.register(name, { replaces = true, texture = "mcl_" .. w[1] .. "_planks.png",
        inventory_image = "mcl_" .. w[1] .. "_sign.png", description = w[2] .. " Sign" })
    mcl.shaped(name, 3, { "ppp", "ppp", " s " }, { p = w[1] .. "_planks", s = "stick" })
    mcl.stack_size[name] = 16
    if not (name:find("crimson") or name:find("warped")) then furnaces.register_fuel(name, 10) end      -- (1.16: Nether wood is no fuel)
    listed(name)
end
for colour, hex in pairs({ white = "#f9fffe", orange = "#f9801d", magenta = "#c74ebd", light_blue = "#3ab3da",
    yellow = "#fed83d", lime = "#80c71f", pink = "#f38baa", gray = "#474f52", light_gray = "#9d9d97", cyan = "#169c9c",
    purple = "#8932b8", blue = "#3c44aa", brown = "#835432", green = "#5e7c16", red = "#b02e26", black = "#1d1d21" }) do
    signs.register_style_item(colour .. "_dye", { color = hex })
end

-- ---- three flowers; dyes come from them, no longer straight from lapis, cocoa, bone meal or ink ----
for _, f in ipairs({ { "cornflower", "Cornflower", "blue" }, { "lily_of_the_valley", "Lily of the Valley", "white" },
                     { "wither_rose", "Wither Rose", "black" } }) do
    mcl.plant(listed(f[1]), "mcl_" .. f[1] .. ".png", f[2], true)
    engine.override_block(f[1], { random_offset = true })
    mcl.shapeless(f[3] .. "_dye", 1, { f[1] })
end

-- hurting flower: a second of Wither to whoever walks into it
engine.register_abm({ label = "wither roses", nodenames = { "wither_rose" }, interval = 0.5, chance = 1,
    action = function(x, y, z)
        if engine.get_shared("difficulty") == "peaceful" then return end
        for _, p in ipairs(entities.get_players()) do
            if math.floor(p.x) == x and math.floor(p.z) == z and math.abs(p.y - y) < 0.9 then mcl.tell(p.name, "withered", 2) end
        end
        for _, e in ipairs(entities.in_radius(x + 0.5, y, z + 0.5, 0.6)) do
            if e.name ~= "__item" and e.name ~= "mcl:wither" and e.name ~= "mcl:wither_skeleton" then e:damage(1) end
        end
    end })

-- ---- other recipes that changed ----
local DYES = {}
for _, c in ipairs(mcl.colours) do if c ~= "white" then DYES[#DYES + 1] = c end end
for _, c in ipairs(DYES) do
    mcl.shaped("carpet_" .. c, 8, { "www", "wdw", "www" }, { w = "carpet_white", d = c .. "_dye" })
    mcl.shaped("glass_pane_" .. c, 8, { "ppp", "pdp", "ppp" }, { p = "glass_pane", d = c .. "_dye" })
end
unmake("nether_brick_fence")
mcl.shaped("nether_brick_fence", 6, { "bnb", "bnb" }, { b = "nether_bricks", n = "nether_brick" })
mcl.shaped("nether_brick_wall", 6, { "xxx", "xxx" }, { x = "nether_bricks" })
unmake("beetroot_soup")
mcl.shapeless("beetroot_soup", 1, { "beetroot", "beetroot", "beetroot", "beetroot", "beetroot", "beetroot", "bowl" })
unmake("rabbit_stew")
for _, m in ipairs({ "mushroom_brown", "mushroom_red" }) do
    mcl.shapeless("rabbit_stew", 1, { "bowl", "cooked_rabbit", "carrot", "baked_potato", m })
end
furnaces.register_fuel("dead_bush", 5)
loot.add_entry("block:leaves", { item = "stick", min = 1, max = 2, chance = 0.02 })

registry.on_mods_loaded(function()
    local build, natural, decor = {}, {}, {}
    for _, n in ipairs(added) do
        if n:find("_wall$") or n:find("_sign$") then decor[#decor + 1] = n
        elseif n == "cornflower" or n == "lily_of_the_valley" or n == "wither_rose" then natural[#natural + 1] = n
        else build[#build + 1] = n end
    end
    mcl.creative_add("Building Blocks", build)
    mcl.creative_add("Natural Blocks", natural)
    mcl.creative_add("Functional Blocks", decor)
end)

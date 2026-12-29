-- 1.14: the blocks villagers work at.
local containers = require("containers")
local furnaces = require("furnaces")
local floor, random, min, max = math.floor, math.random, math.min, math.max
local get = engine.get_block_name
local function meta_of(x, y, z) return tonumber(engine.get_metadata(x, y, z)) or 0 end
local function near(who, x, y, z) return mcl.near(who, x + 0.5, y + 0.5, z + 0.5) end
local function toss(who, item, count, meta)                -- into the world at their feet, to be picked up
    for _, p in ipairs(entities.get_players()) do
        if p.name == who then
            engine.drop_item((meta and meta ~= "") and (item .. "|" .. meta) or item, count, p.x, p.y + 0.6, p.z)
            return
        end
    end
end
local PLANKS = { "planks", "birch_planks", "spruce_planks", "jungle_planks", "acacia_planks", "dark_oak_planks", "crimson_planks", "warped_planks" }
local SLABS = { "oak_slab", "birch_slab", "spruce_slab", "jungle_slab", "acacia_slab", "dark_oak_slab", "crimson_slab", "warped_slab" }
local listed = {}
mcl.job_sites = mcl.job_sites or {}                        -- block -> the villager's profession
local function job(block, profession) mcl.job_sites[block] = profession end

-- what closing one of these screens gives back (nothing is kept in a work table)
function mcl.world_cmd.table_return(who, x, y, z)
    if not mcl.job_sites[get(x, y, z)] or not near(who, x, y, z) or get(x, y, z) == "barrel" then return end
    local box = containers.at(x, y, z)
    for _, s in ipairs(box:contents()) do toss(who, s.item, s.count, s.meta) end
    box:clear()
end
local function give_back(x, y, z) mcl.ask_world("table_return", x, y, z) end
local function opens(name)
    local previous = on_right_click_block
    function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
        if block == name and not sneaking then
            if not repeat_click then containers.open(x, y, z, block) end
            return true
        end
        if previous then return previous(x, y, z, block, held, sneaking, repeat_click, ...) end
        return false
    end
end
local function hit(mx, my, x0, y0, k, x, y, w, h)
    return mx >= x0 + x * k and mx < x0 + (x + w) * k and my >= y0 + y * k and my < y0 + (y + h) * k
end
local function stack(list) return mcl.open_stack and mcl.open_stack(list, 1) end
local function out_icon(x0, y0, k, x, y, item, count, meta)
    ui.draw_block_icon(item, x0 + x * k, y0 + y * k, 16 * k, meta)
    if count and count > 1 then ui.draw_text(tostring(count), x0 + (x + 10) * k, y0 + (y + 15) * k, k * 0.42, 1, 1, 1) end
end

-- ---- barrel: a chest's worth, and nothing on top can stop it opening ----
containers.register("barrel", { description = "Barrel", lists = { main = 27 }, tool = "axe",
    texture = { top = "mcl_barrel_top.png", bottom = "mcl_barrel_bottom.png", sides = "mcl_barrel_side.png" },
    props = { hardness = 2.5 }, groups = { container = 1, wood = 1 } })
mcl.screen_alias.barrel = "chest"
opens("barrel")
for _, p in ipairs(PLANKS) do
    for _, s in ipairs(SLABS) do mcl.shaped("barrel", 1, { "psp", "p p", "psp" }, { p = p, s = s }) end
end
furnaces.register_fuel("barrel", 15)
job("barrel", "fisherman"); listed[#listed + 1] = "barrel"

-- it stands open while anyone is looking in
containers.register("barrel_open", { description = "Barrel", lists = { main = 27 }, tool = "axe", drops = "barrel", in_creative = false,
    texture = { top = "mcl_barrel_top_open.png", bottom = "mcl_barrel_bottom.png", sides = "mcl_barrel_side.png" },
    props = { hardness = 2.5, pick = "barrel" }, groups = { container = 1, wood = 1 } })
mcl.screen_alias.barrel_open = "chest"
opens("barrel_open")
job("barrel_open", "fisherman")
do
    local peering = {}                                      -- "x,y,z" -> { x, y, z, who = who has it open }
    local lid = mcl.world_cmd.lid
    local function shut(k, b)
        peering[k] = nil
        if get(b.x, b.y, b.z) == "barrel_open" then containers.swap(b.x, b.y, b.z, "barrel") end
        mcl.sound("default_chest_close", { b.x + 0.5, b.y + 0.5, b.z + 0.5 }, 0.6)
    end
    function mcl.world_cmd.lid(who, x, y, z, open, ...)
        local name = get(x, y, z)
        if name ~= "barrel" and name ~= "barrel_open" then return lid(who, x, y, z, open, ...) end
        local k = x .. "," .. y .. "," .. z
        local b = peering[k] or { x = x, y = y, z = z, who = {} }
        if open and open ~= "false" then
            b.who[who], peering[k] = true, b
            if name == "barrel" then containers.swap(x, y, z, "barrel_open") end
        else
            b.who[who] = nil
            if not next(b.who) then shut(k, b) end
        end
    end
    local since, tick = 0, on_update
    function on_update(dt, ...)                             -- (someone who left or walked off is no longer looking)
        if tick then tick(dt, ...) end
        since = since + (dt or 0)
        if since < 1 then return end
        since = 0
        for k, b in pairs(peering) do
            for who in pairs(b.who) do
                if not mcl.near(who, b.x + 0.5, b.y + 0.5, b.z + 0.5, 10) then b.who[who] = nil end
            end
            if not next(b.who) then shut(k, b) end
        end
    end
end

-- ---- blast furnace and smoker: twice as fast, for their own things only ----
local ORES = { iron_ore = 1, gold_ore = 1, diamond_ore = 1, coal_ore = 1, lapis_ore = 1, redstone_ore = 1, emerald_ore = 1,
               quartz_ore = 1 }
local function metal(n) return ORES[n] ~= nil or n:find("^iron_") ~= nil or n:find("^golden_") ~= nil or n:find("^chainmail_") ~= nil end
local function food(n)
    local r = furnaces.recipe_for(n)
    return r ~= nil and (r.output:find("^cooked_") ~= nil or r.output == "steak" or r.output == "baked_potato"
        or r.output == "dried_kelp")
end
for _, f in ipairs({
    { "blast_furnace", "Blast Furnace", metal, "armorer",
      { top = "mcl_blast_furnace_top.png", bottom = "mcl_blast_furnace_top.png", sides = "mcl_blast_furnace_side.png",
        front = "mcl_blast_furnace_front.png" }, "mcl_blast_furnace_front_on.png" },
    { "smoker", "Smoker", food, "butcher",
      { top = "mcl_smoker_top.png", bottom = "mcl_smoker_bottom.png", sides = "mcl_smoker_side.png",
        front = "mcl_smoker_front.png" }, "mcl_smoker_front_on.png" } }) do
    local lit = {}
    for k, v in pairs(f[5]) do lit[k] = v end
    lit.front = f[6]
    furnaces.register(f[1], { description = f[2], speed = 2, fuel_efficiency = 0.5, takes = f[3], texture = f[5],
        lit_texture = lit, props = { rotation = "facing" } })
    mcl.screen_alias[f[1]], mcl.screen_alias[f[1] .. "_lit"] = "furnace", "furnace"
    opens(f[1]); opens(f[1] .. "_lit")
    job(f[1], f[4]); job(f[1] .. "_lit", f[4]); listed[#listed + 1] = f[1]
end
mcl.shaped("blast_furnace", 1, { "iii", "ifi", "sss" }, { i = "iron_ingot", f = "furnace", s = "smooth_stone" })
for _, w in ipairs({ "log", "birch_log", "spruce_log", "jungle_log", "acacia_log", "dark_oak_log" }) do
    mcl.shaped("smoker", 1, { " l ", "lfl", " l " }, { l = w, f = "furnace" })
end

-- ---- the two tables with no screen yet (as in 1.14) ----
local function table_block(name, words, tex, profession)
    engine.register_block(name, 1, 1, 1, tex, nil, { description = words, hardness = 2.5, tool = "axe", groups = { wood = 1 } })
    if not (name:find("crimson") or name:find("warped")) then furnaces.register_fuel(name, 15) end      -- (1.16: Nether wood is no fuel)
    job(name, profession); listed[#listed + 1] = name
end
table_block("fletching_table", "Fletching Table", { top = "mcl_fletching_table_top.png", bottom = "mcl_birch_planks.png",
    sides = "mcl_fletching_table_side.png", front = "mcl_fletching_table_front.png" }, "fletcher")
for _, p in ipairs(PLANKS) do
    mcl.shaped("fletching_table", 1, { "ff", "pp", "pp" }, { f = "flint", p = p })
    mcl.shaped("smithing_table", 1, { "ii", "pp", "pp" }, { i = "iron_ingot", p = p })
end

-- ---- smithing table (1.16): diamond gear and a netherite ingot make netherite gear, data and all ----
mcl.smithing = mcl.smithing or {}
local function smith(item, extra)
    local pack = mcl.pack_smithing and mcl.pack_smithing[(item or "") .. "+" .. (extra or "")]     -- (1.16: a data pack's)
    if pack then return pack end
    if extra == "netherite_ingot" then return mcl.smithing[item or ""] end
end
function mcl.world_cmd.smith(who, x, y, z)
    if get(x, y, z) ~= "smithing_table" or not near(who, x, y, z) then return end
    local box = containers.at(x, y, z)
    local a, ac, am = box:stack("item", 1)
    local b, bc = box:stack("extra", 1)
    local out = smith(a, b)
    if not out then return end
    box:set_stack("item", 1, ac > 1 and a or nil, ac - 1, am)
    box:set_stack("extra", 1, bc > 1 and b or nil, bc - 1)
    toss(who, out, 1, am)
    mcl.sound("mcl_made_smithing", { x + 0.5, y + 0.8, z + 0.5 }, 0.9)
    if mcl.on_smithed then mcl.on_smithed(who, out) end
end
containers.register("smithing_table", { description = "Smithing Table", lists = { item = 1, extra = 1 }, tool = "axe",
    texture = "mcl_smithing_table_side.png", groups = { wood = 1 },
    props = { textures = { top = "mcl_smithing_table_top.png", bottom = "mcl_smithing_table_bottom.png",
              sides = "mcl_smithing_table_side.png", front = "mcl_smithing_table_front.png" }, rotation = "facing", hardness = 2.5 } })
mcl.register_screen("smithing_table", {
    title = "Upgrade Gear", image = "mcl_gui_smithing.png", tx = 60, ty = 18, h = 166, inv_y = 84,
    lists = { item = 1, extra = 1 },
    slots = { { "item", 1, 27, 47, accept = function() return true end }, { "extra", 1, 76, 47, accept = function() return true end } },
    draw = function(x0, y0, k)
        local a, b = stack("item"), stack("extra")
        local out = smith(a and a.name, b and b.name)
        if out then out_icon(x0, y0, k, 134, 47, out, 1, a.meta) end
    end,
    click = function(mx, my, x0, y0, k, x, y, z)
        if not hit(mx, my, x0, y0, k, 130, 43, 24, 24) then return false end
        mcl.ask_world("smith", x, y, z)
        return true
    end,
    closed = give_back,
})
opens("smithing_table")
job("smithing_table", "toolsmith")
listed[#listed + 1] = "smithing_table"

-- ---- cartography table: copy, widen or lock a map ----
local function map_parts(meta) return tostring(meta or ""):match("^map=(%-?%d+),(%-?%d+),(%d+),?(%d*)") end
local function map_result(map, mmeta, extra)
    if map ~= "map" and map ~= "filled_map" then return nil end
    local cx, cz, number, zoom = map_parts(mmeta)
    if not cx then return nil end
    zoom = tonumber(zoom) or 0
    local tail = mmeta:match(";.*$") or ""
    if extra == "map_empty" then return map, 2, mmeta, "copy" end
    local id = cx .. "," .. cz .. "," .. number .. (zoom > 0 and "," .. zoom or "")
    if engine.get_storage and engine.get_storage("mcl:maplock:" .. id) == "1" then return nil end
    if extra == "paper" and zoom < 4 then return map, 1, string.format("map=%s,%s,%s,%d", cx, cz, number, zoom + 1) .. tail, "wider" end
    if extra == "glass_pane" then return map, 1, mmeta, "lock" end
end
function mcl.world_cmd.cartography(who, x, y, z)
    if get(x, y, z) ~= "cartography_table" or not near(who, x, y, z) then return end
    local box = containers.at(x, y, z)
    local m, mc, mm = box:stack("map", 1)
    local e, ec = box:stack("extra", 1)
    local item, count, meta, what = map_result(m, mm, e)
    if not item then return end
    if what == "lock" then                                 -- a copy of the picture as it is, that is never drawn on again
        local cx, cz, number, zoom = map_parts(mm)
        zoom = tonumber(zoom) or 0
        local z_ = zoom > 0 and "," .. zoom or ""
        local old = cx .. "," .. cz .. "," .. number .. z_
        local fresh = random(1000000, 9999999)
        local new = cx .. "," .. cz .. "," .. fresh .. z_
        engine.set_storage("mcl:map:" .. new, engine.get_storage("mcl:map:" .. old) or "")
        engine.set_storage("mcl:maplock:" .. new, "1")
        meta = "map=" .. new .. (mm:match(";.*$") or "")
    end
    box:set_stack("map", 1, mc > 1 and m or nil, mc - 1, mm)
    box:set_stack("extra", 1, ec > 1 and e or nil, ec - 1)
    toss(who, item, count, meta)
    mcl.sound("mcl_book_page_turn", { x + 0.5, y + 1, z + 0.5 }, 0.8)
end
containers.register("cartography_table", { description = "Cartography Table", lists = { map = 1, extra = 1 }, tool = "axe",
    texture = { top = "mcl_cartography_table_top.png", bottom = "mcl_dark_oak_planks.png",
                sides = "mcl_cartography_table_side1.png", front = "mcl_cartography_table_side3.png" },
    props = { hardness = 2.5 }, groups = { container = 1, wood = 1 } })
mcl.register_screen("cartography_table", {
    title = "Cartography Table", image = "mcl_gui_cartography_table.png", tx = 8, ty = 4, h = 166, inv_y = 84,
    lists = { map = 1, extra = 1 },
    slots = { { "map", 1, 15, 15, accept = function(n) return n == "map" or n == "filled_map" end },
              { "extra", 1, 15, 52, accept = function(n) return n == "paper" or n == "glass_pane" or n == "map_empty" end } },
    draw = function(x0, y0, k)
        local m, e = stack("map"), stack("extra")
        local item, count, meta, what = map_result(m and m.name, m and m.meta, e and e.name)
        if not item then return end
        out_icon(x0, y0, k, 145, 39, item, count, meta)
        ui.draw_text(what == "lock" and "Lock" or what == "copy" and "Copy" or "Zoom out", x0 + 80 * k, y0 + 45 * k, k * 0.42, 0.2, 0.2, 0.2)
    end,
    click = function(mx, my, x0, y0, k, x, y, z)
        if not hit(mx, my, x0, y0, k, 141, 35, 24, 24) then return false end
        mcl.ask_world("cartography", x, y, z)
        return true
    end,
    closed = give_back,
})
opens("cartography_table")
for _, p in ipairs(PLANKS) do mcl.shaped("cartography_table", 1, { "aa", "pp", "pp" }, { a = "paper", p = p }) end
job("cartography_table", "cartographer"); listed[#listed + 1] = "cartography_table"

-- ---- stonecutter: one stone in, pick the shape ----
local CUT = {}
local function cut(from, out, n)
    CUT[from] = CUT[from] or {}
    CUT[from][#CUT[from] + 1] = { out, n or 1 }
end
for _, f in ipairs({          -- base, slab, stairs, wall
    { "stone", "plain_stone_slab", "stairs_stone" }, { "cobble", "cobble_slab", "stairs_cobble", "cobble_wall" },
    { "mossy_cobble", "mossy_cobble_slab", "stairs_mossy_cobble", "mossy_cobble_wall" },
    { "smooth_stone", "stone_slab" }, { "stone_bricks", "stone_brick_slab", "stairs_stone_brick", "stone_brick_wall" },
    { "mossy_stone_bricks", "mossy_stone_brick_slab", "stairs_mossy_stone_brick", "mossy_stone_brick_wall" },
    { "andesite", "andesite_slab", "stairs_andesite", "andesite_wall" },
    { "polished_andesite", "polished_andesite_slab", "stairs_polished_andesite" },
    { "diorite", "diorite_slab", "stairs_diorite", "diorite_wall" },
    { "polished_diorite", "polished_diorite_slab", "stairs_polished_diorite" },
    { "granite", "granite_slab", "stairs_granite", "granite_wall" },
    { "polished_granite", "polished_granite_slab", "stairs_polished_granite" },
    { "sandstone", "sandstone_slab", "stairs_sandstone", "sandstone_wall" },
    { "sandstone_smooth", "smooth_sandstone_slab", "stairs_smooth_sandstone" },
    { "smooth_sandstone", "cut_sandstone_slab" },
    { "red_sandstone", "red_sandstone_slab", "stairs_red_sandstone", "red_sandstone_wall" },
    { "smooth_red_sandstone", "smooth_red_sandstone_slab", "stairs_smooth_red_sandstone" },
    { "cut_red_sandstone", "cut_red_sandstone_slab" }, { "bricks", "brick_slab", "stairs_brick", "brick_wall" },
    { "nether_bricks", "nether_brick_slab", "stairs_nether_brick", "nether_brick_wall" },
    { "red_nether_bricks", "red_nether_brick_slab", "stairs_red_nether_brick", "red_nether_brick_wall" },
    { "end_stone_bricks", "end_stone_brick_slab", "stairs_end_stone_brick", "end_stone_brick_wall" },
    { "quartz_block", "quartz_slab", "stairs_quartz" }, { "smooth_quartz", "smooth_quartz_slab", "stairs_smooth_quartz" },
    { "purpur_block", "purpur_slab", "stairs_purpur" } }) do
    if f[2] then cut(f[1], f[2], 2) end
    if f[3] then cut(f[1], f[3]) end
    if f[4] then cut(f[1], f[4]) end
end
-- and the carved and polished forms
cut("stone", "stone_bricks"); cut("stone", "chiseled_stone_bricks"); cut("stone", "stone_brick_slab", 2)
cut("stone", "stairs_stone_brick"); cut("stone", "stone_brick_wall")
cut("andesite", "polished_andesite"); cut("diorite", "polished_diorite"); cut("granite", "polished_granite")
cut("sandstone", "smooth_sandstone"); cut("sandstone", "chiseled_sandstone"); cut("sandstone", "cut_sandstone_slab", 2)
cut("red_sandstone", "cut_red_sandstone"); cut("red_sandstone", "chiseled_red_sandstone"); cut("red_sandstone", "cut_red_sandstone_slab", 2)
cut("quartz_block", "chiseled_quartz_block"); cut("quartz_block", "quartz_pillar")
cut("end_stone", "end_stone_bricks"); cut("end_stone", "end_stone_brick_slab", 2); cut("end_stone", "stairs_end_stone_brick")
cut("end_stone", "end_stone_brick_wall"); cut("purpur_block", "purpur_pillar")
mcl.stonecutter_recipes = CUT
mcl.no_grid_repair = true      -- (1.14: the grindstone mends tools; the crafting grid no longer does)
function mcl.world_cmd.stonecut(who, x, y, z, i, all)
    if get(x, y, z) ~= "stonecutter" or not near(who, x, y, z) then return end
    local box = containers.at(x, y, z)
    local n, c = box:stack("input", 1)
    local r = n and CUT[n] and CUT[n][tonumber(i)]
    if not r then return end
    local times = all and min(c, floor(64 / r[2])) or 1
    box:set_stack("input", 1, c > times and n or nil, c - times)
    toss(who, r[1], r[2] * times)
    mcl.sound("default_dig_cracky", { x + 0.5, y + 0.8, z + 0.5 }, 0.7, 1.6)
end
containers.register("stonecutter", { description = "Stonecutter", lists = { input = 1 }, tool = "pickaxe", texture = "mcl_stonecutter_side.png",
    props = { model = "models/mcl_stonecutter.json", rotation = "facing", hardness = 3.5, needs_tool = true, transparent = true,
              cutout = true, selection_box = { 0, 0, 0, 1, 0.5625, 1 }, collision_box = true, collision_height = 0.5625 } })
mcl.register_screen("stonecutter", {
    title = "Stonecutter", image = "mcl_gui_stonecutter.png", tx = 8, ty = 4, h = 166, inv_y = 84, lists = { input = 1 },
    slots = { { "input", 1, 20, 33, accept = function(n) return CUT[n] ~= nil end } },
    draw = function(x0, y0, k)
        local s = stack("input")
        for i, r in ipairs(s and CUT[s.name] or {}) do
            local x, y = 52 + ((i - 1) % 4) * 17, 15 + floor((i - 1) / 4) * 18
            ui.draw_rect(x0 + x * k, y0 + y * k, 16 * k, 17 * k, 0.55, 0.55, 0.55, 0.9)
            out_icon(x0, y0, k, x, y, r[1], r[2])
        end
    end,
    click = function(mx, my, x0, y0, k, x, y, z)
        local s = stack("input")
        for i in ipairs(s and CUT[s.name] or {}) do
            if hit(mx, my, x0, y0, k, 52 + ((i - 1) % 4) * 17, 15 + floor((i - 1) / 4) * 18, 16, 17) then
                local all = ui.keys.LEFT_SHIFT and ui.is_key_down(ui.keys.LEFT_SHIFT) or false
                mcl.ask_world("stonecut", x, y, z, i, all)
                return true
            end
        end
        return false
    end,
    closed = give_back,
})
opens("stonecutter")
mcl.shaped("stonecutter", 1, { " i ", "sss" }, { i = "iron_ingot", s = "stone" })
job("stonecutter", "mason"); listed[#listed + 1] = "stonecutter"

-- ---- loom: banner patterns without the crafting grid ----
mcl.shaped("loom", 1, { "ss", "pp" }, { s = "string", p = "planks" })
containers.register("loom", { description = "Loom", lists = { banner = 1, dye = 1, pattern = 1 }, tool = "axe",
    texture = { top = "mcl_loom_top.png", bottom = "mcl_loom_bottom.png", sides = "mcl_loom_side.png", front = "mcl_loom_front.png" },
    props = { hardness = 2.5, rotation = "facing" }, groups = { container = 1, wood = 1 } })
local function loom_list(pattern_item)
    local special = pattern_item and mcl.banner_pattern_items[pattern_item]
    if special then return { special } end
    return mcl.loom_patterns
end
local loom_page = 0
function mcl.world_cmd.loom(who, x, y, z, pattern)
    if get(x, y, z) ~= "loom" or not near(who, x, y, z) then return end
    local box = containers.at(x, y, z)
    local b, bc, bm = box:stack("banner", 1)
    local d, dc = box:stack("dye", 1)
    local p = box:stack("pattern", 1)
    local allowed = false
    for _, n in ipairs(loom_list(p)) do allowed = allowed or n == pattern end
    local colour = d and d:match("^(.+)_dye$")
    if not (allowed and b and colour) then return end
    local meta = mcl.banner_add(bm, pattern, colour)
    if not meta then return end
    box:set_stack("banner", 1, bc > 1 and b or nil, bc - 1, bm)
    box:set_stack("dye", 1, dc > 1 and d or nil, dc - 1)
    toss(who, b, 1, meta)
    mcl.sound("default_dig_snappy", { x + 0.5, y + 0.8, z + 0.5 }, 0.7)
end
mcl.register_screen("loom", {
    title = "Loom", image = "mcl_gui_loom.png", tx = 8, ty = 4, h = 166, inv_y = 84, lists = { banner = 1, dye = 1, pattern = 1 },
    slots = { { "banner", 1, 13, 26, accept = function(n) return n:find("^banner_") ~= nil and not mcl.banner_pattern_items[n] end },
              { "dye", 1, 33, 26, accept = function(n) return n:find("_dye$") ~= nil end },
              { "pattern", 1, 23, 45, accept = function(n) return mcl.banner_pattern_items and mcl.banner_pattern_items[n] ~= nil end } },
    draw = function(x0, y0, k)
        local b, d, p = stack("banner"), stack("dye"), stack("pattern")
        if not (b and d) then return end
        local list = loom_list(p and p.name)
        loom_page = min(loom_page, max(0, floor((#list - 1) / 16)))
        for i = 1, 16 do
            local pat = list[loom_page * 16 + i]
            if pat then
                local x, y = 60 + ((i - 1) % 4) * 14, 13 + floor((i - 1) / 4) * 14
                ui.draw_rect(x0 + x * k, y0 + y * k, 13 * k, 13 * k, 0.2, 0.19, 0.18, 1)
                ui.draw_image("mcl_bp_" .. pat .. ".png", x0 + (x + 3) * k, y0 + y * k, 7 * k, 13 * k)
            end
        end
        if #list > 16 then ui.draw_text("> " .. (loom_page + 1), x0 + 120 * k, y0 + 68 * k, k * 0.42, 0.2, 0.2, 0.2) end
    end,
    click = function(mx, my, x0, y0, k, x, y, z)
        local b, d, p = stack("banner"), stack("dye"), stack("pattern")
        if not (b and d) then return false end
        local list = loom_list(p and p.name)
        if #list > 16 and hit(mx, my, x0, y0, k, 118, 60, 20, 12) then
            loom_page = (loom_page + 1) % (floor((#list - 1) / 16) + 1)
            return true
        end
        for i = 1, 16 do
            local pat = list[loom_page * 16 + i]
            if pat and hit(mx, my, x0, y0, k, 60 + ((i - 1) % 4) * 14, 13 + floor((i - 1) / 4) * 14, 13, 13) then
                mcl.ask_world("loom", x, y, z, pat)
                return true
            end
        end
        return false
    end,
    closed = give_back,
})
opens("loom")
job("loom", "shepherd"); listed[#listed + 1] = "loom"

-- ---- grindstone: enchantments off (curses stay), with some experience back; two worn tools into one ----
local function strip(meta)
    local kept, worth = tools.with_data(meta or "", "worked", nil), 0
    for ench, level in pairs(enchantments.read(kept) or {}) do
        local e = mcl.enchant_list and mcl.enchant_list[ench]
        if not (e and e.curse) then
            kept = enchantments.with(kept, ench, 0)
            worth = worth + level * 3
        end
    end
    return kept, worth
end
local function grind(a, am, ac, b, bm, bc)
    if a and b then
        local full = tools.max_wear(a) or 0
        if a ~= b or full <= 0 or ac ~= 1 or bc ~= 1 then return nil end
        local meta, w1 = strip(am)
        local _, w2 = strip(bm)
        local have = (full - tools.read_wear(am or "")) + (full - tools.read_wear(bm or "")) + floor(full * 0.05)
        local wear = max(0, full - have)
        meta = meta:gsub("wear=%d+,?", ""):gsub(",$", "")
        if wear > 0 then meta = "wear=" .. wear .. (meta ~= "" and "," .. meta or "") end
        return a, meta, w1 + w2
    end
    local item, meta, count = a or b, a and am or bm, a and ac or bc
    if not item or count ~= 1 then return nil end
    local out, worth = strip(meta)
    if worth == 0 then return nil end
    return item == "enchanted_book" and "book" or item, item == "enchanted_book" and "" or out, worth
end
function mcl.world_cmd.grind(who, x, y, z)
    if not (get(x, y, z):find("^grindstone")) or not near(who, x, y, z) then return end
    local box = containers.at(x, y, z)
    local a, ac, am = box:stack("top", 1)
    local b, bc, bm = box:stack("bottom", 1)
    local item, meta, worth = grind(a, am, ac, b, bm, bc)
    if not item then return end
    box:clear()
    toss(who, item, 1, meta)
    if worth > 0 then experience.drop(x + 0.5, y + 1.1, z + 0.5, worth) end
    mcl.sound("default_dig_cracky", { x + 0.5, y + 0.8, z + 0.5 }, 0.8, 0.7)
end
local grind_screen = {
    title = "Repair & Disenchant", image = "mcl_gui_grindstone.png", tx = 8, ty = 4, h = 166, inv_y = 84,
    lists = { top = 1, bottom = 1 },
    slots = { { "top", 1, 49, 19, accept = function() return true end }, { "bottom", 1, 49, 40, accept = function() return true end } },
    draw = function(x0, y0, k)
        local a, b = stack("top"), stack("bottom")
        local item, meta = grind(a and a.name, a and a.meta, a and a.count, b and b.name, b and b.meta, b and b.count)
        if item then out_icon(x0, y0, k, 129, 34, item, 1, meta) end
    end,
    click = function(mx, my, x0, y0, k, x, y, z)
        if not hit(mx, my, x0, y0, k, 125, 30, 24, 24) then return false end
        mcl.ask_world("grind", x, y, z)
        return true
    end,
    closed = give_back,
}
for _, g in ipairs({ { "grindstone", { 0.125, 0, 0.125, 0.875, 1, 0.875 } }, { "grindstone_ceiling", { 0.125, 0, 0.125, 0.875, 1, 0.875 } },
                     { "grindstone_wall", { 0.125, 0.125, 0, 0.875, 0.875, 0.875 } } }) do
    containers.register(g[1], { description = "Grindstone", lists = { top = 1, bottom = 1 }, tool = "pickaxe",
        texture = "mcl_grindstone_side.png", drops = "grindstone", in_creative = g[1] == "grindstone",
        props = { model = "models/mcl_" .. g[1] .. ".json", rotation = "facing", hardness = 2, needs_tool = true, transparent = true,
                  cutout = true, selection_box = g[2], collision_box = true } })
    mcl.register_screen(g[1], grind_screen)
    opens(g[1])
    job(g[1], "weaponsmith")
end
for _, p in ipairs(PLANKS) do mcl.shaped("grindstone", 1, { "sts", "p p" }, { s = "stick", t = "stone_slab", p = p }) end
listed[#listed + 1] = "grindstone"

-- put on a floor, hung from a ceiling or fixed to a wall (the grindstone, the bell)
local FACING = { ["0,-1"] = 0, ["1,0"] = 1, ["0,1"] = 2, ["-1,0"] = 3 }
function mcl.mounted(item, floor_name, wall_name, ceiling_name)
    engine.register_item_use(item, function(pointed)
        local u, a = pointed.under, pointed.above
        if not u or not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
        if a.y < u.y then engine.set_block(a.x, a.y, a.z, ceiling_name)
        elseif a.y > u.y then return false                      -- (placed as usual)
        else
            local f = FACING[(u.x - a.x) .. "," .. (u.z - a.z)]
            if not f then return false end
            engine.set_block_meta(a.x, a.y, a.z, wall_name, f)
        end
        engine.swing_hand()
        if not engine.is_creative() then mcl.game_cmd.use_held(item) end
        return true
    end)
end
mcl.mounted("grindstone", "grindstone", "grindstone_wall", "grindstone_ceiling")

-- ---- lectern: a book everyone can read, on the same page; turning pages gives a pulse ----
local function kept(x, y, z)
    local d = engine.get_block_data(x, y, z)
    return type(d) == "table" and d.values or {}
end
local function keep(x, y, z, v) engine.set_block_data(x, y, z, v and { values = v } or nil) end
local LECTERNS = { lectern = true, lectern_book = true, lectern_pulse = true }
local pulses = {}
local function show_to(who, x, y, z)
    local v = kept(x, y, z)
    if not v.book then return end
    local title, author, pages = mcl.read_book(v.meta or "")
    local n = max(1, min(tonumber(v.page) or 1, #pages))
    mcl.tell(who, "lectern_show", x, y, z, title, author, n, #pages, pages[n] or "")
end
function mcl.world_cmd.lectern(who, x, y, z, what, item, meta)
    local block = get(x, y, z)
    if not LECTERNS[block] or not near(who, x, y, z) then return end
    local v = kept(x, y, z)
    if not v.book then
        if what == "use" and (item == "written_book" or item == "writable_book") and type(meta) == "string" and #meta < 60000 then
            local facing = meta_of(x, y, z)
            engine.set_block_meta(x, y, z, "lectern_book", facing)
            keep(x, y, z, { book = item, meta = meta, page = 1 })
            if mcl.stat then mcl.stat(who, "lectern") end
            if not mcl.player_creative(who) then mcl.tell(who, "use_held", item) end
            mcl.sound("mcl_book_page_turn", { x + 0.5, y + 1, z + 0.5 }, 0.9)
        end
        return
    end
    if what == "take" then
        toss(who, v.book, 1, v.meta)
        keep(x, y, z, nil)
        engine.set_block_meta(x, y, z, "lectern", meta_of(x, y, z))
        if mcl.redstone_update then mcl.redstone_update(x, y, z) end
        return
    end
    if what == "next" or what == "back" then
        local _, _, pages = mcl.read_book(v.meta or "")
        local page = max(1, min((tonumber(v.page) or 1) + (what == "next" and 1 or -1), #pages))
        if page ~= tonumber(v.page) then
            v.page = page
            local facing = meta_of(x, y, z)
            engine.set_block_meta(x, y, z, "lectern_pulse", facing)
            keep(x, y, z, v)
            pulses[x .. "," .. y .. "," .. z] = { x, y, z, 0.1 }
            if mcl.redstone_update then mcl.redstone_update(x, y, z) end
            mcl.sound("mcl_book_page_turn", { x + 0.5, y + 1, z + 0.5 }, 0.8)
        end
    end
    if what == "use" and mcl.stat then mcl.stat(who, "lectern") end
    show_to(who, x, y, z)
end
local reading          -- what this player's game has open
function mcl.game_cmd.lectern_show(x, y, z, title, author, page, total, text)
    reading = { x = x, y = y, z = z, title = title, author = author, page = page, total = total, text = text }
    if not mcl.window_open("lectern") then mcl.open_window("lectern") end
end
local BUTTONS = { { "<", 20, 176, 24, "back" }, { "Take Book", 52, 176, 74, "take" }, { ">", 134, 176, 24, "next" } }
local function frame(W, H)
    local k = max(1, floor(min(W / 210, H / 220)))
    return floor((W - 178 * k) / 2), floor((H - 200 * k) / 2), k
end
local sw, sh = 1280, 720
mcl.register_window("lectern", {
    title = "Lectern", tx = 8, ty = 6, h = 166, inv_y = 84,
    render = function(W, H)
        sw, sh = W, H
        if not reading then return end
        local x, y, k = frame(W, H)
        ui.draw_rect(x, y, 178 * k, 200 * k, 0.9, 0.86, 0.74, 1)
        ui.draw_rect(x, y, 178 * k, 16 * k, 0.45, 0.3, 0.18, 1)
        local scale = 8 * k / max(0.01, ui.text_height(1))
        ui.draw_text(reading.title ~= "" and reading.title or "Book", x + 8 * k, y + 12 * k, scale, 1, 0.95, 0.85)
        ui.draw_text("Page " .. reading.page .. " of " .. reading.total, x + 100 * k, y + 27 * k, scale * 0.8, 0.3, 0.25, 0.2)
        local line, row = "", 0
        local function put() ui.draw_text(line, x + 10 * k, y + (44 + row * 10) * k, scale, 0.1, 0.08, 0.05) row = row + 1 line = "" end
        for chunk in (reading.text .. "\n"):gmatch("([^\n]*)\n") do
            for word in chunk:gmatch("%S+") do
                local try = line == "" and word or line .. " " .. word
                if ui.text_width(try, scale) > 158 * k and line ~= "" then put() line = word else line = try end
                if row > 12 then break end
            end
            if row <= 12 then put() end
        end
        for _, b in ipairs(BUTTONS) do
            ui.draw_rect(x + b[2] * k, y + b[3] * k, b[4] * k, 16 * k, 0.45, 0.42, 0.4, 1)
            ui.draw_text(b[1], x + (b[2] + b[4] / 2) * k - ui.text_width(b[1], scale) / 2, y + (b[3] + 12) * k, scale, 1, 1, 1)
        end
    end,
    click = function(mx, my)
        if not reading then return true end
        local x, y, k = frame(sw, sh)
        for _, b in ipairs(BUTTONS) do
            if hit(mx, my, x, y, k, b[2], b[3], b[4], 16) then
                mcl.ask_world("lectern", reading.x, reading.y, reading.z, b[5])
                if b[5] == "take" then mcl.close_screen() end
            end
        end
        return true
    end,
    closed = function() reading = nil end,
})
local WOOD_SLABS = SLABS
for _, s in ipairs(WOOD_SLABS) do mcl.shaped("lectern", 1, { "sss", " b ", " s " }, { s = s, b = "bookshelf" }) end
for _, name in ipairs({ "lectern", "lectern_book", "lectern_pulse" }) do
    engine.register_block(name, 1, 1, 1, "mcl_lectern_sides.png", nil, { description = "Lectern", model = "models/mcl_lectern.json",
        rotation = "facing", hardness = 2.5, tool = "axe", transparent = true, drops = "lectern", pick = "lectern",
        in_creative = name == "lectern", selection_box = { 0, 0, 0, 1, 1, 1 }, collision_box = true, waterloggable = false })
    job(name, "librarian")
end
mcl.redstone_source("lectern_book", false)
mcl.redstone_source("lectern_pulse", true)
local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if LECTERNS[block] and not sneaking then
        if not repeat_click then
            local name, _, meta = hotbar.get_slot(hotbar.get_active_slot())
            if block == "lectern" then
                if name == "written_book" or name == "writable_book" then mcl.ask_world("lectern", x, y, z, "use", name, meta or "") end
            else mcl.ask_world("lectern", x, y, z, "open") end
            engine.swing_hand()
        end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end
local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, ...)
    if (block == "lectern_book" or block == "lectern_pulse") and mcl.authority() then
        local v = kept(x, y, z)
        if v.book then engine.drop_item(v.book .. "|" .. (v.meta or ""), 1, x + 0.5, y + 1, z + 0.5) end
        keep(x, y, z, nil)
    end
    if previous_broken then return previous_broken(x, y, z, block, ...) end
end
listed[#listed + 1] = "lectern"

-- ---- composter: scraps in, bone meal out ----
local CHANCE = {}
local function worth(chance, names) for n in names:gmatch("%S+") do CHANCE[n] = chance end end
worth(0.3, "wheat_seeds pumpkin_seeds melon_seeds beetroot_seeds leaves birch_leaves spruce_leaves jungle_leaves acacia_leaves "
    .. "dark_oak_leaves sapling birch_sapling spruce_sapling jungle_sapling acacia_sapling dark_oak_sapling kelp dried_kelp "
    .. "tall_grass seagrass sweet_berries")
worth(0.5, "cactus melon sugar_cane double_grass vine dried_kelp_block")
worth(0.65, "apple beetroot carrot cocoa_beans fern large_fern dandelion poppy blue_orchid allium azure_bluet red_tulip "
    .. "orange_tulip white_tulip pink_tulip oxeye_daisy cornflower lily_of_the_valley wither_rose sunflower lilac rose_bush peony "
    .. "mushroom_brown mushroom_red lily_pad wheat potato pumpkin carved_pumpkin melon_block sea_pickle")
worth(0.85, "bread baked_potato cookie hay_bale brown_mushroom_block red_mushroom_block mushroom_stem nether_wart_block")
worth(1.0, "cake pumpkin_pie")
worth(0.3, "nether_sprouts") worth(0.5, "weeping_vines twisting_vines")                                      -- (1.16)
worth(0.65, "crimson_fungus warped_fungus crimson_roots warped_roots shroomlight") worth(0.85, "warped_wart_block")
mcl.compostable = CHANCE
local function level_of(name)
    if name == "composter" then return 0 end
    return tonumber(name:match("^composter_(%d)$"))
end
local function set_level(x, y, z, l)
    engine.set_block(x, y, z, l == 0 and "composter" or "composter_" .. l)
    if mcl.redstone_update then mcl.redstone_update(x, y, z) end
end
-- one item into it; true when it was taken
function mcl.compost(x, y, z, item)
    local l = level_of(get(x, y, z))
    if not l or l >= 7 or not CHANCE[item] then return false end
    mcl.sound("default_dig_snappy", { x + 0.5, y + 0.8, z + 0.5 }, 0.6)
    if random() < CHANCE[item] or (l == 0) then
        set_level(x, y, z, l + 1)
        if l + 1 == 7 then mcl.composting[x .. "," .. y .. "," .. z] = { x, y, z, 1 } end
    end
    return true
end
mcl.composting = {}
function mcl.world_cmd.compost(who, x, y, z, item)
    local l = level_of(get(x, y, z))
    if not l or not near(who, x, y, z) then return end
    if l == 8 then
        set_level(x, y, z, 0)
        engine.drop_item("bone_meal", 1, x + 0.5, y + 1.1, z + 0.5)
    elseif mcl.compost(x, y, z, item) and not mcl.player_creative(who) then
        mcl.tell(who, "use_held", item)
    end
end
for l = 0, 8 do
    local name = l == 0 and "composter" or "composter_" .. l
    engine.register_block(name, 1, 1, 1, "mcl_composter_side.png", nil, { description = "Composter",
        model = "models/mcl_composter_" .. l .. ".json", hardness = 0.6, tool = "axe", transparent = true, cutout = true,
        drops = "composter", pick = "composter", in_creative = l == 0, waterloggable = false,
        selection_box = { 0, 0, 0, 1, 1, 1 }, collision_box = true })
    job(name, "farmer")
    mcl.analog_blocks[name] = function() return l end
end
for _, p in ipairs(PLANKS) do
    for _, f in ipairs({ "oak_fence", "birch_fence", "spruce_fence", "jungle_fence", "acacia_fence", "dark_oak_fence" }) do
        mcl.shaped("composter", 1, { "p p", "p p", "ppp" }, { p = p })
    end
end
furnaces.register_fuel("composter", 15)
listed[#listed + 1] = "composter"
local previous_click2 = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    local l = level_of(block)
    if l and not sneaking and (l == 8 or CHANCE[held]) then
        mcl.ask_world("compost", x, y, z, held or "")
        engine.swing_hand()
        return true
    end
    if previous_click2 then return previous_click2(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end
-- full: a moment later it is ready. A hopper above feeds it, one below empties it.
engine.register_abm({ label = "composters ripen", nodenames = { "composter_7" }, interval = 1, chance = 1,
    action = function(x, y, z) set_level(x, y, z, 8) end })
engine.register_abm({ label = "composters and hoppers", interval = 0.5, chance = 1,
    nodenames = { "composter", "composter_1", "composter_2", "composter_3", "composter_4", "composter_5", "composter_6", "composter_8" },
    action = function(x, y, z, name)
        if get(x, y - 1, z):find("^hopper") and level_of(name) == 8 then
            if containers.at(x, y - 1, z):add("main", "bone_meal", 1) == 0 then set_level(x, y, z, 0) end
        elseif get(x, y + 1, z) == "hopper_down" then
            local box = containers.at(x, y + 1, z)
            for _, s in ipairs(box:contents("main")) do
                if mcl.compost(x, y, z, s.item) then box:take_from_slot("main", s.slot, 1) return end
            end
        end
    end })

for _, p in ipairs({ "lectern", "lectern_book", "lectern_pulse" }) do
    mcl.analog_blocks[p] = function(x, y, z)
        local v = kept(x, y, z)
        if not v.book then return 0 end
        local _, _, pages = mcl.read_book(v.meta or "")
        return #pages < 2 and 15 or 1 + floor(((tonumber(v.page) or 1) - 1) / (#pages - 1) * 14)
    end
end
local previous_update = on_update
function on_update(dt, ...)
    if mcl.playing() and mcl.authority() then
        for k, p in pairs(pulses) do
            p[4] = p[4] - dt
            if p[4] <= 0 then
                pulses[k] = nil
                if get(p[1], p[2], p[3]) == "lectern_pulse" then
                    local v = kept(p[1], p[2], p[3])
                    engine.set_block_meta(p[1], p[2], p[3], "lectern_book", meta_of(p[1], p[2], p[3]))
                    keep(p[1], p[2], p[3], v)
                    if mcl.redstone_update then mcl.redstone_update(p[1], p[2], p[3]) end
                end
            end
        end
    end
    if previous_update then return previous_update(dt, ...) end
end

registry.on_mods_loaded(function() mcl.creative_add("Functional Blocks", listed) end)

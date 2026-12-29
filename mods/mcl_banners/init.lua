-- 1.8: banners. A banner stands on the ground (turned one of 16 ways) or hangs on a wall. Its block keeps the colour
-- and the layers of pattern; a creature of its own shows them, as with an item frame. The cloth's picture is made of
-- the pattern pictures, each in its dye's colour ("base.png#rrggbb+stripe.png#rrggbb").
-- A banner stack's data: p = two digits for the pattern and two for the colour, for each layer.
local furnaces = require("furnaces")
local PATTERNS = { "base", "stripe_bottom", "stripe_top", "stripe_left", "stripe_right", "stripe_center", "stripe_middle", "stripe_downright", "stripe_downleft", "small_stripes", "cross", "straight_cross", "triangle_bottom", "triangle_top", "triangles_bottom", "triangles_top", "diagonal_left", "diagonal_up_right", "diagonal_up_left", "diagonal_right", "circle", "rhombus", "half_vertical", "half_horizontal", "half_vertical_right", "half_horizontal_bottom", "square_bottom_left", "square_bottom_right", "square_top_left", "square_top_right", "gradient", "gradient_up", "border", "bricks", "curly_border", "creeper", "skull", "flower" }
local HEX = { white = "f9fffe", orange = "f9801d", magenta = "c74ebd", light_blue = "3ab3da", yellow = "fed83d", lime = "80c71f", pink = "f38baa", gray = "474f52", light_gray = "9d9d97", cyan = "169c9c", purple = "8932b8", blue = "3c44aa", brown = "835432", green = "5e7c16", red = "b02e26", black = "1d1d21" }
local MAX_LAYERS = 6

local number, colour_number = {}, {}
for i, p in ipairs(PATTERNS) do number[p] = i end
for i, c in ipairs(mcl.colours) do colour_number[c] = i end

local names = {}
for _, c in ipairs(mcl.colours) do
    local words = c:gsub("_", " "):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end)
    local item = "banner_" .. c
    mcl.item(item, words .. " Banner", "mcl_" .. item .. ".png")
    mcl.stack_size[item] = 16
    mcl.shaped(item, 1, { "www", "www", " s " }, { w = "wool_" .. c, s = "stick" })
    furnaces.register_fuel(item, 15)
    names[#names + 1] = item
end
registry.on_mods_loaded(function() mcl.creative_add("Colored Blocks", names) end)

local function layers_of(meta) return meta and meta ~= "" and tools.read_data(meta).p or "" end

-- ---- patterns, made on the crafting grid ----
-- where the dye goes (cells 1..9, read like a page); the banner goes in any other cell
local SHAPE = {
    stripe_bottom = "789", stripe_top = "123", stripe_left = "147", stripe_right = "369", stripe_center = "258",
    stripe_middle = "456", stripe_downright = "159", stripe_downleft = "357", small_stripes = "1346", cross = "13579",
    straight_cross = "24568", triangle_bottom = "579", triangle_top = "135", triangles_bottom = "468",
    triangles_top = "246", diagonal_left = "124", diagonal_up_right = "689", diagonal_up_left = "478",
    diagonal_right = "236", circle = "5", rhombus = "2468", half_vertical = "124578", half_horizontal = "123456",
    half_vertical_right = "235689", half_horizontal_bottom = "456789", square_bottom_left = "7",
    square_bottom_right = "9", square_top_left = "1", square_top_right = "3", gradient = "1358",
    gradient_up = "2579", border = "12346789",
}
local by_shape = {}
for p, s in pairs(SHAPE) do by_shape[s] = p end
-- and the patterns that take a thing as well (black without a dye)
local THING = { bricks = "bricks", vine = "curly_border", creeper_head = "creeper",
                wither_skeleton_skull = "skull",
                oxeye_daisy = "flower" }

mcl.special_recipes[#mcl.special_recipes + 1] = function(grid, size, metas)
    local banner, banner_meta, second, second_meta, dye, thing, others = nil, "", nil, "", nil, nil, 0
    local cells = {}
    for i = 1, size * size do
        local n = grid[i]
        if n ~= "" then
            local c = n:match("^banner_(.+)$")
            local d = n:match("^(.+)_dye$")
            if c and colour_number[c] then
                if banner then second, second_meta = n, metas[i] or "" else banner, banner_meta = n, metas[i] or "" end
            elseif d and colour_number[d] then
                if dye and dye ~= d then return end
                dye = d
                -- where it is, on a three by three page
                cells[#cells + 1] = tostring((math.floor((i - 1) / size)) * 3 + (i - 1) % size + 1)
            elseif THING[n] and not thing then thing = THING[n]
            else others = others + 1 end
        end
    end
    if not banner or others > 0 then return end
    if second then                                   -- a copy: a patterned one and a blank one of the same colour
        if dye or thing or second ~= banner then return end
        local a, b = layers_of(banner_meta), layers_of(second_meta)
        if (a == "") == (b == "") then return end
        return banner, 2, a ~= "" and banner_meta or second_meta
    end
    if not dye then return end                       -- (1.11: the thing patterns need one too)
    if mcl.loom_patterns then return end             -- (1.14: patterns are woven on the loom now)
    local pattern = thing
    if not thing then
        table.sort(cells)
        pattern = by_shape[table.concat(cells)]
    end
    if not pattern then return end
    local old = layers_of(banner_meta)
    if #old >= MAX_LAYERS * 4 then return end
    local layer = string.format("%02d%02d", number[pattern], colour_number[dye or "black"])
    return banner, 1, tools.with_data(banner_meta, "p", old .. layer)
end

-- ---- 1.14: the loom ----
for _, p in ipairs({ "globe", "thing", "snout" }) do number[p] = #PATTERNS + 1; PATTERNS[#PATTERNS + 1] = p end
mcl.loom_patterns = {}
for _, p in ipairs(PATTERNS) do
    if p ~= "base" and p ~= "creeper" and p ~= "skull" and p ~= "flower" and p ~= "globe" and p ~= "thing" and p ~= "snout" then
        mcl.loom_patterns[#mcl.loom_patterns + 1] = p
    end
end
mcl.banner_pattern_items = {}            -- item -> the pattern it lets the loom weave (the item is kept)
for p, words in pairs({ creeper = "Creeper Charge", skull = "Skull Charge", flower = "Flower Charge", globe = "Globe", thing = "Thing", snout = "Snout" }) do
    local item = p .. "_banner_pattern"
    mcl.item(item, words .. " Banner Pattern", "mcl_" .. item .. ".png")
    mcl.stack_size[item] = 1
    mcl.banner_pattern_items[item] = p
end
for item, from in pairs({ creeper = "creeper_head", skull = "wither_skeleton_skull", flower = "oxeye_daisy", thing = "enchanted_golden_apple" }) do
    mcl.shapeless(item .. "_banner_pattern", 1, { "paper", from })
end
registry.on_mods_loaded(function()
    mcl.creative_add("Ingredients", { "creeper_banner_pattern", "skull_banner_pattern", "flower_banner_pattern", "globe_banner_pattern", "thing_banner_pattern", "snout_banner_pattern" })
end)
-- a banner's data with one more layer (nil: it has all it can take)
function mcl.banner_add(meta, pattern, colour)
    local old = layers_of(meta)
    if #old >= MAX_LAYERS * 4 or not number[pattern] or not colour_number[colour] then return nil end
    return tools.with_data(meta or "", "p", old .. string.format("%02d%02d", number[pattern], colour_number[colour]))
end

-- the cloth's picture
local function picture(colour, p)
    local parts = { "mcl_banner_wood.png", "mcl_bp_base.png#" .. (HEX[colour] or HEX.white) }
    for pat, col in (p or ""):gmatch("(%d%d)(%d%d)") do
        local name, c = PATTERNS[tonumber(pat)], mcl.colours[tonumber(col)]
        if name and c then parts[#parts + 1] = "mcl_bp_" .. name .. ".png#" .. HEX[c] end
    end
    return table.concat(parts, "+")
end

-- ---- on shields (1.9) ----
-- a plain shield and a banner on the grid: the shield takes the banner's colour and patterns (the banner is used up).
-- d.look is the picture its model wears: the shield, then the banner's colour and each layer over its front.
local function shield_look(colour, p)
    local parts = { "mcl_shield_model.png", "mcl_sp1.png#" .. (HEX[colour] or HEX.white) }
    for pat, col in (p or ""):gmatch("(%d%d)(%d%d)") do
        local n, c = tonumber(pat), mcl.colours[tonumber(col)]
        if PATTERNS[n] and c then parts[#parts + 1] = "mcl_sp" .. n .. ".png#" .. HEX[c] end
    end
    return table.concat(parts, "+")
end
mcl.special_recipes[#mcl.special_recipes + 1] = function(grid, size, metas)
    local shield_meta, colour, banner_meta, others = nil, nil, "", 0
    for i = 1, size * size do
        local n = grid[i]
        if n ~= "" then
            local c = n:match("^banner_(.+)$")
            if n == "shield" and not shield_meta then shield_meta = metas[i] or ""
            elseif c and colour_number[c] and not colour then colour, banner_meta = c, metas[i] or ""
            else others = others + 1 end
        end
    end
    if not shield_meta or not colour or others > 0 then return end
    if tools.read_data(shield_meta).look then return end            -- (it has a design already)
    local out = tools.with_data(shield_meta, "look", shield_look(colour, layers_of(banner_meta)))
    return "shield", 1, out
end

-- ---- in the world ----
local BEHIND = { [0] = { 0, 1 }, [1] = { -1, 0 }, [2] = { 0, -1 }, [3] = { 1, 0 } }
for _, b in ipairs({ "banner", "wall_banner" }) do
    engine.register_block(b, 1, 1, 1, "mcl_barrier_block.png", nil, {
        description = "Banner", walkable = false, transparent = true, cutout = true, hardness = 1, tool = "axe",
        drops = "", in_creative = false, waterloggable = false,
        selection_box = b == "banner" and { 0.25, 0, 0.25, 0.75, 1, 0.75 } or { 0, 0, 0.8125, 1, 1, 1 },
        rotation = b == "wall_banner" and "facing" or nil,
    })
end
entities.register("mcl:banner_cloth", {
    hitbox = { 0.1, 0.1 }, health = 1, model = "mcl_banner.geo.json", texture = "mcl_banner_wood.png", scale = 0.66,
    despawn = true, gravity = false, collides = false, solid = false, knockback = false, drops = {},
    on_punch = function() return true end,
})

local shown = {}            -- "x,y,z" -> { e = the cloth, c = colour, p = layers }
local function key(x, y, z) return x .. "," .. y .. "," .. z end
local function kept(x, y, z)
    local d = engine.get_block_data(x, y, z)
    local v = type(d) == "table" and d.values or {}
    return v.c or "white", v.p or "", tonumber(v.turn) or 0
end
local function hide(x, y, z)
    local k = key(x, y, z)
    if shown[k] and shown[k].e:is_alive() then shown[k].e:remove() end
    shown[k] = nil
end
local function show(x, y, z, block, meta)
    local c, p, turn = kept(x, y, z)
    local k = key(x, y, z)
    local s = shown[k]
    if s and s.e:is_alive() and s.c == c and s.p == p then return end
    hide(x, y, z)
    local wall = block == "wall_banner"
    local b = wall and BEHIND[(tonumber(meta) or 0) % 4]
    local e = entities.spawn("mcl:banner_cloth", x + 0.5 + (b and b[1] * 0.42 or 0), y + (wall and 0.0 or 0.0),
                             z + 0.5 + (b and b[2] * 0.42 or 0))
    if not e then return end
    e:set_model(wall and "mcl_wall_banner.geo.json" or "mcl_banner.geo.json", picture(c, p))
    e:set_yaw(wall and math.deg(math.atan(-b[2], -b[1])) or turn * 22.5)
    e.dodge_projectile = function() return true end
    shown[k] = { e = e, c = c, p = p }
end

for _, c in ipairs(mcl.colours) do
    local item = "banner_" .. c
    engine.register_item_use(item, function(pointed)
        local u, a = pointed.under, pointed.above
        if not u or pointed.repeat_click then return false end
        local _, _, meta = hotbar.get_slot(hotbar.get_active_slot())
        if u.name:match("^cauldron_%d$") and not pointed.sneaking then       -- washing takes the top layer off
            if layers_of(meta) ~= "" then
                local p = layers_of(meta):sub(1, -5)
                mcl.ask_world("wash_banner", u.x, u.y, u.z)
                hotbar.set_slot_meta(hotbar.get_active_slot(), tools.with_data(meta, "p", p ~= "" and p or nil))
            end
            return true
        end
        if engine.is_replaceable(u.x, u.y, u.z) then a, u = u, { x = u.x, y = u.y - 1, z = u.z } end   -- (1.9)
        if not a or not engine.is_replaceable(a.x, a.y, a.z) then return false end
        mcl.ask_world("banner", u.x, u.y, u.z, a.x, a.y, a.z, c, layers_of(meta), engine.get_player_look())
        engine.swing_hand()
        return true
    end)
end

function mcl.world_cmd.banner(who, ux, uy, uz, x, y, z, c, p, yaw)
    if not HEX[c] or type(p) ~= "string" or #p > MAX_LAYERS * 4 or p:find("%D")
       or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) or not engine.is_replaceable(x, y, z)
       or not engine.is_opaque(ux, uy, uz) then return end
    if y == uy + 1 and x == ux and z == uz then                      -- standing, looking back at whoever put it there
        engine.set_block(x, y, z, "banner")
        engine.set_block_data(x, y, z, { values = { c = c, p = p, turn = math.floor(((tonumber(yaw) or 0) + 180) / 22.5 + 0.5) % 16 } })
        show(x, y, z, "banner", 0)
    elseif y == uy then
        local f = ({ ["0,-1"] = 0, ["1,0"] = 1, ["0,1"] = 2, ["-1,0"] = 3 })[(x - ux) .. "," .. (z - uz)]
        if not f then return end
        engine.set_block_meta(x, y, z, "wall_banner", f)
        engine.set_block_data(x, y, z, { values = { c = c, p = p } })
        show(x, y, z, "wall_banner", f)
    else
        return
    end
    mcl.sound("default_place_node_hard", { x + 0.5, y + 0.5, z + 0.5 }, 0.6)
    if not mcl.player_creative(who) then mcl.tell(who, "use_held", "banner_" .. c) end
end

function mcl.world_cmd.wash_banner(who, x, y, z)
    local level = tonumber(engine.get_block_name(x, y, z):match("^cauldron_(%d)$"))
    if not level or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    engine.set_block(x, y, z, level > 1 and ("cauldron_" .. (level - 1)) or "cauldron")
end

local function come_down(x, y, z, give)
    local s = shown[key(x, y, z)]
    local c, p = kept(x, y, z)
    if s then c, p = s.c, s.p end
    hide(x, y, z)
    if give then
        local meta = p ~= "" and tools.with_data("", "p", p) or ""
        engine.drop_item(meta ~= "" and ("banner_" .. c .. "|" .. meta) or ("banner_" .. c), 1, x + 0.5, y + 0.3, z + 0.5)
    end
end

engine.register_abm({ label = "banners", nodenames = { "banner", "wall_banner" }, interval = 1, chance = 1,
    run_at_every_load = true,
    action = function(x, y, z, name, meta)
        local held
        if name == "banner" then held = engine.is_opaque(x, y - 1, z)
        else
            local b = BEHIND[(tonumber(meta) or 0) % 4]
            held = engine.is_opaque(x + b[1], y, z + b[2])
        end
        if not held then
            come_down(x, y, z, true)
            engine.set_block(x, y, z, "air")
            return
        end
        show(x, y, z, name, meta)
    end })

local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    if (block == "banner" or block == "wall_banner") and mcl.authority() then
        come_down(x, y, z, not mcl.player_creative(player))
    end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end

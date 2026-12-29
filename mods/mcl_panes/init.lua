-- Glass panes, iron bars and fence gates (Beta 1.8).
local furnaces = require("furnaces")

-- ---- panes: a thin post that reaches out to panes, bars, glass and solid blocks ----
local function face(tex, u0, v0, u1, v1) return { texture = tex, uv = { u0, v0, u1, v1 } } end

local function pane(name, side, edge, props)
    local textures = { s = side, e = edge }
    local centers = {}
    for mask = 0, 15 do                 -- (1 north, 2 east, 4 south, 8 west: a joined side's face of the post is left out)
        local faces = { up = face("#e", 7, 7, 9, 9), down = face("#e", 7, 7, 9, 9) }
        for bit, dir in ipairs({ "north", "east", "south", "west" }) do
            if mask & (1 << (bit - 1)) == 0 then faces[dir] = face("#s", 7, 0, 9, 16) end
        end
        centers[mask] = { textures = textures, elements = { { from = { 7, 0, 7 }, to = { 9, 16, 9 }, faces = faces } } }
    end
    local arm = { textures = textures, elements = { { from = { 7, 0, 0 }, to = { 9, 16, 7 }, faces = {
            east = face("#s", 9, 0, 16, 16), west = face("#s", 0, 0, 7, 16),
            up = face("#e", 7, 0, 9, 7), down = face("#e", 7, 0, 9, 7) } } } }
    local def = {
        connect_center_models = centers, model = centers[0],
        -- the four sides are listed one by one: a plain connect_model would also grow arms up and down
        connect_models = { north = arm, east = arm, south = arm, west = arm },
        item_model = { textures = textures, elements = { { from = { 0, 0, 7 }, to = { 16, 16, 9 }, faces = {
            north = face("#s", 0, 0, 16, 16), south = face("#s", 0, 0, 16, 16),
            east = face("#e", 7, 0, 9, 16), west = face("#e", 7, 0, 9, 16),       -- (its sides: the pane's edge)
            up = face("#e", 7, 7, 9, 9), down = face("#e", 7, 7, 9, 9) } } } },
        connects_to = { "solid", "pane" }, joins = "pane", transparent = true, cutout = true, waterloggable = false,
        connect_hide_between = true,        -- no faces between one pane and the one on top of it
        selection_box = { 0.4375, 0, 0.4375, 0.5625, 1, 0.5625 }, collision_box = true,
    }
    for k, v in pairs(props) do def[k] = v end
    engine.register_block(name, 1, 1, 1, side .. ".png", nil, def)
end

mcl.pane = pane                     -- (1.7: stained glass panes are made the same way)
pane("glass_pane", "mcl_glass", "mcl_glass_pane_top", { description = "Glass Pane", hardness = 0.3, drops = "" })
pane("iron_bars", "mcl_iron_bars", "mcl_iron_bars",
    { description = "Iron Bars", hardness = 5, tool = "pickaxe", needs_tool = true })
engine.override_block("glass", { joins = "pane" })
mcl.shaped("glass_pane", 16, { "ggg", "ggg" }, { g = "glass" })
mcl.shaped("iron_bars", 16, { "iii", "iii" }, { i = "iron_ingot" })

-- ---- fence gates ----
-- meta = which way the gate is turned (0 and 2 span east-west, 1 and 3 north-south); open, the leaves swing
-- towards -z / +x / +z / -x for meta 0 / 1 / 2 / 3, so opening picks the one away from you.
local GATES = {}
local function box(x0, y0, z0, x1, y1, z1)
    local f = {}
    for dir, uv in pairs({ north = { x0, 16 - y1, x1, 16 - y0 }, south = { x0, 16 - y1, x1, 16 - y0 },
                           east = { z0, 16 - y1, z1, 16 - y0 }, west = { z0, 16 - y1, z1, 16 - y0 },
                           up = { x0, z0, x1, z1 }, down = { x0, z0, x1, z1 } }) do
        f[dir] = { texture = "#w", uv = uv }
    end
    return { from = { x0, y0, z0 }, to = { x1, y1, z1 }, faces = f }
end
local CLOSED = { box(0, 5, 7, 2, 16, 9), box(14, 5, 7, 16, 16, 9),            -- the end posts
                 box(6, 6, 7, 10, 15, 9), box(2, 6, 7, 6, 9, 9), box(10, 6, 7, 14, 9, 9),
                 box(2, 12, 7, 6, 15, 9), box(10, 12, 7, 14, 15, 9) }
local OPEN = { box(0, 5, 7, 2, 16, 9), box(14, 5, 7, 16, 16, 9) }
for _, x in ipairs({ 0, 14 }) do                                              -- each leaf, swung back from its post
    for _, e in ipairs({ box(x, 6, 1, x + 2, 15, 3), box(x, 6, 3, x + 2, 9, 7), box(x, 12, 3, x + 2, 15, 7) }) do
        OPEN[#OPEN + 1] = e
    end
end

-- in the inventory a gate is turned the same way as a fence (which runs north to south there)
local ITEM = {}
for _, e in ipairs(CLOSED) do
    local f, t = e.from, e.to
    ITEM[#ITEM + 1] = box(f[3], f[2], f[1], t[3], t[2], t[1])
end

local function gate(name, planks, description)
    for _, open in ipairs({ false, true }) do
        local block = name .. (open and "_open" or "")
        GATES[block] = { name = name, open = open }
        engine.register_block(block, 1, 1, 1, "mcl_" .. planks .. ".png", nil, {
            description = description, hardness = 2, tool = "axe", groups = { wood = 1 }, drops = name, pick = name,
            in_creative = not open, joins = "fence", transparent = true, waterloggable = false, rotation = "facing",
            model = { textures = { w = "mcl_" .. planks }, elements = open and OPEN or CLOSED },
            item_model = { textures = { w = "mcl_" .. planks }, elements = ITEM }, joins_sides_only = true,
            selection_box = { 0, 0, 0.4375, 1, 1, 0.5625 }, walkable = not open,
            collision_box = not open, collision_height = not open and 1.5 or nil,
        })
    end
    mcl.shaped(name, 1, { "sps", "sps" }, { p = planks, s = "stick" })
    if not (name:find("crimson") or name:find("warped")) then furnaces.register_fuel(name, 15) end      -- (1.16: Nether wood is no fuel)
end
gate("oak_fence_gate", "planks", "Oak Fence Gate")
gate("birch_fence_gate", "birch_planks", "Birch Fence Gate")
gate("spruce_fence_gate", "spruce_planks", "Spruce Fence Gate")
-- (1.8)
gate("jungle_fence_gate", "jungle_planks", "Jungle Fence Gate")
gate("acacia_fence_gate", "acacia_planks", "Acacia Fence Gate")
gate("dark_oak_fence_gate", "dark_oak_planks", "Dark Oak Fence Gate")
-- (1.16)
gate("crimson_fence_gate", "crimson_planks", "Crimson Fence Gate")
gate("warped_fence_gate", "warped_planks", "Warped Fence Gate")

local function turn(x, y, z) return (tonumber(engine.get_metadata(x, y, z)) or 0) % 4 end

local function set_open(x, y, z, open, meta)
    local t = GATES[engine.get_block_name(x, y, z)]
    if not t or t.open == open then return end
    engine.set_block_meta(x, y, z, t.name .. (open and "_open" or ""), meta or turn(x, y, z))
    mcl.sound(open and "doors_fencegate_open" or "doors_fencegate_close", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
end

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    local t = GATES[block]
    if t and not sneaking then
        if not repeat_click then
            local meta = turn(x, y, z)
            if not t.open then                          -- swing away from whoever is opening it
                local px, _, pz = engine.get_player_position()
                if meta % 2 == 0 then meta = pz > z + 0.5 and 0 or 2 else meta = px < x + 0.5 and 1 or 3 end
            end
            set_open(x, y, z, not t.open, meta)
        end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

local previous_placed = on_block_placed
function on_block_placed(x, y, z, block, player, ...)
    if GATES[block] then                                -- it is turned across the way you're looking
        local yaw = math.rad(mcl.mine(player) and engine.get_player_look()
            or (engine.player_input(player) or {}).yaw or 0)
        local across = math.abs(math.cos(yaw)) > math.abs(math.sin(yaw))
        engine.set_block_meta(x, y, z, block, across and 1 or 0)
    end
    if previous_placed then return previous_placed(x, y, z, block, player, ...) end
end

local was = {}                                          -- redstone: it follows the power when that changes
for name in pairs(GATES) do
    mcl.redstone_watch[name] = function(x, y, z)
        local key, on = x .. "," .. y .. "," .. z, mcl.redstone_powered(x, y, z)
        if on ~= (was[key] or false) then
            was[key] = on or nil
            set_open(x, y, z, on)
        end
    end
end

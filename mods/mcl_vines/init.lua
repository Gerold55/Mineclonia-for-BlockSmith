-- Vines and huge mushrooms (Beta 1.8).

-- ---- vines: they hang on a block or on the vine above, can be climbed, and creep downwards ----
-- meta = the way it faces (0 north, 1 east, 2 south, 3 west); what it hangs on is behind it.
local flat = { textures = { v = "mcl_vine" }, elements = { { from = { 0, 0, 15 }, to = { 16, 16, 15 }, faces = {
    north = { texture = "#v", uv = { 0, 0, 16, 16 } }, south = { texture = "#v", uv = { 0, 0, 16, 16 } } } } } }
engine.register_block("vine", 1, 1, 1, "mcl_vine.png", nil, {
    description = "Vines", model = flat, rotation = "facing", walkable = false, hardness = 0.2, tool = "shears",
    drops = "", transparent = true, cutout = true, waterloggable = false, selection_box = { 0, 0, 0.8125, 1, 1, 1 },
})

local BEHIND = { [0] = { 0, 1 }, [1] = { -1, 0 }, [2] = { 0, -1 }, [3] = { 1, 0 } }
local function turn(x, y, z) return (tonumber(engine.get_metadata(x, y, z)) or 0) % 4 end
local function holds(x, y, z, facing)
    local bx, bz = x + BEHIND[facing][1], z + BEHIND[facing][2]
    return engine.is_opaque(bx, y, bz) or engine.get_block_name(bx, y, bz):find("leaves", 1, true) ~= nil
end
local function hangs(x, y, z, facing)
    return holds(x, y, z, facing) or (engine.get_block_name(x, y + 1, z) == "vine" and turn(x, y + 1, z) == facing)
end

engine.register_abm({ label = "vines need something to hang on", nodenames = { "vine" }, interval = 1, chance = 1,
    action = function(x, y, z)
        if not hangs(x, y, z, turn(x, y, z)) then engine.set_block(x, y, z, "air") end
    end })
engine.register_random_tick({ label = "vines grow down", nodenames = { "vine" }, action = function(x, y, z)
    if math.random() < 0.25 and engine.get_block_name(x, y - 1, z) == "air" then
        engine.set_block_meta(x, y - 1, z, "vine", turn(x, y, z))
    end
end })

local previous_placed = on_block_placed
function on_block_placed(x, y, z, block, player, ...)
    if block == "vine" then
        local look = mcl.mine(player) and engine.get_player_look() or (engine.player_input(player) or {}).yaw or 0
        local yaw = math.rad(look)
        local dx, dz = math.cos(yaw), math.sin(yaw)
        local first = math.abs(dx) > math.abs(dz) and (dx > 0 and 3 or 1) or (dz > 0 and 0 or 2)
        local facing = hangs(x, y, z, first) and first
        for f = 0, 3 do if not facing and hangs(x, y, z, f) then facing = f end end
        if facing then engine.set_block_meta(x, y, z, "vine", facing)
        else
            engine.set_block(x, y, z, "air")
            if not mcl.player_creative(player) then mcl.tell(player, "give", "vine", 1) end
        end
    end
    if previous_placed then return previous_placed(x, y, z, block, player, ...) end
end

local previous_broken = on_block_broken               -- only shears bring a vine away with you
function on_block_broken(x, y, z, block, meta, player, ...)
    if block == "vine" and mcl.authority() and not mcl.player_creative(player) and mcl.holds_shears(player) then
        engine.drop_item("vine", 1, x + 0.5, y + 0.3, z + 0.5)
        mcl.sound("mcl_tools_shears_cut", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
        mcl.tell(player, "shear_wear")
    end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end

mcl.shapeless("mossy_cobble", 1, { "cobble", "vine" })
mcl.shapeless("mossy_stone_bricks", 1, { "stone_bricks", "vine" })

-- ---- huge mushrooms: the shape is in mcl_mapgen (the world grows them too) ----
local function cap(name, label, drop)
    engine.register_block(name, 1, 1, 1, "mcl_" .. name .. ".png", nil, {
        description = label, hardness = 0.2, tool = "axe", drops = "", pick = drop,      -- (1.3) pick block gives the mushroom
        textures = { top = "mcl_" .. name .. ".png", bottom = "mcl_mushroom_inside.png", sides = "mcl_" .. name .. ".png" } })
    loot.set("block:" .. name, { { drop, 1, 2, chance = 0.2 } })
end
cap("brown_mushroom_block", "Brown Mushroom Block", "mushroom_brown")
cap("red_mushroom_block", "Red Mushroom Block", "mushroom_red")
engine.register_block("mushroom_stem", 1, 1, 1, "mcl_mushroom_stem.png", nil, {
    description = "Mushroom Stem", hardness = 0.2, tool = "axe", drops = "" })

-- bone meal on a small mushroom grows the huge one, if there is room
function mcl.grow_huge_mushroom(x, y, z, name)
    local kind = name == "mushroom_red" and "red" or "brown"
    local height, cells, room = (4 + math.random(0, 2)) * (math.random(12) == 1 and 2 or 1), {}, true      -- (1.10: tall now and then)
    huge_mushroom_shape(x, y - 1, z, kind, height, function(px, py, pz, block)
        cells[#cells + 1] = { px, py, pz, block }
        local at = engine.get_block_name(px, py, pz)
        if at ~= "air" and not at:find("leaves", 1, true) and not (px == x and py == y and pz == z) then room = false end
    end)
    if not room then return false end
    for _, c in ipairs(cells) do engine.set_block(c[1], c[2], c[3], c[4]) end
    return true
end

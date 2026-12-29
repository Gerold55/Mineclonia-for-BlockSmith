-- Paintings. Each is a set of thin blocks on a wall, so they are saved with the world like any block.
-- Use the painting on a wall: one of those that fit there is hung, its bottom left where you aimed.
-- Breaking any part takes the whole picture down.

local LIST = {
    { "alban", 1, 1 },
    { "aztec", 1, 1 },
    { "aztec2", 1, 1 },
    { "bomb", 1, 1 },
    { "kebab", 1, 1 },
    { "plant", 1, 1 },
    { "wasteland", 1, 1 },
    { "pool", 2, 1 },
    { "courbet", 2, 1 },
    { "sea", 2, 1 },
    { "sunset", 2, 1 },
    { "creebet", 2, 1 },
    { "wanderer", 1, 2 },
    { "graham", 1, 2 },
    { "match", 2, 2 },
    { "bust", 2, 2 },
    { "stage", 2, 2 },
    { "void", 2, 2 },
    { "skull_and_roses", 2, 2 },
    { "fighters", 4, 2 },
    { "skeleton", 4, 3 },
    { "donkey_kong", 4, 3 },
    { "pointer", 4, 4 },
    { "pigscene", 4, 4 },
    { "burning_skull", 4, 4 },
    { "wither", 2, 2 },
}

mcl.item("painting", "Painting")
for _, c in ipairs({ "white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray",
                     "light_gray", "cyan", "purple", "blue", "brown", "green", "red", "black" }) do
    mcl.shaped("painting", 1, { "sss", "sws", "sss" }, { s = "stick", w = "wool_" .. c })
end

local cells = {}       -- block name -> { picture, i, j }
local function cell(p, i, j) return "painting_" .. p[1] .. "_" .. i .. "_" .. j end
for _, p in ipairs(LIST) do
    for i = 0, p[2] - 1 do
        for j = 0, p[3] - 1 do
            local name = cell(p, i, j)
            cells[name] = { p = p, i = i, j = j }
            engine.register_block(name, 1, 1, 1, "mcl_painting_edge.png", nil, {
                description = "Painting", model = "models/mcl_painting_" .. p[1] .. "_" .. i .. "_" .. j .. ".json",
                rotation = "facing", walkable = false, transparent = true, cutout = true, hardness = 0,
                drops = "", pick = "painting", in_creative = false, waterloggable = false,
            })
        end
    end
end

-- the four walls: which way the picture looks (the block's facing), and which way is "right" to someone looking at it
local WALLS = {
    ["0,-1"] = { facing = 0, right = { -1, 0 } },   -- looks north
    ["1,0"]  = { facing = 1, right = { 0, -1 } },   -- east
    ["0,1"]  = { facing = 2, right = { 1, 0 } },    -- south
    ["-1,0"] = { facing = 3, right = { 0, 1 } },    -- west
}

local function fits(p, x, y, z, nx, nz, r)
    for i = 0, p[2] - 1 do
        for j = 0, p[3] - 1 do
            local cx, cz = x + r[1] * i, z + r[2] * i
            if engine.get_block_name(cx, y + j, cz) ~= "air" or not engine.is_opaque(cx - nx, y + j, cz - nz) then
                return false
            end
        end
    end
    return true
end

engine.register_item_use("painting", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click then return false end
    local nx, nz = a.x - u.x, a.z - u.z
    local wall = a.y == u.y and WALLS[nx .. "," .. nz]
    if not wall then return false end
    local choices, biggest = {}, 0
    for _, p in ipairs(LIST) do
        if fits(p, a.x, a.y, a.z, nx, nz, wall.right) then
            choices[#choices + 1] = p
            biggest = math.max(biggest, p[2] * p[3])
        end
    end
    if #choices == 0 then return false end
    -- (1.12) the largest that fits, one of them if several are as large
    local good = {}
    for _, p in ipairs(choices) do if p[2] * p[3] >= biggest then good[#good + 1] = p end end
    local p = good[math.random(#good)]
    for i = 0, p[2] - 1 do
        for j = 0, p[3] - 1 do
            engine.set_block_meta(a.x + wall.right[1] * i, a.y + j, a.z + wall.right[2] * i, cell(p, i, j), wall.facing)
        end
    end
    engine.swing_hand()
    mcl.sound("mcl_made_painting_place", { a.x + 0.5, a.y + 0.5, a.z + 0.5 }, 0.8)
    if not engine.is_creative() then
        local slot = hotbar.get_active_slot()
        local name, count = hotbar.get_slot(slot)
        if count > 1 then hotbar.set_slot(slot, name, count - 1) else hotbar.set_slot(slot, "air", 0) end
    end
    return true
end)

-- take down the painting that cell (x, y, z) belongs to; "facing" is that cell's
local function take_down(x, y, z, name, facing, player)
    local c = cells[name]
    local wall
    for _, w in pairs(WALLS) do if w.facing == facing % 4 then wall = w end end
    local ox, oz, oy = x - wall.right[1] * c.i, z - wall.right[2] * c.i, y - c.j
    for i = 0, c.p[2] - 1 do
        for j = 0, c.p[3] - 1 do
            local cx, cy, cz = ox + wall.right[1] * i, oy + j, oz + wall.right[2] * i
            if engine.get_block_name(cx, cy, cz) == cell(c.p, i, j) then engine.set_block(cx, cy, cz, "air") end
        end
    end
    mcl.sound("mcl_made_painting_break", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
    if not mcl.player_creative(player) then engine.drop_item("painting", 1, x + 0.5, y + 0.3, z + 0.5) end
end

local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    if mcl.authority() and cells[block] then take_down(x, y, z, block, tonumber(meta) or 0, player) end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end

-- the wall behind it went: the painting comes down
local names = {}
for n in pairs(cells) do names[#names + 1] = n end
engine.register_abm({ label = "paintings need their wall", nodenames = names, interval = 1, chance = 1,
    action = function(x, y, z, name, meta)
        for k, w in pairs(WALLS) do
            if w.facing == (tonumber(meta) or 0) % 4 then
                local nx, nz = k:match("(-?%d+),(-?%d+)")
                if not engine.is_opaque(x - tonumber(nx), y, z - tonumber(nz)) then take_down(x, y, z, name, w.facing) end
            end
        end
    end })

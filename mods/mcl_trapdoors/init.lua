-- The trapdoor, as in Beta 1.6: a hatch in the lower or upper half of a block that swings up against one side.
-- Right-click it, or give it redstone. Metadata: which side it stands against when open (like a ladder's facing).
local floor = math.floor
local NAMES = {}        -- block name -> { half, open }

mcl.item("trapdoor", "Oak Trapdoor", "mcl_trapdoor.png")
mcl.shaped("trapdoor", 2, { "ppp", "ppp" }, { p = "planks" })

-- (1.8) an iron one too, which only redstone moves
mcl.item("iron_trapdoor", "Iron Trapdoor", "mcl_iron_trapdoor.png")
mcl.shaped("iron_trapdoor", 1, { "ii", "ii" }, { i = "iron_ingot" })
local function name_of(half, open, kind) return (kind or "trapdoor") .. "_" .. half .. (open and "_open" or "") end
local BOX = { bottom = { 0, 0, 0, 1, 0.1875, 1 }, top = { 0, 0.8125, 0, 1, 1, 1 } }
-- (1.13) a trapdoor for every wood
local KINDS, LABEL = { "trapdoor", "iron_trapdoor" }, { trapdoor = "Oak Trapdoor", iron_trapdoor = "Iron Trapdoor" }
for _, w in ipairs({ { "spruce", "Spruce" }, { "birch", "Birch" }, { "jungle", "Jungle" }, { "acacia", "Acacia" }, { "dark_oak", "Dark Oak" },
                     { "crimson", "Crimson" }, { "warped", "Warped" } }) do
    local kind = w[1] .. "_trapdoor"
    KINDS[#KINDS + 1], LABEL[kind] = kind, w[2] .. " Trapdoor"
    mcl.item(kind, LABEL[kind], "mcl_" .. kind .. ".png")
    mcl.shaped(kind, 2, { "ppp", "ppp" }, { p = w[1] .. "_planks" })
end
for _, kind in ipairs(KINDS) do
    local iron = kind == "iron_trapdoor"
    for _, half in ipairs({ "bottom", "top" }) do
        for _, open in ipairs({ false, true }) do
            local name = name_of(half, open, kind)
            NAMES[name] = { half = half, open = open, kind = kind, iron = iron }
            engine.register_block(name, 1, 1, 1, "mcl_" .. kind .. ".png", nil, {
                description = LABEL[kind],
                model = "models/mcl_" .. kind .. "_" .. (open and "open" or half) .. ".json",
                rotation = "facing", transparent = true, cutout = true, hardness = iron and 5 or 2,
                tool = iron and "pickaxe" or "axe", needs_tool = iron or nil, drops = kind, pick = kind,
                in_creative = false, waterloggable = false,
                selection_box = open and { 0, 0, 0.8125, 1, 1, 1 } or BOX[half], collision_box = true,
            })
        end
    end
end

local function facing(x, y, z) return (tonumber(engine.get_metadata(x, y, z)) or 0) % 4 end

-- open, and against the same wall as the ladder under it
function mcl.trapdoor_over_ladder(x, y, z)
    local t = NAMES[engine.get_block_name(x, y, z)]
    return t ~= nil and t.open and facing(x, y, z) == (engine.get_metadata(x, y - 1, z) & 3)
end

local function set_open(x, y, z, open)
    local t = NAMES[engine.get_block_name(x, y, z)]
    if not t or t.open == open then return end
    engine.set_block_meta(x, y, z, name_of(t.half, open, t.kind), facing(x, y, z))
    local sound = open and "doors_door_open" or "doors_door_close"
    if t.iron then sound = open and "doors_steel_door_open" or "doors_steel_door_close" end
    mcl.sound(sound, { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
    if mcl.redstone_update then mcl.redstone_update(x, y, z) end
end

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    local t = NAMES[block]
    if t and t.iron and not sneaking and held == "" then return true end       -- (only redstone opens it)
    if t and not t.iron and not sneaking then
        if not repeat_click then set_open(x, y, z, not t.open) end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

-- redstone: it follows the power when that changes
local was = {}
for name in pairs(NAMES) do
    mcl.redstone_watch[name] = function(x, y, z)
        local key, on = x .. "," .. y .. "," .. z, mcl.redstone_powered(x, y, z)
        if on ~= (was[key] or false) then
            was[key] = on or nil
            set_open(x, y, z, on)
        end
    end
end

-- which half of the block beside the clicked face the crosshair is on
local function upper(a, n)
    local px, py, pz = engine.get_player_position()
    local yaw, pitch = engine.get_player_look()
    yaw, pitch = math.rad(yaw), math.rad(pitch)
    local dx, dy, dz = math.cos(yaw) * math.cos(pitch), math.sin(pitch), math.sin(yaw) * math.cos(pitch)
    local t
    if n.x ~= 0 and dx ~= 0 then t = ((n.x > 0 and a.x or a.x + 1) - px) / dx
    elseif n.z ~= 0 and dz ~= 0 then t = ((n.z > 0 and a.z or a.z + 1) - pz) / dz end
    return t ~= nil and py + 1.62 + t * dy - a.y > 0.5
end

for _, kind in ipairs(KINDS) do
engine.register_item_use(kind, function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
    if NAMES[u.name] and not NAMES[u.name].iron and not pointed.sneaking then return false end
    local n = { x = a.x - u.x, y = a.y - u.y, z = a.z - u.z }
    local half, side
    if n.y ~= 0 then
        half = n.y > 0 and "bottom" or "top"
        local px, _, pz = engine.get_player_position()
        local dx, dz = a.x + 0.5 - px, a.z + 0.5 - pz
        -- it opens away from you: up against the far side
        if math.abs(dx) > math.abs(dz) then side = dx > 0 and 3 or 1 else side = dz > 0 and 0 or 2 end
    else
        half = upper(a, n) and "top" or "bottom"
        side = n.x > 0 and 1 or n.x < 0 and 3 or n.z > 0 and 2 or 0     -- against the block you clicked
    end
    engine.set_block_meta(a.x, a.y, a.z, name_of(half, false, kind), side)
    if mcl.redstone_update then mcl.redstone_update(a.x, a.y, a.z) end
    engine.swing_hand()
    if not engine.is_creative() then
        local slot = hotbar.get_active_slot()
        local name, count = hotbar.get_slot(slot)
        if count > 1 then hotbar.set_slot(slot, name, count - 1) else hotbar.set_slot(slot, "air", 0) end
    end
    return true
end)
end

registry.on_mods_loaded(function()
    local list = {}
    for i = 3, #KINDS do list[#list + 1] = KINDS[i] end
    mcl.creative_add("Functional Blocks", list)
end)

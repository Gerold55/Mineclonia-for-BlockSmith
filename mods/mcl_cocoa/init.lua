-- Cocoa pods (1.3): they hang on the side of a jungle log and ripen in three stages. Plant one with a cocoa bean;
-- a ripe pod gives three beans, a green one gives the one back. Bone meal ripens it a stage.
local BEHIND = { [0] = { 0, 1 }, [1] = { -1, 0 }, [2] = { 0, -1 }, [3] = { 1, 0 } }     -- facing -> the log
local FACING = { ["0,-1"] = 0, ["1,0"] = 1, ["0,1"] = 2, ["-1,0"] = 3 }                 -- the log's outward side
local BOX = { [0] = { 0.375, 0.4, 0.69, 0.625, 0.75, 0.94 }, { 0.31, 0.31, 0.56, 0.69, 0.75, 0.94 },
              { 0.25, 0.19, 0.44, 0.75, 0.75, 0.94 } }
local NAMES = { "cocoa_0", "cocoa_1", "cocoa_2" }

for stage = 0, 2 do
    local name = NAMES[stage + 1]
    engine.register_block(name, 1, 1, 1, "mcl_cocoa_" .. stage .. ".png", nil, {
        description = "Cocoa", model = "models/mcl_cocoa_" .. stage .. ".json", rotation = "facing", walkable = false,
        transparent = true, cutout = true, hardness = 0.2, tool = "axe", drops = "cocoa_beans", pick = "cocoa_beans",
        in_creative = false, selection_box = BOX[stage],
    })
end
loot.set("block:cocoa_2", { { "cocoa_beans", 3, 3 } })

local function facing(x, y, z) return (tonumber(engine.get_metadata(x, y, z)) or 0) % 4 end

local function ripen(x, y, z)
    local stage = tonumber(engine.get_block_name(x, y, z):match("^cocoa_(%d)$"))
    if stage and stage < 2 then engine.set_block_meta(x, y, z, NAMES[stage + 2], facing(x, y, z)) end
end
mcl.fertile["cocoa_0"], mcl.fertile["cocoa_1"] = ripen, ripen

engine.register_abm({ label = "cocoa ripens", nodenames = { "cocoa_0", "cocoa_1" }, interval = 10, chance = 34,
    action = function(x, y, z) ripen(x, y, z) end })

-- a pod falls with its log
engine.register_abm({ label = "cocoa hangs on a log", nodenames = NAMES, interval = 0.5, chance = 1,
    action = function(x, y, z)
        local name = engine.get_block_name(x, y, z)
        local b = BEHIND[facing(x, y, z)]
        local log = engine.get_block_name(x + b[1], y, z + b[2])
        if log == "jungle_log" then return end
        engine.set_block(x, y, z, "air")
        entities.drop_item("cocoa_beans", name == "cocoa_2" and 3 or 1, x + 0.5, y + 0.3, z + 0.5)
    end })

engine.register_item_use("cocoa_beans", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or u.name ~= "jungle_log" or a.y ~= u.y
       or not engine.is_replaceable(a.x, a.y, a.z) then return false end
    engine.set_block_meta(a.x, a.y, a.z, "cocoa_0", FACING[(a.x - u.x) .. "," .. (a.z - u.z)] or 0)
    engine.swing_hand()
    if not engine.is_creative() then
        local slot = hotbar.get_active_slot()
        local name, count = hotbar.get_slot(slot)
        if count > 1 then hotbar.set_slot(slot, name, count - 1) else hotbar.set_slot(slot, "air", 0) end
    end
    return true
end)

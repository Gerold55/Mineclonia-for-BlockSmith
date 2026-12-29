-- Mob heads (1.4). Each stands on the floor facing whoever set it down, or hangs on a wall, and can be worn.
-- A wither skeleton now and then drops its skull; the rest are for creative.
local HEADS = { { "skeleton_skull", "skeleton", "Skeleton Skull" }, { "wither_skeleton_skull", "wither_skeleton", "Wither Skeleton Skull" },
                { "zombie_head", "zombie", "Zombie Head" }, { "player_head", "player", "Player Head" },
                { "creeper_head", "creeper", "Creeper Head" }, { "dragon_head", "dragon", "Dragon Head" } }   -- (1.9: the last)
local BASE = {}                -- either block -> the head item
mcl.heads = BASE

local names = {}
for _, h in ipairs(HEADS) do
    local name, kind, title = h[1], h[2], h[3]
    local function head(block, model, box)
        BASE[block] = name
        engine.register_block(block, 1, 1, 1, "mcl_head_" .. kind .. "_front.png", nil, {
            description = title, model = "models/mcl_head_" .. model .. ".json", rotation = "facing", walkable = true,
            transparent = true, hardness = 1, drops = name, pick = name, in_creative = false, waterloggable = false,
            selection_box = box, collision_box = true,
        })
    end
    head(name, kind, { 0.25, 0, 0.25, 0.75, 0.5, 0.75 })
    head(name .. "_wall", kind .. "_wall", { 0.25, 0.25, 0.5, 0.75, 0.75, 1 })
    if engine.set_icon_turn then engine.set_icon_turn(180, name) end
    mcl.armor.add(name, 1, 0, "mcl_armor_head_" .. kind .. ".png")
    names[#names + 1] = name

    -- against the side of a block it hangs on the wall
    engine.register_item_use(name, function(pointed)
        local u, a = pointed.under, pointed.above
        if not u or not a or a.y ~= u.y or not engine.is_opaque(u.x, u.y, u.z) or not engine.is_replaceable(a.x, a.y, a.z) then
            return false
        end
        local f = ({ ["0,-1"] = 0, ["1,0"] = 1, ["0,1"] = 2, ["-1,0"] = 3 })[(a.x - u.x) .. "," .. (a.z - u.z)]
        if not f or pointed.repeat_click then return false end
        engine.set_block_meta(a.x, a.y, a.z, name .. "_wall", f)
        if not engine.is_creative() then mcl.game_cmd.use_held(name) end
        return true
    end)
end
mcl.creative_add("Functional Blocks", names)

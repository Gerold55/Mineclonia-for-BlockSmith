-- Beds, two blocks long like Minecraft's: the foot goes where you aim and the head one block further.
-- The engine places and breaks the two halves together.
-- The red bed, as in Beta; the other fifteen colours came in 1.12 (mcl_release112, which also has their recipes).

local BOX = { 0, 0, 0, 1, 0.5625, 1 }       -- 9/16 high
local beds = { bed = true, bed_head = true }

local function half(name, part, extra)
    local def = { description = "Bed", model = "models/mcl_bed_red_" .. part .. ".json",
        rotation = "facing", selection_box = BOX, collision_box = true, hardness = 0.2, tool = "axe",
        waterloggable = false, drops = "bed" }
    for k, v in pairs(extra) do def[k] = v end
    engine.register_block(name, 1, 1, 1, "mcl_bed_under.png", nil, def)
end
half("bed", "foot", { item_model = "models/mcl_bed_red_item.json" })
half("bed_head", "head", { in_creative = false, pick = "bed" })
engine.register_multiblock("bed", { parts = { { block = "bed" }, { block = "bed_head", forward = 1 } } })

mcl.bed_names = {}          -- the foot block of every colour of bed

-- right-click: respawn here, and skip the night
function mcl.world_cmd.sleep() sky.set_time(0.55) end
function mcl.world_cmd.bed_boom(who, x, y, z)
    local name = engine.get_block_name(x, y, z)
    if not name:find("bed", 1, true) or name == "bedrock" or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    engine.set_block(x, y, z, "air")
    explosions.explode(x + 0.5, y + 0.5, z + 0.5, { power = 5, fire = true, source = "a bed" })
end

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if (beds[block] or mcl.is_bed and mcl.is_bed(block)) and not sneaking and not repeat_click then
        if mcl.in_nether and mcl.in_nether() then            -- beds blow up there
            mcl.ask_world("bed_boom", x, y, z)
            return true
        end
        -- (1.11) out of reach of the bed: say so, above the hotbar
        local p = engine.get_player_state()
        if p and (math.abs(p.x - (x + 0.5)) > 3.5 or math.abs(p.z - (z + 0.5)) > 3.5 or math.abs(p.y - y) > 2.5) then
            mcl.warn("You may not rest now, the bed is too far away")
            return true
        end
        mcl.set_spawn(x + 0.5, y + 0.6, z + 0.5)
        mcl.ask_world("bed_kick", x, y, z)                       -- (1.15)
        local t = sky.get_time()
        if t < 0.5 or t >= 0.98 or (mcl.weather and mcl.weather() == "thunder") then mcl.ask_world("sleep")   -- (or in a storm)
        else mcl.warn("You can sleep only at night and during thunderstorms.") end
        chat.send("Respawn point set", 1, 1, 0.6)
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

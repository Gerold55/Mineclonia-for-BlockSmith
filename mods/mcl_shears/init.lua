-- Shears, as in Beta 1.7: right-click a sheep for its wool (it grows back when the sheep has eaten some grass),
-- and cut leaves, grass, dead bushes and cobwebs to get the block itself.
tools.register_type("shears", { damage = 0, wear_per_dig = 1 })      -- (1.9: any block wears them)
tools.register{ name = "shears", type = "shears", durability = 238, speed = 8, image = "mcl_shears.png" }
engine.override_block("shears", { description = "Shears" })
mcl.stack_size.shears = 1
mcl.shaped("shears", 1, { " i", "i " }, { i = "iron_ingot" })

local CUT = { leaves = true, birch_leaves = true, spruce_leaves = true, jungle_leaves = true, acacia_leaves = true, dark_oak_leaves = true, tall_grass = true, fern = true, dead_bush = true, cobweb = true }
-- (1.4.6) a web comes away whole only with Silk Touch shears; plain ones get its string
for _, name in ipairs({ "leaves", "birch_leaves", "spruce_leaves", "jungle_leaves", "acacia_leaves", "dark_oak_leaves", "cobweb" }) do engine.override_block(name, { tool = "shears" }) end

-- the world has to know who is holding shears when a block of theirs breaks
local holding = {}
function mcl.holds_shears(player) return holding[player or ""] ~= nil end
function mcl.world_cmd.shears(who, held) holding[who] = (held == 1 or held == 2) and held or nil end

local told, wait = 0, 0
local previous_update = on_update
function on_update(dt, ...)
    if mcl.playing() then
        wait = wait - dt
        local slot = hotbar.get_active_slot()
        local held = 0                              -- 0 none, 1 shears, 2 Silk Touch shears
        if tostring((hotbar.get_slot(slot))) == "shears" then
            held = enchantments.read(hotbar.get_slot_meta(slot) or "").silk_touch and 2 or 1
        end
        if held ~= told or (held > 0 and wait <= 0) then
            told, wait = held, 2
            holding[engine.get_player_name()] = held > 0 and held or nil
            mcl.ask_world("shears", held)
        end
    end
    if previous_update then return previous_update(dt, ...) end
end

local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    if CUT[block] and mcl.authority() and not mcl.player_creative(player) and mcl.holds_shears(player) then
        local got = block                            -- (1.9: shears always get the web itself)
        engine.drop_item(got, 1, x + 0.5, y + 0.3, z + 0.5)
        mcl.sound("mcl_tools_shears_cut", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
    end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end

function mcl.game_cmd.shear_wear()
    local slot = hotbar.get_active_slot()
    if not engine.is_creative() and tostring((hotbar.get_slot(slot))) == "shears" then tools.wear(slot, 1) end
end

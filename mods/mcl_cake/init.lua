-- Cake: a block you eat a slice at a time (seven). Sugar from sugar cane; milk from cows.
mcl.item("sugar", "Sugar")
mcl.item("milk_bucket", "Milk Bucket")
mcl.stack_size.milk_bucket = 1
mcl.shapeless("sugar", 1, { "sugar_cane" })

local function slice(i) return i == 0 and "cake" or "cake_" .. i end
local left = {}
for i = 0, 6 do
    local name = slice(i)
    left[name] = i
    engine.register_block(name, 1, 1, 1, "mcl_cake_top.png", nil, { description = "Cake", model = "models/mcl_cake_" .. i .. ".json",
        transparent = true, hardness = 0.5, drops = "", in_creative = i == 0 })
end
mcl.stack_size.cake = 1
mcl.shaped("cake", 1, { "mmm", "ses", "www" }, { m = "milk_bucket", s = "sugar", e = "egg", w = "wheat" })
mcl.keeps = mcl.keeps or {}
mcl.keeps.milk_bucket = "bucket"          -- the buckets come back

function mcl.world_cmd.bite(who, x, y, z)
    local i = left[engine.get_block_name(x, y, z)]
    if not i or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    engine.set_block(x, y, z, i == 6 and "air" or slice(i + 1))
    mcl.tell(who, "cake_bite")
    mcl.sound("mcl_hunger_bite", { x + 0.5, y + 0.3, z + 0.5 }, 0.8)
end
function mcl.game_cmd.cake_bite() mcl.eat(2, 0.4) end

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if left[block] and not sneaking then
        if not repeat_click and (engine.is_creative() or mcl.player.food < 20) then mcl.ask_world("bite", x, y, z) end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

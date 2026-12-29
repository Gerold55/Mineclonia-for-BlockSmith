-- 1.5: nether quartz and everything cut from it, the nether brick item, and the two smooth blocks.
local furnaces = require("furnaces")
local function block(name, texture, def) engine.register_block(name, 1, 1, 1, texture, nil, def) end
local function stone(description, extra)
    local def = { description = description, hardness = 0.8, tool = "pickaxe", needs_tool = true, groups = { stone = 1 } }
    for k, v in pairs(extra or {}) do def[k] = v end
    return def
end

mcl.item("quartz", "Nether Quartz", "mcl_quartz.png")
mcl.item("nether_brick", "Nether Brick", "mcl_nether_brick_item.png")

block("nether_quartz_ore", "mcl_nether_quartz_ore.png",
    { description = "Nether Quartz Ore", hardness = 3, tool = "pickaxe", needs_tool = true, drops = "quartz",
      groups = { stone = 1, ore = 1 } })

local function quartz(side) return { top = "mcl_quartz_top.png", bottom = "mcl_quartz_bottom.png", sides = side or "mcl_quartz_side.png" } end
block("quartz_block", quartz(), stone("Block of Quartz"))
block("chiseled_quartz", { top = "mcl_quartz_chiseled_top.png", bottom = "mcl_quartz_chiseled_top.png",
    sides = "mcl_quartz_chiseled.png" }, stone("Chiseled Quartz Block"))
block("quartz_pillar", { top = "mcl_quartz_pillar_top.png", bottom = "mcl_quartz_pillar_top.png",
    sides = "mcl_quartz_pillar.png" }, stone("Quartz Pillar", { rotation = "axis" }))       -- (lies down, like a log)
block("smooth_quartz", "mcl_quartz_bottom.png", stone("Smooth Quartz Block", { hardness = 2 }))
block("sandstone_smooth", "mcl_sandstone_top.png", stone("Smooth Sandstone", { hardness = 2 }))
engine.override_block("smooth_sandstone", { description = "Cut Sandstone" })       -- (what Minecraft calls 1.2's one now)

block("quartz_slab", quartz(), stone("Quartz Slab", { pattern = "slab", transparent = true, hardness = 2, groups = {} }))
mcl.slabs.quartz_slab = true
block("stairs_quartz", quartz(), stone("Quartz Stairs", { pattern = "stairs", groups = {} }))

mcl.shaped("quartz_block", 1, { "qq", "qq" }, { q = "quartz" })
mcl.shaped("chiseled_quartz", 1, { "s", "s" }, { s = "quartz_slab" })
mcl.shaped("quartz_pillar", 2, { "b", "b" }, { b = "quartz_block" })
mcl.shaped("quartz_slab", 6, { "bbb" }, { b = "quartz_block" })
mcl.shaped("stairs_quartz", 4, { "x  ", "xx ", "xxx" }, { x = "quartz_block" })
mcl.shaped("nether_bricks", 1, { "bb", "bb" }, { b = "nether_brick" })
furnaces.register_recipe({ input = "nether_quartz_ore", output = "quartz", time = 10 })
furnaces.register_recipe({ input = "netherrack", output = "nether_brick", time = 10 })

mcl.creative_add("Natural Blocks", { "nether_quartz_ore" })
mcl.creative_add("Building Blocks", { "quartz_block", "chiseled_quartz", "quartz_pillar", "quartz_slab", "stairs_quartz",
    "smooth_quartz", "sandstone_smooth" })
mcl.creative_add("Ingredients", { "quartz", "nether_brick" })

-- ---- in the Nether: veins of quartz ore (about as much as iron above ground), and lone springs of lava ----
local function hash(a, b, c, d)
    local h = (a * 374761393 + b * 668265263 + c * 2147483647 + d * 1274126177) & 0x7fffffff
    h = ((h ~ (h >> 13)) * 1103515245) & 0x7fffffff
    return (h ~ (h >> 16)) & 0xffffff
end
local STEP = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
mcl.nether_decorate[#mcl.nether_decorate + 1] = function(chunk, cx, cz, seed)
    if not chunk.get_block then return end
    local rock, ore, lava = engine.get_block_id("netherrack"), engine.get_block_id("nether_quartz_ore"), engine.get_block_id("lava")
    local n = 0
    local function roll(limit) n = n + 1 return hash(cx, cz, n, seed + 1500) % limit end
    for _ = 1, 16 do                                      -- veins of up to 10
        local x, y, z = roll(16), 10 + roll(108), roll(16)
        for _ = 1, 4 + roll(11) do
            if x >= 0 and x < 16 and z >= 0 and z < 16 and y > 0 and y < 127 and chunk:get_block(x, y, z) == rock then
                chunk:set_block(x, y, z, ore)
            end
            local s = STEP[1 + roll(6)]
            x, y, z = x + s[1], y + s[2], z + s[3]
        end
    end
    for _ = 1, 8 do                                       -- hidden lava
        local x, y, z = 1 + roll(14), 10 + roll(108), 1 + roll(14)
        local shut = chunk:get_block(x, y, z) == rock
        for _, s in ipairs(STEP) do shut = shut and chunk:get_block(x + s[1], y + s[2], z + s[3]) == rock end
        if shut then chunk:set_block(x, y, z, lava) end
    end
end

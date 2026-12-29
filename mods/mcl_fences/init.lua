-- Fences (Alpha v1.0.17): a post that reaches out to fences and solid blocks, and is too tall to jump over.
-- (Fence gates came with Beta 1.8: mcl_panes.)
local furnaces = require("furnaces")

-- the four sides are listed one by one: a plain connect_model would also grow arms up and down (into the ground)
local function sides(arm) return { north = arm, east = arm, south = arm, west = arm } end

local function fence(name, planks, wood, description)
    engine.register_block(name, 1, 1, 1, "mcl_" .. planks .. ".png", nil, {
        description = description, hardness = 2, tool = "axe", groups = { wood = 1 },
        model = "models/mcl_" .. wood .. "_fence_post.json", connect_models = sides("models/mcl_" .. wood .. "_fence_arm.json"),
        item_model = "models/mcl_" .. wood .. "_fence_item.json",
        connects_to = { "solid", "fence" }, joins = "fence", transparent = true, waterloggable = false,
        selection_box = { 0.375, 0, 0.375, 0.625, 1, 0.625 }, collision_box = true, collision_height = 1.5, selection_arms = true,
    })
    mcl.shaped(name, 3, { "psp", "psp" }, { p = planks, s = "stick" })
    if not (name:find("crimson") or name:find("warped")) then furnaces.register_fuel(name, 15) end      -- (1.16: Nether wood is no fuel)
end

fence("oak_fence", "planks", "oak", "Oak Fence")
fence("birch_fence", "birch_planks", "birch", "Birch Fence")
fence("spruce_fence", "spruce_planks", "spruce", "Spruce Fence")
-- (1.8) every wood has its own
fence("jungle_fence", "jungle_planks", "jungle", "Jungle Fence")
fence("acacia_fence", "acacia_planks", "acacia", "Acacia Fence")
fence("dark_oak_fence", "dark_oak_planks", "dark_oak", "Dark Oak Fence")
-- (1.16) the Nether's two woods
fence("crimson_fence", "crimson_planks", "crimson", "Crimson Fence")
fence("warped_fence", "warped_planks", "warped", "Warped Fence")

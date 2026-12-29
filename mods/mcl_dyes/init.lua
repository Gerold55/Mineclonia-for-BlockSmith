-- The sixteen dyes, coloured wool, lapis lazuli, and bone meal as a fertiliser.
local furnaces = require("furnaces")
local loot = loot or require("loot")

local COLOURS = { "white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray", "light_gray", "cyan",
    "purple", "blue", "brown", "green", "red", "black" }
mcl.colours = COLOURS
for _, c in ipairs(COLOURS) do
    local words = c:gsub("_", " "):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end)
    mcl.item(c .. "_dye", words .. " Dye")
    if c ~= "white" then mcl.shapeless("wool_" .. c, 1, { c .. "_dye", "wool_white" }) end
end
mcl.item("bone_meal", "Bone Meal")
mcl.item("ink_sac", "Ink Sac")
mcl.item("lapis_lazuli", "Lapis Lazuli")
mcl.item("cocoa_beans", "Cocoa Beans")

-- ---- lapis ----
engine.register_block("lapis_ore", 1, 1, 1, "mcl_lapis_ore.png", nil, { description = "Lapis Lazuli Ore",
    hardness = 3, tool = "pickaxe", needs_tool = true, harvest_level = 1, drops = "", groups = { stone = 1, ore = 1 } })
loot.set("block:lapis_ore", { { "lapis_lazuli", 4, 8 } })
engine.register_block("lapis_block", 1, 1, 1, "mcl_lapis_block.png", nil, { description = "Block of Lapis Lazuli",
    hardness = 3, tool = "pickaxe", needs_tool = true, harvest_level = 1 })
local nine = {}
for i = 1, 9 do nine[i] = "lapis_lazuli" end
mcl.shapeless("lapis_block", 1, nine)
mcl.shapeless("lapis_lazuli", 9, { "lapis_block" })

-- ---- where each colour comes from ----
local function make(out, n, ...) mcl.shapeless(out, n, { ... }) end
make("bone_meal", 3, "bone")
make("white_dye", 1, "bone_meal")
make("black_dye", 1, "ink_sac")
make("blue_dye", 1, "lapis_lazuli")
make("brown_dye", 1, "cocoa_beans")
make("yellow_dye", 1, "dandelion")
make("red_dye", 1, "poppy")
furnaces.register_recipe({ input = "cactus", output = "green_dye", time = 10 })
make("orange_dye", 2, "red_dye", "yellow_dye")
make("lime_dye", 2, "green_dye", "white_dye")
make("pink_dye", 2, "red_dye", "white_dye")
make("light_blue_dye", 2, "blue_dye", "white_dye")
make("cyan_dye", 2, "blue_dye", "green_dye")
make("purple_dye", 2, "blue_dye", "red_dye")
make("magenta_dye", 2, "purple_dye", "pink_dye")
make("gray_dye", 2, "black_dye", "white_dye")
make("light_gray_dye", 2, "gray_dye", "white_dye")

-- ---- bone meal on things that grow ----
local SAPLINGS = { sapling = "mcl_oak", birch_sapling = "mcl_birch", spruce_sapling = "mcl_spruce", jungle_sapling = "mcl_jungle",
    acacia_sapling = "mcl_acacia", dark_oak_sapling = "mcl_dark_oak" }
local MUSHROOMS = { mushroom_brown = true, mushroom_red = true }
mcl.fertile = {}                       -- other plants bone meal works on: name -> function(x, y, z)
mcl.fertile_if = {}                    -- ...and only where: name -> function(x, y, z) -> bool
local function grows(name, x, y, z)
    if mcl.fertile_if[name] then return mcl.fertile_if[name](x, y, z) == true end
    return name == "grass" or mcl.fertile[name] ~= nil or MUSHROOMS[name] or SAPLINGS[name] ~= nil or (name:match("^wheat_%d$") and name ~= "wheat_7")
end

-- one bone meal's worth on whatever is at x, y, z (false: nothing there it works on); where the world runs
function mcl.fertilize(x, y, z)
    local name = engine.get_block_name(x, y, z)
    if not grows(name, x, y, z) then return false end
    mcl.sound("default_dig_crumbly", { x + 0.5, y + 0.5, z + 0.5 }, 0.8, 1.2)
    local stage = name:match("^wheat_(%d)$")
    if mcl.fertile[name] then
        mcl.fertile[name](x, y, z)
    elseif MUSHROOMS[name] then
        if math.random() < 0.4 and mcl.grow_huge_mushroom then mcl.grow_huge_mushroom(x, y, z, name) end
    elseif stage then
        engine.set_block(x, y, z, "wheat_" .. math.min(7, tonumber(stage) + math.random(2, 5)))
    elseif SAPLINGS[name] then
        if math.random() < 0.45 then                             -- not every time, as in Minecraft
            engine.set_block(x, y, z, "air")
            if not trees.grow(SAPLINGS[name], x, y, z) then engine.set_block(x, y, z, name) end
        end
    else
        for _ = 1, 24 do
            local gx, gz = x + math.random(-3, 3), z + math.random(-3, 3)
            for gy = y + 1, y - 1, -1 do
                if engine.get_block_name(gx, gy, gz) == "grass" and engine.get_block_name(gx, gy + 1, gz) == "air" then
                    local r = math.random()
                    local flower = mcl.bonemeal_flower and mcl.bonemeal_flower(gx, gz) or (r < 0.9 and "dandelion" or "poppy")
                    engine.set_block(gx, gy + 1, gz, r < 0.8 and "tall_grass" or flower)
                    break
                end
            end
        end
    end
    mcl.tell_all("grown", x, y, z)
    return true
end

function mcl.world_cmd.bonemeal(who, x, y, z)
    if not grows(engine.get_block_name(x, y, z), x, y, z) or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    if not mcl.player_creative(who) then mcl.tell(who, "use_held", "bone_meal") end
    mcl.fertilize(x, y, z)
end

function mcl.game_cmd.grown(x, y, z)
    if particles and particles.spawn then
        particles.spawn({ pos = { x + 0.5, y + 0.6, z + 0.5 }, texture = "mcl_portal_particle_3.png", amount = 14,
            spread = { 0.5, 0.4, 0.5 }, velocity = { 0, 0.3, 0 }, gravity = 0, life = 0.9, size = 0.12,
            glow = true, color = "#6cff5a" })
    end
end

engine.register_item_use("bone_meal", function(pointed)
    local u = pointed.under
    if not u or pointed.repeat_click or not grows(u.name, u.x, u.y, u.z) then return false end
    mcl.ask_world("bonemeal", u.x, u.y, u.z)
    return true
end)

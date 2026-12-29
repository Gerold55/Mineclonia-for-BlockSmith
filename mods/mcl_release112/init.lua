-- 1.12, World of Color: concrete powder and concrete, glazed terracotta, and a bed in every wool colour.
local furnaces = require("furnaces")
local containers = require("containers")
local floor = math.floor
local function words(c) return (c:gsub("_", " "):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end)) end

-- ---------------------------------------------------------------------------
-- Concrete powder falls like sand; water turns it into concrete
-- ---------------------------------------------------------------------------
local HARDENS = {}                                   -- powder -> concrete
local powders, concretes, glazed = {}, {}, {}
for _, c in ipairs(mcl.colours) do
    local powder, solid, tile = "concrete_powder_" .. c, "concrete_" .. c, "glazed_terracotta_" .. c
    engine.register_block(powder, 1, 1, 1, "mcl_concrete_powder_" .. c .. ".png", nil, {
        description = words(c) .. " Concrete Powder", hardness = 0.5, tool = "shovel", gravity = true })
    engine.register_block(solid, 1, 1, 1, "mcl_concrete_" .. c .. ".png", nil, {
        description = words(c) .. " Concrete", hardness = 1.8, tool = "pickaxe", needs_tool = true, groups = { stone = 1 } })
    mcl.shapeless(powder, 8, { "sand", "sand", "sand", "sand", "gravel", "gravel", "gravel", "gravel", c .. "_dye" })
    -- glazed terracotta: stained terracotta fired again. It faces whoever places it, so four make a pattern
    engine.register_block(tile, 1, 1, 1, "mcl_glazed_terracotta_" .. c .. ".png", nil, {
        description = words(c) .. " Glazed Terracotta", model = "models/mcl_glazed_" .. c .. ".json", rotation = "facing",
        hardness = 1.4, tool = "pickaxe", needs_tool = true, groups = { stone = 1 }, waterloggable = false })
    furnaces.register_recipe({ input = "stained_clay_" .. c, output = tile, time = 10 })
    HARDENS[powder] = solid
    powders[#powders + 1], concretes[#concretes + 1], glazed[#glazed + 1] = powder, solid, tile
end
mcl.creative_add("Colored Blocks", concretes)
mcl.creative_add("Colored Blocks", powders)
mcl.creative_add("Colored Blocks", glazed)

local BESIDE = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
local function wet(x, y, z)
    local n = engine.get_block_name(x, y, z)
    return n == "water" or n == "flowing_water"
end
local function harden(x, y, z)
    local to = HARDENS[engine.get_block_name(x, y, z)]
    if not to then return false end
    for _, o in ipairs(BESIDE) do
        if o[2] >= 0 and wet(x + o[1], y + o[2], z + o[3]) then engine.set_block(x, y, z, to) return true end
    end
    return false
end
engine.register_abm({ label = "concrete powder meets water", nodenames = powders, interval = 0.25, chance = 1,
    action = function(x, y, z) harden(x, y, z) end })

-- powder put straight into water takes its place, so there is no water left beside it to find
local soaked = {}
local can_edit = containers.on_can_edit
function containers.on_can_edit(player, x, y, z, old, new, ...)
    if HARDENS[new] and (old == "water" or old == "flowing_water") then soaked[#soaked + 1] = { x, y, z } end
    return can_edit(player, x, y, z, old, new, ...)
end
-- and the same for powder that falls into water
local falling = {}                                    -- column -> { low, powder, wet }
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not (mcl.playing() and mcl.authority()) then return end
    for i = #soaked, 1, -1 do
        local s = soaked[i]
        local to = HARDENS[engine.get_block_name(s[1], s[2], s[3])]
        if to then engine.set_block(s[1], s[2], s[3], to) end
        soaked[i] = nil
    end
    if not world.get_falling_blocks then return end
    local seen = {}
    for _, f in ipairs(world.get_falling_blocks()) do
        if HARDENS[f.name] then
            local x, z = floor(f.x), floor(f.z)
            local k = x .. "," .. z
            local d = falling[k] or { x = x, z = z, powder = f.name, low = f.y }
            falling[k], seen[k] = d, true
            d.low = math.min(d.low, f.y)
            for dy = -1, 0 do if wet(x, floor(f.y + 0.1) + dy, z) then d.wet = true end end
        end
    end
    for k, d in pairs(falling) do
        if not seen[k] then
            falling[k] = nil
            if d.wet then                             -- it has landed: turn it where it lies
                for y = floor(d.low) + 2, floor(d.low) - 3, -1 do
                    if engine.get_block_name(d.x, y, d.z) == d.powder then
                        engine.set_block(d.x, y, d.z, HARDENS[d.powder])
                        break
                    end
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Beds in the other fifteen colours ("bed" stays the red one, so old worlds keep theirs)
-- ---------------------------------------------------------------------------
local BOX = { 0, 0, 0, 1, 0.5625, 1 }
local BOUNCE = 0.66
local beds = {}
for _, c in ipairs(mcl.colours) do
    local foot = c == "red" and "bed" or ("bed_" .. c)
    local head = foot .. "_head"
    mcl.bed_names[#mcl.bed_names + 1] = foot
    beds[foot], beds[head] = true, true
    if c ~= "red" then
        local function half(name, part, extra)
            local def = { description = words(c) .. " Bed", model = "models/mcl_bed_" .. c .. "_" .. part .. ".json",
                rotation = "facing", selection_box = BOX, collision_box = true, hardness = 0.2, tool = "axe",
                waterloggable = false, drops = foot, bounce = BOUNCE }
            for k, v in pairs(extra) do def[k] = v end
            engine.register_block(name, 1, 1, 1, "mcl_bed_under.png", nil, def)
        end
        half(foot, "foot", { item_model = "models/mcl_bed_" .. c .. "_item.json" })
        half(head, "head", { in_creative = false, pick = foot })
        engine.register_multiblock(foot, { parts = { { block = foot }, { block = head, forward = 1 } } })
    end
    mcl.shaped(foot, 1, { "www", "ppp" }, { w = "wool_" .. c, p = "planks" })
end
engine.override_block("bed", { bounce = BOUNCE, description = "Red Bed" })
engine.override_block("bed_head", { bounce = BOUNCE, description = "Red Bed" })
do
    local dyed = {}                                  -- (the red one is listed already)
    for _, n in ipairs(mcl.bed_names) do if n ~= "bed" then dyed[#dyed + 1] = n end end
    mcl.creative_add("Colored Blocks", dyed)
end
function mcl.is_bed(name) return beds[name] == true end

-- ---- what they are called now ----
engine.override_block("hardened_clay", { description = "Terracotta" })
for _, c in ipairs(mcl.colours) do engine.override_block("stained_clay_" .. c, { description = words(c) .. " Terracotta" }) end
for name in pairs(beds) do mcl.flammable_blocks[name] = true end

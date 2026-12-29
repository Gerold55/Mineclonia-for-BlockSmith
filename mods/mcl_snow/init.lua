-- Snow and ice, and the two things that are thrown: snowballs and eggs.

engine.register_block("snowy_grass", 1, 1, 1,
    { top = "mcl_snow.png", bottom = "mcl_dirt.png", sides = "mcl_snowy_grass_side.png" }, nil,
    { description = "Snowy Grass Block", hardness = 0.6, tool = "shovel", drops = "dirt", groups = { soil = 1 } })

engine.register_block("snow_layer", 1, 1, 1, "mcl_snow.png", nil, {
    description = "Snow", model = "models/mcl_snow_layer.json", walkable = false, hardness = 0.1, tool = "shovel",
    drops = "", transparent = true, cutout = true, selection_box = { 0, 0, 0, 1, 0.125, 1 },
})
-- (1.5) deeper snow: eight layers to a block. Placing snow on snow builds it up; from two layers on it holds you.
local function depth(name)
    if name == "snow_layer" then return 1 end
    return tonumber(name:match("^snow_layer_(%d)$"))
end
for n = 2, 8 do
    engine.register_block("snow_layer_" .. n, 1, 1, 1, "mcl_snow.png", nil, {
        description = "Snow", model = "models/mcl_snow_layer_" .. n .. ".json", hardness = 0.1 + n * 0.02, tool = "shovel",
        drops = "", pick = "snow_layer", in_creative = false, transparent = true, cutout = true,
        selection_box = { 0, 0, 0, 1, n / 8, 1 }, collision_box = true, collision_height = (n - 1) / 8,
    })
end
mcl.shaped("snow_layer", 6, { "bbb" }, { b = "snow_block" })
engine.register_item_use("snow_layer", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u then return false end
    local at = u
    if not depth(u.name) then
        if not a or a.y ~= u.y + 1 then return false end
        at = { x = a.x, y = a.y, z = a.z, name = engine.get_block_name(a.x, a.y, a.z) }
    end
    local n = depth(at.name)
    if not n or n >= 8 or pointed.repeat_click then return false end
    engine.set_block(at.x, at.y, at.z, "snow_layer_" .. (n + 1))
    mcl.sound("pedology_snow_soft_footstep", { at.x + 0.5, at.y + 0.5, at.z + 0.5 }, 0.6)
    engine.swing_hand()
    if not engine.is_creative() then
        local slot = hotbar.get_active_slot()
        local name, count = hotbar.get_slot(slot)
        if count > 1 then hotbar.set_slot(slot, name, count - 1) else hotbar.set_slot(slot, "air", 0) end
    end
    return true
end)

engine.register_block("snow_block", 1, 1, 1, "mcl_snow.png", nil, {
    description = "Snow Block", hardness = 0.2, tool = "shovel", drops = "",
})
-- ice taken whole with Silk Touch (1.3) is told to the world just before it breaks
local silked = {}
function mcl.world_cmd.silked(who, x, y, z) silked[x .. "," .. y .. "," .. z] = true end

engine.register_block("ice", 1, 1, 1, "mcl_ice.png", nil, {
    description = "Ice", hardness = 0.5, tool = "pickaxe", drops = "", transparent = true,   -- (no cutout: see-through)
    slipperiness = 0.98,
})

-- what ice leaves behind (nothing in the Nether: it would boil away)
local function meltwater() return (mcl.in_nether and mcl.in_nether()) and "air" or "water" end

-- ice by a bright lamp, torch or lava melts (block light of 12 or more, as in Minecraft; daylight doesn't)
engine.register_random_tick({ label = "ice melts", nodenames = { "ice" }, action = function(x, y, z)
    local _, r, g, b = engine.get_light(x, y, z)
    if math.max(r, g, b) >= 12 then engine.set_block(x, y, z, meltwater()) end
end })

mcl.item("snowball", "Snowball")
mcl.item("egg", "Egg")
mcl.stack_size.snowball, mcl.stack_size.egg = 16, 16
mcl.shaped("snow_block", 1, { "bb", "bb" }, { b = "snowball" })

local function ball(name, texture, hit)
    local function land(pos, mob)
        if pos then hit(pos.x, pos.y, pos.z, mob) end
    end
    ranged.register_projectile("mcl:" .. name, {
        entity = { model = "mcl_ball.geo.json", texture = texture, hitbox = { 0.25, 0.25 } },
        size = 0.12, gravity = 18, drag = 0.01, damage = 0, speed = 20, lifetime = 10,
        on_hit_entity = function(body, mob, info)
            if mob and mob.add_velocity then                 -- no harm, just a shove
                local x, _, z = mob:get_pos()
                local dx, dz = x - info.pos.x, z - info.pos.z
                local d = math.max(0.1, math.sqrt(dx * dx + dz * dz))
                mob:add_velocity(dx / d * 3, 3, dz / d * 3)
            end
            land(info and info.pos)
        end,
        on_hit_block = function(body, pos, info) land(info and info.pos or pos) end,
    })
    ranged.register_throwable(name, { projectile = "mcl:" .. name, speed = 20, cooldown = 0.25, spread = 1, consume = true,
        on_shoot = function(_, shot) mcl.sound("mcl_throwing_throw", shot.pos, 0.6) end })
end

ball("snowball", "mcl_ball_snow.png", function(x, y, z)
    mcl.sound("mcl_throwing_snowball_impact_soft", { x, y, z }, 0.8)
end)
ball("egg", "mcl_ball_egg.png", function(x, y, z)
    mcl.sound("mcl_throwing_snowball_impact_soft", { x, y, z }, 0.8, 1.3)
    if math.random(8) == 1 then entities.spawn("mcl:chicken", x, y + 0.3, z) end
end)

-- ---- breaking and placing ----
local function shovel()
    local name = hotbar.get_slot(hotbar.get_active_slot())
    return name:find("_shovel", 1, true) ~= nil
end

local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    if mcl.mine(player) and not engine.is_creative() then      -- (the digger's shovel)
        if depth(block) and shovel() then
            engine.drop_item("snowball", depth(block), x + 0.5, y + 0.2, z + 0.5)
        elseif block == "snow_block" and shovel() then
            engine.drop_item("snowball", 4, x + 0.5, y + 0.4, z + 0.5)
        end
    end
    local whole = silked[x .. "," .. y .. "," .. z]
    silked[x .. "," .. y .. "," .. z] = nil
    if mcl.authority() and block == "ice" and not whole and not mcl.player_creative(player) then   -- broken ice melts where it was
        if engine.get_block_name(x, y - 1, z) ~= "air" then engine.set_block(x, y, z, meltwater()) end
    end
    -- snow lying on the block that went
    if mcl.authority() and not depth(block) and depth(engine.get_block_name(x, y + 1, z)) then
        engine.set_block(x, y + 1, z, "air")
    end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end

-- a block put down on snow takes the snow's place
local previous_placed = on_block_placed
function on_block_placed(x, y, z, ...)
    local name = engine.get_block_name(x, y, z)
    if engine.is_opaque(x, y, z) and engine.get_block_name(x, y - 1, z) == "snow_layer" then
        engine.set_block(x, y - 1, z, name)
        engine.set_block(x, y, z, "air")
    end
    if previous_placed then return previous_placed(x, y, z, ...) end
end

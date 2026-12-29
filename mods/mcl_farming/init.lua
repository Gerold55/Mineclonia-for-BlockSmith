-- Wheat farming, door, ladder and sign.

local function consume_held()
    if engine.is_creative() then return end
    local slot = hotbar.get_active_slot()
    local item, count = hotbar.get_slot(slot)
    if count > 1 then hotbar.set_slot(slot, item, count - 1) else hotbar.set_slot(slot, "air", 0) end
end

-- ---- farming ----
-- Dry and wet farmland, as in Java: water within 4 blocks (level with it or one up) or rain keeps it wet; without,
-- it dries out, and dry farmland with nothing planted goes back to dirt. Crops grow faster on wet ground.
-- (a sixteenth short of a full block, as the grass path is)
for _, k in ipairs({ { "farmland", "mcl_farmland.png", true }, { "farmland_wet", "mcl_farmland_moist.png", false } }) do
    engine.register_block(k[1], 1, 1, 1, { top = k[2], bottom = "mcl_dirt.png", sides = "mcl_dirt.png" }, nil,
        { description = "Farmland", hardness = 0.6, tool = "shovel", drops = "dirt", pick = "farmland", in_creative = k[3],
          model = "models/mcl_" .. k[1] .. ".json", transparent = true, selection_box = { 0, 0, 0, 1, 0.9375, 1 },
          collision_box = true, collision_height = 0.9375 })
end
local function farmland(name) return name == "farmland" or name == "farmland_wet" end
mcl.is_farmland = farmland
-- may a crop at x, y, z grow this tick? It needs farmland under it, and on dry ground it is half as quick.
function mcl.crop_grows(x, y, z)
    local under = engine.get_block_name(x, y - 1, z)
    return under == "farmland_wet" or under == "farmland" and math.random(2) == 1
end
local function watered(x, y, z)
    if mcl.raining_at and mcl.raining_at(x, y + 1, z) then return true end
    for dy = 0, 1 do
        for dx = -4, 4 do
            for dz = -4, 4 do
                local n = engine.get_block_name(x + dx, y + dy, z + dz)
                if n == "water" or n == "flowing_water" then return true end
            end
        end
    end
    return false
end
local function planted(name)
    return name:find("^wheat_") or name:find("^beetroot") or name:find("^carrot") or name:find("^potato")
        or name:find("_stem")
end
function mcl.farmland_tick(x, y, z, name)
    local above = engine.get_block_name(x, y + 1, z)
    if above ~= "air" and engine.is_opaque(x, y + 1, z) then engine.set_block(x, y, z, "dirt") return end
    if watered(x, y, z) then
        engine.set_block_meta(x, y, z, "farmland_wet", 7)
    elseif name == "farmland_wet" then
        local left = (tonumber(engine.get_metadata(x, y, z)) or 1) - 1
        if left > 0 then engine.set_block_meta(x, y, z, "farmland_wet", left)
        else engine.set_block(x, y, z, "farmland") end
    elseif not planted(above) then
        engine.set_block(x, y, z, "dirt")
    end
end
engine.register_random_tick({ label = "farmland wets and dries", nodenames = { "farmland", "farmland_wet" },
    action = mcl.farmland_tick })

-- jumping or falling onto farmland tramples it back to dirt: players, and any creature bigger than 0.512 cubic blocks.
-- As in Java, the further the fall the surer: never from half a block, always from a block and a half.
local function tramples(fell) return math.random() < fell - 0.5 end
function mcl.world_cmd.trample(who, x, y, z)
    x, y, z = math.floor(tonumber(x) or 0), math.floor(tonumber(y) or 0), math.floor(tonumber(z) or 0)
    if not farmland(engine.get_block_name(x, y, z)) then return end
    engine.set_block(x, y, z, "dirt")
    local above = engine.get_block_name(x, y + 1, z)
    if planted(above) then
        engine.set_block(x, y + 1, z, "air")
        engine.drop_item(above:find("^wheat_") and "wheat_seeds" or above:find("^beetroot") and "beetroot_seeds"
            or above:find("^carrot") and "carrot" or above:find("^potato") and "potato"
            or above:find("melon") and "melon_seeds" or "pumpkin_seeds", 1, x + 0.5, y + 1.3, z + 0.5)
    end
end
local peak
local before_trample = on_update
function on_update(dt, ...)
    if mcl.playing() and engine.is_in_game() then
        local p = engine.get_player_state()
        local px, py, pz = engine.get_player_position()
        if p and px then
            if p.flying or p.feet_fluid or p.gliding then peak = nil
            elseif not p.on_ground then peak = math.max(peak or py, py)
            else
                if peak and tramples(peak - py) then
                    local x, y, z = math.floor(px), math.floor(py - 0.5), math.floor(pz)
                    if farmland(engine.get_block_name(x, y, z)) then mcl.ask_world("trample", x, y, z) end
                end
                peak = nil
            end
        end
    end
    if before_trample then return before_trample(dt, ...) end
end

-- creatures: watch each one big enough for the end of a fall
registry.on_mods_loaded(function()
    local living = {}
    for _, t in ipairs({ mcl.passenger_kinds or {}, mcl.summonable or {} }) do
        for name in pairs(t) do living[name:find(":") and name or ("mcl:" .. name)] = true end
    end
    for name in pairs(living) do
        local def = entities._defs[name]
        local box = def and def.hitbox
        if box and box[1] * box[1] * box[2] > 0.512 and def.on_step then
            local step = def.on_step
            def.on_step = function(self, dt)
                step(self, dt)
                if not self:is_alive() or (self.data and self.data.baby) or self.baby then return end
                local x, y, z = self:get_pos()
                if self:is_on_ground() then
                    local from = self.trample_top
                    self.trample_top = nil
                    if from and tramples(from - y) and engine.get_shared("gamerule.mobGriefing") ~= "false" then
                        local bx, by, bz = math.floor(x), math.floor(y - 0.5), math.floor(z)
                        if farmland(engine.get_block_name(bx, by, bz)) then mcl.world_cmd.trample(nil, bx, by, bz) end
                    end
                else
                    self.trample_top = math.max(self.trample_top or y, y)
                end
            end
        end
    end
end)

local wheat = {}
for i = 0, 7 do
    wheat[i] = "wheat_" .. i
    engine.register_block(wheat[i], 1, 1, 1, "mcl_wheat_stage" .. i .. ".png", nil, {
        description = "Wheat", pattern = "plantlike", walkable = false, transparent = true,
        cutout = true, hardness = 0, drops = "", pick = "wheat_seeds", in_creative = false,
        selection_box = { 0, 0, 0, 1, (i + 1) / 8, 1 },                  -- (1.9: grows with the plant)
    })
end
mcl.item("wheat", "Wheat")
mcl.item("wheat_seeds", "Wheat Seeds")
mcl.item("bread", "Bread")

local previous_hoe = on_use_hoe
function on_use_hoe(x, y, z, block, ...)
    if block == "coarse_dirt" then                  -- (1.8) the hoe only loosens it: a second pass makes farmland
        engine.set_block(x, y, z, "dirt")
        mcl.sound("default_dig_crumbly", { x + 0.5, y + 1, z + 0.5 }, 0.8)
        if not engine.is_creative() then tools.wear(hotbar.get_active_slot(), 1) end
        return true
    end
    if (block == "grass" or block == "dirt" or block == "snowy_grass") then
        local above = engine.get_block_name(x, y + 1, z)
        if above == "air" or above == "tall_grass" or above == "fern" then
            if above ~= "air" then engine.set_block(x, y + 1, z, "air") end
            engine.set_block(x, y, z, "farmland")
            mcl.sound("default_dig_crumbly", { x + 0.5, y + 1, z + 0.5 }, 0.8)
            if not engine.is_creative() then tools.wear(hotbar.get_active_slot(), 1) end
            return true
        end
    end
    if previous_hoe then return previous_hoe(x, y, z, block, ...) end
    return false
end

engine.register_item_use("wheat_seeds", function(pointed)
    local u = pointed.under
    if not u or not farmland(u.name) or engine.get_block_name(u.x, u.y + 1, u.z) ~= "air" then return false end
    engine.set_block(u.x, u.y + 1, u.z, wheat[0])
    consume_held()
    return true
end)

engine.register_random_tick({
    label = "wheat grows",
    nodenames = { wheat[0], wheat[1], wheat[2], wheat[3], wheat[4], wheat[5], wheat[6] },
    action = function(x, y, z, name)
        if not mcl.crop_grows(x, y, z) then return end
        if engine.get_light_level(x, y, z) < 9 then return end
        engine.set_block(x, y, z, wheat[tonumber(name:sub(-1)) + 1])
    end,
})

engine.register_block("tall_grass", 120, 190, 80, "mcl_grass.png", nil, {
    description = "Grass", pattern = "plantlike", walkable = false, transparent = true,
    cutout = true, tint = true, hardness = 0, drops = "",
})

engine.register_block("fern", 120, 190, 80, "mcl_fern.png", nil, {
    description = "Fern", pattern = "plantlike", walkable = false, transparent = true,
    cutout = true, tint = true, hardness = 0, drops = "",
})

mcl.shaped("bread", 1, { "www" }, { w = "wheat" })

-- ---- door ----
-- (1.8) a door of every wood. Oak's blocks keep their old names (door_bottom, door_top) so worlds stay whole.
mcl.DOORS = {}              -- block name -> { item = , half = "bottom" | "top", bottom = , top = }
local KINDS = { { "", "oak", "Oak", "planks" }, { "birch_", "birch", "Birch", "birch_planks" },
                { "spruce_", "spruce", "Spruce", "spruce_planks" }, { "jungle_", "jungle", "Jungle", "jungle_planks" },
                { "acacia_", "acacia", "Acacia", "acacia_planks" }, { "dark_oak_", "dark_oak", "Dark Oak", "dark_oak_planks" },
                { "crimson_", "crimson", "Crimson", "crimson_planks" }, { "warped_", "warped", "Warped", "warped_planks" } }
for _, k in ipairs(KINDS) do
    local prefix, wood, label, planks = k[1], k[2], k[3], k[4]
    local item = wood .. "_door"
    mcl.item(item, label .. " Door", "mcl_" .. item .. ".png")
    for _, half in ipairs({ "bottom", "top" }) do
        local name = prefix .. "door_" .. half
        mcl.DOORS[name] = { item = item, half = half, bottom = prefix .. "door_bottom", top = prefix .. "door_top" }
        engine.register_block(name, 1, 1, 1, "mcl_" .. item .. "_" .. half .. ".png", nil, {
            description = label .. " Door", pattern = "door", hardness = 2, tool = "axe", drops = "",
            pick = item, in_creative = false,
        })
    end
    mcl.shaped(item, 3, { "pp", "pp", "pp" }, { p = planks })
end

-- 0 north, 1 east, 2 south, 3 west: the way from the player to a block
local function facing_to(x, z)
    local px, _, pz = engine.get_player_position()
    local dx, dz = x + 0.5 - px, z + 0.5 - pz
    if math.abs(dx) > math.abs(dz) then return dx > 0 and 1 or 3 end
    return dz > 0 and 2 or 0
end

-- (1.9) which side a new door hangs from: opposite a door already beside it (a double door), else the side of the
-- square that was clicked. -> 16 for a right-hand hinge, 0 for a left.
local AHEAD = { [0] = { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }
function mcl.door_hinge(a, f, pointed)
    local d = AHEAD[f % 4]
    local lx, lz = d[2], -d[1]                                       -- left, for whoever is placing it
    local function door(s)
        local n = engine.get_block_name(a.x + lx * s, a.y, a.z + lz * s)
        if not n:find("door_bottom", 1, true) or n:find("trapdoor", 1, true) then return nil end
        local m = engine.get_metadata(a.x + lx * s, a.y, a.z + lz * s)
        return (m & 3) == f % 4 and (m & 16) or nil
    end
    if door(1) == 0 then return 16 end
    if door(-1) == 16 then return 0 end
    local p = pointed.point
    if p and (p.x - (a.x + 0.5)) * lx + (p.z - (a.z + 0.5)) * lz < -0.02 then return 16 end
    return 0
end

for _, k in ipairs(KINDS) do
    local item, bottom, top = k[2] .. "_door", k[1] .. "door_bottom", k[1] .. "door_top"
    engine.register_item_use(item, function(pointed)
        local a = pointed.above
        if not pointed.under or not a or not mcl.holds(a.x, a.y - 1, a.z) then return false end
        if not engine.is_replaceable(a.x, a.y, a.z) or not engine.is_replaceable(a.x, a.y + 1, a.z) then return false end
        local f = facing_to(a.x, a.z)
        f = f + mcl.door_hinge(a, f, pointed)
        mcl.sound("default_place_node_hard", { a.x + 0.5, a.y + 0.5, a.z + 0.5 }, 0.8)
        engine.set_block_meta(a.x, a.y, a.z, bottom, f)
        engine.set_block_meta(a.x, a.y + 1, a.z, top, f + 8)
        consume_held()
        return true
    end)
end

mcl.shaped("ladder", 3, { "s s", "sss", "s s" }, { s = "stick" })
engine.register_block("ladder", 1, 1, 1, "mcl_ladder.png", nil, {
    description = "Ladder", model = "models/mcl_ladder.json", rotation = "facing", walkable = true, hardness = 0.4,
    tool = "axe", transparent = true, cutout = true,
    selection_box = { 0, 0, 0.8125, 1, 1, 1 }, collision_box = true,      -- (1.2.1) a thin box against the wall
})

-- A ladder hangs on a wall. meta = the way it faces (0 north, 1 east, 2 south, 3 west); its wall is behind it.
local BEHIND = { [0] = { 0, 1 }, [1] = { -1, 0 }, [2] = { 0, -1 }, [3] = { 1, 0 } }
local function on_wall(x, y, z, facing)
    return engine.is_opaque(x + BEHIND[facing][1], y, z + BEHIND[facing][2])
end
local function wall_facing(x, y, z, first)
    if on_wall(x, y, z, first) then return first end
    for f = 0, 3 do if on_wall(x, y, z, f) then return f end end
end
engine.register_abm({ label = "ladders need their wall", nodenames = { "ladder" }, interval = 1, chance = 1,
    action = function(x, y, z, name, meta)
        local now = (tonumber(meta) or 0) % 4
        if on_wall(x, y, z, now) then return end
        local f = wall_facing(x, y, z, now)
        if f then engine.set_block_meta(x, y, z, "ladder", f) return end
        engine.set_block(x, y, z, "air")
        if not engine.is_creative() then engine.drop_item("ladder", 1, x + 0.5, y + 0.3, z + 0.5) end
    end })

local previous_placed = on_block_placed
function on_block_placed(x, y, z, block, player, ...)
    if block == "ladder" then
        -- on the wall you're looking at; with no wall anywhere beside it, it goes back in your hand
        local look = engine.get_player_look()
        if not mcl.mine(player) then
            local input = engine.player_input(player)
            look = input and input.yaw or 0
        end
        local yaw = math.rad(look)
        local dx, dz = math.cos(yaw), math.sin(yaw)
        local looking = math.abs(dx) > math.abs(dz) and (dx > 0 and 3 or 1) or (dz > 0 and 0 or 2)
        local f = wall_facing(x, y, z, looking)
        if f then
            engine.set_block_meta(x, y, z, "ladder", f)
        else
            engine.set_block(x, y, z, "air")
            if not mcl.player_creative(player) then mcl.tell(player, "give", "ladder", 1) end
        end
    end
    if previous_placed then return previous_placed(x, y, z, block, player, ...) end
end

local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    if mcl.authority() and not mcl.player_creative(player) then
        local function drop(item, n) engine.drop_item(item, n, x + 0.5, y + 0.3, z + 0.5) end
        local stage = block:match("^wheat_(%d)$")
        local more = 0                                                    -- (1.9: 12/7 on average)
        for _ = 1, 3 do if math.random() < 4 / 7 then more = more + 1 end end
        if stage == "7" then drop("wheat", 1) if more > 0 then drop("wheat_seeds", more) end
        elseif stage then drop("wheat_seeds", 1) end
        if (block == "tall_grass" or block == "fern") and math.random(4) == 1 then drop("wheat_seeds", 1) end
        if mcl.DOORS[block] then drop(mcl.DOORS[block].item, 1) end
    end
    local d = mcl.DOORS[block]
    if d and mcl.authority() then             -- (the host takes the other half away)
        local yy, other = d.half == "bottom" and y + 1 or y - 1, d.half == "bottom" and d.top or d.bottom
        if engine.get_block_name(x, yy, z) == other then engine.set_block(x, yy, z, "air") end
    end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if not sneaking and not repeat_click then
        local d = mcl.DOORS[block]
        if d then
            local other = d.half == "bottom" and y + 1 or y - 1
            local open = engine.get_metadata(x, y, z) & 4 ~= 0
            mcl.sound(open and "doors_door_close" or "doors_door_open", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
            for _, yy in ipairs({ y, other }) do
                local name = engine.get_block_name(x, yy, z)
                if name == d.bottom or name == d.top then
                    local meta = engine.get_metadata(x, yy, z)
                    engine.set_block_meta(x, yy, z, name, meta ~ 4)        -- bit 4: open
                end
            end
            return true
        end
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

-- ---- sign (from the base mod's sign library) ----
signs.register("oak_sign", { replaces = true, texture = "mcl_planks.png", inventory_image = "mcl_oak_sign.png",
    description = "Sign" })
mcl.shaped("oak_sign", 3, { "ppp", "ppp", " s " }, { p = "planks", s = "stick" })

-- 1.8: ocean monuments. One to a stretch of deep ocean: a hall of prismarine under the water with a wing on either
-- side, lit by sea lanterns. An elder guardian waits in each wing and one in the top chamber; in the middle, eight
-- blocks of gold sealed in dark prismarine; wet sponges under the roof of one wing.
local ST = mcl.structures
local CELL = 512

-- an elder guardian's place: nothing to see, and the guardian is there once somebody comes near
engine.register_block("elder_seed", 1, 1, 1, "mcl_barrier_block.png", nil, {
    description = "Elder Guardian's Place", walkable = false, transparent = true, cutout = true, hardness = -1,
    drops = "", in_creative = false })
engine.register_abm({ label = "elder guardians arrive", nodenames = { "elder_seed" }, interval = 1, chance = 1,
    run_at_every_load = true,
    action = function(x, y, z)
        if entities.spawn("mcl:elder_guardian", x + 0.5, y, z + 0.5) then engine.set_block(x, y, z, "water") end
    end })

local function plan(rx, rz)
    local r = ST.stream(rx, rz, 910)
    local x, z
    for _ = 1, 20 do                                   -- somewhere deep, with sea all round
        local tx, tz = rx * CELL + 80 + r(0, CELL - 160), rz * CELL + 80 + r(0, CELL - 160)
        local function deep(b) return b:find("^deep_.*ocean$") ~= nil end
        if deep(mcl.terrain.biome(tx, tz)) then
            local wet = true
            for _, o in ipairs({ { -16, -16 }, { 16, -16 }, { -16, 16 }, { 16, 16 }, { 0, -16 }, { -16, 0 }, { 0, 16 }, { 16, 0 } }) do
                if not deep(mcl.terrain.biome(tx + o[1], tz + o[2])) then wet = false break end      -- (1.9)
            end
            for _, o in ipairs({ { -28, -28 }, { 28, -28 }, { -28, 28 }, { 28, 28 }, { 0, 28 }, { 28, 0 } }) do
                local b = mcl.terrain.biome(tx + o[1], tz + o[2])
                if not b:find("ocean$") then wet = false break end
            end
            if wet then x, z = tx, tz break end
        end
    end
    if not x then return nil end
    local sea = world_tuning and world_tuning().sea or 62
    local P = ST.plan()
    local function box(x1, y1, z1, x2, y2, z2, b, opt) P.box(x + x1, y1, z + z1, x + x2, y2, z + z2, b, opt) end
    local y = sea - 23
    local function room(x1, z1, x2, z2, y1, y2)        -- brick walls, floor and roof, full of water
        box(x1, y1, z1, x2, y2, z2, "prismarine_bricks")
        box(x1 + 1, y1 + 1, z1 + 1, x2 - 1, y2 - 1, z2 - 1, "water")
    end
    box(-22, y - 1, -18, 22, y, 18, "prismarine")
    for px = -20, 20, 8 do                             -- legs down to the sea bed
        for pz = -16, 16, 8 do box(px, y - 10, pz, px + 1, y - 2, pz + 1, "prismarine_bricks") end
    end
    room(-11, -13, 11, 13, y, y + 12)                  -- the hall
    room(-22, -9, -11, 9, y, y + 8)                    -- the wings
    room(11, -9, 22, 9, y, y + 8)
    room(-6, -7, 6, 7, y + 12, y + 17)                 -- the top chamber
    box(-4, y + 18, -5, 4, y + 18, 5, "dark_prismarine")
    box(-2, y + 19, -2, 2, y + 19, 2, "prismarine_bricks")
    box(0, y + 20, 0, 0, y + 20, 0, "sea_lantern")
    box(-2, y + 1, -13, 2, y + 5, -13, "water")        -- the front door
    for _, s in ipairs({ -11, 11 }) do box(s, y + 1, -2, s, y + 4, 2, "water") end
    box(-1, y + 12, 3, 1, y + 12, 5, "water")          -- up to the top chamber
    for _, pz in ipairs({ -13, 13 }) do                -- a dark band and a row of lanterns
        box(-11, y + 7, pz, 11, y + 7, pz, "dark_prismarine")
        for px = -9, 9, 6 do box(px, y + 9, pz, px, y + 9, pz, "sea_lantern") end
    end
    for _, px in ipairs({ -22, -11, 11, 22 }) do
        for _, pz in ipairs({ -9, 9 }) do
            box(px, y + 1, pz, px, y + 9, pz, "prismarine")
            box(px, y + 5, pz, px, y + 5, pz, "sea_lantern")
        end
    end
    for _, px in ipairs({ -7, 7 }) do                  -- pillars in the hall
        for pz = -7, 7, 7 do
            box(px, y + 1, pz, px, y + 11, pz, "prismarine_bricks")
            box(px, y + 4, pz, px, y + 4, pz, "sea_lantern")
        end
    end
    box(-2, y + 1, -2, 2, y + 5, 2, "dark_prismarine")  -- the treasure
    box(-1, y + 2, -1, 0, y + 3, 0, "gold_block")
    local side = r() < 0.5 and -14 or 14                -- wet sponges under the roof of one wing
    box(math.min(side, side + (side < 0 and -5 or 5)), y + 7, -5, math.max(side, side + (side < 0 and -5 or 5)), y + 7, 5,
        "wet_sponge", { chance = 0.45, salt = 912 })
    for _, at in ipairs({ { -16, y + 3, 0 }, { 16, y + 3, 0 }, { 0, y + 14, 0 } }) do
        box(at[1], at[2], at[3], at[1], at[2], at[3], "elder_seed")
    end
    P.centre = { x, y + 2, z }
    return P
end

ST.add({ key = "om", size = CELL, reach = 40, make = plan, names = { "monument" }, group = "monuments" })
mcl.structure_names = mcl.structure_names or {}
mcl.structure_names.monument = true

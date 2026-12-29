-- Melons and pumpkin stems (Beta 1.8). Seeds go on farmland; a full-grown stem puts a melon or pumpkin on the
-- ground beside it, bends to it, and grows another once that one is picked.

engine.register_block("melon", 1, 1, 1,
    { top = "mcl_melon_top.png", bottom = "mcl_melon_top.png", sides = "mcl_melon_side.png" }, nil,
    { description = "Melon", hardness = 1, tool = "axe", drops = "", pick = "melon" })

mcl.item("melon_slice", "Melon Slice")
mcl.item("melon_seeds", "Melon Seeds")
mcl.item("pumpkin_seeds", "Pumpkin Seeds")
mcl.shaped("melon", 1, { "mmm", "mmm", "mmm" }, { m = "melon_slice" })
mcl.shaped("melon_seeds", 1, { "m" }, { m = "melon_slice" })
mcl.shaped("pumpkin_seeds", 4, { "p" }, { p = "pumpkin" })

-- which way the fruit lies from an attached stem: meta 0 west, 1 north, 2 east, 3 south
local SIDES = { [0] = { -1, 0 }, [1] = { 0, -1 }, [2] = { 1, 0 }, [3] = { 0, 1 } }
local SOIL = { farmland = true, farmland_wet = true, dirt = true, grass = true, snowy_grass = true }

local KINDS = { melon = "melon", pumpkin = "pumpkin" }        -- stem kind -> the fruit block
local STEMS = {}                                              -- block name -> { kind, stage }
local growing, attached = {}, {}

for kind, fruit in pairs(KINDS) do
    local label = kind == "melon" and "Melon Stem" or "Pumpkin Stem"
    local seeds = kind .. "_seeds"
    for i = 0, 7 do
        local name = kind .. "_stem_" .. i
        STEMS[name] = { kind = kind, stage = i }
        growing[#growing + 1] = name
        engine.register_block(name, 1, 1, 1, "mcl_" .. name .. ".png", nil, {
            description = label, pattern = "plantlike", walkable = false, transparent = true, cutout = true,
            hardness = 0, drops = "", pick = seeds, in_creative = false,
            selection_box = { 0.375, 0, 0.375, 0.625, (i + 1) / 8, 0.625 },      -- (1.9: grows with the stem)
        })
    end
    local bent = kind .. "_stem_attached"
    STEMS[bent] = { kind = kind, stage = 7, bent = true }
    attached[#attached + 1] = bent
    engine.register_block(bent, 1, 1, 1, "mcl_" .. bent .. ".png", nil, {
        description = label, walkable = false, transparent = true, cutout = true, waterloggable = false,
        hardness = 0, drops = "", pick = seeds, in_creative = false, rotation = "facing",
        selection_box = { 0.25, 0, 0.25, 0.75, 0.7, 0.75 },
        model = { textures = { s = "mcl_" .. bent }, elements = { { from = { 0, 0, 8 }, to = { 16, 16, 8 }, faces = {
            south = { texture = "#s", uv = { 16, 0, 0, 16 } }, north = { texture = "#s", uv = { 0, 0, 16, 16 } } } } } },
    })

    engine.register_item_use(seeds, function(pointed)
        local u = pointed.under
        if not u or not mcl.is_farmland(u.name) or engine.get_block_name(u.x, u.y + 1, u.z) ~= "air" then return false end
        engine.set_block(u.x, u.y + 1, u.z, kind .. "_stem_0")
        if not engine.is_creative() then
            local slot = hotbar.get_active_slot()
            local item, count = hotbar.get_slot(slot)
            if count > 1 then hotbar.set_slot(slot, item, count - 1) else hotbar.set_slot(slot, "air", 0) end
        end
        return true
    end)
end

-- a full stem tries one side: open air over soil takes the fruit
local function bear(x, y, z, kind)
    local fruit = KINDS[kind]
    for f = 0, 3 do                                            -- one fruit at a time
        if engine.get_block_name(x + SIDES[f][1], y, z + SIDES[f][2]) == fruit then return false end
    end
    local f = math.random(0, 3)
    local fx, fz = x + SIDES[f][1], z + SIDES[f][2]
    if engine.get_block_name(fx, y, fz) ~= "air" or not SOIL[engine.get_block_name(fx, y - 1, fz)] then return false end
    engine.set_block(fx, y, fz, fruit)
    engine.set_block_meta(x, y, z, kind .. "_stem_attached", f)
    return true
end

local function grow(x, y, z, name, steps)
    local s = STEMS[name]
    if not s or s.bent then return end
    if s.stage < 7 then engine.set_block(x, y, z, s.kind .. "_stem_" .. math.min(7, s.stage + steps))
    else bear(x, y, z, s.kind) end
end

engine.register_random_tick({ label = "melon and pumpkin stems grow", nodenames = growing,
    action = function(x, y, z, name)
        if not mcl.crop_grows(x, y, z) or engine.get_light_level(x, y, z) < 9 then return end
        if math.random() < 0.5 then grow(x, y, z, name, 1) end
    end })

local function drop_seeds(x, y, z, kind, stage)
    -- three goes at a seed, likelier the riper the stem
    local n = 0
    for _ = 1, 3 do if math.random(15) <= stage + 1 then n = n + 1 end end
    if n > 0 then engine.drop_item(kind .. "_seeds", n, x + 0.5, y + 0.3, z + 0.5) end
end

-- a picked fruit leaves a straight stem again; a stem without its farmland comes up
local all = {}
for _, n in ipairs(growing) do all[#all + 1] = n end
for _, n in ipairs(attached) do all[#all + 1] = n end
engine.register_abm({ label = "stems keep up with their fruit and soil", nodenames = all, interval = 1, chance = 1,
    action = function(x, y, z, name, meta)
        local s = STEMS[name]
        if not mcl.is_farmland(engine.get_block_name(x, y - 1, z)) then
            engine.set_block(x, y, z, "air")
            if not engine.is_creative() then drop_seeds(x, y, z, s.kind, s.stage) end
        elseif s.bent then
            local side = SIDES[(tonumber(meta) or 0) % 4]
            if engine.get_block_name(x + side[1], y, z + side[2]) ~= KINDS[s.kind] then
                engine.set_block(x, y, z, s.kind .. "_stem_7")
            end
        end
    end })

local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    if mcl.authority() and not mcl.player_creative(player) then
        if block == "melon" then engine.drop_item("melon_slice", math.random(3, 7), x + 0.5, y + 0.3, z + 0.5)
        elseif STEMS[block] then drop_seeds(x, y, z, STEMS[block].kind, STEMS[block].stage) end
    end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end

-- bone meal (mcl_dyes)
for _, name in ipairs(growing) do
    mcl.fertile[name] = function(x, y, z) grow(x, y, z, name, math.random(2, 5)) end
end

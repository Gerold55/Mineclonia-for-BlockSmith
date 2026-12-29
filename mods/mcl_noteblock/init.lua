-- Note block: right-click raises the note (25 of them) and plays it; punching and redstone play it.
-- The block underneath picks the instrument.
local furnaces = require("furnaces")

engine.register_block("note_block", 1, 1, 1, "mcl_note_block.png", nil,
    { description = "Note Block", hardness = 0.8, tool = "axe", groups = { wood = 1 },
      on_punch = function(pos) mcl.ask_world("note", pos.x, pos.y, pos.z, false) end })
mcl.shaped("note_block", 1, { "ppp", "prp", "ppp" }, { p = "planks", r = "redstone" })
furnaces.register_fuel("note_block", 15)

local function instrument(x, y, z)
    local under = engine.get_block_name(x, y - 1, z)
    if under == "oak_slab" or under == "birch_slab" or under == "spruce_slab" or under:find("plank") or under:find("log") or under == "crafting_table" or under == "note_block" then return "bass_guitar" end
    if under == "iron_block" then return "xylophone_metal" end       -- (1.14's six)
    if under == "soul_sand" then return "cowbell" end
    if under == "pumpkin" or under == "carved_pumpkin" then return "didgeridoo" end
    if under == "emerald_block" then return "squarewave" end
    if under == "hay_bale" then return "banjo" end
    if under == "glowstone" then return "piano_digital" end
    if under == "bone_block" then return "xylophone_wood" end            -- (1.12's five)
    if under == "gold_block" then return "bell" end
    if under == "clay" then return "flute" end
    if under == "packed_ice" then return "chime" end
    if under:find("wool") then return "guitar" end
    if under == "sand" or under == "gravel" or under == "soul_sand" then return "snare" end
    if under:find("glass") then return "hit" end
    if under:find("stone") or under:find("cobble") or under:find("ore") or under:find("brick")
        or under == "obsidian" or under == "netherrack" or under == "bedrock" then return "bass_drum" end
    return "piano_digital"
end

-- sparks in the note's colour, running round the colour wheel as the note rises
local function colour_of(note)
    local function part(shift)
        return math.floor(math.max(0, math.sin((note / 24 + shift) * 2 * math.pi)) * 0.65 * 255 + 0.35 * 255)
    end
    return string.format("#%02x%02x%02x", part(0), part(1 / 3), part(2 / 3))
end

function mcl.game_cmd.note(x, y, z, note)
    if particles and particles.spawn then
        particles.spawn({ pos = { x + 0.5, y + 1.2, z + 0.5 }, texture = "mcl_note_particle.png",
            velocity = { 0, 0.6, 0 }, gravity = 0, life = 0.7, size = 0.32, glow = true, color = colour_of(note) })
    end
end

local function play(x, y, z)
    if engine.get_block_name(x, y + 1, z) ~= "air" then return end     -- it needs room above, as in Minecraft
    local note = (tonumber(engine.get_metadata(x, y, z)) or 0) % 25
    mcl.sound("mesecons_noteblock_" .. instrument(x, y, z), { x + 0.5, y + 0.5, z + 0.5 }, 1, 2 ^ ((note - 12) / 12))
    mcl.tell_all("note", x, y, z, note)
end

function mcl.world_cmd.note(who, x, y, z, tune)
    if engine.get_block_name(x, y, z) ~= "note_block" or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    if tune then
        engine.set_block_meta(x, y, z, "note_block", ((tonumber(engine.get_metadata(x, y, z)) or 0) + 1) % 25)
    end
    play(x, y, z)
end
mcl.redstone_triggers.note_block = play

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if block == "note_block" and not sneaking then
        if not repeat_click then mcl.ask_world("note", x, y, z, true) end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

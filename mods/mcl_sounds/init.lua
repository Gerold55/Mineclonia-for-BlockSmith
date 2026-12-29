-- Sounds from Mineclonia's mcl_sounds (see LICENSE_SOUNDS.txt). The sets and their volumes follow
-- Mineclonia's; the engine plays them for footsteps, digging, breaking and placing.

mcl = mcl or {}
mcl.sounds = {}

local function s(name, gain) return { name = name, gain = gain } end
local default = { dig = s("default_dig_oddly_breakable_by_hand", 0.5), dug = s("default_dug_node", 0.25),
                  place = s("default_place_node_hard", 1.0) }
local function set(foot, dug, dig, place)
    return { footstep = foot, dug = dug or default.dug, dig = dig or default.dig, place = place or default.place }
end

local soft = s("default_place_node", 1.0)
mcl.sounds.sets = {
    stone  = set(s("default_hard_footstep", 0.2), s("default_hard_footstep", 1.0), s("default_dig_cracky", 0.5)),
    metal  = set(s("default_metal_footstep", 0.2), s("default_dug_metal", 0.5), s("default_dig_metal", 0.5),
                 s("default_place_node_metal", 0.5)),
    dirt   = set(s("default_dirt_footstep", 0.25), s("default_dirt_footstep", 1.0), s("default_dig_crumbly", 0.4), soft),
    sand   = set(s("default_sand_footstep", 0.05), s("default_sand_footstep", 0.15), s("default_dig_crumbly", 0.4), soft),
    gravel = set(s("default_gravel_footstep", 0.1), s("default_gravel_dug", 0.75), s("default_gravel_dig", 0.35), soft),
    wood   = set(s("default_wood_footstep", 0.15), s("default_wood_footstep", 1.0), s("default_dig_choppy", 0.4)),
    leaves = set(s("default_grass_footstep", 0.13), s("default_grass_footstep", 0.43), s("default_dig_snappy", 0.4), soft),
    wool   = set(s("mcl_sounds_cloth", 0.2), s("mcl_sounds_cloth", 0.8), s("mcl_sounds_cloth", 0.8), s("mcl_sounds_cloth", 0.8)),
    glass  = set(s("default_glass_footstep", 0.25), s("default_break_glass", 0.5), s("default_dig_cracky", 0.5)),
    snow   = set(s("pedology_snow_soft_footstep", 0.4), s("pedology_snow_soft_footstep", 1.0), s("pedology_snow_soft_footstep", 1.0), soft),
    ice    = set(s("default_ice_footstep", 0.08), s("default_ice_dug", 0.35), s("default_ice_dig", 0.35)),
    water  = set(s("default_water_footstep", 0.13), s("mcl_sounds_dug_water", 0.4), nil, s("mcl_sounds_place_node_water", 0.4)),
    lava   = set(s("default_place_node_lava", 0.3), s("default_place_node_lava", 1.0), nil, s("default_place_node_lava", 1.0)),
    -- (1.13: ours, made by tools/make_sounds.py)
    coral    = set(s("mcl_made_coral", 0.3), s("mcl_made_coral", 1.0), s("mcl_made_coral", 0.6), s("mcl_made_coral", 1.0)),
    wetgrass = set(s("mcl_made_wetgrass", 0.25), s("mcl_made_wetgrass", 1.0), s("mcl_made_wetgrass", 0.5), s("mcl_made_wetgrass", 0.9)),
}

-- First match wins; names are matched as plain text.
local rules = {
    { "dead_bush", "leaves" }, { "dead_", "stone" }, { "coral_block", "coral" }, { "coral", "wetgrass" }, { "kelp", "wetgrass" }, { "seagrass", "wetgrass" },
    { "sea_pickle", "wetgrass" },
    { "prismarine", "stone" }, { "andesite", "stone" }, { "diorite", "stone" }, { "granite", "stone" }, { "barrier", "stone" },
    { "sea_lantern", "glass" }, { "slime_block", "snow" }, { "banner", "wood" }, { "iron_trapdoor", "metal" },
    { "anvil", "metal" }, { "bell", "metal" }, { "water", "water" }, { "lava", "lava" }, { "glass", "glass" }, { "wool", "wool" }, { "bed", "wool" },
    { "rail", "metal" }, { "iron_door", "metal" }, { "wire_", "stone" }, { "button", "stone" }, { "plate_stone", "stone" }, { "plate_wood", "wood" }, { "lever", "wood" }, { "painting", "wood" }, { "sponge", "leaves" }, { "leaves", "leaves" }, { "sapling", "leaves" }, { "flower", "leaves" },
    { "allium", "leaves" }, { "azure_bluet", "leaves" }, { "orchid", "leaves" }, { "oxeye", "leaves" }, { "tulip", "leaves" },
    { "lilac", "leaves" }, { "peony", "leaves" }, { "rose_bush", "leaves" }, { "sunflower", "leaves" }, { "double_grass", "leaves" }, { "podzol", "dirt" },
    { "dandelion", "leaves" }, { "poppy", "leaves" }, { "mushroom_block", "wood" }, { "mushroom_stem", "wood" }, { "iron_bars", "metal" }, { "vine", "leaves" }, { "mushroom", "leaves" }, { "tall_grass", "leaves" }, { "fern", "leaves" },
    { "wheat", "leaves" }, { "sugar_cane", "leaves" },
    { "stairs_birch", "wood" }, { "stairs_spruce", "wood" }, { "stairs_jungle", "wood" }, { "jungle_slab", "wood" }, { "ender_chest", "stone" }, { "tripwire_hook", "wood" }, { "tripwire", "wool" }, { "emerald_block", "metal" },
    { "sandstone", "stone" }, { "gravel", "gravel" }, { "sand", "sand" }, { "snow_", "snow" }, { "ice", "ice" },
    { "fence", "wood" }, { "bookshelf", "wood" }, { "jukebox", "wood" }, { "oak_slab", "wood" }, { "birch_slab", "wood" }, { "spruce_slab", "wood" }, { "repeater", "stone" }, { "note_block", "wood" }, { "cake", "wool" }, { "dispenser", "stone" }, { "lapis_block", "metal" }, { "netherrack", "stone" }, { "soul_sand", "sand" }, { "glowstone", "glass" }, { "obsidian", "stone" }, { "mossy", "stone" }, { "spawner", "metal" }, { "_stem_", "leaves" }, { "melon", "wood" }, { "pumpkin", "wood" }, { "jack_o", "wood" },
    { "snowy_grass", "dirt" }, { "farmland", "dirt" }, { "farmland_wet", "dirt" }, { "dirt", "dirt" }, { "grass", "dirt" }, { "clay", "dirt" },
    { "gold_block", "metal" }, { "iron_block", "metal" }, { "diamond_block", "metal" },
    { "crafting", "wood" }, { "chest", "wood" }, { "door", "wood" }, { "ladder", "wood" }, { "sign", "wood" },
    { "log", "wood" }, { "plank", "wood" }, { "torch", "wood" }, { "_wood", "wood" }, { "cactus", "wool" }, { "tnt", "leaves" },
    { "stone", "stone" }, { "cobble", "stone" }, { "ore", "stone" }, { "brick", "stone" }, { "bedrock", "stone" },
    { "furnace", "stone" }, { "obsidian", "stone" },
}

function mcl.sounds.material(name)
    for _, r in ipairs(rules) do
        if name:find(r[1], 1, true) then return r[2] end
    end
end

registry.on_mods_loaded(function()
    for _, name in ipairs(engine.list_blocks()) do
        local def = engine.get_block_def(name)
        if def and not def.item then
            local mat = mcl.sounds.material(name)
            if mat then engine.override_block(name, { sounds = mcl.sounds.sets[mat] }) end
        end
    end
end)

-- a sound at the player's own ears
function mcl.sounds.play(name, gain)
    if sound and sound.play then sound.play(name, { gain = gain or 1 }) end
end

if tools and tools.register_on_break then
    tools.register_on_break(function() mcl.sounds.play("default_tool_breaks", 0.8) end)
end

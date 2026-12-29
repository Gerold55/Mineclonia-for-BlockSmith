-- /playsound for command blocks, for maps brought over from Minecraft.
--   up to 1.8:  /playsound <sound> <who> [x y z] [volume] [pitch]
--   1.9 on:     /playsound <sound> <source> <who> [x y z] [volume] [pitch]

-- Minecraft sound names (matched in order, "." and ":" read as "_") -> this game's sounds
local LIKE = {
    { "explode", "tnt_explode" }, { "tnt", "tnt_ignite" }, { "thunder", "lightning_thunder" }, { "rain", "weather_rain" },
    { "levelup", "mcl_experience_level_up" }, { "orb", "mcl_experience" }, { "click", "mesecons_button_push" },
    { "anvil", "default_dug_metal" }, { "fizz", "fire_extinguish_flame" }, { "ignite", "fire_flint_and_steel" },
    { "fire_fire", "fire_fire" }, { "splash", "watersplash" }, { "swim", "watersplash" }, { "glass", "default_break_glass" },
    { "chest.-open", "default_chest_open" }, { "chest.-clos", "default_chest_close" },
    { "door.-open", "doors_door_open" }, { "door.-clos", "doors_door_close" },
    { "piston.-out", "piston_extend" }, { "piston.-extend", "piston_extend" }, { "piston", "piston_retract" },
    { "firework", "mcl_bows_firework" }, { "bow", "mcl_bows_bow_shoot" }, { "eat", "mcl_hunger_bite" },
    { "burp", "mcl_hunger_eat" }, { "drink", "mcl_potions_drinking" }, { "break", "default_tool_breaks" },
    { "pop", "item_drop_pickup" }, { "bell", "mcl_made_bell" }, { "cave", "mcl_made_cave" },
    { "bass_drum", "mesecons_noteblock_bass_drum" }, { "basedrum", "mesecons_noteblock_bass_drum" },
    { "note.-_bd$", "mesecons_noteblock_bass_drum" }, { "snare", "mesecons_noteblock_snare" },
    { "note.-_hat", "mesecons_noteblock_hit" }, { "note.-bass", "mesecons_noteblock_bass_guitar" },
    { "note.-bell", "mesecons_noteblock_bell" }, { "note.-chime", "mesecons_noteblock_chime" },
    { "note.-flute", "mesecons_noteblock_flute" }, { "note.-guitar", "mesecons_noteblock_guitar" },
    { "note", "mesecons_noteblock_piano_digital" },
    { "wither.-spawn", "mobs_mc_wither_spawn" }, { "dragon", "mobs_mc_ender_dragon_attack" },
    { "enderm.-portal", "mobs_mc_enderman_teleport_src" }, { "enderm.-teleport", "mobs_mc_enderman_teleport_src" },
    { "portal", "mcl_portals_teleport" }, { "ghast.-fireball", "mobs_fireball" }, { "ghast.-shoot", "mobs_mc_ghast_shot" },
    { "ghast", "mobs_mc_ghast_hurt" }, { "zombie.-death", "mobs_mc_zombie_death" }, { "zombie.-hurt", "mobs_mc_zombie_hurt" },
    { "zombie", "mobs_mc_zombie_growl" }, { "wolf.-bark", "mobs_mc_wolf_bark" }, { "wolf", "mobs_mc_wolf_growl" },
    { "cat", "mobs_mc_cat_idle" }, { "cow", "mobs_mc_cow" }, { "pig", "mobs_pig" }, { "sheep", "mobs_sheep" },
    { "chicken", "mobs_mc_chicken_buck" }, { "villager", "mobs_mc_villager" }, { "spider", "mobs_mc_spider_random" },
    { "skeleton", "mobs_mc_skeleton_random" }, { "creeper", "mobs_mc_creeper_hurt" }, { "horse", "mobs_mc_horse_random" },
    { "bat", "mobs_mc_bat_idle" }, { "blaze", "mobs_mc_blaze_breath" }, { "witch", "mobs_mc_witch_random" },
    { "hurt", "player_damage" }, { "record", "mcl_jukebox_track_1" }, { "music", "mcl_music_day" },
}

local function translate(word)
    local text = tostring(word):lower():gsub("^minecraft:", ""):gsub("[%.:]", "_")
    for _, pair in ipairs(LIKE) do
        if text:find(pair[1]) then return pair[2] end
    end
end
mcl.playsound_name = translate

local SOURCES = { master = 1, music = 1, record = 1, weather = 1, block = 1, hostile = 1, neutral = 1, player = 1,
    ambient = 1, voice = 1 }

local function coord(word, here)
    if not word then return nil end
    if word:sub(1, 1) == "~" then return here + (tonumber(word:sub(2)) or 0) end
    return tonumber(word)
end

function mcl.commands.playsound(a, at)
    local name = translate(a[1] or "")
    if not name then return false, "no sound like " .. tostring(a[1]) end
    local i = SOURCES[a[2] or ""] and 3 or 2
    local who = mcl.select_players(a[i] or "@p", at)
    local x, y, z = coord(a[i + 1], at[1]), coord(a[i + 2], at[2]), coord(a[i + 3], at[3])
    local gain, pitch = tonumber(a[i + 4]), tonumber(a[i + 5])
    gain = gain and math.max(0, math.min(gain, 1)) or 1
    if pitch then pitch = math.max(0.5, math.min(pitch, 2)) end
    if x and y and z then
        mcl.sound(name, { x, y, z }, gain, pitch)
    else
        for _, p in ipairs(who) do mcl.sound(name, { p.x, p.y, p.z }, gain, pitch) end
        if #who == 0 then return false, "nobody matched" end
    end
    return true, "played " .. name
end

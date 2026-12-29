-- Sounds of our own (tools/make_sounds.py), and the noises of caves.
local random = math.random

-- witches' voices are picked by name like every other mob's
mcl.found_sounds = mcl.found_sounds or {}
for _, name in ipairs({ "mobs_mc_witch_random", "mobs_mc_witch_hurt", "mobs_mc_witch_death",
    "mobs_mc_illusioner_random", "mobs_mc_illusioner_hurt", "mobs_mc_illusioner_death" }) do
    mcl.found_sounds[#mcl.found_sounds + 1] = name
end

for _, kind in ipairs({ "fox", "panda", "ravager" }) do                 -- (1.14)
    for _, event in ipairs({ "random", "hurt", "death" }) do
        mcl.found_sounds[#mcl.found_sounds + 1] = "mobs_mc_" .. kind .. "_" .. event
    end
end

-- now and then, to a player in the dark under the ground: something far off (1.10 added two more)
local CAVE = { "mcl_made_cave", "mcl_made_cave", "mcl_made_cave", "mobs_eerie" }     -- (mcl_made_cave: six of them)
local wait, look = 60, 0
local function dark_underground()
    if not mcl.playing() or (mcl.in_nether and mcl.in_nether()) then return false end
    local x, y, z = engine.get_player_position()
    if not y or y > 58 then return false end
    local sun, r, g, b = engine.get_light(math.floor(x), math.floor(y + 1.6), math.floor(z))
    return (sun or 15) == 0 and math.max(r or 0, g or 0, b or 0) <= 7
end
events.on("update", function(e)
    wait = wait - (e.dt or 0)
    look = look - (e.dt or 0)
    if wait > 0 or look > 0 then return end
    look = 2
    if not dark_underground() then return end
    local x, y, z = engine.get_player_position()
    local name = CAVE[random(#CAVE)]
    if sound and sound.play and sound.exists(name) then
        sound.play(name, { pos = { x + random(-8, 8), y + random(-3, 3), z + random(-8, 8) }, gain = 0.8, max_distance = 32 })
    end
    wait = 60 + random() * 120
end)

-- (1.13) under the water, the sea has noises of its own
local deep = 2
events.on("update", function(e)
    if not mcl.playing() then return end
    local state = engine.get_player_state and engine.get_player_state()
    if not (state and state.head_fluid == "water") then deep = 1 return end
    deep = deep - (e.dt or 0)
    if deep > 0 then return end
    deep = 8 + random() * 10
    if sound and sound.play and sound.exists("mcl_made_water_ambient") then sound.play("mcl_made_water_ambient", { gain = 0.7 }) end
end)

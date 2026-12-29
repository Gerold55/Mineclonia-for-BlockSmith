-- Music while you play, as in Minecraft: a quiet piece now and then with long silences between, one set
-- for day, one for night and one for the Nether. It follows the Music volume. "/music" plays one now.
if not (sound and sound.play_music) then return end

local FIRST, GAP = { 1, 1 }, { 120, 300 }          -- seconds before the first piece, and between pieces
local LOUD = 0.15                                  -- well under the mobs and blocks: it is background
local SETS = { day = "mcl_music_day", night = "mcl_music_night", nether = "mcl_music_nether", water = "mcl_music_water" }

local wait, on, was_nether      -- on: the piece now playing (nil between pieces)

local function place()
    if mcl.in_nether() then return "nether" end
    local state = engine.get_player_state and engine.get_player_state()      -- (1.13: under water, its own pieces)
    if state and state.head_fluid == "water" then return "water" end
    local t = sky.get_time()
    return (t < 0.5 or t >= 0.98) and "night" or "day"
end

local function quiet_for(range) wait, on = math.random(range[1], range[2]), nil end

local function start()
    local name = SETS[place()]
    if not sound.exists(name) then quiet_for(GAP) return end
    if sound.play_music(name, { fade = 3, loop = false, gain = LOUD }) then on = name else quiet_for(GAP) end
end

local function stop(fade)
    if on then sound.stop_music(fade or 2); on = nil end
end

local was_playing = false
local previous_update = on_update
function on_update(dt, ...)
    if mcl.playing() and engine.get_player_name() ~= "" then
        if not was_playing then
            was_playing, was_nether = true, mcl.in_nether()
            sound.stop_music(3)                          -- the title music fades away
            quiet_for(FIRST)
        end
        local step = math.min(dt, 0.25)
        if mcl.in_nether() ~= was_nether then            -- another place, other music
            was_nether = not was_nether
            stop()
            quiet_for(FIRST)
        end
        if mcl.jukebox_playing and mcl.jukebox_playing() then
            stop(1)                                      -- a disc has the floor
            if not wait then quiet_for(GAP) end
        elseif on then
            if sound.get_music() ~= on then quiet_for(GAP) end      -- it has finished
        else
            wait = (wait or 0) - step
            if wait <= 0 then wait = nil; start() end
        end
    else
        was_playing = false
    end
    if previous_update then return previous_update(dt, ...) end
end

if chat and chat.register_command and events and events.on then
    chat.register_command("music", "/music [stop]", "Plays some music now, or stops it")
    events.on("chat_command", function(e)
        local word, rest = tostring(e and e.text or ""):gsub("^/", ""):match("^(%S+)%s*(%S*)")
        if word ~= "music" then return end
        if e.handle then e:handle() end
        stop(1)
        if rest == "stop" then quiet_for(GAP) else wait = nil; start() end
    end)
end

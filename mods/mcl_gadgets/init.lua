-- Compass, clock, jukebox and music discs.

local floor = math.floor

mcl.item("compass", "Compass", "mcl_compass_16.png")
mcl.item("clock", "Clock", "mcl_clock_00.png")
mcl.shaped("compass", 1, { " i ", "iri", " i " }, { i = "iron_ingot", r = "redstone" })
mcl.shaped("clock", 1, { " g ", "grg", " g " }, { g = "gold_ingot", r = "redstone" })

-- ---- faces that move ----
mcl.live_icon = mcl.live_icon or {}

-- the needle points to where the world began
function mcl.compass_frame()
    if mcl.in_nether and mcl.in_nether() then return floor(ui.get_time() * 23) % 32 end        -- no north there
    local x, z = mcl.load("mcl:world_spawn"):match("^(%S+) (%S+)")
    local px, _, pz = engine.get_player_position()
    local yaw = engine.get_player_look()
    local bearing = math.deg(math.atan((tonumber(z) or 8) - pz, (tonumber(x) or 8) - px))
    return (16 + floor((bearing - yaw) % 360 / 11.25 + 0.5)) % 32          -- frame 16 is straight ahead
end

-- the sun or moon on the dial is where the sky's is: frame 0 is noon
function mcl.clock_frame()
    if mcl.in_nether and mcl.in_nether() then return floor(ui.get_time() * 41) % 64 end
    return floor((sky.get_time() - 0.75) % 1 * 64 + 0.5) % 64
end

mcl.live_icon.compass = function() return string.format("mcl_compass_%02d.png", mcl.compass_frame()) end
mcl.live_icon.clock = function() return string.format("mcl_clock_%02d.png", mcl.clock_frame()) end

local previous_hud = render_hud
function render_hud(W, H, ...)
    if previous_hud then previous_hud(W, H, ...) end
    local bx, by, bw = hotbar.get_rect(W, H)
    if not bx then return end
    local u = bw / 669                                  -- one pixel of the engine's hotbar grid
    for i = 1, hotbar.get_slot_count() do
        local live = mcl.live_icon[hotbar.get_slot(i)]
        if live then ui.draw_image(live(i), bx + (3 + 74 * (i - 1) + 5) * u, by + 8 * u, 64 * u, 64 * u) end
    end
end

-- ---- music discs and the jukebox ----
local DISCS = { "The Evil Sister", "The Energetic Rat", "Eastern Feeling", "Minetest", "Soaring Over the Sea",
                "Winter Feeling", "Synthgroove", "The Clueless Frog",
                "Gilded Stomp" }                                     -- (1.16: the bastion's disc, made for this game)
for i, title in ipairs(DISCS) do
    mcl.item("disc_" .. i, "Music Disc - " .. title, "mcl_disc_" .. i .. ".png")
    mcl.stack_size["disc_" .. i] = 1
end

engine.register_block("jukebox", 1, 1, 1,
    { top = "mcl_jukebox_top.png", bottom = "mcl_jukebox_side.png", sides = "mcl_jukebox_side.png" }, nil,
    { description = "Jukebox", hardness = 2, tool = "axe" })
mcl.shaped("jukebox", 1, { "ppp", "pdp", "ppp" }, { p = "planks", d = "diamond" })

local playing = {}          -- "x,y,z" -> sound handle

local function stop(key)
    if playing[key] then sound.stop(playing[key]); playing[key] = nil end
end
function mcl.jukebox_playing()
    for _, h in pairs(playing) do if sound.is_playing(h) then return true end end
    return false
end

function mcl.game_cmd.juke_stop(x, y, z) stop(x .. "," .. y .. "," .. z) end
function mcl.game_cmd.juke_play(x, y, z, disc, who)
    local n = tonumber(disc:match("^disc_(%d)$"))
    local key = x .. "," .. y .. "," .. z
    stop(key)
    if sound and sound.play and sound.exists("mcl_jukebox_track_" .. n) then
        playing[key] = sound.play("mcl_jukebox_track_" .. n, { pos = { x + 0.5, y + 0.5, z + 0.5 }, max_distance = 48, group = "music" })
    end
    if hud and hud.actionbar and mcl.mine(who) then hud.actionbar(engine.get_player_name(), "Now playing: " .. DISCS[n]) end
end

local function eject(x, y, z)
    local key = x .. "," .. y .. "," .. z
    local disc = engine.get_storage("mcl:juke:" .. key) or ""
    if disc == "" then return false end
    engine.set_storage("mcl:juke:" .. key, "")
    mcl.tell_all("juke_stop", x, y, z)
    engine.drop_item(disc, 1, x + 0.5, y + 1.1, z + 0.5)
    return true
end

function mcl.world_cmd.juke(who, x, y, z, disc)
    if engine.get_block_name(x, y, z) ~= "jukebox" or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    if eject(x, y, z) or not tostring(disc):match("^disc_%d$") then return end
    engine.set_storage("mcl:juke:" .. x .. "," .. y .. "," .. z, disc)
    mcl.tell_all("juke_play", x, y, z, disc, who)
    if not mcl.player_creative(who) then mcl.tell(who, "use_held", disc) end
end

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if block == "jukebox" and not sneaking then
        if not repeat_click then mcl.ask_world("juke", x, y, z, held:match("^disc_%d$") and held or "") end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, ...)
    if block == "jukebox" and mcl.authority() then eject(x, y, z) end
    if previous_broken then return previous_broken(x, y, z, block, ...) end
end

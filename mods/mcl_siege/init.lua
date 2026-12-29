-- Zombie sieges (1.2). At midnight there is one chance in ten that a siege is coming: if a player is in a
-- village, twenty zombies are tried for on the dark ground round one spot in it. /siege starts one at once.
local floor, random = math.floor, math.random
local MIDNIGHT = 0.25
local due, raid, last = false, nil, nil

local function spot(x, y, z)                    -- the ground at x, z near height y with room to stand
    for gy = y + 8, y - 8, -1 do
        if engine.is_opaque(x, gy, z) then
            if engine.get_block_name(x, gy + 1, z) == "air" and engine.get_block_name(x, gy + 2, z) == "air" then return gy + 1 end
            return nil
        end
    end
end

local function start(light_matters)
    if not mcl.village_at or difficulty.peaceful() then return false end
    for _, p in ipairs(entities.get_players()) do
        local key, centre = mcl.village_at(p.x, p.z)
        if key and (p.x - centre[1]) ^ 2 + (p.z - centre[3]) ^ 2 < 64 * 64 then
            for _ = 1, 10 do
                local a, far = random() * math.pi * 2, 14 + random() * 18
                local x, z = floor(centre[1] + math.cos(a) * far), floor(centre[3] + math.sin(a) * far)
                if spot(x, floor(centre[2]), z) then
                    raid = { x = x, y = floor(centre[2]), z = z, left = 20, wait = 0, dark = light_matters,
                             to = { centre[1] + 0.5, centre[3] + 0.5 } }
                    return true
                end
            end
        end
    end
    return false
end

local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not (mcl.playing() and mcl.authority()) then return end
    local t = sky.get_time()
    if last and last < MIDNIGHT and t >= MIDNIGHT and t < MIDNIGHT + 0.05 then due = random() < 0.1 end
    last = t
    if due then
        if t > 0.5 then due = false                        -- sunrise: not tonight
        elseif not raid and start(true) then due = false end
    end
    if not raid then return end
    raid.wait = raid.wait - dt
    if raid.wait > 0 then return end
    raid.wait, raid.left = 0.15, raid.left - 1
    for _ = 1, 10 do
        local x, z = raid.x + random(-8, 8), raid.z + random(-8, 8)
        local y = spot(x, raid.y, z)
        if y and (not raid.dark or engine.get_light_level(x, y, z) <= 7) then
            entities.spawn("mcl:zombie", x + 0.5, y, z + 0.5, { siege = raid.to })
            break
        end
    end
    if raid.left <= 0 then raid = nil end
end

function mcl.world_cmd.siege(who)
    if not (mcl.mine(who) or mcl.player_creative(who)) then return end
    if not start(false) then mcl.tell(who, "siege_none") end
end
function mcl.game_cmd.siege_none() chat.send("You are not in a village.", 1, 0.6, 0.4) end
chat.register_command("siege", "/siege", "Starts a zombie siege on the village you are in")
local previous_chat = on_chat_command
function on_chat_command(text, ...)
    if text:match("^/?siege%s*$") then mcl.ask_world("siege") return true end
    if previous_chat then return previous_chat(text, ...) end
    return false
end

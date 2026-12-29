-- The rest of 1.9: two found-only enchantments (Mending, Frost Walker), the skeleton trap, dead bushes that
-- leave sticks.

local floor, sqrt, random, min = math.floor, math.sqrt, math.random, math.min

-- =========================================================================================================
-- MENDING: experience you pick up mends a worn thing you hold or wear, two points of wear for each
-- =========================================================================================================
local function wear_of(meta) return tonumber(tostring(meta or ""):match("wear=(%d+)")) or 0 end
local function mendable(meta) return wear_of(meta) > 0 and (enchantments.read(meta or "").mending or 0) > 0 end
local function mended(meta, by)
    local wear = wear_of(meta) - by
    local rest = meta:gsub("wear=%d+,?", ""):gsub(",$", "")
    if wear <= 0 then return rest end
    return "wear=" .. wear .. (rest ~= "" and "," .. rest or "")
end

function mcl.game_cmd.mend(points)
    points = tonumber(points) or 0
    local can = {}
    local held = hotbar.get_active_slot()
    local name, count, meta = hotbar.get_slot(held)
    if name and name ~= "" and mendable(meta) then
        can[#can + 1] = { meta = meta, set = function(m) hotbar.set_slot(held, name, count, m) end }
    end
    if hotbar.get_offhand then
        local oname, ocount, ometa = hotbar.get_offhand()
        if oname and oname ~= "" and mendable(ometa) then
            can[#can + 1] = { meta = ometa, set = function(m) hotbar.set_offhand(oname, ocount, m) end }
        end
    end
    for i = 1, 4 do
        local slot = mcl.armor.slot(i)
        local s = slot.get()
        if s and mendable(s.meta) then
            can[#can + 1] = { meta = s.meta, set = function(m) slot.set({ name = s.name, count = 1, meta = m }) end }
        end
    end
    if #can == 0 or points < 1 then return end
    -- (1.16) it all goes into mending, one thing after another, before any of it reaches the bar
    local spent = 0
    while #can > 0 and points - spent >= 1 do
        local pick = table.remove(can, random(#can))
        local by = min(wear_of(pick.meta), (points - spent) * 2)
        pick.set(mended(pick.meta, by))
        spent = spent + math.ceil(by / 2)
    end
    mcl.ask_world("mend_cost", spent)             -- (that much goes into the repair, not the bar)
end

local owed = {}
function mcl.world_cmd.mend_cost(who, points)
    points = math.max(0, floor(tonumber(points) or 0))
    points = min(points, owed[who] or 0)
    if points < 1 then return end
    owed[who] = owed[who] - points
    experience.add(who, -points)
end
experience.on_change(function(player, _, _, gained)
    if not mcl.authority() or not gained or gained <= 0 then return end
    local who = player or engine.get_player_name()
    owed[who] = gained
    mcl.tell(who, "mend", gained)
end)

-- =========================================================================================================
-- FROST WALKER: water freezes under the feet of whoever walks over it
-- =========================================================================================================
function mcl.world_cmd.frost(who, level)
    local x, y, z = mcl.player_pos(who)
    if not x then return end
    local r = 2 + math.max(1, min(2, floor(tonumber(level) or 1)))
    local bx, by, bz = floor(x), floor(y - 0.5), floor(z)
    for dx = -r, r do
        for dz = -r, r do
            if dx * dx + dz * dz <= r * r and engine.get_block_name(bx + dx, by, bz + dz) == "water"
               and (tonumber(engine.get_metadata(bx + dx, by, bz + dz)) or 0) == 0
               and engine.get_block_name(bx + dx, by + 1, bz + dz) == "air" then
                engine.set_block(bx + dx, by, bz + dz, "frosted_ice")
            end
        end
    end
end

local frost_wait = 0
local function frost(dt)
    frost_wait = frost_wait - dt
    if frost_wait > 0 then return end
    frost_wait = 0.1
    local boots = mcl.armor.slot(4).get()
    local level = boots and enchantments.read(boots.meta or "").frost_walker or 0
    if level <= 0 then return end
    local p = engine.get_player_state()
    if p and p.on_ground and not p.flying then mcl.ask_world("frost", level) end
end

-- =========================================================================================================
-- THE SKELETON TRAP: lightning now and then leaves a lone skeleton horse; come near and it is four horsemen
-- =========================================================================================================
local TRAP = { easy = 0.002, normal = 0.004, hard = 0.008 }       -- (the harder the game, the likelier; 1.11: a fifth as often)
local function difficulty() return engine.get_shared("gamerule.difficulty") or "normal" end
local strike = mcl.strike
if strike then
    function mcl.strike(x, y, z, ...)
        local r = strike(x, y, z, ...)
        if difficulty() ~= "peaceful" and random() < (TRAP[difficulty()] or 0.02) then
            local horse = entities.spawn("mcl:skeleton_horse", x, y + 1, z, { trap = true })

        end
        return r
    end
end

local function horseman(horse)
    local x, y, z = horse:get_pos()
    local rider = entities.spawn("mcl:skeleton", x, y + 1.2, z,       -- helmeted: the daylight can't touch them
        { gear = { hand = "bow", head = "iron_helmet" } })
    if rider then mcl.seat_rider(rider, horse, 0.9) end
end

local function spring(horse)
    horse.data.trap, horse.data.tame = nil, true
    local x, y, z = horse:get_pos()
    mcl.tell_all("bolt", floor(x), floor(y), floor(z))            -- (the flash and crack only: no fire)
    horseman(horse)
    for _, o in ipairs({ { 2, 0 }, { -2, 1 }, { 0, -2 } }) do
        local other = entities.spawn("mcl:skeleton_horse", x + o[1], y + 0.5, z + o[2], { tame = true })
        if other then horseman(other) end
    end
end

local trap_wait = 0
local function traps(dt)
    trap_wait = trap_wait - dt
    if trap_wait > 0 then return end
    trap_wait = 0.5
    local players = entities.get_players()
    for _, horse in ipairs(entities.get_all("mcl:skeleton_horse")) do
        local x, y, z = horse:get_pos()
        for _, p in ipairs(players) do
            local d = sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2)
            if not mcl.player_creative(p.name) then
                if horse.data.trap and d < 10 then spring(horse) break end
                if #horse:get_children() > 0 and d > 4 and d < 24 then horse:go_to(p.x, p.y, p.z, 5) end   -- the charge
            end
        end
    end
end

-- =========================================================================================================
-- DEAD BUSHES leave sticks behind
-- =========================================================================================================
mcl.on_broken({ "dead_bush" }, function(x, y, z)
    if engine.is_creative() then return end
    local n = random(0, 2)
    if n > 0 then engine.drop_item("stick", n, x + 0.5, y + 0.3, z + 0.5) end
end)

local previous = on_update
function on_update(dt, ...)
    dt = dt or 0
    if mcl.playing() then
        if mcl.authority() then traps(dt) end
        if engine.is_in_game() then frost(dt) end
    end
    if previous then return previous(dt, ...) end
end

-- =========================================================================================================
-- SUPERFLAT "THE VOID": nothing at all, but for a stone platform to start on
-- =========================================================================================================
local function void_world()
    local get = engine.get_storage
    local layers = get and get("world:mapgen_style") == "superflat" and get("world:mapgen_layers") or ""
    return layers ~= "" and layers:gsub("air:%d+", ""):gsub("[,;]", "") == ""
end
local pad_wait = 0
local before_pad = on_update
function on_update(dt, ...)
    pad_wait = pad_wait - (dt or 0)
    if pad_wait <= 0 and mcl.playing() and mcl.authority() then
        pad_wait = 0.2
        if void_world() and mcl.load("mcl:voidpad") == "" then
            for x = -16, 16 do
                for z = -16, 16 do engine.set_block(x, 3, z, (x == 0 and z == 0) and "cobble" or "stone") end
            end
            if engine.get_block_name(16, 3, 16) == "stone" and engine.get_block_name(-16, 3, -16) == "stone" then
                mcl.save("mcl:voidpad", "1")
                mcl.save("mcl:spawn", "0.5 4.1 0.5")
                for _, p in ipairs(entities.get_players()) do mcl.move_player(p.name, 0.5, 4.1, 0.5) end
            end
        end
    end
    if before_pad then return before_pad(dt, ...) end
end

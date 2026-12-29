-- Patrols, Bad Omen, raids and Hero of the Village (1.14). A raid captain killed leaves you an ill omen; carrying it
-- into a village calls a raid on it, wave after wave. See the last one off and the village thinks the world of you.
local effects = require("effects")
local random, floor, min, max = math.random, math.floor, math.min, math.max
local cos, sin, pi = math.cos, math.sin, math.pi

local OMEN, HERO = "mcl:bad_omen", "mcl:hero_of_the_village"
local OMEN_TIME, HERO_TIME = 6000, 2400
local function difficult() return difficulty and difficulty.get and difficulty.get() or "normal" end
-- days since the world began (the villagers restock by it too)
function mcl.day_count() return sky.get_day and math.floor(sky.get_day()) or 0 end

-- ---- who has which: the world keeps count, each player's own game shows the effect ----
local omen, hero = {}, {}                                  -- name -> { level, left }

effects.register(OMEN, { title = "Bad Omen", color = { 0.04, 0.38, 0.21 }, harmful = true,
    on_remove = function(c) if not mcl.quiet_omen then mcl.ask_world("omen_gone") end end })      -- (milk)
effects.register(HERO, { title = "Hero of the Village", color = { 0.27, 0.85, 0.35 } })
function mcl.game_cmd.omen(level)
    mcl.quiet_omen = true
    effects.remove(nil, OMEN)
    mcl.quiet_omen = nil
    if tonumber(level) and tonumber(level) > 0 then effects.apply(nil, OMEN, { duration = OMEN_TIME, level = tonumber(level) }) end
end
function mcl.game_cmd.hero(level, time)
    effects.apply(nil, HERO, { duration = tonumber(time) or HERO_TIME, level = tonumber(level) or 1 })
end
function mcl.world_cmd.omen_gone(who) omen[who] = nil end

function mcl.set_bad_omen(who, level)
    level = max(0, min(5, floor(level or 0)))
    omen[who] = level > 0 and { level = level, left = OMEN_TIME } or nil
    mcl.tell(who, "omen", level)
end
function mcl.set_hero(who, level)
    hero[who] = { level = level, left = HERO_TIME }
    mcl.tell(who, "hero", level, HERO_TIME)
    if mcl.grant then mcl.grant(who, "adventure/hero_of_the_village") end
end
function mcl.hero_level(who) return hero[who] and hero[who].level or 0 end
function mcl.bad_omen_level(who) return omen[who] and omen[who].level or 0 end

-- ---- raids ----
local raids = {}                                           -- village key -> raid
local count = 0
-- what comes in each wave: { pillagers, vindicators, ravagers, evokers, witches }, as the wiki's tables have it
-- Minecraft's waves: { pillager, vindicator, ravager, evoker, witch, then ravagers ridden by a pillager, a
-- vindicator, an evoker }, each a number or { fewest, most }. "extra" is the wave a stronger omen adds.
local WAVES = {
    easy = {
        { { 4, 5 } }, { { 3, 4 }, { 2, 3 } }, { { 3, 4 }, { 0, 1 }, 1 },
        extra = { { 3, 4 }, { 0, 1 }, 1 } },
    normal = {
        { { 4, 5 }, { 0, 1 } }, { { 3, 4 }, { 2, 3 } }, { { 3, 4 }, { 0, 1 }, 1, 0, { 0, 1 } },
        { { 4, 5 }, { 1, 2 }, 0, 0, 3 }, { { 4, 5 }, { 4, 5 }, 0, 1, { 0, 1 }, 1 },
        extra = { { 4, 5 }, { 4, 5 }, { 0, 1 }, 1, { 0, 1 }, 1 } },
    hard = {
        { { 4, 6 }, { 0, 2 } }, { { 3, 5 }, { 2, 4 } }, { { 3, 5 }, { 0, 2 }, 1, 0, { 0, 1 } },
        { { 4, 6 }, { 1, 3 }, 0, 0, 3 }, { { 4, 6 }, { 4, 6 }, 0, 1, { 0, 1 }, 1 },
        { { 4, 6 }, { 2, 4 }, 0, 1, { 0, 1 } }, { { 2, 4 }, { 5, 7 }, 0, 2, { 1, 2 }, 0, 1, 1 },
        extra = { { 2, 4 }, { 5, 7 }, 0, 2, { 1, 2 }, { 0, 1 }, 1, 1 } },
}
local KIND = { "mcl:pillager", "mcl:vindicator", "mcl:ravager", "mcl:evoker", "mcl:witch" }
local RIDERS = { [6] = "mcl:pillager", [7] = "mcl:vindicator", [8] = "mcl:evoker" }

local function composition(raid, wave)
    local t = WAVES[raid.difficulty]
    local base = wave > #t and t.extra or t[wave]
    local n = {}
    for k = 1, 8 do
        local v = base[k] or 0
        n[k] = type(v) == "table" and random(v[1], v[2]) or v
    end
    return n
end

-- somewhere to stand, well out from the middle
local function ground(x, z, from)
    for y = from + 24, from - 16, -1 do
        local under = engine.get_block_name(x, y - 1, z)
        if under ~= "air" and under ~= "water" and not under:find("leaves") and engine.get_block_name(x, y, z) == "air"
           and engine.get_block_name(x, y + 1, z) == "air" then return y end
    end
end
local function spawn_point(centre)
    for try = 1, 80 do
        local a, far = random() * 2 * pi, try < 50 and 32 + random() * 20 or 14 + random() * 18
        local x, z = floor(centre[1] + cos(a) * far), floor(centre[3] + sin(a) * far)
        local y = ground(x, z, floor(centre[2]))
        if y then return x + 0.5, y, z + 0.5 end
    end
    return centre[1] + 0.5, centre[2] + 2, centre[3] + 0.5
end

local function watchers(raid)
    local out = {}
    for _, p in ipairs(entities.get_players()) do
        if (p.x - raid.centre[1]) ^ 2 + (p.z - raid.centre[3]) ^ 2 < 96 * 96 then out[p.name] = p end
    end
    return out
end
local function bar(raid, text, part)
    local now = watchers(raid)
    for name in pairs(now) do
        if not raid.shown[name] then hud.bossbar(name, raid.id, text, part, "#d02a2a") raid.shown[name] = true
        else hud.update(name, raid.id, { text = text, progress = part }) end
    end
    for name in pairs(raid.shown) do
        if not now[name] then hud.hide(name, raid.id) raid.shown[name] = nil end
    end
end
local function finish(key)
    local raid = raids[key]
    for name in pairs(raid.shown) do hud.hide(name, raid.id) end
    for _, m in ipairs(raid.mobs) do
        if m.e:is_alive() then m.e.data.raid, m.e.data.goal = nil, nil end
    end
    raids[key] = nil
end

local function send_wave(raid)
    raid.wave = raid.wave + 1
    local n = composition(raid, raid.wave)
    local x, y, z = spawn_point(raid.centre)
    local goal = { raid.centre[1], raid.centre[2], raid.centre[3] }
    raid.mobs, raid.total = {}, 0
    local captain = true
    local function add(kind, i)
        local e = entities.spawn(kind, x + (i % 3) - 1, y + 0.1, z + floor(i / 3) - 1,
            { raid = raid.key, goal = goal, captain = kind == "mcl:pillager" and captain or nil })
        if e then
            e.data.raid, e.data.goal = raid.key, goal
            if kind == "mcl:pillager" then captain = false end
            e:set_persistent(true)
            local hp = e:get_health()
            raid.mobs[#raid.mobs + 1] = { e = e, hp = hp }
            raid.total = raid.total + hp
        end
        return e
    end
    for k = 1, #KIND do
        for i = 1, n[k] do add(KIND[k], i) end
    end
    local seats = 0
    for k = 6, 8 do
        for _ = 1, n[k] do                                  -- ravager riders
            seats = seats + 1
            local mount, rider = add("mcl:ravager", seats), add(RIDERS[k], seats)
            if mount and rider then mcl.seat_rider(rider, mount, 2.1) end
        end
    end
    -- the horn, from the way they come
    for name, p in pairs(watchers(raid)) do
        local dx, dz = x - p.x, z - p.z
        local far = max(1, math.sqrt(dx * dx + dz * dz))
        mcl.sound("mcl_made_raid_horn", { p.x + dx / far * 13, p.y + 1, p.z + dz / far * 13 }, 2.5)
    end
    for _, v in ipairs(entities.in_radius(raid.centre[1], raid.centre[2], raid.centre[3], 96, "mcl:villager")) do v.alarm = 20 end
end

function mcl.start_raid(centre, level, key)
    key = key or (floor(centre[1]) .. "," .. floor(centre[3]))
    if raids[key] or difficult() == "peaceful" then return false end
    local d = difficult()
    d = WAVES[d] and d or "normal"
    count = count + 1
    raids[key] = { key = key, id = "mcl:raid" .. count, centre = centre, level = max(1, level or 1), difficulty = d,
                   waves = #WAVES[d] + ((level or 1) > 1 and 1 or 0), wave = 0, cooldown = 15, warmup = 15, mobs = {},
                   total = 0, heroes = {}, shown = {}, age = 0 }
    if mcl.ring_bell then
        for _, v in ipairs(entities.in_radius(centre[1], centre[2], centre[3], 96, "mcl:villager")) do v.alarm = 20 end
    end
    return raids[key]
end
function mcl.raid_near(x, z)
    for _, raid in pairs(raids) do
        if (x - raid.centre[1]) ^ 2 + (z - raid.centre[3]) ^ 2 < 96 * 96 then return raid end
    end
end

-- a plain ball of a random colour, for a villager with open sky above
local function celebrate(v)
    local x, y, z = v:get_pos()
    local bx, bz = floor(x), floor(z)
    for up = floor(y) + 2, floor(y) + 48 do
        if engine.get_block_name(bx, up, bz) ~= "air" then return end
    end
    if not (mcl.launch_firework and mcl.firework_star_meta) then return end
    local star = tools.read_data(mcl.firework_star_meta(0, 0, 2 ^ random(0, 15))).fx
    mcl.launch_firework(x, y + 1.6, z, tools.with_data(tools.with_data("", "flight", random(1, 3)), "stars", star))
end

local function raid_step(key, raid, dt)
    if not next(watchers(raid)) then                        -- (it waits for someone to come back)
        for name in pairs(raid.shown) do hud.hide(name, raid.id) raid.shown[name] = nil end
        return
    end
    raid.age = raid.age + dt
    if raid.done then
        if raid.party and raid.party > 0 then
            raid.party, raid.pop = raid.party - dt, (raid.pop or 0) + dt
            if raid.pop >= 1 then
                raid.pop = raid.pop - 1
                for _, v in ipairs(entities.in_radius(raid.centre[1], raid.centre[2], raid.centre[3], 96, "mcl:villager")) do
                    if random() < 0.095 then celebrate(v) end   -- (0.5 in 100 each tick)
                end
            end
        end
        if raid.done < 20 and raid.done - dt <= 20 and raid.party then
            for name in pairs(raid.shown) do hud.hide(name, raid.id) raid.shown[name] = nil end
        end
        raid.done = raid.done - dt
        if raid.done <= 0 then finish(key) end
        return
    end
    local folk = entities.in_radius(raid.centre[1], raid.centre[2], raid.centre[3], 96, "mcl:villager")
    if #folk == 0 or difficult() == "peaceful" or raid.age > 2400 then
        raid.done = 8
        bar(raid, "Raid - Defeat", 0)
        return
    end
    local alive, health = 0, 0
    for _, m in ipairs(raid.mobs) do
        if m.e:is_alive() and m.e:get_health() > 0 then alive, health = alive + 1, health + max(0, m.e:get_health()) end
    end
    if alive == 0 then
        if raid.wave >= raid.waves then
            raid.done = 30
            bar(raid, "Raid - Victory", 0)
            for name in pairs(raid.heroes) do
                mcl.set_hero(name, raid.level)
                if mcl.stat then mcl.stat(name, "raid_win") end
            end
            raid.party = 30                                  -- (the village lets off fireworks)
            for _, v in ipairs(folk) do
                v.alarm = nil
                local x, y, z = v:get_pos()
                mcl.tell_all("hearts", x, y + 2.2, z)
            end
            return
        end
        raid.cooldown = raid.cooldown - dt
        bar(raid, "Raid", max(0, min(1, 1 - raid.cooldown / raid.warmup)))
        if raid.cooldown <= 0 then
            raid.cooldown, raid.warmup = 15, 15
            send_wave(raid)
        end
        return
    end
    raid.nudge = (raid.nudge or 0) - dt
    if raid.nudge <= 0 then                                 -- keep them coming in
        raid.nudge = 4
        for _, m in ipairs(raid.mobs) do
            local e = m.e
            if e:is_alive() and e.name ~= "mcl:pillager" and e.name ~= "mcl:ravager"
               and e:distance_to(raid.centre[1], raid.centre[2], raid.centre[3]) > 18 and e:path_state() ~= "following" then
                local x, y, z = e:get_pos()
                local dx, dz = raid.centre[1] - x, raid.centre[3] - z
                local far = max(1, math.sqrt(dx * dx + dz * dz))
                e:go_to(x + dx / far * 10, y, z + dz / far * 10, 2.4)
            end
        end
    end
    bar(raid, alive < 3 and ("Raid - " .. alive .. (alive == 1 and " raider left" or " raiders left")) or "Raid",
        min(1, health / max(1, raid.total)))
end

-- the bell shows them up
if mcl.on_bell then
    table.insert(mcl.on_bell, function(x, y, z)
        for _, raid in pairs(raids) do
            for _, m in ipairs(raid.mobs) do
                if m.e:is_alive() and m.e.set_glowing and m.e:distance_to(x, y, z) < 48 then
                    m.e:set_glowing(true)
                    m.glow = 3
                end
            end
        end
    end)
end

-- a captain's death is an ill omen; in a raid, whoever fells a raider is remembered
local previous_death = mcl.on_raider_death
function mcl.on_raider_death(self, killer)
    if previous_death then previous_death(self, killer) end
    if type(killer) ~= "string" or killer == "" then return end
    local raid = self.data.raid and raids[self.data.raid]
    if raid then raid.heroes[killer] = true return end
    if self.data.captain and mcl.grant then mcl.grant(killer, "adventure/voluntary_exile") end
    if self.data.captain then mcl.set_bad_omen(killer, mcl.bad_omen_level(killer) + 1) end
end

-- ---- patrols ----
local patrol_wait = 600 + random() * 60
-- patrols only turn up where the light of torches and the like is 8 or less
local LAMPS = { torch = 14, glowstone = 15, lantern = 15, sea_lantern = 15, jack_o_lantern = 15, lit_pumpkin = 15,
    redstone_torch = 7, end_rod = 14, campfire = 15, beacon = 15, redstone_lamp_on = 15, furnace_lit = 13,
    smoker_lit = 13, blast_furnace_lit = 13, fire = 15, lava = 15, magma_block = 3, sea_pickle = 15 }
local function dim_enough(x, y, z)
    if engine.get_light then
        local _, r, g, b = engine.get_light(x, y, z)
        return max(r, g, b) <= 8
    end
    for dx = -6, 6 do                                        -- (a dedicated server keeps no light: look for lamps)
        for dy = -4, 4 do
            for dz = -6, 6 do
                local far = math.abs(dx) + math.abs(dy) + math.abs(dz)
                local lamp = far <= 6 and LAMPS[engine.get_block_name(x + dx, y + dy, z + dz)]
                if lamp and lamp - far > 8 then return false end
            end
        end
    end
    return true
end

function mcl.send_patrol(p)
    for _ = 1, 16 do
        local x = floor(p.x + (random(2) == 1 and 1 or -1) * random(24, 47))
        local z = floor(p.z + (random(2) == 1 and 1 or -1) * random(24, 47))
        local y = ground(x, z, floor(p.y))
        if y and dim_enough(x, y, z) then
            local goal = { x + random(-120, 120), y, z + random(-120, 120) }
            local n = 1 + random(1, 4)
            for i = 1, n do
                local e = entities.spawn("mcl:pillager", x + 0.5 + (i % 2), y + 0.1, z + 0.5 + floor(i / 2),
                    { patrol = true, goal = goal, captain = i == 1 or nil })
                if e then e.data.patrol, e.data.goal = true, goal end
            end
            return n
        end
    end
    return 0
end

-- ---- gifts for a hero ----
local GIFTS = {
    armorer = { "chainmail_helmet", "chainmail_boots" }, butcher = { "cooked_porkchop", "cooked_chicken", "cooked_beef" },
    cartographer = { "paper", "map_empty" }, cleric = { "redstone", "lapis_lazuli" }, farmer = { "bread", "pumpkin_pie", "cookie" },
    fisherman = { "cooked_fish", "cooked_salmon" }, fletcher = { "arrow" }, leatherworker = { "leather" },
    librarian = { "book" }, mason = { "clay_ball" }, shepherd = { "wool_white", "wool_brown", "wool_black" },
    toolsmith = { "stone_pickaxe", "stone_axe", "stone_shovel", "stone_hoe" },
    weaponsmith = { "stone_axe", "iron_axe" },
}
local function gifts(name, p)
    for _, v in ipairs(entities.in_radius(p.x, p.y, p.z, 5, "mcl:villager")) do
        v.gift_in = v.gift_in or random(1, 6)
        v.gift_in = v.gift_in - 1
        if v.gift_in <= 0 and not v.abed then
            v.gift_in = random(30, 330)
            local pool = v.data.baby and { "poppy" } or GIFTS[v.data.career or ""] or { "wheat_seeds" }
            local item = pool[random(#pool)]
            if (engine.get_block_id(item) or 0) ~= 0 then
                local x, y, z = v:get_pos()
                v:look_at(p.x, p.z)
                engine.drop_item(item, 1, (x + p.x) / 2, y + 1.2, (z + p.z) / 2)
                return item
            end
        end
    end
end

-- ---- the clock ----
local since, slow = 0, 0
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not (mcl.playing() and mcl.authority()) then return end
    dt = dt or 0
    since = since + dt
    if since < 0.25 then return end
    local step = since
    since = 0
    for key, raid in pairs(raids) do
        for _, m in ipairs(raid.mobs) do
            if m.glow then
                m.glow = m.glow - step
                if m.glow <= 0 then m.glow = nil if m.e:is_alive() then m.e:set_glowing(false) end end
            end
        end
        raid_step(key, raid, step)
    end
    slow = slow + step
    if slow < 1 then return end
    local second = slow
    slow = 0
    for who, o in pairs(omen) do o.left = o.left - second if o.left <= 0 then omen[who] = nil end end
    local players = entities.get_players()
    for _, p in ipairs(players) do
        local h = hero[p.name]
        if h then
            h.left = h.left - second
            if h.left <= 0 then hero[p.name] = nil
            elseif not (sky.get_time() < 0.5) then gifts(p.name, p) end
        end
        if omen[p.name] and mcl.village_at and difficult() ~= "peaceful" then
            local key, centre = mcl.village_at(p.x, p.z)
            if key and (p.x - centre[1]) ^ 2 + (p.z - centre[3]) ^ 2 < 64 * 64
               and #entities.in_radius(centre[1], centre[2], centre[3], 96, "mcl:villager") > 0 and not mcl.raid_near(p.x, p.z) then
                local level = omen[p.name].level
                mcl.set_bad_omen(p.name, 0)
                if mcl.start_raid({ centre[1], centre[2] + 1, centre[3] }, level, key) and mcl.stat then mcl.stat(p.name, "raid_trigger") end
            end
        end
    end
    -- patrols: none for the first five days, then one now and again, away from villages
    patrol_wait = patrol_wait - second
    if patrol_wait <= 0 then
        patrol_wait = 600 + random() * 60
        local day = mcl.day_count()
        if day >= 5 and difficult() ~= "peaceful" and random() < 0.2 and #players > 0
           and engine.get_shared("gamerule.doPatrolSpawning") ~= "false" then
            local p = players[random(#players)]
            local key, centre = mcl.village_at and mcl.village_at(p.x, p.z)
            if not (key and (p.x - centre[1]) ^ 2 + (p.z - centre[3]) ^ 2 < 80 * 80) then mcl.send_patrol(p) end
        end
    end
end

-- kept with the world
if mcl.save and mcl.load then
    local json = require("json")
    local saved, loaded = 0, false
    local tick = on_update
    function on_update(dt, ...)
        tick(dt, ...)
        if not (mcl.playing() and mcl.authority()) then return end
        if not loaded then
            loaded = true
            local text = mcl.load("mcl:omens")
            local t = text and text ~= "" and json.decode(text)
            if type(t) == "table" then
                for who, o in pairs(t.omen or {}) do omen[who] = o end
                for who, h in pairs(t.hero or {}) do hero[who] = h end
            end
        end
        saved = saved + (dt or 0)
        if saved > 5 then saved = 0 mcl.save("mcl:omens", json.encode({ omen = omen, hero = hero })) end
    end
end

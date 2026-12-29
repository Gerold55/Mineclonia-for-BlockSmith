-- Fireworks (1.4.6). A star is gunpowder and dye, and says what one burst looks like; a rocket is paper,
-- one to three gunpowder (how high) and up to seven stars. Rockets go up from where they are set off, by hand
-- or by a dispenser, and every player's game draws them. (As in 1.4.6 they hurt nothing.)
--
-- A star's look is kept with the stack as d.fx: shape (0 ball, 1 large ball, 2 star, 3 creeper, 4 burst),
-- extras (1 twinkle + 2 trail), its colours and the colours they fade to, each a set of the sixteen dyes
-- (four hex digits). A rocket keeps d.flight and d.stars (its stars' d.fx, joined with "-").
local floor, random, max, min, sin, cos, pi = math.floor, math.random, math.max, math.min, math.sin, math.cos, math.pi

local RGB = { white = "f0f0f0", orange = "eb8844", magenta = "c354cd", light_blue = "6689d3", yellow = "decf2a",
    lime = "41cd34", pink = "d88198", gray = "434343", light_gray = "ababab", cyan = "287697", purple = "7b2fbe",
    blue = "253192", brown = "51301a", green = "3b511a", red = "b3312c", black = "1e1b1b" }
local ORDER, TITLE = mcl.colours, {}
local BIT = {}
for i, c in ipairs(ORDER) do
    BIT[c] = i - 1
    TITLE[i - 1] = c:gsub("_", " "):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end)
end
local function dye_of(n)
    return n:match("^(.+)_dye$") or (n == "ink_sac" and "black") or (n == "lapis_lazuli" and "blue")
        or (n == "bone_meal" and "white") or (n == "cocoa_beans" and "brown") or nil
end
local SHAPE_ITEM = { fire_charge = 1, gold_nugget = 2, skeleton_skull = 3, wither_skeleton_skull = 3, zombie_head = 3,
    player_head = 3, creeper_head = 3, feather = 4 }
local SHAPE_NAME = { [0] = "Small Ball", "Large Ball", "Star-shaped", "Creeper-shaped", "Burst" }

local function parse(fx)
    local s, e, c, f = tostring(fx or ""):match("^([0-4])([0-3])(%x%x%x%x)(%x*)$")
    if not s then return nil end
    return { shape = tonumber(s), extra = tonumber(e), colours = tonumber(c, 16), fades = #f == 4 and tonumber(f, 16) or 0 }
end
local function code(star)
    return string.format("%d%d%04x%s", star.shape, star.extra, star.colours,
        star.fades > 0 and string.format("%04x", star.fades) or "")
end
local function colours_in(set)
    local out = {}
    for i = 0, 15 do if set & (1 << i) ~= 0 then out[#out + 1] = i end end
    return out
end
local function stars_of(text)
    local out = {}
    for fx in tostring(text or ""):gmatch("[^%-]+") do
        local s = parse(fx)
        if s and #out < 7 then out[#out + 1] = s end
    end
    return out
end

-- ---- the items ----
mcl.item("firework_star", "Firework Star", "mcl_firework_star.png",
    { tinted_image = "mcl_firework_star_overlay.png", tinted_overlay = "mcl_firework_star_base.png" })
mcl.item("firework_rocket", "Firework Rocket", "mcl_firework_rocket.png")
mcl.creative_add("Ingredients", { "firework_star" })
mcl.creative_add("Tools", { "firework_rocket" })

local function star_meta(star, old)
    local meta = tools.with_data(old or "", "fx", code(star))
    local list = colours_in(star.colours)
    if #list > 0 then                       -- the icon takes the mix of its colours
        local rgb = {}
        for i, c in ipairs(list) do
            local h = RGB[ORDER[c + 1]]
            rgb[i] = { tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16) }
        end
        meta = tools.with_data(meta, "color", mcl.armor.mix(rgb))
    end
    return meta
end
mcl.firework_star_meta = function(shape, extra, colours, fades)
    return star_meta({ shape = shape, extra = extra, colours = colours, fades = fades or 0 })
end

local function colour_names(set)
    local t = {}
    for _, c in ipairs(colours_in(set)) do t[#t + 1] = TITLE[c] end
    return table.concat(t, ", ")
end
local function describe(star, lines, pad)
    lines[#lines + 1] = pad .. SHAPE_NAME[star.shape]
    if star.colours > 0 then lines[#lines + 1] = pad .. colour_names(star.colours) end
    if star.fades > 0 then lines[#lines + 1] = pad .. "Fade to " .. colour_names(star.fades) end
    if star.extra & 2 ~= 0 then lines[#lines + 1] = pad .. "Trail" end
    if star.extra & 1 ~= 0 then lines[#lines + 1] = pad .. "Twinkle" end
end
mcl.tooltip_lines[#mcl.tooltip_lines + 1] = function(stack, lines)
    local data = tools.read_data(stack.meta or "")
    if stack.name == "firework_star" then
        local s = parse(data.fx)
        if s then describe(s, lines, "") end
    elseif stack.name == "firework_rocket" then
        lines[#lines + 1] = "Flight Duration: " .. (tonumber(data.flight) or 1)
        for _, s in ipairs(stars_of(data.stars)) do describe(s, lines, "  ") end
    end
end

-- ---- crafting ----
mcl.special_recipes[#mcl.special_recipes + 1] = function(grid, size, metas)
    local powder, paper, glow, diamond, shapes, stars, colours, dyes, other = 0, 0, 0, 0, {}, {}, 0, 0, 0
    for i = 1, size * size do
        local n = grid[i]
        if n ~= "" then
            local d = dye_of(n)
            if d and BIT[d] then colours, dyes = colours | (1 << BIT[d]), dyes + 1
            elseif n == "gunpowder" then powder = powder + 1
            elseif n == "paper" then paper = paper + 1
            elseif n == "glowstone_dust" then glow = glow + 1
            elseif n == "diamond" then diamond = diamond + 1
            elseif SHAPE_ITEM[n] then shapes[#shapes + 1] = SHAPE_ITEM[n]
            elseif n == "firework_star" then stars[#stars + 1] = metas and metas[i] or ""
            else other = other + 1 end
        end
    end
    if other > 0 then return end
    local plain = glow == 0 and diamond == 0 and #shapes == 0
    if paper == 1 and powder >= 1 and powder <= 3 and dyes == 0 and plain then        -- a rocket
        local list = {}
        for i, m in ipairs(stars) do
            local s = parse(tools.read_data(m).fx)
            if not s then return end
            list[i] = code(s)
        end
        local meta = tools.with_data("", "flight", powder)
        if #list > 0 then meta = tools.with_data(meta, "stars", table.concat(list, "-")) end
        return "firework_rocket", 3, meta          -- (1.10: three at a time)
    end
    if paper == 0 and powder == 1 and #stars == 0 and dyes >= 1 and dyes <= 8        -- a star
        and glow <= 1 and diamond <= 1 and #shapes <= 1 then
        return "firework_star", 1, star_meta({ shape = shapes[1] or 0, extra = glow + diamond * 2, colours = colours, fades = 0 })
    end
    if paper == 0 and powder == 0 and #stars == 1 and dyes >= 1 and dyes <= 8 and plain then      -- a fade
        local s = parse(tools.read_data(stars[1]).fx)
        if not s then return end
        s.fades = colours
        return "firework_star", 1, star_meta(s, stars[1])
    end
end

-- ---- in the world ----
-- Where a rocket is at time t (every game works out the same path)
local UP0, UP = 1, 16                -- its speed leaving the ground, and how fast that grows
local function at(x, y, z, vx, vz, t, dir)
    local far = UP0 * t + UP * t * t / 2
    if dir then return x + dir[1] * far, y + dir[2] * far, z + dir[3] * far end
    return x + vx * t * (1 + 1.5 * t), y + far, z + vz * t * (1 + 1.5 * t)
end
mcl.firework_path = at

local function launch(x, y, z, meta, dir)
    local data = tools.read_data(meta or "")
    local flight = max(1, min(3, floor(tonumber(data.flight) or 1)))
    local life = (10 * (flight + 1) + random(0, 5) + random(0, 6)) / 20
    local vx, vz = (random() - 0.5) * 0.12, (random() - 0.5) * 0.12
    local stars = tostring(data.stars or "")
    if dir and dir[1] == 0 and dir[2] == 1 and dir[3] == 0 then dir = nil end
    mcl.tell_all("firework", x, y, z, vx, vz, life, stars, dir)
    mcl.sound("mcl_fireworks_rocket", { x, y, z }, 1.0)
end
mcl.launch_firework = launch          -- (dispensers)

function mcl.world_cmd.firework(who, x, y, z, meta)
    x, y, z = tonumber(x), tonumber(y), tonumber(z)
    if not (x and y and z) or not mcl.near(who, x, y, z) then return end
    launch(x, y, z, tostring(meta))
end

engine.register_item_use("firework_rocket", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a then return false end
    local x, y, z = a.x + 0.5, a.y + 0.05, a.z + 0.5
    if a.y < u.y then y = a.y + 0.9 end
    mcl.ask_world("firework", x, y, z, hotbar.get_slot_meta(hotbar.get_active_slot()) or "")
    if not engine.is_creative() then mcl.game_cmd.use_held("firework_rocket") end
    return true
end)

-- ---- what you see ----
local SPARK = "mcl_spark.png"
local function colour(set)
    local list = colours_in(set)
    return "#" .. RGB[ORDER[(list[random(max(1, #list))] or 0) + 1]]
end

local function spark(x, y, z, vx, vy, vz, star, life, size, drag, fall)
    local c = colour(star.colours)
    particles.spawn({ pos = { x, y, z }, velocity = { vx, vy, vz }, gravity = fall or 1.2, drag = drag or 2.2,
        life = life, size = size, size_end = size * 0.5, color = c,
        color_end = star.fades > 0 and colour(star.fades) or c, texture = SPARK, glow = true, collide = false, sky = true })
end

-- one spark of the burst, with its trail: more of them flying the same way, more slowly
local function fly(x, y, z, vx, vy, vz, star)
    local life = 1.1 + random() * 0.5
    spark(x, y, z, vx, vy, vz, star, life, 0.46)
    if star.extra & 2 ~= 0 then
        for i = 1, 4 do
            local k = 1 - i * 0.12
            spark(x, y, z, vx * k, vy * k, vz * k, star, life * (1 - i * 0.1), 0.34 - i * 0.04)
        end
    end
end

local CREEPER = { "........", "........", ".##..##.", ".##..##.", "...##...", "..####..", "..####..", "..#..#.." }
local STAR = {}
for i = 0, 9 do
    local a, r = pi / 2 + i * pi / 5, i % 2 == 0 and 1 or 0.42
    STAR[#STAR + 1] = { cos(a) * r, sin(a) * r }
end

local twinkles, later = {}, {}
local function burst(x, y, z, star)
    local shape = star.shape
    local ax, az                      -- a flat shape turns its face to who is looking, more or less
    do
        local px, _, pz = mcl.player_pos(engine.get_player_name())
        local yaw = (px and math.atan(pz - z, px - x) + pi / 2 or 0) + (random() - 0.5) * 0.7
        ax, az = cos(yaw), sin(yaw)
        if px and ax * (pz - z) - az * (px - x) < 0 then ax, az = -ax, -az end     -- (not mirrored)
    end
    if shape == 0 or shape == 1 then
        local n, speed = shape == 0 and 100 or 260, shape == 0 and 10 or 19
        for i = 0, n - 1 do                                    -- spread evenly over a ball
            local u = 1 - 2 * (i + 0.5) / n
            local r, a = math.sqrt(1 - u * u), i * 2.39996
            local s = speed * (0.9 + random() * 0.2)
            fly(x, y, z, cos(a) * r * s, u * s, sin(a) * r * s, star)
        end
    elseif shape == 2 then
        for i = 1, #STAR do
            local p, q = STAR[i], STAR[i % #STAR + 1]
            for k = 0, 7 do
                local px, py = p[1] + (q[1] - p[1]) * k / 8, p[2] + (q[2] - p[2]) * k / 8
                fly(x, y, z, px * 15 * ax, py * 15, px * 15 * az, star)
            end
        end
    elseif shape == 3 then
        for row, line in ipairs(CREEPER) do
            for col = 1, 8 do
                if line:sub(col, col) == "#" then
                    for dx = 0, 1 do
                        for dy = 0, 1 do
                            local px, py = (col - 4.75 + dx * 0.5) / 3.5, (4.75 - row + dy * 0.5) / 3.5
                            fly(x, y, z, px * 14 * ax, py * 14, px * 14 * az, star)
                        end
                    end
                end
            end
        end
    else
        local dx, dz = (random() - 0.5) * 6, (random() - 0.5) * 6
        for _ = 1, 80 do
            fly(x, y, z, dx + (random() - 0.5) * 9, (random() - 0.2) * 13, dz + (random() - 0.5) * 9, star)
        end
    end
    if star.extra & 1 ~= 0 then
        twinkles[#twinkles + 1] = { x = x, y = y, z = z, star = star, wait = 0.9, left = 0.9, r = shape == 1 and 6 or 3.5 }
    end
end

-- a burst is high up: heard much further off than other sounds, quieter the further
local function boom(name, x, y, z, gain, pitch)
    local px, py, pz = mcl.player_pos(engine.get_player_name())
    if not px then return end
    local d = math.sqrt((px - x) ^ 2 + (py - y) ^ 2 + (pz - z) ^ 2)
    if d < 100 then sound.play(name, { gain = gain * (1 - d / 100), pitch = pitch }) end
end

local flying = {}
function mcl.game_cmd.firework(x, y, z, vx, vz, life, stars, dir)
    if not (particles and particles.spawn) then return end
    local rocket = { x = x, y = y, z = z, vx = vx, vz = vz, life = life, t = 0, smoke = 0, stars = stars_of(stars), dir = dir }
    flying[#flying + 1] = rocket
    -- the rocket itself: one picture riding the same path
    local vel, acc = { vx, UP0, vz }, { vx * 3, UP, vz * 3 }
    if dir then
        vel, acc = { dir[1] * UP0, dir[2] * UP0, dir[3] * UP0 }, { dir[1] * UP, dir[2] * UP, dir[3] * UP }
    end
    particles.spawn({ pos = { x, y + 0.25, z }, velocity = vel, acceleration = acc,
        life = life, size = 0.35, texture = "mcl_firework_rocket.png", collide = false })
end

local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    dt = dt or 0
    for i = #later, 1, -1 do                       -- (the crackle of a twinkle)
        local l = later[i]
        l.t = l.t - dt
        if l.t <= 0 then table.remove(later, i); boom("mcl_bows_firework_soft", l.x, l.y, l.z, 1, 1.3) end
    end
    for i = #flying, 1, -1 do
        local r = flying[i]
        r.t, r.smoke = r.t + dt, r.smoke - dt
        if r.t >= r.life then
            table.remove(flying, i)
            local x, y, z = at(r.x, r.y, r.z, r.vx, r.vz, r.life, r.dir)
            local big, twinkle = false, false
            for _, s in ipairs(r.stars) do
                burst(x, y, z, s)
                big, twinkle = big or s.shape == 1, twinkle or s.extra & 1 ~= 0
            end
            if #r.stars > 0 then boom("mcl_bows_firework", x, y, z, big and 1.5 or 1.1, big and 0.7 or 1) end
            if twinkle then later[#later + 1] = { t = 0.9, x = x, y = y, z = z } end
        elseif r.smoke <= 0 then
            r.smoke = 0.03
            local x, y, z = at(r.x, r.y, r.z, r.vx, r.vz, r.t, r.dir)
            particles.spawn({ pos = { x, y, z }, velocity = { (random() - 0.5) * 0.6, -1.5, (random() - 0.5) * 0.6 },
                life = 0.35 + random() * 0.25, size = 0.12, color = "#fff2c0", color_end = "#806050", texture = SPARK,
                glow = true, collide = false })
        end
    end
    for i = #twinkles, 1, -1 do
        local t = twinkles[i]
        t.wait = t.wait - dt
        if t.wait <= 0 then
            t.left = t.left - dt
            for _ = 1, 5 do
                local c = colour(t.star.colours)
                particles.spawn({ pos = { t.x + (random() - 0.5) * 2 * t.r, t.y + (random() - 0.6) * 2 * t.r,
                        t.z + (random() - 0.5) * 2 * t.r },
                    velocity = { 0, -1, 0 }, life = 0.08 + random() * 0.1, size = 0.3, color = random(3) == 1 and "#ffffff" or c,
                    texture = SPARK, glow = true, collide = false, sky = true })
            end
            if t.left <= 0 then table.remove(twinkles, i) end
        end
    end
end

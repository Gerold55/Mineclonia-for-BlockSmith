-- Maps, as in Beta 1.6. Paper round a compass makes an empty map; right-click it and it becomes a map of the
-- land around that spot, filling in as whoever holds it walks. The world's game draws each map once, so the
-- same map shows the same picture to everyone who is handed it.
local floor, max, min = math.floor, math.max, math.min
local SIZE, SCALE = 96, 2           -- cells a side, blocks a cell: 192 x 192 blocks
local MAX_ZOOM = 4                  -- (1.4) each step out doubles the blocks a cell covers
local REACH = 24                    -- cells filled in around the holder
local UNSEEN = "."

mcl.item("paper", "Paper")
mcl.item("map_empty", "Empty Map")
mcl.item("map", "Map")
mcl.stack_size.map = 64             -- (copies of one map stack; different maps never join)
mcl.shaped("paper", 3, { "ccc" }, { c = "sugar_cane" })
mcl.shaped("map_empty", 1, { "ppp", "pcp", "ppp" }, { p = "paper", c = "compass" })

-- (1.11) explorer maps: the cartographer's, with a coast already sketched and the place marked. Their data carries
-- the place after the map's own: map=cx,cz,number,zoom;x=tx,tz,kind
local EXPLORER = { monument = "ocean_explorer_map", mansion = "woodland_explorer_map", treasure = "buried_treasure_map" }
mcl.item("ocean_explorer_map", "Ocean Explorer Map", "mcl_map_ocean.png")
mcl.item("woodland_explorer_map", "Woodland Explorer Map", "mcl_map_woodland.png")
mcl.item("buried_treasure_map", "Buried Treasure Map", "mcl_map_ocean.png")        -- (1.13: found in shipwrecks)
mcl.stack_size.ocean_explorer_map, mcl.stack_size.woodland_explorer_map, mcl.stack_size.buried_treasure_map = 64, 64, 64
local function is_map(n) return n == "map" or n == "ocean_explorer_map" or n == "woodland_explorer_map" or n == "buried_treasure_map" end
mcl.is_map = is_map
local function target(meta)
    local x, z, kind = tostring(meta or ""):match(";x=(%-?%d+),(%-?%d+),(%a+)")
    if x then return { x = tonumber(x), z = tonumber(z), kind = kind } end
end

-- ---- colours ----
local COLOURS = {
    { 0.49, 0.70, 0.22 },  -- 1 grass
    { 0.25, 0.47, 0.16 },  -- 2 leaves and plants
    { 0.25, 0.37, 0.90 },  -- 3 water
    { 0.91, 0.85, 0.60 },  -- 4 sand
    { 0.55, 0.55, 0.55 },  -- 5 stone
    { 0.95, 0.96, 0.98 },  -- 6 snow
    { 0.59, 0.42, 0.28 },  -- 7 dirt
    { 0.62, 0.50, 0.29 },  -- 8 wood
    { 0.63, 0.66, 0.92 },  -- 9 ice
    { 0.92, 0.35, 0.05 },  -- 10 lava
    { 0.80, 0.80, 0.85 },  -- 11 wool, iron, glass
}
-- (1.7) wool, stained clay and stained glass show their own colour (white is the snow's, brown the dirt's)
local DYED = { white = 6, brown = 7 }
for _, d in ipairs({ { "orange", 0.85, 0.50, 0.20 }, { "magenta", 0.70, 0.30, 0.85 }, { "light_blue", 0.40, 0.60, 0.85 },
    { "yellow", 0.90, 0.90, 0.20 }, { "lime", 0.50, 0.80, 0.10 }, { "pink", 0.95, 0.50, 0.65 }, { "gray", 0.30, 0.30, 0.30 },
    { "light_gray", 0.60, 0.60, 0.60 }, { "cyan", 0.30, 0.50, 0.60 }, { "purple", 0.50, 0.25, 0.70 },
    { "blue", 0.20, 0.30, 0.70 }, { "green", 0.40, 0.50, 0.20 }, { "red", 0.60, 0.20, 0.20 }, { "black", 0.10, 0.10, 0.10 } }) do
    COLOURS[#COLOURS + 1] = { d[2], d[3], d[4] }
    DYED[d[1]] = #COLOURS
end
local DYE_NAMES = { "light_blue", "light_gray", "white", "orange", "magenta", "yellow", "lime", "pink", "gray", "cyan",
    "purple", "blue", "brown", "green", "red", "black" }        -- (the two-word ones first)
-- (1.12) concrete, its powder and glazed terracotta, and terracotta, in Minecraft's own map colours. (A colour's
-- code is one byte, 48 + colour * 3 + shade: there is room for 69 of them.)
local BRIGHT, BAKED = {}, {}
for _, d in ipairs({
    { "white", 255, 255, 255, 209, 177, 161 }, { "orange", 216, 127, 51, 159, 82, 36 }, { "magenta", 178, 76, 216, 149, 87, 108 },
    { "light_blue", 102, 153, 216, 112, 108, 138 }, { "yellow", 229, 229, 51, 186, 133, 36 }, { "lime", 127, 204, 25, 103, 117, 53 },
    { "pink", 242, 127, 165, 160, 77, 78 }, { "gray", 76, 76, 76, 57, 41, 35 }, { "light_gray", 153, 153, 153, 135, 107, 98 },
    { "cyan", 76, 127, 153, 87, 92, 92 }, { "purple", 127, 63, 178, 122, 73, 88 }, { "blue", 51, 76, 178, 76, 62, 92 },
    { "brown", 102, 76, 51, 76, 50, 35 }, { "green", 102, 127, 51, 76, 82, 42 }, { "red", 153, 51, 51, 142, 60, 46 },
    { "black", 25, 25, 25, 37, 22, 16 } }) do
    COLOURS[#COLOURS + 1] = { d[2] / 255, d[3] / 255, d[4] / 255 }; BRIGHT[d[1]] = #COLOURS
    COLOURS[#COLOURS + 1] = { d[5] / 255, d[6] / 255, d[7] / 255 }; BAKED[d[1]] = #COLOURS
end
local function dyed(n)
    if n == "terracotta" or n == "hardened_clay" then return BRIGHT.orange end      -- (plain terracotta, as Minecraft)
    local c = n:match("^concrete_powder_(.+)$") or n:match("^concrete_(.+)$") or n:match("^glazed_terracotta_(.+)$")
    if c and BRIGHT[c] then return BRIGHT[c] end
    c = n:match("^stained_clay_(.+)$")
    if c and BAKED[c] then return BAKED[c] end
    if not (n:find("wool") or n:find("clay") or n:find("glass") or n:find("carpet") or n:find("concrete") or n:find("terracotta")) then return end
    for _, c in ipairs(DYE_NAMES) do
        if n:find(c, 1, true) then return DYED[c] end
    end
end
local SHADE = { 0.74, 0.88, 1.0 }
COLOURS[0] = { 0.80, 0.63, 0.40 }          -- the ink of a sketched coast (codes 0 and 2)
local SKIP = { air = true, tall_grass = true, fern = true, dandelion = true, poppy = true, torch = true, mushroom_brown = true,
               mushroom_red = true, vine = true, melon_stem_attached = true, pumpkin_stem_attached = true, dead_bush = true, sapling = true, birch_sapling = true, jungle_sapling = true, spruce_sapling = true,
               acacia_sapling = true, dark_oak_sapling = true, allium = true, azure_bluet = true, oxeye_daisy = true,
               blue_orchid = true, red_tulip = true, orange_tulip = true, white_tulip = true, pink_tulip = true,
               lilac = true, peony = true, rose_bush = true, sunflower = true, double_grass = true, large_fern = true,
               lilac_upper = true, peony_upper = true, rose_bush_upper = true, sunflower_upper = true,
               double_grass_upper = true, large_fern_upper = true }
local function colour_of(n)
    local own = dyed(n)
    if own then return own
    elseif n == "grass" then return 1
    elseif n:find("leaves") or n == "cactus" or n == "sugar_cane" or n:find("^wheat") then return 2
    elseif n == "water" or n == "flowing_water" then return 3
    elseif n:find("sand") then return 4
    elseif n:find("snow") then return 6
    elseif n == "dirt" or n == "farmland" or n == "farmland_wet" then return 7
    elseif n:find("log") or n:find("planks") or n:find("door") or n:find("oak") or n:find("wood") then return 8
    elseif n == "ice" then return 9
    elseif n:find("lava") or n == "fire" then return 10
    elseif n:find("wool") or n:find("iron") or n == "glass" then return 11 end
    return 5
end

-- a map's data: map=cx,cz,number[,zoom] -> its id, centre and how far it is zoomed out
local function parse(meta)
    local cx, cz, n, zoom = tostring(meta or ""):match("map=(%-?%d+),(%-?%d+),(%d+),?(%d*)")
    if not cx then return end
    zoom = math.min(tonumber(zoom) or 0, MAX_ZOOM)
    return cx .. "," .. cz .. "," .. n .. (zoom > 0 and "," .. zoom or ""), tonumber(cx), tonumber(cz), zoom
end
-- the map being held: id, x, z, zoom, small. As in 1.9, the big sheet needs the main hand and both hands free;
-- a map in the off hand (or a map in hand with something in the off hand) is a small one in the corner.
-- the map in the off hand while the main hand holds one too: each hand then has its own small sheet
local function other_held()
    if not hotbar.get_offhand or not is_map(hotbar.get_slot(hotbar.get_active_slot())) then return end
    local other, count, meta = hotbar.get_offhand()
    if is_map(other) and (count or 0) > 0 then
        local id, cx, cz, zoom = parse(meta)
        return id, cx, cz, zoom, target(meta)
    end
end
local function held()
    local name, _, meta = hotbar.get_slot(hotbar.get_active_slot())
    local other, count, other_meta = "", 0, ""
    if hotbar.get_offhand then other, count, other_meta = hotbar.get_offhand() end
    local busy = other and other ~= "" and other ~= "air" and (count or 0) > 0
    if is_map(name) then
        local id, cx, cz, zoom = parse(meta)
        if id then return id, cx, cz, zoom, busy, target(meta) end
    end
    if busy and is_map(other) then
        local id, cx, cz, zoom = parse(other_meta)
        if id then return id, cx, cz, zoom, true, target(other_meta) end
    end
end

-- ---- the world's game: drawing them ----
local maps, holders = {}, {}

local function record(id)
    local m = maps[id]
    if m then return m end
    local key, cx, cz, zoom = parse("map=" .. id)
    if key ~= id then return end
    m = { cx = cx, cz = cz, scale = SCALE * 2 ^ zoom // 1, rows = {}, ver = {}, n = 0, tall = {} }
    local j = 0
    for line in (engine.get_storage("mcl:map:" .. id) or ""):gmatch("[^\n]+") do
        j = j + 1
        if #line == SIZE and j <= SIZE then m.rows[j] = line; m.n = m.n + 1; m.ver[j] = m.n end
    end
    for k = 1, SIZE do m.rows[k] = m.rows[k] or string.rep(UNSEEN, SIZE) end
    maps[id] = m
    return m
end

-- the top of a column: its height and block, or nil if that land isn't loaded
local function top(x, z, py)
    for y = floor(py) + 48, max(0, floor(py) - 64), -1 do
        local n = engine.get_block_name(x, y, z)
        if not SKIP[n] then return y, n end
    end
end

local function paint(m, i, j, py)
    local s = m.scale
    local x, z = m.cx - SIZE * s // 2 + (i - 1) * s, m.cz - SIZE * s // 2 + (j - 1) * s
    local y, name = top(x, z, py)
    if not y then return end
    local north = m.tall[(j - 2) * SIZE + i] or (top(x, z - s, py))
    m.tall[(j - 1) * SIZE + i] = y
    local shade = (not north or north == y) and 2 or (y > north and 3 or 1)
    local c = string.char(48 + colour_of(name) * 3 + shade - 1)
    if m.rows[j]:sub(i, i) ~= c then
        m.rows[j] = m.rows[j]:sub(1, i - 1) .. c .. m.rows[j]:sub(i + 1)
        m.n = m.n + 1
        m.ver[j] = m.n
        m.unsaved = true
    end
end

-- (1.7) maps in item frames: the whole picture on the wall, for everyone. The frames report theirs.
local framed, sent = {}, {}                 -- id -> seconds since a frame showed it; player -> id -> row versions
function mcl.map_id(meta) return (parse(meta)) end
local marks = {}                             -- id -> the place an explorer map in a frame points to
function mcl.map_framed(id, meta)
    if record(id) then framed[id], marks[id] = 0, target(meta) end
end

-- the world's game makes one: the coast round the place is sketched on it, the rest is bare parchment
function mcl.make_explorer_map(kind, x, z)
    if not (mcl.locate_structure and EXPLORER[kind] and mcl.terrain) then return end
    local tx, tz = mcl.locate_structure(kind, floor(x), floor(z))
    if not tx then return end
    local zoom = kind == "treasure" and 1 or 2
    local s = SCALE * 2 ^ zoom // 1
    local span = SIZE * s
    local cx, cz = floor(tx / span) * span + span // 2, floor(tz / span) * span + span // 2
    local number = math.random(1, 999999)
    local wet = {}
    for j = 0, SIZE + 1 do
        for i = 0, SIZE + 1 do
            wet[j * (SIZE + 2) + i] = mcl.terrain.height(cx - span // 2 + (i - 1) * s, cz - span // 2 + (j - 1) * s) < 62
        end
    end
    local rows = {}
    for j = 1, SIZE do
        local line = {}
        for i = 1, SIZE do
            local at = j * (SIZE + 2) + i
            if not wet[at] then line[i] = UNSEEN
            elseif not (wet[at - 1] and wet[at + 1] and wet[at - SIZE - 2] and wet[at + SIZE + 2]) then line[i] = "0"
            else line[i] = (i + j) % 6 < 2 and "2" or UNSEEN end
        end
        rows[j] = table.concat(line)
    end
    local id = string.format("%d,%d,%d,%d", cx, cz, number, zoom)
    engine.set_storage("mcl:map:" .. id, table.concat(rows, "\n"))
    return EXPLORER[kind], string.format("map=%s;x=%d,%d,%s", id, floor(tx), floor(tz), kind)
end

local function send_framed(where, dt)
    for who in pairs(sent) do if not where[who] then sent[who] = nil end end
    for id, age in pairs(framed) do
        framed[id] = age + dt
        local m = maps[id]
        if framed[id] > 4 or not m then framed[id] = nil
        else
            for who in pairs(where) do
                sent[who] = sent[who] or {}
                local seen = sent[who][id]
                local rows = {}
                for j = 1, SIZE do
                    if m.ver[j] and (not seen or seen[j] ~= m.ver[j]) then
                        rows[#rows + 1] = { j, m.rows[j] }
                        if #rows >= 24 then break end
                    end
                end
                if not seen or #rows > 0 then
                    seen = seen or {}
                    sent[who][id] = seen
                    for _, r in ipairs(rows) do seen[r[1]] = m.ver[r[1]] end
                    mcl.tell(who, "map_rows", id, rows, false, true, marks[id] or false)   -- (no nils: a gap would spoil the message)
                end
            end
        end
    end
end

function mcl.world_cmd.map_hold(who, id, fresh)
    if type(id) ~= "string" or not record(id) then return end
    local key = who .. "|" .. id
    local h = holders[key]
    if not h or fresh then h = { who = who, id = id, cursor = 0, seen = {}, send = 0 }; holders[key] = h end
    h.age = 0
end

-- the cells around the holder, nearest rings first
local ORDER = {}
for di = -REACH, REACH do
    for dj = -REACH, REACH do
        if di * di + dj * dj <= REACH * REACH then ORDER[#ORDER + 1] = { di, dj, di * di + dj * dj } end
    end
end
table.sort(ORDER, function(a, b) return a[3] < b[3] end)

local framed_wait = 0
local function work(dt)
    local where = {}
    for _, p in ipairs(entities.get_players()) do where[p.name] = p end
    framed_wait = framed_wait + dt
    if framed_wait >= 0.5 then send_framed(where, framed_wait); framed_wait = 0 end
    for key, h in pairs(holders) do
        h.age = h.age + dt
        local who = h.who
        local p, m = where[who], maps[h.id]
        if h.age > 1.5 or not p then
            holders[key] = nil
            if m.unsaved then engine.set_storage("mcl:map:" .. h.id, table.concat(m.rows, "\n")); m.unsaved = nil end
        else
            local pi = floor((p.x - m.cx) / m.scale) + SIZE // 2 + 1
            local pj = floor((p.z - m.cz) / m.scale) + SIZE // 2 + 1
            if not mcl.in_nether() and engine.get_storage("mcl:maplock:" .. h.id) ~= "1" then
                for _ = 1, 140 do
                    h.cursor = h.cursor % #ORDER + 1
                    local i, j = pi + ORDER[h.cursor][1], pj + ORDER[h.cursor][2]
                    if i >= 1 and i <= SIZE and j >= 1 and j <= SIZE then paint(m, i, j, p.y) end
                end
            end
            h.send = h.send - dt
            if h.send <= 0 then
                h.send = 0.5
                local rows, others = {}, {}
                for j = 1, SIZE do
                    if m.ver[j] and h.seen[j] ~= m.ver[j] then
                        rows[#rows + 1] = { j, m.rows[j] }
                        h.seen[j] = m.ver[j]
                        if #rows >= 24 then break end
                    end
                end
                for name, q in pairs(where) do
                    if name ~= who then others[#others + 1] = { floor(q.x), floor(q.z) } end
                end
                mcl.tell(who, "map_rows", h.id, rows, others)
                if m.unsaved then
                    m.age = (m.age or 0) + 0.5
                    if m.age >= 10 then engine.set_storage("mcl:map:" .. h.id, table.concat(m.rows, "\n")); m.unsaved, m.age = nil, 0 end
                end
            end
        end
    end
end

-- ---- each player's game: showing the one in their hand ----
local views = {}        -- id -> { runs = row -> { {from, length, code} }, others }

function mcl.game_cmd.map_rows(id, rows, others, wall, mark)
    local v = views[id] or { runs = {} }
    views[id] = v
    if mark then v.mark = mark end
    if others then v.others = others end
    v.on_wall = v.on_wall or wall
    v.dirty = true
    v.lines = v.lines or {}
    for _, r in ipairs(rows) do v.lines[r[1]] = r[2] end
    for _, r in ipairs(rows) do
        local runs, line, i = {}, r[2], 1
        while i <= SIZE do
            local c, k = line:sub(i, i), i + 1
            while k <= SIZE and line:sub(k, k) == c do k = k + 1 end
            if c ~= UNSEEN then runs[#runs + 1] = { i - 1, k - i, c:byte() - 48 } end
            i = k
        end
        v.runs[r[1]] = runs
    end
end

-- the picture a framed map shows: parchment with the drawn land on it
local BG, FRAME = 108, 6
local function byte(c) return math.floor(c * 255 + 0.5) end
local PARCHMENT, EDGE = string.char(214, 194, 148, 255), string.char(150, 126, 84, 255)
local INK = {}
local function ink(code)
    local p = INK[code]
    if not p then
        local c, shade = COLOURS[code // 3], SHADE[code % 3 + 1]
        p = c and string.char(byte(c[1] * shade), byte(c[2] * shade), byte(c[3] * shade), 255) or PARCHMENT
        INK[code] = p
    end
    return p
end
local function picture(id, v)
    local out = {}
    for y = 1, BG do
        local j = y - FRAME
        local line = v.lines and v.lines[j]
        if y == 1 or y == BG then out[#out + 1] = EDGE:rep(BG)
        elseif not line then out[#out + 1] = EDGE .. PARCHMENT:rep(BG - 2) .. EDGE
        else
            out[#out + 1] = EDGE .. PARCHMENT:rep(FRAME - 1)
            for i = 1, SIZE do
                local c = line:sub(i, i)
                out[#out + 1] = c == UNSEEN and PARCHMENT or ink(c:byte() - 48)
            end
            out[#out + 1] = PARCHMENT:rep(FRAME - 1) .. EDGE
        end
    end
    if v.mark then                              -- (1.11) the place, on a framed explorer map
        local _, cx, cz, zoom = parse("map=" .. id)
        local half = SIZE * SCALE * 2 ^ zoom / 2
        local px = floor(max(0, min(1, (v.mark.x - cx + half) / (2 * half))) * (SIZE - 1)) + FRAME
        local py = floor(max(0, min(1, (v.mark.z - cz + half) / (2 * half))) * (SIZE - 1)) + FRAME
        local c = v.mark.kind == "mansion" and string.char(92, 56, 30, 255) or string.char(30, 110, 120, 255)
        for y = py - 2, py + 2 do
            local line = out[y + 1]
            if line then
                local a = max(0, px - 3)
                out[y + 1] = line:sub(1, a * 4) .. c:rep(7) .. line:sub((a + 7) * 4 + 1)
            end
        end
    end
    engine.set_picture("@map:" .. id, BG, BG, table.concat(out))
end
local paint_wait = 0

local holding, since = nil, 0
local previous_update = on_update
function on_update(dt, ...)
    if mcl.playing() then
        local step = min(dt, 0.25)
        if mcl.authority() and not (engine.is_paused and engine.is_paused()) then
            since = since + step
            if since >= 0.1 then work(since); since = 0 end
        end
        if engine.get_player_name() ~= "" then
            paint_wait = paint_wait - step
            if paint_wait <= 0 and engine.set_picture then
                paint_wait = 0.5
                for vid, v in pairs(views) do
                    if v.on_wall and v.dirty then picture(vid, v); v.dirty = false end
                end
            end
            local id, second = held(), other_held()
            if id and not mcl.in_nether() then
                local both = id .. "|" .. (second or "")
                local fresh = not holding or holding.id ~= both
                if fresh then holding = { id = both, wait = 0 } end
                holding.wait = holding.wait - step
                if holding.wait <= 0 then
                    holding.wait = 0.5
                    mcl.ask_world("map_hold", id, fresh)
                    if second and second ~= id then mcl.ask_world("map_hold", second, fresh) end
                end
            else holding = nil end
        end
    elseif next(maps) or next(views) then
        maps, holders, views, holding, framed, sent = {}, {}, {}, nil, {}, {}
    end
    if previous_update then return previous_update(dt, ...) end
end

local function marker(x, y, yaw, u, r, g, b)
    local dx, dz = math.cos(yaw), math.sin(yaw)
    local function dot(along, side, s, cr, cg, cb)
        ui.draw_rect(x + (dx * along - dz * side) * u - s / 2, y + (dz * along + dx * side) * u - s / 2, s, s, cr, cg, cb, 1)
    end
    local shape = { { 2.6, 0 }, { 1.4, 0 }, { 1.2, 0.9 }, { 1.2, -0.9 }, { 0, 0 }, { 0, 1.7 }, { 0, -1.7 }, { -1.3, 0 } }
    for _, p in ipairs(shape) do dot(p[1], p[2], u * 2.4, 0.05, 0.05, 0.05) end
    for _, p in ipairs(shape) do dot(p[1], p[2], u * 1.3, r, g, b) end
end

-- ---- in both hands, as in Minecraft ----
-- The engine's own hand is put away and the sheet is drawn low in the middle, leaning away from you, with an
-- arm at each side. Looking down brings it up into view.
local BORDER = 7 / 110              -- how much of the sheet's width is margin round the picture
local hands_away, lift, off_away, main_away = false, 0, false, false
-- (a map in the off hand shows as the small sheet, so the hand holding it is left out)
local function offhand(away)
    if away ~= off_away and engine.set_offhand_view_hidden then
        engine.set_offhand_view_hidden(away)
        off_away = away
    end
end

local function mainhand(away)                       -- (and the same for a map in the main hand)
    if away ~= main_away and engine.set_mainhand_view_hidden then
        engine.set_mainhand_view_hidden(away)
        main_away = away
    end
end

local function hands(away)
    if away ~= hands_away and engine.set_first_person_hand then
        engine.set_first_person_hand(not away)
        hands_away = away
    end
end

-- your own arms: the picked skin, else the game's
local function skin()
    local picked = engine.get_skin and engine.get_skin() or ""
    if picked ~= "" then return "skins/" .. picked .. ".png" end
    return g_PlayerSkinPath or "mcl_player_skin.png"
end

-- one arm from below, reaching up and inwards: its hand end at (hx, hy)
local function arm(hx, hy, long, lean, mirrored)
    local wide = long / 3
    local a = math.rad(lean)
    local cx, cy = hx - math.sin(a) * long / 2, hy + math.cos(a) * long / 2
    local across = mcl.slim_skin and mcl.slim_skin(engine.get_skin and engine.get_skin()) and 3 or 4
    wide = wide * across / 4
    local function layer(px, py, px_wide, w, out, tint)    -- a face of the arm (12 tall), hand end up
        local ox, oy = out * math.cos(a), out * math.sin(a)     -- `out` is across the arm, so it leans with it
        ui.draw_image(skin(), cx + ox - w / 2, cy + oy - long / 2, w, long,
            { u0 = px / 64, v0 = py / 64, u1 = (px + px_wide) / 64, v1 = (py + 12) / 64, rotation = lean,
              flip_y = true, flip_x = mirrored, tint = { tint, tint, tint, 1 } })
    end
    local side = (mirrored and -1 or 1) * wide * 0.5
    local edge = side * 1.45                                          -- the outer side, flush with the front
    layer(40, 20, 4, wide * 0.45, edge, 0.68)                         -- the side of the arm, in shade
    layer(40, 36, 4, wide * 0.47, edge, 0.68)                         -- and its sleeve
    layer(44, 20, across, wide, 0, 0.96)
    layer(44, 36, across, wide * 1.06, 0, 0.96)                       -- the sleeve's outer layer
end

local function left_handed()                       -- the main hand's side, from Video Settings
    for _, s in ipairs(engine.get_video_settings and engine.get_video_settings() or {}) do
        if s.id == "main_hand" then return s.value ~= 0 end
    end
    return false
end

-- (1.11) the little picture of the place an explorer map leads to
local ICONS = {
    mansion = { ".#####.", "#######", "#.#.#.#", "#######", "###.###" },
    monument = { "...#...", "#.###.#", "#######", ".#####.", "#.#.#.#" },
}
ICONS.treasure = { "#.....#", ".#...#.", "..###..", ".#...#.", "#.....#" }       -- (X marks the spot)
local BANNER = { white = { 1, 1, 1 }, orange = { 0.85, 0.5, 0.2 }, magenta = { 0.7, 0.3, 0.85 }, light_blue = { 0.4, 0.6, 0.85 },
    yellow = { 0.9, 0.9, 0.2 }, lime = { 0.5, 0.8, 0.1 }, pink = { 0.95, 0.5, 0.65 }, gray = { 0.3, 0.3, 0.3 },
    light_gray = { 0.6, 0.6, 0.6 }, cyan = { 0.3, 0.5, 0.6 }, purple = { 0.5, 0.25, 0.7 }, blue = { 0.2, 0.3, 0.7 },
    brown = { 0.4, 0.3, 0.2 }, green = { 0.4, 0.5, 0.2 }, red = { 0.75, 0.18, 0.18 }, black = { 0.1, 0.1, 0.1 } }
local ICON_COLOUR = { treasure = { 0.75, 0.08, 0.05 }, mansion = { 0.36, 0.22, 0.12 }, monument = { 0.12, 0.43, 0.47 } }
local function icon_at(x, y, u, kind)
    local c = ICON_COLOUR[kind]
    for j, line in ipairs(ICONS[kind] or {}) do
        for i = 1, #line do
            if line:sub(i, i) == "#" then
                ui.draw_rect(x + (i - 4.5) * u, y + (j - 3.5) * u, u + 0.5, u + 0.5, c[1], c[2], c[3], 1)
            end
        end
    end
end

local function sheet(W, H, id, cx, cz, zoom, small, right, mark)
    local _, pitch = engine.get_player_look()
    local down = max(0, min(1, -(pitch or 0) / 50))
    lift = lift + (down - lift) * 0.25
    local tall = H * (0.43 + 0.17 * lift)                 -- leaning further back when held low
    local top = floor(H * (0.51 - 0.34 * lift))             -- level: the crosshair stays clear above it
    local narrow, wide = H * (0.56 + 0.06 * lift), H * (0.74 - 0.02 * lift)
    local mid = W / 2
    if small then                                       -- a flat square held up in the corner by the hand that has it
        local side = floor(H * 0.26)
        tall, narrow, wide = side, side, side
        mid, top = floor(H * 0.05 + side / 2), floor(H - side - H * 0.17)
        if right then mid = W - mid end
    end
    local function width(v) return narrow + (wide - narrow) * v end      -- v: 0 the far edge, 1 the near
    local function line(v) return floor(top + tall * v) end

    local hold = top + tall * 0.66
    local reach = width(0.66) / 2 + H * 0.025
    if not small then
        arm(mid - reach, hold, H * 0.62, 34, true)
        arm(mid + reach, hold, H * 0.62, -34, false)
    elseif right then                                   -- one hand, under the sheet, its arm running off to the corner
        arm(mid + tall * 0.12, top + tall * 0.86, H * 0.5, -28, false)
    else
        arm(mid - tall * 0.12, top + tall * 0.86, H * 0.5, 28, true)
    end

    local strips = 40
    for k = 0, strips - 1 do
        local v0, v1 = k / strips, (k + 1) / strips
        local w = width((v0 + v1) / 2)
        local y = line(v0)
        ui.draw_image("mcl_map_background.png", mid - w / 2, y, w, line(v1) - y, { u0 = 0, v0 = v0, u1 = 1, v1 = v1 })
    end

    -- a point of the picture (0..1 each way) on the screen
    local function at(fx, fy)
        local v = BORDER + fy * (1 - 2 * BORDER)
        local w = width(v) * (1 - 2 * BORDER)
        return mid - w / 2 + fx * w, top + tall * v
    end
    local v = views[id]
    if v then
        for j, runs in pairs(v.runs) do
            local v0, v1 = BORDER + (j - 1) / SIZE * (1 - 2 * BORDER), BORDER + j / SIZE * (1 - 2 * BORDER)
            local w = width((v0 + v1) / 2) * (1 - 2 * BORDER)
            local x0, y0 = mid - w / 2, line(v0)
            local h = line(v1) - y0
            for _, r in ipairs(runs) do
                local c, shade = COLOURS[r[3] // 3], SHADE[r[3] % 3 + 1]
                if c then
                    local a, z = floor(x0 + r[1] / SIZE * w), floor(x0 + (r[1] + r[2]) / SIZE * w)
                    ui.draw_rect(a, y0, z - a, h, c[1] * shade, c[2] * shade, c[3] * shade, 1)
                end
            end
        end
    end
    if mcl.in_nether() then return end
    local function spot(wx, wz)                         -- held to the edge when off the map
        local half = SIZE * SCALE * 2 ^ (zoom or 0) / 2
        return at(max(0, min(1, (wx - cx + half) / (2 * half))), max(0, min(1, (wz - cz + half) / (2 * half))))
    end
    local dot = width(0.5) / SIZE
    -- (1.13) the banners this map was shown
    for bx, by, bz, colour in tostring(engine.get_shared("mapbanners:" .. id) or ""):gmatch("(%-?%d+),(%-?%d+),(%-?%d+),([%a_]+);") do
        local ix, iy = spot(tonumber(bx), tonumber(bz))
        local c = BANNER[colour] or BANNER.white
        ui.draw_rect(ix - dot * 0.5, iy - dot * 2.2, dot * 0.4, dot * 2.6, 0.35, 0.22, 0.1, 1)      -- the pole
        ui.draw_rect(ix - dot * 0.1, iy - dot * 2.2, dot * 1.5, dot * 1.1, c[1], c[2], c[3], 1)     -- the cloth
    end
    if mark then
        local ix, iy = spot(mark.x, mark.z)
        icon_at(ix, iy, dot * 1.5, mark.kind)
    end
    for _, o in ipairs(v and v.others or {}) do
        local px, py = spot(o[1], o[2])
        ui.draw_rect(px - dot * 1.8, py - dot * 1.8, dot * 3.6, dot * 3.6, 0.05, 0.05, 0.05, 1)
        ui.draw_rect(px - dot, py - dot, dot * 2, dot * 2, 0.95, 0.2, 0.15, 1)
    end
    local px, _, pz = engine.get_player_position()
    local mx, my = spot(px, pz)
    local half = SIZE * SCALE * 2 ^ (zoom or 0) / 2
    if math.abs(px - cx) > half or math.abs(pz - cz) > half then     -- (off it: a dot, small when very far)
        local s = dot * (math.max(math.abs(px - cx), math.abs(pz - cz)) - half < 1024 and 1.8 or 0.9)
        ui.draw_rect(mx - s, my - s, s * 2, s * 2, 0.05, 0.05, 0.05, 1)
        ui.draw_rect(mx - s * 0.6, my - s * 0.6, s * 1.2, s * 1.2, 0.98, 0.98, 0.98, 1)
        return
    end
    marker(mx, my, math.rad((engine.get_player_look())), dot, 0.98, 0.98, 0.98)
end

local previous_under = render_hud_under
function render_hud_under(W, H, ...)                -- (behind the hotbar, hearts and hunger, down to the screen's edge)
    local id, cx, cz, zoom, small, mark = held()
    local third = engine.get_camera_mode and engine.get_camera_mode() ~= "first"
    local in_main = id and is_map(hotbar.get_slot(hotbar.get_active_slot())) or false
    local second, sx, sz, szoom, smark = other_held()
    offhand(id and small and not third and (second or not in_main and is_map(select(1, hotbar.get_offhand()))) and true or false)
    mainhand(small and in_main and not third or false)
    if id and small and not third then
        hands(false)
        sheet(W, H, id, cx, cz, zoom, true, in_main ~= left_handed(), mark)
        if second then sheet(W, H, second, sx, sz, szoom, true, left_handed(), smark) end
    elseif id and not third then
        hands(true)
        sheet(W, H, id, cx, cz, zoom, false, false, mark)
    else
        hands(false)
        lift = 0
    end
    if previous_under then previous_under(W, H, ...) end
end

-- (quitting with a map in hand: the hand comes back)
local update_before = on_update
function on_update(dt, ...)
    if not mcl.playing() then hands(false) offhand(false) end
    if update_before then return update_before(dt, ...) end
end

engine.register_item_use("map_empty", function(pointed)
    if pointed.repeat_click then return true end
    if mcl.in_nether() then return false end
    local x, _, z = engine.get_player_position()
    local meta = string.format("map=%d,%d,%d", floor(x), floor(z), math.random(1, 999999))
    local slot = hotbar.get_active_slot()
    local name, count = hotbar.get_slot(slot)
    if count <= 1 then hotbar.set_slot(slot, "map", 1, meta)
    elseif mcl.give("map", 1, meta) == 0 then hotbar.set_slot(slot, name, count - 1) end
    mcl.sound("mcl_made_map", { engine.get_player_position() }, 0.8)
    engine.swing_hand()
    return true
end)

-- ---- (1.4) zooming out and copying, at a crafting table ----
mcl.special_recipes[#mcl.special_recipes + 1] = function(grid, size, metas)
    local map, meta, paper, blank, total = nil, "", 0, 0, 0
    for i = 1, size * size do
        local n = grid[i]
        if n ~= "" then
            total = total + 1
            if is_map(n) and not map then map, meta = i, metas and metas[i] or ""
            elseif n == "paper" then paper = paper + 1
            elseif n == "map_empty" then blank = blank + 1
            else return end
        end
    end
    if not map then return end
    local _, cx, cz, zoom = parse(meta)
    if not cx then return end
    local number = meta:match("map=%-?%d+,%-?%d+,(%d+)")
    if blank == 1 and total == 2 then return grid[map], 2, meta end             -- two of the same map
    if size == 3 and map == 5 and paper == 8 and zoom < MAX_ZOOM then            -- paper all round: a step further out
        return grid[map], 1, string.format("map=%d,%d,%s,%d", cx, cz, number, zoom + 1) .. (meta:match(";.*$") or "")
    end
end

mcl.tooltip_lines = mcl.tooltip_lines or {}
mcl.tooltip_lines[#mcl.tooltip_lines + 1] = function(stack, lines)
    if not is_map(stack.name) then return end
    local _, cx, _, zoom = parse(stack.meta)
    if not cx then return end
    lines[#lines + 1] = "Map #" .. stack.meta:match("map=%-?%d+,%-?%d+,(%d+)")
    lines[#lines + 1] = "Scale 1:" .. 2 ^ zoom // 1
end

-- (1.13) click a banner with a map in hand to mark it on that map; click again, or break it, to take the mark off
local function is_banner(block) return block == "banner" or block == "wall_banner" end
local function spots(id)
    local out = {}
    for s in tostring(engine.get_shared("mapbanners:" .. id) or ""):gmatch("[^;]+") do out[#out + 1] = s end
    return out
end
local function keep(id, list) mcl.keep_shared("mapbanners:" .. id, #list > 0 and table.concat(list, ";") .. ";" or "") end
function mcl.world_cmd.map_banner(who, x, y, z, id)
    if not is_banner(engine.get_block_name(x, y, z)) then return end
    local d = engine.get_block_data(x, y, z)
    local colour = tostring(type(d) == "table" and d.values and d.values.c or "white")
    if not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) or not parse("map=" .. tostring(id)) then return end
    local key, list = x .. "," .. y .. "," .. z .. ",", spots(id)
    for i, s in ipairs(list) do
        if s:sub(1, #key) == key then table.remove(list, i) keep(id, list) return end
    end
    if #list >= 32 then return end
    list[#list + 1] = key .. colour
    keep(id, list)
    local all = engine.get_shared("mapbanners") or ""
    if not (";" .. all):find(";" .. id .. ";", 1, true) then mcl.keep_shared("mapbanners", all .. id .. ";") end
end
function mcl.world_cmd.map_banner_gone(_, x, y, z)
    if is_banner(engine.get_block_name(x, y, z)) then return end
    local key = x .. "," .. y .. "," .. z .. ","
    for id in tostring(engine.get_shared("mapbanners") or ""):gmatch("[^;]+") do
        local list = spots(id)
        for i = #list, 1, -1 do if list[i]:sub(1, #key) == key then table.remove(list, i) keep(id, list) end end
    end
end
local click = on_right_click_block
function on_right_click_block(x, y, z, block, held_item, sneaking, repeat_click, ...)
    if not repeat_click and is_banner(block) then
        local name, _, meta = hotbar.get_slot(hotbar.get_active_slot())
        local id = is_map(name) and parse(meta)
        if id then mcl.ask_world("map_banner", x, y, z, id) return true end
    end
    if click then return click(x, y, z, block, held_item, sneaking, repeat_click, ...) end
    return false
end
local broken = on_block_broken
function on_block_broken(x, y, z, ...)
    if (engine.get_shared("mapbanners") or "") ~= "" then mcl.ask_world("map_banner_gone", x, y, z) end
    if broken then return broken(x, y, z, ...) end
end

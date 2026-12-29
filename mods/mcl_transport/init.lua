-- Rails, minecarts and boats. A rail takes its shape from the rails around it (straight, corner or slope).
-- Right-click a rail with a minecart to set it down; right-click the cart to get in. W pushes off, S brakes,
-- Shift gets out. Walking into a cart pushes it. Hit it to pick it up.
-- A minecart with a chest carries 27 stacks. One with a furnace drives itself on coal or charcoal, and pushes
-- the carts in front of it: right-click it with the fuel, standing behind the way it should go.
local riding = require("riding")

-- ---- rails ----
local DIR = { n = { 0, -1 }, e = { 1, 0 }, s = { 0, 1 }, w = { -1, 0 } }
local BACK = { n = "s", s = "n", e = "w", w = "e" }
local ORDER = { "n", "s", "e", "w" }
local SHAPES = { ns = { "n", "s" }, ew = { "e", "w" }, ne = { "n", "e" }, se = { "s", "e" }, sw = { "s", "w" },
                 nw = { "n", "w" }, up_n = { "s", "n" }, up_s = { "n", "s" }, up_e = { "w", "e" }, up_w = { "e", "w" } }

local shape_of = {}     -- block name -> shape
mcl.item("rail", "Rail")
for shape in pairs(SHAPES) do
    local name = "rail_" .. shape
    shape_of[name] = shape
    local slope = shape:sub(1, 3) == "up_"
    engine.register_block(name, 1, 1, 1, "mcl_rail.png", nil, {
        description = "Rail", model = "models/mcl_rail_" .. shape .. ".json", walkable = false, transparent = true,
        cutout = true, hardness = 0.7, tool = "pickaxe", drops = "rail", pick = "rail", in_creative = false,
        waterloggable = false, selection_box = { 0, 0, 0, 1, slope and 1 or 0.125, 1 },          -- (1.10: a slope is a full block to aim at)
    })
end
mcl.shaped("rail", 16, { "i i", "isi", "i i" }, { i = "iron_ingot", s = "stick" })

-- powered and detector rails: straight and sloping only, each off or on
local family = {}       -- block name -> { "powered_rail" | "detector_rail", on }
local STRAIGHT = { ns = true, ew = true, up_n = true, up_s = true, up_e = true, up_w = true }
local function rail_name(fam, shape, on) return fam == "rail" and "rail_" .. shape or fam .. (on and "_on_" or "_") .. shape end
for _, fam in ipairs({ "powered_rail", "detector_rail", "activator_rail" }) do
    local label = ({ powered_rail = "Powered Rail", detector_rail = "Detector Rail", activator_rail = "Activator Rail" })[fam]
    mcl.item(fam, label, "mcl_" .. fam .. ".png")
    for shape in pairs(STRAIGHT) do
        for _, on in ipairs({ false, true }) do
            local name = rail_name(fam, shape, on)
            local picture = "mcl_" .. fam .. (on and "_on" or "")
            shape_of[name], family[name] = shape, { fam, on }
            engine.register_block(name, 1, 1, 1, picture .. ".png", nil, {
                description = label, model = "models/" .. picture .. "_" .. shape .. ".json", walkable = false,
                transparent = true, cutout = true, hardness = 0.7, tool = "pickaxe", drops = fam, pick = fam,
                in_creative = false, waterloggable = false, joins = "mcl_redstone",
                selection_box = { 0, 0, 0, 1, shape:sub(1, 3) == "up_" and 1 or 0.125, 1 },
            })
        end
    end
end
mcl.shaped("powered_rail", 6, { "g g", "gsg", "grg" }, { g = "gold_ingot", s = "stick", r = "redstone" })
mcl.shaped("detector_rail", 6, { "i i", "ipi", "iri" }, { i = "iron_ingot", p = "stone_pressure_plate", r = "redstone" })
mcl.shaped("activator_rail", 6, { "isi", "iti", "isi" }, { i = "iron_ingot", s = "stick", t = "redstone_torch" })     -- (1.5)

local function shape_at(x, y, z) return shape_of[engine.get_block_name(x, y, z)] end
local function rail_at(x, y, z)          -- family, on, shape
    local name = engine.get_block_name(x, y, z)
    if not shape_of[name] then return nil end
    local f = family[name]
    if f then return f[1], f[2], shape_of[name] end
    return "rail", false, shape_of[name]
end
local function has(shape, d) local e = SHAPES[shape]; return e[1] == d or e[2] == d end
local function high(shape, d) return shape == "up_" .. d end     -- does end d sit one block up?

-- the rail that joins end d of the rail at x, y, z: its cell and shape, or nil
local function joined(x, y, z, shape, d)
    local nx, nz, back = x + DIR[d][1], z + DIR[d][2], BACK[d]
    if high(shape, d) then
        local s = shape_at(nx, y + 1, nz)
        if s and has(s, back) and not high(s, back) then return nx, y + 1, nz, s end
    else
        local s = shape_at(nx, y, nz)
        if s and has(s, back) and not high(s, back) then return nx, y, nz, s end
        s = shape_at(nx, y - 1, nz)
        if s and high(s, back) then return nx, y - 1, nz, s end
    end
end

-- where a rail stands next to (x, y, z) in direction d: same height, one up or one down
local function beside(x, y, z, d)
    local nx, nz = x + DIR[d][1], z + DIR[d][2]
    for _, dy in ipairs({ 0, 1, -1 }) do
        if shape_at(nx, y + dy, nz) then return nx, y + dy, nz, dy end
    end
end

local function links(x, y, z)          -- how many ends of the rail here already join another
    local shape, n = shape_at(x, y, z), 0
    for _, d in ipairs(SHAPES[shape]) do if joined(x, y, z, shape, d) then n = n + 1 end end
    return n
end

-- the shape for a rail that should join the directions in "want" (a list of { d, dy }, at most two)
local function shape_for(want, default)
    local a, b = want[1], want[2]
    if not a then return default end
    if not b or b.d == BACK[a.d] then
        if a.dy == 1 then return "up_" .. a.d end
        if b and b.dy == 1 then return "up_" .. b.d end
        return (a.d == "n" or a.d == "s") and "ns" or "ew"
    end
    local first, second = a.d, b.d
    if first == "e" or first == "w" then first, second = second, first end
    return first .. second                    -- ne, nw, se, sw
end

local function set_rail(x, y, z, shape)
    local fam, on, old = rail_at(x, y, z)
    if old == shape or (fam and fam ~= "rail" and not STRAIGHT[shape]) then return end   -- (these never turn corners)
    engine.set_block(x, y, z, rail_name(fam or "rail", shape, on))
    if mcl.redstone_update then mcl.redstone_update(x, y, z) end
end

-- shape the rail at x, y, z: rails already pointing here first, then ones with a free end
local function fit(x, y, z, default)
    local want = {}
    for pass = 1, 2 do
        for _, d in ipairs(ORDER) do
            local nx, ny, nz, dy = beside(x, y, z, d)
            if nx and #want < 2 and not (want[1] and want[1].d == d) then
                local s = shape_at(nx, ny, nz)
                local points = has(s, BACK[d])
                if (pass == 1 and points) or (pass == 2 and not points and links(nx, ny, nz) < 2) then
                    want[#want + 1] = { d = d, dy = dy }
                end
            end
        end
    end
    set_rail(x, y, z, shape_for(want, default))
    return want
end

-- a rail was added at x, y, z: the neighbours it chose turn to meet it, keeping one join they already had
local function turn_neighbours(x, y, z, want)
    for _, w in ipairs(want) do
        local nx, ny, nz = beside(x, y, z, w.d)
        if nx then
            local shape = shape_at(nx, ny, nz)
            local keep = { { d = BACK[w.d], dy = y - ny } }
            for _, d in ipairs(SHAPES[shape]) do
                if #keep < 2 and d ~= BACK[w.d] then
                    local jx, jy = joined(nx, ny, nz, shape, d)
                    if jx then keep[2] = { d = d, dy = jy - ny } end
                end
            end
            set_rail(nx, ny, nz, shape_for(keep, shape))
        end
    end
end

-- a rail at x, y, z, joined to what is around it (default: "ns" or "ew" when there is nothing to join)
function mcl.lay_rail(x, y, z, default, fam)
    default = default or "ns"
    engine.set_block(x, y, z, rail_name(fam or "rail", default))
    local want = fit(x, y, z, default)
    turn_neighbours(x, y, z, want)
    fit(x, y, z, default)                -- (the neighbours have turned: settle this one)
    if mcl.redstone_update then mcl.redstone_update(x, y, z) end
end

-- Where three or four rails meet, redstone throws the points: without power the corner leans south or east,
-- with power north or west.
local points_were = {}
local function junction(x, y, z)
    local power = mcl.redstone_powered(x, y, z)
    local key = x .. "," .. y .. "," .. z
    if power == (points_were[key] or false) then return end
    points_were[key] = power or nil
    local has_rail = {}
    local count = 0
    for _, d in ipairs(ORDER) do if beside(x, y, z, d) then has_rail[d] = true count = count + 1 end end
    if count < 3 then return end
    local ns = has_rail[power and "n" or "s"] and (power and "n" or "s") or (has_rail.n and "n" or "s")
    local ew = has_rail[power and "w" or "e"] and (power and "w" or "e") or (has_rail.w and "w" or "e")
    set_rail(x, y, z, ns .. ew)
end
registry.on_mods_loaded(function()
    for shape in pairs(SHAPES) do mcl.redstone_watch["rail_" .. shape] = junction end
end)

for _, item in ipairs({ "rail", "powered_rail", "detector_rail", "activator_rail" }) do
engine.register_item_use(item, function(pointed)
    local a = pointed.above
    if not pointed.under or not a or not engine.is_replaceable(a.x, a.y, a.z)
       or not mcl.holds(a.x, a.y - 1, a.z) then return false end
    local yaw = math.rad((engine.get_player_look()))
    local default = math.abs(math.cos(yaw)) > math.abs(math.sin(yaw)) and "ew" or "ns"
    mcl.lay_rail(a.x, a.y, a.z, default, item)
    engine.swing_hand()
    if not engine.is_creative() then
        local slot = hotbar.get_active_slot()
        local name, count = hotbar.get_slot(slot)
        if count > 1 then hotbar.set_slot(slot, name, count - 1) else hotbar.set_slot(slot, "air", 0) end
    end
    return true
end)
end

-- a powered rail is on if redstone reaches it, or a lit one within eight rails of it along the track
local RUN = 8
local function power_run(x, y, z)
    local kind = rail_at(x, y, z)                  -- powered and activator rails each carry their own power along
    local cells, seen = { { x, y, z } }, { [x .. "," .. y .. "," .. z] = 1 }
    local at = 1
    while at <= #cells and #cells < 128 do
        local c = cells[at]
        at = at + 1
        c.next = {}
        local shape = shape_at(c[1], c[2], c[3])
        for _, d in ipairs(SHAPES[shape]) do
            local nx, ny, nz = joined(c[1], c[2], c[3], shape, d)
            if nx and rail_at(nx, ny, nz) == kind then
                local key = nx .. "," .. ny .. "," .. nz
                if not seen[key] then cells[#cells + 1] = { nx, ny, nz }; seen[key] = #cells end
                c.next[#c.next + 1] = seen[key]
            end
        end
    end
    local steps, queue = {}, {}
    for i, c in ipairs(cells) do
        if mcl.redstone_powered(c[1], c[2], c[3]) then steps[i] = 0; queue[#queue + 1] = i end
    end
    local q = 1
    while q <= #queue do
        local i = queue[q]
        q = q + 1
        if steps[i] < RUN then
            for _, j in ipairs(cells[i].next or {}) do
                if not steps[j] then steps[j] = steps[i] + 1; queue[#queue + 1] = j end
            end
        end
    end
    for i, c in ipairs(cells) do
        local _, on, shape = rail_at(c[1], c[2], c[3])
        local want = steps[i] ~= nil
        if want ~= on then
            engine.set_block(c[1], c[2], c[3], rail_name(kind, shape, want))
            mcl.redstone_update(c[1], c[2], c[3])
        end
    end
end
for name, f in pairs(family) do
    if f[1] == "powered_rail" or f[1] == "activator_rail" then mcl.redstone_watch[name] = power_run
    else mcl.redstone_source(name, f[2]) end
end

-- detector rails: on while a cart is on them
local detecting = {}        -- "x,y,z" -> { x, y, z }
local CARTS = { "mcl:minecart", "mcl:chest_minecart", "mcl:furnace_minecart", "mcl:tnt_minecart", "mcl:hopper_minecart",
                "mcl:spawner_minecart", "mcl:command_block_minecart" }
local function detect()
    local here = {}
    local carts = {}
    for _, kind in ipairs(CARTS) do
        for _, e in ipairs(entities.get_all(kind)) do carts[#carts + 1] = e end
    end
    for _, e in ipairs(carts) do
        local x, y, z = e:get_pos()
        if x then
            x, y, z = math.floor(x), math.floor(y), math.floor(z)
            if rail_at(x, y, z) ~= "detector_rail" then y = y - 1 end       -- (on the way down a slope)
            if rail_at(x, y, z) == "detector_rail" then here[x .. "," .. y .. "," .. z] = { x, y, z } end
        end
    end
    for key, c in pairs(here) do
        detecting[key] = c
        local _, on, shape = rail_at(c[1], c[2], c[3])
        if not on then
            engine.set_block(c[1], c[2], c[3], rail_name("detector_rail", shape, true))
            mcl.redstone_update(c[1], c[2], c[3])
        end
    end
    for key, c in pairs(detecting) do
        if not here[key] then
            local fam, on, shape = rail_at(c[1], c[2], c[3])
            if fam == "detector_rail" and on then
                engine.set_block(c[1], c[2], c[3], rail_name("detector_rail", shape, false))
                mcl.redstone_update(c[1], c[2], c[3])
            end
            detecting[key] = nil
        end
    end
end
local detect_wait = 0
local previous_update = on_update
function on_update(dt, ...)
    if mcl.playing() and engine.is_authority() then
        detect_wait = detect_wait - dt
        if detect_wait <= 0 then detect_wait = 0.1; detect() end
    end
    if previous_update then return previous_update(dt, ...) end
end
-- (left on when the world was closed)
engine.register_abm({ label = "release detector rails", interval = 1, chance = 1,
    nodenames = { "detector_rail_on_ns", "detector_rail_on_ew", "detector_rail_on_up_n", "detector_rail_on_up_s",
                  "detector_rail_on_up_e", "detector_rail_on_up_w" },
    action = function(x, y, z) detecting[x .. "," .. y .. "," .. z] = { x, y, z } end })

local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, ...)
    if mcl.authority() and shape_at(x, y + 1, z) then                -- the block under a rail: the rail comes off
        local item = rail_at(x, y + 1, z)
        engine.set_block(x, y + 1, z, "air")
        if not engine.is_creative() then engine.drop_item(item, 1, x + 0.5, y + 1.2, z + 0.5) end
    end
    if previous_broken then return previous_broken(x, y, z, block, ...) end
end

-- ---- the minecart ----
mcl.item("minecart", "Minecart")
mcl.stack_size.minecart = 1
mcl.shaped("minecart", 1, { "i i", "iii" }, { i = "iron_ingot" })
for _, v in ipairs({ { "chest_minecart", "Minecart with Chest", "chest" },
                     { "furnace_minecart", "Minecart with Furnace", "furnace" } }) do
    mcl.item(v[1], v[2])
    mcl.stack_size[v[1]] = 1
    mcl.shaped(v[1], 1, { "b", "m" }, { b = v[3], m = "minecart" })
end
-- (1.5) with TNT, and with a hopper. (The one with a spawner has no item: /summon spawner_minecart.)
for _, v in ipairs({ { "tnt_minecart", "Minecart with TNT", "tnt" }, { "hopper_minecart", "Minecart with Hopper", "hopper" } }) do
    mcl.item(v[1], v[2])
    mcl.stack_size[v[1]] = 1
    mcl.shaped(v[1], 1, { "b", "m" }, { b = v[3], m = "minecart" })
end

-- (1.7) with a command block (creative: there is no recipe, as in Minecraft)
mcl.item("command_block_minecart", "Minecart with Command Block")
mcl.stack_size.command_block_minecart = 1

local MAX = 8                      -- the fastest a cart travels (blocks a second)
local MOMENTUM = 40                -- ...though it can be carrying more, which keeps it at that for longer
-- Minecraft's numbers, per second: what a powered rail adds, what a slope pulls, and how much speed is kept each
-- twentieth of a second with someone aboard and without
local BOOST, SLOPE = 24, 3.125
local KEEP_RIDDEN, KEEP_EMPTY = 0.997, 0.96
local MOTOR = 3.5                  -- how fast a furnace cart drives (blocks a second)
local FUEL = { coal = 180, charcoal = 180 }       -- seconds of driving
local SLOTS = 27

local function edge(c, d)       -- the point on the track at end d of the cart's cell
    return c[1] + 0.5 + DIR[d][1] * 0.5, c[2] + 0.07 + (high(c.shape, d) and 1 or 0), c[3] + 0.5 + DIR[d][2] * 0.5
end

local function place(self)      -- put the cart at its spot on the track, facing along it
    local c = self.cart
    local ax, ay, az = edge(c, c.from)
    local bx, by, bz = edge(c, c.to)
    local t, u = c.t, 1 - c.t
    local x, y, z, dx, dz
    if c.to == BACK[c.from] then
        x, y, z = ax + (bx - ax) * t, ay + (by - ay) * t, az + (bz - az) * t
        dx, dz = bx - ax, bz - az
    else                                          -- a corner: a curve bending about the middle of the block
        local mx, mz = c[1] + 0.5, c[3] + 0.5
        x, y, z = u * u * ax + 2 * u * t * mx + t * t * bx, ay, u * u * az + 2 * u * t * mz + t * t * bz
        dx, dz = u * (mx - ax) + t * (bx - mx), u * (mz - az) + t * (bz - mz)
    end
    self:set_pos(x, y, z)
    self:set_yaw(math.deg(math.atan(dz, dx)))
    return x, y, z, dx, dz
end

-- find the track under the cart (when it is set down, or the world loads)
local function attach(self)
    local x, y, z = self:get_pos()
    local cx, cz = math.floor(x), math.floor(z)
    for _, cy in ipairs({ math.floor(y), math.floor(y) - 1 }) do
        local shape = shape_at(cx, cy, cz)
        if shape then
            self.cart = { cx, cy, cz, shape = shape, from = SHAPES[shape][1], to = SHAPES[shape][2], t = 0.5 }
            return true
        end
    end
    self.cart = nil
end

local function turn_round(c) c.from, c.to, c.t, c.v = c.to, c.from, 1 - c.t, -c.v end

-- moves the cart along; true when it has run off the end of the line
local function roll(c, dt)
    if c.v < 0 then turn_round(c) end
    c.t = c.t + math.min(c.v, MAX) * dt
    while c.t >= 1 do
        local nx, ny, nz, shape = joined(c[1], c[2], c[3], c.shape, c.to)
        if not nx then                                      -- end of the line
            c.t = 1
            local ax, ay, az = c[1] + DIR[c.to][1], c[2] + (high(c.shape, c.to) and 1 or 0), c[3] + DIR[c.to][2]
            if c.v > 0.6 and not engine.is_opaque(ax, ay, az) then return true end
            c.v = 0
            return
        end
        local from = BACK[c.to]
        local e = SHAPES[shape]
        c[1], c[2], c[3], c.shape = nx, ny, nz, shape
        c.from, c.to = from, e[1] == from and e[2] or e[1]
        c.t = c.t - 1
    end
end

-- ---- off the rails ----
-- A cart that has left the track flies on, falls, and slides to a stop. If it meets a rail again it takes to it.
local function derail(self, vx, vy, vz)
    local c = self.cart
    self.free = { vx, vy, vz, left = c and (c[1] .. "," .. c[2] .. "," .. c[3]) }
    self.cart, self.dir = nil, nil
end

local function free_step(self, dt)
    local f = self.free
    local x, y, z = self:get_pos()
    if not x then return end
    if y < -128 then riding.dismount_all(self) self:remove() return end
    local cx, cy, cz = math.floor(x), math.floor(y), math.floor(z)
    for _, ry in ipairs({ cy, cy - 1 }) do
        if shape_at(cx, ry, cz) and f.left ~= cx .. "," .. ry .. "," .. cz and f[2] <= 0 and y - ry < 1.2 then
            attach(self)
            local c = self.cart
            if c then
                local ax, az = DIR[c.to][1] - DIR[c.from][1], DIR[c.to][2] - DIR[c.from][2]
                local len = math.max(0.001, math.sqrt(ax * ax + az * az))
                c.v = (f[1] * ax + f[3] * az) / len
                self.free = nil
                return
            end
        end
    end
    f[2] = math.max(-30, f[2] - 16 * dt)
    local nx, ny, nz = x + f[1] * dt, y + f[2] * dt, z + f[3] * dt
    local ahead = math.sqrt(f[1] * f[1] + f[3] * f[3])
    if ahead > 0.01 and mcl.holds(math.floor(nx + f[1] / ahead * 0.45), math.floor(y + 0.2), math.floor(nz + f[3] / ahead * 0.45))
       and not shape_at(math.floor(nx + f[1] / ahead * 0.45), math.floor(y + 0.2), math.floor(nz + f[3] / ahead * 0.45)) then
        nx, nz, f[1], f[3] = x, z, 0, 0
    end
    if f[2] <= 0 and mcl.holds(math.floor(nx), math.floor(ny - 0.01), math.floor(nz)) then
        ny, f[2] = math.floor(ny - 0.01) + 1, 0
        local keep = 0.5 ^ (20 * dt)
        f[1], f[3] = f[1] * keep, f[3] * keep
        for _, p in ipairs(entities.get_players()) do            -- walking into it pushes it
            local ox, oz = x - p.x, z - p.z
            local d = math.sqrt(ox * ox + oz * oz)
            if p.name ~= self.rider and math.abs(p.y - y) < 1.2 and d < 0.8 and d > 0.05 then f[1], f[3] = ox / d * 2, oz / d * 2 end
        end
    end
    self:set_pos(nx, ny, nz)
    if ahead > 0.5 then self:set_yaw(math.deg(math.atan(f[3], f[1]))) end
    if self.rider then
        self.mount_t = (self.mount_t or 0) + dt
        local i = engine.player_input and engine.player_input(self.rider)
        if i and self.mount_t > 0.5 and i.sneak then riding.dismount(self) return end
        mcl.move_player(self.rider, nx, ny + 0.1, nz)
    end
end

local function break_cart(self, player)
    local x, y, z = self:get_pos()
    riding.dismount_all(self)
    self:remove()
    for _, s in pairs(self.data.items or {}) do                 -- what was in the chest spills out
        if s ~= 0 then engine.drop_item(s[3] ~= "" and s[1] .. "|" .. s[3] or s[1], s[2], x, y + 0.5, z) end
    end
    for _, s in pairs(self.data.hopper or {}) do
        if s ~= 0 then engine.drop_item(s[3] ~= "" and s[1] .. "|" .. s[3] or s[1], s[2], x, y + 0.5, z) end
    end
    self.data.items, self.data.hopper = nil, nil
    if not mcl.player_creative(player) and self.name ~= "mcl:spawner_minecart" then
        engine.drop_item(self.name:sub(5), 1, x, y + 0.5, z)
    end
end

-- the TNT on a cart goes off: the faster it was going, the bigger the bang. Rails and what holds them are left.
local function blow_up(self)
    local x, y, z = self:get_pos()
    local speed = math.abs(self.cart and self.cart.v or 0)
    riding.dismount_all(self)
    self:remove()
    local kept = {}
    for dx = -5, 5 do for dy = -3, 3 do for dz = -5, 5 do
        local bx, by, bz = math.floor(x) + dx, math.floor(y) + dy, math.floor(z) + dz
        if shape_at(bx, by, bz) then
            kept[#kept + 1] = { bx, by - 1, bz, engine.get_block_name(bx, by - 1, bz), engine.get_metadata(bx, by - 1, bz) }
            kept[#kept + 1] = { bx, by, bz, engine.get_block_name(bx, by, bz), 0 }
        end
    end end end
    explosions.explode(x, y + 0.5, z, { power = 4 + math.min(speed, 8) * 0.6 * math.random(), source = "a TNT minecart",
        breaks_blocks = engine.get_shared("gamerule.mobGriefing") ~= "false" })
    for _, k in ipairs(kept) do
        if k[4] ~= "air" and engine.get_block_name(k[1], k[2], k[3]) ~= k[4] then
            engine.set_block(k[1], k[2], k[3], k[4])
            if (k[5] or 0) ~= 0 then engine.set_block_meta(k[1], k[2], k[3], k[4], k[5]) end
        end
    end
end
mcl.cart_explode = blow_up
local function prime(self)
    if self.data.fuse then return end
    self.data.fuse = 4
    local x, y, z = self:get_pos()
    mcl.sound("tnt_ignite", { x, y, z }, 0.8)
end

mcl.prime_cart = prime

-- what the two loads that do something do each step; true when the cart has gone
local function load_step(self, c, dt, x, y, z)
    local fam, lit = rail_at(c[1], c[2], c[3])
    if self.name == "mcl:tnt_minecart" then
        if fam == "activator_rail" and lit then prime(self) end
        if self.data.fuse then
            self.data.fuse = self.data.fuse - dt
            if self.set_tint then self:set_tint(1, 1, 1, math.floor(self.data.fuse * 4) % 2 == 0 and 0.75 or 0) end
            if self.data.fuse <= 0 then blow_up(self) return true end
        end
    elseif self.name == "mcl:hopper_minecart" and mcl.hopper then
        if fam == "activator_rail" then self.data.locked = lit or nil end      -- (a lit one stops it taking things)
        self.suck = (self.suck or 0) - dt
        if self.data.locked or self.suck > 0 then return false end
        self.suck = 0.2
        local box = mcl.hopper.cart_box(self)
        for _, it in ipairs(entities.items_near(x, y + 0.3, z, 1.3)) do
            local name, meta = it.item:match("^([^|]+)|(.*)$")
            name, meta = name or it.item, meta or ""
            local took = false
            for _ = 1, it.count do
                if not mcl.hopper.insert(box, name, meta, "above") then break end
                entities.take_item(it.id)
                took = true
            end
            if took then return false end
        end
        local above = mcl.hopper.any_box(c[1], c[2] + 1, c[3])                  -- a container over the track
        if above then
            local list = above.kind == "furnace" and "output" or above.kind == "brewing_stand" and "bottles" or "main"
            for i = 1, above.size(list) do
                local name, count, meta = above.get(list, i)
                if name and mcl.hopper.insert(box, name, meta, "above") then
                    if count > 1 then above.set(list, i, name, count - 1, meta) else above.set(list, i) end
                    break
                end
            end
        end
    elseif self.name == "mcl:command_block_minecart" then
        -- over a lit activator rail it says its command, twice a second
        self.say_in = math.max(0, (self.say_in or 0) - dt)
        if fam == "activator_rail" and lit and self.say_in <= 0 and self.data.command and mcl.run_command then
            self.say_in = 0.5
            mcl.run_command(self.data.command, { x, y + 0.5, z })
        end
    elseif self.name == "mcl:spawner_minecart" then
        self.spawn_in = (self.spawn_in or math.random(10, 40)) - dt
        if self.spawn_in <= 0 then
            self.spawn_in = math.random(10, 40)
            for _, p in ipairs(entities.get_players()) do
                if (p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2 < 256 then
                    local kind = self.data.mob or "pig"
                    if #entities.in_radius(x, y, z, 8, "mcl:" .. kind) < 6 then
                        for _ = 1, math.random(1, 4) do
                            entities.spawn("mcl:" .. kind, x + math.random(-30, 30) / 10, y + 0.3, z + math.random(-30, 30) / 10)
                        end
                        mcl.tell_all("cart_smoke", x, y, z)
                    end
                    break
                end
            end
        end
    end
    return false
end

-- the chest on a cart, for the chest screen (mcl_inventory): like containers.at, or nil once the cart is gone
function mcl.cart_box(id)
    local e = entities.get(math.tointeger(id) or id)
    if e and e.name == "mcl:hopper_minecart" and e:is_alive() and mcl.hopper then
        local box = mcl.hopper.cart_box(e)
        return { size = function() return 5 end, resize = function() end, pos = function() return e:get_pos() end,
                 stack = function(_, _, i) return box.get("main", i) end,
                 set_stack = function(_, _, i, name, count, meta) box.set("main", i, name, count, meta) end }
    end
    if not e or e.name ~= "mcl:chest_minecart" or not e:is_alive() then return nil end
    local items = e.data.items
    if not items then
        items = {}
        for i = 1, SLOTS do items[i] = 0 end
        e.data.items = items
    end
    return {
        size = function() return SLOTS end,
        resize = function() end,
        pos = function() return e:get_pos() end,
        stack = function(_, _, i)
            local s = items[i]
            if s and s ~= 0 then return s[1], s[2], s[3] end
        end,
        set_stack = function(_, _, i, name, count, meta)
            items[i] = name and { name, count, meta or "" } or 0
        end,
    }
end

function mcl.game_cmd.cart_smoke(x, y, z)
    if particles and particles.spawn then
        particles.spawn({ pos = { x, y + 1.0, z }, texture = "mcl_smoke_particle.png", amount = 2,
            spread = { 0.15, 0.1, 0.15 }, velocity = { 0, 0.7, 0 }, gravity = 0, life = 1.2, size = 0.22 })
    end
end

-- Can this cart not move towards (nx, nz): at the end of its line, or up against one that can't?
local function blocked(o, nx, nz, depth)
    local c, dir = o.cart, o.dir
    if not c or not dir then return false end
    local ahead = dir[1] * nx + dir[2] * nz > 0
    local to, gone = ahead and c.to or c.from, ahead and c.t or 1 - c.t
    if gone > 0.97 and not joined(c[1], c[2], c[3], c.shape, to) then return true end
    if depth >= 12 then return false end
    local x, y, z = o:get_pos()
    for _, kind in ipairs(CARTS) do
        for _, p in ipairs(entities.in_radius(x, y, z, 1.6, kind)) do
            local px, py, pz = p:get_pos()
            local along, d2 = (px - x) * nx + (pz - z) * nz, (px - x) ^ 2 + (pz - z) ^ 2
            if p.id ~= o.id and along > 0.05 and d2 < 1.3 and math.abs(py - y) < 1.1 and blocked(p, nx, nz, depth + 1) then
                return true
            end
        end
    end
    return false
end

-- Carts don't pass through each other: the one running into another hands it its speed. A burning furnace cart
-- keeps its own, so it can push a row of them.
local function bump(self, c, x, y, z, dx, dz, dt)
    local motor = (self.data.fuel or 0) > 0
    for _, kind in ipairs(CARTS) do
        for _, o in ipairs(entities.in_radius(x, y, z, 1.6, kind)) do
            local oc = o.cart
            if o.id ~= self.id and oc then
                local ox, oy, oz = o:get_pos()
                local nx, nz = ox - x, oz - z
                local d = math.sqrt(nx * nx + nz * nz)
                if d > 0.01 and d < 1.6 and math.abs(oy - y) < 1.1 then
                    nx, nz = nx / d, nz / d
                    local mine = dx * nx + dz * nz
                    local odir = o.dir or { dx, dz }
                    local theirs = odir[1] * nx + odir[2] * nz
                    if math.abs(mine) > 0.3 and math.abs(theirs) > 0.3 then
                        local a, b = c.v * mine, (oc.v or 0) * theirs     -- speeds along the line between us
                        if blocked(o, nx, nz, 0) then                  -- it has nowhere to go: stay a cart's length off
                            local cap = math.max(-1, (d - 1.0) / dt)
                            if a > cap then c.v = cap * (mine > 0 and 1 or -1) end
                        elseif d < 1.05 and (a > b or d < 0.9) then
                            local na, nb
                            if motor then na, nb = a, math.max(a, b) + 0.3
                            else na, nb = (a + b) / 2 - 0.3, (a + b) / 2 + 0.3 end
                            c.v = na * (mine > 0 and 1 or -1)
                            oc.v = nb * (theirs > 0 and 1 or -1)
                        end
                    end
                end
            end
        end
    end
end

-- a furnace cart drives the way it was last heading, round corners and all
local function drive(self, c, dt, dx, dz)
    local fuel = self.data.fuel or 0
    if fuel <= 0 then return end
    self.data.fuel = math.max(0, fuel - dt)
    local h = self.data.heading or { dx, dz }
    local s = dx * h[1] + dz * h[2] >= 0 and 1 or -1
    c.v = c.v + math.max(-8 * dt, math.min(8 * dt, s * MOTOR - c.v))
    self.data.heading = { dx * s, dz * s }
end

local function show_fire(self)
    local lit = (self.data.fuel or 0) > 0
    if lit ~= self.lit then
        self.lit = lit
        self:set_model("mcl_furnace_minecart" .. (lit and "_lit" or "") .. ".geo.json", "mcl_furnace_minecart_entity.png")
    end
end

local function cart_step(self, dt)
        if self.free then free_step(self, dt) return end
        local c = self.cart
        if not c or shape_at(c[1], c[2], c[3]) == nil then
            if not attach(self) then derail(self, 0, 0, 0) end     -- the rail went from under it: it drops
            return
        end
        c.shape = shape_at(c[1], c[2], c[3])
        if c.from ~= SHAPES[c.shape][1] and c.from ~= SHAPES[c.shape][2] then attach(self) return end
        c.v = c.v or 0
        dt = math.min(dt, 0.1)
        local x, y, z, dx, dz = place(self)
        local len = math.sqrt(dx * dx + dz * dz)
        if len > 0 then dx, dz = dx / len, dz / len end
        self.dir = { dx, dz }

        -- slopes pull, the track slows
        if high(c.shape, c.to) then c.v = c.v - SLOPE * dt
        elseif high(c.shape, c.from) then c.v = c.v + SLOPE * dt
        end
        c.v = c.v * (self.rider and KEEP_RIDDEN or KEEP_EMPTY) ^ (20 * dt)
        if math.abs(c.v) < 0.05 then c.v = 0 end

        local fam, lit = rail_at(c[1], c[2], c[3])
        if fam == "powered_rail" then
            if not lit then                                     -- a brake: it stops a cart, and holds it on a slope
                c.v = c.v * 0.5 ^ (20 * dt)
                if math.abs(c.v) < 0.6 then c.v = 0 end
            elseif math.abs(c.v) > 0.05 then
                c.v = c.v + (c.v > 0 and BOOST or -BOOST) * dt
            else                                                -- standing: away from a block at the end of the rail
                local function walled(d) return engine.is_opaque(c[1] + DIR[d][1], c[2], c[3] + DIR[d][2]) end
                if walled(c.from) and not walled(c.to) then c.v = 2
                elseif walled(c.to) and not walled(c.from) then c.v = -2 end
            end
        end

        if self.rider then
            self.mount_t = (self.mount_t or 0) + dt
            local i = engine.player_input and engine.player_input(self.rider)
            if i and self.mount_t > 0.5 and i.sneak then riding.dismount(self) return end
            if i and i.forward then                                 -- push off the way you look
                local yaw = math.rad(i.yaw or 0)
                local ahead = math.cos(yaw) * dx + math.sin(yaw) * dz
                c.v = c.v + (ahead >= 0 and 4 or -4) * dt
            end
            if i and i.back then c.v = c.v * math.max(0, 1 - 4 * dt) end
        else
            for _, p in ipairs(entities.get_players()) do            -- walking into it pushes it
                local ox, oz = x - p.x, z - p.z
                if math.abs(p.y - y) < 1.2 and ox * ox + oz * oz < 0.64 then
                    local along = ox * dx + oz * dz
                    if math.abs(along) > 0.05 then c.v = along > 0 and math.max(c.v, 2) or math.min(c.v, -2) end
                end
            end
        end

        if self.name == "mcl:furnace_minecart" then
            drive(self, c, dt, dx, dz)
            show_fire(self)
            self.puff = (self.puff or 0) - dt
            if self.lit and self.puff <= 0 then self.puff = 0.3; mcl.tell_all("cart_smoke", x, y, z) end
        end
        bump(self, c, x, y, z, dx, dz, dt)

        c.v = math.max(-MOMENTUM, math.min(MOMENTUM, c.v))
        if c.v ~= 0 then
            local off = roll(c, dt)
            local ex, ez
            x, y, z, ex, ez = place(self)       -- (which way the track runs here now: the other carts ask)
            local l = math.sqrt(ex * ex + ez * ez)
            if l > 0 then self.dir = { ex / l, ez / l } end
            if off then
                local speed = math.min(c.v, MAX)
                local rise = high(c.shape, c.to) and speed or high(c.shape, c.from) and -speed or 0
                derail(self, DIR[c.to][1] * speed, rise, DIR[c.to][2] * speed)
                return
            end
        end
        if self.rider then mcl.move_player(self.rider, x, y + 0.1, z) end
        if self.rider then                                        -- (1.8) a lit activator rail throws its rider off
            local fam, lit = rail_at(c[1], c[2], c[3])
            if fam == "activator_rail" and lit then riding.dismount(self) end
        end
        load_step(self, c, dt, x, y, z)
end

-- A slow frame is taken in small steps, so a cart goes as far in a second however fast the game is drawing
local function cart_steps(self, dt)
    local left = math.min(dt, 0.5)
    while left > 0.0001 and self:is_alive() do
        cart_step(self, math.min(left, 0.05))
        left = left - 0.05
    end
end

local function cart(name, model, texture, on_right_click)
    entities.register(name, {
        hitbox = { 0.98, 0.7 }, health = 6, model = model, texture = texture,
        gravity = false, collides = false, knockback = false, solid = false,
        on_spawn = function(self) self._riding_opts = {} attach(self) end,
        on_punch = function(self, player)
            -- a TNT cart hit while it is running, or burning, goes off instead of coming to pieces
            if self.name == "mcl:tnt_minecart" and (self.data.fuse or math.abs(self.cart and self.cart.v or 0) > 3) then
                prime(self)
                return true
            end
            break_cart(self, player)
            return true
        end,
        on_right_click = on_right_click,
        on_step = cart_steps,
    })
end

cart("mcl:minecart", "mcl_minecart.geo.json", "mcl_minecart_entity.png", function(self, player)
    if self.rider == player then return end
    if not self.rider then riding.mount(self, player) end
end)
cart("mcl:chest_minecart", "mcl_chest_minecart.geo.json", "mcl_chest_minecart_entity.png", function(self, player)
    mcl.open_cart(player, self.id)
    return true
end)
cart("mcl:furnace_minecart", "mcl_furnace_minecart.geo.json", "mcl_furnace_minecart_entity.png", function(self, player, item)
    local x, y, z = self:get_pos()
    for _, p in ipairs(entities.get_players()) do           -- it will go away from whoever touched it last
        if p.name == player then
            local hx, hz = x - p.x, z - p.z
            local d = math.sqrt(hx * hx + hz * hz)
            if d > 0.05 then self.data.heading = { hx / d, hz / d } end
        end
    end
    if FUEL[item or ""] then
        self.data.fuel = math.min(1600, (self.data.fuel or 0) + FUEL[item])
        if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end
    end
    return true
end)

cart("mcl:tnt_minecart", "mcl_tnt_minecart.geo.json", "mcl_tnt_minecart_entity.png", function() return true end)
cart("mcl:hopper_minecart", "mcl_hopper_minecart.geo.json", "mcl_hopper_minecart_entity.png", function(self, player)
    mcl.open_cart(player, self.id, "hopper")
    return true
end)
cart("mcl:spawner_minecart", "mcl_spawner_minecart.geo.json", "mcl_spawner_minecart_entity.png", function() return true end)

cart("mcl:command_block_minecart", "mcl_tnt_minecart.geo.json", "mcl_command_minecart_entity.png", function(self, player)
    if mcl.player_creative(player) then mcl.tell(player, "cart_screen", self.id, self.data.command or "") end
    return true
end)

-- /cartcommand: what the nearest cart with a command block says (creative; in others' worlds, operators)
function mcl.world_cmd.cart_command(who, text)
    if not mcl.player_creative(who) or not (mcl.mine(who) or (engine.is_player_operator and engine.is_player_operator(who))) then return end
    local x, y, z = mcl.player_pos(who)
    if not x then return end
    local cart_ = entities.in_radius(x, y, z, 6, "mcl:command_block_minecart")[1]
    if not cart_ then return mcl.tell(who, "say", "No cart with a command block is near") end
    cart_.data.command = tostring(text):sub(1, 200)
    mcl.tell(who, "say", "The cart will say: " .. cart_.data.command)
end
if chat and chat.register_command then
    chat.register_command("cartcommand", "/cartcommand <command>", "Sets the command of the command block cart near you")
end
local previous_command_chat = on_chat_command
function on_chat_command(text, ...)
    local rest = tostring(text):match("^/?cartcommand%s+(.+)$")
    if rest and engine.is_creative() then mcl.ask_world("cart_command", rest) return true end
    if previous_command_chat then return previous_command_chat(text, ...) end
    return false
end

-- /summon spawner_minecart [zombie|pig|...]: onto the rail you stand by (creative; there is no item for it)
function mcl.world_cmd.cart_spawner(who, mob)
    if not mcl.player_creative(who) then return end
    for _, p in ipairs(entities.get_players()) do
        if p.name == who then
            for _, d in ipairs({ { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                for dy = 0, -1, -1 do
                    local x, y, z = math.floor(p.x) + d[1], math.floor(p.y) + dy, math.floor(p.z) + d[2]
                    if shape_at(x, y, z) then
                        local e = entities.spawn("mcl:spawner_minecart", x + 0.5, y + 0.07, z + 0.5)
                        if e and mcl.summonable and mcl.summonable[mob] then e.data.mob = mob end
                        return
                    end
                end
            end
            mcl.tell(who, "say", "Stand on or beside a rail first")
        end
    end
end
if chat and chat.register_command then
    chat.register_command("summon spawner_minecart", "/summon spawner_minecart [creature]", "Puts a cart with a spawner on the rail by you")
end
local previous_cart_chat = on_chat_command
function on_chat_command(text, ...)
    local mob = tostring(text):match("^/?summon%s+spawner_minecart%s*([%a_]*)")
    if mob then mcl.ask_world("cart_spawner", mob) return true end
    if previous_cart_chat then return previous_cart_chat(text, ...) end
    return false
end

for _, kind in ipairs(CARTS) do
    engine.register_item_use(kind:sub(5), function(pointed)
        local u = pointed.under
        if not u or pointed.repeat_click or not shape_of[u.name] then return false end
        mcl.ask_world("vehicle", kind, u.x + 0.5, u.y + 0.07, u.z + 0.5, 0)
        engine.swing_hand()
        if not engine.is_creative() then hotbar.set_slot(hotbar.get_active_slot(), "air", 0) end
        return true
    end)
end

function mcl.world_cmd.vehicle(who, kind, x, y, z, yaw, wood)
    local ok = kind == "mcl:boat"
    for _, k in ipairs(CARTS) do ok = ok or kind == k end
    if not ok or not mcl.near(who, x, y, z) then return end
    local v = entities.spawn(kind, x, y, z)
    if v and kind == "mcl:boat" then
        v.yaw = yaw; v:set_yaw(yaw)
        if wood == "spruce" or wood == "birch" or wood == "jungle" or wood == "acacia" or wood == "dark_oak" then
            v.wood = wood; v:set_model("mcl_boat.geo.json", "mcl_boat_" .. wood .. "_entity.png")
        end
    end
    if v then mcl.sound(kind == "mcl:boat" and "default_place_node_hard" or "default_place_node_metal", { x, y, z }, 0.7) end
end

-- ---- boats ----
-- Right-click water with a boat to set it down, right-click the boat to get in. W paddles the way it points,
-- A and D turn it, S backs up, Shift gets out. Hit it to pick it up.
mcl.item("boat", "Boat")
mcl.stack_size.boat = 1
mcl.shaped("boat", 1, { "p p", "ppp" }, { p = "planks" })
-- (1.9) one of each wood
local BOATS = { "boat" }
for _, w in ipairs({ "spruce", "birch", "jungle", "acacia", "dark_oak" }) do
    local item = w .. "_boat"
    mcl.item(item, (w:gsub("_", " "):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end)) .. " Boat")
    mcl.stack_size[item] = 1
    mcl.shaped(item, 1, { "p p", "ppp" }, { p = w .. "_planks" })
    BOATS[#BOATS + 1] = item
end
if mcl.creative_add then mcl.creative_add("Transportation", BOATS) end
local function boat_item(self) return self.wood and (self.wood .. "_boat") or "boat" end
local function paint(self) self:set_model("mcl_boat.geo.json", "mcl_boat_" .. (self.wood or "oak") .. "_entity.png") end
local ICE = { ice = true, packed_ice = true, frosted_ice = true, frosted_ice_1 = true, frosted_ice_2 = true, frosted_ice_3 = true }
-- creatures that drift into a boat with room sit down in it
local TOO_BIG = { ["mcl:boat"] = true, ["mcl:dragon"] = true, ["mcl:ghast"] = true, ["mcl:iron_golem"] = true,
                  ["mcl:wither"] = true, ["mcl:elder_guardian"] = true, ["mcl:shulker"] = true, ["mcl:minecart"] = true }
local function take_aboard(self, x, y, z)
    if #(self.passengers or {}) > 0 then return end
    local c = self.cargo
    if c then
        if c:is_alive() and c:get_attached() then return end
        self.cargo = nil
    end
    for _, e in ipairs(entities.in_radius(x, y, z, 1.5)) do
        if e.name and e.name:find("^mcl:") and not TOO_BIG[e.name] and mcl.passenger_kinds[e.name]
           and not e:get_attached() then
            e:attach_to(self, 0, 0.1, -0.6, true)
            self.cargo = e
            return
        end
    end
end
local function unload(self) if self.cargo and self.cargo:is_alive() then self.cargo:detach() end self.cargo = nil end

local BOAT_SPEED = 8

-- four lily pads in a few seconds break a boat up (1.9: the shore no longer does)
local function crash(self, x, y, z)
    if self.told_who then mcl.tell(self.told_who, "rowing", false) end
    riding.dismount_all(self)
    unload(self)
    self:remove()
    if math.random() < 0.5 then engine.drop_item(boat_item(self), 1, x, y + 0.6, z)
    else
        engine.drop_item(self.wood and (self.wood .. "_planks") or "planks", 3, x, y + 0.6, z)
        engine.drop_item("stick", 2, x, y + 0.6, z)
    end
    mcl.sound("default_dig_choppy", { x, y, z }, 1, 0.8)
end

-- (1.9) someone getting out is put on dry land, if there is some beside the boat
local function ashore(who, x, y, z)
    local bx, by, bz = math.floor(x), math.floor(y + 0.5), math.floor(z)
    local best, bd
    for dx = -2, 2 do for dz = -2, 2 do for dy = -1, 1 do
        local cx, cy, cz = bx + dx, by + dy, bz + dz
        if engine.is_opaque(cx, cy - 1, cz) and engine.get_block_name(cx, cy, cz) == "air"
           and engine.get_block_name(cx, cy + 1, cz) == "air" then
            local d = dx * dx + dz * dz + dy * dy
            if not bd or d < bd then best, bd = { cx + 0.5, cy + 0.05, cz + 0.5 }, d end
        end
    end end end
    if best then mcl.move_player(who, best[1], best[2], best[3]) end
end

local function water(x, y, z)
    local n = engine.get_block_name(math.floor(x), math.floor(y), math.floor(z))
    return n == "water" or (n ~= nil and n:find("water", 1, true) ~= nil and not n:find("bucket", 1, true))
end

entities.register("mcl:boat", {
    hitbox = { 1.3, 0.5 }, health = 8, model = "mcl_boat.geo.json", texture = "mcl_boat_oak_entity.png",
    animations = "mcl_boat.animation.json", gravity = false, knockback = false,
    on_spawn = function(self, saved)
        self._riding_opts = { step_off = 0.95, seats = 2, seat_spacing = 0.7 }  -- (1.7) off close beside it; (1.9) two seats
        if type(saved) == "string" and saved ~= "" then self.wood = saved; paint(self) end
    end,
    on_save = function(self) return self.wood or "" end,
    on_punch = function(self, player)
        if self.rider == player then return true end
        if self.told_who then mcl.tell(self.told_who, "rowing", false) end
        local x, y, z = self:get_pos()
        riding.dismount_all(self)
        unload(self)
        self:remove()
        if not mcl.player_creative(player) then engine.drop_item(boat_item(self), 1, x, y + 0.6, z) end
        return true
    end,
    on_right_click = function(self, player)
        if not self.rider or not (self.cargo and self.cargo:is_alive()) then riding.mount(self, player) end
    end,
    on_step = function(self, dt)
        dt = math.min(dt, 0.1)
        local x, y, z = self:get_pos()
        local vx, vy, vz = self:get_velocity()
        self.yaw = self.yaw or self:get_yaw() or 0
        self.speed = self.speed or 0
        local afloat = water(x, y + 0.05, z)
        -- up and down: ride the surface; fall when there is nothing underneath
        if afloat then
            local top = math.floor(y + 0.05)
            while water(x, top + 1, z) do top = top + 1 end
            vy = math.max(-2, math.min(2, (top + 0.84 - y) * 6))
        elseif water(x, y - 0.4, z) then
            vy = math.max(-2, (math.floor(y - 0.4) + 0.84 - y) * 6)
        else
            vy = math.max(-20, vy - 20 * dt)
        end

        local turn, push = 0, 0
        if self.rider then
            self.mount_t = (self.mount_t or 0) + dt
            local i = engine.player_input and engine.player_input(self.rider)
            if not i or (self.mount_t > 0.5 and i.sneak) then
                local who = self.rider
                riding.dismount(self)
                mcl.tell(who, "rowing", false)
                self.told, self.told_who = nil, nil
                if i then ashore(who, x, y, z) end
                return
            end
            push = (i.forward and 1 or 0) - (i.back and 0.4 or 0)
            if i.forward then                       -- (1.7) A and D steer again, while W is held
                turn = (i.right and 1 or 0) - (i.left and 1 or 0)
            end
        end
        -- the oars: both row going straight; one side rows to turn (the left oar turns you right)
        local stroke = (turn > 0.6 and "row_left") or (turn < -0.6 and "row_right") or (push ~= 0 and "row") or "idle"
        if stroke ~= self.stroke then self.stroke = stroke; self:set_animation(stroke, 1) end
        self.splash = (self.splash or 0) - dt                    -- (1.12) the oars are heard
        if stroke ~= "idle" and afloat and self.splash <= 0 then
            self.splash = 0.75
            mcl.sound("mcl_made_paddle", { x, y + 0.3, z }, 0.6)
        end
        self.yaw = self.yaw + turn * 90 * dt
        local icy = not afloat and ICE[engine.get_block_name(math.floor(x), math.floor(y - 0.2), math.floor(z))]
        local top_speed = afloat and BOAT_SPEED or icy and 24 or 0.6             -- it drags on land; (1.9) flies on ice
        local want = push * top_speed
        local rate = (push ~= 0 and 3 or 1.5) * (icy and 0.25 or 1) * dt
        self.speed = self.speed + (want - self.speed) * math.min(1, rate)
        if math.abs(self.speed) < 0.05 and push == 0 then self.speed = 0 end
        if not afloat then self.speed = math.max(-top_speed, math.min(top_speed, self.speed)) end

        local a = math.rad(self.yaw)
        -- (1.6) lily pads it runs into break under it, and four in a few seconds break the boat (1.7: three did)
        local lx, lz = math.floor(x + math.cos(a) * 0.9), math.floor(z + math.sin(a) * 0.9)
        self.pads_t = math.max(0, (self.pads_t or 0) - dt)
        if self.pads_t == 0 then self.pads = 0 end
        for _, ly in ipairs({ math.floor(y + 0.1), math.floor(y + 0.1) + 1 }) do
            if math.abs(self.speed) > 1 and engine.get_block_name(lx, ly, lz) == "lily_pad" then
                engine.set_block(lx, ly, lz, "air")
                engine.drop_item("lily_pad", 1, lx + 0.5, ly + 0.2, lz + 0.5)
                self.pads, self.pads_t = (self.pads or 0) + 1, 4
            end
        end
        if (self.pads or 0) >= 4 then return crash(self, x, y, z) end
        self:set_velocity(math.cos(a) * self.speed, vy, math.sin(a) * self.speed)
        self:set_yaw(self.yaw)
        if self.rider then mcl.move_player(self.rider, x, y + 0.1, z) end
        -- (1.9) the rower's game is told which way the boat points and whether it is under way
        local told = self.rider and (math.floor(self.yaw) .. (math.abs(self.speed) > 0.5 and "m" or "s")) or nil
        if told ~= self.told then
            if self.told_who and self.told_who ~= self.rider then mcl.tell(self.told_who, "rowing", false) end
            self.told, self.told_who = told, self.rider
            if self.rider then mcl.tell(self.rider, "rowing", math.floor(self.yaw), math.abs(self.speed) > 0.5) end
        end
        for _, n in ipairs(self.passengers or {}) do                 -- (1.9) whoever sits behind
            local i = engine.player_input and engine.player_input(n)
            if i and i.sneak then riding.dismount(self, n) ashore(n, x, y, z) break end
            mcl.move_player(n, x - math.cos(a) * 0.7, y + 0.1, z - math.sin(a) * 0.7)
        end
        if math.abs(self.speed) > 0.5 then take_aboard(self, x, y, z) end
    end,
})

for _, item in ipairs(BOATS) do
engine.register_item_use(item, function(pointed)
    if pointed.repeat_click then return false end
    local x, y, z
    if pointed.fluid then x, y, z = pointed.fluid.x + 0.5, pointed.fluid.y + 0.85, pointed.fluid.z + 0.5
    elseif pointed.above then x, y, z = pointed.above.x + 0.5, pointed.above.y + 0.05, pointed.above.z + 0.5
    else return false end
    mcl.ask_world("vehicle", "mcl:boat", x, y, z, (engine.get_player_look()), item:match("^(.+)_boat$") or "")
    engine.swing_hand()
    if not engine.is_creative() then hotbar.set_slot(hotbar.get_active_slot(), "air", 0) end
    return true
end)
end

-- (1.9) in a boat you can look a quarter turn either way, and your hands are on the oars while it moves
local rowing
function mcl.game_cmd.rowing(yaw, moving)
    rowing = yaw and { yaw = yaw, moving = moving } or nil
    if engine.set_hand_hidden then engine.set_hand_hidden(rowing ~= nil and rowing.moving == true) end
end
local before_rowing = on_update
function on_update(dt, ...)
    if rowing and mcl.playing() then
        local yaw, pitch = engine.get_player_look()
        local off = (yaw - rowing.yaw + 180) % 360 - 180
        if off > 90 then engine.set_player_look(rowing.yaw + 90, pitch)
        elseif off < -90 then engine.set_player_look(rowing.yaw - 90, pitch) end
    elseif rowing then mcl.game_cmd.rowing(false) end
    if before_rowing then return before_rowing(dt, ...) end
end

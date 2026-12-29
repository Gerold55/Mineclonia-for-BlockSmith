-- Tripwire (1.3): two hooks facing each other on walls, and string laid between them (up to 40). Anything that walks
-- or flies into the string makes both hooks give power. Breaking the string gives a pulse too; cutting it with shears
-- doesn't. The hooks power what is beside them and the block they hang on, like a lever.
local floor = math.floor
local REACH = 40
local BEHIND = { [0] = { 0, 1 }, [1] = { -1, 0 }, [2] = { 0, -1 }, [3] = { 1, 0 } }     -- facing -> the wall
local FACING = { ["0,-1"] = 0, ["1,0"] = 1, ["0,1"] = 2, ["-1,0"] = 3 }                 -- the wall's outward side

mcl.item("tripwire_hook", "Tripwire Hook")
mcl.shaped("tripwire_hook", 2, { "i", "s", "p" }, { i = "iron_ingot", s = "stick", p = "planks" })

for _, st in ipairs({ "off", "on" }) do
    local name = "tripwire_hook_" .. st
    engine.register_block(name, 1, 1, 1, "mcl_planks.png", nil, {
        description = "Tripwire Hook", model = "models/mcl_hook_" .. st .. ".json", rotation = "facing", walkable = false,
        transparent = true, cutout = true, hardness = 0.2, drops = "tripwire_hook", pick = "tripwire_hook",
        in_creative = false, selection_box = { 0.3, 0, 0.5, 0.7, 0.65, 1 },
    })
    mcl.redstone_add(name, { kind = "lever", on = st == "on", item = "tripwire_hook", attach = "wall" })
end
engine.register_block("tripwire", 1, 1, 1, "mcl_tripwire_line.png", nil, {
    description = "Tripwire", model = "models/mcl_tripwire.json", rotation = "facing", walkable = false,
    transparent = true, cutout = true, hardness = 0, drops = "string", pick = "string", in_creative = false,
    selection_box = { 0, 0, 0, 1, 0.15, 1 },
})
registry.on_mods_loaded(function() mcl.creative_add("Functional Blocks", { "tripwire_hook" }) end)

-- ---- putting them down ----
local function use_up()
    engine.swing_hand()
    if engine.is_creative() then return end
    local slot = hotbar.get_active_slot()
    local name, count = hotbar.get_slot(slot)
    if count > 1 then hotbar.set_slot(slot, name, count - 1) else hotbar.set_slot(slot, "air", 0) end
end

engine.register_item_use("tripwire_hook", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or a.y ~= u.y or not engine.is_replaceable(a.x, a.y, a.z)
       or not engine.is_opaque(u.x, u.y, u.z) then return false end
    engine.set_block_meta(a.x, a.y, a.z, "tripwire_hook_off", FACING[(a.x - u.x) .. "," .. (a.z - u.z)] or 0)
    use_up()
    return true
end)

-- string runs from hook to hook: along a hook or string already beside it, else the way you are looking
local function along(x, y, z)
    local function joins(dx, dz)
        local n = engine.get_block_name(x + dx, y, z + dz)
        return n == "tripwire" or n:find("^tripwire_hook") ~= nil
    end
    if joins(0, 1) or joins(0, -1) then return 0 end
    if joins(1, 0) or joins(-1, 0) then return 1 end
    local px, _, pz = engine.get_player_position()
    return math.abs(x + 0.5 - px) > math.abs(z + 0.5 - pz) and 1 or 0
end
engine.register_item_use("string", function(pointed)
    local a = pointed.above
    if not a or pointed.repeat_click or not engine.is_replaceable(a.x, a.y, a.z) then return false end
    engine.set_block_meta(a.x, a.y, a.z, "tripwire", along(a.x, a.y, a.z))
    use_up()
    return true
end)

-- cut with shears: the world is told, so no pulse comes of it
function mcl.world_cmd.snip(who, x, y, z) if mcl.tripwire_snip then mcl.tripwire_snip(x, y, z) end end
local previous_broken = on_block_broken
function on_block_broken(x, y, z, block, meta, player, ...)
    if block == "tripwire" and mcl.mine(player) and hotbar.get_slot(hotbar.get_active_slot()) == "shears" then
        mcl.ask_world("snip", x, y, z)
        if not engine.is_creative() then tools.wear(hotbar.get_active_slot(), 1) end
    end
    if previous_broken then return previous_broken(x, y, z, block, meta, player, ...) end
end

-- ---- where the world runs: the lines ----
local hooks = {}        -- "x,y,z" -> { x, y, z, cells = string it was last joined by, hold = seconds it stays on }
local snipped = {}      -- "x,y,z" -> seconds it is remembered

local function key(x, y, z) return x .. "," .. y .. "," .. z end
local function watch(x, y, z) local k = key(x, y, z) hooks[k] = hooks[k] or { x, y, z, hold = 0 } end
engine.register_abm({ label = "tripwire hooks", nodenames = { "tripwire_hook_off", "tripwire_hook_on" }, interval = 0.5,
    chance = 1, action = function(x, y, z) watch(x, y, z) end })
function mcl.tripwire_snip(x, y, z) snipped[key(x, y, z)] = 2 end

local function facing(x, y, z) return (tonumber(engine.get_metadata(x, y, z)) or 0) % 4 end
local function is_hook(n) return n == "tripwire_hook_off" or n == "tripwire_hook_on" end

-- the string from the hook at x, y, z to the hook that faces it, and that hook; nil if the line is not whole
local function line(x, y, z)
    local f = facing(x, y, z)
    local dx, dz = -BEHIND[f][1], -BEHIND[f][2]
    local cells = {}
    for i = 1, REACH + 1 do
        local cx, cz = x + dx * i, z + dz * i
        local n = engine.get_block_name(cx, y, cz)
        if n == "tripwire" and i <= REACH then
            cells[#cells + 1] = { cx, y, cz }
        else
            if i > 1 and is_hook(n) and facing(cx, y, cz) == (f + 2) % 4 then return cells, { cx, y, cz } end
            return nil
        end
    end
end

-- where each player was last frame: a fast one is checked along the whole step, not only where they ended up
local last_at = {}
local function touching(cells)
    local x1, z1, x2, z2, y = cells[1][1], cells[1][3], cells[#cells][1], cells[#cells][3], cells[1][2]
    local lx, hx, lz, hz = math.min(x1, x2), math.max(x1, x2), math.min(z1, z2), math.max(z1, z2)
    -- the string runs through the middle of its cells: a body is in it if it reaches that middle
    local alongx = x1 ~= x2 or (x1 == x2 and z1 == z2 and facing(x1, y, z1) == 1)
    local function inside(px, py, pz, r)
        if not px or py < y - 0.6 or py > y + 0.3 then return false end
        if alongx then return px > lx - r and px < hx + 1 + r and math.abs(pz - (lz + 0.5)) < r end
        return pz > lz - r and pz < hz + 1 + r and math.abs(px - (lx + 0.5)) < r
    end
    for _, p in ipairs(entities.get_players()) do
        if engine.get_player_mode(p.name) ~= "spectator" then
            local was = last_at[p.name]
            local dx, dy, dz = 0, 0, 0
            if was then dx, dy, dz = was[1] - p.x, was[2] - p.y, was[3] - p.z end
            local far = math.max(math.abs(dx), math.abs(dz))
            local steps = far < 1.8 and math.ceil(far / 0.25) or 0      -- (further than that in a frame is a teleport)
            for s = 0, steps do
                local t = steps > 0 and s / steps or 0
                if inside(p.x + dx * t, p.y + dy * t, p.z + dz * t, 0.32) then return true end
            end
        end
    end
    local reach = math.max(hx - lx, hz - lz) / 2 + 1.5
    for _, e in ipairs(entities.in_radius((lx + hx + 1) / 2, y + 0.3, (lz + hz + 1) / 2, reach)) do
        local px, py, pz = e:get_pos()
        if inside(px, py, pz, 0.35) then return true end
    end
    return false
end

local function set_hook(x, y, z, on)
    local want = on and "tripwire_hook_on" or "tripwire_hook_off"
    local now = engine.get_block_name(x, y, z)
    if now == want or not is_hook(now) then return end
    engine.set_block_meta(x, y, z, want, facing(x, y, z))
    mcl.redstone_now(x, y, z)
    mcl.sound("mesecons_button_push", { x + 0.5, y + 0.5, z + 0.5 }, 0.4, on and 1.2 or 0.9)
end

local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not (mcl.playing() and mcl.authority()) then hooks, last_at = {}, {} return end
    local passed = math.min(dt or 0, 0.25)          -- every frame: a sprint crosses the string in a tenth of a second
    for k, t in pairs(snipped) do snipped[k] = t > passed and t - passed or nil end
    for k, h in pairs(hooks) do
        local x, y, z = h[1], h[2], h[3]
        if not is_hook(engine.get_block_name(x, y, z)) then
            hooks[k] = nil
        else
            local cells, far = line(x, y, z)
            if cells and #cells > 0 then
                h.cells, h.far = cells, far
                watch(far[1], far[2], far[3])
                if touching(cells) then h.hold = 0.5 end
            elseif h.cells then
                -- the line has come apart: a pulse, unless shears did it
                local cut, broken = false, false
                for _, c in ipairs(h.cells) do
                    if snipped[key(c[1], c[2], c[3])] then cut = true
                    elseif engine.get_block_name(c[1], c[2], c[3]) ~= "tripwire" then broken = true end
                end
                if h.far and not is_hook(engine.get_block_name(h.far[1], h.far[2], h.far[3])) then broken = true end
                if broken and not cut then h.hold = 0.5 end
                h.cells, h.far = nil, nil
            end
            set_hook(x, y, z, h.hold > 0)
            h.hold = math.max(0, h.hold - passed)
        end
    end
    if next(hooks) then
        for _, p in ipairs(entities.get_players()) do last_at[p.name] = { p.x, p.y, p.z } end
    end
end

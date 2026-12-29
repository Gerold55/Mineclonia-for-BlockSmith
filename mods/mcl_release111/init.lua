-- 1.11, the Exploration Update: observers and shulker boxes (the creatures, the mansion and the maps are in
-- their own mods).
local containers = require("containers")
local json = require("json")
local floor, random = math.floor, math.random

local WAYS = { up = { 0, 1, 0 }, down = { 0, -1, 0 }, north = { 0, 0, -1 }, south = { 0, 0, 1 },
               west = { -1, 0, 0 }, east = { 1, 0, 0 } }
local BACK = { up = "down", down = "up", north = "south", south = "north", east = "west", west = "east" }

-- which way something set down by hand should point: steeply up or down, else along the flat
local function looking()
    local yaw, pitch = engine.get_player_look()
    if pitch < -48 then return "down" elseif pitch > 48 then return "up" end
    local x, z = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
    if math.abs(x) > math.abs(z) then return x > 0 and "east" or "west" end
    return z > 0 and "south" or "north"
end

local function spend()
    if engine.is_creative() then return end
    local slot = hotbar.get_active_slot()
    local name, count, meta = hotbar.get_slot(slot)
    if count > 1 then hotbar.set_slot(slot, name, count - 1, meta) else hotbar.set_slot(slot, "air", 0) end
end

local function room(a)
    if not engine.is_replaceable(a.x, a.y, a.z) then return false end
    local px, py, pz = engine.get_player_position()
    return not (floor(px) == a.x and floor(pz) == a.z and (a.y == floor(py + 0.1) or a.y == floor(py + 1.1)))
end

-- ---- the observer: it watches the block its face is against, and gives a pulse from its back when that changes ----
mcl.shaped("observer", 1, { "ccc", "rrq", "ccc" }, { c = "cobble", r = "redstone", q = "quartz" })

local observers = {}                       -- block name -> { way, on }
local function observer_name(way, on)
    if way == "south" and not on then return "observer" end      -- (the item: its face shows in the inventory)
    return "observer_" .. way .. (on and "_on" or "")
end
local function pulse(x, y, z, name)
    local o = observers[name]
    engine.set_block(x, y, z, observer_name(o.way, not o.on))
    mcl.redstone_update(x, y, z)
    local b = WAYS[o.way]
    mcl.redstone_update(x - b[1], y - b[2], z - b[3])
    if not o.on then engine.schedule_tick(x, y, z, 4) end
end

for way, d in pairs(WAYS) do
    for _, on in ipairs({ false, true }) do
        local name = observer_name(way, on)
        observers[name] = { way = way, on = on }
        engine.register_block(name, 1, 1, 1, "mcl_observer_side.png", nil, {
            description = "Observer", model = "models/mcl_observer_" .. way .. (on and "_on" or "") .. ".json",
            hardness = 3, tool = "pickaxe", needs_tool = true, drops = "observer", pick = "observer",
            in_creative = name == "observer",
            on_state_change = function(pos, info)
                if info.side ~= way then return end                  -- only what is in front of its face
                if not engine.scheduled_tick(pos.x, pos.y, pos.z) then engine.schedule_tick(pos.x, pos.y, pos.z, 2) end
            end,
            on_scheduled_tick = function(pos)
                local now = engine.get_block_name(pos.x, pos.y, pos.z)
                if observers[now] then pulse(pos.x, pos.y, pos.z, now) end
            end,
        })
        -- out of its back only
        mcl.redstone_add(name, { kind = "observer", on = on, item = "observer", out = { -d[1], -d[2], -d[3] } })
    end
end

function mcl.world_cmd.observer_place(who, x, y, z, way)
    if not WAYS[way] or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5, 8) or not engine.is_replaceable(x, y, z) then return end
    engine.set_block(x, y, z, observer_name(way, false))
    mcl.redstone_update(x, y, z)
end

engine.register_item_use("observer", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or not room(a) then return false end
    local way = looking()                                        -- its face points where you are looking
    mcl.ask_world("observer_place", a.x, a.y, a.z, way)
    if on_block_placed then on_block_placed(a.x, a.y, a.z, observer_name(way, false), "") end
    mcl.sound("default_place_node_hard", { a.x + 0.5, a.y + 0.5, a.z + 0.5 }, 0.7)
    engine.swing_hand()
    spend()
    return true
end)

-- ---- shulker boxes: a chest that keeps what is in it when it is broken ----
mcl.item("shulker_shell", "Shulker Shell", "mcl_shulker_shell.png")

local COLOURS = { "white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray", "light_gray", "cyan",
    "purple", "blue", "brown", "green", "red", "black" }
local DYE = { bone_meal = "white", ink_sac = "black", cocoa_beans = "brown", lapis_lazuli = "blue" }
for _, c in ipairs(COLOURS) do DYE[c .. "_dye"] = c end

local BOXES = {}                           -- block name -> { colour, way, open }
local function box_name(colour, way, open)
    return "shulker_box_" .. colour .. (way == "up" and "" or "_" .. way) .. (open and "_open" or "")
end
function mcl.is_shulker_box(name) return BOXES[name] ~= nil or tostring(name):find("^shulker_box_") ~= nil end
local function not_a_box(name) return not mcl.is_shulker_box(name) end

local SLOTS = {}
for row = 0, 2 do
    for col = 0, 8 do SLOTS[#SLOTS + 1] = { "main", row * 9 + col + 1, 8 + col * 18, 18 + row * 18, accept = not_a_box } end
end
local screen = { title = "Shulker Box", image = "mcl_gui_shulker.png", tx = 8, ty = 6, h = 167, inv_y = 85,
    lists = { main = 27 }, slots = SLOTS }
mcl.register_screen("shulker_box", screen)

local ORDER = { "plain", "purple", "white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray", "light_gray",
    "cyan", "blue", "brown", "green", "red", "black" }
for _, colour in ipairs(ORDER) do
    local words = colour:gsub("_", " "):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end)
    local label = colour == "plain" and "Shulker Box" or (words .. " Shulker Box")     -- (1.13: the undyed one)
    for way in pairs(WAYS) do
        for _, open in ipairs({ false, true }) do
            local name = box_name(colour, way, open)
            local item = box_name(colour, "up")
            BOXES[name] = { colour = colour, way = way, open = open }
            containers.register(name, { description = label, lists = { main = 27 }, drops = "",
                texture = "mcl_box_" .. colour .. "_side.png", hardness = 2, tool = "pickaxe",
                accepts = { main = not_a_box }, in_creative = name == item,
                props = { model = "models/mcl_box_" .. colour .. "_" .. way .. (open and "_open" or "") .. ".json",
                    transparent = true, cutout = true, waterloggable = false, pick = item, collision_box = true,
                    selection_box = { 0, 0, 0, 1, 1, 1 },
                    on_blast = function(pos) return mcl.break_box(pos.x, pos.y, pos.z) end } })
            mcl.screen_alias[name] = "shulker_box"
        end
    end
    mcl.stack_size[box_name(colour, "up")] = 1
    containers.set_stack_size(box_name(colour, "up"), 1)
end
mcl.shaped(box_name("plain", "up"), 1, { "s", "c", "s" }, { s = "shulker_shell", c = "chest" })
mcl.creative_add("Functional Blocks", { "observer" })
local list = {}
list[1] = box_name("plain", "up")
for _, c in ipairs(COLOURS) do list[#list + 1] = box_name(c, "up") end
mcl.creative_add("Functional Blocks", list)

-- dyeing keeps what is inside
mcl.special_recipes[#mcl.special_recipes + 1] = function(grid, size, metas)
    local box, meta, dye, others
    for i = 1, size * size do
        local n = grid[i]
        if n ~= "" then
            if BOXES[n] and not box then box, meta = n, metas[i] or ""
            elseif DYE[n] and not dye then dye = DYE[n]
            else others = true end
        end
    end
    if not box or not dye or others or BOXES[box].colour == dye then return end
    return box_name(dye, "up"), 1, meta
end

-- (1.13) a cauldron washes the dye out, for one level of its water
local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    local level = tonumber(tostring(block):match("^cauldron_(%d)$"))
    local box = BOXES[held]
    if level and box and not sneaking then        -- (holding the button mustn't then put the washed box down)
        if not repeat_click and box.colour ~= "plain" then
            local slot = hotbar.get_active_slot()
            hotbar.set_slot(slot, box_name("plain", "up"), 1, hotbar.get_slot_meta(slot) or "")
            engine.set_block(x, y, z, level > 1 and ("cauldron_" .. (level - 1)) or "cauldron")
            mcl.sound("mcl_sounds_dug_water", { x + 0.5, y + 0.5, z + 0.5 }, 0.6)
        end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

-- What is inside travels with the item: the item carries a number, and the world keeps the contents under it.
-- A short list of it goes on the item too, for its tooltip.
local function short(lines)
    local out, len = {}, 0
    for _, s in ipairs(lines) do
        local e = s.item .. "-" .. s.count
        if #out >= 5 or len + #e > 80 then break end
        out[#out + 1], len = e, len + #e + 1
    end
    return table.concat(out, "."), #lines - #out
end

local function pack(data, colour)                -- -> meta for the dropped item ("" when there is nothing to remember)
    local meta, full = "", {}
    for i, s in ipairs(data and data.lists and data.lists.main or {}) do
        if s.item ~= "" and s.count > 0 then full[#full + 1] = { slot = i, item = s.item, count = s.count, meta = s.meta or "" } end
    end
    local name = data and data.values and data.values.name
    if name and name ~= "" then meta = tools.with_data(meta, "name", name) end
    if #full > 0 then
        local id = (tonumber(engine.get_storage("mcl:box_next")) or 0) + 1
        engine.set_storage("mcl:box_next", tostring(id))
        engine.set_storage("mcl:box:" .. id, json.encode(full))
        meta = tools.with_data(meta, "box", id)
        local shown, more = short(full)
        meta = tools.with_data(meta, "bx", shown)
        if more > 0 then meta = tools.with_data(meta, "bm", more) end
    end
    return meta
end

local function drop_box(x, y, z, block, data, creative)
    local b = BOXES[block]
    local meta = pack(data, b.colour)
    if creative and meta == "" then return end          -- (an empty one is not handed back in creative)
    local item = box_name(b.colour, "up")
    entities.drop_item(meta ~= "" and item .. "|" .. meta or item, 1, x + 0.5, y + 0.3, z + 0.5)
end

-- broken by something that is not a player's hand (a blast, a piston)
function mcl.break_box(x, y, z)
    local block = engine.get_block_name(x, y, z)
    if not BOXES[block] or not mcl.authority() then return false end
    local data = engine.get_block_data(x, y, z)
    engine.set_block(x, y, z, "air")
    drop_box(x, y, z, block, data)
    return true
end
for name in pairs(BOXES) do
    if mcl.piston_breaks then mcl.piston_breaks[name] = mcl.break_box end
end

local stash = {}
local can_edit, broken = containers.on_can_edit, containers.on_broken
function containers.on_can_edit(player, x, y, z, old, new, ...)
    if BOXES[old] and new ~= old then stash[x .. "," .. y .. "," .. z] = engine.get_block_data(x, y, z) end
    return can_edit(player, x, y, z, old, new, ...)
end
function containers.on_broken(x, y, z, block, meta, player)
    if not BOXES[block] then return broken(x, y, z, block, meta, player) end
    if not mcl.authority() then return end
    local k = x .. "," .. y .. "," .. z
    local data = stash[k]
    stash[k] = nil
    local creative = player and engine.get_player_mode and engine.get_player_mode(player) == "creative"
    if not player or player == "" then creative = engine.is_creative() end
    drop_box(x, y, z, block, data, creative)
end

local function fill(x, y, z, meta)
    local d = tools.read_data(meta or "")
    local h = containers.at(x, y, z)
    h:resize("main", 27)
    local id = tonumber(d.box)
    if id then
        local ok, full = pcall(json.decode, engine.get_storage("mcl:box:" .. id) or "")
        for _, s in ipairs(ok and type(full) == "table" and full or {}) do h:set_stack("main", s.slot, s.item, s.count, s.meta) end
    end
    return d.name
end

-- set down against a face, it opens away from it
function mcl.place_box(x, y, z, item, way, meta)
    local b = BOXES[item]
    if not b or not WAYS[way] or not engine.is_replaceable(x, y, z) then return false end
    local name = box_name(b.colour, way)
    engine.set_block(x, y, z, name)
    local custom = fill(x, y, z, meta)
    if custom and custom ~= "" and mcl.world_cmd.name_block then mcl.world_cmd.name_block(nil, x, y, z, custom, true) end
    return true
end
function mcl.world_cmd.box_place(who, x, y, z, item, way, meta)
    if not mcl.near(who, x + 0.5, y + 0.5, z + 0.5, 8) then return end
    mcl.place_box(x, y, z, item, way, meta)
end

for _, colour in ipairs(COLOURS) do
    local item = box_name(colour, "up")
    engine.register_item_use(item, function(pointed)
        local u, a = pointed.under, pointed.above
        if not u or not a or pointed.repeat_click or not room(a) then return false end
        -- (1.13) a dyed box clicked on a cauldron of water is washed, not put down
        if colour ~= "plain" and not pointed.sneaking and tostring(u.name):match("^cauldron_%d$") then return false end
        local way = "up"
        for w, d in pairs(WAYS) do
            if a.x - u.x == d[1] and a.y - u.y == d[2] and a.z - u.z == d[3] then way = w end
        end
        local _, _, meta = hotbar.get_slot(hotbar.get_active_slot())
        mcl.ask_world("box_place", a.x, a.y, a.z, item, way, meta or "")
        if on_block_placed then on_block_placed(a.x, a.y, a.z, box_name(colour, way), "") end
        mcl.sound("default_place_node_hard", { a.x + 0.5, a.y + 0.5, a.z + 0.5 }, 0.7)
        engine.swing_hand()
        spend()
        return true
    end)
end

-- the lid is up while somebody is looking in
local lifted, since = {}, 0
local function lid(x, y, z, open)
    local name = engine.get_block_name(x, y, z)
    local b = BOXES[name]
    if not b or b.open == open then return end
    containers.swap(x, y, z, box_name(b.colour, b.way, open))
    mcl.sound(open and "mcl_chests_shulker_open" or "mcl_chests_shulker_close", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
end
local before_lid = on_update
function on_update(dt, ...)
    if mcl.playing() and mcl.authority() then
        since = since + dt
        if since >= 0.2 then
            since = 0
            local seen = {}
            for _, w in ipairs(mcl.watched("shulker_box")) do
                local k = w.x .. "," .. w.y .. "," .. w.z
                seen[k] = true
                lifted[k] = { w.x, w.y, w.z }
                lid(w.x, w.y, w.z, true)
            end
            for k, p in pairs(lifted) do
                if not seen[k] then lid(p[1], p[2], p[3], false) lifted[k] = nil end
            end
        end
    else lifted = {} end
    if before_lid then return before_lid(dt, ...) end
end
local open_boxes = {}
for name, b in pairs(BOXES) do if b.open then open_boxes[#open_boxes + 1] = name end end
engine.register_abm({ label = "shulker boxes left open", nodenames = open_boxes, interval = 2, chance = 1,
    action = function(x, y, z) if mcl.authority() and not lifted[x .. "," .. y .. "," .. z] then lid(x, y, z, false) end end })

-- it will not open into a block
local before_open = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    local b = BOXES[block]
    if b and not sneaking and not b.open then
        local d = WAYS[b.way]
        if engine.is_opaque(x + d[1], y + d[2], z + d[3]) then return true end
    end
    if before_open then return before_open(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

mcl.tooltip_lines = mcl.tooltip_lines or {}
mcl.tooltip_lines[#mcl.tooltip_lines + 1] = function(stack, lines)
    if not BOXES[stack.name] then return end
    local d = tools.read_data(stack.meta or "")
    for item, n in tostring(d.bx or ""):gmatch("([%w_:]+)%-(%d+)") do
        lines[#lines + 1] = (engine.get_block_description and engine.get_block_description(item) or item) .. " x" .. n
    end
    if d.bm then lines[#lines + 1] = "and " .. d.bm .. " more..." end
end

-- ---- shulkers leave a shell behind half the time ----
local def = entities._defs and entities._defs["mcl:shulker"]
if def then
    local death = def.on_death
    def.on_death = function(self, ...)
        if random() < 0.5 then
            local x, y, z = self:get_pos()
            entities.drop_item("shulker_shell", 1, x, y + 0.5, z)
        end
        if death then return death(self, ...) end
    end
end

-- ---- eggs for the creatures that had none (1.11) ----
for _, k in ipairs({ { "wither_skeleton", "Wither Skeleton" }, { "elder_guardian", "Elder Guardian" }, { "mule", "Mule" },
                     { "skeleton_horse", "Skeleton Horse" }, { "zombie_horse", "Zombie Horse" },
                     { "zombie_villager", "Zombie Villager" } }) do
    mcl.summonable[k[1]] = mcl.summonable[k[1]] or 1
    mcl.add_spawn_egg(k[1], k[2])
end

-- ---- more things burn (seconds: a furnace smelts one item in ten) ----
local furnaces = require("furnaces")
for _, c in ipairs(mcl.colours) do furnaces.register_fuel("wool_" .. c, 5) end
for _, w in ipairs({ "oak", "spruce", "birch", "jungle", "acacia", "dark_oak" }) do
    furnaces.register_fuel(w .. "_door", 10)
    furnaces.register_fuel(w == "oak" and "boat" or w .. "_boat", 20)
end
for name, seconds in pairs({ ladder = 15, wooden_button = 5, bow = 15, fishing_rod = 15, oak_sign = 10, bowl = 5 }) do
    furnaces.register_fuel(name, seconds)
end

-- ---- warnings above the hotbar, and no sleeping with monsters about ----
function mcl.warn(text) hud.actionbar(engine.get_player_name(), text, 3) end
local UNSAFE = "You may not rest now, there are monsters nearby"
function mcl.game_cmd.monsters_about() mcl.warn(UNSAFE) end
local MONSTERS = { "zombie", "husk", "zombie_villager", "zombie_pigman", "skeleton", "stray", "wither_skeleton", "creeper",
                   "spider", "cave_spider", "enderman", "witch", "vindicator", "evoker", "illusioner", "vex", "silverfish", "endermite",
                   "blaze", "guardian", "elder_guardian", "wither" }
local sleep = mcl.world_cmd.sleep
function mcl.world_cmd.sleep(who, ...)
    local px, py, pz = mcl.player_pos(who)
    if px and not mcl.player_creative(who) then            -- (1.13: in creative, monsters nearby don't matter)
        for _, kind in ipairs(MONSTERS) do
            for _, e in ipairs(entities.in_radius(px, py, pz, 10, "mcl:" .. kind)) do
                local x, y, z = e:get_pos()
                -- (1.12: a zombie pigman only counts when you have angered it)
                local calm = kind == "zombie_pigman" and not ((e.angry or 0) > 0 or e.grudge)
                if not calm and math.abs(x - px) <= 8 and math.abs(y - py) <= 5 and math.abs(z - pz) <= 8 then
                    mcl.tell(who, "monsters_about")
                    return
                end
            end
        end
    end
    return sleep(who, ...)
end

-- ---- entity cramming (the maxEntityCramming game rule): too many in one spot and they are hurt ----
local CRAMMED, TOUCH = 6, 0.6
local cram_wait = 0
local function cramming()
    local most = tonumber(engine.get_shared("gamerule.maxEntityCramming")) or 24
    if most <= 0 then return end
    local cells, all = {}, {}
    local function add(b)
        all[#all + 1] = b
        local key = math.floor(b.x) .. "," .. math.floor(b.z)
        cells[key] = cells[key] or {}
        table.insert(cells[key], b)
    end
    for _, e in ipairs(entities.get_all()) do
        if mcl.passenger_kinds[e.name] and e.name ~= "mcl:illusion" then                    -- (every creature mcl_mobs registered)
            local x, y, z = e:get_pos()
            if x then add({ x = x, y = y, z = z, mob = e }) end       -- (one just removed has no place)
        end
    end
    if #all <= most then return end
    for _, p in ipairs(entities.get_players()) do
        if not mcl.player_creative(p.name) then add({ x = p.x, y = p.y, z = p.z, player = p.name }) end
    end
    local hurt = {}
    for _, b in ipairs(all) do                                 -- (those already marked no longer count: the rest
        local n, cx, cz = 0, math.floor(b.x), math.floor(b.z)
        for dx = -1, 1 do
            for dz = -1, 1 do
                for _, o in ipairs(cells[(cx + dx) .. "," .. (cz + dz)] or {}) do
                    if o ~= b and not o.marked and math.abs(o.x - b.x) < TOUCH and math.abs(o.z - b.z) < TOUCH and math.abs(o.y - b.y) < 1 then
                        n = n + 1
                    end
                end
            end
        end
        if n > most then b.marked = true; hurt[#hurt + 1] = b end    --  of a crowd survive, down to the limit)
    end
    for _, b in ipairs(hurt) do
        if b.player then entities.damage_player(b.player, CRAMMED, "You were squished too much")
        elseif b.mob:is_alive() then b.mob:damage(CRAMMED) end
    end
end
local previous_cram = on_update
function on_update(dt, ...)
    if mcl.authority() and engine.is_in_game() then
        cram_wait = cram_wait + dt
        if cram_wait >= 0.5 then cram_wait = 0; cramming() end
    end
    if previous_cram then return previous_cram(dt, ...) end
end

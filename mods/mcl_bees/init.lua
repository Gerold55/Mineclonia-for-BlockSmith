-- 1.15, Buzzy Bees: the bee nest and beehive (with the bees living in them), honey and honeycomb blocks,
-- the honey bottle, honeycomb, and the bee. The world (singleplayer, host, server) does all of it.
local containers = require("containers")
local json = require("json")
local consumables = require("consumables")
local floor, random, min, max, sqrt = math.floor, math.random, math.min, math.max, math.sqrt
local get = engine.get_block_name

-- ---------------------------------------------------------------------------
-- Items and the plain blocks
-- ---------------------------------------------------------------------------
mcl.item("honeycomb", "Honeycomb")
mcl.item("honey_bottle", "Honey Bottle")
mcl.stack_size.honey_bottle = 16
containers.set_stack_size("honey_bottle", 16)
mcl.keeps.honey_bottle = "glass_bottle"                 -- (crafting gives the bottles back)

engine.register_block("honeycomb_block", 1, 1, 1, "mcl_honeycomb_block.png", nil,
    { description = "Honeycomb Block", hardness = 0.6, sounds = "wood" })
engine.register_block("honey_block", 1, 1, 1,
    { top = "mcl_honey_block_top.png", bottom = "mcl_honey_block_bottom.png", sides = "mcl_honey_block_side.png" }, nil,
    { description = "Honey Block", hardness = 0, transparent = true, translucent = true,
      speed_factor = 0.4, jump_factor = 0.39, wall_slide = 1.0, hazard = true })

mcl.shaped("honeycomb_block", 1, { "cc", "cc" }, { c = "honeycomb" })
mcl.shaped("honey_block", 1, { "hh", "hh" }, { h = "honey_bottle" })
mcl.shaped("beehive", 1, { "ppp", "ccc", "ppp" }, { p = "planks", c = "honeycomb" })
mcl.shapeless("honey_bottle", 4, { "honey_block", "glass_bottle", "glass_bottle", "glass_bottle", "glass_bottle" })
mcl.shapeless("sugar", 3, { "honey_bottle" })

-- drunk, not eaten: two seconds, on a full stomach too, and it takes away poison (nothing else)
local function mouth() local x, y, z = engine.get_player_position() return { x, y + 1.4, z } end
consumables.register("honey_bottle", {
    seconds = 2, crumbs = false,
    can_use = function() return not mcl.player.dead end,
    on_bite = function() mcl.sound("mcl_hunger_bite", mouth(), 0.3, 0.6) end,
    on_finish = function(_, slot, count)
        mcl.drink_food(6, 1.2)
        if mcl.stat then mcl.stat(nil, "used:honey_bottle") end
        effects.remove(nil, "base:poison")
        local have = select(2, hotbar.get_slot(slot)) or count or 1
        if not engine.is_creative() then
            if have > 1 then
                hotbar.set_slot(slot, "honey_bottle", have - 1)
                if mcl.give("glass_bottle", 1) > 0 then
                    local x, y, z = engine.get_player_position()
                    engine.drop_item("glass_bottle", 1, x, y + 1, z)
                end
            else hotbar.set_slot(slot, "glass_bottle", 1) end
        end
        mcl.sound("mcl_hunger_eat", mouth(), 0.6, 0.7)
        if mcl.stat then mcl.stat(nil, "used:honey_bottle") end
    end,
})

-- ---------------------------------------------------------------------------
-- Hives: the nest the world grows, and the beehive you make. What lives in one is kept with the block.
-- ---------------------------------------------------------------------------
local HIVE = { bee_nest = "bee_nest", bee_nest_honey = "bee_nest", beehive = "beehive", beehive_honey = "beehive" }
mcl.hive_blocks = HIVE
local function register_hive(name, description, textures, item)
    engine.register_block(name, 1, 1, 1, textures, nil, {
        description = description, hardness = name:find("nest") and 0.3 or 0.6, tool = "axe", rotation = "facing",
        sounds = "wood", drops = "", pick = item, in_creative = name == item,
        on_destruct = function(pos) if mcl.hive_digging then mcl.hive_digging(pos.x, pos.y, pos.z) end end,
        on_blast = function(pos) if mcl.break_hive then mcl.break_hive(pos.x, pos.y, pos.z) return true end end,
    })
end
for _, honey in ipairs({ "", "_honey" }) do
    register_hive("bee_nest" .. honey, "Bee Nest", { top = "mcl_bee_nest_top.png", bottom = "mcl_bee_nest_bottom.png",
        sides = "mcl_bee_nest_side.png", front = "mcl_bee_nest_front" .. honey .. ".png" }, "bee_nest")
    register_hive("beehive" .. honey, "Beehive", { top = "mcl_beehive_end.png", bottom = "mcl_beehive_end.png",
        sides = "mcl_beehive_side.png", front = "mcl_beehive_front" .. honey .. ".png" }, "beehive")
end
for _, n in ipairs({ "bee_nest", "beehive" }) do
    mcl.stack_size[n] = 64
    if mcl.flammable_blocks then mcl.flammable_blocks[n], mcl.flammable_blocks[n .. "_honey"] = true, true end
end
mcl.silk_own = mcl.silk_own or {}                  -- (silk touch on these is ours to answer)
for n in pairs(HIVE) do mcl.silk_own[n] = true end

local FRONT = { [0] = { 0, -1 }, [1] = { 1, 0 }, [2] = { 0, 1 }, [3] = { -1, 0 } }     -- north east south west
local function front_of(x, y, z)
    local d = FRONT[(tonumber(engine.get_metadata(x, y, z)) or 0) % 4]
    return x + d[1], y, z + d[2]
end

local function save(x, y, z, h)
    engine.set_block_data(x, y, z, { values = { honey = h.honey, bees = json.encode(h.bees) }, lists = {} })
end
-- what a hive holds; a nest nobody has set down is one the world grew, and it has two or three bees
local function load(x, y, z)
    local d = engine.get_block_data(x, y, z)
    if d and d.values and d.values.bees then
        local ok, bees = pcall(json.decode, d.values.bees)
        return { honey = tonumber(d.values.honey) or 0, bees = ok and type(bees) == "table" and bees or {} }
    end
    local h = { honey = 0, bees = {} }
    if HIVE[get(x, y, z)] == "bee_nest" then
        for _ = 1, random(2, 3) do h.bees[#h.bees + 1] = { t = random(0, 30), stay = 30 } end
    end
    save(x, y, z, h)
    return h
end
local function set_honey(x, y, z, h, level)
    h.honey = max(0, min(5, level))
    save(x, y, z, h)
    local name = get(x, y, z)
    local want = HIVE[name] .. (h.honey >= 5 and "_honey" or "")
    if name ~= want then containers.swap(x, y, z, want) end
end
local function campfire_under(x, y, z)
    for dy = 1, 5 do
        local n = get(x, y - dy, z)
        if n == "campfire" or n == "soul_campfire" then return true end
        if engine.is_opaque(x, y - dy, z) then return false end
    end
    return false
end

local function spawn_bee(x, y, z, data)
    local e = entities.spawn("mcl:bee", x, y, z, data)
    return e
end
-- every bee in the hive out at once; angry at `who` unless the smoke of a campfire calms them
local function turn_out(x, y, z, h, who)
    local calm = campfire_under(x, y, z)
    local fx, fy, fz = front_of(x, y, z)
    if engine.is_opaque(fx, fy, fz) then fx, fy, fz = x, y + 1, z end
    for _, b in ipairs(h.bees) do
        local e = spawn_bee(fx + 0.5, fy + 0.2, fz + 0.5, { name = b.name, nectar = b.nectar, baby = b.baby, cool = b.cool,
                                                            hive = { x, y, z }, out = 20 })
        if e and who and not calm then mcl.anger_bee(e, who) end
    end
    h.bees = {}
    if who and not calm then
        for _, e in ipairs(entities.in_radius(x + 0.5, y, z + 0.5, 10, "mcl:bee")) do mcl.anger_bee(e, who) end
    end
    return calm
end
function mcl.break_hive(x, y, z)
    if not mcl.authority() or not HIVE[get(x, y, z)] then return end
    local h = load(x, y, z)
    turn_out(x, y, z, h, nil)
    engine.set_block(x, y, z, "air")
end

-- ---- what goes on inside: they rest, leave in the morning, and what they brought turns to honey ----
local known = {}                        -- "x,y,z" -> { x, y, z, n }: hives near the players, for bees looking for a home
mcl.known_hives = known
local function is_night()
    local t = sky and sky.get_time and sky.get_time() or 0.75
    return t < 0.5 or t >= 0.98
end
local function tick_hive(x, y, z)
    local h = load(x, y, z)
    known[x .. "," .. y .. "," .. z] = { x, y, z, #h.bees }
    if h.honey >= 5 and random() < 0.25 then mcl.tell_all("honey_drip", x, y, z) end
    if #h.bees == 0 then return end
    local out = not is_night() and not (mcl.raining_at and mcl.raining_at(x + 0.5, y + 1, z + 0.5))
    local fx, fy, fz = front_of(x, y, z)
    local changed, level = false, h.honey
    for i = #h.bees, 1, -1 do
        local b = h.bees[i]
        b.t = (b.t or 0) + 1
        if b.baby then b.baby = b.baby > 1 and b.baby - 1 or nil end
        changed = true
        if out and b.t >= (b.stay or 30) and not engine.is_opaque(fx, fy, fz) then
            table.remove(h.bees, i)
            if b.nectar and level < 5 then
                level = level + (random(100) == 1 and 2 or 1)
                mcl.sound("mcl_made_bee_work", { x + 0.5, y + 0.5, z + 0.5 }, 0.7)
            end
            spawn_bee(fx + 0.5, fy + 0.2, fz + 0.5, { name = b.name, baby = b.baby, cool = b.cool, hive = { x, y, z }, out = 20 })
            mcl.sound("mcl_made_bee_hive", { x + 0.5, y + 0.5, z + 0.5 }, 0.6)
        end
    end
    if level ~= h.honey then set_honey(x, y, z, h, level) elseif changed then save(x, y, z, h) end
end
engine.register_abm({ label = "bees at home", nodenames = { "bee_nest", "bee_nest_honey", "beehive", "beehive_honey" },
    interval = 1, chance = 1, action = function(x, y, z) tick_hive(x, y, z) end })

-- a bee going in (true if there was room)
function mcl.hive_enter(x, y, z, bee)
    if not HIVE[get(x, y, z)] then return false end
    local h = load(x, y, z)
    if #h.bees >= 3 then return false end
    local d = bee.data
    h.bees[#h.bees + 1] = { t = 0, stay = d.nectar and 120 or 30, nectar = d.nectar, baby = d.baby, cool = d.cool, name = d.name }
    save(x, y, z, h)
    known[x .. "," .. y .. "," .. z] = { x, y, z, #h.bees }
    mcl.sound("mcl_made_bee_hive", { x + 0.5, y + 0.5, z + 0.5 }, 0.6)
    return true
end
function mcl.hive_room(x, y, z)
    if not HIVE[get(x, y, z)] then return false end
    return #load(x, y, z).bees < 3
end

for n in pairs(HIVE) do
    mcl.analog_blocks[n] = function(x, y, z) return load(x, y, z).honey end
end

-- ---- harvesting: shears for honeycomb, a bottle for honey, when it is full ----
local function harvest(x, y, z, tool, who)
    local name = get(x, y, z)
    if not HIVE[name] then return false end
    local h = load(x, y, z)
    if h.honey < 5 then return false end
    local calm = campfire_under(x, y, z)
    set_honey(x, y, z, h, 0)
    if tool == "shears" then
        local fx, fy, fz = front_of(x, y, z)
        entities.drop_item("honeycomb", 3, fx + 0.5, fy + 0.3, fz + 0.5)
        mcl.sound("mcl_made_hive_shear", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
    else
        mcl.sound("mcl_potions_bottle_fill", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
    end
    if not calm then
        local h2 = load(x, y, z)
        turn_out(x, y, z, h2, who)
        save(x, y, z, h2)
    end
    return true, calm
end
mcl.harvest_hive = harvest
function mcl.world_cmd.hive_harvest(who, x, y, z, tool)
    if not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    local ok, calm = harvest(x, y, z, tool == "shears" and "shears" or "bottle", who)
    if ok then
        mcl.tell(who, "hive_got", tool)
        if tool ~= "shears" and calm then mcl.fire(mcl.on_safe_honey, who) end
    end
end
mcl.on_safe_honey = mcl.on_safe_honey or {}
function mcl.game_cmd.hive_got(tool)
    local slot = hotbar.get_active_slot()
    if tool == "shears" then
        if mcl.game_cmd.shear_wear then mcl.game_cmd.shear_wear() end
    else
        local name, count = hotbar.get_slot(slot)
        if name ~= "glass_bottle" then return end
        if engine.is_creative() then mcl.give("honey_bottle", 1)
        elseif (count or 1) <= 1 then hotbar.set_slot(slot, "honey_bottle", 1)
        else
            hotbar.set_slot(slot, "glass_bottle", count - 1)
            if mcl.give("honey_bottle", 1) > 0 then
                local x, y, z = engine.get_player_position()
                engine.drop_item("honey_bottle", 1, x, y + 1, z)
            end
        end
    end
    engine.swing_hand()
end
local asked = 0
local function reach_in(x, y, z, block, held, repeat_click)
    if block ~= "bee_nest_honey" and block ~= "beehive_honey" then return false end
    if held ~= "shears" and held ~= "glass_bottle" then return false end
    local now = ui and ui.get_time and ui.get_time() or os.clock()
    if not repeat_click and now - asked > 0.3 then asked = now mcl.ask_world("hive_harvest", x, y, z, held) end
    return true
end
local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if not sneaking and reach_in(x, y, z, block, held, repeat_click) then return true end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end
local cauldron = mcl.cauldron_use                     -- (the bottle asks here before it looks for water)
function mcl.cauldron_use(pointed, held)
    local u = pointed.under
    if u and not pointed.sneaking and held == "glass_bottle" and reach_in(u.x, u.y, u.z, u.name, held, pointed.repeat_click) then
        return true
    end
    return cauldron(pointed, held)
end

-- ---- put down and picked up: silk touch takes the hive with its bees and honey ----
local function new_id()
    local id = (tonumber(engine.get_storage("mcl:hive_next")) or 0) + 1
    engine.set_storage("mcl:hive_next", tostring(id))
    return id
end
local function hive_item(item, h)
    if #h.bees == 0 and h.honey == 0 then return item end
    local id = new_id()
    engine.set_storage("mcl:hivebox:" .. id, json.encode(h))
    local meta = tools.with_data("", "hive", id)
    meta = tools.with_data(meta, "bees", #h.bees)
    meta = tools.with_data(meta, "honey", h.honey)
    return item .. "|" .. meta
end
local pending = ""
for _, item in ipairs({ "bee_nest", "beehive" }) do
    engine.register_item_use(item, function()
        local _, _, meta = hotbar.get_slot(hotbar.get_active_slot())
        pending = meta or ""
        return false                                   -- (the engine places it, facing you)
    end)
end
local previous_placed = on_block_placed
function on_block_placed(x, y, z, block, ...)
    if block == "bee_nest" or block == "beehive" then
        mcl.ask_world("hive_placed", x, y, z, pending)
        pending = ""
    end
    if previous_placed then return previous_placed(x, y, z, block, ...) end
end
function mcl.world_cmd.hive_placed(who, x, y, z, meta)
    if not HIVE[get(x, y, z)] or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5, 8) then return end
    local id = tonumber(tools.read_data(tostring(meta or "")).hive)
    local h = { honey = 0, bees = {} }
    if id then
        local ok, kept = pcall(json.decode, engine.get_storage("mcl:hivebox:" .. id) or "")
        if ok and type(kept) == "table" then h = { honey = tonumber(kept.honey) or 0, bees = kept.bees or {} } end
    end
    set_honey(x, y, z, h, h.honey)
end

local stash = {}
-- (dug by this game's own player: what is inside is read while the block is still there)
function mcl.hive_digging(x, y, z)
    local name = get(x, y, z)
    if HIVE[name] and mcl.authority() then stash[x .. "," .. y .. "," .. z] = { load(x, y, z), engine.get_metadata(x, y, z) } end
end
local can_edit, broken = containers.on_can_edit, containers.on_broken
function containers.on_can_edit(player, x, y, z, old, new, ...)
    if HIVE[old] and HIVE[new] ~= HIVE[old] then stash[x .. "," .. y .. "," .. z] = { load(x, y, z), engine.get_metadata(x, y, z) } end
    return can_edit(player, x, y, z, old, new, ...)
end
function containers.on_broken(x, y, z, block, meta, player)
    if not HIVE[block] then return broken(x, y, z, block, meta, player) end
    if not mcl.authority() then return end
    local k = x .. "," .. y .. "," .. z
    local s = stash[k]
    stash[k], known[k] = nil, nil
    if not s then return end
    local h, item = s[1], HIVE[block]
    local who = (player and player ~= "") and player or engine.get_player_name()
    local creative = mcl.player_creative(who)
    local held = mcl.held_of(who) or ""
    local tool = mcl.held_meta_of(who, held)
    local silk = tool and tool ~= "" and enchantments.read(tool).silk_touch
    if silk or (creative and (#h.bees > 0 or h.honey > 0)) then
        entities.drop_item(hive_item(item, h), 1, x + 0.5, y + 0.3, z + 0.5)
        if silk and item == "bee_nest" and #h.bees >= 3 then mcl.fire(mcl.on_hive_moved, who) end
        return
    end
    -- broken open: whoever did it has the bees to deal with
    if #h.bees > 0 then
        local calm = campfire_under(x, y, z)
        for _, b in ipairs(h.bees) do
            local e = spawn_bee(x + 0.5, y + 0.2, z + 0.5, { name = b.name, nectar = b.nectar, baby = b.baby })
            if e and not calm and not creative then mcl.anger_bee(e, who) end
        end
    end
    if not creative then
        for _, e in ipairs(entities.in_radius(x + 0.5, y, z + 0.5, 10, "mcl:bee")) do mcl.anger_bee(e, who) end
        if item == "beehive" then entities.drop_item("beehive", 1, x + 0.5, y + 0.3, z + 0.5) end
    end
end
mcl.on_hive_moved = mcl.on_hive_moved or {}

-- ---- a dispenser shears a full hive, or fills a bottle at one ----
mcl.dispense_special = mcl.dispense_special or {}
mcl.dispense_special.shears = function(c, i, x, y, z)
    if not HIVE[get(x, y, z)] or not harvest(x, y, z, "shears") then return false end
    local item, count, meta = c:stack("main", i)
    local wear = (tonumber(tools.read_data(meta or "").wear) or 0) + 1
    if wear >= 238 then c:set_stack("main", i)
    else c:set_stack("main", i, item, 1, tools.with_data(meta or "", "wear", wear)) end
    return true
end
mcl.dispense_special.glass_bottle = function(c, i, x, y, z)
    local got = HIVE[get(x, y, z)] and harvest(x, y, z, "bottle") and "honey_bottle"
    if not got then
        if get(x, y, z) ~= "water" then return false end
        got = "water_bottle"
    end
    local item, count, meta = c:stack("main", i)
    if count <= 1 then c:set_stack("main", i, got, 1) return true end
    c:set_stack("main", i, item, count - 1, meta)
    for s = 1, c:size("main") do
        local have, n = c:stack("main", s)
        if not have then c:set_stack("main", s, got, 1) return true end
    end
    entities.drop_item(got, 1, x + 0.5, y + 0.5, z + 0.5)
    return true
end

-- sliding down honey (mcl_player notices): a squelch, and the world hears of it
mcl.on_honey_slide = mcl.on_honey_slide or {}
function mcl.world_cmd.honey_slide(who, x, y, z)
    if not mcl.near(who, x, y, z, 6) then return end
    mcl.sound("mcl_made_honey_slide", { x, y, z }, 0.5)
    mcl.tell_all("honey_drip", math.floor(x), math.floor(y) + 1, math.floor(z))
    mcl.fire(mcl.on_honey_slide, who)
end

-- ---- what you see and hear of it ----
function mcl.game_cmd.honey_drip(x, y, z)
    if not (particles and particles.spawn) then return end
    particles.spawn({ pos = { x + 0.5, y - 0.05, z + 0.5 }, texture = "mcl_honey_drop.png", amount = 1,
        spread = { 0.4, 0, 0.4 }, velocity = { 0, -0.2, 0 }, gravity = 2, life = 1.2, size = 0.12 })
end
function mcl.game_cmd.nectar_fall(x, y, z)
    if not (particles and particles.spawn) then return end
    particles.spawn({ pos = { x, y, z }, texture = "mcl_nectar_speck.png", amount = 2,
        spread = { 0.25, 0.05, 0.25 }, velocity = { 0, -0.3, 0 }, gravity = 1, life = 1.0, size = 0.08, glow = true })
end
function mcl.game_cmd.bee_sting(seconds)
    if (tonumber(seconds) or 0) > 0 then effects.apply(nil, "base:poison", { duration = tonumber(seconds) }) end
end

-- ---------------------------------------------------------------------------
-- The bee
-- ---------------------------------------------------------------------------
local FLOWERS = {}
for _, n in ipairs({ "dandelion", "poppy", "blue_orchid", "allium", "azure_bluet", "red_tulip", "orange_tulip",
    "white_tulip", "pink_tulip", "oxeye_daisy", "cornflower", "lily_of_the_valley", "wither_rose", "sunflower",
    "sunflower_upper", "lilac", "lilac_upper", "rose_bush", "rose_bush_upper", "peony", "peony_upper" }) do FLOWERS[n] = true end
mcl.bee_flowers = FLOWERS
local CROPS = { wheat = true, carrots = true, potatoes = true, beetroot = true, sweet_berry_bush = true,
    melon_stem = true, pumpkin_stem = true }
local GROW, LOVE, REST = 1200, 30, 300
local HARD = { easy = { 2, 0 }, normal = { 2, 10 }, hard = { 3, 18 } }
local function difficulty_now() return difficulty and difficulty.get and difficulty.get() or "normal" end

local function player_at(name)
    for _, p in ipairs(entities.get_players()) do if p.name == name then return p end end
end

function mcl.anger_bee(bee, who)
    local d = bee.data
    if d.stung or type(who) ~= "string" or who == "" or mcl.player_creative(who) or difficulty_now() == "peaceful" then return end
    d.foe, d.angry = who, 20 + random() * 19
    bee.flower, bee.goal, bee.love = nil, nil, 0
end

local function look(self)
    local d = self.data
    local tex = d.angry and (d.nectar and "mcl_bee_angry_nectar.png" or "mcl_bee_angry.png")
                or (d.nectar and "mcl_bee_nectar.png" or "mcl_bee.png")
    local model = d.stung and "bee_stung.geo.json" or "bee.geo.json"
    local key = model .. tex
    if self.shown ~= key then
        self.shown = key
        self:set_model(model, tex)
        self.doing = nil
    end
    if self.sized ~= (d.baby and true or false) then
        self.sized = d.baby and true or false
        self:set_hitbox_scale(d.baby and 0.5 or 1)
    end
end
local function pose(self, what)
    if self.doing ~= what then self.doing = what; self:set_animation(what) end
end

local function open_air(x, y, z)
    x, y, z = floor(x), floor(y), floor(z)
    if engine.is_opaque(x, y, z) then return false end
    local n = get(x, y, z)
    return n ~= "water" and n ~= "flowing_water" and n ~= "lava" and n ~= "flowing_lava"
end
-- wings: towards the spot, over or round what is in the way; true on arriving
local function fly(self, tx, ty, tz, speed, close)
    local x, y, z = self:get_pos()
    local dx, dy, dz = tx - x, ty - y, tz - z
    local far = sqrt(dx * dx + dy * dy + dz * dz)
    if far < (close or 0.3) then self:set_velocity(0, 0, 0) return true end
    local v = min(speed, far * 3)
    local vx, vy, vz = dx / far * v, dy / far * v, dz / far * v
    local ahead = min(0.8, far)
    if not open_air(x + dx / far * ahead, y + 0.3 + dy / far * ahead, z + dz / far * ahead) then
        if open_air(x, y + 1.1, z) then vx, vy, vz = vx * 0.3, speed, vz * 0.3
        else vx, vy, vz = -vz + random() - 0.5, -0.5, vx + random() - 0.5 end
    end
    self:set_velocity(vx, vy, vz)
    if dx * dx + dz * dz > 0.04 then self:set_yaw(math.deg(math.atan(dz, dx))) end
    return false
end

local function find_flower(self)
    local x, y, z = self:get_pos()
    local bx, by, bz = floor(x), floor(y), floor(z)
    local best, near
    for dx = -6, 6 do
        for dz = -6, 6 do
            for dy = -4, 2 do
                local n = get(bx + dx, by + dy, bz + dz)
                if FLOWERS[n] then
                    local far = dx * dx + dy * dy + dz * dz + random() * 12          -- (not all to the same one)
                    if not near or far < near then best, near = { bx + dx, by + dy, bz + dz }, far end
                end
            end
        end
    end
    return best
end
local function find_hive(self)
    local x, y, z = self:get_pos()
    local own = self.data.hive
    if own and HIVE[get(own[1], own[2], own[3])] and mcl.hive_room(own[1], own[2], own[3])
       and (own[1] - x) ^ 2 + (own[2] - y) ^ 2 + (own[3] - z) ^ 2 < 24 * 24 then return own end
    local best, near
    for k, h in pairs(known) do
        if not HIVE[get(h[1], h[2], h[3])] then known[k] = nil
        elseif h[4] < 3 then
            local far = (h[1] - x) ^ 2 + (h[2] - y) ^ 2 + (h[3] - z) ^ 2
            if far < (near or 100 * 1) then best, near = { h[1], h[2], h[3] }, far end
        end
    end
    return best
end

-- with nectar on it, what it flies over grows
local function pollinate(self)
    local d = self.data
    if (d.pollen or 0) >= 10 then return end
    local x, y, z = self:get_pos()
    local bx, by, bz = floor(x), floor(y + 0.3), floor(z)
    for dy = 1, 2 do
        local n = get(bx, by - dy, bz)
        local base, stage = n:match("^(.-)_(%d)$")
        if base and CROPS[base] then
            local after = base .. "_" .. (tonumber(stage) + 1)
            if engine.get_block_id(after) and engine.get_block_id(after) ~= 0 and random() < 0.5 then
                engine.set_block(bx, by - dy, bz, after)
                d.pollen = (d.pollen or 0) + 1
                mcl.tell_all("nectar_fall", x, y - 0.3, z)
            end
            return
        end
    end
end

local function wander(self, dt)
    local x, y, z = self:get_pos()
    if not self.goal or (self.trying or 0) > 4 then
        for _ = 1, 10 do
            local tx, ty, tz = x + random(-6, 6), y + random(-3, 2), z + random(-6, 6)
            local low = floor(ty)
            -- bees stay a few blocks over the ground
            local high = true
            for dy = 1, 4 do if not open_air(tx, low - dy, tz) then high = false break end end
            if high then ty = ty - 3 end
            local own = self.data.hive                            -- (and not far from home)
            local strays = own and (tx - own[1]) ^ 2 + (tz - own[3]) ^ 2 > 100 and (tx - own[1]) ^ 2 + (tz - own[3]) ^ 2 > (x - own[1]) ^ 2 + (z - own[3]) ^ 2
            if not strays and open_air(tx, ty, tz) then self.goal, self.trying = { tx, ty, tz }, 0 break end
        end
    end
    if self.goal then
        self.trying = (self.trying or 0) + dt
        if fly(self, self.goal[1], self.goal[2], self.goal[3], 1.8) then self.goal = nil end
    else
        self:set_velocity(0, 0.6, 0)
    end
end

local function hearts(self)
    local x, y, z = self:get_pos()
    mcl.tell_all("hearts", x, y + 0.7, z)
end
local function court(self, dt)
    local d = self.data
    local x, y, z = self:get_pos()
    local mate, near = nil, 9
    for _, e in ipairs(entities.in_radius(x, y, z, 8, "mcl:bee")) do
        if e.id ~= self.id and (e.love or 0) > 0 and not e.data.baby then
            local far = self:distance_to(e:get_pos())
            if far < near then mate, near = e, far end
        end
    end
    if not mate then self.together = 0 wander(self, dt) return end
    local mx, my, mz = mate:get_pos()
    if near > 1.2 then fly(self, mx, my, mz, 2) return end
    self:set_velocity(0, 0, 0)
    self.together = (self.together or 0) + dt
    if self.together >= 2.5 then
        self.love, mate.love, self.together, mate.together = 0, 0, 0, 0
        d.cool, mate.data.cool = REST, REST
        entities.spawn("mcl:bee", (x + mx) / 2, y + 0.2, (z + mz) / 2, { baby = GROW })
        local fed = self.lover or mate.lover
        if fed then mcl.fire(mcl.on_bred, fed, "mcl:bee") end
        if experience and experience.drop then experience.drop(x, y + 0.5, z, random(1, 7)) end
        hearts(self)
    end
end

local function step(self, dt)
    local d = self.data
    local x, y, z = self:get_pos()
    look(self)
    pose(self, "fly")
    self.hum = (self.hum or random() * 3) - dt
    if self.hum <= 0 then
        self.hum = 2.4 + random()
        mcl.sound(d.angry and "mcl_made_bee_angry" or "mcl_made_bee", { x, y + 0.3, z }, 0.35, (d.baby and 1.4 or 1) * (0.95 + random() * 0.1))
    end
    if d.baby then d.baby = d.baby - dt if d.baby <= 0 then d.baby = nil end end
    if d.cool then d.cool = d.cool > dt and d.cool - dt or nil end
    if d.out then d.out = d.out > dt and d.out - dt or nil end
    -- water is bad for them
    local at = get(floor(x), floor(y + 0.2), floor(z))
    if at == "water" or at == "flowing_water" then
        self.wet = (self.wet or 0) - dt
        if self.wet <= 0 then self.wet = 1 self:damage(1, "drown") end
        self:set_velocity(0, 3, 0)
        return
    end
    -- having stung, it has about a minute
    if d.stung then
        d.stung = d.stung - dt
        if d.stung <= 0 then d.stung = 0 self:damage(100, "sting") return end
    end
    if type(d.leash) == "string" then
        local p = player_at(d.leash)
        if p and self:distance_to(p.x, p.y, p.z) > 4 then fly(self, p.x, p.y + 1.2, p.z, 4) return end
    end
    if d.angry then
        d.angry = d.angry - dt
        local p = d.foe and player_at(d.foe)
        if d.angry <= 0 or not p or d.stung or mcl.player_creative(d.foe) or difficulty_now() == "peaceful"
           or self:distance_to(p.x, p.y, p.z) > 24 then
            d.angry, d.foe = nil, nil
        else
            if fly(self, p.x, p.y + 1, p.z, 4.2, 1.1) then
                local hit = HARD[difficulty_now()] or HARD.normal
                entities.damage_player(d.foe, hit[1], "You were stung to death", self.id)
                mcl.tell(d.foe, "bee_sting", hit[2])
                mcl.sound("mcl_made_bee_sting", { x, y + 0.3, z }, 0.8)
                d.stung, d.angry, d.foe = 50 + random() * 20, nil, nil
            end
            return
        end
    end
    if (self.love or 0) > 0 then
        self.love = self.love - dt
        self.sigh = (self.sigh or 0) - dt
        if self.sigh <= 0 then self.sigh = 0.8; hearts(self) end
        court(self, dt)
        return
    end
    -- it comes to a flower held out to it
    if not d.stung then
        for _, p in ipairs(entities.get_players()) do
            local held = mcl.held_of(p.name)
            if held and FLOWERS[held] and self:distance_to(p.x, p.y, p.z) < 10 then
                if fly(self, p.x, p.y + 1.1, p.z, 2.2, 1.6) then self:set_yaw(math.deg(math.atan(p.z - z, p.x - x))) end
                return
            end
        end
    end
    if d.nectar then
        self.drip = (self.drip or 1) - dt
        if self.drip <= 0 then self.drip = 0.5 + random() mcl.tell_all("nectar_fall", x, y + 0.1, z) pollinate(self) end
    end
    -- home: with nectar, when it is night or raining
    local bad_weather = is_night() or (mcl.raining_at and mcl.raining_at(x, y + 1, z))
    if not d.stung and not d.out and (d.nectar or bad_weather) then
        self.look_home = (self.look_home or 0) - dt
        if not self.home or self.look_home <= 0 then self.look_home, self.home = 3, find_hive(self) end
        local h = self.home
        if h then
            if not HIVE[get(h[1], h[2], h[3])] then self.home = nil return end
            local fx, fy, fz = front_of(h[1], h[2], h[3])
            self.homing = (self.homing or 0) + dt
            local arrived = fly(self, fx + 0.5, fy + 0.2, fz + 0.5, 2.6, 0.5)
            if arrived or (self.homing > 25 and self:distance_to(h[1] + 0.5, h[2], h[3] + 0.5) < 3) then
                if mcl.hive_enter(h[1], h[2], h[3], self) then self:remove() return end
                self.home, d.hive = nil, nil
            end
            if self.homing > 60 then self.homing, self.home, d.hive, d.out = 0, nil, nil, 15 end
            return
        end
    end
    self.homing = 0
    -- flowers
    if not d.nectar and not d.stung and not bad_weather then
        self.seek = (self.seek or 2 + random() * 8) - dt
        if not self.flower and self.seek <= 0 then
            self.seek = 5 + random() * 5
            self.flower, self.sipping, self.trying = find_flower(self), 0, 0
        end
        local f = self.flower
        if f then
            local kind = get(f[1], f[2], f[3])
            if not FLOWERS[kind] then self.flower = nil return end
            self.around = (self.around or random() * 6) + dt * 2.2
            local tx, ty, tz = f[1] + 0.5 + math.cos(self.around) * 0.3, f[2] + 0.7 + math.sin(self.around * 2.3) * 0.08,
                               f[3] + 0.5 + math.sin(self.around) * 0.3
            if self:distance_to(f[1] + 0.5, f[2] + 0.5, f[3] + 0.5) < 1.2 then
                fly(self, tx, ty, tz, 0.8, 0.05)
                self.sipping = self.sipping + dt
                if kind == "wither_rose" then
                    self.sting_tick = (self.sting_tick or 0) - dt
                    if self.sting_tick <= 0 then self.sting_tick = 1.5 self:damage(1, "wither") end
                end
                if self.sipping >= 20 then
                    d.nectar, d.pollen, self.flower = true, 0, nil
                    mcl.sound("mcl_made_bee_work", { x, y, z }, 0.6, 1.3)
                end
            else
                self.trying = (self.trying or 0) + dt
                fly(self, tx, ty, tz, 2)
                if self.trying > 12 then self.flower = nil end
            end
            return
        end
    end
    wander(self, dt)
end

local bee = {
    hitbox = { 0.7, 0.6 }, health = 10, model = "bee.geo.json", texture = "mcl_bee.png",
    animations = "bee.animation.json", gravity = false, despawn = false,
    on_spawn = function(self, data)
        local d = self.data
        for _, k in ipairs({ "name", "nectar", "baby", "cool", "hive", "out" }) do
            if data and data[k] ~= nil and d[k] == nil then d[k] = data[k] end
        end
        if d.name then self:set_nametag(d.name) end
        look(self)
    end,
    on_step = step,
    on_punch = function(self, who)
        local x, y, z = self:get_pos()
        mcl.sound("mcl_made_bee_hurt", { x, y + 0.3, z }, 0.7)
        mcl.tell_all("hurt_hearts", x, y + 0.6, z)
        if type(who) == "string" and who ~= "" then
            mcl.anger_bee(self, who)
            for _, e in ipairs(entities.in_radius(x, y, z, 10, "mcl:bee")) do mcl.anger_bee(e, who) end
        end
    end,
    on_right_click = function(self, player, item)
        local d = self.data
        local function used() if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end end
        if item == "spawn_egg_bee" then
            used()
            local x, y, z = self:get_pos()
            entities.spawn("mcl:bee", x, y, z, { baby = GROW })
            return true
        end
        if not FLOWERS[item or ""] then return false end
        if d.baby then
            used()
            d.baby = d.baby * 0.9
            hearts(self)
            return true
        end
        if d.cool or (self.love or 0) > 0 or d.angry then return false end
        used()
        self.love, self.sigh, self.lover = LOVE, 0, player
        hearts(self)
        return true
    end,
    on_death = function(self, killer)
        local x, y, z = self:get_pos()
        mcl.sound("mcl_made_bee_death", { x, y + 0.3, z }, 0.7)
        if not self.data.baby and type(killer) == "string" and killer ~= "" and experience and experience.drop then
            experience.drop(x, y + 0.3, z, random(1, 3))
        end
    end,
}
entities.register("mcl:bee", bee)
mcl.add_spawn_egg("bee", "Bee")
if mcl.leashable then mcl.leashable["mcl:bee"] = true end
if mcl.bugs then mcl.bugs["mcl:bee"] = true end

-- ---- a sapling by a flower: now and then the tree comes with a nest (1.15.2) ----
local grow = trees.grow
function trees.grow(name, x, y, z, ...)
    local nests = name == "mcl_oak" or name == "mcl_birch"
    local flower = false
    if nests then
        for dx = -2, 2 do for dy = -1, 1 do for dz = -2, 2 do
            if FLOWERS[get(x + dx, y + dy, z + dz)] then flower = true end
        end end end
    end
    local r = grow(name, x, y, z, ...)
    if flower and r ~= false and random() < 0.05 then
        local log = name == "mcl_birch" and "birch_log" or "log"
        local top = y
        while top < y + 12 and get(x, top + 1, z) == log do top = top + 1 end
        local at = top - 3
        if at > y and engine.is_replaceable(x, at, z + 1) then
            engine.set_block_meta(x, at, z + 1, "bee_nest", 2)
            load(x, at, z + 1)
        end
    end
    return r
end

-- ---- the creative inventory ----
mcl.creative_add("Natural Blocks", { "bee_nest", "honeycomb_block", "honey_block" })
mcl.creative_add("Functional Blocks", { "beehive" })
mcl.creative_add("Food & Drinks", { "honey_bottle" })
mcl.creative_add("Ingredients", { "honeycomb" })

-- ---- Indev: the bow ----
mcl.item("string", "String")
mcl.item("bone", "Bone")
mcl.item("feather", "Feather")
mcl.item("gunpowder", "Gunpowder")
mcl.item("leather", "Leather")
mcl.item("arrow", "Arrow")
-- the string drawn back in three stages while right-click is held (the player's hotbar and hand)
local PULLS = { "mcl_bow_pulling_0.png", "mcl_bow_pulling_1.png", "mcl_bow_pulling_2.png" }
local AIM = { turn = -135, grip = { -0.19, 0.19 }, scale = 0.8 }      -- how a body holds it: string upright, arrow forward
mcl.bow_aim = AIM
mcl.item("bow", "Bow", nil, { draw_images = PULLS, draw_time = 1.0, hand_aim = AIM })
-- the same stages as things a creature can be seen holding (a skeleton taking aim)
for i, picture in ipairs(PULLS) do mcl.item("bow_pulling_" .. (i - 1), "Bow", picture, { in_creative = false, hand_aim = AIM }) end
mcl.stack_size.bow = 1

mcl.arrow_def = {      -- (other arrows are made from this one: mcl_potions19)
    entity = { model = "mcl_arrow.geo.json", texture = "mcl_arrow_shaft.png", hitbox = { 0.2, 0.2 } },
    size = 0.15, gravity = 20, drag = 0.01, damage = 4, stick = true, stuck_lifetime = 60, pickup = "arrow",
    lifetime = 30,
    on_hit_block = function(body, pos, info)
        mcl.sound("mcl_bows_hit_other", info and info.pos, 0.6)
        if body.data and body.data.flame and engine.get_block_name(pos.x, pos.y, pos.z) == "tnt" then   -- (a Flame bow's)
            engine.set_block(pos.x, pos.y, pos.z, "air")
            explosions.prime(pos.x, pos.y, pos.z, { power = 4, breaks_blocks = true, fuse = 4, block = "tnt", drops = 1 })
        end
    end,
    on_hit_entity = function(body, target, info)
        mcl.sound("mcl_bows_hit_other", info and info.pos, 0.8)
        if body.data and body.data.flame and target.name == "mcl:tnt_minecart" and mcl.prime_cart then   -- (1.8)
            mcl.prime_cart(target)
        end
    end,
    on_hit_player = function(body, player, info)
        mcl.sound("mcl_bows_hit_other", info and info.pos, 0.8)
        local d = body.data or {}
        local by = d.owner_id or d.owner
        if mcl.thorns and not mcl.player_creative(player) then mcl.thorns(player, by) end     -- (1.4.6)
        -- (1.4.6) you hear it when your arrow finds another player from far off
        local x, y, z = mcl.player_pos(d.owner)
        if x and d.owner ~= player and info and info.pos then
            local far = (info.pos.x - x) ^ 2 + (info.pos.y - y) ^ 2 + (info.pos.z - z) ^ 2 > 24 * 24
            if far then mcl.tell(d.owner, "arrow_ding") end
        end
    end,
}
ranged.register_projectile("mcl:arrow", mcl.arrow_def)
function mcl.game_cmd.arrow_ding()
    if sound and sound.play then sound.play("mcl_bows_hit_player", { gain = 0.8, pitch = 1.8 }) end
end
ranged.register_ammo("arrow", { projectile = "mcl:arrow", damage = 1 })
ranged.register_bow("bow", { ammo = { "arrow" }, draw_time = 1.0, speed = 45, damage = 8, spread = 1.5,
    durability = 384,
    on_shoot = function(player, shot) mcl.sound("mcl_bows_bow_shoot", shot.pos, 0.8) end })
mcl.shaped("bow", 1, { " ts", "t s", " ts" }, { t = "stick", s = "string" })
mcl.shaped("arrow", 4, { "f", "s", "e" }, { f = "flint", s = "stick", e = "feather" })

-- ---- fire ----
engine.register_block("fire", 1, 1, 1, "mcl_fire_0.png", nil, {
    description = "Fire", pattern = "plantlike", walkable = false, selectable = true, transparent = true,
    cutout = true, hardness = 0, drops = "", light = 14, light_color = "#ffa040", hazard = true,
    animation = { frame_time = 0.08 }, in_creative = false,
})
local burns = { vine = true, oak_fence_gate = true, oak_fence_gate_open = true, birch_fence_gate = true,
    birch_fence_gate_open = true, spruce_fence_gate = true, spruce_fence_gate_open = true, planks = true, log = true, leaves = true, crafting_table = true, bed = true, bed_head = true,
                tall_grass = true, fern = true, sapling = true, chest = false }
mcl.flammable_blocks = burns
for _, n in ipairs({ "dandelion", "poppy", "allium", "azure_bluet", "blue_orchid", "oxeye_daisy", "red_tulip", "orange_tulip",
                     "white_tulip", "pink_tulip", "dead_bush" }) do burns[n] = true end
for _, n in ipairs({ "lilac", "peony", "rose_bush", "sunflower", "double_grass", "large_fern" }) do
    burns[n], burns[n .. "_upper"] = true, true
end
for _, w in ipairs({ "birch", "spruce", "jungle", "acacia", "dark_oak" }) do
    for _, n in ipairs({ "_log", "_planks", "_leaves", "_slab", "_wood", "_sapling" }) do burns[w .. n] = true end
end
local function flammable(n) return burns[n] or n:find("^wool_") ~= nil or n == "stairs_wood" end
local sides = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }

engine.register_abm({ label = "fire burns, spreads and dies", nodenames = { "fire" }, interval = 1, chance = 1,
    action = function(x, y, z)
        if engine.get_shared("gamerule.doFireTick") == "false" then return end      -- (1.4's game rule)
        local fuel = {}
        for _, d in ipairs(sides) do
            local n = engine.get_block_name(x + d[1], y + d[2], z + d[3])
            if n == "water" or n == "flowing_water" then engine.set_block(x, y, z, "air") return end
            if flammable(n) then fuel[#fuel + 1] = { x + d[1], y + d[2], z + d[3] } end
        end
        if #fuel > 0 and math.random() < 0.12 then
            local f = fuel[math.random(#fuel)]                     -- the fuel burns away and the fire moves in
            engine.set_block(f[1], f[2], f[3], "fire")
        elseif ((#fuel == 0 and math.random() < 0.3) or math.random() < 0.04)
            and not ({ netherrack = true, magma_block = true })[engine.get_block_name(x, y - 1, z)] then
            engine.set_block(x, y, z, "air")
        end
    end })

-- ---- flint and steel, and TNT ----
tools.register_type("lighter", { damage = 0 })
tools.register{ name = "flint_and_steel", type = "lighter", durability = 64, image = "mcl_flint_and_steel.png" }
engine.override_block("flint_and_steel", { description = "Flint and Steel" })
mcl.stack_size.flint_and_steel = 1
mcl.shapeless("flint_and_steel", 1, { "iron_ingot", "flint" })                     -- (1.7) any way round

engine.register_item_use("flint_and_steel", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or u.name == "tnt" then return false end
    local open = engine.get_block_name(a.x, a.y, a.z)
    if open ~= "air" and open ~= "water" then return false end
    if not (mcl.light_portal and mcl.light_portal(a)) then        -- (an obsidian frame: a Nether portal)
        if open ~= "air" then return false end
        engine.set_block(a.x, a.y, a.z, "fire")
    end
    mcl.sound("fire_flint_and_steel", { a.x + 0.5, a.y + 0.5, a.z + 0.5 }, 0.8)
    engine.swing_hand()
    if not engine.is_creative() then tools.wear(hotbar.get_active_slot(), 1) end
    return true
end)

explosions.register_block("tnt", {
    block = { texture = { top = "mcl_tnt_top.png", bottom = "mcl_tnt_bottom.png", sides = "mcl_tnt_side.png" },
              description = "TNT", hardness = 0 },
    explosion = { power = 4, breaks_blocks = true },
    fuse = 4,
    triggers = { interact = { requires_item = "flint_and_steel" }, projectile_hit = false, ["break"] = false },
    primed_texture = "mcl_tnt_primed.png",     -- lit TNT looks like the block, and flashes white (below)
})

local LIT = "explosions:primed:mcl_tnt_primed_png"
local previous_update = on_update
function on_update(dt, ...)
    if mcl.playing() and engine.is_authority() then
        for _, e in ipairs(entities.get_all(LIT)) do
            local white = math.floor((e.fuse or 0) * 4) % 2 == 0          -- on and off, a quarter second each
            if white ~= e.white then
                e.white = white
                if white then e:set_model("explosives_cube.geo.json", "mcl_tnt_flash.png") else e:set_model("", "") end
            end
        end
    end
    if previous_update then return previous_update(dt, ...) end
end
mcl.shaped("tnt", 1, { "gsg", "sgs", "gsg" }, { g = "gunpowder", s = "sand" })

-- ---- armour ----
mcl.armor = {}
local PARTS = { "helmet", "chestplate", "leggings", "boots" }
local SLOT = { helmet = "head", chestplate = "chest", leggings = "legs", boots = "feet" }
local SHAPE = { helmet = { "xxx", "x x" }, chestplate = { "x x", "xxx", "xxx" },
                leggings = { "xxx", "x x", "x x" }, boots = { "x x", "x x" } }
local MATERIALS = {
    { "leather", "Leather", "leather",    { 1, 3, 2, 1 } },
    { "chainmail", "Chainmail", nil,     { 2, 5, 4, 1 } },     -- (no recipe: found, not made)
    { "iron",    "Iron",    "iron_ingot", { 2, 6, 5, 2 } },
    { "gold",    "Golden",  "gold_ingot", { 2, 5, 3, 1 } },
    { "diamond", "Diamond", "diamond",    { 3, 8, 6, 3 } },
    { "netherite", "Netherite", nil,      { 3, 8, 6, 3 } },     -- (1.16: made at the smithing table)
}
local pieces = {}      -- item -> { part = 1..4, points, picture }
for _, m in ipairs(MATERIALS) do
    for i, part in ipairs(PARTS) do
        local name = m[1] .. "_" .. part
        mcl.item(name, m[2] .. " " .. part:sub(1, 1):upper() .. part:sub(2), nil,
            m[1] == "leather" and { tinted_image = "mcl_" .. name .. "_base.png", tinted_overlay = "mcl_" .. name .. "_overlay.png" } or nil)
        mcl.stack_size[name] = 1
        if m[3] then mcl.shaped(name, 1, SHAPE[part], { x = m[3] }) end
        pieces[name] = { part = i, points = m[4][i],
                         picture = "mcl_armor_" .. m[1] .. (part == "leggings" and "_2" or "_1") .. ".png" }
    end
end

-- how many hits a piece takes (Minecraft's durability)
local TOUGH = { leather = 5, chainmail = 15, iron = 15, gold = 7, diamond = 33, netherite = 37 }
local durability = {}
for material, factor in pairs(TOUGH) do
    for i, part in ipairs(PARTS) do durability[material .. "_" .. part] = ({ 11, 16, 15, 13 })[i] * factor end
end
local tool_max = tools.max_wear                  -- (so the wear bar and the crafting repair know armour too)
function tools.max_wear(name) return durability[name] or tool_max(name) end
function mcl.armor.set_durability(name, uses) durability[name] = uses end       -- (1.9: things worn that aren't armour)

local worn = {}        -- [1..4] = { name, count, meta }
local loaded
local function show()
    if not engine.set_worn then return end
    for i, part in ipairs(PARTS) do
        engine.set_worn(SLOT[part], worn[i] and mcl.armor.picture(worn[i].name, worn[i].meta) or "")
    end
end
local function save()
    local t = {}
    for i = 1, 4 do                        -- name|data, so enchantments stay
        local m = worn[i] and worn[i].meta or ""
        t[i] = worn[i] and (worn[i].name .. (m ~= "" and "|" .. m:gsub(",", ";") or "")) or ""
    end
    mcl.save("mcl:armor", table.concat(t, ",") .. ",")
    show()
end
local function load()
    worn = {}
    local i = 0
    for name in mcl.load("mcl:armor"):gmatch("([^,]*),") do
        i = i + 1
        local item, meta = name:match("^([^|]*)|?(.*)$")
        if pieces[item] then worn[i] = { name = item, count = 1, meta = (meta:gsub(";", ",")) } end
    end
    show()
end
mcl.restored[#mcl.restored + 1] = load
local function check()
    local w = engine.get_active_world and engine.get_active_world()
    if w and w ~= loaded then loaded = w; load() end
end

local function clink(name, on)
    local material = name:match("^(%a+)_")
    if material ~= "leather" and material ~= "iron" and material ~= "diamond" then material = "generic" end
    mcl.sound("mcl_armor_" .. (on and "equip_" or "unequip_") .. material, nil, 0.8)
end

-- an armour slot, for the inventory screen
-- (1.11) under Curse of Binding it cannot be taken off, save in creative (dying and breaking still do)
local function bound(i) return not engine.is_creative() and mcl.cursed ~= nil and mcl.cursed(worn[i], "binding") end
function mcl.armor.slot(i)
    return {
        locked = function() check(); return bound(i) end,
        accept = function(n) return pieces[n] ~= nil and pieces[n].part == i end,
        get = function() check(); return worn[i] end,
        set = function(s)
            check()
            local old = worn[i]
            worn[i] = s
            if s then clink(s.name, true) elseif old then clink(old.name, false) end
            save()
        end,
    }
end
-- a blow wears every piece being worn: one use for each 4 points of it, at least one
function mcl.armor.hit(amount, reason)
    check()
    local heat = reason and (reason:find("lava") or reason:find("flames") or reason:find("burn")) ~= nil
    local uses = math.max(1, math.floor(amount / 4))
    for i = 1, 4 do
        if not (worn[i] and (worn[i].name == "elytra" or heat and worn[i].name:find("^netherite_"))) then mcl.armor.wear(i, uses) end      -- (wings only wear in flight)
    end
end
-- one piece worn (1 helmet .. 4 boots) loses `uses`; Unbreaking may spare some of them
function mcl.armor.wear(i, uses)
    check()
    local s = worn[i]
    local max = s and durability[s.name]
    if not max then return end
    local meta = s.meta or ""
    local spare = enchantments.read(meta).unbreaking or 0
    if spare > 0 then
        local n = 0
        for _ = 1, uses do if math.random() < 0.6 + 0.4 / (spare + 1) then n = n + 1 end end
        uses = n
    end
    if uses <= 0 then return end
    local wear = (tonumber(meta:match("wear=(%d+)")) or 0) + uses
    local rest = meta:gsub("wear=%d+,?", ""):gsub(",$", "")
    if wear >= max then
        worn[i] = nil
        mcl.sound("default_tool_breaks", nil, 0.8)
    else
        worn[i] = { name = s.name, count = 1, meta = "wear=" .. wear .. (rest ~= "" and "," .. rest or "") }
    end
    save()
end
function mcl.armor.is_armor(n) return pieces[n] ~= nil end
function mcl.armor.info(n) return n and pieces[n] or nil end      -- -> { part, points, picture }

-- ---- (1.4) dyed leather ----
local DYE = { white = { 255, 255, 255 }, orange = { 216, 127, 51 }, magenta = { 178, 76, 216 }, light_blue = { 102, 153, 216 },
    yellow = { 229, 229, 51 }, lime = { 127, 204, 25 }, pink = { 242, 127, 165 }, gray = { 76, 76, 76 },
    light_gray = { 153, 153, 153 }, cyan = { 76, 127, 153 }, purple = { 127, 63, 178 }, blue = { 51, 76, 178 },
    brown = { 102, 76, 51 }, green = { 102, 127, 51 }, red = { 153, 51, 51 }, black = { 25, 25, 25 } }

-- the colour of a stack's data ("rrggbb"), or nil
function mcl.armor.colour(meta) return tostring(meta or ""):match("d%.color=(%x%x%x%x%x%x)") end

-- the picture worn for a piece (item may carry its data: "leather_helmet|d.color=993333")
function mcl.armor.picture(item, meta)
    local name, more = tostring(item):match("^([^|]+)|?(.*)$")
    local p = pieces[name]
    if not p then return "" end
    if not name:match("^leather_") then return p.picture end
    -- leather is two pictures: the hide, always coloured (brown until it is dyed), and its trim on top
    local colour = mcl.armor.colour(meta or more) or "a06540"
    return p.picture .. "#" .. colour .. "+" .. (p.picture:gsub("%.png$", "_overlay.png"))
end

-- Minecraft's mixing: the average of the colours, brought back up to the average of their brightest parts
function mcl.armor.mix(colours)
    local r, g, b, top = 0, 0, 0, 0
    for _, c in ipairs(colours) do r, g, b, top = r + c[1], g + c[2], b + c[3], top + math.max(c[1], c[2], c[3]) end
    local n = #colours
    r, g, b, top = r / n, g / n, b / n, top / n
    local k = top / math.max(1, r, g, b)
    return string.format("%02x%02x%02x", math.min(255, math.floor(r * k + 0.5)), math.min(255, math.floor(g * k + 0.5)),
        math.min(255, math.floor(b * k + 0.5)))
end

mcl.tooltip_lines = mcl.tooltip_lines or {}
mcl.tooltip_lines[#mcl.tooltip_lines + 1] = function(stack, lines)
    if stack.name and stack.name:match("^leather_") and mcl.armor.colour(stack.meta) then lines[#lines + 1] = "Dyed" end
end

-- a leather piece and any number of dyes, anywhere in the grid
mcl.special_recipes[#mcl.special_recipes + 1] = function(grid, size, metas)
    local piece, meta, colours = nil, "", {}
    for i = 1, size * size do
        local n = grid[i]
        if n ~= "" then
            local dye = DYE[n:match("^(.+)_dye$") or (n == "ink_sac" and "black") or (n == "lapis_lazuli" and "blue")
                or (n == "bone_meal" and "white") or (n == "cocoa_beans" and "brown") or ""]
            if dye then colours[#colours + 1] = dye
            elseif not piece and n:match("^leather_") and pieces[n] then piece, meta = n, metas and metas[i] or ""
            else return end
        end
    end
    if not piece or #colours == 0 then return end
    local had = mcl.armor.colour(meta)
    if had then colours[#colours + 1] = { tonumber(had:sub(1, 2), 16), tonumber(had:sub(3, 4), 16), tonumber(had:sub(5, 6), 16) } end
    return piece, 1, tools.with_data(meta, "color", mcl.armor.mix(colours))
end
-- something else that can be worn: part 1 helmet .. 4 boots (it is put on in the inventory, not by right-clicking)
function mcl.armor.add(name, part, points, picture) pieces[name] = { part = part, points = points, picture = picture } end
function mcl.armor.points()
    check()
    local p = 0
    for i = 1, 4 do if worn[i] then p = p + pieces[worn[i].name].points end end
    return p
end
function mcl.armor.toughness()                          -- (1.9) two a piece of diamond
    check()
    local t = 0
    for i = 1, 4 do
        if worn[i] and worn[i].name:find("^diamond_") then t = t + 2
        elseif worn[i] and worn[i].name:find("^netherite_") then t = t + 3 end
    end
    return t
end
function mcl.armor.take_all()
    local out = {}
    for i = 1, 4 do if worn[i] and not (mcl.cursed and mcl.cursed(worn[i], "vanishing")) then out[#out + 1] = worn[i] end end
    worn = {}
    save()
    return out
end

-- right-click with a piece in your hand puts it on
for name, info in pairs(pieces) do
    engine.register_item_use(name, function(pointed)
        if mcl.cauldron_wash and mcl.cauldron_wash(pointed, name) then return true end     -- (dyed leather, washed)
        if pointed.repeat_click then return false end
        check()
        local slot = hotbar.get_active_slot()
        local holding, _, meta = hotbar.get_slot(slot)
        if holding ~= name then return false end
        local old = worn[info.part]
        if old and bound(info.part) then return false end
        worn[info.part] = { name = name, count = 1, meta = meta or "" }      -- (its wear, enchantments and colour)
        if old then hotbar.set_slot(slot, old.name, 1, old.meta) else hotbar.set_slot(slot, "air", 0) end
        clink(name, true)
        save()
        return true
    end)
end

if engine.set_armor_models then
    engine.set_armor_models(engine.load_model("models/mcl_armor_outer.json"),
                            engine.load_model("models/mcl_armor_inner.json"))
    engine.set_armor_bones("head", { "head" })
    engine.set_armor_bones("chest", { "body", "arm_right", "arm_left" })
    engine.set_armor_bones("legs", { "body", "leg_right", "leg_left" })
    engine.set_armor_bones("feet", { "leg_right", "leg_left" })
end
local previous_update = on_update
local since = 0
function on_update(dt, ...)
    since = since + (dt or 0)
    if since > 0.5 and engine.is_in_game() then since = 0; loaded = nil; check() end   -- (another world, or rejoined)
    if previous_update then return previous_update(dt, ...) end
end

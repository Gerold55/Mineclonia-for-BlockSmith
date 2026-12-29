-- Fishing. Use the rod to cast; when the float dips, use it again to reel the fish in. (Casting, the float,
-- bites and reeling are the engine's: ranged.register_rod.) As in Alpha, there is just "fish".

local furnaces = require("furnaces")
-- (1.7) four kinds of fish
mcl.item("fish", "Raw Fish")
mcl.item("cooked_fish", "Cooked Fish")
mcl.item("salmon", "Raw Salmon")
mcl.item("cooked_salmon", "Cooked Salmon")
mcl.item("clownfish", "Clownfish")
mcl.item("pufferfish", "Pufferfish")
furnaces.register_recipe({ input = "fish", output = "cooked_fish", time = 10 })
furnaces.register_recipe({ input = "salmon", output = "cooked_salmon", time = 10 })
mcl.creative_add = mcl.creative_add or function() end

tools.register{ name = "fishing_rod", type = "fishing_rod", durability = 64, image = "mcl_fishing_rod.png" }
engine.override_block("fishing_rod", { description = "Fishing Rod" })
mcl.stack_size.fishing_rod = 1
mcl.shaped("fishing_rod", 1, { "  t", " ts", "t s" }, { t = "stick", s = "string" })

particles.register("mcl_fishing:line", { texture = "mcl_fishing_line.png", velocity = { 0, 0, 0 }, gravity = 0,
    life = 0.14, size = 0.03, collide = false })

local SOUNDS = { cast = "mcl_made_cast", bite = "watersplash", reel = "mcl_made_reel" }
for id, file in pairs(SOUNDS) do
    sounds.register("mcl_fishing:" .. id, { file = file, gain = 0.7 })     -- (the file's mod may load after this one)
end

-- ---- what comes up (1.7): mostly fish, now and then treasure or junk ----
local FISH = { { "fish", 60 }, { "salmon", 25 }, { "clownfish", 2 }, { "pufferfish", 13 } }
local TREASURE = { { "name_tag", 1 }, { "saddle", 1 }, { "bow", 1 }, { "fishing_rod", 1 }, { "enchanted_book", 1 },
                   { "nautilus_shell", 1 } }      -- (1.13)
local JUNK = { { "lily_pad", 10 }, { "leather_boots", 10 }, { "leather", 10 }, { "bone", 10 }, { "water_bottle", 10 }, { "string", 5 },
               { "fishing_rod", 2 }, { "bowl", 10 }, { "stick", 5 }, { "ink_sac", 1, 10 }, { "tripwire_hook", 10 },   -- (1.11: ten sacs at once, seldom)
               { "rotten_flesh", 10 } }
local function pick(list)
    local total = 0
    for _, e in ipairs(list) do total = total + e[2] end
    local r = math.random() * total
    for _, e in ipairs(list) do
        r = r - e[2]
        if r <= 0 then return e end
    end
    return list[#list]
end

-- the rod's enchantments, told to the world by each player's game
local rods = {}                             -- name -> { lure, luck }
function mcl.world_cmd.rod_power(who, lure, luck)
    rods[who] = { math.max(0, math.min(3, tonumber(lure) or 0)), math.max(0, math.min(3, tonumber(luck) or 0)) }
end

-- an enchantment or two from the table's list that suits the item
local function enchanted(item, meta)
    local takes = {}
    for _, e in ipairs(mcl.enchant_list or {}) do
        if mcl.enchant_takes(e, item) and e.name ~= "silk_touch" then takes[#takes + 1] = e end
    end
    for _ = 1, math.random(1, 2) do
        if #takes == 0 then break end
        local e = table.remove(takes, math.random(#takes))
        meta = enchantments.with(meta, e.name, math.random(1, e.max))
    end
    return meta
end

-- (1.16) treasure only comes out of open water: in each layer of the 5 x 4 x 5 round the float, all water with
-- nothing solid in it, or all air (and lily pads)
local function open_water(x, y, z)
    x, y, z = math.floor(x), math.floor(y), math.floor(z)
    if not engine.get_block_name(x, y, z):find("water") then y = y - 1 end
    local above = false
    for dy = -2, 1 do
        local wet, dry = 0, 0
        for dx = -2, 2 do
            for dz = -2, 2 do
                local n = engine.get_block_name(x + dx, y + dy, z + dz)
                if n == "water" or n:find("^bubble_column") then wet = wet + 1
                elseif n == "air" or n == "lily_pad" then dry = dry + 1
                else return false end
            end
        end
        if wet > 0 and dry > 0 then return false end
        if dry > 0 then above = true elseif above then return false end
    end
    return true
end
mcl.open_water = open_water

local function catch(lure, luck, open)
    local r = math.random() * 100
    -- (1.9) Lure only hurries the bite; each point of luck is +2 treasure, -2 junk (and so -1 fish in the hundred)
    local treasure, junk = math.max(0, 5 + 2 * luck), math.max(0, 10 - 2 * luck)
    if r < treasure and open ~= false then
        local item = pick(TREASURE)[1]
        local meta = ""
        if item == "enchanted_book" then
            local all = mcl.enchant_list or {}
            if #all > 0 then
                local e = all[math.random(#all)]
                meta = mcl.book_meta(e.name, math.random(1, e.max))
            end
        elseif item == "bow" or item == "fishing_rod" then
            meta = enchanted(item, "wear=" .. math.random(math.floor((item == "bow" and 385 or 65) * 0.75), (item == "bow" and 385 or 65) - 1))
        end
        return item, 1, meta, "treasure_fished"
    elseif r < treasure + junk then
        local e = pick(JUNK)
        local meta = ""
        if e[1] == "fishing_rod" or e[1] == "leather_boots" then meta = "wear=" .. math.random(7, 60) end
        return e[1], e[3] or 1, meta, "junk_fished"
    end
    return pick(FISH)[1], 1, "", "fish_caught"
end
mcl.fishing_catch = catch

particles.register("mcl_fishing:bubble", { texture = "mcl_fishing_bubble.png", velocity = { 0, 0, 0 }, gravity = -0.4,
    life = 0.35, size = 0.07, collide = false })
local swim = {}                              -- name -> the way the unseen fish is coming from

mcl.item("fishing_rod_cast", "Fishing Rod", "mcl_fishing_rod_cast.png", { in_creative = false })
ranged.register_rod("fishing_rod", {
    cast_item = "fishing_rod_cast",
    hook_items = true,                                                  -- (1.10)
    bobber = { entity = { model = "mcl_bobber.geo.json", texture = "mcl_bobber.png", hitbox = { 0.2, 0.2 } }, size = 0.2 },
    line = "mcl_fishing:line", cast_speed = 13, wait = { 5, 30 }, bite_time = { 0.9, 1.6 },
    lure = function(player) return 5 * ((rods[player] or {})[1] or 0) end,
    sound_cast = "mcl_fishing:cast", sound_bite = "mcl_fishing:bite", sound_reel = "mcl_fishing:reel",
    -- (1.7) a trail of bubbles comes through the water towards the float just before the bite
    on_wait = function(player, bobber, left)
        if left > 2 then swim[player] = nil return end
        local way = swim[player]
        if not way then way = { a = math.random() * math.pi * 2, t = 0 }; swim[player] = way end
        way.t = way.t - 1
        if way.t > 0 then return end
        way.t = 3
        local d = 0.25 + left * 1.6
        local bx, by, bz = bobber.pos[1], bobber.pos[2], bobber.pos[3]
        particles.spawn("mcl_fishing:bubble", { pos = { bx + math.cos(way.a) * d, by + 0.05, bz + math.sin(way.a) * d },
            amount = 3, spread = { 0.12, 0.02, 0.12 } })
    end,
    -- what bites leaps out of the water towards you (thrown here, so it arrives like any dropped item)
    loot = function(player, bobber)
        local bx, by, bz = bobber.pos[1], bobber.pos[2], bobber.pos[3]
        local info = engine.get_player_info(player)
        if not info then return {} end
        local dx, dz = bx - info.x, bz - info.z
        local far = math.max(0.1, math.sqrt(dx * dx + dz * dz))
        dx, dz = dx / far, dz / far
        local power = rods[player] or { 0, 0 }
        local item, count, meta, kind = catch(power[1], power[2], open_water(bx, by, bz))
        if meta ~= "" then item = item .. "|" .. meta end
        -- (it lands at your side of the line, however far out the float was)
        local near = math.min(1.0, far)
        engine.drop_item(item, count, info.x + dx * near, info.y + 1.2, info.z + dz * near, -dx * 2, 2, -dz * 2, 0.3)
        if mcl.stat then mcl.stat(player, kind) end
        if kind == "fish_caught" and mcl.grant then mcl.grant(player, "husbandry/fishy_business") end     -- (1.13)
        return {}
    end,
    on_catch = function(player)
        mcl.tell(player, "caught")
    end,
})

function mcl.game_cmd.caught()
    mcl.ask_world("fished")
    if not engine.is_creative() then tools.wear(hotbar.get_active_slot(), 1) end
end

local told, again = "", 0
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not mcl.playing() or (engine.is_server and engine.is_server()) then told = "" return end
    local slot = hotbar.get_active_slot()
    local power = "0 0"
    if tostring((hotbar.get_slot(slot))) == "fishing_rod" then
        local on = enchantments.read(hotbar.get_slot_meta(slot) or "")
        power = (on.lure or 0) .. " " .. ((on.luck_of_the_sea or 0) + (effects.has(nil, "mcl:luck") or 0))   -- (1.9: Luck)
    end
    again = again - (dt or 0)
    if power ~= told or again <= 0 then
        told, again = power, 3
        local lure, luck = power:match("(%d+) (%d+)")
        mcl.ask_world("rod_power", tonumber(lure), tonumber(luck))
    end
end

-- Trading (1.14). A villager's trade comes from the job site it has claimed. It has five levels, from novice to master:
-- trading gives it experience, and each new level adds two offers. Using an offer up raises what it asks next time;
-- at its job site it restocks, up to twice a day. The world keeps the offers; your own game shows them and moves your
-- items.
local random, floor, min, max = math.random, math.floor, math.min, math.max
local json = require("json")

--   { "buy", item, n, xp [, max] }                  n of it for one emerald
--   { "sell", item, price, count, xp [, max] }      price emeralds for count of it
--   { "ench", item, price, xp }                     the same, enchanted
--   { "swap", item, n, price, out, count, xp }      n of it and price emeralds for count of something else
--   { "book", xp }                                  a book and emeralds for an enchanted book
--   { "explorer", kind, price, xp }                 emeralds and a compass for a map to it
local COAL = { "buy", "coal", 15, 2 }
local IRON = { "buy", "iron_ingot", 4, 10, 12 }
local DIAMOND = { "buy", "diamond", 1, 20, 12 }
local function wools(prefix, price, count, xp)
    local out = {}
    for _, c in ipairs({ "white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray", "light_gray", "cyan",
                         "purple", "blue", "brown", "green", "red", "black" }) do
        out[#out + 1] = { "sell", (prefix == "bed_" and c == "red") and "bed" or (prefix .. c), price, count, xp }
    end
    return out
end
local function joined(...)
    local out = {}
    for _, list in ipairs({ ... }) do
        if type(list[1]) == "table" then for _, e in ipairs(list) do out[#out + 1] = e end
        else out[#out + 1] = list end
    end
    return out
end
local TIERS = {
    armorer = {
        { COAL, { "sell", "iron_leggings", 7, 1, 1 }, { "sell", "iron_boots", 4, 1, 1 }, { "sell", "iron_helmet", 5, 1, 1 },
          { "sell", "iron_chestplate", 9, 1, 1 } },
        { IRON, { "sell", "bell", 36, 1, 5 }, { "sell", "chainmail_boots", 1, 1, 5 }, { "sell", "chainmail_leggings", 3, 1, 5 } },
        { { "buy", "lava_bucket", 1, 20 }, DIAMOND, { "sell", "chainmail_helmet", 1, 1, 10 },
          { "sell", "chainmail_chestplate", 4, 1, 10 }, { "sell", "shield", 5, 1, 10 } },
        { { "ench", "diamond_leggings", 19, 15 }, { "ench", "diamond_boots", 13, 15 } },
        { { "ench", "diamond_helmet", 13, 30 }, { "ench", "diamond_chestplate", 21, 30 } },
    },
    butcher = {
        { { "buy", "chicken", 14, 2 }, { "buy", "porkchop", 7, 2 }, { "buy", "rabbit", 4, 2 }, { "sell", "rabbit_stew", 1, 1, 1 } },
        { COAL, { "sell", "cooked_porkchop", 1, 5, 5 }, { "sell", "cooked_chicken", 1, 8, 5 } },
        { { "buy", "mutton", 7, 20 }, { "buy", "beef", 10, 20 } },
        { { "buy", "dried_kelp_block", 10, 30 } },
        { { "buy", "sweet_berries", 10, 30 } },
    },
    cartographer = {
        { { "buy", "paper", 24, 2 }, { "sell", "map_empty", 7, 1, 1 } },
        { { "buy", "glass_pane", 11, 10 }, { "explorer", "monument", 13, 5 } },
        { { "buy", "compass", 1, 20 }, { "explorer", "mansion", 14, 10 } },
        { { "sell", "item_frame_item", 7, 1, 15 }, { "sell", "banner_white", 3, 1, 15 }, { "sell", "banner_blue", 3, 1, 15 },
          { "sell", "banner_red", 3, 1, 15 } },
        { { "sell", "globe_banner_pattern", 8, 1, 30 } },
    },
    cleric = {
        { { "buy", "rotten_flesh", 32, 2 }, { "sell", "redstone", 1, 2, 1 } },
        { { "buy", "gold_ingot", 3, 10, 12 }, { "sell", "lapis_lazuli", 1, 1, 5 } },
        { { "buy", "rabbit_foot", 2, 20 }, { "sell", "glowstone", 4, 1, 10 } },
        { { "buy", "scute", 4, 30 }, { "buy", "glass_bottle", 9, 30 }, { "sell", "ender_pearl", 5, 1, 15 } },
        { { "buy", "nether_wart", 22, 30 }, { "sell", "experience_bottle", 3, 1, 30 } },
    },
    farmer = {
        { { "buy", "wheat", 20, 2 }, { "buy", "potato", 26, 2 }, { "buy", "carrot", 22, 2 }, { "buy", "beetroot", 15, 2 },
          { "sell", "bread", 1, 6, 1 } },
        { { "buy", "pumpkin", 6, 10, 12 }, { "sell", "pumpkin_pie", 1, 4, 5 }, { "sell", "apple", 1, 4, 5 } },
        { { "sell", "cookie", 3, 18, 10 }, { "buy", "melon", 4, 20, 12 } },
        { { "sell", "cake", 1, 1, 15 }, { "sell", "suspicious_stew_poppy", 1, 1, 15 },
          { "sell", "suspicious_stew_dandelion", 1, 1, 15 }, { "sell", "suspicious_stew_azure_bluet", 1, 1, 15 } },
        { { "sell", "golden_carrot", 3, 3, 30 }, { "sell", "glistering_melon", 4, 3, 30 } },
    },
    fisherman = {
        { { "buy", "string", 20, 2 }, { "buy", "coal", 10, 2 }, { "swap", "fish", 6, 1, "cooked_fish", 6, 1 },
          { "sell", "cod_bucket", 3, 1, 1 } },
        { { "buy", "fish", 15, 10 }, { "swap", "salmon", 6, 1, "cooked_salmon", 6, 5 }, { "sell", "campfire", 2, 1, 5 } },
        { { "buy", "salmon", 13, 20 }, { "ench", "fishing_rod", 3, 10 } },
        { { "buy", "clownfish", 6, 30 } },
        { { "buy", "pufferfish", 4, 30 }, { "buy", "boat", 1, 30 } },
    },
    fletcher = {
        { { "buy", "stick", 32, 2 }, { "sell", "arrow", 1, 16, 1 }, { "swap", "gravel", 10, 1, "flint", 10, 1 } },
        { { "buy", "flint", 26, 10 }, { "sell", "bow", 2, 1, 5 } },
        { { "buy", "string", 14, 20 }, { "sell", "crossbow", 3, 1, 10 } },
        { { "buy", "feather", 24, 30 }, { "ench", "bow", 2, 15 } },
        { { "buy", "tripwire_hook", 8, 30 }, { "ench", "crossbow", 3, 15 } },
    },
    leatherworker = {
        { { "buy", "leather", 6, 2 }, { "sell", "leather_leggings", 3, 1, 1 }, { "sell", "leather_chestplate", 7, 1, 1 } },
        { { "buy", "flint", 26, 10 }, { "sell", "leather_helmet", 5, 1, 5 }, { "sell", "leather_boots", 4, 1, 5 } },
        { { "buy", "rabbit_hide", 9, 20 }, { "sell", "leather_chestplate", 7, 1, 10 } },
        { { "buy", "scute", 4, 30 }, { "sell", "leather_horse_armor", 6, 1, 15 } },
        { { "sell", "saddle", 6, 1, 30 }, { "sell", "leather_helmet", 5, 1, 30 } },
    },
    librarian = {
        { { "buy", "paper", 24, 2 }, { "sell", "bookshelf", 9, 1, 1 }, { "book", 1 } },
        { { "buy", "book", 4, 10, 12 }, { "sell", "lantern", 1, 1, 5 }, { "book", 5 } },
        { { "buy", "ink_sac", 5, 20 }, { "sell", "glass", 1, 4, 10 }, { "book", 10 } },
        { { "buy", "writable_book", 2, 30 }, { "sell", "clock", 5, 1, 15 }, { "sell", "compass", 4, 1, 15 }, { "book", 15 } },
        { { "sell", "name_tag", 20, 1, 30 } },
    },
    mason = {
        { { "buy", "clay_ball", 10, 2 }, { "sell", "brick_item", 1, 10, 1 } },
        { { "buy", "stone", 20, 10 }, { "sell", "chiseled_stone_bricks", 1, 4, 5 } },
        { { "buy", "granite", 16, 20 }, { "buy", "andesite", 16, 20 }, { "buy", "diorite", 16, 20 },
          { "sell", "polished_andesite", 1, 4, 10 }, { "sell", "polished_diorite", 1, 4, 10 }, { "sell", "polished_granite", 1, 4, 10 } },
        { { "buy", "quartz", 12, 30 }, { "sell", "stained_clay_orange", 1, 1, 15 },
          { "sell", "stained_clay_cyan", 1, 1, 15 }, { "sell", "glazed_terracotta_white", 1, 1, 15 },
          { "sell", "glazed_terracotta_blue", 1, 1, 15 } },
        { { "sell", "quartz_pillar", 1, 1, 30 }, { "sell", "quartz_block", 1, 1, 30 } },
    },
    shepherd = {
        { { "buy", "wool_white", 18, 2 }, { "buy", "wool_black", 18, 2 }, { "buy", "wool_brown", 18, 2 }, { "buy", "wool_gray", 18, 2 },
          { "sell", "shears", 2, 1, 1 } },
        joined({ "buy", "white_dye", 12, 10 }, { "buy", "gray_dye", 12, 10 }, { "buy", "black_dye", 12, 10 },
               { "buy", "light_blue_dye", 12, 10 }, { "buy", "lime_dye", 12, 10 }, wools("wool_", 1, 1, 5), wools("carpet_", 1, 4, 5)),
        joined({ "buy", "yellow_dye", 12, 20 }, { "buy", "light_gray_dye", 12, 20 }, { "buy", "orange_dye", 12, 20 },
               { "buy", "red_dye", 12, 20 }, { "buy", "pink_dye", 12, 20 }, wools("bed_", 3, 1, 10)),
        joined({ "buy", "brown_dye", 12, 30 }, { "buy", "purple_dye", 12, 30 }, { "buy", "blue_dye", 12, 30 },
               { "buy", "green_dye", 12, 30 }, { "buy", "magenta_dye", 12, 30 }, { "buy", "cyan_dye", 12, 30 }, wools("banner_", 3, 1, 15)),
        { { "sell", "painting", 2, 3, 30 } },
    },
    toolsmith = {
        { COAL, { "sell", "stone_axe", 1, 1, 1 }, { "sell", "stone_shovel", 1, 1, 1 }, { "sell", "stone_pickaxe", 1, 1, 1 },
          { "sell", "stone_hoe", 1, 1, 1 } },
        { IRON, { "sell", "bell", 36, 1, 5 } },
        { { "buy", "flint", 30, 20 }, { "ench", "iron_axe", 1, 10 }, { "ench", "iron_shovel", 2, 10 },
          { "ench", "iron_pickaxe", 3, 10 }, { "sell", "diamond_hoe", 4, 1, 10 } },
        { DIAMOND, { "ench", "diamond_axe", 12, 15 }, { "ench", "diamond_shovel", 5, 15 } },
        { { "ench", "diamond_pickaxe", 13, 30 } },
    },
    weaponsmith = {
        { COAL, { "sell", "iron_axe", 3, 1, 1 }, { "ench", "iron_sword", 2, 1 } },
        { IRON, { "sell", "bell", 36, 1, 5 } },
        { { "buy", "flint", 24, 20 } },
        { DIAMOND, { "ench", "diamond_axe", 12, 15 } },
        { { "ench", "diamond_sword", 8, 30 } },
    },
}
local XP = { 10, 70, 150, 250 }                  -- experience for levels 2 to 5
local LEVELS = { "Novice", "Apprentice", "Journeyman", "Expert", "Master" }
-- what a village's houses were once said to hold, and the trade it now means
local OLD = { farmer = "farmer", librarian = "librarian", priest = "cleric", smith = "toolsmith", butcher = "butcher" }

local function exists(name) return (engine.get_block_id(name) or 0) ~= 0 end
local GEAR = { helmet = true, chestplate = true, leggings = true, boots = true, sword = true, axe = true, pickaxe = true,
               shovel = true, hoe = true, bow = true, crossbow = true, rod = true, shield = true }

local from                                  -- where the villager whose offers are being made stands
local function make(e)
    local kind, item = e[1], e[2]
    if kind == "explorer" then
        if not (from and mcl.make_explorer_map) then return end
        local map, meta = mcl.make_explorer_map(item, from[1], from[3])
        if not map then return end
        return { a = "emerald", an = e[3], b = "compass", bn = 1, o = map, on = 1, meta = meta, xp = e[4], max = 12 }
    end
    if kind == "buy" then return { a = item, an = e[3], o = "emerald", on = 1, xp = e[4], max = e[5] or 16 } end
    if kind == "sell" then
        return { a = "emerald", an = e[3], o = item, on = e[4], xp = e[5], max = e[6] or (GEAR[item:match("[^_]+$")] and 3 or 12) }
    end
    if kind == "ench" then
        local extra = random(5, 19)
        return { a = "emerald", an = min(64, e[3] + extra), o = item, on = 1, xp = e[4], max = 3,
                 meta = mcl.roll_enchants(item, extra, random(1, 1000000)) }
    end
    if kind == "swap" then return { a = item, an = e[3], b = "emerald", bn = e[4], o = e[5], on = e[6], xp = e[7], max = 16 } end
    if kind == "book" and mcl.random_book_meta then          -- (more emeralds the stronger it is)
        local meta, what, level = mcl.random_book_meta()
        local twice = (what.name == "mending" or what.name == "frost_walker" or what.name:find("_curse$")) and 2 or 1
        return { a = "emerald", an = min(64, random(2 + 3 * level, 6 + 13 * level) * twice), b = "book", bn = 1,
                 o = "enchanted_book", on = 1, meta = meta, xp = item, max = 12 }
    end
end

-- two more offers, for a level reached
local function add_tier(career, tier, offers)
    local pool, order = TIERS[career] and TIERS[career][tier] or {}, {}
    for i = 1, #pool do table.insert(order, random(1, i), i) end
    local added = 0
    for _, i in ipairs(order) do
        if added >= 2 then break end
        local o = make(pool[i])
        if o and exists(o.a) and exists(o.o) and (not o.b or exists(o.b)) then
            o.id, o.tier, o.uses, o.demand = tier .. ":" .. i .. ":" .. o.o .. ":" .. o.a, tier, 0, 0
            offers[#offers + 1] = o
            added = added + 1
        end
    end
end

-- (1.14) what a wandering trader carries: five everyday things and one rarer one, paid for in emeralds
local COMMON = {
    { "sea_pickle", 2, 1, 5 }, { "slime_ball", 4, 1, 5 }, { "glowstone", 2, 1, 5 }, { "nautilus_shell", 5, 1, 5 },
    { "fern", 1, 1, 12 }, { "reeds", 1, 1, 8 }, { "sugar_cane", 1, 1, 8 }, { "pumpkin", 1, 1, 4 }, { "kelp", 3, 1, 12 },
    { "cactus", 3, 1, 8 }, { "dandelion", 1, 1, 12 }, { "poppy", 1, 1, 12 }, { "blue_orchid", 1, 1, 8 }, { "allium", 1, 1, 12 },
    { "azure_bluet", 1, 1, 12 }, { "red_tulip", 1, 1, 12 }, { "orange_tulip", 1, 1, 12 }, { "white_tulip", 1, 1, 12 },
    { "pink_tulip", 1, 1, 12 }, { "oxeye_daisy", 1, 1, 12 }, { "cornflower", 1, 1, 12 }, { "lily_of_the_valley", 1, 1, 7 },
    { "wheat_seeds", 1, 1, 12 }, { "beetroot_seeds", 1, 1, 12 }, { "pumpkin_seeds", 1, 1, 12 }, { "melon_seeds", 1, 1, 12 },
    { "sapling", 5, 1, 8 }, { "spruce_sapling", 5, 1, 8 }, { "birch_sapling", 5, 1, 8 }, { "jungle_sapling", 5, 1, 8 },
    { "acacia_sapling", 5, 1, 8 }, { "dark_oak_sapling", 5, 1, 8 }, { "red_dye", 1, 3, 12 }, { "white_dye", 1, 3, 12 },
    { "blue_dye", 1, 3, 12 }, { "yellow_dye", 1, 3, 12 }, { "green_dye", 1, 3, 12 }, { "black_dye", 1, 3, 12 },
    { "tube_coral_block", 3, 1, 8 }, { "brain_coral_block", 3, 1, 8 }, { "bubble_coral_block", 3, 1, 8 },
    { "fire_coral_block", 3, 1, 8 }, { "horn_coral_block", 3, 1, 8 }, { "vine", 1, 1, 12 }, { "mushroom_brown", 1, 1, 12 },
    { "mushroom_red", 1, 1, 12 }, { "lily_pad", 1, 2, 5 }, { "sand", 1, 8, 8 }, { "red_sand", 1, 4, 6 },
}
local RARE = {
    { "tropical_fish_bucket", 5, 1, 4 }, { "pufferfish_bucket", 5, 1, 4 }, { "packed_ice", 3, 1, 6 },
    { "blue_ice", 6, 1, 6 }, { "gunpowder", 1, 1, 8 }, { "podzol", 3, 3, 6 },
}
local function wares()
    local out = {}
    local function pick(pool, count)
        local left = {}
        for _, e in ipairs(pool) do if exists(e[1]) then left[#left + 1] = e end end
        for _ = 1, count do
            if #left == 0 then return end
            local e = table.remove(left, random(#left))
            out[#out + 1] = { a = "emerald", an = e[2], o = e[1], on = e[3], xp = 1, max = e[4], id = "w" .. e[1], tier = 1,
                              uses = 0, demand = 0 }
        end
    end
    pick(COMMON, 5)
    pick(RARE, 1)
    return out
end

local function offers_of(villager)
    local d = villager.data
    from = { villager:get_pos() }
    if type(d.offers) == "string" then d.offers = json.decode(d.offers) end
    if d.wanderer then
        if type(d.offers) ~= "table" then d.offers = wares() end
        return d.offers
    end
    if d.career and not TIERS[d.career] then d.career = nil end
    if not d.career then d.career = OLD[d.job or ""] end
    if not d.career then return {} end
    d.level, d.xp = d.level or 1, d.xp or 0
    if type(d.offers) ~= "table" or #d.offers == 0 or not (d.offers[1] and d.offers[1].xp) then   -- (new, or from before 1.14)
        d.offers = {}
        for t = 1, d.level do add_tier(d.career, t, d.offers) end
    end
    return d.offers
end
mcl.villager_offers = offers_of

-- what each offer asks of this player: dearer the more it has been wanted, cheaper for one the village thinks well of
local function priced(villager, who)
    local x, _, z = villager:get_pos()
    local rep = 0
    if mcl.village_at and mcl.reputation then
        local key = mcl.village_at(x, z)
        if key then rep = mcl.reputation(key, who) end
    end
    local hero = mcl.hero_level and mcl.hero_level(who) or 0
    local out = {}
    for i, o in ipairs(offers_of(villager)) do
        local c = {}
        for k, v in pairs(o) do c[k] = v end
        local mult = (GEAR[o.o:match("[^_]+$")] or o.meta) and 0.2 or 0.05
        local price = o.an + floor(o.an * mult * max(0, o.demand or 0)) - floor(rep * mult * 2)
        if hero > 0 then price = price - max(1, floor(o.an * (0.3 + 0.0625 * (hero - 1)))) end
        c.an = max(1, min(64, price))
        c.base = o.an
        out[i] = c
    end
    return out
end

-- ---- where the world runs ----
local trading = {}          -- player -> { v = villager }

local function payload(who, v)
    local d = v.data
    local offers = priced(v, who)
    local lv = d.level or 1
    if d.wanderer then return json.encode({ job = "wandering_trader", level = 0, xp = 0, low = 0, offers = offers }) end
    return json.encode({ job = d.career, level = lv, xp = d.xp or 0, low = XP[lv - 1] or 0, high = XP[lv], offers = offers })
end
local function send(who)
    local t = trading[who]
    if t then mcl.tell(who, "trade", payload(who, t.v)) end
end

-- a level reached: two new offers, sparks, and a little healing
local function level_up(v)
    local d = v.data
    if d.wanderer then return end
    local offers = offers_of(v)
    local grew = false
    while d.level < 5 and d.xp >= XP[d.level] do
        d.level = d.level + 1
        from = { v:get_pos() }
        add_tier(d.career, d.level, offers)
        grew = true
    end
    if grew then
        local x, y, z = v:get_pos()
        mcl.tell_all("trade_sparks", x, y + 1.6, z)
        if v.set_health then v:set_health(20) end
        v.redress = true
    end
end

local function stop(who)
    local t = trading[who]
    if not t then return end
    trading[who] = nil
    if t.v.trading == who then t.v.trading = nil end
    if t.v:is_alive() then level_up(t.v) end
end

function mcl.trade_with(villager, player)
    local who = (player and player ~= "") and player or engine.get_player_name()
    if villager.trading and villager.trading ~= who and trading[villager.trading] then return end   -- busy
    stop(who)
    local offers = offers_of(villager)
    if #offers == 0 then return end                             -- (no trade: unemployed, or a nitwit)
    villager.trading = who
    trading[who] = { v = villager }
    mcl.tell(who, "trade_open", payload(who, villager))
end

-- at its job site it restocks: what was asked for much grows dearer, what was left alone cheaper
function mcl.restock(v)
    local d = v.data
    if type(d.offers) ~= "table" then return false end
    local used = false
    for _, o in ipairs(d.offers) do used = used or (o.uses or 0) > 0 end
    if not used then return false end
    for _, o in ipairs(d.offers) do
        o.demand = max(0, (o.demand or 0) + (o.uses or 0) - ((o.max or 12) - (o.uses or 0)))
        o.uses = 0
    end
    if v.trading then send(v.trading) end
    return true
end

function mcl.world_cmd.trade_close(who) stop(who) end

function mcl.world_cmd.traded(who, id)
    local t = trading[who]
    if not t or not t.v:is_alive() then return end
    local offers = offers_of(t.v)
    for _, o in ipairs(offers) do
        if o.id == id and o.uses < o.max then
            o.uses = o.uses + 1
            local yes = mcl.mob_sound_names("villager", "idle")
            if #yes > 0 then mcl.sound(yes[math.random(#yes)], { t.v:get_pos() }, 0.8) end
            local d = t.v.data
            local x, y, z = t.v:get_pos()
            d.xp = (d.xp or 0) + (o.xp or 1)
            local willing = not d.willing and random(5) == 1
            if willing then d.willing = true; mcl.tell_all("hearts", x, y + 2.2, z) end
            if experience and experience.drop then experience.drop(x, y + 0.8, z, random(3, 6) + (willing and 5 or 0)) end
            if mcl.stat then mcl.stat(who, "traded") end
            if mcl.change_reputation and o.uses == 1 and not d.wanderer then mcl.change_reputation(x, z, who, 1) end
            send(who)
            return
        end
    end
end

local since = 0
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not (mcl.playing() and mcl.authority()) then return end
    since = since + (dt or 0)
    if since < 0.3 then return end
    since = 0
    for who, t in pairs(trading) do
        local gone = not t.v:is_alive()
        if not gone then
            local x, y, z = t.v:get_pos()
            gone = not x or not mcl.near(who, x, y + 1, z, 8)
        end
        if gone then stop(who); mcl.tell(who, "trade_gone") end
    end
end
local previous_leave = on_player_leave
function on_player_leave(name, ...)
    stop(name)
    if previous_leave then return previous_leave(name, ...) end
end

-- ---- your own screen ----
local T          -- { job, level, xp, low, high, offers, at = which one is chosen, top = first row shown }
local ROWS = 7
local function title_of(job) return job and (job:gsub("^%l", string.upper)) or "Villager" end

local function takes(name, want)
    if name == want then return true end
    if want == "coal" then return name == "charcoal" end
    return false
end

-- which squares pay for this offer: { square -> how many }, or nil
local function pays(o)
    local function has(i, want, n)
        local s = mcl.window_grid(i)
        return s and takes(s.name, want) and s.count >= n
    end
    if o.uses >= o.max then return nil end
    for _, order in ipairs({ { 1, 2 }, { 2, 1 } }) do
        local i, j = order[1], order[2]
        if has(i, o.a, o.an) then
            if not o.b then return { [i] = o.an } end
            if has(j, o.b, o.bn) then return { [i] = o.an, [j] = o.bn } end
        end
    end
end

local function current()
    if not T then return nil end
    local o = T.offers[T.at]
    if o and pays(o) then return o end
    for i, other in ipairs(T.offers) do
        if pays(other) then T.at = i return other end
    end
end

local function icon(name, count, meta, x, y, k)
    ui.draw_block_icon(name, x, y, 16 * k, meta or "")
    if count > 1 then
        local scale = 7 * k / math.max(0.01, ui.text_height(1))
        local text = tostring(count)
        local tx = x + 17 * k - ui.text_width(text, scale)
        ui.draw_text(text, tx + k, y + 17 * k, scale, 0.1, 0.1, 0.1, 1)
        ui.draw_text(text, tx, y + 16 * k, scale, 1, 1, 1, 1)
    end
end

mcl.register_window("trade", {
    title = "", tx = 6, ty = 5, image = "mcl_gui_villager2.png", sheet = { 512, 256 },
    w = 276, h = 166, inv_x = 108, inv_y = 84,
    layout = function(add, player_slots, result_at, grid)
        add(136, 37, grid(1))
        add(162, 37, grid(2))
        result_at(220, 38)
    end,
    result = function()
        local o = current()
        if o then return o.o, o.on, o.meta or "" end
    end,
    consume = function()
        local o = current()
        if not o then return end
        for i, n in pairs(pays(o)) do
            local s = mcl.window_grid(i)
            mcl.set_window_grid(i, s.count > n and { name = s.name, count = s.count - n, meta = s.meta } or nil)
        end
        o.uses = o.uses + 1
        mcl.ask_world("traded", o.id)
        if mcl.stat then mcl.stat(nil, "traded") end
    end,
    draw = function(x0, y0, k)
        if not T then return end
        local mx, my = ui.get_mouse()
        local tip
        local function text(s, x, y, size, c)
            ui.draw_text(s, x0 + x * k, y0 + y * k, k * size, c or 0.92, c or 0.9, c or 0.86)
        end
        local function show(name, count, meta, x, y)
            icon(name, count, meta, x0 + x * k, y0 + y * k, k)
            if mx >= x0 + x * k and mx < x0 + (x + 16) * k and my >= y0 + y * k and my < y0 + (y + 16) * k then
                tip = engine.get_block_description(name)
            end
        end
        text("Trades", 36, 13, 0.45)
        local head = T.level == 0 and "Wandering Trader" or (title_of(T.job) .. " - " .. (LEVELS[T.level] or ""))
        text(head, 188 - ui.text_width(head, k * 0.45) / k / 2, 13, 0.45)
        text("Inventory", 108, 80, 0.45)
        -- how far to its next level
        if T.level > 0 then ui.draw_rect(x0 + 137 * k, y0 + 18 * k, 102 * k, 4 * k, 0.12, 0.1, 0.1, 1)
        local part = T.high and max(0, min(1, (T.xp - T.low) / math.max(1, T.high - T.low))) or 1
        ui.draw_rect(x0 + 137 * k, y0 + 18 * k, 102 * part * k, 4 * k, 0.45, 0.85, 0.2, 1) end
        for row = 1, ROWS do
            local i = T.top + row - 1
            local o = T.offers[i]
            if not o then break end
            local y = 18 + (row - 1) * 20
            local shade = i == T.at and 0.55 or 0.32
            ui.draw_rect(x0 + 6 * k, y0 + y * k, 87 * k, 19 * k, shade, shade * 0.95, shade * 0.9, 1)
            show(o.a, o.an, "", 9, y + 1)
            if o.b then show(o.b, o.bn, "", 33, y + 1) end
            if o.uses >= o.max then ui.draw_text("x", x0 + 56 * k, y0 + (y + 13) * k, k * 0.55, 0.9, 0.25, 0.2)
            else ui.draw_text(">", x0 + 56 * k, y0 + (y + 13) * k, k * 0.55, 0.9, 0.9, 0.9) end
            show(o.o, o.on, o.meta or "", 70, y + 1)
        end
        if T.top > 1 then text("^", 95, 27, 0.55) end
        if T.top + ROWS <= #T.offers then text("v", 95, 155, 0.55) end
        local o = T.offers[T.at]
        if o then                                              -- what the chosen one wants and gives
            if o.uses >= o.max then text("Sold out", 184, 66, 0.4, 0.7)
            elseif o.base and o.an ~= o.base then text("usually " .. o.base, 136, 33, 0.35, 0.75) end
        end
        if tip then
            local scale = k * 0.45
            local w = ui.text_width(tip, scale)
            ui.draw_rect(mx + 6 * k, my - 10 * k, w + 6 * k, 12 * k, 0.08, 0.03, 0.12, 0.94)
            ui.draw_text(tip, mx + 9 * k, my - 2 * k, scale, 1, 1, 1)
        end
    end,
    click = function(mx, my, x0, y0, k)
        if not T then return false end
        local x, y = (mx - x0) / k, (my - y0) / k
        if x >= 93 and x < 104 then
            if y >= 18 and y < 40 then T.top = max(1, T.top - 1) return true end
            if y >= 140 and y < 162 then T.top = min(max(1, #T.offers - ROWS + 1), T.top + 1) return true end
        end
        if x >= 6 and x < 93 and y >= 18 and y < 18 + ROWS * 20 then
            local i = T.top + floor((y - 18) / 20)
            if T.offers[i] then T.at = i end
            return true
        end
        return false
    end,
    closed = function() T = nil; mcl.ask_world("trade_close") end,
})

function mcl.game_cmd.trade_open(data)
    local d = json.decode(data)
    if not d then return end
    mcl.open_window("trade")
    if mcl.window_open("trade") then d.at, d.top = 1, 1 T = d end
end
function mcl.game_cmd.trade(data)
    local d = json.decode(data)
    if not d or not T then return end
    d.at, d.top = max(1, min(T.at, #d.offers)), T.top
    T = d
end
function mcl.game_cmd.trade_gone() if mcl.window_open("trade") then mcl.close_screen() end end

function mcl.game_cmd.trade_sparks(x, y, z)
    if particles and particles.spawn then
        for _ = 1, 14 do
            particles.spawn({ pos = { x + random() - 0.5, y + random() * 0.6 - 0.3, z + random() - 0.5 },
                velocity = { 0, 0.3 + random() * 0.3, 0 }, gravity = 0, life = 1.0 + random(), size = 0.09,
                texture = "mcl_portal_particle_" .. random(4) .. ".png", glow = true, color = { 0.75, 0.3, 0.9 } })
        end
    end
end

-- ---- (1.14) the wandering trader, and the two llamas that come with them ----
local STAY = 2400                                   -- forty minutes
local function threat(self)
    local x, y, z = self:get_pos()
    for _, kind in ipairs({ "mcl:zombie", "mcl:husk", "mcl:drowned", "mcl:zombie_villager", "mcl:vindicator", "mcl:evoker",
                            "mcl:vex", "mcl:illusioner", "mcl:pillager", "mcl:ravager" }) do
        local e = entities.in_radius(x, y, z, 8, kind)[1]
        if e then return e end
    end
end
local function leave(self)
    for _, o in ipairs(entities.in_radius(0, 0, 0, 1e7, "mcl:llama")) do
        if o.data.trader == self.data.tag and not o.data.tame then o:remove() end
    end
    self:remove()
end
-- a trader's llama keeps by the trader
function mcl.follow_trader(llama)
    local x, y, z = llama:get_pos()
    local boss = llama.boss
    if not boss or not boss:is_alive() then
        boss = entities.in_radius(x, y, z, 24, "mcl:wandering_trader")[1]
        llama.boss = boss
        if boss and llama.data.trader == true then llama.data.trader = boss.data.tag or true end
    end
    if not boss then return false end
    local bx, by, bz = boss:get_pos()
    if llama:distance_to(bx, by, bz) > 5 and llama:path_state() ~= "following" then llama:go_to(bx, by, bz, 2) return true end
    return llama:path_state() == "following"
end

-- (1.14) at dusk it drinks a potion and fades from sight; come morning it drinks milk and is seen again
local DRINK = 1.6
local function dark() local t = sky.get_time() return t < 0.5 or t >= 0.98 end
local function unseen(self, hidden)
    self:set_model("", hidden and "mcl_invisible_trader.png" or "mcl_wandering_trader.png")
end
local function drinking(self, dt)
    local d = self.data
    if self.sip then
        self.sip = self.sip - dt
        if self.sip > 0 then return true end
        self.sip = nil
        d.hidden = self.drink == "potion_invisibility" or nil
        unseen(self, d.hidden)
        self:set_held_item("")
        self.drink = nil
        return false
    end
    if (dark() and not d.hidden) or (not dark() and d.hidden) then
        self.drink = dark() and "potion_invisibility" or "milk_bucket"
        self.sip = DRINK
        self:set_held_item(self.drink)
        local x, y, z = self:get_pos()
        mcl.sound("mcl_potions_drinking", { x, y + 1.6, z }, 0.7)
        return true
    end
    return false
end

entities.register("mcl:wandering_trader", {
    hitbox = { 0.6, 1.95 }, health = 20, model = "villager.geo.json", texture = "mcl_wandering_trader.png",
    animations = "villager.animation.json", step_height = 1.0, max_drop = 3,
    on_spawn = function(self, data)
        local d = self.data
        for k, v in pairs(type(data) == "table" and data or {}) do if d[k] == nil then d[k] = v end end
        d.wanderer = true
        d.tag = d.tag or ("t" .. random(1, 1000000000))
        d.left = d.left or STAY
        self:set_persistent(true)
        if d.hidden then unseen(self, true) end
    end,
    on_step = function(self, dt)
        local d = self.data
        d.left = (d.left or STAY) - dt
        if d.left <= 0 and not self.trading then leave(self) return end
        if self.trading then self:stop() return end
        if mcl.landed then mcl.landed(self) end
        if drinking(self, dt) then self:stop() self:set_animation("idle") return end
        self.look_in = (self.look_in or 0) - dt
        if self.look_in <= 0 then self.look_in = 0.7 self.threat = threat(self) end
        if self.threat and self.threat:is_alive() then
            local x, y, z = self:get_pos()
            local ex, _, ez = self.threat:get_pos()
            if self:path_state() ~= "following" then self:go_to(x + (x - ex), y, z + (z - ez), 3.5) end
        else
            self.wait = (self.wait or 0) - dt
            if self.wait <= 0 then self.wait = 4 + random() * 7 self:wander(8, 1.1) end
        end
        local vx, _, vz = self:get_velocity()
        self:set_animation((vx * vx + vz * vz) > 0.09 and "walk" or "idle", 1)
    end,
    on_right_click = function(self, player)
        mcl.trade_with(self, player)
        return true
    end,
    on_punch = function(self, who)
        if mcl.hurt_by then mcl.hurt_by(self, who) end
        self.threat = type(who) ~= "string" and who or nil
        self:wander(10, 3.5)
    end,
    on_death = function(self)
        local x, y, z = self:get_pos()
        if self.drink and random() < 0.085 then engine.drop_item(self.drink, 1, x, y + 0.8, z) end
        local yes = mcl.mob_sound_names("villager", "death")
        if #yes > 0 then mcl.sound(yes[random(#yes)], { x, y + 1, z }, 0.8) end
    end,
})
mcl.summonable.wandering_trader = 1

-- now and then one comes by, with their llamas
local function arrive()
    if engine.get_shared("gamerule.doTraderSpawning") == "false" then return true end
    if #entities.in_radius(0, 0, 0, 1e7, "mcl:wandering_trader") > 0 then return true end
    local players = entities.get_players()
    local p = players[random(math.max(1, #players))]
    if not p then return false end
    for _ = 1, 12 do
        local a, far = random() * 6.28, 12 + random() * 24
        local x, z = floor(p.x + math.cos(a) * far), floor(p.z + math.sin(a) * far)
        for y = floor(p.y) + 12, floor(p.y) - 8, -1 do
            local under = engine.get_block_name(x, y - 1, z)
            if (under == "grass" or under == "sand" or under == "snow_block" or under == "podzol")
               and engine.get_block_name(x, y, z) == "air" and engine.get_block_name(x, y + 1, z) == "air" then
                local t = entities.spawn("mcl:wandering_trader", x + 0.5, y, z + 0.5)
                for i = 1, 2 do
                    entities.spawn("mcl:llama", x + 0.5 + (i - 1.5) * 2, y, z + 1.5, { trader = t and t.data.tag or true })
                end
                return true
            end
        end
    end
    return false
end
mcl.summon_trader = arrive
local next_visit, odds = 1200, 0.25
local before = on_update
function on_update(dt, ...)
    if before then before(dt, ...) end
    if not (mcl.playing() and mcl.authority()) then return end
    next_visit = next_visit - (dt or 0)
    if next_visit > 0 then return end
    next_visit = 1200
    if random() < odds and arrive() then odds = 0.25 else odds = min(0.75, odds + 0.25) end
end

-- 1.14: the crossbow (and Multishot, Quick Charge and Piercing), and suspicious stew.
local tex = function(n) return "mcl_" .. n .. ".png" end

-- ---- the crossbow: hold to load, click to fire ----
mcl.item("crossbow", "Crossbow", tex("crossbow"), { draw_images = { tex("crossbow_pulling_0"), tex("crossbow_pulling_1"), tex("crossbow_pulling_2") },
    draw_time = 1.25, hand_aim = mcl.bow_aim })
mcl.stack_size.crossbow = 1
ranged.register_crossbow("crossbow", { ammo = { "arrow" }, draw_time = 1.25, speed = 58, damage = 9, spread = 1,
    durability = 326, repair = "planks", sound_load = "mcl_made_crossbow_load", sound = "mcl_made_crossbow_shoot",
    on_shoot = function(player)
        if mcl.grant then mcl.grant(player ~= "" and player or engine.get_player_name(), "adventure/ol_betsy") end
    end })
mcl.shaped("crossbow", 1, { "sis", "ghg", " s " }, { s = "stick", i = "iron_ingot", g = "string", h = "tripwire_hook" })
if furnaces then furnaces.register_fuel("crossbow", 15) end

-- ---- suspicious stew: what it does depends on the flower that went in ----
local STEWS = {                                   -- flower = effect, seconds
    poppy = { "mcl:night_vision", 5 }, dandelion = { "mcl:saturation", 0.35 }, blue_orchid = { "mcl:saturation", 0.35 },
    allium = { "mcl:fire_resistance", 4 }, azure_bluet = { "mcl:blindness", 8 }, oxeye_daisy = { "base:regeneration", 8 },
    red_tulip = { "mcl:weakness", 9 }, orange_tulip = { "mcl:weakness", 9 }, white_tulip = { "mcl:weakness", 9 },
    pink_tulip = { "mcl:weakness", 9 }, cornflower = { "base:jump_boost", 6 }, lily_of_the_valley = { "base:poison", 12 },
    wither_rose = { "mcl:wither", 8 },
}
mcl.stews = STEWS                                 -- (brown mooshrooms use it)
local names = {}
for flower, e in pairs(STEWS) do
    local name = "suspicious_stew_" .. flower
    mcl.item(name, "Suspicious Stew", tex("suspicious_stew"))
    mcl.stack_size[name] = 1
    mcl.add_food(name, 6, 7.2, { always = true, leaves = "bowl",
        after = function() effects.apply(nil, e[1], { duration = e[2] }) end })
    mcl.shapeless(name, 1, { "bowl", "mushroom_brown", "mushroom_red", flower })
    names[#names + 1] = name
end
table.sort(names)
mcl.creative_add("Combat", { "crossbow" })
mcl.creative_add("Food & Drinks", names)

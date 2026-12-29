-- 1.12's advancements: five trees (Minecraft, Nether, The End, Adventure, Husbandry). The engine keeps them with the
-- world, shows the toasts and draws the screen; here is what they are and what earns each one. Where the world runs
-- it sees the deeds itself; a player's own game reports what only it can see (what is carried, where you stand).
local floor = math.floor
local function short(n) return (tostring(n):match("^([^|]+)") or ""):gsub("^.*:", "") end

-- ---------------------------------------------------------------------------
-- What there is
-- ---------------------------------------------------------------------------
local order, have = {}, {}          -- have: id -> items, any one of which earns it by being carried or worn
local function add(id, parent, icon, title, description, extra)
    extra = extra or {}
    id = "mcl:" .. id
    local criteria
    if extra.each then              -- one criterion for every name: the screen counts them off
        criteria = {}
        for _, n in ipairs(extra.each) do criteria[n] = { trigger = "never" } end
    end
    local xp = extra.xp
    advancements.register(id, { title = title, description = description, icon = icon, frame = extra.frame,
        parent = parent and ("mcl:" .. parent), criteria = criteria, hidden = extra.hidden,
        rewards = xp and { callback = function(player) mcl.tell(player, "adv_xp", xp) end } or nil })
    order[#order + 1] = id
    if extra.have then have[id] = extra.have end
end
function mcl.game_cmd.adv_xp(n) experience.add(engine.get_player_name(), tonumber(n) or 0) end

local function suit(m) return { m .. "_helmet", m .. "_chestplate", m .. "_leggings", m .. "_boots" } end
-- the 1.12 chimes
function mcl.game_cmd.adv_sound(challenge)
    local x, y, z = engine.get_player_position()
    if x then mcl.sound(challenge and "awards_challenge_complete" or "awards_ui_toast_in", { x, y + 1.4, z }, 0.8) end
end
advancements.on_grant(function(player, id, def)
    if id:find("^mcl:") and def.announce ~= false then mcl.tell(player, "adv_sound", def.frame == "challenge") end
end)

local function exists(list)         -- only what this game has
    local out = {}
    for _, n in ipairs(list) do if entities._defs["mcl:" .. n] then out[#out + 1] = n end end
    return out
end

local HOSTILE = exists({ "blaze", "cave_spider", "creeper", "elder_guardian", "ender_dragon", "enderman", "endermite",
    "evoker", "ghast", "guardian", "hoglin", "piglin", "zoglin", "husk", "magma_cube", "shulker", "silverfish", "skeleton", "slime", "spider", "stray",
    "drowned", "phantom", "pillager", "ravager", "vex", "vindicator", "witch", "wither_skeleton", "wither", "zombie", "zombie_pigman", "zombie_villager", "illusioner" })
local is_hostile = {}
for _, n in ipairs(HOSTILE) do is_hostile[n] = true end
function mcl.is_hostile(name) return is_hostile[tostring(name):match("^mcl:(.+)$")] == true end
local ALL_HOSTILE = {}
for _, n in ipairs(HOSTILE) do if n ~= "illusioner" then ALL_HOSTILE[#ALL_HOSTILE + 1] = n end end   -- (as 1.12 counts)
local BRED = exists({ "horse", "llama", "sheep", "cow", "mooshroom", "pig", "chicken", "wolf", "cat", "rabbit", "panda", "fox", "bee", "donkey", "mule", "hoglin", "strider" })
local FOODS = { "apple", "mushroom_stew", "bread", "porkchop", "cooked_porkchop", "golden_apple", "enchanted_golden_apple",
    "fish", "salmon", "clownfish", "pufferfish", "cooked_fish", "cooked_salmon", "cookie", "melon_slice", "beef",
    "cooked_beef", "chicken", "cooked_chicken", "rotten_flesh", "spider_eye", "carrot", "potato", "baked_potato",
    "poisonous_potato", "golden_carrot", "pumpkin_pie", "rabbit", "cooked_rabbit", "rabbit_stew", "mutton",
    "cooked_mutton", "chorus_fruit", "beetroot", "beetroot_soup", "sweet_berries", "suspicious_stew", "honey_bottle" }
do
    local real = {}
    for _, n in ipairs(FOODS) do if n == "suspicious_stew" or engine.get_block_id(n) ~= 0 then real[#real + 1] = n end end
    FOODS = real
end
local BIOMES = mcl.adventuring_biomes
local SEEDS = { wheat_seeds = true, melon_seeds = true, pumpkin_seeds = true, beetroot_seeds = true, nether_wart = true }

-- ---- Minecraft ----
add("story/root", nil, "crafting_table", "Minecraft", "The heart and story of the game", { have = { "crafting_table" } })
add("story/mine_stone", "story/root", "wooden_pickaxe", "Stone Age", "Mine stone with your new pickaxe", { have = { "cobble", "blackstone" } })
add("story/upgrade_tools", "story/mine_stone", "stone_pickaxe", "Getting an Upgrade", "Construct a better pickaxe", { have = { "stone_pickaxe" } })
add("story/smelt_iron", "story/upgrade_tools", "iron_ingot", "Acquire Hardware", "Smelt an iron ingot", { have = { "iron_ingot" } })
add("story/obtain_armor", "story/smelt_iron", "iron_chestplate", "Suit Up", "Protect yourself with a piece of iron armor", { have = suit("iron") })
add("story/lava_bucket", "story/smelt_iron", "lava_bucket", "Hot Stuff", "Fill a bucket with lava", { have = { "lava_bucket" } })
add("story/iron_tools", "story/smelt_iron", "iron_pickaxe", "Isn't It Iron Pick", "Upgrade your pickaxe", { have = { "iron_pickaxe" } })
add("story/deflect_arrow", "story/obtain_armor", "shield", "Not Today, Thank You", "Deflect a projectile with a shield")
add("story/form_obsidian", "story/lava_bucket", "obsidian", "Ice Bucket Challenge", "Obtain a block of obsidian", { have = { "obsidian" } })
add("story/mine_diamond", "story/iron_tools", "diamond", "Diamonds!", "Acquire diamonds", { have = { "diamond" } })
add("story/enter_the_nether", "story/form_obsidian", "flint_and_steel", "We Need to Go Deeper", "Build, light and enter a Nether Portal")
do
    local d = suit("diamond")
    add("story/shiny_gear", "story/mine_diamond", "diamond_chestplate", "Cover Me With Diamonds", "Diamond armor saves lives", { have = d })
end
add("story/enchant_item", "story/mine_diamond", "enchanting_table", "Enchanter", "Enchant an item at an Enchanting Table")
add("story/cure_zombie_villager", "story/enter_the_nether", "golden_apple", "Zombie Doctor", "Weaken and then cure a Zombie Villager", { frame = "goal" })
add("story/follow_ender_eye", "story/enter_the_nether", "ender_eye", "Eye Spy", "Follow an Ender Eye")
add("story/enter_the_end", "story/follow_ender_eye", "end_stone", "The End?", "Enter the End Portal")

-- ---- Nether ----
add("nether/root", nil, "nether_bricks", "Nether", "Bring summer clothes")
add("nether/return_to_sender", "nether/root", "fire_charge", "Return to Sender", "Destroy a Ghast with a fireball", { frame = "challenge", xp = 50 })
add("nether/fast_travel", "nether/root", "map", "Subspace Bubble", "Use the Nether to travel 7 km in the Overworld", { frame = "challenge", xp = 100 })
add("nether/find_fortress", "nether/root", "nether_bricks", "A Terrible Fortress", "Break your way into a Nether Fortress")
add("nether/uneasy_alliance", "nether/return_to_sender", "ghast_tear", "Uneasy Alliance", "Rescue a Ghast from the Nether, bring it safely home to the Overworld... and then kill it", { frame = "challenge", xp = 100 })
add("nether/get_wither_skull", "nether/find_fortress", "wither_skeleton_skull", "Spooky Scary Skeleton", "Obtain a Wither Skeleton's skull", { have = { "wither_skeleton_skull" } })
add("nether/obtain_blaze_rod", "nether/find_fortress", "blaze_rod", "Into Fire", "Relieve a Blaze of its rod", { have = { "blaze_rod" } })
add("nether/summon_wither", "nether/get_wither_skull", "soul_sand", "Withering Heights", "Summon the Wither")
add("nether/brew_potion", "nether/obtain_blaze_rod", "brewing_stand", "Local Brewery", "Brew a Potion")
add("nether/create_beacon", "nether/summon_wither", "beacon", "Bring Home the Beacon", "Construct and place a Beacon")
add("nether/all_potions", "nether/brew_potion", "bucket", "A Furious Cocktail", "Have every potion effect applied at the same time", { frame = "challenge", xp = 100 })
add("nether/create_full_beacon", "nether/create_beacon", "beacon", "Beaconator", "Bring a beacon to full power", { frame = "goal" })
add("nether/all_effects", "nether/all_potions", "bucket", "How Did We Get Here?", "Have every effect applied at the same time", { frame = "challenge", xp = 1000, hidden = true })

-- ---- The End ----
add("end/root", nil, "end_stone", "The End", "Or the beginning?")
add("end/kill_dragon", "end/root", "dragon_head", "Free the End", "Good luck")
add("end/dragon_egg", "end/kill_dragon", "dragon_egg", "The Next Generation", "Hold the Dragon Egg", { frame = "goal", have = { "dragon_egg" } })
add("end/enter_end_gateway", "end/kill_dragon", "ender_pearl", "Remote Getaway", "Escape the island")
add("end/respawn_dragon", "end/kill_dragon", "end_crystal_item", "The End... Again...", "Respawn the Ender Dragon", { frame = "goal" })
add("end/dragon_breath", "end/kill_dragon", "dragon_breath", "You Need a Mint", "Collect dragon's breath in a glass bottle", { have = { "dragon_breath" } })
add("end/find_end_city", "end/enter_end_gateway", "purpur_block", "The City at the End of the Game", "Go on in, what could happen?")
add("end/elytra", "end/find_end_city", "elytra", "Sky's the Limit", "Find elytra", { frame = "goal", have = { "elytra" } })
add("end/levitate", "end/find_end_city", "chorus_fruit", "Great View From Up Here", "Levitate up 50 blocks from the attacks of a Shulker", { frame = "challenge", xp = 50 })

-- ---- Adventure ----
add("adventure/root", nil, "map", "Adventure", "Adventure, exploration and combat")
add("adventure/kill_a_mob", "adventure/root", "iron_sword", "Monster Hunter", "Kill any hostile monster")
add("adventure/trade", "adventure/root", "emerald", "What a Deal!", "Successfully trade with a Villager")
add("adventure/sleep_in_bed", "adventure/root", "bed", "Sweet Dreams", "Sleep in a bed to change your respawn point")
add("adventure/shoot_arrow", "adventure/kill_a_mob", "bow", "Take Aim", "Shoot something with an arrow")
add("adventure/kill_all_mobs", "adventure/kill_a_mob", "diamond_sword", "Monsters Hunted", "Kill one of every hostile monster", { frame = "challenge", xp = 100, each = ALL_HOSTILE })
add("adventure/totem_of_undying", "adventure/kill_a_mob", "totem_of_undying", "Postmortal", "Use a Totem of Undying to cheat death", { frame = "goal" })
add("adventure/summon_iron_golem", "adventure/trade", "pumpkin", "Hired Help", "Summon an Iron Golem to help defend a village", { frame = "goal" })
add("adventure/adventuring_time", "adventure/sleep_in_bed", "diamond_boots", "Adventuring Time", "Discover every biome", { frame = "challenge", xp = 500, each = BIOMES })
add("adventure/sniper_duel", "adventure/shoot_arrow", "arrow", "Sniper Duel", "Kill a skeleton with an arrow from more than 50 meters", { frame = "challenge", xp = 50 })

-- 1.14: the crossbow, the raids and the cats
add("adventure/ol_betsy", "adventure/shoot_arrow", "crossbow", "Ol' Betsy", "Shoot a Crossbow")
add("adventure/whos_the_pillager_now", "adventure/ol_betsy", "crossbow", "Who's the Pillager Now?", "Give a Pillager a taste of their own medicine")
add("adventure/two_birds_one_arrow", "adventure/ol_betsy", "arrow", "Two Birds, One Arrow", "Kill two Phantoms with a piercing arrow", { frame = "challenge", xp = 65 })
add("adventure/arbalistic", "adventure/ol_betsy", "crossbow", "Arbalistic", "Kill five unique mobs with one crossbow shot", { frame = "challenge", xp = 85, hidden = true })
add("adventure/voluntary_exile", "adventure/root", "iron_axe", "Voluntary Exile", "Kill a raid captain. Maybe consider staying away from villages for the time being...")
add("adventure/hero_of_the_village", "adventure/voluntary_exile", "emerald", "Hero of the Village", "Successfully defend a village from a raid", { frame = "challenge", xp = 100, hidden = true })
add("husbandry/complete_catalogue", "husbandry/tame_an_animal", "fish", "A Complete Catalogue", "Tame all cat variants!", { frame = "challenge", xp = 50,
    each = { "tabby", "black", "red", "siamese", "british_shorthair", "calico", "persian", "ragdoll", "white", "jellie" } })

-- ---- Husbandry ----
add("husbandry/root", nil, "hay_bale", "Husbandry", "The world is full of friends and food")
add("husbandry/breed_an_animal", "husbandry/root", "wheat", "The Parrots and the Bats", "Breed two animals together")
add("husbandry/tame_an_animal", "husbandry/root", "lead", "Best Friends Forever", "Tame an animal")
add("husbandry/plant_seed", "husbandry/root", "wheat_seeds", "A Seedy Place", "Plant a seed and watch it grow")
add("husbandry/bred_all_animals", "husbandry/breed_an_animal", "golden_carrot", "Two by Two", "Breed all the animals!", { frame = "challenge", xp = 100, each = BRED })
add("husbandry/balanced_diet", "husbandry/plant_seed", "apple", "A Balanced Diet", "Eat everything that is edible, even if it's not good for you", { frame = "challenge", xp = 100, each = FOODS })
add("husbandry/obtain_netherite_hoe", "husbandry/plant_seed", "netherite_hoe", "Serious Dedication", "Use a Netherite ingot to upgrade a hoe, and then reevaluate your life choices", { frame = "challenge", xp = 100, have = { "netherite_hoe" } })

-- ---- 1.13 ----
add("adventure/throw_trident", "adventure/kill_a_mob", "trident", "A Throwaway Joke", "Throw a Trident at something. Note: Throwing away your only weapon is not a good idea.")
add("adventure/very_very_frightening", "adventure/throw_trident", "trident", "Very Very Frightening", "Strike a Villager with lightning")
add("husbandry/fishy_business", "husbandry/root", "fishing_rod", "Fishy Business", "Catch a fish")
add("husbandry/tactical_fishing", "husbandry/fishy_business", "pufferfish_bucket", "Tactical Fishing", "Catch a fish... without a fishing rod!")

-- 1.15: bees and honey
add("husbandry/safely_harvest_honey", "husbandry/root", "honey_bottle", "Bee Our Guest", "Use a Campfire to collect Honey from a Beehive using a Bottle without aggravating the bees")
add("husbandry/silk_touch_nest", "husbandry/root", "bee_nest", "Total Beelocation", "Move a Bee Nest, with 3 bees inside, using Silk Touch")
add("adventure/honey_block_slide", "adventure/root", "honey_block", "Sticky Situation", "Jump into a Honey Block to break your fall")

-- ---- 1.16: the Nether Update ----
add("nether/distract_piglin", "nether/root", "gold_ingot", "Oh Shiny", "Distract Piglins with gold")
add("nether/obtain_crying_obsidian", "nether/root", "crying_obsidian", "Who is Cutting Onions?", "Obtain Crying Obsidian", { have = { "crying_obsidian" } })
add("nether/charge_respawn_anchor", "nether/obtain_crying_obsidian", "respawn_anchor", "Not Quite \"Nine\" Lives", "Charge a Respawn Anchor to the maximum")
add("nether/ride_strider", "nether/root", "warped_fungus_on_a_stick", "This Boat Has Legs", "Ride a Strider with a Warped Fungus on a Stick")
add("nether/explore_nether", "nether/ride_strider", "netherite_boots", "Hot Tourist Destinations", "Explore all Nether biomes", { frame = "challenge", xp = 500,
    each = { "nether_wastes", "crimson_forest", "warped_forest", "soul_sand_valley", "basalt_deltas" } })
add("nether/find_bastion", "nether/root", "polished_blackstone_bricks", "Those Were the Days", "Enter a Bastion Remnant")
add("nether/loot_bastion", "nether/find_bastion", "chest", "War Pigs", "Loot a chest in a Bastion Remnant")
add("nether/obtain_ancient_debris", "nether/root", "ancient_debris", "Hidden in the Depths", "Obtain Ancient Debris", { have = { "ancient_debris" } })
add("nether/netherite_armor", "nether/obtain_ancient_debris", "netherite_chestplate", "Cover Me in Debris", "Get a full suit of Netherite armor", { frame = "challenge", xp = 100 })
add("nether/use_lodestone", "nether/obtain_ancient_debris", "lodestone", "Country Lode, Take Me Home", "Use a Compass on a Lodestone")
add("adventure/bullseye", "adventure/shoot_arrow", "target", "Bullseye", "Hit the bullseye of a Target block from at least 30 meters away", { frame = "challenge", xp = 50 })

mcl.advancement_ids = order

-- ---------------------------------------------------------------------------
-- Where the world runs
-- ---------------------------------------------------------------------------
local function grant(player, id, crit)
    if player and player ~= "" then advancements.grant(player, "mcl:" .. id, crit) end
end
mcl.grant = grant
function mcl.world_cmd.adv(who, id, crit)
    if type(id) == "string" and advancements.get("mcl:" .. id) then
        advancements.grant(who, "mcl:" .. id, type(crit) == "string" and crit ~= "" and crit or nil)
    end
end

function mcl.on_barter(who) grant(who, "nether/root") grant(who, "nether/distract_piglin") end
function mcl.on_bullseye(who, x, y, z)
    local px, py, pz = mcl.player_pos(who)
    if px and (px - x) ^ 2 + (pz - z) ^ 2 >= 30 * 30 then grant(who, "adventure/root") grant(who, "adventure/bullseye") end
end
mcl.on_loot_opened = mcl.on_loot_opened or {}
mcl.on_loot_opened[#mcl.on_loot_opened + 1] = function(who, list)
    if tostring(list):find("bastion") then grant(who, "nether/loot_bastion") end
end
function mcl.world_cmd.opened_chest(who, x, y, z)
    local key = "mcl:unopened:" .. floor(tonumber(x) or 0) .. "," .. floor(tonumber(y) or 0) .. "," .. floor(tonumber(z) or 0)
    local list = mcl.load(key)
    if list and list ~= "" then
        mcl.save(key, "")
        for _, f in ipairs(mcl.on_loot_opened) do f(who, list) end
    end
end
do
    local stat_before = mcl.stat
    function mcl.stat(player, key, n, ...)
        if key == "anchor_full" then grant(player, "nether/root") grant(player, "nether/charge_respawn_anchor") end
        return stat_before(player, key, n, ...)
    end
    local strider = entities._defs["mcl:strider"]
    local step = strider and strider.on_step
    if step then
        strider.on_step = function(self, dt, ...)
            local rider = riding.rider(self)
            if rider and rider ~= "" and mcl.held_of and mcl.held_of(rider) == "warped_fungus_on_a_stick" then
                grant(rider, "nether/root") grant(rider, "nether/ride_strider")
            end
            return step(self, dt, ...)
        end
    end
end

-- what one player has felled with a crossbow in the last moment (one shot, as near as can be told)
local volley = {}
local function crossbowed(killer, kind)
    if not (mcl.held_of and mcl.held_of(killer) == "crossbow") then return end
    if kind == "pillager" then grant(killer, "adventure/whos_the_pillager_now") end
    local now = volley.clock or 0
    local v = volley[killer]
    if not v or now - v.at > 0.6 then v = { at = now, kinds = {}, n = 0, phantoms = 0 } volley[killer] = v end
    if not v.kinds[kind] then v.kinds[kind] = true v.n = v.n + 1 end
    if kind == "phantom" then v.phantoms = v.phantoms + 1 end
    if v.phantoms >= 2 then grant(killer, "adventure/two_birds_one_arrow") end
    if v.n >= 5 then grant(killer, "adventure/arbalistic") end
end
do                                          -- (no `os` for mods: count the time here)
    local tick = on_update
    function on_update(dt, ...)
        if tick then tick(dt, ...) end
        volley.clock = (volley.clock or 0) + (dt or 0)
    end
end

local function killed(killer, kind)
    if type(killer) ~= "string" or killer == "" then return end
    crossbowed(killer, kind)
    grant(killer, "adventure/root")
    if is_hostile[kind] then
        grant(killer, "adventure/kill_a_mob")
        if advancements.get("mcl:adventure/kill_all_mobs").criteria[kind] then grant(killer, "adventure/kill_all_mobs", kind) end
    end
end
for name, def in pairs(entities._defs) do
    local kind = name:match("^mcl:(.+)$")
    if kind and is_hostile[kind] then
        local death = def.on_death
        def.on_death = function(self, killer, ...)
            local x, y, z = self:get_pos()
            local keep = death and death(self, killer, ...)
            if not keep and type(killer) == "string" and killer ~= "" and x then
                killed(killer, kind)
                local px, _, pz = mcl.player_pos(killer)
                if kind == "skeleton" and px and (px - x) ^ 2 + (pz - z) ^ 2 >= 50 * 50 then grant(killer, "adventure/sniper_duel") end
                if kind == "ghast" and engine.get_player_dimension and engine.get_player_dimension(killer) == "overworld" then
                    grant(killer, "nether/uneasy_alliance")
                end
            end
            return keep
        end
    end
end
mcl.on_ghast_returned[#mcl.on_ghast_returned + 1] = function(p) grant(p, "nether/return_to_sender") end
mcl.on_tamed[#mcl.on_tamed + 1] = function(p) grant(p, "husbandry/root") grant(p, "husbandry/tame_an_animal") end
mcl.on_bred[#mcl.on_bred + 1] = function(p, kind)
    grant(p, "husbandry/root") grant(p, "husbandry/breed_an_animal")
    local k = short(kind)
    if advancements.get("mcl:husbandry/bred_all_animals").criteria[k] then grant(p, "husbandry/bred_all_animals", k) end
end
mcl.on_dragon_slain[#mcl.on_dragon_slain + 1] = function(players)
    for _, p in ipairs(players) do grant(p.name, "end/kill_dragon") grant(p.name, "adventure/kill_all_mobs", "ender_dragon") end
end
mcl.on_safe_honey[#mcl.on_safe_honey + 1] = function(p) grant(p, "husbandry/root") grant(p, "husbandry/safely_harvest_honey") end
mcl.on_hive_moved[#mcl.on_hive_moved + 1] = function(p) grant(p, "husbandry/root") grant(p, "husbandry/silk_touch_nest") end
mcl.on_honey_slide[#mcl.on_honey_slide + 1] = function(p) grant(p, "adventure/root") grant(p, "adventure/honey_block_slide") end
mcl.on_cured = mcl.on_cured or {}
mcl.on_cured[#mcl.on_cured + 1] = function(p) grant(p, "story/cure_zombie_villager") end

local sleep = mcl.world_cmd.sleep
function mcl.world_cmd.sleep(who, ...)
    grant(who, "adventure/sleep_in_bed")
    return sleep(who, ...)
end
local totem = mcl.world_cmd.totem_used
function mcl.world_cmd.totem_used(who, ...)
    grant(who, "adventure/totem_of_undying")
    return totem(who, ...)
end
local beacon = mcl.world_cmd.beacon
function mcl.world_cmd.beacon(who, x, y, z, ...)
    beacon(who, x, y, z, ...)
    local tiers = mcl.beacon_tiers and mcl.beacon_tiers(x, y, z) or 0
    if tiers > 0 then grant(who, "nether/create_beacon") end
    if tiers >= 4 then grant(who, "nether/create_full_beacon") end
end
mcl.on_full_beacon[#mcl.on_full_beacon + 1] = function(p) grant(p, "nether/create_beacon") grant(p, "nether/create_full_beacon") end
mcl.on_wither_spawned[#mcl.on_wither_spawned + 1] = function(p) grant(p, "nether/summon_wither") end
if mcl.end_respawn then
    local respawn = mcl.end_respawn
    function mcl.end_respawn(...)
        local ok = respawn(...)
        if ok then
            for _, p in ipairs(entities.get_players()) do
                if engine.get_player_dimension(p.name) == "mcl:end" then grant(p.name, "end/respawn_dragon") end
            end
        end
        return ok
    end
end
-- a golem is put together by placing its pumpkin
local placed = on_block_placed
function on_block_placed(x, y, z, name, player, ...)
    local head = mcl.authority() and player and player ~= "" and name:find("pumpkin")
    local golems = head and #entities.in_radius(x, y, z, 5, "mcl:iron_golem")
    local r
    if placed then r = placed(x, y, z, name, player, ...) end
    if head and #entities.in_radius(x, y, z, 5, "mcl:iron_golem") > golems then grant(player, "adventure/summon_iron_golem") end
    return r
end

-- ---------------------------------------------------------------------------
-- A player's own game
-- ---------------------------------------------------------------------------
local asked = {}
local function award(id, crit)
    local key = id .. "/" .. (crit or "")
    if asked[key] then return end
    asked[key] = true
    mcl.ask_world("adv", id, crit or "")
end

local is_food = {}
for _, n in ipairs(FOODS) do is_food[n] = true end
local stat = mcl.stat
function mcl.stat(player, key, n, ...)
    local r = stat(player, key, n, ...)
    local mine = player == nil or mcl.mine(player)
    local used = key:match("^used:(.+)$")
    if used and used:find("^suspicious_stew") then used = "suspicious_stew" end      -- (whichever flower)
    if used and mine and is_food[used] then
        award("husbandry/root") award("husbandry/balanced_diet", used)
    elseif key == "enchanted" or key == "traded" then
        local id = key == "enchanted" and "story/enchant_item" or "adventure/trade"
        if mine then award(id) else grant(player, id) end
    end
    return r
end

function mcl.on_lodestone_use() award("nether/root") award("nether/use_lodestone") end
local click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if not repeat_click and (block == "chest" or block == "trapped_chest") then mcl.ask_world("opened_chest", x, y, z) end
    if SEEDS[held or ""] and (tostring(block):find("^farmland") or (held == "nether_wart" and block == "soul_sand")) then
        award("husbandry/root") award("husbandry/plant_seed")
    end
    if click then return click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

local POTION_SET = { "base:speed", "base:slowness", "mcl:strength", "base:jump_boost", "base:regeneration", "mcl:fire_resistance",
    "mcl:water_breathing", "mcl:invisibility", "mcl:night_vision", "mcl:weakness", "base:poison" }
local EVERY = { "mcl:absorption", "mcl:blindness", "mcl:glowing", "mcl:hunger", "mcl:levitation", "mcl:mining_fatigue",
    "mcl:nausea", "mcl:resistance", "mcl:wither", "base:haste" }
for _, e in ipairs(POTION_SET) do EVERY[#EVERY + 1] = e end
local function all_of(list)
    for _, e in ipairs(list) do if not effects.has(nil, e) then return false end end
    return true
end

local scan, world, from, was_dim, lifted = 0, nil, nil, nil, nil
local function look_round()
    local got = {}
    for _, s in ipairs(mcl.carried_stacks()) do
        got[s.name] = true
        if s.name:find("potion_") and not s.name:find("potion_water") and not s.name:find("uncraftable") then
            award("nether/brew_potion")
        end
    end
    for i = 1, 4 do local s = mcl.armor.slot(i).get() if s then got[s.name] = true end end
    for id, list in pairs(have) do
        for _, n in ipairs(list) do if got[n] then award(id:sub(5)) break end end
    end
    local whole = true
    for _, n in ipairs(suit("netherite")) do
        local worn = false
        for i = 1, 4 do local s = mcl.armor.slot(i).get() if s and s.name == n then worn = true end end
        whole = whole and (worn or got[n] == true)
    end
    if whole then award("nether/netherite_armor") end
    if all_of(POTION_SET) then award("nether/all_potions") end
    if all_of(EVERY) then award("nether/all_effects") end

    local x, y, z = engine.get_player_position()
    local dim = engine.get_player_dimension and engine.get_player_dimension(engine.get_player_name()) or "overworld"
    if dim == "mcl:nether" then
        award("story/enter_the_nether") award("nether/root")
        if was_dim == "overworld" and from then from.gone = true end
        if mcl.nether_biome then
            award("nether/explore_nether", mcl.nether_biome(x, z))
        end
        if mcl.locate_structure then
            local tx, tz = mcl.locate_structure("bastion_remnant", floor(x), floor(z))
            if tx and math.abs(tx - x) < 28 and math.abs(tz - z) < 28 and y > 20 and y < 90 then award("nether/find_bastion") end
        end
        if mcl.locate_structure then
            local tx, tz = mcl.locate_structure("fortress", floor(x), floor(z))
            if tx and math.abs(tx - x) < 24 and math.abs(tz - z) < 24 then award("nether/find_fortress") end
        end
    elseif dim == "mcl:end" then
        award("story/enter_the_end") award("end/root")
        if x * x + z * z > 800 * 800 then
            award("end/enter_end_gateway")
            local c = mcl.end_city and mcl.end_city.of(floor(x / mcl.end_city.region), floor(z / mcl.end_city.region))
            if c and math.abs(x - c.x) < 40 and math.abs(z - c.z) < 40 then award("end/find_end_city") end
        end
    else
        -- 7 km of Overworld between going down and coming back up
        if from and from.gone and was_dim == "mcl:nether" then
            if (x - from.x) ^ 2 + (z - from.z) ^ 2 >= 7000 * 7000 then award("nether/fast_travel") end
            from = nil
        end
        if not from or not from.gone then from = { x = x, z = z } end
        if biome_at then
            local here = biome_at(floor(x), floor(z))
            if advancements.get("mcl:adventure/adventuring_time").criteria[here] then
                award("adventure/adventuring_time", here)
            end
        end
        if mcl.locate_structure and y < 50 then
            local tx, tz = mcl.locate_structure("stronghold", floor(x), floor(z))
            if tx and math.abs(tx - x) < 20 and math.abs(tz - z) < 20 then award("story/follow_ender_eye") end
        end
    end
    was_dim = dim
    if effects.has(nil, "mcl:levitation") then
        lifted = lifted or y
        if y - lifted >= 50 then award("end/levitate") end
    else lifted = nil end
end

local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    local w = engine.is_in_game() and engine.get_active_world and engine.get_active_world()
    if not w then world = nil return end
    if w ~= world then world, asked, scan, from, was_dim = w, {}, -2, nil, nil end   -- (a moment for things to arrive)
    local p = engine.get_player_state()
    if not p or (mcl.player and mcl.player.dead) then return end
    scan = scan + dt
    if scan >= 0.5 then scan = 0 look_round() end
end

-- arrows: hitting something, and catching one on a shield
local function is_player(n)
    if type(n) ~= "string" then return false end
    for _, p in ipairs(entities.get_players()) do if p.name == n then return true end end
    return false
end
for name, def in pairs(ranged.projectiles) do
    if name:find("arrow") then
        for _, hook in ipairs({ "on_hit_entity", "on_hit_player" }) do
            local old = def[hook]
            def[hook] = function(body, target, info, ...)
                local owner = body.data and body.data.owner
                if is_player(owner) then grant(owner, "adventure/root") grant(owner, "adventure/shoot_arrow") end
                if old then return old(body, target, info, ...) end
            end
        end
    end
end
local shot_from
local on_player_hit = ranged.on_player_hit
function ranged.on_player_hit(owner, victim, ...)
    shot_from = owner
    if on_player_hit then return on_player_hit(owner, victim, ...) end
end
local hurt = entities.damage_player
function entities.damage_player(name, ...)
    local arrow = shot_from
    shot_from = nil
    local r = hurt(name, ...)
    if r == "blocked" and arrow and arrow ~= "ghast" and arrow ~= "blaze" then grant(name, "story/deflect_arrow") end
    return r
end

local kit = require("ui_kit")
local gui_scale, text, width, middle = mcl.gui.scale, mcl.gui.text, mcl.gui.width, mcl.gui.middle
local inside, clicked, done_button = mcl.gui.inside, mcl.gui.clicked, mcl.gui.done_button
local TREES = {
    { root = "mcl:story/root", name = "Minecraft", background = "mcl_adv_bg_stone.png" },
    { root = "mcl:husbandry/root", name = "Husbandry", background = "mcl_adv_bg_husbandry.png" },
    { root = "mcl:adventure/root", name = "Adventure", background = "mcl_adv_bg_adventure.png" },
    { root = "mcl:nether/root", name = "Nether", background = "mcl_adv_bg_nether.png" },
    { root = "mcl:end/root", name = "The End", background = "mcl_adv_bg_end.png" },
}
local children = {}
for _, id in ipairs(order) do
    local p = advancements.get(id).parent
    if p then children[p] = children[p] or {} table.insert(children[p], id) end
end

local COL, ROW = 30, 28          -- between plates, in GUI pixels
local function layout(root)
    local pos, row = {}, 0
    local function walk(id, depth)
        local kids = children[id]
        if not kids then pos[id] = { x = depth * COL, y = row * ROW }; row = row + 1; return end
        for _, c in ipairs(kids) do walk(c, depth + 1) end
        pos[id] = { x = depth * COL, y = pos[kids[1]].y }          -- (in line with its first child, as Minecraft draws it)
    end
    walk(root, 0)
    return pos
end

-- a rectangle of a 256 x 256 sheet
local function part(sheet, u, v, w, h, x, y, k)
    ui.draw_image(sheet, x, y, w * k, h * k, u / 256, v / 256, (u + w) / 256, (v + h) / 256)
end
local function plate(def, done, x, y, k)          -- x, y: the plate's top left, 26 x 26
    local u = def.frame == "challenge" and 26 or def.frame == "goal" and 52 or 0
    part("mcl_adv_widgets.png", u, done and 128 or 154, 26, 26, x, y, k)
    ui.draw_block_icon(def.icon, x + 5 * k, y + 5 * k, 16 * k)
end

local function wrap(t, k, most)
    local lines, line = {}, ""
    for word in t:gmatch("%S+") do
        local try = line == "" and word or (line .. " " .. word)
        if width(try, k) > most and line ~= "" then lines[#lines + 1] = line; line = word else line = try end
    end
    lines[#lines + 1] = line
    return lines
end

local function draw_advancements(f, state)
    local W, H, x0, y0 = f.W, f.H, f.cx, f.cy
    local k = gui_scale(W, H)
    ui.draw_rect(x0, y0, W, H, 0, 0, 0, 0.65)
    local wx, wy = x0 + math.floor((W - 252 * k) / 2), y0 + math.floor((H - 140 * k) / 2)
    middle("Advancements", x0 + W / 2, math.max(y0 + 2 * k, wy - 42 * k), k)

    local function view(id) return advancements.view(id) or { done = false, have = 0, total = 1 } end
    local tabs = {}
    for i, t in ipairs(TREES) do                    -- a tree gets its tab with the first thing done in it
        local any = i == 1
        for _, id in ipairs(order) do
            if not any and id:find(t.root:match("^(.*/)"), 1, true) == 1 and view(id).done then any = true end
        end
        if any then tabs[#tabs + 1] = t end
    end
    local tree = tabs[1]
    for _, t in ipairs(tabs) do if t.root == state.tab then tree = t end end
    state.tab = tree.root
    local hover_tab
    local function tab(i, t, on)
        local x, y = wx + (i - 1) * 28 * k, wy - (on and 28 or 27) * k
        part("mcl_adv_tabs.png", (i == 1 and 0 or 28), on and 32 or 0, 28, on and 32 or 28, x, y, k)
        ui.draw_block_icon(advancements.get(t.root).icon, x + 6 * k, wy - 19 * k, 16 * k)
        if inside(f, x, wy - 28 * k, 28 * k, 28 * k) then hover_tab = t.name end
        if clicked(f, x, wy - 28 * k, 28 * k, 28 * k) then state.tab, state.pan_x = t.root, nil end
    end
    if #tabs > 1 then for i, t in ipairs(tabs) do if t ~= tree then tab(i, t, false) end end end

    -- the map, under the window's frame
    local ax, ay, aw, ah = wx + 9 * k, wy + 18 * k, 234 * k, 113 * k
    local pos = layout(tree.root)
    local shown = {}
    for id in pairs(pos) do
        local d = advancements.get(id)
        local p = d.parent and advancements.get(d.parent)
        -- what you have, and up to two steps past it
        shown[id] = view(id).done or not p or view(p.id).done or not p.parent or view(p.parent).done
        if d.hidden and not view(id).done then shown[id] = false end
    end
    for id in pairs(pos) do                                 -- what leads to something you have is shown too
        if view(id).done then
            local d = advancements.get(id)
            while d and d.parent and pos[d.parent] do shown[d.parent] = true d = advancements.get(d.parent) end
        end
    end
    local lo_x, hi_x, lo_y, hi_y
    for id, p in pairs(pos) do
        if shown[id] then
            lo_x, hi_x = math.min(lo_x or p.x, p.x), math.max(hi_x or p.x, p.x)
            lo_y, hi_y = math.min(lo_y or p.y, p.y), math.max(hi_y or p.y, p.y)
        end
    end
    if not state.pan_x then          -- start with what can be seen in the middle
        state.pan_x = (234 - (lo_x + hi_x + 26)) / 2
        if hi_x - lo_x + 26 > 234 then state.pan_x = 8 - lo_x end     -- (a wide tree: from its left)
        state.pan_y = (113 - (lo_y + hi_y + 26)) / 2
        if hi_y - lo_y + 26 > 113 then state.pan_y = 8 - lo_y end     -- (a tall tree: from its top, where the root is)
    end
    local over_map = inside(f, ax, ay, aw, ah)
    if clicked(f, ax, ay, aw, ah) then state.drag = { x = f.mx, y = f.my, px = state.pan_x, py = state.pan_y } end
    if state.drag then
        if ui.is_mouse_down("left") then
            state.pan_x = state.drag.px + (f.mx - state.drag.x) / k
            state.pan_y = state.drag.py + (f.my - state.drag.y) / k
        else state.drag = nil end
    end
    if over_map and f.input.scroll ~= 0 then state.pan_y = state.pan_y + f.input.scroll * 14 end
    -- never dragged so far that the plates are all gone
    state.pan_x = math.max(40 - hi_x - 26, math.min(194 - lo_x, state.pan_x))
    state.pan_y = math.max(30 - hi_y - 26, math.min(83 - lo_y, state.pan_y))
    local ox, oy = math.floor(state.pan_x), math.floor(state.pan_y)

    ui.push_clip(ax, ay, aw, ah)
    local tile = 16 * k
    for gx = (ox % 16 - 16) * k, aw, tile do
        for gy = (oy % 16 - 16) * k, ah, tile do ui.draw_image(tree.background, ax + gx, ay + gy, tile, tile) end
    end
    local function at_(id) return ax + (ox + pos[id].x) * k, ay + (oy + pos[id].y) * k end
    -- white lines with a black edge: all the edges first
    for pass = 1, 2 do
        for id in pairs(pos) do
            local d = advancements.get(id)
            if shown[id] and d.parent and pos[d.parent] then
                local px, py = at_(d.parent)
                local x, y = at_(id)
                local mid = px + 28 * k
                local y1, y2 = py + 12 * k, y + 12 * k
                local function seg(sx, sy, sw, sh)
                    if pass == 1 then ui.draw_rect(sx - k, sy - k, sw + 2 * k, sh + 2 * k, 0, 0, 0, 1)
                    else ui.draw_rect(sx, sy, sw, sh, 1, 1, 1, 1) end
                end
                seg(px + 13 * k, y1, mid - px - 13 * k + k, k)
                if y1 ~= y2 then seg(mid, math.min(y1, y2), k, math.abs(y2 - y1) + k) end
                seg(mid, y2, x + 13 * k - mid, k)
            end
        end
    end
    local hover
    for _, id in ipairs(order) do
        if pos[id] and shown[id] then
            local x, y = at_(id)
            plate(advancements.get(id), view(id).done, x, y, k)
            if over_map and inside(f, x, y, 26 * k, 26 * k) then hover = id end
        end
    end
    ui.pop_clip()

    part("mcl_adv_window.png", 0, 0, 252, 140, wx, wy, k)
    text(tree.name, wx + 8 * k, wy + 6 * k, k, { 0.9, 0.9, 0.9 }, 1, false)
    if #tabs > 1 then for i, t in ipairs(tabs) do if t == tree then tab(i, t, true) end end end
    done_button(f, x0 + math.floor((W - 200 * k) / 2), math.min(y0 + H - 22 * k, wy + 148 * k), k)

    if hover then
        local d, v = advancements.get(hover), view(hover)
        local x, y = at_(hover)
        local lines = wrap(d.description, k, 150 * k)
        local w = width(d.title, k) + 44 * k
        for _, l in ipairs(lines) do w = math.max(w, width(l, k) + 10 * k) end
        w = math.ceil(w / k)          -- in GUI pixels, at most the picture's 200
        w = math.min(200, w)
        local bx = math.min(x - 3 * k, x0 + W - (w + 2) * k)
        local count = v.total > 1 and (v.have .. "/" .. v.total) or nil
        ui.draw_rect(bx, y + 13 * k, w * k, (19 + (#lines + (count and 1 or 0)) * 10) * k, 0.12, 0.12, 0.12, 0.97)
        for i, l in ipairs(lines) do text(l, bx + 5 * k, y + (21 + i * 10) * k, k, { 0.75, 0.75, 0.75 }) end
        if count then text(count, bx + 5 * k, y + (21 + (#lines + 1) * 10) * k, k, v.done and { 0.35, 1, 0.42 } or { 1, 0.92, 0.25 }) end
        local sheet, row = "mcl_adv_widgets.png", v.done and 0 or 52
        local half = math.floor(w / 2)
        part(sheet, 0, row, half, 26, bx, y, k)
        part(sheet, 200 - (w - half), row, w - half, 26, bx + half * k, y, k)
        text(d.title, x + 32 * k, y + 9 * k, k)
        plate(d, v.done, x, y, k)
    elseif hover_tab then
        local w = width(hover_tab, k) + 8 * k
        ui.draw_rect(f.mx + 8 * k, f.my - 12 * k, w, 15 * k, 0.06, 0, 0.1, 0.95)
        text(hover_tab, f.mx + 12 * k, f.my - 8 * k, k)
    end
end

local advancement_form = kit.form{ id = "mcl:advancements", fullscreen = true, dim = false, draw = draw_advancements }
advancements.set_screen(function() advancement_form:open({}) end)
-- the L key, as in Minecraft
if keybinds and keybinds.register and ui and ui.keys and type(ui.keys.L) == "number" then     -- (a server has no keys)
    keybinds.register("advancements", { label = "Advancements", default = ui.keys.L, category = "Mineclonia" }, function(action)
        if action == ui.actions.PRESS then advancements.open() end
    end)
end


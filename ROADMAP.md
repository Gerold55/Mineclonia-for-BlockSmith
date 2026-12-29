# Mineclonia for BlockSmith: roadmap

A from-scratch port of Luanti's Mineclonia to BlockSmith. It follows the order of the official
Minecraft updates. Each milestone takes the features an update added and builds them as BlockSmith
mods. Textures are Pixel Perfection (CC BY-SA 4.0) where the pack has something suitable, and
every outside asset is credited.

The version contents come from the Java Edition pages on the Minecraft Wiki (minecraft.wiki), read in December 2026.
They list what each version added; changes to things that already existed are mostly not listed.

**Next up:** 1.16.2 (the Piglin Brute), then 1.17. Some smaller changes are still listed under 1.11 to 1.13.

**Waiting on your computer:**
- Build the engine with the weather fix (`far` renamed), and paste any further errors.
- Try `tools\make_game.ps1` for the first time; it has not been run on Windows.
- A log of the drop to 15 FPS.

**Still owed:** a check of the Beta 1.8 and 1.0 changelogs for anything missed.

Status: [x] done, [~] in progress, [ ] not started. A ticked line means the things exist in the game,
not that every detail behaves as it did in that version.

## Where we are

| Stage | State |
|---|---|
| Pre-Classic and Classic | done |
| Survival Test | done, except multiplayer (needs a try by two people) |
| Indev, Infdev, Alpha | done |
| Beta 1.0 to 1.7 | done |
| Beta 1.8 Adventure | done; a check against the changelog is still to do |
| 1.0 Adventure Update | in progress: all listed blocks, items and mobs are in, with brewing, enchanting, breeding, fortresses, the End, item repair and Hardcore; a changelog check to come |
| 1.1 | done: Superflat, the new biomes, bow enchantments, spawn eggs |
| 1.2 | done: jungle, ocelots and cats, iron golem, redstone lamp, fire charge, zombie sieges, desert wells |
| 1.3 | done |
| 1.4 | done, including the changes to older things |
| 1.4.6 | done |
| 1.5 | done; a few details are simpler than Minecraft (listed under it) |
| 1.6, 1.7 | done; a few details are simpler than Minecraft (listed under each) |
| 1.8 | done; what is missing or simpler is listed under it |
| 1.9, 1.10 | done; what is missing or simpler is listed under each |
| 1.11 | main additions done; some smaller changes missing, listed under it |
| 1.12 | main additions done; some smaller changes missing, listed under it |
| 1.13 | main additions done; some smaller changes missing, listed under it |
| 1.14 | main additions done; some smaller things missing, listed under it |
| 1.15 | main additions done; some smaller things missing, listed under it |
| 1.16 | done; what is missing or simpler is listed under it |
| 1.16.2 to 26.4 | not started, apart from a few things done early |

Known differences: the book editor only adds and removes at the end of a page, other players don't yet see your eating pose, dyed leather shows its default brown when held or dropped, mirrors don't show a creature's armour or held item, and fireworks are drawn by their sparks only (they don't light up the ground). The Ender Dragon now flies and fights like Minecraft's, but hits on its head don't yet count for more than hits on its body.

## Classic to Beta, version by version

### Pre-Classic and Classic (May to November 2009)
- [x] Stone, grass block, dirt, cobblestone, planks, bedrock (0.0.12a for bedrock, water and lava)
- [x] Water, lava, swimming, caves
- [x] Sand, gravel, coal, iron and gold ore, oak log, oak leaves, trees, clouds, fog (0.0.14a)
- [x] Skins (0.0.18a)
- [x] Glass, sponge, hotbar (0.0.19a)
- [x] Coloured cloth (now wool), block of gold, rose (poppy), dandelion, red and brown mushroom, block inventory (0.0.20a)
- [x] Sounds and music (0.0.22a)
- [x] Options menu (0.0.23a)

### Survival Test (September to October 2009)
- [x] 0.24: creeper, pig, skeleton, zombie, arrows, dropped items, health, falling, drowning, saplings that grow
- [x] 0.26: spider, TNT, mossy cobblestone, bricks, iron block, stone slab
- [x] 0.26: bookshelf
- [x] 0.28: sheep, obsidian, creative mode
- [~] 0.29: multiplayer (works with a scripted second player; not yet tried by two people)

### Indev (December 2009 to February 2010)
- [x] Torches, fire, chest, diamond ore and block, crafting table
- [x] Leather, iron, gold and diamond armor
- [x] Chainmail armor
- [x] Infinite water sources (lava sources are not infinite, as in Minecraft)
- [x] Tools and swords, bow, flint and steel
- [x] Apple, bowl, mushroom stew
- [x] Farmland, wheat, seeds, bread, hoes
- [x] Day and night, third person view
- [x] Furnace, flint, porkchop
- [x] Paintings

### Infdev (February to June 2010)
- [x] Golden apple, endless world, caves and ores
- [x] Doors, ladders, signs
- [x] Buckets
- [x] Rails, minecart, falling sand and gravel
- [x] Monster spawner, saddle, dungeons
- [x] Cobblestone stairs, wooden stairs

### Alpha (July to December 2010)
- [x] v1.0.1: redstone ore, dust and torch, pressure plates, button, lever, iron door
- [x] v1.0.4: ice, snow, cold areas
- [x] v1.0.5: snow block, snowball
- [x] v1.0.6: cactus, boat
- [x] v1.0.8: cow, leather, milk
- [x] v1.0.11: clay, sugar cane, paper, bricks, slime and slimeball
- [x] v1.0.11: book
- [x] v1.0.14: chicken, egg, jukebox, music discs
- [x] v1.0.14: minecart with chest, minecart with furnace
- [x] v1.0.17: fence, spider jockey
- [x] v1.1.0: compass
- [x] v1.1.1: fishing rod, sneaking, five more paintings
- [x] v1.2.0 Halloween: Nether portal, netherrack, soul sand, glowstone, pumpkin, jack o'lantern, clock, fish, ghast, zombie pigman

### Beta 1.0 to 1.7 (December 2010 to July 2011)
- [x] 1.0: inventory kept by the server
- [x] 1.2: wool colours and dyes, sugar, cake, dispenser, note block, sandstone, birch and spruce, charcoal, lapis, bone and bone meal, ink sac, squid
- [x] 1.3: slabs, red bed, redstone repeater
- [x] 1.3: smooth stone block
- [x] 1.4: wolves, cookie
- [x] 1.5: birch and spruce saplings, powered and detector rails, cobweb, charged creeper, lightning, weather
- [x] 1.5: achievements, statistics
- [x] 1.6: trapdoor, map, dead bush, short grass
- [x] 1.6: fern
- [x] 1.7: piston, sticky piston, shears
- [x] Alex (slim arms) player model (asked for, from a much later version)

### Beta 1.8 Adventure (September 2011)
- [x] Hunger, sprinting, creative item list
- [x] Raw and cooked chicken, raw beef and steak, rotten flesh, brick slab, brick stairs
- [x] Experience, critical hits, status effects (hunger, poison, regeneration)
- [x] Stone bricks (plain, cracked, mossy), stone brick slab and stairs, infested blocks
- [x] Glass panes, iron bars, fence gates, vines, huge mushroom blocks
- [x] Melons and pumpkin stems, melon and pumpkin seeds (glistering melon is 1.0)
- [x] Endermen and ender pearls (throwing them is from 1.0), cave spiders (silverfish is in)
- [x] Void fog; a Minecraft-style game (pause) menu
- [x] New main menu, server list
- [x] Eating takes time: hold right-click
- [x] New biomes and swamps, ravines, rivers
- [x] Villages, strongholds, mineshafts

## Catch-up (finished)

Things the first, shorter list skipped. All come from Beta 1.7 or earlier.

- [x] Spider jockey, a skeleton riding a spider (Alpha v1.0.17)
- [x] Fences (Alpha v1.0.17)
- [x] Minecart with chest, minecart with furnace (Alpha v1.0.14)
- [x] Bookshelf (Survival Test 0.26); book (Alpha v1.0.11)
- [x] Apple, bowl, mushroom stew (Indev)
- [x] Chainmail armor (Indev)
- [x] Smooth stone block (Beta 1.3)
- [x] Fern (Beta 1.6)
- [x] Achievements and statistics (Beta 1.5)
- [x] Check how these behave: ice (see-through, slippery, melts by lamps), infinite water (lava isn't), cocoa beans (brown dye, cookies)

## After Beta: every major release

Pulled automatically from each page's Additions section, so check the page again when we start an update.
A few of these already exist in the game because something earlier needed them.

### 1.0 Adventure Update (Nov 2011)
- [x] Blocks: Cauldron, Dragon egg, End stone, Lily pad, Mycelium, Nether brick, Nether brick fence, Nether brick stairs
- [x] Brewing: brewing stand, glass and water bottles, potions and splash potions, their ingredients
- [x] Enchanting: the enchantment table with its book, bookshelf power and the 1.0 enchantments (not Aqua Affinity)
- [x] Nether fortresses, blazes and nether wart
- [x] The End: end portal and frames, eyes of ender, the island and its caged crystals, the Ender Dragon
- [x] The End's look: starry sky, central fountain, animated dragon, healing beam, dragon breath
- [x] Items: Blaze powder, Blaze rod, Eye of ender, Fermented spider eye, Ghast tear, Glass bottle, Glistering melon, Gold nugget, Magma cream, Music Disc, Nether wart, Water bottle, Potion, Spider eye, Splash potion
- [x] Mobs: Blaze, Ender dragon
- [x] Mobs: Baby chicken, Baby cow, Baby pig, Baby sheep, Baby wolf (and baby mooshroom)
- [x] Mobs: Villager (a farmer, librarian, priest, smith or butcher in each house)
- [x] Mobs: Magma cube, Mooshroom (on rare mushroom islands), Snow golem
- [x] Entities: Ender crystal
- [x] Gameplay: Achievements, Brewing, Effects, Enchanting
- [x] Gameplay: Breeding
- [x] Gameplay: Hardcore (one life, then spectate or delete the world), Item repair (with armour that wears out)

### 1.1 (Jan 2012)
- [x] World type: Superflat (layers and presets on Create World; villages generate in it)
- [x] Biomes: Beach, Desert Hills, Forest Hills, Taiga Hills, Extreme Hills Edge, Frozen Ocean
- [x] Enchanting: Power, Punch, Flame and Infinity for the bow
- [x] Spawn eggs (creative inventory, under Ingredients)
- [x] Golden apple made with gold nuggets

### Beyond the version lists
- [x] Bonus chest (as in Java) and starting map (as in Bedrock), switches on Create World
- [x] Minecraft-style Create World screen: Game, World and More (mods) tabs
- [x] Minecraft-style Select World screen
- [x] Village buildings read from JSON files you can edit or save from WorldEdit
- [x] Peaceful, Easy, Normal and Hard difficulty (Hardcore is locked to Hard)
- [x] Saturation and exhaustion as in current Minecraft; poisoned, withered and golden hearts; hearts and food bar that shake
- [x] Effect icons at the top right, and a list with times beside the inventory
- [x] Wall torches in 3D; fire that wraps burning players, mobs and end crystals

### 1.2 (Mar 2012)
- [x] Blocks: Jungle log, Jungle leaves, Jungle sapling, Redstone lamp, Chiseled stone bricks, Hieroglyph Sandstone
- [x] Items: Bottle o' enchanting, Fire charge
- [x] Mobs: Ocelot (tames into a cat), Iron golem
- [x] World generation: Jungle and Jungle Hills biomes (hot, wet land only), desert wells
- [x] Gameplay: Zombie siege (`/siege` starts one to try it)
- [x] 1.2 behaviour: breeding villagers, golden tools, burning mobs seek water or shade, door breaking (Hard), rare drops, giant jungle trees

Also from 1.2.1:
- [x] Ladder collision box
- [x] Debug screen additions (biome, lc, bl, sl, rl)
- [x] Third-person head delay
- [x] Dispenser texture (the pack's dispenser already has the newer face)

### 1.3 (Aug 2012)
- [x] Blocks: Wooden slab, Emerald ore, Ender chest, Sandstone stairs, Tripwire hook, Block of emerald, Wooden stairs, Wood
- [x] Items: Book and quill, Written book, Emerald
- [x] Items: Golden apple (in already)
- [x] World generation: Bonus chest, Desert villages (done early)
- [x] Gameplay: Adventure mode (done early)
- [x] Gameplay: Trading (as before 1.8; no enchanted books until 1.4.6)
- [x] Items: Enchanted golden apple
- [x] World generation: Desert pyramids, jungle temples, cocoa growing on jungle logs, Large Biomes world type (structures are JSON files: see `mods/mcl_temples/data`)
- [x] Gameplay: 1.3 behaviour changes (fuels, stacking, silk touch, ceiling levers, piston delay, dispenser actions, cauldrons in rain, leaking portals, experience, `/seed`, `/toggledownfall`)
- [x] Gameplay: 1.3 mob and vehicle changes (creepers and spiders turn on whoever hit them, endermen stalk, boats can break up and drop themselves, nudging a minecart you sit in, leaves dripping in rain, `/defaultgamemode`, fewer slimes in superflat)
- [x] Gameplay: pick block on mobs, boats, minecarts and paintings; poisoned silverfish call more; redstone on top slabs; other players' mining cracks; zombies cracking doors; damage by difficulty
- [x] Screens: Open to LAN (game mode, cheats), death screen, debug screen additions
- [x] Smaller, brighter stars; block icons facing either way (Options > Video Settings > Block Icons)
- [x] Things stand on top of upside-down slabs and stairs; dropped items merge into stacks

### 1.4 Pretty Scary Update (Oct 2012)
- [x] Blocks: Beacon, Command block, Flower pot, Wooden button, Wall, Mob head, Anvil
- [x] Items: Potion of Night Vision, Carrot, Potato, Potion of Invisibility, Carrot on a stick, Nether star, Pumpkin pie
- [x] Mobs: Zombie villager, Wither, Wither skeleton, Bat, Witch
- [x] Entities: Item frame
- [x] With them: witch huts, pig riding and breeding with carrots, the "Wither" painting, carrot and potato village farms,
  zombies rarely dropping carrots and potatoes, iron golems attacking creepers, `/spawnpoint`, `/difficulty` by number,
  `/summon`, the game rules doFireTick, doMobLoot, doTileDrops, mobGriefing, keepInventory and commandBlockOutput

Changes 1.4 made to older things (all in now):
- [x] Zombies, skeletons and pigmen wearing armour, holding weapons and picking items up; baby zombies
- [x] Creepers lighting their fuse when they fall; hostile mobs jumping down after you
- [x] Dyed leather armour (and washing it in a cauldron)
- [x] Maps made from an empty map, zooming and copying them
- [x] Corner stairs, smaller sapling hitbox, flaming arrows lighting TNT
- [x] Nether portals carrying all mobs, items and projectiles
- [x] Slimes spawning in swamps at night; spawn-egg sheep in natural colours; silverfish blocks in extreme hills
- [x] Village reputation (golems turning on disliked players), villager trade changes
- [x] Creative pick-block copies, number keys swapping slots, F3+H tooltips, more on the debug screen
- [x] Superflat presets, re-creating a world, selectors in chat commands, `/xp <n>L`, `/tp` with relative numbers
- [x] Hiding the name tag of an invisible player (their body is hidden)

### 1.4.6 (Dec 2012)
- [x] Blocks: Nether Brick Slab
- [x] Items: Firework Star, Firework Rocket, Enchanted Book
- [x] Gameplay: Thorns

Changes 1.4.6 made to older things:
- [x] Unbreaking on anything that wears out, Efficiency and Silk Touch on shears, Sharpness / Smite / Bane of Arthropods on axes (by book)
- [x] Cobwebs from Silk Touch shears; plain shears get string
- [x] Enchanted books sold by librarians and found in loot chests
- [x] Monster spawners that make differently set up creatures with different chances (for mods: `mcl.register_spawner`)
- [x] Chests wrapped as presents on 25 December
- [x] A ding when your arrow hits another player from far off; ghast blast size can be set
- [x] Harder difficulties: enchanted armour and weapons on zombies, skeletons and pigmen
- [x] Dropped items and item frames in 3D (Settings, Video, 3D Items)
- [x] Dragging stacks in the inventory (long press to halve is for touch screens: right-click halves)
- [x] Item name shown on switching hotbar slots, and arrows seen from far off (both already there)

### 1.5 Redstone Update (Mar 2013)
- [x] Blocks: Nether Quartz Ore, Block of Redstone, Daylight Sensor, Hopper, Redstone Comparator, Trapped Chest, Weighted Pressure Plates, Activator Rail, Block of Quartz, Chiseled Quartz Block, Quartz Pillar, Quartz Slab, Quartz Stairs, Dropper, Smooth sandstone, Smooth quartz, Snow (eight layers)
- [x] Items: Nether Brick (item), Nether Quartz
- [x] Entities: Minecart with TNT, Minecart with Hopper, Minecart with Spawner (`/summon spawner_minecart zombie`)
- [x] World generation: Nether Quartz Ore
- [x] Gameplay: Scoreboard (`/scoreboard`: objectives, players, teams; sidebar, list on Tab, below the name)

Changes 1.5 made to older things:
- [x] Redstone signal strength (0 to 15); comparators read containers, jukeboxes, detector rails and command blocks
- [x] Dispensers face six ways, dress players and mobs, light TNT, use bone meal and flint and steel
- [x] Beacons reach 20 / 30 / 40 / 50 blocks; lava runs faster in the Nether, and hides in its rock
- [x] Mineshaft chests are mostly in minecarts
- [x] Skeletons shoot from 15 blocks, faster when close; zombies call each other, see 40 blocks, hit harder when hurt and set you alight when burning; slimes follow the moon; mobs don't stroll over rails
- [x] Fortune on apples, potatoes and carrots; Efficiency only on what the tool is for; creative reaches 5 blocks at mobs
- [x] `/effect` and `/testfor`; death messages say what you were fleeing; renamed containers, command blocks and spawn eggs keep their names
- [x] Inventory dragging, double-click gathering, Q to drop, right-click to wear armour (already there)

Finished after the first 1.5 delivery:
- [x] Fence outlines take in their arms; fence gates line up with fences (inventory too) and are only joined at their sides
- [x] Smooth Lighting Off / Minimum / Maximum; slabs and stairs checked in daylight (they shade like full blocks)
- [x] Chat Settings (size, width, lines, opacity) and Direct Connect remembering the last address
- [x] Players can hit players; "was slain by X using [name]"; team friendly fire and player kill counts
- [x] "See invisible team mates" (they are drawn solid, not see-through)
- [x] The bow is drawn in three stages (hotbar, hand, skeletons) and skeletons hold it upright

- [x] Sword enchantments work on players: Sharpness, Knockback, Fire Aspect (and the sword wears)
- [x] Other players see what you hold, and your bow being drawn
- [x] Knockback pushes players sideways (it only made them hop before)
- [x] Thorns hurts a player who hits or shoots you

### 1.6 Horse Update (Jul 2013)
- [x] Blocks: Carpet, Hay bale, Hardened clay, Block of coal, Stained clay
- [x] Items: Horse armor, Lead, Name tag
- [x] Mobs: Horse, Donkey, Mule, Zombie horse, Skeleton horse
- [x] Gameplay: Status effect (Health Boost and Saturation; /effect takes a level)
- [x] Changes to older things:
  - Golden apple needs gold ingots; Regeneration lasts 10 s, Absorption 90 s; Regeneration heals more slowly
  - Creative players are not fought back against; swords dig nothing in creative
  - Flint and steel wears when lighting TNT; command blocks can't be dug in survival
  - Spawn eggs work on water; boats go where you look, and lily pads break them
  - Zombies can call for help, and spiders can carry a potion effect (hard difficulty)
  - Regional difficulty: places lived in for a long time get better equipped monsters
  - Respiration helps you see under water; ghasts and zombie pigmen don't look alight
  - Tooltips show attack damage and potion effects; creative search shows each item's tab
  - A saddled pig shows its health; villagers make a sound when you trade
  - Comparators read cauldrons and end portal frames; desert village wells stay cobblestone
  - /spreadplayers, /playsound and the naturalRegeneration game rule
  - The horse screen shows a turning picture of your horse
  - Resource packs can replace pictures, sounds and language text (folders or .zip, with pack.mcmeta)
  - Attributes on players, creatures and items (/attribute puts one on the held item)
- Left out: the new launcher (we are not remaking it) and Realms (a paid server service; hosting and
  the dedicated server do that job here).

### 1.7 The Update that Changed the World (Oct 2013)
- [x] Blocks: eight new flowers, the two-block plants (lilac, peony, rose bush, sunflower, tall grass, large fern), packed ice,
  podzol, coarse dirt, infested blocks, red sand, stained glass and panes (16 colours), acacia and dark oak (log, wood,
  planks, leaves, sapling, stairs, slabs)
- [x] Items: salmon, clownfish, pufferfish, cooked salmon, Potion of Water Breathing
- [x] World generation: the new trees and giant spruces, the new biomes and their variants, Amplified on Create World
- [x] Changes to older things:
  - Fishing has fish, treasure and junk, with Lure and Luck of the Sea, and bubbles before a bite
  - Command block minecart (creative; /cartcommand gives the nearest one its command)
  - /setblock, /testforblock, /setworldspawn, /summon at a place, /tellraw, /achievement, /setidletimeout, /time set day and night
  - New advancements and statistics, and scoreboard criteria for both
  - Flint and steel sets off creepers; burning zombies and players are put out by a cauldron
  - Chicken jockeys, baby zombies, jeb_ sheep, witches spawning in the dark
  - Weighted plates count creatures; books can be enchanted; boats steer with A and D
- [x] Stained glass colours the light: sunlight and lamp light passing through take its colour
- [x] Sugar cane takes the grass colour of its biome
- [x] A long fall throws up dust from the ground landed on, more and wider the further the fall; the fog keeps to the
  far quarter of the view
- [x] Thunderstorms darken the sky enough for monsters to spawn by day; on Hard only some zombies (1 in 10) can break
  doors
- [x] Maps in item frames cover the whole block face and join up, with no player markers
- [x] Written books are copied on a crafting grid with books and quills; the original stays, and a copy of a copy
  can't be copied (the generations are from 1.8)
- [x] Witches drink Water Breathing under water, and rarely drop one if killed while it lasts
- [x] A command block minecart has its own editing screen (right-click it; /cartcommand still works)
- Simpler than Minecraft:
  - Dust comes from players and the monsters that take fall damage, not from animals
  - Creatures don't drown here, so the witch's drink has nothing to save them from
- Not done:
  - Held items and creatures are not tinted by stained glass
- Left out: the launcher, Realms, Twitch, server list and networking changes (they do not apply here)

### 1.8 Bountiful Update (Sep 2014)
- [x] Blocks: andesite, diorite, granite (and polished), slime block, barrier, iron trapdoor, prismarine, prismarine bricks,
  dark prismarine, sea lantern, coarse dirt, wet sponge, banners (16 colours, patterns), red sandstone, and fences, gates
  and doors of every wood
- [x] Items: prismarine shard and crystals, raw and cooked mutton and rabbit, rabbit stew, hide and foot, Potion of Leaping
- [x] Mobs: rabbit (and the killer rabbit), endermite, guardian, elder guardian
- [x] Entities: armor stand
- [x] World generation: granite, diorite and andesite underground, ocean monuments, red sandstone under mesas, the
  Customized world type
- [x] Gameplay: spectator mode (done early); enchanting costs lapis and one to three levels, Depth Strider, the anvil's
  rising price
- [x] Changes to older things:
  - Villagers have careers and tiers of offers, give experience, breed only when willing, and farmers harvest and share
  - Pistons drag what is stuck to slime blocks; comparators read cakes and item frames; frames turn their item
  - Daylight sensors invert; buttons go on floors and ceilings; dispensers set down pumpkins and wither skulls
  - Activator rails throw riders off; a Flame arrow lights a TNT cart; stained glass colours a beacon's beam
  - Charged creepers take heads; lightning makes a witch of a villager; iron golems fight every monster but creepers
  - Wolves hunt skeletons; animals and villagers run from a lit creeper; feeding babies hurries them up
  - /fill, /clone, /testforblocks, /title, /particle, /execute, /replaceitem, /worldborder, /difficulty lock,
    /gamerule doEntityDrops
  - The Overpowered advancement and new statistics; coarse dirt and the hoe; sheep drop mutton; a wet sponge dried in a
    furnace fills a bucket; stained clay in desert temples; obsidian in fortress chests
- Simpler than Minecraft:
  - Banner patterns are a smaller set than Minecraft's, and shields come in 1.9
  - A burning rabbit drops its meat raw
  - Villagers don't pick up food thrown to them; only what farmers harvest and share counts
  - The world border has no solid wall: particles show it, and it stops you instead of hurting you
  - Most Customized settings are a shorter list than Minecraft's
- Not done: /blockdata, /entitydata, /stats and /trigger (they work on Minecraft's data tags, which this game doesn't
  have); gamerules reducedDebugInfo, sendCommandFeedback, logAdminCommands and showDeathMessages

### Weather as in Java Edition
- [x] Rain and thunder on their own timers, `/weather ... [seconds]`; sky, clouds, sun, moon and stars fade as in
  Java; rain or snow column by column (none in dry biomes, snow high on mountains); splashes; lightning; sleeping in a
  storm; water freezes in the cold; rain puts out burning creatures; wolves shake dry
- Rain and snow as Java's sheets, farmland wet and dry, and skeleton trap horses came with 1.9

### 1.9 Combat Update (Feb 2016)
- [x] Blocks: Chorus Plant, Chorus Flower, Dragon Head, End Gateway, End Rod, End stone brick, Grass Path, Purpur Block,
  Purpur Pillar, Purpur Slab, Purpur Stairs, Structure Block, Frosted Ice
- [x] Items: Spectral arrow, Tipped Arrow, Beetroot, Beetroot Seeds, Beetroot Soup, Chorus Fruit, Popped Chorus Fruit,
  Splash Water Bottle, Dragon's Breath, Lingering Potion, Shield, Elytra, End crystal, Potion of Luck, Uncraftable potion
- [x] Mobs: Shulker
- [x] Entities: Area Effect Cloud
- [x] World generation: Chorus plants, The End (outer islands, end cities and ships), End Gateway, Superflat ("The
  Void"), igloos
- [x] Gameplay: attack cooldown, sweep attacks, new weapon damage and shields; the offhand; Mending and Frost Walker;
  Glowing, Levitation and Luck; a boat for each wood, with two seats
- Also: skeleton trap horses, rain and snow drawn as sheets, farmland wet and dry
- Also since: shields take banner patterns, farmland is 15/16 of a block and creatures trample it, loot tables,
  mob sizes and command block variants as in 1.9, limited view and hidden hands while rowing
- Finished since: the bow's and fishing rod's hotbar pictures, the small map in the off hand, sounds for knockback,
  thorns, item frames, paintings, leads, armour stands and maps (our own, made for this game), a shorter body while
  sneaking and gliding, redstone wire's outline, the new F3 keys, /particle and /playsound
- Simpler than Minecraft:
  - The shorter body does not change the size you are to arrows and creatures

### 1.10 Frostburn Update (Jun 2016)
- [x] Blocks: Bone block, Magma block, Nether wart block, Red nether bricks, Structure void
- [x] Mobs: Husk, Stray, Polar bear
- [x] World generation: Fossils
- [x] Changes: structure block save, load, corner detection, turning, mirroring and redstone; dispensers hand out shields;
  taiga, savanna-acacia and zombie villages with paths to suit the ground; mesa mineshafts, gold and shallower clay;
  ice plains have only rabbits and polar bears; trees on a few plains; endermen in the Nether, twice the magma cubes;
  hard skeletons shoot burning arrows; witches drink Fire Resistance; fishing rods pull items; chorus fruit and ender
  pearls take you off a mount; three fireworks a craft; stained clay is named Hardened Clay; auto-jump; falling dust;
  F3+G chunk borders; /tp for creatures; structure blocks show their name, air and voids; polar bears rear to strike;
  skeletons shoot the arrows in their off hand (/summon skeleton <x y z> tipped_arrow_poison); two new cave sounds
  (our own); huge mushrooms sometimes twice as tall; /teleport; falling dust particle
- [x] Husks hunger longer in harder country and have raspy voices; strays echo; husk, stray and polar bear egg pictures
- [x] A skeleton's off-hand arrow is seen on it (`self:set_offhand_item`, for any game)
- [x] Fossils: all eight (four skulls, four spines) with Minecraft's bone counts, a tenth missing and a tenth coal
- [x] Data-mode marks in structure files do their job when the world builds them (chest, Chest, Sentry, Elytra);
  loaded by a structure block they stay blocks, as in Minecraft
- Ours, not Mojang's (their files can't be shipped): the fossil layouts and the husk and stray voices

### 1.11 Exploration Update (Nov 2016)
- [x] Blocks: Observer, Shulker box
- [x] Items: Shulker shell, Totem of undying, Explorer map
- [x] Mobs: Llama, Illager, Vindicator, Evoker, Vex (and, early, the Illusioner, which lives in the mansion)
- [x] Entities: Evocation fang
- [x] World generation: Return portals, Woodland mansion (room layouts are our own design)
- [x] Gameplay: Enchantment (Curse of Binding and Curse of Vanishing)
- [~] Changes to things that already existed

Changes done: cartographers, nitwits, the two new game rules, `/locate`, fuels, shields, exhaustion, fishing, sneaking
edges, warnings above the hotbar, village wells, bright durability bars, 256-letter chat, dispensers using spawn eggs and
facing their boats, cauldrons taking water bottles, dyes needed for every banner pattern, taking plants out of flower
pots, name tags on villagers, named withers on their bar, spawn eggs in alphabetical order, Looting on rabbits and
undead horses, cooked fish from burning guardians, fewer skeleton traps, creepers leaving a potion cloud, new splashes.

Changes still missing:
- Blocks other than shulker boxes forget their anvil name when placed
- Elytra on skeletons, zombies and armor stands, and its own equip sound
- Husks avoiding water; new armor stand break sound; arrow crit tag
- "This bed is occupied", "Height limit..." and "Loot not generated" warnings
- End gateway magenta teleport beam, End portal starfield
- Coloured shulkers from `/summon`, shulker eggs on walls and ceilings
- Named ender dragon on its bar, dragon hitboxes
- Anvil break sound (dropped anvils never break here yet)
- Not checked: maps in the End, fishing rods on fences, wither skeleton and zombie villager voices

### 1.12 World of Color (Jun 2017)
- [x] Blocks: Concrete, Concrete Powder, Glazed Terracotta, Bed (16 colours)
- [x] Items: Knowledge Book
- [x] Mobs: Parrot, Illusioner
- [~] Changes to things that already existed

Changes done: advancements (55, in place of achievements), the recipe book, functions, `/recipe`, the new
`/advancement`, the new game rules, saved toolbars, first-steps hints, beds that bounce, note block instruments,
fences and walls joining the backs of stairs, `/give` keeping to stack sizes, F1 hiding toasts, new splashes, credits
from the title screen, fire charges priming TNT minecarts, the largest painting that fits, dye colours of concrete on
maps.

Also done: sounds for the fishing rod, eye of ender, boat oars, drowning, burning, two more cave noises and the
Illusioner (our own, made by tools/make_sounds.py), the end portal's ding and opening, Minecraft's map colours for
concrete and terracotta, the pirate "excitedze" search, and `@e` in commands.

Changes still missing:
- `@e` reaches creatures with `/tp`, `/teleport`, `/kill`, `/testfor` and `/execute`; the other commands act on players only
- Pixel Perfection colours are kept, so wool and dyed blocks did not take 1.12's new colour scheme

### 1.13 Update Aquatic (2018)
- [x] Blocks: Air, Carved pumpkin, Buttons, Pressure plates and Trapdoors of every wood, Stripped logs and wood, Bubble column,
  Seagrass, Kelp, Dried kelp block, Prismarine stairs and slabs, Turtle egg, Coral, Coral blocks and fans (live and dead),
  Shulker box, Sea pickle, Blue ice, Conduit
- [x] Items: Trident, Dried kelp, Scutes, Turtle shell, Turtle Master and Slow Falling potions and arrows, Buckets of fish,
  buried treasure maps, Phantom membrane, Heart of the sea, Nautilus shell, Mushroom blocks and stem, Petrified oak slab,
  the smooth stones
- [x] Mobs: Phantom, Turtle, Cod, Salmon, Pufferfish, Tropical fish, Drowned, Dolphin
- [x] World generation: the warm, lukewarm, cold, frozen and deep oceans, Buried treasure, Coral reefs, Icebergs, Shipwrecks,
  Underwater trenches, Ocean ruins, the Buffet world type (surface, caves or floating islands, with the biomes you pick)
- [~] Gameplay: swimming, waterlogging, the trident's four enchantments, new effects, data packs, `/datapack`, `/bossbar`,
  `/data`, `^` coordinates, `/teleport ... facing`, banner marks on maps, item frames on floors and ceilings, the furnace
  recipe book, underwater sounds and music (our own, made by tools/make_sounds.py)
- [x] Also: the swimming pose on other players, the drowned's outer layer, data packs as zips with advancements and
  structures, selector `nbt=`, F3+I and Shift+F3+I copying, the five End biome names, undead horses ridden under water,
  and a choice of the 1.13 or the older horse model (`/horsemodel`, or Settings > Video)

Changes still missing or simpler:
- Data pack advancements understand the common triggers (tick, inventory, eating, placing, killing, location, dimension,
  sleeping, totem, breeding, taming, impossible); others are named in the log and never fire
- `/data` and F3+I know the tags this game keeps (names, health, age, saddles and the like, chest items), not every
  Minecraft tag. Players can be read, not changed, as in Minecraft
- Not tried in a game yet: Riptide, Channeling, the turtle shell's extra air, the new death messages, rotating or
  mirroring a data pack structure

### 1.14 Village & Pillage (2019)
- [x] Blocks: Bamboo, Flower, Loom, Sign, Slab, Stairs, Wall, Barrel, Bell, Blast furnace, Smoker, Cartography table, Fletching table, Smithing table, Stonecutter, Grindstone, Lectern, Scaffolding, Lantern, Jigsaw block, Sweet berry bush, Campfire, Composter, Note block
- [x] Items: Banner pattern, Crossbow, Suspicious stew, Dye, Sweet berries, Leather horse armor
- [x] Mobs: Mooshrooms, Panda, Pillager, Ravager, Cat, Trader Llamas, Wandering Traders, Fox
- [x] World generation: Bamboo Forests, Village, Zombie Villages
- [x] Gameplay: Illager patrol, Raid, Status effects

Also: villagers take jobs from job site blocks, five levels and the new trading screen, sleeping and gathering at the bell, biome outfits, pillager outposts, Bad Omen, Hero of the Village, the 1.14 advancements, `/loot`, `/schedule`, `/teammsg`.

Also: the jigsaw block, open barrels, the trader's night-time invisibility, ravager riders, victory fireworks, patrols that keep out of the light, data pack loot tables with all of `/loot`, enchanted horse armour, skeleton-only creeper discs, the swamp hut's black cat, splashes and statistics.

Missing or simpler than Minecraft:
- Jigsaw pools are structures saved with a structure block, not data pack template pools. The Generate button is from 1.16 (in 1.14 only world generation used jigsaws), and the game's own villages aren't built with them.
- Data pack loot tables: `copy_nbt` and the explorer-map functions do nothing. Block tables apply when a player mines, not to explosions or pistons. A fishing table only works through `/loot ... fish`, not a real rod.
- Horse armour can only be enchanted with `/give ...{Enchantments:[...]}`, as in Minecraft. Living horses drown when held under water, and Respiration lengthens their breath.
- On a dedicated server, which keeps no light, patrols check for nearby lamps instead of the real light level.

### 1.15 Buzzy Bees (2019)
- [x] Blocks: Beehive, Bee nest, Honey block, Honeycomb block
- [x] Items: Honey bottle, Honeycomb
- [x] Mobs: Bee
- [x] Gameplay: Control (Toggle Sneak and Toggle Sprint, in Settings)

Also: nests on oak and birch trees, pollinating crops, silk-touching a hive with its bees, comparators on hives, the changes to existing things (composter recipe, shift-click into a crafting table, golem repair and cracks, baby spawn eggs on adults, dispensers, and the rest), `/data ... storage`, `/execute if predicate` and `store storage`, data pack predicates, `/schedule ... append`, `/spectate`, the new game rules, anvil and grindstone statistics and the three bee advancements.

Missing or simpler than Minecraft:
- The old `execute <who> <x y z> <command>` form still works too.
- Yiddish, and Mojang's changes to chunk saving and rendering, don't apply to this engine.

### 1.16 Nether Update (2020)
- [x] Blocks: Ancient debris, Basalt, Blackstone, Block of netherite, Chain, Chiseled Nether bricks, Cracked Nether bricks, Crimson and warped fungi, Crimson and warped nylium, Crimson and warped planks, Crimson, Warped roots, Crimson and warped stems, Crying obsidian, Gilded blackstone, Hyphae, Lodestone, Nether gold ore, Nether sprouts, Quartz bricks, Respawn anchor, Shroomlight, Soul campfire, Soul fire, Soul lantern, Soul torch, Soul soil, Target, Twisting vines, Warped wart block, Weeping vines
- [x] Items: Lodestone compass, Music disc, Netherite armor, Netherite, Axe, Hoe, Pickaxe, Shovel, Sword, Netherite ingot, Netherite scrap, Snout banner pattern, Warped fungus on a stick
- [x] Mobs: Hoglin, Piglin, Strider, Zoglin
- [x] World generation: Biome, Structure
- [x] Gameplay: Bartering, Enchanting, Material

Also: the smithing table upgrade, Soul Speed, the four new Nether biomes with their fog, particles and sounds, bastions, ruined portals and Nether fossils, the 1.16 advancements, `/attribute`, `/locatebiome`, `/spreadplayers ... under`, the `forgiveDeadPlayers` and `universalAnger` game rules, F3+N and F3+F4, Game Rules on the Create World screen, Chat Line Spacing, Chat Delay and Entity Distance, data pack smithing recipes, triggers, tags and predicates, and `/effect` on mobs. After 1.16: every effect on mobs, lava and fire hurting them, flowing water and lava carrying creatures and items, Invisible and Fixed item frames, number game rules on Create World, and Nether ambient and "mood" sounds.

Missing or simpler than Minecraft:
- The music disc is "Gilded Stomp", a track of this game's own, not Pigstep. All 1.16 sounds and music are synthesised for this game.
- Warped wood and plants are purple, because Pixel Perfection draws them that way.
- `/attribute` knows max health, movement speed, attack damage, knockback resistance and luck; on mobs only health and speed.
- Every effect can be put on a mob. As in Minecraft, several (haste, nausea, hunger, night vision, luck...) change
  nothing for a mob.
- Item frames are blocks here, not entities: `/data` finds them with `@e[type=item_frame]` or by their position.

### 1.16.2 (2020)
- [ ] Mobs: Piglin brute

### 1.17 Caves & Cliffs, part 1 (2021)
- [ ] Blocks: Amethyst bud, Amethyst cluster, Azalea, Azalea leaves, Block of amethyst, Block of copper, Block of raw metal, Budding amethyst, Calcite, Candle, Cave vines, Cobbled deepslate, Copper ore, Cut copper, Cut copper slab, Cut copper stairs, Deepslate, Ore, Dripleaf, Dripstone block, Glow item frame, Glow lichen, Hanging roots, Infested deepslate, Light block, Lightning rod, Moss block, Moss carpet, Pointed dripstone, Potted azalea, Powder snow, Rooted dirt, Sculk sensor, Smooth basalt, Spore blossom, Tinted glass, Tuff
- [ ] Items: Amethyst shard, Bucket of axolotl, Bundle, Copper ingot, Glow berries, Glow ink sac, Powder snow bucket, Raw copper, Raw gold, Raw iron, Spyglass
- [ ] Mobs: Axolotl, Glow squid, Goat
- [ ] Entities: Marker
- [ ] World generation: Amethyst geode, Azalea tree, Dripstone caves, Lush caves

### 1.18 Caves & Cliffs, part 2 (2021)
- [ ] Items: Otherside
- [ ] World generation: Caves, Mountains, Ore vein, Upgrading of old worlds

### 1.19 The Wild Update (2022)
- [ ] Blocks: Froglight, Frogspawn, Mangrove leaves, Mangrove log, Mangrove planks, Mangrove propagule, Mangrove roots, Mangrove wood, Mud, Mud bricks, Muddy mangrove roots, Packed mud, Reinforced deepslate, Sculk, Sculk catalyst, Sculk shrieker, Sculk vein
- [ ] Items: Bucket of tadpole, Disc fragment, Echo shard, Goat horn, Mangrove boat, Music disc, Recovery compass
- [ ] Mobs: Allay, Frog, Tadpole, Warden
- [ ] Entities: Boat with chest, Painting
- [ ] World generation: Ancient city, Upgrading of old worlds
- [ ] Gameplay: Enchanting, Status effect

### 1.20 Trails & Tales (2023)
- [ ] Blocks: Bamboo mosaic, Bamboo planks, Block of bamboo, Calibrated sculk sensor, Cherry leaves, Cherry log, Cherry planks, Cherry sapling, Chiseled bookshelf, Decorated pot, Hanging sign, Piglin head, Pink petals, Pitcher plant, Sniffer egg, Suspicious gravel, Suspicious sand, Torchflower
- [ ] Items: Brush, Music disc, Pitcher pod, Pottery sherd, Smithing template, Torchflower seeds
- [ ] Mobs: Camel, Sniffer
- [ ] Entities: Cherry boat, Bamboo raft
- [ ] World generation: Cherry, Trail ruins

### 1.20.5 Armored Paws (2024)
- [ ] Items: Armadillo scute, Wolf armor
- [ ] Mobs: Armadillo, Wolf
- [ ] Gameplay: Creative, Effect, Enchantments

### 1.21 Tricky Trials (2024)
- [ ] Blocks: Chiseled copper, Chiseled tuff, Copper bulb, Copper door, Copper grate, Copper trapdoor, Crafter, Heavy core, Ominous trial spawner, Ominous vault, Polished tuff, Trial spawner, Tuff bricks, Tuff slab, Tuff stairs, Tuff wall, Vault
- [ ] Items: Arrow of Infestation, Arrow of Oozing, Arrow of Weaving, Arrow of Wind Charging, Banner pattern, Breeze rod, Mace, Music disc, Painting, Ominous bottle, Ominous trial key, Potion of Infestation, Potion of Oozing, Potion of Weaving, Potion of Wind Charging, Pottery sherd, Smithing template, Trial explorer map, Trial key, Wind charge
- [ ] Mobs: Bogged, Breeze
- [ ] Entities: Wind charge
- [ ] World generation: Trial chambers
- [ ] Gameplay: Effect, Enchantments, Ominous event

### 1.21.2 Bundles of Bravery (2024)
- [ ] Items: Banner pattern, Bundle
- [ ] Mobs: Dolphin, Glow squid, Squid, Salmon

### 1.21.4 The Garden Awakens (2024)
- [ ] Blocks: Creaking heart, Eyeblossom, Pale hanging moss, Pale moss block, Pale moss carpet, Pale oak leaves, Pale oak log, Pale oak planks, Pale oak sapling, Resin clump, Block of resin, Resin bricks
- [ ] Items: Resin brick
- [ ] Mobs: Creaking
- [ ] Entities: Pale oak boat
- [ ] World generation: Pale oak, Pale garden, Pale moss patch

### 1.21.5 Spring to Life (2025)
- [ ] Blocks: Leaf litter, Wildflowers, Bush, Firefly bush, Cactus flower, Short dry grass, Tall dry grass, Test block, Test instance block
- [ ] Items: Blue egg, Brown egg
- [ ] World generation: Fallen tree

### 1.21.6 Chase the Skies (2025)
- [ ] Blocks: Dried ghast
- [ ] Items: Harness, Music disc
- [ ] Mobs: Happy ghast
- [ ] Gameplay: Locator bar

### 1.21.9 The Copper Age (2025)
- [ ] Blocks: Copper bars, Copper chain, Copper chest, Copper golem statue, Copper lantern, Copper torch, Lightning rod, Shelf
- [ ] Items: Copper armor, Copper horse armor, Copper nugget, Copper tools
- [ ] Mobs: Copper golem
- [ ] Entities: Mannequin

### 1.21.11 Mounts of Mayhem (2025)
- [ ] Items: Nautilus armor, Netherite horse armor
- [ ] Mobs: Nautilus, Parched, Zombie nautilus
- [ ] Gameplay: Effect, Enchantments

### 26.1 Tiny Takeover (2026)
- [ ] Blocks: Golden dandelion

### 26.2 Chaos Cubed (2026)
- [ ] Blocks: Cinnabar, Potent sulfur, Sulfur, Sulfur spike
- [ ] Items: Bucket of sulfur cube, Music disc "Bounce"
- [ ] Mobs: Sulfur cube
- [ ] World generation: Sulfur spring

### 26.3 Wilderness Bound (2026)
- [ ] Blocks: Concrete stairs, Slabs, Poplar family of blocks, Red shrub, Shelf mushroom, Straw bed, Wool stairs
- [ ] Items: Explorer map
- [ ] Entities: Cushion, Poplar boat
- [ ] World generation: Poplar tree, Abandoned camp

### 26.4 Deep Freeze (2026)
- [ ] Blocks: Brittle ice, Polished calcite, Polished calcite bricks, Chiseled packed ice, Chiseled soulshale, Ice crystal, Icicle, Packed ice bricks, Snow bricks
- [ ] Items: Arrow of Freezing, Ice ball, "Flurry" music disc, Potion of Freezing
- [ ] Mobs: Frostbite
- [ ] World generation: Crevasse, Ice caves
- [ ] Gameplay: Effect

## Engine work done along the way (for every game)

- [x] (1.13) Waterlogging for any block that asks, currents, swimming, per-biome water colour, LBMs on newly made chunks. Fixed: one number as a particle `spread` was ignored, and plants showed a thin cross above them
- [x] (1.14) `platform` blocks, `engine.set_plant_waterlogging`, furnaces that only cook some things. Fixed: turned see-through blocks such as vines were drawn as water
- [x] (1.15) Blocks that slow or stop you (`speed_factor`, `jump_factor`, `wall_slide`), `engine.register_gamerule`, Toggle Sneak and Toggle Sprint, `self.natural` on mobs that spawned by themselves, `effects.keep_hidden`, `advancements.has_criterion`
- [x] (1.16) Model animation and pictures that move on blocks, `float_depth`, `despawn_distance`, `set_max_health`, `set_speed_factor`, `set_push_rule`, `set_path_through`, `texture_variants`, chat spacing and delay, entity distance, `on_debug_key` for F3+N and F3+F4
- [x] Block rules: what the engine guesses about a block is data a game can change
- [x] `chunk:keep_caves_out`: caves leave a generator's buildings alone
- [x] Hold-to-use items (`consumables`) and posing the item in the hand
- [x] Fog veil, pause menu a game can redraw, texture packs switched and stacked in game, zipped packs
- [x] Removed: Minecraft texture-name translation
- [x] Glint on any item a game chooses (`engine.add_glint_rule`)
- [x] Placed models can be tilted, stretched, lit, tinted and see-through (`engine.set_model_transform`)
- [x] Game modes hold in singleplayer too; spectators are unseen and have no hotbar; a game picks the modes Create World offers
- [x] How much spawns is the game's choice (`entities.set_spawning`)
- [x] Difficulty library (`difficulty`), and extra choices a game can add to Create World
- [x] Vitals library (`vitals`): hunger rules and animated heart and food bars
- [x] Effect icons any game can switch on (`effects.draw_icons`)
- [x] A game can darken the sky light (`entities.set_sky_darkness`), draw pictures it makes itself
  (`engine.set_picture`) and draw behind the HUD (`render_hud_under`)
- [x] Shader packs, stage one: packs change the finished picture, with their own sliders and switches, on OpenGL
  and Vulkan, for every game (docs/SHADER_PACKS.md). Two packs included: Warm Film and Cartoon Outlines
- [x] Shader packs, stage two: packs can change water, waving leaves and plants, and how sun shadows look.
  A third pack is included: Lively World. This is the last shader pack stage for now

- [x] Auto-jump shows in the settings only when a game enables it; signs can have different properties
- [~] Shipping one game inside the engine (docs/guides/product_build.md): the game is packed into the program, mods,
  online content, packs and multiplayer are switches fixed at build time, and multiplayer only joins copies of the same
  game. Checked on Linux with Mineclonia as the game. Not yet: the Windows build and script, the LAN list filter,
  two such games with different ids, sound, and Craft & Ruin packed
- [x] The game pack code is now connected to the engine (it was there but never used)

## Two players
Checked with a scripted second player, both hosted and on a dedicated server, all on one computer. Fixed: chests
and furnaces, boats and minecarts, riding, saddles, jukebox, beds, block drops, the Nether, and a guest's
inventory, armour and health being lost on leaving.
Every new feature from here on needs checking with a second player too.

## How we work
One update at a time: nothing from a later version goes in early unless asked for. Each step can be played.
Before each milestone, check its list here against the wiki page.

Mineclonia sounds: see tools/get_mineclonia_sounds.ps1. Drag a Mineclonia folder or zip onto
tools/get_mineclonia_sounds.bat to copy its sounds in; the mobs then make noises.

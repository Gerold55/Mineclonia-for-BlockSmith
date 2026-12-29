-- Emeralds (1.3): the ore (deep under mountains, one block at a time: mcl_mapgen), the gem villagers trade in, and its block.
mcl.item("emerald", "Emerald")
engine.register_block("emerald_ore", 1, 1, 1, "mcl_emerald_ore.png", nil, {
    description = "Emerald Ore", hardness = 3, tool = "pickaxe", needs_tool = true, harvest_level = 2, drops = "emerald",
    groups = { stone = 1, ore = 1 },
})
engine.register_block("emerald_block", 1, 1, 1, "mcl_emerald_block.png", nil, {
    description = "Block of Emerald", hardness = 5, tool = "pickaxe", needs_tool = true, harvest_level = 2,
})
mcl.shaped("emerald_block", 1, { "eee", "eee", "eee" }, { e = "emerald" })
mcl.shaped("emerald", 9, { "b" }, { b = "emerald_block" })
registry.on_mods_loaded(function()
    mcl.creative_add("Building Blocks", { "emerald_block" })
    mcl.creative_add("Natural Blocks", { "emerald_ore" })
    mcl.creative_add("Ingredients", { "emerald" })
end)

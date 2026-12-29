-- Spawn eggs (1.1). Creative inventory only; using one on a block makes its creature there.
local KINDS = {
    { "blaze", "Blaze" },
    { "cave_spider", "Cave Spider" },
    { "chicken", "Chicken" },
    { "cow", "Cow" },
    { "creeper", "Creeper" },
    { "enderman", "Enderman" },
    { "donkey", "Donkey" },
    { "ghast", "Ghast" },
    { "horse", "Horse" },
    { "magma_cube", "Magma Cube" },
    { "mooshroom", "Mooshroom" },
    { "ocelot", "Ocelot" },
    { "pig", "Pig" },
    { "sheep", "Sheep" },
    { "silverfish", "Silverfish" },
    { "skeleton", "Skeleton" },
    { "slime", "Slime" },
    { "spider", "Spider" },
    { "squid", "Squid" },
    { "villager", "Villager" },
    { "wolf", "Wolf" },
    { "zombie", "Zombie" },
    { "zombie_pigman", "Zombified Piglin" },
}

local known, names = {}, {}
function mcl.add_spawn_egg(kind, title)          -- (a mod that brings a creature brings its egg)
    local k = { kind, title }
    local item = "spawn_egg_" .. k[1]
    mcl.item(item, k[2] .. " Spawn Egg")
    known[k[1]], names[#names + 1] = true, item
    engine.register_item_use(item, function(pointed)
        local a = pointed and pointed.above
        local f = pointed and pointed.fluid                     -- (1.6: on water too)
        if f then a = { x = f.x, y = f.y + 1, z = f.z } end
        if not a or pointed.repeat_click then return false end
        -- (1.5) an egg renamed at an anvil gives its creature that name
        local meta = hotbar.get_slot_meta and hotbar.get_slot_meta(hotbar.get_active_slot()) or ""
        mcl.ask_world("spawn_egg", k[1], a.x, a.y, a.z, tools.read_data(meta or "").name or "")
        engine.swing_hand()
        return true
    end)
    if registry.loaded_eggs then mcl.creative_add("Ingredients", { item }) end
end
for _, k in ipairs(KINDS) do mcl.add_spawn_egg(k[1], k[2]) end
registry.loaded_eggs = true
mcl.creative_add("Ingredients", names)

function mcl.world_cmd.spawn_egg(who, kind, x, y, z, name)
    if not known[kind] or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5, 10) then return end
    mcl.placing = true                                   -- (put there, not spawned by chance)
    local e = entities.spawn("mcl:" .. kind, x + 0.5, y + 0.05, z + 0.5)
    mcl.placing = nil
    if not e then return end
    if type(name) == "string" and name ~= "" then
        e.data.name = name:sub(1, 40)
        e:set_nametag(e.data.name)
    end
    if not mcl.player_creative(who) then mcl.tell(who, "use_held", "spawn_egg_" .. kind) end
end

-- a named creature is named in the death message too
local hurt = entities.damage_player
function entities.damage_player(who, amount, reason, attacker, ...)
    if type(attacker) == "number" then
        local e = entities.get(attacker)
        if e and e.data and e.data.name then reason = "The " .. e.data.name .. " got you" end
    end
    return hurt(who, amount, reason, attacker, ...)
end

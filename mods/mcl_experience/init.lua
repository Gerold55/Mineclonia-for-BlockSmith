-- Experience, critical hits and status effects. The engine does the work (lualib/experience.lua, criticals.lua,
-- effects.lua); this says how Mineclonia uses them. The numbers are Minecraft's.
local dead = {}                 -- players on the death screen: the orbs they dropped wait for them
experience.enable{                                        -- (1.8: the library's own curve is Minecraft's since 1.8)
    can_collect = function(player) return not dead[player] end,
    orb_model = "mcl_orb.geo.json", orb_texture = "mcl_orb.png", orb_scale = 0.3,
    on_collect = function(player) mcl.tell(player, "orb") end }
function mcl.game_cmd.orb() mcl.sound("item_drop_pickup", nil, 0.4, 1.6) end

particles.register("mcl:crit", { texture = "mcl_crit.png", life = 0.45, size = 0.12, gravity = 6, amount = 10, glow = true,
    velocity = { 0, 1.5, 0 }, velocity_spread = { 2.5, 1.5, 2.5 }, spread = 0.3 })
criticals.enable{ multiplier = 1.5, particle = "mcl:crit",
    on_critical = function(_, id)                                             -- (1.9: a critical hit is heard)
        local e = id and entities.get and entities.get(id)
        if e then mcl.sound("mcl_criticals_hit", { e:get_pos() }, 0.7) end
    end }

-- ---- experience from creatures: only when a player kills them ----
local WORTH = { zombie = 5, skeleton = 5, creeper = 5, spider = 5, silverfish = 5, cave_spider = 5, enderman = 5,
                cow = { 1, 3 }, mooshroom = { 1, 3 }, pig = { 1, 3 }, sheep = { 1, 3 }, chicken = { 1, 3 }, wolf = { 1, 3 }, squid = { 1, 3 } }
function mcl.mob_experience(kind, self)
    if kind == "slime" or kind == "magma_cube" then return self.data.size or 1 end
    local w = WORTH[kind]
    if type(w) == "table" then return math.random(w[1], w[2]) end
    return w or 0
end
for name, def in pairs(entities._defs) do
    local kind = name:match("^mcl:([%a_]+)$")
    if kind and (WORTH[kind] or kind == "slime" or kind == "magma_cube") then
        local death = def.on_death
        def.on_death = function(self, killer, ...)
            local keep = death and death(self, killer, ...)
            if not keep and killer and killer ~= "" and not (self.baby or self.data.baby) then
                local x, y, z = self:get_pos()
                experience.drop(x, y, z, mcl.mob_experience(kind, self))
            end
            return keep
        end
    end
end

-- ---- ...from ores (only with a pickaxe good enough to get something out of them) and fishing ----
local ORES = { coal_ore = { 0, 2, 1 }, diamond_ore = { 3, 7, 3 }, lapis_ore = { 2, 5, 2 }, redstone_ore = { 1, 5, 3 },
               redstone_ore_lit = { 1, 5, 3 }, emerald_ore = { 3, 7, 3 }, nether_quartz_ore = { 2, 5, 0 }, nether_gold_ore = { 0, 1, 1 } }
local TIER = { wooden = 1, wood = 1, golden = 1, gold = 1, stone = 2, iron = 3, diamond = 4, netherite = 5 }
-- what each joined player is holding (their own game says), for the ore check
local wield, told = {}, nil
function mcl.world_cmd.wield(who, item) wield[who] = tostring(item) end
events.on("update", function()
    if engine.is_authority() or not engine.is_in_game() then told = nil return end
    local item = hotbar.get_slot(hotbar.get_active_slot()) or ""
    if item ~= told then told = item; mcl.ask_world("wield", item) end
end)

events.on("block_broken", function(e)
    local ore = ORES[e.block]
    if not ore or not engine.is_authority() or mcl.player_creative(e.player)
       or engine.get_shared("gamerule.doTileDrops") == "false" then return end
    local item = mcl.mine(e.player) and hotbar.get_slot(hotbar.get_active_slot()) or wield[e.player] or ""
    local tier = item:find("pickaxe") and (TIER[item:match("^(%a+)_")] or TIER[item:match("_(%a+)$")] or 1) or 0
    if tier < ore[3] then return end
    experience.drop(e.x + 0.5, e.y + 0.3, e.z + 0.5, math.random(ore[1], ore[2]))
end)
function mcl.world_cmd.fished(who)
    local x, y, z = mcl.player_pos(who)
    if x then experience.drop(x, y + 1, z, math.random(1, 6)) end
end

function mcl.world_cmd.died(who, x, y, z)
    dead[who] = true
    if type(x) == "number" then experience.death_drop(who, x, y, z) end
end
function mcl.world_cmd.respawned(who) dead[who] = nil end

-- ---- status effects ----
effects.save = false            -- kept with the player's health below, so a guest keeps theirs too
function effects.heal_fn(player, amount) if player == engine.get_player_name() then mcl.heal(amount) end end
function effects.damage_fn(player, amount, reason)           -- poison never kills
    if player == engine.get_player_name() and mcl.player.hp > 1 then mcl.damage(math.min(amount, mcl.player.hp - 1), "You were poisoned") end
end
effects.register("mcl:hunger", { title = "Hunger", color = { 0.45, 0.55, 0.2 }, harmful = true, tick_every = 1,
    on_tick = function(c) mcl.exhaust(0.1 * c.level) end })
-- wither: like poison, but it can kill (black hearts). absorption: the golden hearts of a golden apple.
effects.register("mcl:wither", { title = "Wither", color = { 0.2, 0.18, 0.18 }, harmful = true, tick_every = 2,
    on_tick = function(c) if c.player == engine.get_player_name() then mcl.damage(c.level, "You withered away") end end })
effects.register("mcl:resistance", { title = "Resistance", color = { 0.6, 0.55, 0.65 } })
-- (1.7) nausea: the view sways and swims
effects.register("mcl:nausea", { title = "Nausea", color = { 0.33, 0.11, 0.29 }, harmful = true })
effects.register("mcl:absorption", { title = "Absorption", color = { 0.95, 0.75, 0.2 },
    on_remove = function(c) if c.player == engine.get_player_name() and mcl.player then mcl.player.absorption = 0 end end })

function mcl.effects_text()
    local out = {}
    for _, e in ipairs(effects.list()) do out[#out + 1] = string.format("%s|%d|%.1f", e.id, e.level, e.remaining) end
    return table.concat(out, ";")
end
function mcl.effects_restore(text)
    effects.clear()
    for id, level, left in (text or ""):gmatch("([^;|]+)|(%d+)|([%d%.]+)") do
        if effects.get_def(id) and tonumber(left) > 0 then effects.apply(nil, id, { level = tonumber(level), duration = tonumber(left) }) end
    end
end

chat.register_command("xp", "/xp <points>|<levels>L", "Gives experience points or levels (creative)")
chat.register_command("effect", "/effect hunger|poison|regeneration|wither|absorption|health_boost|saturation|clear [level]", "Puts a status effect on you (creative)")
function mcl.world_cmd.xp(who, n, levels)
    if type(n) ~= "number" or not mcl.player_creative(who) then return end
    if levels then experience.add_levels(who, math.max(-10000, math.min(n, 10000)))
    else experience.add(who, math.max(0, math.min(n, 100000))) end
end
-- (1.11) the structures /locate knows, by the names the game gives them; biomes and ravines too
local STRUCTURES = { endcity = "EndCity", fortress = "Fortress", mansion = "Mansion", mineshaft = "Mineshaft",
    monument = "Monument", stronghold = "Stronghold", temple = "Temple", village = "Village",
    bastion_remnant = "Bastion Remnant", nether_fossil = "Nether Fossil", ruined_portal = "Ruined Portal" }
local TEMPLES = { "temple", "witch_hut", "igloo" }          -- (all of them count as temples)
chat.register_command("locate", "/locate EndCity|Fortress|Mansion|Mineshaft|Monument|Stronghold|Temple|Village|Shipwreck|Ocean_Ruin|Buried_Treasure|<biome>|ravine",
    "Says where the nearest one is (creative)")
local function dimension() return dimensions and dimensions.current and dimensions.current() or "overworld" end
local function nearest_city(x, z)
    local C = mcl.end_city
    if not C then return end
    local rx, rz, best, bx, bz = math.floor(x / C.region), math.floor(z / C.region), math.huge, nil, nil
    for dx = -8, 8 do
        for dz = -8, 8 do
            local c = C.of(rx + dx, rz + dz)
            local d = c and (c.x - x) ^ 2 + (c.z - z) ^ 2
            if d and d < best then best, bx, bz = d, c.x, c.z end
        end
    end
    return bx, bz
end
local function locate(what, x, z, tell)
    local say = tell or function(t) chat.send(t, 1, 1, 0.6) end
    local key = what:lower()
    local label = STRUCTURES[key]
    local structure = label or (mcl.structure_names or {})[key]
    local known = structure or key == "ravine"
    for _, b in ipairs(mapgen_biomes or {}) do known = known or b == key end
    if not known then
        return say("Locate what? EndCity, Fortress, Mansion, Mineshaft, Monument, Stronghold, Temple, Village, Shipwreck, Ocean_Ruin, Buried_Treasure, ravine, "
            .. table.concat(mapgen_biomes or {}, ", "))
    end
    label = label or what
    if not x then x, _, z = engine.get_player_position() end
    x, z = math.floor(x), math.floor(z)
    local bx, bz, by
    local dim = dimension()
    local nether = key == "fortress" or key == "bastion_remnant" or key == "nether_fossil"
    local here
    if key == "endcity" then here = dim == "mcl:end"
    elseif key == "ruined_portal" then here = dim == "overworld" or dim == "mcl:nether"
    elseif nether then here = dim == "mcl:nether" or key == "fortress" and dim ~= "mcl:end"
    else here = dim == "overworld" end
    if here then
        if key == "endcity" then bx, bz = nearest_city(x, z)
        elseif key == "temple" then
            local best = math.huge
            for _, t in ipairs(TEMPLES) do
                local tx, tz, ty = mcl.locate_structure(t, x, z)
                if tx and (tx - x) ^ 2 + (tz - z) ^ 2 < best then best, bx, bz, by = (tx - x) ^ 2 + (tz - z) ^ 2, tx, tz, ty end
            end
        elseif structure then bx, bz, by = mcl.locate_structure(key, x, z)
        else bx, bz = mapgen_locate(key, x, z) end
    end
    if not bx then return say("Unable to locate any " .. label .. " feature") end
    say(string.format("Located %s at %d %s %d", label, bx, by and tostring(by) or "(y?)", bz))
end

-- (for command blocks: what /locate says from x, z)
function mcl.locate_text(what, x, z)
    local said = ""
    locate(tostring(what), x, z, function(t) said = t end)
    return said
end

local previous_chat = on_chat_command
function on_chat_command(text, ...)
    local what = text:match("^/?locate%s*([%a_]*)$")
    if what and engine.is_creative() then locate(what) return true end
    local n, levels = text:match("^/?xp%s+(%-?%d+)([lL]?)%s*$")              -- (/xp 30 points, /xp 5L levels)
    if n then mcl.ask_world("xp", tonumber(n), levels ~= "") return true end
    local e, level = text:match("^/?effect%s+([%a_]+)%s*(%d*)")
    if e and engine.is_creative() then
        if e == "clear" then effects.clear() return true end
        level = math.max(1, math.min(10, tonumber(level) or 1))
        if e == "absorption" then mcl.body:absorb(4 * level) end
        local ours = e == "hunger" or e == "wither" or e == "absorption" or e == "resistance" or e == "fire_resistance"
            or e == "health_boost" or e == "saturation" or e == "nausea" or e == "water_breathing"
        e = (ours and "mcl:" or "base:") .. e
        if effects.get_def(e) then effects.apply(nil, e, { duration = e == "mcl:saturation" and 2 or 30, level = level }) return true end
    end
    if previous_chat then return previous_chat(text, ...) end
    return false
end

-- ---- effect icons, as in Minecraft: boxes at the top right, and a list with the times beside the inventory ----
effects.show_hud = false
effects.look = { icon = 18,
    box = { image = "mcl_effect_sheet.png", u = 141, v = 166, w = 24, h = 24 },
    row = { image = "mcl_effect_sheet.png", u = 0, v = 166, w = 120, h = 32 } }
local ICON_OF = { ["base:speed"] = "speed", ["base:slowness"] = "slowness", ["base:jump_boost"] = "jump_boost", ["base:slow_falling"] = "slow_falling", ["base:haste"] = "haste", ["base:regeneration"] = "regeneration", ["base:poison"] = "poison", ["mcl:hunger"] = "hunger", ["mcl:wither"] = "wither", ["mcl:absorption"] = "absorption", ["mcl:resistance"] = "resistance", ["mcl:strength"] = "strength", ["mcl:weakness"] = "weakness", ["mcl:fire_resistance"] = "fire_resistance", ["mcl:nausea"] = "nausea", ["mcl:water_breathing"] = "water_breathing" }
local iconed = {}
local function give_icons()                  -- (some are registered by mods that load later)
    for id, name in pairs(ICON_OF) do
        if not iconed[id] and effects.get_def(id) then
            iconed[id] = true
            effects.override(id, { icon = "mcl_effect_" .. name .. ".png" })
        end
    end
end
local swaying, sway_wait = false, 0
local before_sway = on_update
function on_update(dt, ...)
    if before_sway then before_sway(dt, ...) end
    if not (camera and camera.shake) then return end
    if mcl.playing() and effects.has(nil, "mcl:nausea") then
        sway_wait = sway_wait - (dt or 0)
        if sway_wait <= 0 then
            swaying, sway_wait = true, 0.25
            camera.shake(0.35, { frequency = 1.4, max_roll = 9, max_angle = 3, max_move = 0.06, decay = 1 })
        end
    elseif swaying then
        swaying = false                                  -- (back to the shake explosions expect)
        camera.shake(0, { frequency = 18, max_roll = 3, max_angle = 4, max_move = 0.25, decay = 1.2 })
    end
end
local icon_hud = render_hud
function render_hud(W, H, ...)
    if icon_hud then icon_hud(W, H, ...) end
    give_icons()
    local _, _, hw = hotbar.get_rect(W, H)
    if hw then effects.draw_icons(W, H, hw / 182) end
end

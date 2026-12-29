-- 1.13's things from the sea that aren't blocks: the trident and its four enchantments, the turtle shell, and
-- the treasures the conduit is made from.

local floor, max, sqrt, rad, deg = math.floor, math.max, math.sqrt, math.rad, math.deg

mcl.item("scute", "Scute")
mcl.item("nautilus_shell", "Nautilus Shell")
mcl.item("heart_of_the_sea", "Heart of the Sea")
mcl.item("phantom_membrane", "Phantom Membrane")

-- ---- the turtle shell: a helmet that holds your breath for ten seconds more ----
mcl.item("turtle_helmet", "Turtle Shell")
mcl.stack_size.turtle_helmet = 1
mcl.armor.add("turtle_helmet", 1, 2, "mcl_armor_turtle_helmet_1.png")
mcl.armor.set_durability("turtle_helmet", 275)
mcl.shaped("turtle_helmet", 1, { "sss", "s s" }, { s = "scute" })

local shell_wait = 0
events.on("update", function(ev)
    if not engine.is_in_game() or (engine.is_server and engine.is_server()) then return end
    shell_wait = shell_wait - (ev and ev.dt or 0)
    if shell_wait > 0 then return end
    shell_wait = 0.25
    local head = mcl.armor.slot(1).get()
    local state = head and head.name == "turtle_helmet" and engine.get_player_state and engine.get_player_state()
    if state and state.head_fluid ~= "water" then     -- topped up in the air, counting down once under
        effects.apply(nil, "mcl:water_breathing", { level = 1, duration = 10, source = "turtle" })
    end
end)

-- ---- the trident ----
tools.register_type("trident", { damage = 8, wear_per_hit = 1, wear_per_dig = 2 })
tools.register{ name = "trident", type = "trident", durability = 250, image = "mcl_trident.png" }
engine.override_block("trident", { description = "Trident" })
mcl.stack_size.trident = 1

mcl.aquatic = mcl.aquatic or {}
for _, n in ipairs({ "squid", "guardian", "elder_guardian", "turtle", "cod", "salmon", "pufferfish",
                     "tropical_fish", "dolphin" }) do mcl.aquatic["mcl:" .. n] = true end

local function levels(meta) return enchantments.read(meta or "") or {} end

-- a throw wears it by one (Unbreaking may spare it): the meta to carry on with, or nil when it breaks
local function worn(meta)
    local lv = levels(meta)
    if lv.unbreaking and math.random() < lv.unbreaking / (lv.unbreaking + 1) then return meta end
    local used = (tonumber(tools.get_data(meta, "wear")) or 0) + 1
    if used >= 250 then return nil end
    return tools.with_data(meta, "wear", used)
end

entities.register("mcl:thrown_trident", {
    model = "mcl_trident.geo.json", texture = "mcl_trident_entity.png", hitbox = { 0.25, 0.25 }, health = 1000,
    gravity = false, collides = false, solid = false, pushable = false, knockback = false, despawn = false,
    on_punch = function() return true end,
    on_save = function(self) return self.data end,
    on_spawn = function(self, data)
        if type(data) == "table" then for k, v in pairs(data) do self.data[k] = v end end
        self.age = 0
    end,
    on_step = function(self, dt)
        local d = self.data
        local x, y, z = self:get_pos()
        local lv = levels(d.meta)
        self.age = self.age + dt
        local function face(fx, fy, fz)
            local l = sqrt(fx * fx + fy * fy + fz * fz)
            if l < 0.01 then return end
            self:set_yaw(deg(math.atan(fz / l, fx / l)))
            if self.set_rotation then self:set_rotation(-deg(math.asin(max(-1, math.min(1, fy / l)))), 0) end
        end
        local function hand_back(who)
            mcl.tell(who, "got_trident", d.meta or "")
            self:remove()
        end
        if d.state == "return" then                        -- Loyalty: back to the hand that threw it
            local px, py, pz = mcl.player_pos(d.owner)
            if not px then d.state = "stuck" return end
            local dx, dy, dz = px - x, py + 1.2 - y, pz - z
            local l = sqrt(dx * dx + dy * dy + dz * dz)
            if l < 1.3 then hand_back(d.owner) return end
            local step = math.min(l, (8 + 7 * (lv.loyalty or 1)) * dt)
            self:set_pos(x + dx / l * step, y + dy / l * step, z + dz / l * step)
            face(-dx, -dy, -dz)
            return
        end
        if d.state == "stuck" then
            if (lv.loyalty or 0) > 0 and mcl.player_pos(d.owner) then d.state = "return" return end
            if d.mob then if self.age > 4 then self:remove() end return end     -- (a drowned's: nobody's to keep)
            local owner_here = mcl.player_pos(d.owner) ~= nil
            for _, p in ipairs(entities.get_players()) do
                if (p.name == d.owner or not owner_here) and self.age > 0.5
                   and (p.x - x) ^ 2 + (p.y + 0.6 - y) ^ 2 + (p.z - z) ^ 2 < 3 then hand_back(p.name) return end
            end
            if self.age > 300 then self:remove() end
            return
        end
        -- in flight
        local steps = max(1, math.ceil(sqrt(d.vx ^ 2 + d.vy ^ 2 + d.vz ^ 2) * dt / 0.4))
        local h = dt / steps
        for _ = 1, steps do
            d.vy = d.vy - 20 * h
            local nx, ny, nz = x + d.vx * h, y + d.vy * h, z + d.vz * h
            local block = engine.get_block_name(floor(nx), floor(ny), floor(nz))
            local def = block ~= "air" and engine.get_block_def(block)
            if def and def.solid then
                self:set_pos(x, y, z)
                face(d.vx, d.vy, d.vz)
                d.state, self.age = "stuck", 0
                mcl.sound("mcl_bows_hit_other", { x, y, z }, 0.8, 0.7)
                return
            end
            x, y, z = nx, ny, nz
            if not d.dealt then
                local target, who
                for _, e in ipairs(entities.in_radius(x, y, z, 4)) do
                    if e.id ~= self.id and e.id ~= d.owner_id and e.name ~= "__item" and e.name:find("^mcl:")
                       and e.name ~= "mcl:thrown_trident" and e.name ~= "mcl:effect_cloud" then
                        local w, hh = entities.hitbox(e.name)
                        local ex, ey, ez = e:get_pos()
                        if math.abs(x - ex) <= w / 2 + 0.3 and math.abs(z - ez) <= w / 2 + 0.3
                           and y >= ey - 0.3 and y <= ey + hh + 0.3 then target = e break end
                    end
                end
                if not target then
                    for _, p in ipairs(entities.get_players()) do
                        if p.name ~= d.owner and (p.x - x) ^ 2 + (p.y + 0.9 - y) ^ 2 + (p.z - z) ^ 2 < 0.6 then who = p break end
                    end
                end
                if target or who then
                    local tx, ty, tz = x, y, z
                    if target then
                        tx, ty, tz = target:get_pos()
                        local hurt = 8 + (mcl.aquatic[target.name] and 2.5 * (lv.impaling or 0) or 0)
                        target:damage(hurt, d.owner)
                        if d.owner and mcl.grant then mcl.grant(d.owner, "adventure/throw_trident") end
                    else
                        entities.damage_player(who.name, 8, "was impaled by " .. (d.owner and d.owner ~= "" and d.owner or "Drowned"), nil,
                            { x = x - d.vx, y = y, z = z - d.vz })
                        tx, ty, tz = who.x, who.y, who.z
                    end
                    mcl.sound("mcl_bows_hit_other", { x, y, z }, 0.9, 0.8)
                    if (lv.channeling or 0) > 0 and mcl.weather() == "thunder"
                       and engine.is_outdoors(floor(tx), floor(ty) + 1, floor(tz)) and mcl.strike then
                        mcl.strike(tx, ty, tz)
                        if d.owner and mcl.grant and target and target.name == "mcl:villager" then mcl.grant(d.owner, "adventure/very_very_frightening") end
                    end
                    d.dealt = true
                    d.vx, d.vy, d.vz = -d.vx * 0.05, -1, -d.vz * 0.05
                    if (lv.loyalty or 0) > 0 then d.state, self.age = "return", 0 end
                    break
                end
            end
        end
        self:set_pos(x, y, z)
        face(d.vx, d.vy, d.vz)
    end,
})

-- the world's game throws it
function mcl.world_cmd.trident(who, meta, dx, dy, dz)
    dx, dy, dz = tonumber(dx), tonumber(dy), tonumber(dz)
    local x, y, z = mcl.player_pos(who)
    if not (x and dx and dy and dz) then return end
    local l = sqrt(dx * dx + dy * dy + dz * dz)
    if l < 0.01 then return end
    dx, dy, dz = dx / l, dy / l, dz / l
    entities.spawn("mcl:thrown_trident", x + dx * 0.6, y + 1.5 + dy * 0.6, z + dz * 0.6,
        { owner = who, meta = tostring(meta or ""), vx = dx * 38, vy = dy * 38, vz = dz * 38, state = "fly" })
end

-- and hands it back, in the player's own game
function mcl.game_cmd.got_trident(meta)
    if engine.is_creative() then return end
    if mcl.give("trident", 1, meta) > 0 then
        local x, y, z = engine.get_player_position()
        engine.drop_item("trident", 1, x, y + 1, z, meta)
    end
    mcl.sound("mcl_bows_hit_player", nil, 0.5, 1.4)
end

local function wet()
    local x, y, z = engine.get_player_position()
    local state = engine.get_player_state and engine.get_player_state()
    return (state and (state.feet_fluid == "water" or state.head_fluid == "water"))
        or (mcl.raining_at and mcl.raining_at(x, y + 1, z))
end

engine.register_item_release("trident", function(info)
    if info.cancelled or info.held < 0.5 then return end
    local slot = hotbar.get_active_slot()
    local meta
    if info.offhand then meta = select(3, hotbar.get_offhand()) else meta = hotbar.get_slot_meta(slot) end
    meta = meta or ""
    local yaw, pitch = engine.get_player_look()
    local dx, dy, dz = math.cos(rad(yaw)) * math.cos(rad(pitch)), math.sin(rad(pitch)), math.sin(rad(yaw)) * math.cos(rad(pitch))
    local lv = levels(meta)
    local riptide = lv.riptide or 0
    if riptide > 0 and not wet() then return end          -- Riptide only goes off in water or rain
    local after = meta
    if not engine.is_creative() then
        after = worn(meta)
        local function put(item, m)
            if info.offhand then
                if item then hotbar.set_offhand(item, 1, m) else hotbar.set_offhand("") end
            elseif item then hotbar.set_slot(slot, item, 1, m)
            else hotbar.set_slot(slot, "air", 0) end
        end
        if riptide > 0 then put(after and "trident", after or "") else put(nil) end
        if not after then mcl.sound("default_tool_breaks", nil, 0.8) end
    end
    if riptide > 0 then                                   -- it carries you instead of leaving your hand
        local s = 9 + 7 * riptide
        engine.add_player_velocity(dx * s, dy * s + 3, dz * s)
        mcl.sound("watersplash", nil, 0.8, 0.7)
    elseif after then
        mcl.ask_world("trident", after, dx, dy, dz)
        mcl.sound("mcl_throwing_throw", nil, 0.8, 0.6)
    end
    engine.swing_hand()
end)

mcl.creative_add("Combat", { "trident", "turtle_helmet" })
mcl.creative_add("Ingredients", { "scute", "nautilus_shell", "heart_of_the_sea", "phantom_membrane" })

-- ---------------------------------------------------------------------------
-- The conduit. In water, inside a frame of prismarine (rings around it), it wakes: everyone in the water near it
-- gets Conduit Power, and with the whole frame it also strikes monsters that come into the water.
-- ---------------------------------------------------------------------------
engine.register_block("conduit", 1, 1, 1, "mcl_conduit.png", nil, {
    description = "Conduit", model = "models/mcl_conduit.json", transparent = true, cutout = true, waterlog = true,
    hardness = 3, tool = "pickaxe", light = 15, light_color = "#a0e8ff",
    selection_box = { 0.3125, 0.3125, 0.3125, 0.6875, 0.6875, 0.6875 } })
mcl.shaped("conduit", 1, { "nnn", "nhn", "nnn" }, { n = "nautilus_shell", h = "heart_of_the_sea" })

local FRAME = { prismarine = true, prismarine_brick = true, prismarine_bricks = true, dark_prismarine = true, sea_lantern = true }
local RING = {}                                    -- the 42 places of the three rings
for dx = -2, 2 do for dy = -2, 2 do for dz = -2, 2 do
    local far = math.max(math.abs(dx), math.abs(dy), math.abs(dz)) == 2
    if far and (dx == 0 or dy == 0 or dz == 0) then RING[#RING + 1] = { dx, dy, dz } end
end end end

local function water_at(x, y, z) return engine.get_block_name(x, y, z) == "water" or engine.is_waterlogged(x, y, z) end

-- how far a conduit reaches (0 = asleep), and whether its frame is whole
local function conduit_range(x, y, z)
    for dx = -1, 1 do for dy = -1, 1 do for dz = -1, 1 do
        if not water_at(x + dx, y + dy, z + dz) then return 0, false end
    end end end
    local n = 0
    for _, r in ipairs(RING) do
        if FRAME[engine.get_block_name(x + r[1], y + r[2], z + r[3])] then n = n + 1 end
    end
    if n < 16 then return 0, false end
    return floor(n / 7) * 16, n >= #RING
end
mcl.conduit_range = conduit_range

particles.register("mcl:conduit_spark", { texture = "mcl_effect.png", life = 1.2, size = 0.12, size_end = 0.04,
    collide = false, gravity = 0, color = { 0.55, 0.9, 1 } })

local strike_wait = {}
engine.register_abm({ label = "conduits", nodenames = { "conduit" }, interval = 2, chance = 1,
    action = function(x, y, z)
        local range, whole = conduit_range(x, y, z)
        if range == 0 then return end
        particles.emit("mcl:conduit_spark", { pos = { x + 0.5, y + 0.5, z + 0.5 }, amount = 10,
            velocity = { 0, 0.1, 0 }, velocity_spread = 1.2 })
        for _, p in ipairs(entities.get_players()) do
            if (p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2 <= range * range then
                local px, py, pz = floor(p.x), floor(p.y + 0.2), floor(p.z)
                if water_at(px, py, pz) or water_at(px, py + 1, pz) or (mcl.raining_at and mcl.raining_at(px, py + 1, pz)) then
                    mcl.tell(p.name, "conduit")
                end
            end
        end
        if not whole then return end
        for _, e in ipairs(entities.in_radius(x + 0.5, y + 0.5, z + 0.5, 8)) do
            local def = e.name and entities._defs[e.name]
            local ex, ey, ez = e:get_pos()
            if def and (def.hostile or (mcl.is_hostile and mcl.is_hostile(e.name))) and water_at(floor(ex), floor(ey + 0.1), floor(ez)) then
                e:damage(4)
                particles.emit("mcl:conduit_spark", { pos = { ex, ey + 0.8, ez }, amount = 14, velocity_spread = 0.8 })
                break
            end
        end
    end })

effects.register("mcl:conduit_power", { title = "Conduit Power", color = { 0.11, 0.6, 0.68 },
    icon = "mcl_effect_conduit_power.png" })
function mcl.game_cmd.conduit()
    effects.apply(nil, "mcl:conduit_power", { duration = 13, source = "conduit" })
end

mcl.creative_add("Functional Blocks", { "conduit" })

-- ---------------------------------------------------------------------------
-- The debug stick (creative): right-click a block to turn it the next way round
-- ---------------------------------------------------------------------------
mcl.item("debug_stick", "Debug Stick", "mcl_debug_stick.png")
mcl.stack_size.debug_stick = 1
engine.register_item_use("debug_stick", function(pointed)
    local u = pointed.under
    if not u or pointed.repeat_click or not engine.is_creative() then return false end
    mcl.ask_world("debug_turn", u.x, u.y, u.z)
    engine.swing_hand()
    return true
end)
function mcl.world_cmd.debug_turn(who, x, y, z)
    x, y, z = tonumber(x), tonumber(y), tonumber(z)
    if not (x and y and z) or not mcl.player_creative(who) then return end
    local name = engine.get_block_name(x, y, z)
    local def = engine.get_block_def(name)
    if not def or name == "air" then return end
    local state = ((tonumber(engine.get_metadata(x, y, z)) or 0) + 1) % 4
    engine.set_block_meta(x, y, z, name, state)
    mcl.tell(who, "debug_told", def.description ~= "" and def.description or name, state)
end
function mcl.game_cmd.debug_told(what, state)
    mcl.warn(what .. ": state " .. tostring(state))
end
mcl.creative_add("Tools", { "debug_stick" })

-- 1.9's potions beyond the brewing stand: clouds that hang about, breath in a bottle, arrows that carry potions.
local ORDER = { "water", "awkward", "mundane", "thick", "healing", "harming", "regeneration", "swiftness", "slowness", "poison",
                "strength", "weakness", "fire_resistance", "night_vision", "invisibility", "water_breathing", "leaping",
                "luck", "uncraftable", "turtle_master", "slow_falling" }
local COLORS = { healing = { 0.97, 0.14, 0.14 }, harming = { 0.26, 0.04, 0.04 }, regeneration = { 0.8, 0.36, 0.67 },
    swiftness = { 0.49, 0.69, 0.78 }, slowness = { 0.35, 0.42, 0.51 }, poison = { 0.31, 0.58, 0.19 },
    strength = { 0.58, 0.14, 0.13 }, weakness = { 0.28, 0.3, 0.28 }, fire_resistance = { 0.89, 0.6, 0.23 },
    night_vision = { 0.12, 0.12, 0.63 }, invisibility = { 0.5, 0.51, 0.57 }, water_breathing = { 0.18, 0.32, 0.6 },
    leaping = { 0.13, 0.98, 0.3 }, luck = { 0.2, 0.6, 0.0 },
    turtle_master = { 0.48, 0.43, 0.75 }, slow_falling = { 0.96, 0.94, 0.84 } }
local PLAIN = { 0.3, 0.4, 0.85 }
local events = require("events")
local KINDS = mcl.potion_kinds
local UNDEAD = { ["mcl:zombie"] = true, ["mcl:skeleton"] = true, ["mcl:zombie_pigman"] = true,
                 ["mcl:wither_skeleton"] = true, ["mcl:zombie_villager"] = true, ["mcl:wither"] = true }

effects.register("mcl:glowing", { title = "Glowing", color = { 0.58, 0.63, 0.38 }, harmful = true })
effects.register("mcl:levitation", { title = "Levitation", color = { 0.81, 1, 1 }, harmful = true, modifiers = { lift = 0.9 } })
function mcl.game_cmd.levitate(seconds)
    if engine.is_creative() then return end
    effects.apply(nil, "mcl:levitation", { duration = tonumber(seconds) or 10 })
    mcl.ask_world("potion_move", "mcl:levitation", 1, tonumber(seconds) or 10)
end

-- ---- what a potion does to a creature ----
local glow, regen = {}, {}
function mcl.glow_mob(e, seconds)
    if not e.set_glowing then return end
    e:set_glowing(true)
    glow[e.id] = math.max(glow[e.id] or 0, seconds)
end
local function on_creature(e, potion, part)
    local p = mcl.potions[potion]
    local k = p and KINDS[p.kind]
    if not k or not e.name or not e.name:find("^mcl:") or e.name == "mcl:effect_cloud" then return end
    local level = p.variant == "strong" and 2 or 1
    if k.heal or k.harm then
        local amount = math.floor((k.heal or k.harm) * level * part + 0.5)
        if (k.harm ~= nil) ~= (UNDEAD[e.name] == true) then e:damage(amount)          -- (the undead take it backwards)
        else
            local hp, most = e:get_health(), e:get_max_health()
            if hp and most then e:set_health(math.min(most, hp + amount)) end
        end
    elseif p.kind == "poison" and not UNDEAD[e.name] and mcl.poison_mob then
        mcl.poison_mob(e, math.floor(k[p.variant or "time"] * part))
    elseif p.kind == "regeneration" and not UNDEAD[e.name] then
        regen[e.id] = { left = k[p.variant or "time"] * part, wait = 2.5 / level, every = 2.5 / level }
    elseif p.kind == "weakness" then e.weak = math.floor(k[p.variant or "time"] * part)
    end
end

-- ---- the cloud ----
for _, kind in ipairs(ORDER) do
    particles.register("mcl:effect_" .. kind, { texture = "mcl_effect.png", life = 0.9, size = 0.2, size_end = 0.08,
        collide = false, gravity = -0.2, color = COLORS[kind] or PLAIN })
end
local function cloud_part(k) return (k.heal or k.harm) and 0.5 or 0.25 end
entities.register("mcl:effect_cloud", {
    model = "mcl_ball.geo.json", texture = "mcl_nothing.png", hitbox = { 0.01, 0.01 }, health = 1000, gravity = false,
    collides = false, knockback = false, solid = false, despawn = false,
    on_punch = function() return true end,
    on_save = function(self) return self.data end,
    on_spawn = function(self, data)
        if type(data) == "table" then for k, v in pairs(data) do self.data[k] = v end end
        self.data.r, self.data.left = self.data.r or 3, self.data.left or 30
        self.puff, self.touched = 0, {}
    end,
    on_step = function(self, dt)
        local d = self.data
        local p = mcl.potions[d.potion or ""]
        d.left, d.r = d.left - dt, d.r - dt * 3 / 60
        if not p or d.left <= 0 or d.r < 0.5 then self:remove() return end
        local x, y, z = self:get_pos()
        self.puff = self.puff - dt
        if self.puff <= 0 then
            self.puff = 0.2
            for _ = 1, math.floor(2 + d.r * 2) do
                local a, f = math.random() * 6.283, math.sqrt(math.random()) * d.r
                particles.emit("mcl:effect_" .. p.kind, { pos = { x + math.cos(a) * f, y + 0.1 + math.random() * 0.3,
                    z + math.sin(a) * f }, amount = 1, velocity = { 0, 0.15, 0 }, velocity_spread = 0.1 })
            end
        end
        for who, wait in pairs(self.touched) do
            self.touched[who] = wait - dt
            if wait - dt <= 0 then self.touched[who] = nil end
        end
        if d.left > 29.5 then return end                       -- (half a second to form)
        local k = KINDS[p.kind]
        local part = cloud_part(k)
        local function inside(px, py, pz) return (px - x) ^ 2 + (pz - z) ^ 2 < d.r * d.r and py > y - 1.8 and py < y + 0.8 end
        local function used() d.r, d.left = d.r - 0.5, d.left - 2 end      -- each taking wears it away
        for _, pl in ipairs(entities.get_players()) do
            if not self.touched[pl.name] and inside(pl.x, pl.y, pl.z) then
                self.touched[pl.name] = 2
                if p.kind ~= "water" then mcl.tell(pl.name, "splashed", d.potion, part) used() end
            end
        end
        for _, e in ipairs(entities.in_radius(x, y, z, d.r)) do
            local ex, ey, ez = e:get_pos()
            if e.id ~= self.id and e.name ~= "__item" and not self.touched[e.id] and inside(ex, ey, ez) then
                self.touched[e.id] = 2
                on_creature(e, d.potion, part)
            end
        end
    end,
})
function mcl.effect_cloud(x, y, z, potion)
    local c = entities.spawn("mcl:effect_cloud", x, y, z, { potion = potion, r = 3, left = 30 })
    return c
end

-- ---- dragon's breath into a bottle ----
function mcl.world_cmd.breath(who)
    local x, y, z = mcl.player_pos(who)
    if x and mcl.take_breath and mcl.take_breath(x, y, z) then mcl.tell(who, "got_breath") end
end
function mcl.game_cmd.got_breath()
    local slot = hotbar.get_active_slot()
    local item, count = hotbar.get_slot(slot)
    if item ~= "glass_bottle" then return end
    if not engine.is_creative() and count <= 1 then hotbar.set_slot(slot, "dragon_breath", 1)
    else
        if not engine.is_creative() then hotbar.set_slot(slot, item, count - 1) end
        if mcl.give("dragon_breath", 1) > 0 then
            local x, y, z = engine.get_player_position()
            engine.drop_item("dragon_breath", 1, x, y + 1, z)
        end
    end
    mcl.sound("watersplash", nil, 0.3, 1.6)
end

-- ---- arrows that carry something ----
local base = mcl.arrow_def
local function arrow(item, title, image, on_player, on_mob)
    mcl.item(item, title, image)
    local def = {}
    for k, v in pairs(base) do def[k] = v end
    def.pickup = item
    def.on_hit_player = function(body, player, info)
        base.on_hit_player(body, player, info)
        if not (mcl.shield_blocks and info and info.pos) then on_player(player) return end
        local vx, _, vz = body:get_velocity()
        if not mcl.shield_blocks(player, info.pos.x - (vx or 0), info.pos.z - (vz or 0)) then on_player(player) end
    end
    def.on_hit_entity = function(body, target, info)
        base.on_hit_entity(body, target, info)
        on_mob(target)
    end
    ranged.register_projectile("mcl:" .. item, def)
    ranged.register_ammo(item, { projectile = "mcl:" .. item, damage = 1 })
    local bow = ranged.bows.bow
    bow.ammo[#bow.ammo + 1] = item
end

arrow("spectral_arrow", "Spectral Arrow", "mcl_spectral_arrow.png",
    function(player) mcl.tell(player, "glowing", 10) end,
    function(e) mcl.glow_mob(e, 10) end)
function mcl.game_cmd.glowing(seconds) effects.apply(nil, "mcl:glowing", { duration = tonumber(seconds) or 10 }) end
mcl.shaped("spectral_arrow", 2, { " g ", "gag", " g " }, { g = "glowstone_dust", a = "arrow" })

local tipped = { "spectral_arrow" }
for _, kind in ipairs(ORDER) do
    local k = KINDS[kind]
    for _, variant in ipairs({ false, "long", "strong" }) do
        local potion = "lingering_potion_" .. kind .. (variant and "_" .. variant or "")
        if mcl.potions[potion] then
            local item = "tipped_arrow_" .. kind .. (variant and "_" .. variant or "")
            local what = kind == "water" and "Arrow of Splashing" or (kind == "uncraftable" and "Uncraftable Tipped Arrow")
                or ("Arrow of " .. k.title:gsub("^Potion of ", ""):gsub(" Potion$", ""))
            if variant == "strong" then what = what .. " II" end
            if k.effect then
                local s = math.floor(k[variant or "time"] / 8)
                what = what .. string.format(" (%d:%02d)", s // 60, s % 60)
            end
            local part = (k.heal or k.harm) and 1 or 0.125
            arrow(item, what, "mcl_tipped_arrow_" .. kind .. ".png",
                function(player) mcl.tell(player, "splashed", potion, part) end,
                function(e) on_creature(e, potion, part) end)
            tipped[#tipped + 1] = item
            if kind ~= "luck" and kind ~= "uncraftable" then
                mcl.shaped(item, 8, { "aaa", "apa", "aaa" }, { a = "arrow", p = potion })
            end
        end
    end
end
mcl.tipped_arrows = tipped
for _, item in ipairs(tipped) do mcl.dispenser_shots[item] = { "mcl:" .. item, 22, 3 } end

-- an arrow in the offhand is shot before any in the hotbar
ranged.settings.inherit_velocity, ranged.settings.bounce_off_creative = true, true            -- (1.9)
ranged.add_ammo_source("mcl:offhand", {
    priority = 40,
    find = function(wanted)
        local item, count = hotbar.get_offhand()
        if item == "" or (count or 0) < 1 then return nil end
        for _, w in ipairs(wanted) do if w == item then return item, { item = item } end end
    end,
    take = function(token)
        local item, count, meta = hotbar.get_offhand()
        if item ~= token.item then return false end
        if count > 1 then hotbar.set_offhand(item, count - 1, meta) else hotbar.set_offhand("") end
        return true
    end,
    count = function(wanted)
        local item, count = hotbar.get_offhand()
        for _, w in ipairs(wanted or {}) do if w == item then return count end end
        return 0
    end,
})

events.on("update", function(ev)
    if not engine.is_authority() then return end
    local dt = ev and ev.dt or 0
    for id, left in pairs(glow) do
        glow[id] = left - dt
        if glow[id] <= 0 then
            glow[id] = nil
            local e = entities.get(id)
            if e then e:set_glowing(false) end
        end
    end
    for id, r in pairs(regen) do
        r.left, r.wait = r.left - dt, r.wait - dt
        local e = entities.get(id)
        if not e or r.left <= 0 then regen[id] = nil
        elseif r.wait <= 0 then
            r.wait = r.every
            local hp, most = e:get_health(), e:get_max_health()
            if hp and most and hp < most then e:set_health(math.min(most, hp + 1)) end
        end
    end
end)

mcl.creative_add("Food & Drinks", { "dragon_breath" })
mcl.creative_add("Combat", tipped)

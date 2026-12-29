-- Fire charge and Bottle o' Enchanting (1.2).
local floor, random = math.floor, math.random
mcl.item("fire_charge", "Fire Charge")
mcl.shapeless("fire_charge", 3, { "gunpowder", "blaze_powder", "coal" })
mcl.item("experience_bottle", "Bottle o' Enchanting")            -- (creative only, as in 1.2)

local function light(x, y, z)
    local n = engine.get_block_name(x, y, z)
    if n == "air" then engine.set_block(x, y, z, "fire") return true end
    if n == "tnt" then
        engine.set_block(x, y, z, "air")
        explosions.prime(x, y, z, { power = 4, breaks_blocks = true, fuse = 4, block = "tnt", drops = 1 })
        return true
    end
end

-- in the hand: like flint and steel, one charge a fire
engine.register_item_use("fire_charge", function(pointed)
    local u, a = pointed.under, pointed.above
    if not u or not a or pointed.repeat_click or u.name == "tnt" then return false end
    if u.name == "campfire_out" or u.name == "soul_campfire_out" then     -- (1.15, 1.16)
        mcl.ask_world("campfire_out", u.x, u.y, u.z, "light")
        if not engine.is_creative() then mcl.tell(engine.get_player_name(), "use_held", "fire_charge") end
        return true
    end
    if engine.get_block_name(a.x, a.y, a.z) ~= "air" then return false end
    if not (mcl.light_portal and mcl.light_portal(a)) then engine.set_block(a.x, a.y, a.z, "fire") end
    mcl.sound("fire_flint_and_steel", { a.x + 0.5, a.y + 0.5, a.z + 0.5 }, 0.8)
    engine.swing_hand()
    if not engine.is_creative() then mcl.tell(engine.get_player_name(), "use_held", "fire_charge") end
    return true
end)

-- out of a dispenser: a small fireball
ranged.register_projectile("mcl:fire_charge", {
    entity = { model = "mcl_ball.geo.json", texture = "mcl_fire_charge.png", hitbox = { 0.3, 0.3 } },
    size = 0.3, gravity = 2, drag = 0, damage = 5, speed = 16, lifetime = 6,
    on_hit_entity = function(_, mob)
        if mob.name == "mcl:tnt_minecart" and mcl.prime_cart then mcl.prime_cart(mob)          -- (1.12: primed, not blown up)
        elseif mcl.set_alight then mcl.set_alight(mob.id, 4) end
    end,
    on_hit_block = function(_, pos, info)
        local p = info.pos or pos
        local x, y, z = floor(p.x), floor(p.y), floor(p.z)
        local hit = pos and engine.get_block_name(pos.x, pos.y, pos.z) or ""
        if hit:find("campfire_out", 1, true) then engine.set_block(pos.x, pos.y, pos.z, (hit:gsub("_out$", ""))) return end
        for dy = 0, -1, -1 do                                  -- (1.15: a campfire it hits is lit)
            local n = engine.get_block_name(x, y + dy, z)
            if n:find("campfire_out", 1, true) then engine.set_block(x, y + dy, z, (n:gsub("_out$", ""))) return end
        end
        if not light(x, y, z) then light(x, y + 1, z) end
    end,
})

local function smash(pos)
    if not pos then return end
    mcl.sound("default_break_glass", { pos.x, pos.y, pos.z }, 0.8)
    experience.drop(pos.x, pos.y + 0.3, pos.z, random(3, 11))
end
ranged.register_projectile("mcl:experience_bottle", {
    entity = { model = "mcl_ball.geo.json", texture = "mcl_experience_bottle.png", hitbox = { 0.25, 0.25 } },
    size = 0.12, gravity = 14, drag = 0.01, damage = 0, speed = 14, lifetime = 10,
    on_hit_entity = function(_, _, info) smash(info.pos) end,
    on_hit_player = function(_, _, info) smash(info.pos) end,
    on_hit_block = function(_, _, info) smash(info.pos) end,
})
ranged.register_throwable("experience_bottle", { projectile = "mcl:experience_bottle", speed = 14, cooldown = 0.3, consume = true,
    on_shoot = function(_, shot) mcl.sound("mcl_throwing_throw", shot.pos, 0.6) end })

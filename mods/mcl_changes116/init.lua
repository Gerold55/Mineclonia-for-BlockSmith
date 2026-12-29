-- 1.16 Nether Update: the smaller changes to things that were already there.
local floor = math.floor
local function get(x, y, z) return engine.get_block_name(x, y, z) end

-- ---- dispensers: saddles, horse armour, carpets and chests on animals; shears on mooshrooms and snow golems ----
mcl.dispense_special = mcl.dispense_special or {}
local function animal_at(x, y, z, kinds)
    for _, e in ipairs(entities.in_radius(x + 0.5, y + 0.5, z + 0.5, 1.3)) do
        if kinds[e.name] then return e end
    end
end
local function one_less(c, i)
    local item, count, meta = c:stack("main", i)
    if count <= 1 then c:set_stack("main", i) else c:set_stack("main", i, item, count - 1, meta) end
    return true
end
local function click(e, item)                            -- as if a hand (nobody's) offered it
    local def = entities._defs[e.name]
    if def and def.on_right_click then def.on_right_click(e, "", item) end
end
local MOUNTS = { ["mcl:horse"] = true, ["mcl:donkey"] = true, ["mcl:mule"] = true, ["mcl:skeleton_horse"] = true,
                 ["mcl:zombie_horse"] = true, ["mcl:llama"] = true, ["mcl:trader_llama"] = true }
local previous_saddle = mcl.dispense_special.saddle
mcl.dispense_special.saddle = function(c, i, x, y, z)
    local e = animal_at(x, y, z, { ["mcl:pig"] = true, ["mcl:strider"] = true })
    if e and not e.data.baby and not riding.saddled(e) then riding.set_saddle(e, true) return one_less(c, i) end
    e = animal_at(x, y, z, MOUNTS)
    if e and e.data.tame and not e.data.saddle and not e.name:find("llama") then
        click(e, "saddle")
        if e.data.saddle then return one_less(c, i) end
    end
    return previous_saddle and previous_saddle(c, i, x, y, z) or false
end
local function fitted(item, what)                        -- what: the mount's field this item fills
    mcl.dispense_special[item] = function(c, i, x, y, z)
        local e = animal_at(x, y, z, MOUNTS)
        if not e or not e.data.tame or e.data[what] then return false end
        click(e, item)
        return e.data[what] and one_less(c, i) or false
    end
end
for _, a in ipairs({ "leather", "iron", "golden", "diamond" }) do fitted(a .. "_horse_armor", "armor") end
for _, col in ipairs({ "white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray", "light_gray",
                       "cyan", "purple", "blue", "brown", "green", "red", "black" }) do
    fitted("carpet_" .. col, "carpet")
end
fitted("chest", "chest")
local shears = mcl.dispense_special.shears
mcl.dispense_special.shears = function(c, i, x, y, z)
    local e = animal_at(x, y, z, { ["mcl:mooshroom"] = true, ["mcl:snow_golem"] = true })
    if e and not e.data.sheared then
        click(e, "shears")
        local item, _, meta = c:stack("main", i)
        local wear = (tonumber(tools.read_data(meta or "").wear) or 0) + 1
        if wear >= 238 then c:set_stack("main", i)
        else c:set_stack("main", i, item, 1, tools.with_data(meta or "", "wear", wear)) end
        return true
    end
    return shears and shears(c, i, x, y, z) or false
end

-- ---- burning arrows and fireballs light TNT and campfires; anything thrown or shot rings a bell ----
local function struck(x, y, z, burning)
    local n = get(x, y, z)
    if n:sub(1, 4) == "bell" and mcl.ring_bell then mcl.ring_bell(x, y, z)
    elseif burning and (n == "campfire_out" or n == "soul_campfire_out") then
        engine.set_block(x, y, z, (n:gsub("_out$", "")))
    elseif burning and n == "tnt" then
        engine.set_block(x, y, z, "air")
        explosions.prime(x, y, z, { power = 4, breaks_blocks = true, fuse = 4, block = "tnt", drops = 1 })
    end
end
mcl.projectile_struck = struck
registry.on_mods_loaded(function()
    for name, def in pairs(ranged.projectiles) do
        local hot = name:find("fire") ~= nil and not name:find("firework")
        local hit = def.on_hit_block
        def.on_hit_block = function(body, pos, info, ...)
            if info and info.block and mcl.authority() then
                local p = info.pos or pos
                local burning = hot or (body and body.data and body.data.flame) == true
                struck(floor(p.x), floor(p.y), floor(p.z), burning)
            end
            if hit then return hit(body, pos, info, ...) end
        end
    end
end)

-- ---- campfires: the Nether's stems burn too, and food may be laid on one that is out ----
for _, log in ipairs({ "crimson_stem", "warped_stem" }) do
    mcl.shaped("campfire", 1, { " s ", "scs", "lll" }, { s = "stick", c = "coal", l = log })
    mcl.shaped("campfire", 1, { " s ", "scs", "lll" }, { s = "stick", c = "charcoal", l = log })
end

-- ---- hoes are the tool for more than the field ----
for _, name in ipairs({ "sponge", "wet_sponge", "dried_kelp_block", "nether_wart_block", "warped_wart_block",
                        "target", "shroomlight", "hay_bale" }) do
    if (engine.get_block_id(name) or 0) ~= 0 then engine.override_block(name, { tool = "hoe" }) end
end
local HOE = { wooden = 2, stone = 4, iron = 6, diamond = 8, netherite = 9, golden = 12, gold = 12 }
local previous_dig = get_dig_time
function get_dig_time(block, item, ...)
    if block:find("leaves", 1, true) then                -- (shears keep theirs; a hoe is quick as well)
        local tier = item and item:match("^(%a+)_hoe$")
        if HOE[tier] then return math.max(0.05, 0.3 / HOE[tier]) end
    end
    if previous_dig then return previous_dig(block, item, ...) end
end

-- ---- nobody climbs onto anything while crouching ----
registry.on_mods_loaded(function()
    for _, kind in ipairs({ "mcl:boat", "mcl:minecart", "mcl:pig", "mcl:strider" }) do
        local def = entities._defs[kind]
        local click_ = def and def.on_right_click
        if click_ then
            def.on_right_click = function(self, player, item, ...)
                local input = engine.player_input and engine.player_input(player)
                if input and input.sneak and (item == nil or item == "" or item == "air") then return true end
                return click_(self, player, item, ...)
            end
        end
    end
    -- wither skeletons go for piglins on sight
    local def = entities._defs["mcl:wither_skeleton"]
    local step = def and def.on_step
    if step then
        def.on_step = function(self, dt)
            self.pig_look = (self.pig_look or 0) - dt
            if self.pig_look <= 0 then
                self.pig_look = 0.6
                local x, y, z = self:get_pos()
                self.prey = entities.in_radius(x, y, z, 12, "mcl:piglin")[1]
            end
            local prey = self.prey
            if prey and prey:is_alive() and not (self.chasing and self.chasing > 0) then
                local x, y, z = prey:get_pos()
                if self:distance_to(x, y, z) < 1.8 then
                    self:stop()
                    self.bite = (self.bite or 0) - dt
                    if self.bite <= 0 then self.bite = 1.2 prey:damage(8) end
                elseif not self:go_to(x, y, z, 2.6) then self:walk_to(x, z, 2.6, 1) end
                self:set_animation("walk")
                return
            end
            self.prey = nil
            return step(self, dt)
        end
    end
end)

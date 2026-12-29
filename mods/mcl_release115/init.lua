-- 1.15's changes to what was already there.
local floor, random = math.floor, math.random

-- (1.15.2) a stronger effect only covers a longer, weaker one of its kind
effects.keep_hidden = true

-- end stone bricks stand up to a blast as end stone does
if explosions and explosions.set_resistance then explosions.set_resistance("end_stone_bricks", 9) end


-- a wet sponge set down in the Nether steams dry
function mcl.world_cmd.dry_sponge(who, x, y, z)
    if engine.get_block_name(x, y, z) ~= "wet_sponge" or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5, 8) then return end
    engine.set_block(x, y, z, "sponge")
    mcl.sound("fire_extinguish_flame", { x + 0.5, y + 0.5, z + 0.5 }, 0.8)
end
local placed = on_block_placed
function on_block_placed(x, y, z, block, ...)
    if block == "wet_sponge" and mcl.in_nether and mcl.in_nether() then mcl.ask_world("dry_sponge", x, y, z) end
    if placed then return placed(x, y, z, block, ...) end
end

-- a dispenser stands an armour stand up in front of it
mcl.dispense_special = mcl.dispense_special or {}
mcl.dispense_special.armor_stand = function(c, i, x, y, z)
    if not engine.is_replaceable(x, y, z) then return false end
    if not entities.spawn("mcl:armor_stand", x + 0.5, y, z + 0.5) then return false end
    local item, count, meta = c:stack("main", i)
    if count > 1 then c:set_stack("main", i, item, count - 1, meta) else c:set_stack("main", i) end
    return true
end

-- a baby's egg used on a grown one of its kind makes a young one
local function young(kind, x, y, z)
    local e = entities.spawn(kind, x, y, z, { baby = true })
    if not e then return end
    e.data.baby = true
    e:set_scale(0.5, true)
    e:set_hitbox_scale(0.5)
end
for kind, eggs in pairs({ zombie = { "zombie", "husk" }, zombie_pigman = { "zombie_pigman" }, drowned = { "drowned" },
                          zombie_villager = { "zombie_villager" } }) do
    local def = entities._defs and entities._defs["mcl:" .. kind]
    if def then
        local click = def.on_right_click
        def.on_right_click = function(self, player, item, ...)
            local husk = self.data.variant == "husk"
            for _, egg in ipairs(eggs) do
                if item == "spawn_egg_" .. egg and not self.data.baby and (kind ~= "zombie" or husk == (egg == "husk")) then
                    local x, y, z = self:get_pos()
                    young("mcl:" .. egg, x, y, z)
                    if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end
                    return true
                end
            end
            if click then return click(self, player, item, ...) end
            return false
        end
    end
end

-- now and then one of a wild group is a young one
for kind, chance in pairs({ cow = 0.05, mooshroom = 0.05, rabbit = 0.05, sheep = 0.05, pig = 0.05, chicken = 0.05, fox = 0.05, wolf = 0.1, llama = 0.1, horse = 0.1 }) do
    local def = entities._defs and entities._defs["mcl:" .. kind]
    if def then
        local spawned = def.on_spawn
        def.on_spawn = function(self, data, ...)
            if spawned then spawned(self, data, ...) end
            if self.natural and self.data and random() < chance then self.data.baby = 1200 end
        end
    end
end

-- ---- the iron golem cracks as it is hurt, and iron mends it ----
local golem = entities._defs and entities._defs["mcl:iron_golem"]
if golem then
    local step, click = golem.on_step, golem.on_right_click
    golem.on_step = function(self, dt)
        local hp = self:get_health() or 100
        local stage = hp < 25 and "high" or hp < 50 and "medium" or hp < 75 and "low" or ""
        if stage ~= (self.cracked or "") then
            local x, y, z = self:get_pos()
            if stage ~= "" and hp < (self.last_hp or 100) then mcl.sound("mcl_made_golem_crack", { x, y + 1.5, z }, 0.9) end
            self.cracked = stage
            self:set_model("iron_golem.geo.json", stage == "" and "mcl_iron_golem.png" or "mcl_iron_golem_crack_" .. stage .. ".png")
        end
        self.last_hp = hp
        if step then return step(self, dt) end
    end
    golem.on_right_click = function(self, player, item, ...)
        if item == "iron_ingot" then
            local hp = self:get_health() or 100
            if hp >= 100 then return false end
            self:set_health(math.min(100, hp + 25))
            local x, y, z = self:get_pos()
            mcl.sound("mcl_made_golem_mend", { x, y + 1.5, z }, 0.9)
            if not mcl.player_creative(player) then mcl.tell(player, "use_held", item) end
            return true
        end
        if click then return click(self, player, item, ...) end
        return false
    end
end

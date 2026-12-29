-- ---- (1.4) monsters that wear armour, hold weapons and pick things up ----
-- mcl.gear.setup(def, opts) turns an entity definition into one that can:
--     opts.weapon = "bow"                what it always holds
--     opts.extra = { iron_sword = 1 }    what it now and then holds (chances, on Normal)
--     opts.plain = true                  never turns up in armour
-- While it is wearing or holding something: self.data.gear = { head =, chest =, legs =, feet =, hand = }
mcl.gear = {}
local SLOTS = { "head", "chest", "legs", "feet" }
local ARMOUR_CHANCE = { peaceful = 0, easy = 0.02, normal = 0.05, hard = 0.15 }   -- of turning up in armour
local PICKS_CHANCE  = { peaceful = 0, easy = 0.05, normal = 0.15, hard = 0.35 }   -- of being one that picks things up
local WEAPON_SCALE  = { peaceful = 0, easy = 0.5,  normal = 1,    hard = 3 }
local ENCHANTED      = { peaceful = 0, easy = 0, normal = 0.08, hard = 0.25 }     -- (1.4.6) of each thing being enchanted
local SPAWNED_DROP = 0.085                -- what it turned up with is rarely left behind; what it picked up always is

local function level() return difficulty and difficulty.get and difficulty.get() or "normal" end
local function base(item) return item and item:match("^[%a%d_:]+") end
local function level_of(item, name)                  -- an enchantment's level on a piece of gear ("name|data")
    local meta = tostring(item or ""):match("|(.*)$")
    return meta and enchantments.read(meta)[name] or 0
end

-- extra damage a held weapon does (a sword's 4 and its tier, and so on)
local KIND = { sword = 4, axe = 3, pickaxe = 2, shovel = 1 }
local TIER = { wooden = 0, stone = 1, iron = 2, diamond = 3, gold = 0, netherite = 4 }
function mcl.gear.weapon_damage(item)
    local tier, kind = tostring(base(item) or ""):match("^(%a+)_(%a+)$")
    if not KIND[kind or ""] or not TIER[tier] then return 0 end
    return KIND[kind] + TIER[tier] + math.floor(1.25 * level_of(item, "sharpness") + 0.5)
end

local function points_of(item)
    local p = mcl.armor.info(base(item))
    return p and p.points or 0
end

function mcl.gear.bow_strength(self)              -- (a Power bow's arrows hit harder)
    local l = level_of(self.data.gear and self.data.gear.hand, "power")
    return l > 0 and 1 + 0.25 * (l + 1) or 1
end

-- the sun leaves babies alone, and anyone with something on their head
function mcl.gear.sunproof(self) return (self.data.gear ~= nil and self.data.gear.head ~= nil) end

local function show(self)
    local g = self.data.gear or {}
    for _, slot in ipairs(SLOTS) do
        local p = g[slot] and mcl.armor.info(base(g[slot]))
        self:set_worn(slot, p and mcl.armor.picture(g[slot]) or "")
    end
    self:set_held_item(g.hand or "")
end

-- put armour on a creature that wears things, if that place on it is empty (a dispenser does this)
function mcl.gear.wear(self, item)
    local piece = mcl.armor.info(base(item))
    local g = self.data and self.data.gear
    if not piece or not g then return false end
    local slot = SLOTS[piece.part]                    -- (1 head, 2 chest, 3 legs, 4 feet)
    if not slot or g[slot] then return false end
    g[slot] = item
    show(self)
    return true
end

local function roll(self, opts)
    local g, d = {}, level()
    local x, _, z = self:get_pos()
    local regional = mcl.regional and mcl.regional(x, z) or 1        -- (1.6) the longer a place is lived in, the worse
    if not opts.plain and math.random() < (ARMOUR_CHANCE[d] or 0) * regional then
        local m = ({ "leather", "gold", "chainmail", "iron", "diamond" })
        local r = math.random()
        local material = m[r < 0.37 and 1 or r < 0.85 and 2 or r < 0.96 and 3 or r < 0.995 and 4 or 5]
        for i, part in ipairs({ "boots", "leggings", "chestplate", "helmet" }) do      -- from the feet up, until it stops
            if i > 1 and math.random() < (d == "hard" and 0.1 or 0.25) then break end
            g[({ boots = "feet", leggings = "legs", chestplate = "chest", helmet = "head" })[part]] = material .. "_" .. part
        end
    end
    g.hand = opts.weapon
    for item, chance in pairs(opts.extra or {}) do
        if math.random() < chance * (WEAPON_SCALE[d] or 1) * regional then g.hand = item end
    end
    for slot, item in pairs(g) do                -- the harder the game, the likelier it is enchanted, and more strongly
        if math.random() < (ENCHANTED[d] or 0) * regional then
            local ench = slot ~= "hand" and "protection" or item == "bow" and "power"
                or mcl.gear.weapon_damage(item) > 0 and "sharpness" or nil
            if ench then
                local strength = math.random(1, d == "hard" and 3 or 2)
                g[slot] = item .. "|" .. enchantments.with("", ench, strength)
            end
        end
    end
    self.data.picks = math.random() < (PICKS_CHANCE[d] or 0) * regional or nil
    self.data.gear = g
end

-- the best thing lying close by that it would rather have
local function pick_up(self, opts)
    local x, y, z = self:get_pos()
    for _, drop in ipairs(entities.items_near(x, y + 0.6, z, 1.4)) do
        local name, g = base(drop.item), self.data.gear
        local piece, slot = mcl.armor.info(name), nil
        if piece then
            local s = SLOTS[piece.part]
            if piece.points > points_of(g[s]) then slot = s end
        elseif opts.weapon ~= "bow" and not opts.no_hand then
            -- a better weapon; with an empty hand, anything at all
            if not g.hand or mcl.gear.weapon_damage(name) > mcl.gear.weapon_damage(g.hand) then slot = "hand" end
        end
        if slot then
            local got = entities.take_item(drop.id)
            if got then
                self.data.found = self.data.found or {}
                if g[slot] and (self.data.found[slot] or math.random() < SPAWNED_DROP) then entities.drop_item(g[slot], 1, x, y + 0.8, z) end
                g[slot], self.data.found[slot] = got, true
                self:set_persistent(true)                     -- (it has someone's things: it stays)
                show(self)
                mcl.sound("item_drop_pickup", { x, y + 1, z }, 0.6, 0.9)
                return
            end
        end
    end
end

function mcl.gear.setup(def, opts)
    opts = opts or {}
    local spawned, step, punch, death = def.on_spawn, def.on_step, def.on_punch, def.on_death
    def.bone_names = def.bone_names or { head = "head", body = "body", arm_right = "arm0", arm_left = "arm1", leg_right = "leg0", leg_left = "leg1" }
    def.hand_bone = def.hand_bone or "arm0"
    def.on_spawn = function(self, data)
        if spawned then spawned(self, data) end
        if data and data.baby then self.data.baby = true end
        if data and type(data.gear) == "table" then self.data.gear = data.gear end      -- (1.9: armed by the caller)
        if data and data.lefty ~= nil then self.data.lefty = data.lefty == true end
        if self.data.lefty == nil then self.data.lefty = math.random(20) == 1 end        -- (1.9)
        if self.data.lefty then
            local hold = self.set_held_item
            self.set_held_item = function(me, item) return hold(me, item ~= "" and (item .. "@arm1") or item) end
        end
        if not self.data.gear then roll(self, opts) end
        if self.data.baby then self:set_scale(0.5, true) end
        if self.data.found then self:set_persistent(true) end
        show(self)
    end
    def.on_step = function(self, dt)
        if self.data.picks then
            self.look_down = (self.look_down or 0) - dt
            if self.look_down <= 0 then self.look_down = 0.5 pick_up(self, opts) end
        end
        if step then return step(self, dt) end
    end
    def.on_punch = function(self, who, item, damage, ...)
        if punch then punch(self, who, item, damage, ...) end
        local g, points = self.data.gear or {}, 0
        for _, slot in ipairs(SLOTS) do
            if g[slot] then points = points + points_of(g[slot]) + level_of(g[slot], "protection") end
        end
        if points > 0 and damage then return damage * (1 - math.min(20, points) * 0.04) end
    end
    def.on_death = function(self, ...)
        local x, y, z = self:get_pos()
        for slot, item in pairs(self.data.gear or {}) do
            local found = self.data.found and self.data.found[slot]
            if found or (item ~= "" and math.random() < SPAWNED_DROP) then entities.drop_item(item, 1, x, y + 0.6, z) end
        end
        if death then return death(self, ...) end
    end
    return def
end

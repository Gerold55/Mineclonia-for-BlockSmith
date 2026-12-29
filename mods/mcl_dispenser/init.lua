-- Dispenser: nine slots. Each pulse of power throws one thing out of its mouth: arrows, snowballs and eggs
-- are shot, anything else drops out.
local containers = require("containers")

containers.register("dispenser", {
    description = "Dispenser", lists = { main = 9 }, tool = "pickaxe",
    texture = { top = "mcl_dispenser_top.png", bottom = "mcl_dispenser_top.png", sides = "mcl_dispenser_side.png",
                front = "mcl_dispenser_front.png" },
    props = { rotation = "facing", hardness = 3.5, needs_tool = true },
})
mcl.shaped("dispenser", 1, { "ccc", "cbc", "crc" }, { c = "cobble", b = "bow", r = "redstone" })

local SHOT = { arrow = { "mcl:arrow", 22, 3 }, snowball = { "mcl:snowball", 18, 0 }, egg = { "mcl:egg", 18, 0 },
               fire_charge = { "mcl:fire_charge", 16, 5 }, experience_bottle = { "mcl:experience_bottle", 14, 0 } }
mcl.dispenser_shots = SHOT              -- (1.9: more arrows join it)

local function fire(x, y, z)
    local c = containers.at(x, y, z)
    local full = {}
    for i = 1, c:size("main") do if c:stack("main", i) then full[#full + 1] = i end end
    local mid = { x + 0.5, y + 0.5, z + 0.5 }
    if #full == 0 then mcl.sound("default_place_node_metal", mid, 0.6, 1.8) return end       -- just a click
    local i = full[math.random(#full)]
    local item, count, meta = c:stack("main", i)
    local d = mcl.mouth and mcl.mouth(x, y, z) or { 0, 0, -1 }          -- (1.5: any of six ways)
    local px, py, pz = x + 0.5 + d[1] * 0.75, y + 0.45 + d[2] * 0.75, z + 0.5 + d[3] * 0.75
    local shot = SHOT[item]
    -- (1.3) carts go onto a rail, boats onto water, and buckets pour or fill
    local fx, fy, fz = x + d[1], y + d[2], z + d[3]
    local front = engine.get_block_name(fx, fy, fz)
    local function one_less()
        if count > 1 then c:set_stack("main", i, item, count - 1, meta) else c:set_stack("main", i) end
    end
    local function keep(new)                          -- the changed bucket stays in the dispenser
        if count <= 1 then c:set_stack("main", i, new, 1) return end
        for s = 1, c:size("main") do
            if not c:stack("main", s) then c:set_stack("main", s, new, 1) one_less() return end
        end
        engine.drop_item(new, 1, px, py, pz) one_less()
    end
    -- (1.15) what other mods do with a thing and the block in front: fn(container, slot, x, y, z) -> true when done
    if mcl.dispense_special and mcl.dispense_special[item] and mcl.dispense_special[item](c, i, fx, fy, fz) then
        mcl.sound("default_place_node_metal", mid, 0.7, 1.2)
        return
    end
    if item == "firework_rocket" and mcl.launch_firework then       -- (1.4.6) up it goes
        mcl.launch_firework(px, py - 0.15, pz, meta, d)          -- (1.15: the way it faces)
        return one_less()
    elseif (item == "minecart" or item:find("_minecart$")) and front:find("rail") then
        entities.spawn("mcl:" .. item, fx + 0.5, fy + 0.07, fz + 0.5)
        mcl.sound("default_place_node_metal", mid, 0.7)
        return one_less()
    elseif item == "boat" and (front == "water" or (front == "air" and engine.get_block_name(fx, fy - 1, fz) == "water")) then
        local boat = entities.spawn("mcl:boat", fx + 0.5, front == "water" and fy + 1 or fy, fz + 0.5)
        if boat and (d[1] ~= 0 or d[3] ~= 0) then boat:set_yaw(math.deg(math.atan(d[3], d[1]))) end   -- (1.11: as it faces)
        mcl.sound("default_place_node_hard", mid, 0.7)
        return one_less()
    elseif item:find("^spawn_egg_") then                    -- (1.11: any of six ways, on top when it faces up)
        if not engine.is_replaceable(fx, fy, fz) then mcl.sound("default_place_node_metal", mid, 0.6, 1.8) return end
        mcl.placing = true
        local e = entities.spawn("mcl:" .. item:sub(#"spawn_egg_" + 1), fx + 0.5, fy + 0.05, fz + 0.5)
        mcl.placing = nil
        if not e then return end
        local name = tools.read_data(meta or "").name
        if type(name) == "string" and name ~= "" then e.data.name = name:sub(1, 40) e:set_nametag(e.data.name) end
        return one_less()
    elseif (item == "water_bucket" or item == "lava_bucket") and engine.is_replaceable(fx, fy, fz) then
        engine.set_block(fx, fy, fz, (item:gsub("_bucket", "")))
        mcl.sound("watersplash", mid, 0.6)
        return keep("bucket")
    elseif item == "bucket" and (front == "water" or front == "lava") and engine.is_fluid_source(fx, fy, fz) then
        engine.set_block(fx, fy, fz, "air")
        mcl.sound("watersplash", mid, 0.6)
        return keep(front .. "_bucket")
    elseif item == "tnt" then                                        -- (1.5) set down already lit
        explosions.prime(fx, fy, fz, { power = 4, breaks_blocks = true, fuse = 4, block = "tnt", drops = 1 })
        mcl.sound("default_place_node_hard", mid, 0.7)
        return one_less()
    elseif item == "bone_meal" and mcl.fertilize and mcl.fertilize(fx, fy, fz) then
        return one_less()
    elseif item == "flint_and_steel" then
        if front == "tnt" then
            engine.set_block(fx, fy, fz, "air")
            explosions.prime(fx, fy, fz, { power = 4, breaks_blocks = true, fuse = 4, block = "tnt", drops = 1 })
        elseif front == "air" then engine.set_block(fx, fy, fz, "fire")
        else mcl.sound("default_place_node_metal", mid, 0.6, 1.8) return end
        mcl.sound("fire_flint_and_steel", mid, 0.8)
        local t = tools.read_data(meta or "")                       -- it wears as it would in your hand
        local wear = (tonumber(t.wear) or 0) + 1
        if wear >= 64 then c:set_stack("main", i)
        else c:set_stack("main", i, item, 1, tools.with_data(meta or "", "wear", wear)) end
        return
    elseif (item == "carved_pumpkin" or item == "jack_o_lantern" or item == "wither_skeleton_skull") and front == "air"
        and (function()                                              -- (1.8) set down where it finishes a golem or a wither
            local under = engine.get_block_name(fx, fy - 1, fz)
            if item == "wither_skeleton_skull" then return under == "soul_sand" or under == "soul_soil" end
            return under == "snow_block" or under == "iron_block"
        end)() then
        engine.set_block(fx, fy, fz, item)
        if on_block_placed then on_block_placed(fx, fy, fz, item, "") end
        mcl.sound("default_place_node_hard", mid, 0.7)
        return one_less()
    elseif mcl.place_box and item:find("^shulker_box") then          -- (1.11) a shulker box is set down
        if mcl.place_box(fx, fy, fz, item, "up", meta) then return one_less() end
        return
    elseif item == "shield" then                                     -- (1.10) a shield, into an empty other hand
        for _, p in ipairs(entities.get_players()) do
            if math.floor(p.x) == fx and math.floor(p.z) == fz and p.y > fy - 1.2 and p.y < fy + 1 then
                mcl.tell(p.name, "shielded", meta or "")
                return one_less()
            end
        end
    elseif mcl.armor and mcl.armor.info(item) then                   -- (1.5) armour goes onto whoever stands there
        local function there(ex, ey, ez) return math.floor(ex) == fx and math.floor(ez) == fz and ey > fy - 1.2 and ey < fy + 1 end
        for _, p in ipairs(entities.get_players()) do
            if there(p.x, p.y, p.z) then
                mcl.tell(p.name, "dressed", item, meta or "")
                return one_less()
            end
        end
        if mcl.gear then
            for _, e in ipairs(entities.in_radius(fx + 0.5, fy + 0.5, fz + 0.5, 1.5)) do
                local ex, ey, ez = e:get_pos()
                if ex and there(ex, ey, ez) and mcl.gear.wear(e, (meta or "") ~= "" and item .. "|" .. meta or item) then
                    return one_less()
                end
            end
        end
    end
    if shot then
        ranged.shoot(shot[1], "", { px, py, pz }, { d[1], d[2] + 0.08, d[3] }, { speed = shot[2], damage = shot[3], spread = 4 })
        mcl.sound("mcl_bows_bow_shoot", mid, 0.8)
    else
        engine.drop_item((meta or "") ~= "" and item .. "|" .. meta or item, 1, px, py - 0.1, pz,
            d[1] * 4, d[2] * 4 + 1.2, d[3] * 4, 0)      -- (Minecraft: what a dispenser drops can be taken at once)
        mcl.sound("default_place_node_metal", mid, 0.7, 1.2)
    end
    if count > 1 then c:set_stack("main", i, item, count - 1, meta) else c:set_stack("main", i) end
end
for _, n in ipairs({ "dispenser", "dispenser_up", "dispenser_down" }) do mcl.redstone_triggers[n] = fire end

function mcl.game_cmd.shielded(meta)
    if hotbar.get_offhand and hotbar.get_offhand() == "" then
        hotbar.set_offhand("shield", 1, meta)
        mcl.sound("default_place_node_metal", nil, 0.8)
    else mcl.give("shield", 1, meta) end
end

-- armour from a dispenser: on, if that place is bare; otherwise it lands at your feet
function mcl.game_cmd.dressed(item, meta)
    local piece = mcl.armor.info(item)
    local slot = piece and mcl.armor.slot(piece.part)
    if slot and not slot.get() then
        slot.set({ name = item, count = 1, meta = meta })
        mcl.sound("default_place_node_metal", nil, 0.8)
    else mcl.give(item, 1, meta) end
end

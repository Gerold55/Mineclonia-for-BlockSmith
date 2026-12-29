-- The anvil (1.4): repair a tool with its material or with another like it, put their enchantments together,
-- and name things, for experience levels. It wears out with use, falls like sand and squashes what is under it.
local containers = require("containers")
local floor, random, min, max = math.floor, math.random, math.min, math.max

local ANVILS = { anvil = 1, chipped_anvil = 2, damaged_anvil = 3 }
local NEXT = { anvil = "chipped_anvil", chipped_anvil = "damaged_anvil", damaged_anvil = "air" }
local LIMIT = 40                          -- this many levels is "Too Expensive!" outside creative

local function material(item)
    local m = item:match("^(%a+)_")
    local of = { wooden = "planks", wood = "planks", stone = "cobble", iron = "iron_ingot", golden = "gold_ingot",
                 gold = "gold_ingot", diamond = "diamond", leather = "leather", chainmail = "iron_ingot", turtle = "scute", netherite = "netherite_ingot" }
    if item == "elytra" then return "phantom_membrane" end          -- (1.13)
    return m and (item:match("_pickaxe$") or item:match("_axe$") or item:match("_shovel$") or item:match("_hoe$")
        or item:match("_sword$") or item:match("_helmet$") or item:match("_chestplate$") or item:match("_leggings$")
        or item:match("_boots$")) and of[m] or nil
end

local function durability(item)
    return tools.max_wear(item) or 0                    -- (armour too: mcl_combat answers for it)
end

local function with_wear(meta, wear)
    local rest = (meta or ""):gsub("wear=%d+,?", ""):gsub(",$", "")
    if wear <= 0 then return rest end
    return "wear=" .. floor(wear) .. (rest ~= "" and "," .. rest or "")
end

-- what comes out: item, count, meta, price, and how many of the right-hand thing are used up
local function work(left, lcount, lmeta, right, rcount, rmeta, name, creative)
    if not left then return nil end
    lmeta, rmeta = lmeta or "", rmeta or ""
    local meta, price, used, changed = lmeta, 0, 0, false
    local prior = tonumber(tools.read_data(lmeta).worked) or 0
    local full = durability(left)
    if right then
        local mat = material(left)
        if mat == "cobble" and right == "blackstone" then mat = "blackstone" end      -- (1.16)
        if right == "enchanted_book" then                                -- (1.4.6) what the book holds goes onto the item
            used = 1
            local mine = enchantments.read(meta) or {}
            for ench, level in pairs(enchantments.read(rmeta) or {}) do
                local e = mcl.enchant_list and mcl.enchant_list[ench]
                if e and (creative or left == "enchanted_book" or mcl.enchant_takes(e, left)) then
                    local clash = false
                    for other in pairs(mine) do
                        local o = mcl.enchant_list[other]
                        if other ~= ench and o and e.group and o.group == e.group then clash = true end
                    end
                    if not clash then
                        local have = mine[ench] or 0
                        local to = have == level and min(e.max, level + 1) or max(have, level)
                        if to > have then
                            meta = enchantments.with(meta, ench, to)
                            price, changed = price + to * max(1, floor(5 / e.weight)), true     -- (books cost half)
                        end
                    end
                end
            end
            if not changed then return nil end
        elseif mat and right == mat and full > 0 then                       -- a quarter back for each piece
            local wear = tools.read_wear(meta)
            while used < rcount and wear > 0 do wear = max(0, wear - floor(full / 4)); used = used + 1; price = price + 1 end
            if used == 0 then return nil end
            meta, changed = with_wear(meta, wear), true
        elseif right == left and lcount == 1 and (full > 0 or mcl.enchant_kind and mcl.enchant_kind(left)) then
            used = 1
            local wear = tools.read_wear(lmeta)
            if full > 0 and wear > 0 then                               -- what both have left, and a little over
                local have = (full - wear) + (full - tools.read_wear(rmeta)) + floor(full * 0.12)
                meta, changed, price = with_wear(meta, max(0, full - have)), true, price + 2
            end
            local mine = enchantments.read(meta) or {}
            for ench, level in pairs(enchantments.read(rmeta) or {}) do
                local e = mcl.enchant_list and mcl.enchant_list[ench]
                if e then
                    local clash = false
                    for other in pairs(mine) do
                        local o = mcl.enchant_list[other]
                        if other ~= ench and o and e.group and o.group == e.group then clash = true end
                    end
                    if not clash then
                        local have = mine[ench] or 0
                        local to = have == level and min(e.max, level + 1) or max(have, level)
                        if to > have then
                            meta = enchantments.with(meta, ench, to)
                            price, changed = price + to * max(1, floor(10 / e.weight)), true
                        end
                    end
                end
            end
            if not changed then return nil end
        else
            return nil
        end
    end
    local worked_on = changed                                      -- (1.9: something besides the name)
    local old = tools.read_data(lmeta).name or ""
    if name ~= nil and name ~= old then
        meta = tools.with_data(meta, "name", name ~= "" and name or nil)
        price, changed = price + 1, true                          -- (1.8) naming costs a level
    end
    if not changed then return nil end
    price = price + (1 << min(prior, 6)) - 1               -- (1.8) each working about doubles what the next costs
    if worked_on then meta = tools.with_data(meta, "worked", prior + 1) end
    return left, lcount, meta, price, used
end

local names = {}                          -- "x,y,z" -> the name typed at that anvil
local function key(x, y, z) return x .. "," .. y .. "," .. z end

local function result(x, y, z, name, creative)
    local box = containers.at(x, y, z)
    local l, lc, lm = box:stack("left", 1)
    local r, rc, rm = box:stack("right", 1)
    return work(l, lc, lm, r, rc, rm, name, creative)
end

function mcl.world_cmd.anvil(who, x, y, z, name)
    local block = engine.get_block_name(x, y, z)
    if not ANVILS[block] or not mcl.near(who, x + 0.5, y + 0.5, z + 0.5) then return end
    name = tostring(name):sub(1, 30):gsub("[^%w %-%'!%?%.]", "")
    local creative = mcl.player_creative(who)
    local item, count, meta, price, used = result(x, y, z, name, creative)
    if not item then return end
    if not creative and (price >= LIMIT or not experience.take_levels(who, price)) then return end
    local box = containers.at(x, y, z)
    local r, rc, rm = box:stack("right", 1)
    box:set_stack("left", 1, item, count, meta)
    if used > 0 then
        if rc > used then box:set_stack("right", 1, r, rc - used, rm) else box:set_stack("right", 1, nil) end
    end
    local at = { x + 0.5, y + 0.8, z + 0.5 }
    if not creative and random() < 0.12 then
        local to = NEXT[block]
        if to == "air" then
            for _, list in ipairs({ "left", "right" }) do
                local n, c, m = box:stack(list, 1)
                if n then engine.drop_item((m and m ~= "") and (n .. "|" .. m) or n, c, at[1], at[2], at[3]) end
            end
            engine.set_block(x, y, z, "air")
        else
            containers.swap(x, y, z, to)
        end
    end
    mcl.sound("default_place_node_metal", at, 0.9, random() < 0.5 and 0.8 or 1)
end

-- ---- the screens: three anvils, one look ----
local typed = ""                          -- the name in the box, in this player's game
local BOX = { x = 60, y = 20, w = 110, h = 14 }
local function screen()
    return {
        title = "Repair & Name", image = "mcl_gui_anvil.png", tx = 60, ty = 6, h = 166, inv_y = 84,
        lists = { left = 1, right = 1 },
        slots = { { "left", 1, 27, 47, accept = function() return true end },
                  { "right", 1, 76, 47, accept = function() return true end } },
        draw = function(x0, y0, k)
            local l = mcl.open_stack and mcl.open_stack("left", 1)
            local r = mcl.open_stack and mcl.open_stack("right", 1)
            local item, count, meta, price
            if l then
                item, count, meta, price = work(l.name, l.count, l.meta, r and r.name, r and r.count, r and r.meta,
                                             typed ~= "" and typed or nil, engine.is_creative())
            end
            ui.draw_rect(x0 + BOX.x * k, y0 + BOX.y * k, BOX.w * k, BOX.h * k, 0.08, 0.06, 0.06, 0.95)
            local shown = typed ~= "" and typed or (l and (tools.read_data(l.meta or "").name or engine.get_block_description(l.name))) or ""
            ui.draw_text(shown .. "_", x0 + (BOX.x + 3) * k, y0 + (BOX.y + 11) * k, k * 0.42, 1, 1, 1)
            if not item then return end
            ui.draw_block_icon(item, x0 + 134 * k, y0 + 47 * k, 16 * k, meta)
            local creative = engine.is_creative()
            local can = creative or (price < LIMIT and experience.get() >= price)
            local text = (not creative and price >= LIMIT) and "Too Expensive!" or ("Enchantment Cost: " .. price)
            ui.draw_text(text, x0 + 168 * k - ui.text_width(text, k * 0.42), y0 + 74 * k, k * 0.42,
                         can and 0.3 or 0.9, can and 0.85 or 0.25, can and 0.15 or 0.2)
        end,
        click = function(mx, my, x0, y0, k, x, y, z)
            if mx < x0 + 130 * k or mx >= x0 + 154 * k or my < y0 + 43 * k or my >= y0 + 67 * k then return false end
            local l = mcl.open_stack and mcl.open_stack("left", 1)
            mcl.ask_world("anvil", x, y, z, typed ~= "" and typed or (l and tools.read_data(l.meta or "").name) or "")
            typed = ""
            return true
        end,
        char = function(codepoint)
            if #typed < 30 and codepoint >= 32 and codepoint < 127 then typed = typed .. string.char(codepoint) end
            return true
        end,
        key = function(k)
            if k == ui.keys.BACKSPACE then typed = typed:sub(1, -2) return true end
            return k ~= ui.keys.E or typed ~= ""
        end,
    }
end

for name, stage in pairs(ANVILS) do
    local title = ({ "Anvil", "Slightly Damaged Anvil", "Very Damaged Anvil" })[stage]
    containers.register(name, {
        description = title, lists = { left = 1, right = 1 }, tool = "pickaxe",
        texture = "mcl_anvil.png",
        props = { model = "models/mcl_" .. (stage == 1 and "anvil" or stage == 2 and "chipped" or "damaged") .. ".json",
                  rotation = "facing", hardness = 5, needs_tool = true, transparent = true, waterloggable = false,
                  gravity = true, selection_box = { 0, 0, 0.125, 1, 1, 0.875 }, collision_box = true },
    })
    mcl.register_screen(name, screen())
end
mcl.shaped("anvil", 1, { "bbb", " i ", "iii" }, { b = "iron_block", i = "iron_ingot" })
mcl.creative_add("Functional Blocks", { "anvil", "chipped_anvil", "damaged_anvil" })

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if ANVILS[block] and not sneaking then
        if not repeat_click then typed = ""; containers.open(x, y, z, block) end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

-- ---- falling: two hurt for each block after the first, and it breaks the small things it lands on ----
local FRAGILE = { "torch", "lever", "button", "repeater", "flower_pot", "rail", "head", "skull" }
local falls, tick = {}, 0
local previous_update = on_update
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    if not (mcl.playing() and mcl.authority() and world.get_falling_blocks) then return end
    tick = tick + dt
    if tick < 0.05 then return end
    tick = 0
    local seen = {}
    for _, f in ipairs(world.get_falling_blocks()) do
        if ANVILS[f.name] then
            local x, z = floor(f.x), floor(f.z)
            local k = x .. "," .. z
            seen[k] = true
            local d = falls[k] or { top = f.y, hit = {} }
            falls[k] = d
            d.top = max(d.top, f.y)
            d.x, d.y, d.z = f.x, f.y, f.z
            local fallen = d.top - f.y
            local below = engine.get_block_name(x, floor(f.y - 0.6), z)
            for _, word in ipairs(FRAGILE) do
                if below:find(word, 1, true) then
                    engine.set_block(x, floor(f.y - 0.6), z, "air")
                    break
                end
            end
            local hurt = min(40, floor(fallen - 1) * 2)
            if hurt > 0 then
                for _, e in ipairs(entities.in_radius(x + 0.5, f.y - 0.5, z + 0.5, 1.2)) do
                    local ex, ey, ez = e:get_pos()
                    if not d.hit[e.id] and floor(ex) == x and floor(ez) == z and ey < f.y and ey > f.y - 2 then
                        d.hit[e.id] = true
                        e:damage(hurt)
                    end
                end
                for _, p in ipairs(entities.get_players()) do
                    if not d.hit[p.name] and floor(p.x) == x and floor(p.z) == z and p.y < f.y and p.y > f.y - 2.5 then
                        d.hit[p.name] = true
                        entities.damage_player(p.name, hurt, "You were squashed by a falling anvil")
                    end
                end
            end
        end
    end
    for k, d in pairs(falls) do
        if not seen[k] then
            falls[k] = nil                                  -- it has landed: the clang
            if d.y and d.top - d.y > 0.2 then mcl.sound("default_place_node_metal", { d.x, d.y, d.z }, 1, 0.6) end
        end
    end
end

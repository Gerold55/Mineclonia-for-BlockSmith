-- The inventory: 9 hotbar slots (the engine's) and 27 more kept with the world.
-- Screens (inventory, crafting table, chest, furnace, creative) drawn on Pixel Perfection's GUI images.
local containers = require("containers")
local furnaces = require("furnaces")

local SIZE = 27
local inv = {}                -- [i] = { name, count, meta }
local loaded_world = nil
local S = {}        -- the open screen: kind, x, y, z, grid, cursor

local function save()
    local lines = {}
    for i = 1, SIZE do
        local s = inv[i]
        lines[i] = s and (s.name .. " " .. s.count .. " " .. (s.meta or "")) or ""
    end
    mcl.save("mcl:inv", table.concat(lines, "\n"))
end

-- What is on the cursor or in the crafting grid while a screen is open is kept too ("mcl:held"), so it isn't
-- lost by quitting or dropping out of a game with a screen open. It is handed back the next time.
local held_text = ""          -- as last written
local give_back               -- seconds left before handing back what was held last time

local function save_held()
    local lines = {}
    local function add(s) if s then lines[#lines + 1] = s.name .. " " .. s.count .. " " .. (s.meta or "") end end
    if S and S.kind then
        add(S.cursor)
        for i = 1, 9 do add(S.grid[i]) end
    end
    local text = table.concat(lines, "\n")
    if text ~= held_text then held_text = text; mcl.save("mcl:held", text) end
end

local function load_inv()
    give_back = 1             -- (after the hotbar has been put back)
    inv = {}
    local i = 0
    for line in (mcl.load("mcl:inv") .. "\n"):gmatch("(.-)\n") do
        i = i + 1
        local name, count, meta = line:match("^(%S+) (%d+) ?(.*)$")
        if name and i <= SIZE then inv[i] = { name = name, count = tonumber(count), meta = meta } end
    end
end

mcl.restored[#mcl.restored + 1] = load_inv

-- The hotbar uses the pack's picture too
local function style_hotbar()
    local bar, selected = engine.find_texture("mcl_hotbar.png"), engine.find_texture("mcl_hotbar_selected.png")
    if bar and selected then
        hotbar.set_texture(bar)
        hotbar.set_selected_texture(selected)
    end
end

local function check_world()
    local w = engine.get_active_world and engine.get_active_world()
    if w and w ~= loaded_world then loaded_world = w; load_inv(); style_hotbar() end
end

-- ---- slots: anything with get() and set(stack or nil) ----
local function hot(i)
    return {
        get = function()
            local name, count, meta = hotbar.get_slot(i)
            if not name or name == "" or name == "air" or count <= 0 then return nil end
            return { name = name, count = count, meta = meta }
        end,
        set = function(s)
            if s then hotbar.set_slot(i, s.name, s.count, s.meta or "") else hotbar.set_slot(i, "air", 0, "") end
        end,
    }
end

local function offhand()                      -- (1.9) the other hand
    return {
        get = function()
            local name, count, meta = hotbar.get_offhand()
            if not name or name == "" or name == "air" or count <= 0 then return nil end
            return { name = name, count = count, meta = meta }
        end,
        set = function(s)
            if s then hotbar.set_offhand(s.name, s.count, s.meta or "") else hotbar.set_offhand("") end
        end,
    }
end

local function stored(i)
    return { get = function() return inv[i] end, set = function(s) inv[i] = s; save() end }
end

-- A guest's game has no chest to read: the host sends what is in it, and is told of every move.
local remote          -- { x, y, z, lists, burn, progress } for the screen that is open in a guest's game
local sent = 0        -- moves this guest has made on it (the host says how many it has seen)

local function guest_slot(x, y, z, list, i, accept)
    local function get()
        local s = remote and remote.lists[list] and remote.lists[list][i]
        if s and s ~= 0 then return { name = s[1], count = s[2], meta = s[3] } end
    end
    return {
        accept = accept, get = get,
        set = function(s)
            if not remote or not remote.lists[list] then return end
            local old = get()
            remote.lists[list][i] = s and { s.name, s.count, s.meta or "" } or 0
            sent = sent + 1
            mcl.ask_world("cset", x, y, z, list, i, s and s.name or "", s and s.count or 0, s and s.meta or "",
                old and old.name or "", old and old.count or 0, old and old.meta or "")
        end,
    }
end

-- Screens other mods add (brewing stand, enchantment table). mcl.register_screen(block, def):
--   title, image (a 256x256 GUI picture), tx, ty, h, inv_y     the picture and where the player's slots are
--   lists = { name = slots }                                   what the block holds
--   slots = { { list, i, x, y, accept = function(item) } }     where those are drawn (take_only: shift+click won't fill it)
--   state = function(x, y, z) -> table                         (where the world runs) sent to every screen
--   draw = function(x0, y0, k, state, blit, x, y, z)           extra drawing over the picture
--   click = function(mx, my, x0, y0, k, x, y, z, button)       true when it used the click
mcl.screens = mcl.screens or {}
local extra = mcl.screens
function mcl.register_screen(block, def) extra[block] = def end

mcl.screen_alias = mcl.screen_alias or {}        -- block name -> the screen it shares with others
local function kind_of(block)
    if mcl.screen_alias[block] then return mcl.screen_alias[block] end
    if extra[block] then return block end
    if block == "chest" or block == "chest_open" or block == "trapped_chest" or block == "trapped_chest_open" then return "chest" end
    if block and block:find("^furnace") then return "furnace" end
    if block == "dispenser" then return "dispenser" end
end
-- A chest on a minecart is "cart", its id, 0 in place of x, y, z.
local function box_at(x, y, z)
    if x == "cart" then return mcl.cart_box(y) end
    return containers.at(x, y, z)
end
local function kind_at(x, y, z)
    if x == "cart" then
        local box = mcl.cart_box(y)
        return box and (box.kind or (box.size() == 5 and "hopper" or "chest")) or nil
    end
    return kind_of(engine.get_block_name(x, y, z))
end
local function near_box(who, x, y, z, reach)
    if x == "cart" then
        local box = mcl.cart_box(y)
        if not box then return false end
        local cx, cy, cz = box.pos()
        return mcl.near(who, cx, cy + 0.5, cz, reach)
    end
    return mcl.near(who, x + 0.5, y + 0.5, z + 0.5, reach)
end
local function box_sound(name, x, y, z)
    if x ~= "cart" then mcl.sound(name, { x + 0.5, y + 0.5, z + 0.5 }, 0.7)
    else mcl.sound(name, nil, 0.7) end
end

local function chest_slot(x, y, z, list, i, accept)
    if not mcl.authority() then return guest_slot(x, y, z, list, i, accept) end
    local h = box_at(x, y, z)
    if not h then return { accept = function() return false end, get = function() end, set = function() end } end
    return {
        accept = accept,
        get = function()
            local name, count, meta = h:stack(list, i)
            if name then return { name = name, count = count, meta = meta } end
        end,
        set = function(s)
            -- a box put there by a script has no slots yet: make them, or what you put in would be lost
            local block = x ~= "cart" and engine.get_block_name(x, y, z)
            if extra[block] then
                for l, size in pairs(extra[block].lists) do if h:size(l) < size then h:resize(l, size) end end
            else
                local main = block == "dispenser" and 9 or 27
                for _, l in ipairs(list == "main" and { "main" } or { "input", "fuel", "output" }) do
                    if h:size(l) < (l == "main" and main or 1) then h:resize(l, l == "main" and main or 1) end
                end
            end
            if s then h:set_stack(list, i, s.name, s.count, s.meta) else h:set_stack(list, i) end
        end,
    }
end

local function same(a, b) return a and b and a.name == b.name and (a.meta or "") == (b.meta or "") end

-- Puts a stack into a list of slots; returns how many did not fit
local function add_to(slots, name, count, meta)
    local max = mcl.max_stack(name)
    local probe = { name = name, meta = meta or "" }
    for pass = 1, 2 do
        for _, slot in ipairs(slots) do
            if count <= 0 then return 0 end
            local s = slot.get()
            if (not slot.accept or slot.accept(name)) then
                if pass == 1 and same(s, probe) and s.count < max then
                    local n = math.min(count, max - s.count)
                    slot.set({ name = name, count = s.count + n, meta = meta })
                    count = count - n
                elseif pass == 2 and not s then
                    local n = math.min(count, max)
                    slot.set({ name = name, count = n, meta = meta })
                    count = count - n
                end
            end
        end
    end
    return count
end

local function hot_slots()
    local t = {}
    for i = 1, hotbar.get_slot_count() do t[#t + 1] = hot(i) end
    return t
end
local function stored_slots()
    local t = {}
    for i = 1, SIZE do t[#t + 1] = stored(i) end
    return t
end

-- Give the player items: hotbar first, then the inventory. Returns how many did not fit.
function mcl.give(name, count, meta)
    check_world()
    local left = add_to(hot_slots(), name, count or 1, meta)
    if left > 0 then left = add_to(stored_slots(), name, left, meta) end
    return left
end

function mcl.clear_inventory()
    for i = 1, hotbar.get_slot_count() do hot(i).set(nil) end
    inv = {}
    S.cursor = nil                          -- (1.16: /clear takes what is on the cursor and in the crafting squares too)
    if S.grid then for i = 1, 9 do S.grid[i] = nil end end
    save()
end

-- (commands) put something in slot n (0-26) of the inventory
function mcl.set_inventory(n, name, count, meta)
    if n < 0 or n >= SIZE then return false end
    inv[n + 1] = (name and name ~= "air" and (count or 0) > 0) and { name = name, count = count, meta = meta or "" } or nil
    save()
    return true
end
-- (commands) take away up to `most` of one item (nil: all of it); 0 only counts them. Returns how many
function mcl.remove_item(name, most)
    local left, found = most, 0
    local function take(stack, put)
        if not stack or stack.name ~= name or (most and most > 0 and left <= 0) then return end
        local n = (not most or most == 0) and stack.count or math.min(left, stack.count)
        found = found + n
        if most == 0 then return end
        if most then left = left - n end
        if n >= stack.count then put(nil) else put({ name = stack.name, count = stack.count - n, meta = stack.meta }) end
    end
    for _, slot in ipairs(hot_slots()) do take(slot.get(), slot.set) end
    for i = 1, SIZE do take(inv[i], function(s) inv[i] = s end) end
    if hotbar.get_offhand then take(offhand().get(), offhand().set) end
    if S.kind then                             -- (1.16: the cursor and the crafting squares count too)
        take(S.cursor, function(s) S.cursor = s end)
        for i = 1, 9 do if S.grid[i] then take(S.grid[i], function(s) S.grid[i] = s end) end end
    end
    save()
    return found
end

-- Everything the player carries, for dropping on death
function mcl.take_everything()
    local out = {}
    for _, slot in ipairs(hot_slots()) do
        local s = slot.get()
        if s then out[#out + 1] = s end
    end
    for i = 1, SIZE do if inv[i] then out[#out + 1] = inv[i] end end
    if hotbar.get_offhand then                                 -- (what the other hand held falls too)
        local s = offhand().get()
        if s then out[#out + 1] = s; offhand().set(nil) end
    end
    for i = #out, 1, -1 do                                     -- (1.11: Curse of Vanishing goes with its owner)
        if mcl.cursed and mcl.cursed(out[i], "vanishing") then table.remove(out, i) end
    end
    mcl.clear_inventory()
    return out
end

-- everything this player has: hotbar, inventory, what is on the cursor and in the crafting squares
function mcl.carried_stacks()
    local out = {}
    for _, slot in ipairs(hot_slots()) do local s = slot.get() if s then out[#out + 1] = s end end
    for i = 1, SIZE do if inv[i] then out[#out + 1] = inv[i] end end
    if S and S.kind then
        if S.cursor then out[#out + 1] = S.cursor end
        for i = 1, 9 do if S.grid[i] then out[#out + 1] = S.grid[i] end end
    end
    return out
end

-- ---- the screen ----

local function give_or_drop(s)
    local left = mcl.give(s.name, s.count, s.meta)
    if left > 0 then engine.drop_item((s.meta and s.meta ~= "") and (s.name .. "|" .. s.meta) or s.name, left) end
end

local function grid_slot(i)
    return { get = function() return S.grid[i] end, set = function(s) S.grid[i] = s end }
end

local function result()
    local w = mcl.windows[S.kind]
    if w and w.result then
        local out, count, meta = w.result()
        return out, count, meta or ""
    end
    local names, metas = {}, {}
    for i = 1, S.size * S.size do
        names[i] = S.grid[i] and S.grid[i].name or ""
        metas[i] = S.grid[i] and S.grid[i].meta or ""
    end
    local out, count, meta = mcl.find_recipe(names, S.size, metas)
    if out and mcl.recipe_allowed and not mcl.recipe_allowed(out) then return nil end   -- (doLimitedCrafting)
    return out, count, meta or ""
end

local function use_up_grid()
    local w = mcl.windows[S.kind]
    if w and w.consume then w.consume() return end
    local stays = {}                                           -- (a book being copied isn't used up)
    for i = 1, S.size * S.size do
        local s = S.grid[i]
        if s and mcl.stays and mcl.stays[s.name] and mcl.stays[s.name](S.grid) then stays[i] = true end
    end
    for i = 1, S.size * S.size do
        local s = S.grid[i]
        if s and not stays[i] then
            s.count = s.count - 1
            local back = mcl.keeps and mcl.keeps[s.name]        -- (a milk bucket leaves the bucket)
            if s.count <= 0 then S.grid[i] = back and { name = back, count = 1, meta = "" } or nil end
        end
    end
end

-- Left click: pick up, put down, merge or swap. Right click: take half, or put one.
-- a slot may refuse to give up what is in it: slot.locked() -> true
local function locked(slot) return slot.locked ~= nil and slot.locked() end

local function click_slot(slot, button)
    if locked(slot) then return end
    local s, c = slot.get(), S.cursor
    if c and slot.accept and not slot.accept(c.name) then
        if s and same(s, c) and c.count + s.count <= mcl.max_stack(c.name) then
            c.count = c.count + s.count; slot.set(nil)
        elseif s and not c then slot.set(nil); S.cursor = s end
        return
    end
    if button == "right" then
        if not c and s then
            local half = math.ceil(s.count / 2)
            S.cursor = { name = s.name, count = half, meta = s.meta }
            slot.set(s.count > half and { name = s.name, count = s.count - half, meta = s.meta } or nil)
        elseif c and (not s or (same(s, c) and s.count < mcl.max_stack(c.name))) then
            slot.set({ name = c.name, count = (s and s.count or 0) + 1, meta = c.meta })
            c.count = c.count - 1
            if c.count <= 0 then S.cursor = nil end
        end
    elseif not c then
        if s then S.cursor = s; slot.set(nil) end
    elseif same(s, c) then
        local n = math.min(c.count, mcl.max_stack(c.name) - s.count)
        slot.set({ name = s.name, count = s.count + n, meta = s.meta })
        c.count = c.count - n
        if c.count <= 0 then S.cursor = nil end
    else
        slot.set(c); S.cursor = s
    end
end

-- Shift+click: send the stack to the other side of the screen
local function quick_move(slot, targets)
    local s = slot.get()
    if not s or locked(slot) then return end
    local left = add_to(targets, s.name, s.count, s.meta)
    slot.set(left > 0 and { name = s.name, count = left, meta = s.meta } or nil)
end

-- ---- drawing: all positions are in the GUI image's own pixels, times the scale ----
local function scale(W, H) return math.max(1, math.floor(math.min(W / 210, H / 230))) end

-- part of a 256x256 GUI image
local function blit(image, x, y, u, v, w, h, k)
    ui.draw_image(image, x, y, w * k, h * k, u / 256, v / 256, (u + w) / 256, (v + h) / 256)
end

local function draw_stack(s, x, y, k)
    if not s then return end
    local live = mcl.live_icon and mcl.live_icon[s.name]         -- compass needle, clock face
    if live then ui.draw_image(live(), x, y, 16 * k, 16 * k) else ui.draw_block_icon(s.name, x, y, 16 * k, s.meta or "") end     -- (its data decides the glint)
    local wear = tonumber((s.meta or ""):match("wear=(%d+)"))
    local max = wear and tools.max_wear(s.name)
    if max and max > 0 then
        local left = math.max(0, 1 - wear / max)
        ui.draw_rect(x + 2 * k, y + 13 * k, 13 * k, 2 * k, 0, 0, 0, 1)
        ui.draw_rect(x + 2 * k, y + 13 * k, 13 * k * left, k, math.min(1, 2 - 2 * left), math.min(1, 2 * left), 0, 1)
    end
    if s.count > 1 then
        local text, ts = tostring(s.count), k * 0.45
        ui.draw_text(text, x + 17 * k - ui.text_width(text, ts), y + 16 * k, ts, 1, 1, 1)
    end
end

local function inside(mx, my, x, y, k) return mx >= x - k and mx < x + 17 * k and my >= y - k and my < y + 17 * k end

-- mods add grey lines under an item's name: mcl.tooltip_lines[#mcl.tooltip_lines + 1] = function(stack, lines)
mcl.tooltip_lines = mcl.tooltip_lines or {}
-- (1.13) rare things have coloured names: 1 uncommon (yellow), 2 rare (aqua), 3 epic (magenta)
local RARITY = { creeper_head = 1, dragon_head = 1, zombie_head = 1, skeleton_skull = 1, player_head = 1, dragon_breath = 1,
    elytra = 1, enchanted_book = 1, experience_bottle = 1, heart_of_the_sea = 1, nether_star = 1, totem_of_undying = 1,
    wither_skeleton_skull = 1, beacon = 2, conduit = 2, end_crystal_item = 2, golden_apple = 2,
    command_block = 3, chain_command_block = 3, repeating_command_block = 3, dragon_egg = 3, enchanted_golden_apple = 3,
    knowledge_book = 3, barrier = 3, structure_block = 3 }
local RARE_COLOURS = { { 1, 1, 0.33 }, { 0.33, 1, 1 }, { 1, 0.33, 1 } }
local function name_colour(stack)
    local name = stack and stack.name or ""
    local rank = RARITY[name] or ((name:find("^disc_")) and 2) or 0
    if name ~= "enchanted_book" and stack and (stack.meta or "") ~= "" and next(enchantments.read(stack.meta) or {}) then
        rank = math.max(rank + 1, 2)
        if rank > 3 then rank = 3 end
    end
    return RARE_COLOURS[rank]
end

local function draw_tooltip(text, mx, my, k, W, stack)
    local ts = k * 0.45
    local given = stack and stack.meta and tools.read_data(stack.meta).name      -- (named on an anvil)
    local lines = { given or text }
    if stack then for _, f in ipairs(mcl.tooltip_lines) do f(stack, lines) end end
    if stack and mcl.search_category then lines[#lines + 1] = mcl.search_category(stack.name) end   -- (1.6)
    if stack and stack.name and engine.advanced_tooltips and engine.advanced_tooltips() then      -- (1.4: F3+H)
        local max = tools.max_wear(stack.name)
        if max and max > 0 then
            local wear = tonumber(tostring(stack.meta or ""):match("wear=(%d+)")) or 0
            lines[#lines + 1] = "Durability: " .. (max - wear) .. " / " .. max
        end
        local colour = mcl.armor and mcl.armor.colour(stack.meta)
        if colour then lines[#lines + 1] = "Colour: #" .. colour end
        lines[#lines + 1] = stack.name .. " (#" .. tostring(engine.get_block_id(stack.name)) .. ")"
    end
    local rare = name_colour(stack)
    if rare and type(lines[1]) ~= "table" then lines[1] = { lines[1], rare[1], rare[2], rare[3] } end
    local w, h = 0, 10 * k
    local function words(l) return type(l) == "table" and l[1] or l end          -- (a line may be { text, r, g, b })
    for _, l in ipairs(lines) do w = math.max(w, ui.text_width(words(l), ts)) end
    if W and mx + w + 12 * k > W then mx = math.max(0, mx - w - 18 * k) end      -- (left of the cursor near the edge)
    ui.draw_rect(mx + 6 * k, my - h, w + 6 * k, h + 2 * k + (#lines - 1) * 9 * k, 0.08, 0.03, 0.12, 0.94)
    for i, l in ipairs(lines) do
        local grey = i > 1 and 0.66 or 1
        local own = type(l) == "table"
        ui.draw_text(words(l), mx + 9 * k, my - 2 * k + (i - 1) * 9 * k, ts, own and l[2] or grey, own and l[3] or grey, own and l[4] or grey)
    end
end

local function all_player_slots()
    local all = hot_slots()
    for _, s in ipairs(stored_slots()) do all[#all + 1] = s end
    return all
end

-- ---- the open screen: its picture and its slots ----
local controls, show_drag, shortcut, I          -- the mouse and keys, further down
local screens = {
    inventory = { title = "Crafting", tx = 98, ty = 6, image = "mcl_gui_inventory.png", h = 166, inv_y = 84 },
    table     = { title = "Crafting Table", tx = 30, ty = 5, image = "mcl_gui_crafting_table.png", h = 166, inv_y = 84 },
    furnace   = { title = "Furnace", tx = 8, ty = 5, image = "mcl_gui_furnace.png", h = 166, inv_y = 84 },
    chest     = { title = "Chest", tx = 8, ty = 6, image = "mcl_gui_chest.png", h = 167, inv_y = 85 },
    dispenser = { title = "Dispenser", tx = 8, ty = 5, image = "mcl_gui_dispenser.png", h = 166, inv_y = 84 },
}

-- Windows other mods open that aren't a block's storage (trading, the ender chest, a book). mcl.register_window(name, def):
--   title, image, tx, ty, h, inv_y    as for a screen; title may be a function
--   layout(add, player_slots, result_at, grid)   add(x, y, slot, quick) for each slot; grid(i) is one of the window's own
--                                     squares (given back when it closes); result_at(x, y) shows what result() makes
--   result() -> name, count, meta     consume() takes what it costs
--   draw(x0, y0, k, blit)             click(mx, my, x0, y0, k, button) -> true when used
--   render(W, H)                      the whole screen is the window's own (a book)
--   key(key, action, mods) -> true    closed()
--   w, inv_x, sheet = { width, height }   a screen wider than usual, drawn from a picture of that size
mcl.windows = {}
function mcl.register_window(name, def) mcl.windows[name] = def end
local function screen_def() return mcl.windows[S.kind] or extra[S.kind] or screens[S.kind] end

-- Every slot of the open screen: { x, y, slot, quick = where Shift+click sends it, result }
local function layout()
    local list = {}
    local function add(x, y, slot, quick) list[#list + 1] = { x = x, y = y, slot = slot, quick = quick } end
    local container = {}                       -- where Shift+click from the player's slots goes

    if S.kind == "inventory" or S.kind == "table" then
        local gx, gy, ox, oy = 98, 18, 154, 28
        if S.kind == "table" then gx, gy, ox, oy = 30, 17, 124, 35 end
        for i = 1, S.size * S.size do
            add(gx + ((i - 1) % S.size) * 18, gy + (i - 1) // S.size * 18, grid_slot(i), all_player_slots)
        end
        list[#list + 1] = { x = ox, y = oy, result = true }
        if S.kind == "inventory" and mcl.armor then
            for i, part in ipairs({ "helmet", "chestplate", "leggings", "boots" }) do
                add(8, 8 + (i - 1) * 18, mcl.armor.slot(i), all_player_slots)
                list[#list].ghost = "mcl_empty_armor_" .. part .. ".png"
            end
            if hotbar.get_offhand then
                add(77, 62, offhand(), all_player_slots)
                list[#list].ghost = "mcl_empty_armor_shield.png"
            end
        end
    elseif S.kind == "chest" then
        for i = 1, 27 do
            local slot = chest_slot(S.x, S.y, S.z, "main", i)
            container[i] = slot
            add(8 + ((i - 1) % 9) * 18, 18 + (i - 1) // 9 * 18, slot, all_player_slots)
        end
    elseif S.kind == "dispenser" then
        for i = 1, 9 do
            local slot = chest_slot(S.x, S.y, S.z, "main", i)
            container[i] = slot
            add(62 + ((i - 1) % 3) * 18, 17 + (i - 1) // 3 * 18, slot, all_player_slots)
        end
    elseif mcl.windows[S.kind] then
        local w = mcl.windows[S.kind]
        if w.layout then
            w.layout(function(x, y, slot, quick) container[#container + 1] = slot; add(x, y, slot, quick or all_player_slots) end,
                     all_player_slots, function(x, y) list[#list + 1] = { x = x, y = y, result = true } end, grid_slot)
        end
        if w.result then container = {} end      -- (Shift+click has nowhere of its own to go: hotbar <-> inventory)
    elseif extra[S.kind] then
        for _, d in ipairs(extra[S.kind].slots) do
            local slot = chest_slot(S.x, S.y, S.z, d[1], d[2], d.accept)
            if not d.take_only then container[#container + 1] = slot end
            add(d[3], d[4], slot, all_player_slots)
        end
    elseif S.kind == "furnace" then
        local accepts = { input = function(n) return furnaces.recipe_for(n) ~= nil and furnaces.takes(engine.get_block_name(S.x, S.y, S.z), n) end,
                          fuel = function(n) return furnaces.fuel_time(n) > 0 end,
                          output = function() return false end }
        for _, f in ipairs({ { "input", 56, 17 }, { "fuel", 56, 53 }, { "output", 116, 35 } }) do
            local slot = chest_slot(S.x, S.y, S.z, f[1], 1, accepts[f[1]])
            if f[1] ~= "output" then container[#container + 1] = slot end
            add(f[2], f[3], slot, all_player_slots)
        end
    end

    -- (on your own screen armour goes onto you first: its slots only take their own piece)
    local function onto_you(rest)
        if S.kind ~= "inventory" or not mcl.armor then return rest end
        local t = {}
        for i = 1, 4 do t[#t + 1] = mcl.armor.slot(i) end
        for _, s in ipairs(rest) do t[#t + 1] = s end
        return t
    end
    -- (1.15) at a crafting table, Shift+click sends into the grid; what doesn't fit crosses over as before
    local function into_grid(rest)
        if S.kind ~= "table" then return rest end
        local t = {}
        for i = 1, 9 do t[#t + 1] = grid_slot(i) end
        for _, s in ipairs(rest) do t[#t + 1] = s end
        return t
    end
    local y = screen_def().inv_y
    for i = 1, SIZE do
        add((screen_def().inv_x or 8) + ((i - 1) % 9) * 18, y + (i - 1) // 9 * 18, stored(i),
            function() return #container > 0 and container or into_grid(onto_you(hot_slots())) end)
        list[#list].bottom = true
    end
    for i = 1, hotbar.get_slot_count() do
        add((screen_def().inv_x or 8) + (i - 1) * 18, y + 58, hot(i),
            function() return #container > 0 and container or into_grid(onto_you(stored_slots())) end)
        list[#list].bottom, list[#list].hot = true, i
    end
    return list
end

local function origin(W, H)
    local k = scale(W, H)
    local shift = mcl.book and mcl.book.offset(S.kind) or 0            -- (1.12: room for the recipe book)
    return math.floor((W - (screen_def().w or 176) * k) / 2 + shift * k), math.floor((H - screen_def().h * k) / 2), k
end

local function take_result(shift)
    local out, count, meta = result()
    if not out then return end
    local c, made = S.cursor, 0
    if shift then
        for _ = 1, 64 do
            local o, n, m = result()
            if o ~= out then break end
            use_up_grid()
            give_or_drop({ name = o, count = n, meta = m })
            made = made + n
        end
    elseif not c then
        S.cursor = { name = out, count = count, meta = meta }; use_up_grid(); made = count
    elseif c.name == out and (c.meta or "") == (meta or "") and c.count + count <= mcl.max_stack(out) then
        c.count = c.count + count; use_up_grid(); made = count
    end
    if made > 0 and not mcl.windows[S.kind] and mcl.stat then mcl.stat(nil, "crafted:" .. out, made) end
end

-- what is in a slot of the block whose screen is open (for that screen's own drawing)
function mcl.open_stack(list, i)
    if not S.kind or not extra[S.kind] then return nil end
    return chest_slot(S.x, S.y, S.z, list, i).get()
end

function mcl.close_screen()
    if not S.kind then return end
    local w = mcl.windows[S.kind]
    if w and w.closed then w.closed() end
    local mine_ = extra[S.kind]                                -- (a block's screen may have something to do on closing)
    if mine_ and mine_.closed then mine_.closed(S.x, S.y, S.z) end
    if S.kind == "chest" then
        box_sound("default_chest_close", S.x, S.y, S.z)
        if S.x ~= "cart" then mcl.chest_closed(S.x, S.y, S.z) end
    end
    if remote then mcl.ask_world("cclose", S.x, S.y, S.z); remote = nil end
    S.kind = nil
    if mcl.book then mcl.book.closed() end
    if S.cursor then give_or_drop(S.cursor); S.cursor = nil end
    for i, s in pairs(S.grid) do give_or_drop(s); S.grid[i] = nil end
    save_held()
    if engine.is_inventory_open() then engine.set_inventory_open(false) end
end

local function open(kind, x, y, z)
    if engine.get_game_mode and engine.get_game_mode() == "spectator" then return end
    check_world()
    mcl.close_screen()
    S = { kind = kind, x = x, y = y, z = z, grid = {}, size = kind == "table" and 3 or 2 }
    I.fresh = true
    if mcl.stat then                                           -- (1.14: the furnaces' cousins and barrels count apart)
        local block = type(x) == "number" and engine.get_block_name(x, y, z) or ""
        block = block:gsub("_lit$", ""):gsub("_open$", "")
        local counted = (block == "barrel" or block == "blast_furnace" or block == "smoker") and block
            or (block:find("anvil") and "anvil") or (block:find("^grindstone") and "grindstone") or kind
        mcl.stat(nil, "opened:" .. counted)
    end
    if kind == "chest" then
        box_sound("default_chest_open", x, y, z)
        if x ~= "cart" then mcl.chest_opened(x, y, z) end
    end
    engine.set_inventory_open(true)
end

local previous_render = render_inventory
-- ---- (1.5) a container or command block renamed at an anvil keeps its name where it is put down ----
local function block_name_key(x, y, z) return "bname:" .. x .. "," .. y .. "," .. z end
local function custom_title(x, y, z)
    if type(x) ~= "number" then return nil end
    local n = engine.get_shared and engine.get_shared(block_name_key(x, y, z)) or ""
    if n == "" and engine.is_authority() and engine.get_block_data then
        local d = engine.get_block_data(x, y, z)
        n = type(d) == "table" and d.values and d.values.name or ""
    end
    return n ~= "" and n or nil
end
mcl.block_title = custom_title
local holding_name = nil                 -- (the name on what is in your hand, kept from before it is used up)
local naming = {}                       -- names waiting for their block: a guest's word can beat the block here
local function give_name(n)
    if not containers.defs[engine.get_block_name(n.x, n.y, n.z)] then return false end
    if n.name ~= "" then containers.at(n.x, n.y, n.z):set("name", n.name) end
    if engine.set_shared then engine.set_shared(block_name_key(n.x, n.y, n.z), n.name) end
    return true
end
function mcl.world_cmd.name_block(who, x, y, z, name, own)      -- own: the world's own call
    if not own and not mcl.near(who, x + 0.5, y + 0.5, z + 0.5, 10) then return end
    local n = { x = x, y = y, z = z, name = type(name) == "string" and name:sub(1, 40) or "", left = 3 }
    if not give_name(n) then naming[#naming + 1] = n end
end
local placed_before = on_block_placed
function on_block_placed(x, y, z, block, ...)
    if containers.defs[block] and (holding_name or (engine.get_shared(block_name_key(x, y, z)) or "") ~= "") then
        mcl.ask_world("name_block", x, y, z, holding_name or "")
    end
    if placed_before then return placed_before(x, y, z, block, ...) end
end
local name_update = on_update
function on_update(dt, ...)
    for i = #naming, 1, -1 do
        local n = naming[i]
        n.left = n.left - dt
        if give_name(n) or n.left <= 0 then table.remove(naming, i) end
    end
    if mcl.playing() and hotbar.get_slot_meta then
        local meta = hotbar.get_slot_meta(hotbar.get_active_slot()) or ""
        holding_name = meta ~= "" and tools.read_data(meta).name or nil
    end
    if name_update then return name_update(dt, ...) end
end

function render_inventory(W, H, ...)
    if not S.kind then
        if previous_render then return previous_render(W, H, ...) end
        return
    end
    if S.x == "cart" and mcl.authority() and not mcl.cart_box(S.y) then mcl.close_screen() return end
    controls(W, H)
    if not S.kind then return end
    local def = screen_def()
    if def.render then def.render(W, H) return end
    local x0, y0, k = origin(W, H)
    ui.draw_rect(0, 0, W, H, 0, 0, 0, 0.55)
    if S.kind == "chest" then                    -- three rows of chest, then the player's part
        blit(def.image, x0, y0, 0, 0, 176, 71, k)
        blit(def.image, x0, y0 + 71 * k, 0, 126, 176, 96, k)
    else
        if def.sheet then                        -- (a wider screen on a bigger picture)
            ui.draw_image(def.image, x0, y0, def.w * k, def.h * k, 0, 0, def.w / def.sheet[1], def.h / def.sheet[2])
        else blit(def.image, x0, y0, 0, 0, 176, def.h, k) end
    end
    if S.kind == "furnace" then
        local flame = math.ceil(14 * (remote and remote.burn or furnaces.burn_left(S.x, S.y, S.z)))
        if flame > 0 then blit(def.image, x0 + 56 * k, y0 + (36 + 14 - flame) * k, 176, 14 - flame, 14, flame, k) end
        local done = remote and remote.progress or furnaces.progress(S.x, S.y, S.z)
        local arrow = 8 + math.floor(12 * done)               -- the filled part of the picture starts 8 pixels in
        if done > 0 then blit(def.image, x0 + 79 * k, y0 + 34 * k, 176, 14, arrow, 17, k) end
    end
    local state
    if extra[S.kind] then
        if remote then state = remote.state else state = def.state and def.state(S.x, S.y, S.z) end
        state = state or {}
    end
    if S.kind == "inventory" and ui.draw_player_preview then
        -- you, looking at the mouse cursor: the head turns most, the body a little
        local mx, my = ui.get_mouse()
        local side = math.atan((mx - (x0 + 50 * k)) / (40 * k))        -- from your head to the cursor
        local down = math.atan((my - (y0 + 27 * k)) / (40 * k))
        ui.draw_player_preview(x0 + 27 * k, y0 + 11 * k, 46 * k, 64 * k, math.deg(side) * 0.25, nil,
            { head_yaw = -math.deg(side) * 0.3,   -- (the engine counts this the other way)
               head_pitch = math.deg(down) * 0.35, worn = true })
    end
    ui.draw_text(S.x == "cart" and not def.entity and (def.title == "Hopper" and "Minecart with Hopper" or "Minecart with Chest")
                 or custom_title(S.x, S.y, S.z) or (S.kind == "furnace" and engine.get_block_description((engine.get_block_name(S.x, S.y, S.z):gsub("_lit$", ""))))
                 or def.title == "Chest" and type(S.x) == "number" and engine.get_block_name(S.x, S.y, S.z):find("^barrel") and "Barrel"
                 or type(def.title) == "function" and def.title() or def.title, x0 + def.tx * k, y0 + (def.ty + 8) * k, k * 0.45, 0.92, 0.9, 0.86)

    local mx, my = ui.get_mouse()
    local tip, tip_stack
    for _, e in ipairs(layout()) do
        local x, y = x0 + e.x * k, y0 + e.y * k
        local s
        if e.result then
            local out, count, meta = result()
            if out then s = { name = out, count = count, meta = meta } end
        else s = e.slot.get() end
        if not s and e.ghost then ui.draw_image(e.ghost, x, y, 16 * k, 16 * k) end
        draw_stack(s, x, y, k)
        if inside(mx, my, x, y, k) then
            ui.draw_rect(x, y, 16 * k, 16 * k, 1, 1, 1, 0.3)
            if s then tip, tip_stack = engine.get_block_description(s.name), s end
        end
    end
    if extra[S.kind] and def.draw then def.draw(x0, y0, k, state, blit, S.x, S.y, S.z) end
    if mcl.windows[S.kind] and def.draw then def.draw(x0, y0, k, blit) end
    if mcl.book then
        local note = mcl.book.draw(x0, y0, k, mx, my, S.kind, function(cell)
            local gx, gy = S.kind == "table" and 30 or 98, S.kind == "table" and 17 or 18
            return x0 + (gx + ((cell - 1) % S.size) * 18) * k, y0 + (gy + (cell - 1) // S.size * 18) * k
        end)
        if note then tip, tip_stack = note, nil end
    end
    show_drag(x0, y0, k)
    if S.cursor then draw_stack(S.cursor, mx - 8 * k, my - 8 * k, k)
    elseif tip then draw_tooltip(tip, mx, my, k, W, tip_stack) end
end

local previous_screen_click = handle_inventory_click
function handle_inventory_click(mx, my, W, H, button, shift, ...)
    if not S.kind then                       -- (our screens read the mouse in controls())
        if previous_screen_click then return previous_screen_click(mx, my, W, H, button, shift, ...) end
    end
end

function mcl.open_window(name) open(name) end
function mcl.window_open(name) return S.kind == name end
function mcl.window_grid(i) return S.grid[i] end
function mcl.window_cursor() return S.cursor end
function mcl.grid_size() return S.size end
function mcl.player_slots()
    local t = stored_slots()
    for _, slot in ipairs(hot_slots()) do t[#t + 1] = slot end
    return t
end
function mcl.set_window_grid(i, s) S.grid[i] = s end
-- (1.13: the furnace's recipe book) put all you carry of `item` into the open furnace
function mcl.smelt_fill(item)
    if S.kind ~= "furnace" then return end
    local slot = chest_slot(S.x, S.y, S.z, "input", 1, function(n) return furnaces.recipe_for(n) ~= nil and furnaces.takes(engine.get_block_name(S.x, S.y, S.z), n) end)
    if not slot.accept(item) then return end
    local cur = slot.get()
    if cur and cur.name ~= item then
        if mcl.give(cur.name, cur.count, cur.meta) > 0 then return end
        slot.set(nil)
        cur = nil
    end
    local have, most = cur and cur.count or 0, mcl.max_stack(item)
    for _, from in ipairs(mcl.player_slots()) do
        local s = from.get()
        if have < most and s and s.name == item and (s.meta or "") == "" then
            local m = math.min(most - have, s.count)
            have = have + m
            from.set(s.count > m and { name = item, count = s.count - m, meta = "" } or nil)
        end
    end
    if have > 0 then slot.set({ name = item, count = have, meta = "" }) end
end

-- E and Escape
local previous_toggle = toggle_main_inventory
function toggle_main_inventory(...)
    if S.kind and mcl.book and mcl.book.typing() and ui.is_key_down(ui.keys.E) then return true end   -- (a letter)
    if S.kind then mcl.close_screen() return false end
    if engine.is_creative() then
        if previous_toggle then return previous_toggle(...) end
        return false
    end
    open("inventory")
    return true
end

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if block == "crafting_table" and not sneaking and not repeat_click then
        open("table", x, y, z)
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

-- A button still held on a chest, furnace or table does nothing more. Without this the block in your hand is
-- placed against it, above all for a guest, whose screen opens only when the host has answered.
local previous_held_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if repeat_click and not sneaking and (kind_of(block) or block == "crafting_table") then return true end
    if previous_held_click then return previous_held_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end

local wanted          -- the box a guest has asked to open
containers.on_open(function(x, y, z, block)
    local kind = kind_of(block)
    if not kind then return end
    if mcl.authority() then open(kind, x, y, z)
    else wanted = x .. "," .. y .. "," .. z; mcl.ask_world("copen", x, y, z) end
    return true
end)

-- ---- where the world runs: the guests looking into boxes ----
local LISTS = setmetatable({ chest = { main = 27 }, furnace = { input = 1, fuel = 1, output = 1 },
                             dispenser = { main = 9 } },
    { __index = function(_, kind) return extra[kind] and extra[kind].lists end })
local looking = {}          -- player -> { x, y, z, kind, seen = moves handled, last = what they were last sent }

local function contents(v)
    local h = box_at(v.x, v.y, v.z)
    local lists = {}
    for list, n in pairs(LISTS[v.kind]) do
        lists[list] = {}
        for i = 1, n do
            local name, count, meta = h:stack(list, i)
            lists[list][i] = name and { name, count, meta or "" } or 0
        end
    end
    local furnace = v.kind == "furnace"
    local d = extra[v.kind]
    return require("json").encode({ lists = lists, seen = v.seen, state = d and d.state and d.state(v.x, v.y, v.z),
        kind = d and v.kind,
        burn = furnace and furnaces.burn_left(v.x, v.y, v.z) or 0,
        progress = furnace and furnaces.progress(v.x, v.y, v.z) or 0 })
end

local function show(who, v)
    local now = contents(v)
    if now ~= v.last then v.last = now; mcl.tell(who, "cdata", v.x, v.y, v.z, now) end
end

function mcl.world_cmd.copen(who, x, y, z)
    local kind = kind_at(x, y, z)
    if not kind or not near_box(who, x, y, z) then return end
    looking[who] = { x = x, y = y, z = z, kind = kind, seen = 0 }
    local h = box_at(x, y, z)                 -- (a box put there by a script has no slots yet)
    for list, n in pairs(LISTS[kind]) do if h:size(list) < n then h:resize(list, n) end end
    show(who, looking[who])
end

function mcl.world_cmd.cclose(who) looking[who] = nil end

function mcl.world_cmd.cset(who, x, y, z, list, i, name, count, meta, old_name, old_count, old_meta)
    local v = looking[who]
    if not v or v.x ~= x or v.y ~= y or v.z ~= z then return end
    if kind_at(x, y, z) ~= v.kind or not near_box(who, x, y, z) then return end
    local size = LISTS[v.kind][list]
    if not size or i < 1 or i > size or i % 1 ~= 0 then return end
    v.seen, v.last = v.seen + 1, nil
    local h = box_at(x, y, z)
    local now_name, now_count, now_meta = h:stack(list, i)
    -- someone else got there first: leave it, and the guest is sent what is really there
    if (now_name or "") ~= old_name or (now_name and (now_count ~= old_count or (now_meta or "") ~= old_meta)) then return end
    if h:size(list) < i then h:resize(list, size) end
    if name ~= "" and count >= 1 and count <= mcl.max_stack(name) then h:set_stack(list, i, name, math.floor(count), meta)
    elseif name == "" then h:set_stack(list, i) end
end

function mcl.game_cmd.cdata(x, y, z, data)
    local d = require("json").decode(data)
    if not d then return end
    local here = x .. "," .. y .. "," .. z
    if wanted == here then
        wanted = nil
        open(d.kind or (x ~= "cart" and kind_of(engine.get_block_name(x, y, z))) or (d.lists.main and "chest" or "furnace"), x, y, z)
        sent, remote = 0, d
    elseif remote and S.x == x and S.y == y and S.z == z and d.seen >= sent then
        remote = d
    end
end

-- right-clicking a minecart with a chest (mcl_transport, where the world runs)
function mcl.open_cart(player, id, kind)
    if mcl.mine(player) then open(kind or "chest", "cart", id, 0) else mcl.tell(player, "copen_cart", id) end
end
function mcl.game_cmd.copen_cart(id)
    id = math.tointeger(id) or id
    wanted = "cart," .. id .. ",0"
    mcl.ask_world("copen", "cart", id, 0)
end

function mcl.game_cmd.give(name, count, meta) mcl.give(name, count, meta) end
function mcl.game_cmd.cgone() mcl.close_screen() end

local look_timer = 0
-- where the world runs: who has a screen of this kind open, and where (the book over an enchantment table)
function mcl.watched(kind)
    local out = {}
    if S.kind == kind then out[#out + 1] = { who = engine.get_player_name(), x = S.x, y = S.y, z = S.z } end
    for who, v in pairs(looking) do
        if v.kind == kind then out[#out + 1] = { who = who, x = v.x, y = v.y, z = v.z } end
    end
    return out
end

local previous_look_update = on_update
function on_update(dt, ...)
    look_timer = look_timer + (dt or 0)
    if look_timer >= 0.2 and mcl.authority() then
        look_timer = 0
        for who, v in pairs(looking) do
            if kind_at(v.x, v.y, v.z) ~= v.kind or not near_box(who, v.x, v.y, v.z, 12) then
                looking[who] = nil
                mcl.tell(who, "cgone")
            else show(who, v) end
        end
    end
    if previous_look_update then return previous_look_update(dt, ...) end
end

local previous_look_leave = on_player_leave
function on_player_leave(name, ...)
    looking[name] = nil
    if previous_look_leave then return previous_look_leave(name, ...) end
end

local previous_full = on_hotbar_full
function on_hotbar_full(name, count, ...)
    check_world()
    if add_to(stored_slots(), name, count) == 0 then return true end
    if previous_full then return previous_full(name, count, ...) end
    return false
end

-- (1.12: /give keeps to each item's stack size; whatever over-fills a hotbar slot is split up)
local function unstack()
    for _, slot in ipairs(hot_slots()) do
        local s = slot.get()
        if s and s.count > mcl.max_stack(s.name) then
            local max = mcl.max_stack(s.name)
            slot.set({ name = s.name, count = max, meta = s.meta })
            local left = mcl.give(s.name, s.count - max, s.meta)
            while left > 0 and engine.drop_item do
                engine.drop_item((s.meta and s.meta ~= "") and (s.name .. "|" .. s.meta) or s.name, math.min(left, max))
                left = left - max
            end
        end
    end
end

local previous_update = on_update
function on_update(dt, ...)
    check_world()
    if engine.is_in_game() and not (engine.is_server and engine.is_server()) then unstack() end
    if give_back and engine.is_in_game() then
        give_back = give_back - (dt or 0)
        if give_back <= 0 then
            give_back = nil
            for name, count, meta in mcl.load("mcl:held"):gmatch("(%S+) (%d+) ?([^\n]*)") do
                give_or_drop({ name = name, count = tonumber(count), meta = meta })
            end
            held_text = ""; mcl.save("mcl:held", "")
        end
    elseif S.kind then save_held() end
    if S.kind and not engine.is_inventory_open() then mcl.close_screen() end
    if previous_update then return previous_update(dt, ...) end
end

-- ---- creative: Minecraft's tabbed inventory with search ----
local function words(s) local t = {}; for w in s:gmatch("%S+") do t[#t + 1] = w end; return t end
local WOOL = words("white orange magenta light_blue yellow lime pink gray light_gray cyan purple blue brown green red black")
for i, colour in ipairs(WOOL) do WOOL[i] = "wool_" .. colour end
local function join(...) local t = {}; for _, l in ipairs({ ... }) do for _, v in ipairs(l) do t[#t + 1] = v end end; return t end
local function tiers(kind) return words(("wooden_X stone_X iron_X gold_X diamond_X"):gsub("X", kind)) end

-- col 0..4 from the left; the search and inventory tabs sit at the right end
local TABS = {
    { name = "Building Blocks", top = true, col = 0, icon = "planks",
      items = words("stone cobble log planks glass stairs_wood stairs_cobble stairs_brick bricks sandstone " ..
                    "gold_block iron_block diamond_block sponge birch_log birch_planks spruce_log spruce_planks jungle_log jungle_planks chiseled_stone_bricks chiseled_sandstone redstone_lamp lapis_block " ..
                    "stone_slab sandstone_slab cobble_slab brick_slab oak_slab birch_slab spruce_slab bookshelf smooth_stone stone_bricks mossy_stone_bricks cracked_stone_bricks stairs_stone_brick stone_brick_slab glass_pane iron_bars brown_mushroom_block red_mushroom_block mushroom_stem nether_bricks stairs_nether_brick nether_brick_slab") },
    { name = "Colored Blocks", top = true, col = 1, icon = "wool_cyan",
      items = WOOL },
    { name = "Natural Blocks", top = true, col = 2, icon = "grass",
      items = words("obsidian netherrack soul_sand glowstone mossy_cobble spawner pumpkin melon grass snowy_grass snow_layer snow_block ice dirt farmland sand gravel stone bedrock coal_ore iron_ore gold_ore diamond_ore redstone_ore lapis_ore clay cactus sugar_cane log leaves birch_log birch_leaves spruce_log spruce_leaves jungle_log jungle_leaves " ..
                    "sapling birch_sapling spruce_sapling jungle_sapling tall_grass fern dead_bush dandelion poppy mushroom_brown mushroom_red vine infested_stone infested_cobble infested_stone_bricks infested_mossy_stone_bricks infested_cracked_stone_bricks end_stone mycelium lily_pad wheat_seeds pumpkin_seeds melon_seeds water lava") },
    { name = "Functional Blocks", top = true, col = 3, icon = "crafting_table",
      items = words("torch crafting_table furnace chest ladder oak_fence birch_fence spruce_fence oak_fence_gate birch_fence_gate spruce_fence_gate oak_sign oak_door trapdoor bed tnt rail powered_rail detector_rail cobweb painting redstone redstone_torch lever stone_button stone_pressure_plate wooden_pressure_plate iron_door jukebox jack_o_lantern note_block dispenser cake repeater piston sticky_piston nether_brick_fence cauldron dragon_egg brewing_stand enchanting_table redstone_lamp") },
    { name = "Saved Toolbars", top = true, col = 4, icon = "bookshelf", toolbars = true },     -- (1.12: mcl_toolbars)
    { name = "Search Items", top = true, right = true, icon = "glass", search = true },
    { name = "Tools", col = 0, icon = "iron_pickaxe",
      items = join(tiers("pickaxe"), tiers("axe"), tiers("shovel"), tiers("hoe"),
                   words("bucket water_bucket lava_bucket flint_and_steel shears minecart chest_minecart furnace_minecart boat fishing_rod saddle compass clock map_empty milk_bucket " ..
                   "disc_1 disc_2 disc_3 disc_4 disc_5 disc_6 disc_7 disc_8 disc_9")) },
    { name = "Combat", col = 1, icon = "iron_sword", items = join(tiers("sword"), words("bow arrow snowball egg " ..
        "leather_helmet leather_chestplate leather_leggings leather_boots chainmail_helmet chainmail_chestplate chainmail_leggings chainmail_boots iron_helmet iron_chestplate iron_leggings iron_boots " ..
        "gold_helmet gold_chestplate gold_leggings gold_boots diamond_helmet diamond_chestplate diamond_leggings diamond_boots")) },
    { name = "Food & Drinks", col = 2, icon = "bread", items = words("glowstone_dust gold_nugget apple golden_apple enchanted_golden_apple melon_slice mushroom_stew bread beef cooked_beef porkchop cooked_porkchop chicken cooked_chicken fish cooked_fish salmon cooked_salmon clownfish pufferfish cake cookie") },
    { name = "Ingredients", col = 3, icon = "iron_ingot",
      items = words("stick coal charcoal iron_ingot gold_ingot diamond wheat rotten_flesh " ..
        "flint string bone feather gunpowder leather clay_ball brick_item slime_ball ender_pearl sugar paper book bowl glass_bottle nether_wart blaze_rod blaze_powder spider_eye fermented_spider_eye ghast_tear magma_cream glistering_melon " ..
        "fire_charge experience_bottle bone_meal ink_sac lapis_lazuli cocoa_beans white_dye orange_dye magenta_dye light_blue_dye yellow_dye lime_dye " ..
        "pink_dye gray_dye light_gray_dye cyan_dye purple_dye blue_dye brown_dye green_dye red_dye black_dye") },
    { name = "Survival Inventory", right = true, icon = "chest", survival = true },
}

local split
local tab, first_row, search = TABS[1], 0, ""
local creative_size_w, creative_size_h
local swallow = 0          -- until when the digit of a number-key shortcut is not typed into the search
local all_items, listed = nil, nil

-- another mod puts its items in a creative tab: mcl.creative_add("Food & Drinks", { "name", ... })
function mcl.search_category(name)                     -- (1.6) in the search tab: which tab a thing is from
    if not (tab.search and hotbar.is_creative_open()) then return nil end
    for _, t in ipairs(TABS) do
        for _, n in ipairs(not t.search and t.items or {}) do if n == name then return t.name end end
    end
end
function mcl.creative_add(tab_name, names)
    for _, t in ipairs(TABS) do
        if t.name == tab_name and t.items then
            for _, n in ipairs(names) do t.items[#t.items + 1] = n end
            all_items, listed = nil, nil
        end
    end
end

-- every item there is, in tab order, then whatever no tab names (new blocks, other mods)
local function all()
    if all_items then return all_items end
    local exists, seen = {}, {}
    all_items = {}
    for _, name in ipairs(ui.get_all_blocks()) do
        if name ~= "air" and not name:find("^flowing_") then exists[name] = true end
    end
    -- (a tab may list a stack with data, "name|data": every enchanted book is one)
    local function base(name) return (name:match("^[^|]+")) end
    local function add(name) if exists[base(name)] and not seen[name] then seen[name] = true; all_items[#all_items + 1] = name end end
    for _, t in ipairs(TABS) do for _, name in ipairs(t.items or {}) do add(name) end end
    for _, name in ipairs(ui.get_all_blocks()) do add(name) end
    local known = {}
    for _, name in ipairs(all_items) do known[name] = true end
    for _, t in ipairs(TABS) do                          -- drop names that are not registered
        if t.items then
            local have = {}
            for _, name in ipairs(t.items) do if known[name] or (name:find("|", 1, true) and exists[base(name)]) then have[#have + 1] = name end end
            t.items = have
        end
    end
    for _, t in ipairs(TABS) do                          -- (1.11) spawn eggs in alphabetical order
        local at, eggs = {}, {}
        for i, name in ipairs(t.items or {}) do
            if name:find("^spawn_egg_") then at[#at + 1], eggs[#eggs + 1] = i, name end
        end
        table.sort(eggs, function(a, b) return engine.get_block_description(a) < engine.get_block_description(b) end)
        for n, i in ipairs(at) do t.items[i] = eggs[n] end
    end
    return all_items
end

function split(entry)                      -- "name|data" -> name, data
    local name, meta = tostring(entry):match("^([^|]+)|?(.*)$")
    return name, meta
end
local function items()
    local every = all()
    if tab.toolbars then return mcl.toolbar_items and mcl.toolbar_items() or {} end
    if not tab.search then return tab.items or {} end
    if listed then return listed end
    local wanted = search:lower()
    listed = {}
    for _, name in ipairs(every) do
        local item, meta = split(name)
        local label = engine.get_block_description(item):lower()
        for _, fn in ipairs(meta ~= "" and mcl.tooltip_lines or {}) do      -- (search finds a book by what it holds)
            local lines = {}
            fn({ name = item, meta = meta, count = 1 }, lines)
            for i, l in ipairs(lines) do if type(l) == "table" then lines[i] = l[1] end end
            label = label .. " " .. table.concat(lines, " "):lower()
        end
        if wanted == "" or label:find(wanted, 1, true) or item:find(wanted, 1, true) then listed[#listed + 1] = name end
    end
    return listed
end

local function max_row() return math.max(0, math.ceil(#items() / 9) - 5) end
local function scroll_to(row) first_row = math.max(0, math.min(max_row(), row)) end

local function show(t)
    tab, first_row, search, listed = t, 0, "", nil
end

local function creative_origin(W, H)
    local k = scale(W, H)
    return math.floor((W - 195 * k) / 2), math.floor((H - 136 * k) / 2), k
end

local function tab_box(t, x0, y0, k)
    local x = t.right and 170 or 3 + t.col * 23
    return x0 + x * k, y0 + (t.top and -24 or 132) * k, 22 * k, 28 * k
end

local DESTROY = { x = 173, y = 112 }

-- the slots of the survival inventory tab
local function survival_slots()
    local list = {}
    for i = 1, SIZE do list[#list + 1] = { x = 9 + ((i - 1) % 9) * 18, y = 54 + (i - 1) // 9 * 18, slot = stored(i), other = hot_slots } end
    for i = 1, hotbar.get_slot_count() do list[#list + 1] = { x = 9 + (i - 1) * 18, y = 112, slot = hot(i), other = stored_slots, hot = i } end
    if mcl.armor then
        for i, at in ipairs({ { 54, 6 }, { 54, 33 }, { 108, 6 }, { 108, 33 } }) do
            list[#list + 1] = { x = at[1], y = at[2], slot = mcl.armor.slot(i), other = stored_slots }
        end
        if hotbar.get_offhand then list[#list + 1] = { x = 35, y = 20, slot = offhand(), other = stored_slots } end
    end
    for _, e in ipairs(list) do e.key = e.x .. "," .. e.y end
    return list
end

-- what is under the mouse: a tab, an item, a slot, the scroll bar or the bin
local function creative_hit(mx, my, W, H)
    local x0, y0, k = creative_origin(W, H)
    for _, t in ipairs(TABS) do
        local x, y, w, h = tab_box(t, x0, y0, k)
        if mx >= x and mx < x + w and my >= y and my < y + h and (my < y0 or my >= y0 + 136 * k) then return { tab = t } end
    end
    local function over(x, y) return inside(mx, my, x0 + x * k, y0 + y * k, k) end
    if tab.survival then
        if over(DESTROY.x, DESTROY.y) then return { destroy = true } end
        for _, e in ipairs(survival_slots()) do if over(e.x, e.y) then return e end end
        return
    end
    if mx >= x0 + 175 * k and mx < x0 + 187 * k and my >= y0 + 18 * k and my < y0 + 130 * k then return { bar = true } end
    for row = 0, 4 do
        for col = 0, 8 do
            if over(9 + col * 18, 18 + row * 18) then
                local entry = items()[(first_row + row) * 9 + col + 1]
                local name, meta
                if entry then name, meta = split(entry) end
                return { item = name, meta = meta, entry = entry, grid = true }
            end
        end
    end
    for i = 1, hotbar.get_slot_count() do
        if over(9 + (i - 1) * 18, 112) then return { slot = hot(i), other = false, hot = i, key = "hot" .. i, x = 9 + (i - 1) * 18, y = 112 } end
    end
end

local function drag_bar(my, W, H)
    local _, y0, k = creative_origin(W, H)
    local at = math.max(0, math.min(1, (my - y0 - (18 + 7.5) * k) / (97 * k)))
    scroll_to(math.floor(at * max_row() + 0.5))
end

-- ---- Minecraft's mouse and keyboard controls, shared by every screen ----
--   left / right click      pick up or put down all / half or one
--   drag with a stack       left: share it evenly over the slots; right: one in each
--   double-click            gather matching items onto the cursor
--   Shift+click (or drag)   send stacks to the other side; Shift+double-click: every one like it
--   1-9 over a slot         swap it with that hotbar slot
--   Q / Ctrl+Q over a slot  drop one / the stack
--   click outside           drop the stack (right click: one)
--   middle click            creative: a full stack of what's under the mouse
I = { drag = nil, fresh = true, bar = false }
local screen_w, screen_h

local function creative_open() return hotbar.is_creative_open() end

local function full_name(s) return (s.meta and s.meta ~= "") and (s.name .. "|" .. s.meta) or s.name end

-- takes n off the cursor or a slot and throws it
local function throw(s, n)
    engine.drop_item(full_name(s), n)
    if mcl.stat then mcl.stat(nil, "dropped:" .. s.name, n) end
end
local function throw_cursor(n)
    local c = S.cursor
    if not c then return end
    n = math.min(n or c.count, c.count)
    throw(c, n)
    c.count = c.count - n
    if c.count <= 0 then S.cursor = nil end
end

-- the thing under the mouse, and whether the mouse is outside the window
local function target(mx, my)
    if creative_open() then
        local e = creative_hit(mx, my, screen_w, screen_h)
        if e then return e end
        local x0, y0, k = creative_origin(screen_w, screen_h)
        return nil, mx < x0 + 3 * k or mx > x0 + 192 * k or my < y0 or my > y0 + 136 * k
    end
    local x0, y0, k = origin(screen_w, screen_h)
    for _, e in ipairs(layout()) do
        if inside(mx, my, x0 + e.x * k, y0 + e.y * k, k) then
            e.key = e.x .. "," .. e.y
            return e
        end
    end
    return nil, mx < x0 or mx > x0 + (screen_def().w or 176) * k or my < y0 or my > y0 + screen_def().h * k
end

local function shift_move(e)
    if e.quick then quick_move(e.slot, e.quick())
    elseif e.other then quick_move(e.slot, e.other())
    elseif creative_open() and not locked(e.slot) then e.slot.set(nil) end   -- creative hotbar: Shift+click clears
end

-- every slot of the open screen (not the creative item list, not a crafting result)
local function open_slots()
    if not creative_open() then
        local t = {}
        for _, e in ipairs(layout()) do if not e.result then t[#t + 1] = e end end
        return t
    end
    if tab.survival then return survival_slots() end
    local t = {}
    for i = 1, hotbar.get_slot_count() do t[#t + 1] = { slot = hot(i), hot = i } end
    return t
end

-- double-click: fill the cursor from matching stacks, part stacks first
local function gather()
    local c = S.cursor
    local max = mcl.max_stack(c.name)
    for pass = 1, 2 do
        for _, e in ipairs(open_slots()) do
            local s = e.slot.get()
            if c.count >= max then return end
            if s and not locked(e.slot) and same(s, c) and (pass == 2 or s.count < max) then
                local n = math.min(s.count, max - c.count)
                c.count = c.count + n
                e.slot.set(s.count > n and { name = s.name, count = s.count - n, meta = s.meta } or nil)
            end
        end
    end
end

-- Shift+double-click: every stack like the one just moved goes too, from the same side
local function move_all(e, name)
    for _, o in ipairs(open_slots()) do
        local s = o.slot.get()
        if s and s.name == name and o.bottom == e.bottom then shift_move(o) end
    end
end

local function takes(slot, c)
    local s = slot.get()
    return (not slot.accept or slot.accept(c.name)) and (not s or (same(s, c) and s.count < mcl.max_stack(c.name)))
end

local function press_item_list(name, button, shift, meta)    -- the creative grid
    local c = S.cursor
    meta = meta or ""
    if not name or (c and (c.name ~= name or (c.meta or "") ~= meta)) then S.cursor = nil                    -- put it back
    elseif shift or button == "middle" then S.cursor = { name = name, count = mcl.max_stack(name), meta = meta }
    elseif button == "right" then
        if not c then S.cursor = { name = name, count = 1, meta = meta }
        else c.count = c.count - 1; if c.count <= 0 then S.cursor = nil end end
    elseif c then c.count = math.min(mcl.max_stack(name), c.count + 1)
    else S.cursor = { name = name, count = 1, meta = meta } end
end

local function press(ev)
    if mcl.book and not creative_open() then
        local x0, y0, k = origin(screen_w, screen_h)
        if mcl.book.press(ev, x0, y0, k, S.kind) then return end
    end
    local def = not creative_open() and extra[S.kind]
    if def and def.click and ev.button == "left" then
        local x0, y0, k = origin(screen_w, screen_h)
        if def.click(ev.x, ev.y, x0, y0, k, S.x, S.y, S.z) then return end
    end
    local window = not creative_open() and mcl.windows[S.kind]
    if window and window.click then
        local x0, y0, k = origin(screen_w, screen_h)
        if window.click(ev.x, ev.y, x0, y0, k, ev.button) then return end
    end
    local e, outside = target(ev.x, ev.y)
    local button, c = ev.button, S.cursor
    if not e then
        if outside and c and button ~= "middle" then throw_cursor(button == "right" and 1 or nil) end
    elseif e.tab then show(e.tab)
    elseif e.bar then I.bar = true; drag_bar(ev.y, screen_w, screen_h)
    elseif e.destroy then
        if ev.shift then mcl.clear_inventory() end
        S.cursor = nil
    elseif e.grid then press_item_list(e.item, button, ev.shift, e.meta)
    elseif button == "middle" then
        local s = e.result == nil and e.slot.get()
        if engine.is_creative() and not c and s then S.cursor = { name = s.name, count = mcl.max_stack(s.name), meta = s.meta } end
    elseif e.result then take_result(ev.shift)
    else
        local double = button == "left" and ev.clicks >= 2 and I.last == e.key
        if ev.shift then
            if double and I.moved then move_all(e, I.moved)
            else
                local s = e.slot.get()
                I.moved = s and s.name
                shift_move(e)
                I.drag = { button = button, shift = true, seen = { [e.key] = true } }
            end
        elseif double and c then gather()
        elseif c and takes(e.slot, c) then I.drag = { button = button, list = { e }, seen = { [e.key] = true } }
        else
            click_slot(e.slot, button)
            if not c and S.cursor then I.carry = { button = button, key = e.key } end     -- (it may be dragged)
        end
        I.last = e.key
        if e.hot and creative_open() and not S.cursor then hotbar.set_active_slot(e.hot) end
    end
end

local function drag_over(mx, my)
    local d = I.drag
    local e = target(mx, my)
    if not e or not e.slot or e.result or e.grid or d.seen[e.key] then return end
    if d.shift then d.seen[e.key] = true; shift_move(e)
    elseif S.cursor and #d.list < S.cursor.count and takes(e.slot, S.cursor) then
        d.seen[e.key] = true
        d.list[#d.list + 1] = e
    end
end

local function release(ev)
    I.bar = false
    -- (1.4.6) press on a stack, drag it, let go over another slot: it goes there
    local carry = I.carry
    if carry and carry.button == ev.button then
        I.carry = nil
        local e, outside = target(ev.x, ev.y)
        if S.cursor then
            if e and e.slot and not e.result and e.key ~= carry.key then click_slot(e.slot, "left")
            elseif outside then throw_cursor() end
        end
        return
    end
    local d = I.drag
    if not d or d.button ~= ev.button then return end
    I.drag = nil
    local c = S.cursor
    if d.shift or not c then return end
    if #d.list == 1 then click_slot(d.list[1].slot, d.button) return end
    local max = mcl.max_stack(c.name)
    local share = d.button == "left" and math.floor(c.count / #d.list) or 1
    for _, e in ipairs(d.list) do
        local s = e.slot.get()
        local n = math.min(share, max - (s and s.count or 0), c.count)
        if n > 0 then
            e.slot.set({ name = c.name, count = (s and s.count or 0) + n, meta = c.meta })
            c.count = c.count - n
        end
    end
    if c.count <= 0 then S.cursor = nil end
end

-- called while a screen is drawn: what the mouse did since the last frame
function controls(W, H)
    screen_w, screen_h = W, H
    if I.fresh then I.fresh, I.drag, I.bar, I.last = false, nil, false, nil return end   -- not the click that opened it
    for _, ev in ipairs(ui.get_mouse_events()) do
        if ev.pressed then press(ev) else release(ev) end
    end
    local mx, my = ui.get_mouse()
    if I.drag then drag_over(mx, my) end
    if I.bar then drag_bar(my, W, H) end
end

-- the slots a drag is passing over, lit up
function show_drag(x0, y0, k)
    if I.drag and I.drag.list and #I.drag.list > 1 then
        for _, e in ipairs(I.drag.list) do ui.draw_rect(x0 + e.x * k, y0 + e.y * k, 16 * k, 16 * k, 1, 1, 1, 0.3) end
    end
end

-- keys that act on what is under the mouse; true if one did
function shortcut(key, action, mods)
    if not screen_w or action == ui.actions.RELEASE then return false end
    local mx, my = ui.get_mouse()
    local e = target(mx, my)
    local number = key - ui.keys["1"] + 1
    if number >= 1 and number <= hotbar.get_slot_count() then
        if action ~= ui.actions.PRESS or not e or S.cursor then return false end
        local h = hot(number)
        if e.grid and e.item then h.set({ name = e.item, count = mcl.max_stack(e.item), meta = e.meta or "" })
        elseif e.result then
            local out, count, meta = result()
            if out and not h.get() then h.set({ name = out, count = count, meta = meta }); use_up_grid() end
        elseif e.slot and e.hot ~= number then
            local a, b = e.slot.get(), h.get()
            if b and e.slot.accept and not e.slot.accept(b.name) then return true end
            e.slot.set(b); h.set(a)
        else return false end
        return true
    end
    -- (1.16) F swaps what is under the mouse with the off hand, in any inventory
    if ui.keys.F and key == ui.keys.F and hotbar.set_offhand then
        if action ~= ui.actions.PRESS or not e or S.cursor then return false end
        local name, count, meta = hotbar.get_offhand()
        local mine = name and name ~= "" and { name = name, count = count, meta = meta or "" } or nil
        if e.grid and e.item then hotbar.set_offhand(e.item, mcl.max_stack(e.item), e.meta or "")
        elseif e.slot then
            local s = e.slot.get()
            if mine and e.slot.accept and not e.slot.accept(mine.name) then return true end
            e.slot.set(mine)
            if s then hotbar.set_offhand(s.name, s.count, s.meta or "") else hotbar.set_offhand("air", 0) end
        else return false end
        return true
    end
    if key == ui.keys.Q then
        if not e or S.cursor then return false end
        local all = (mods & ui.mods.CONTROL) ~= 0
        if e.grid and e.item then
            engine.drop_item((e.meta or "") ~= "" and e.item .. "|" .. e.meta or e.item, all and mcl.max_stack(e.item) or 1)
        elseif e.result then
            local out, count, meta = result()
            if out then engine.drop_item(meta ~= "" and (out .. "|" .. meta) or out, count); use_up_grid() end
        elseif e.slot then
            local s = e.slot.get()
            if s then
                local n = all and s.count or 1
                throw(s, n)
                e.slot.set(s.count > n and { name = s.name, count = s.count - n, meta = s.meta } or nil)
            end
        else return false end
        return true
    end
    return false
end

function render_creative_inventory(W, H)
    creative_size_w, creative_size_h = W, H
    local x0, y0, k = creative_origin(W, H)
    local mx, my = ui.get_mouse()
    all()
    controls(W, H)
    ui.draw_rect(0, 0, W, H, 0, 0, 0, 0.55)

    local function draw_tab(t)
        local x, y, w, h = tab_box(t, x0, y0, k)
        ui.draw_image("mcl_gui_tab_" .. (t.top and "top" or "bottom") .. (t == tab and "_on" or "_off") .. ".png", x, y, w, h)
        ui.draw_block_icon(t.icon, x + 3 * k, y + 6 * k, 16 * k)
    end
    for _, t in ipairs(TABS) do if t ~= tab then draw_tab(t) end end
    local image = tab.survival and "mcl_gui_tab_inventory.png" or tab.search and "mcl_gui_tab_search.png" or "mcl_gui_tab_items.png"
    blit(image, x0, y0, 0, 0, 195, 136, k)
    draw_tab(tab)

    local hit = creative_hit(mx, my, W, H)
    local function hover(x, y) ui.draw_rect(x0 + x * k, y0 + y * k, 16 * k, 16 * k, 1, 1, 1, 0.3) end
    local tip, tip_stack

    if tab.survival then
        if ui.draw_player_preview then
            local side = math.atan((mx - (x0 + 88 * k)) / (40 * k))
            local down = math.atan((my - (y0 + 14 * k)) / (40 * k))
            ui.draw_player_preview(x0 + 73 * k, y0 + 6 * k, 32 * k, 43 * k, math.deg(side) * 0.25, nil,
                { head_yaw = -math.deg(side) * 0.3, head_pitch = math.deg(down) * 0.35 })
        end
        for _, e in ipairs(survival_slots()) do
            local s = e.slot.get()
            draw_stack(s, x0 + e.x * k, y0 + e.y * k, k)
        end
        if hit and hit.slot then
            hover(hit.x, hit.y)
            local s = hit.slot.get()
            if s then tip, tip_stack = engine.get_block_description(s.name), s end
        elseif hit and hit.destroy then hover(DESTROY.x, DESTROY.y); tip = "Destroy Item" end
    else
        local title = tab.search and "Search Items" or tab.name
        ui.draw_text(title, x0 + 8 * k, y0 + 13 * k, k * 0.4, 0.92, 0.9, 0.86)
        if tab.search then
            local cursor = math.floor(ui.get_time() * 2) % 2 == 0 and "_" or ""
            local shown = search
            while ui.text_width(shown, k * 0.4) > 80 * k do shown = shown:sub(2) end
            ui.draw_text(shown .. cursor, x0 + 84 * k, y0 + 13 * k, k * 0.4, 1, 1, 1)
        end
        local list = items()
        for i = 0, 44 do
            local name = list[first_row * 9 + i + 1]
            local x, y = 9 + (i % 9) * 18, 18 + i // 9 * 18
            if name then
                local item, meta = split(name)
                ui.draw_block_icon(item, x0 + x * k, y0 + y * k, 16 * k, meta)
                if hit and hit.grid and hit.entry == name then
                    hover(x, y)
                    tip, tip_stack = engine.get_block_description(item), { name = item, meta = meta }
                end
            end
        end
        local knob = max_row() > 0 and first_row / max_row() * 97 or 0
        ui.draw_image(max_row() > 0 and "mcl_gui_scroller.png" or "mcl_gui_scroller_off.png",
            x0 + 175 * k, y0 + (18 + knob) * k, 12 * k, 15 * k)
        for i = 1, hotbar.get_slot_count() do
            draw_stack(hot(i).get(), x0 + (9 + (i - 1) * 18) * k, y0 + 112 * k, k)
        end
        if hit and hit.slot then
            hover(9 + (hit.hot - 1) * 18, 112)
            local s = hit.slot.get()
            if s then tip, tip_stack = engine.get_block_description(s.name), s end
        end
    end
    if hit and hit.tab then tip = hit.tab.name end
    show_drag(x0, y0, k)
    if S.cursor then draw_stack(S.cursor, mx - 8 * k, my - 8 * k, k)
    elseif tip then draw_tooltip(tip, mx, my, k, W, tip_stack) end
end

function handle_creative_click() end                 -- (read in controls())

function handle_creative_scroll(dy)
    scroll_to(first_row + (dy > 0 and -1 or 1))
end

function handle_creative_char(codepoint, ch)
    if not tab.search then return false end
    -- the letter of the key that opened the screen arrives before its first frame: not typed
    if not I.fresh and ui.get_time() > swallow and #search < 30 and codepoint >= 32 and codepoint < 127 then
        search, listed, first_row = search .. string.char(codepoint), nil, 0
    end
    return true
end

function handle_creative_key(key, action, mods)
    if key == ui.keys.ESCAPE or action == ui.actions.RELEASE then return false end
    local mx, my = ui.get_mouse()
    local number = key >= ui.keys["1"] and key <= ui.keys["9"]
    if number and mcl.toolbar_number and mcl.toolbar_number(key - ui.keys["1"] + 1) then return true end     -- (saving or loading a toolbar)
    if (number or not tab.search) and shortcut(key, action, mods) then
        swallow = ui.get_time() + 0.1
        return true
    end
    if not tab.search then
        if key == ui.keys.T and action == ui.actions.PRESS then       -- T: straight to the search tab
            for _, t in ipairs(TABS) do if t.search then show(t) end end
            swallow = ui.get_time() + 0.1
            return true
        end
        return false
    end
    if key == ui.keys.BACKSPACE then search, listed, first_row = search:sub(1, -2), nil, 0 end
    return true                                          -- typing: E and T are letters here
end

function on_creative_opened()
    I.fresh = true
end

function on_creative_closed()
    S.cursor, I.drag, I.bar, I.carry = nil, nil, false, nil
    I.fresh, search, listed, first_row = true, "", nil, 0
end

local previous_screen_key = handle_inventory_key
function handle_inventory_key(key, action, mods, ...)
    if S.kind and mcl.book and action ~= ui.actions.RELEASE and mcl.book.key(key) then return true end
    local def = S.kind and extra[S.kind]                  -- a screen with something to type in takes its keys first
    if def and def.key and key ~= ui.keys.ESCAPE and action ~= ui.actions.RELEASE and def.key(key, S.x, S.y, S.z) then
        return true
    end
    local w = S.kind and mcl.windows[S.kind]
    if w and w.key and w.key(key, action, mods) then return true end
    if S.kind and shortcut(key, action, mods) then return true end
    if previous_screen_key then return previous_screen_key(key, action, mods, ...) end
    return false
end

-- middle click on a block in survival: take it in hand from what you carry
local previous_pick = on_pick_block
function on_pick_block(x, y, z, item, meta, block, ...)
    if previous_pick and previous_pick(x, y, z, item, meta, block, ...) then return true end
    if engine.is_creative() then return false end                    -- the engine does creative
    check_world()
    for i = 1, hotbar.get_slot_count() do
        local s = hot(i).get()
        if s and s.name == item then hotbar.set_active_slot(i) return true end
    end
    for i = 1, SIZE do
        if inv[i] and inv[i].name == item then
            local to = hot(hotbar.get_active_slot())
            for j = hotbar.get_slot_count(), 1, -1 do if not hot(j).get() then to = hot(j); hotbar.set_active_slot(j) end end
            local held = to.get()
            to.set(inv[i]); stored(i).set(held)
            return true
        end
    end
    return true
end

-- ---- tool wear on the hotbar ----
-- The engine's bar sits on the very bottom edge of the hotbar, which the frame picture covers.
tools.config.show_wear_bar = false

local previous_hud = render_hud
function render_hud(W, H, ...)
    if previous_hud then previous_hud(W, H, ...) end
    if engine.get_game_mode and engine.get_game_mode() == "spectator" then return end
    local bx, by, bw = hotbar.get_rect(W, H)
    if not bx then return end
    local u = bw / 669                                  -- one pixel of the engine's hotbar grid
    for i = 1, hotbar.get_slot_count() do
        local name, _, meta = hotbar.get_slot(i)
        local wear = name ~= "" and tonumber((meta or ""):match("wear=(%d+)"))
        local max = wear and tools.max_wear(name)
        if wear and wear > 0 and max and max > 0 then
            local left = math.max(0, 1 - wear / max)
            local x, y, w = bx + (3 + 74 * (i - 1) + 13) * u, by + 56 * u, 46 * u
            ui.draw_rect(x, y, w, 8 * u, 0, 0, 0, 1)
            ui.draw_rect(x, y, w * left, 4 * u, math.min(1, 2 - 2 * left), math.min(1, 2 * left), 0, 1)   -- (1.11: bright all along)
        end
    end
end

-- what is on you, listed beside the inventory
local plain_render = render_inventory
function render_inventory(W, H, ...)
    local out = plain_render(W, H, ...)
    if S.kind then
        local x0, y0, k = origin(W, H)
        effects.draw_list(x0 - 3 * k, y0, k)
    end
    return out
end
local plain_creative = render_creative_inventory
function render_creative_inventory(W, H, ...)
    local out = plain_creative(W, H, ...)
    local x0, y0, k = creative_origin(W, H)
    effects.draw_list(x0 - 3 * k, y0, k)
    return out
end

local previous_typing = on_char_input
function on_char_input(code, ...)
    if S.kind and mcl.book and not I.fresh and mcl.book.char(code) then return end
    local def = S.kind and extra[S.kind]
    if def and def.char then
        if not I.fresh then def.char(code) end            -- (not the key that opened it)
        return
    end
    if previous_typing then return previous_typing(code, ...) end
end

-- 1.12's recipe book: recipes are unlocked as you come by what goes into them, listed beside the crafting screens,
-- and a click lays one out in the grid. Also the knowledge book, /recipe and the doLimitedCrafting game rule.
-- A recipe here is named by what it makes: all the ways of making torches are "torch".
local floor = math.floor
local function creative() return engine.is_creative and engine.is_creative() end

mcl.item("knowledge_book", "Knowledge Book", "mcl_knowledge_book.png")
mcl.stack_size.knowledge_book = 1

-- ---- every recipe, by what it makes (read late: every mod has had its say) ----
local books, order, uses, built = nil, nil, nil, 0
local smelts, sorder, shape = {}, {}, "craft"          -- (1.13: the furnace's book; shape = which one is showing)
local crafts = require("crafts")
local function build()
    if books and built == #mcl.recipes then return end
    books, order, uses, built = {}, {}, {}, #mcl.recipes
    for _, r in ipairs(mcl.recipes) do
        local out = r.output
        if not books[out] then books[out] = {}; order[#order + 1] = out end
        local need, list = {}, {}
        if r.need then
            for n in r.need:gmatch("[^,]+") do list[#list + 1] = n end
        else
            for i = 1, r.w * r.h do if r.cells[i] ~= "" then list[#list + 1] = r.cells[i] end end
        end
        for _, n in ipairs(list) do
            need[n] = (need[n] or 0) + 1
            uses[n] = uses[n] or {}
            uses[n][out] = true
        end
        books[out][#books[out] + 1] = { r = r, need = need, list = list }
    end
    smelts, sorder = {}, {}
    for _, r in ipairs(crafts.list("smelting")) do
        local out, from = r.output and r.output.item, r.cells and r.cells[1]
        if out and from then
            if not smelts[out] then smelts[out] = {}; sorder[#sorder + 1] = out; books["smelt:" .. out] = {} end
            smelts[out][#smelts[out] + 1] = from
            uses[from] = uses[from] or {}
            uses[from]["smelt:" .. out] = true
        end
    end
end
-- can `item` stand where a recipe asks for `want`?
local function serves(item, want) return item == want or mcl.alias[item] == want end

-- ---- what this player has unlocked (kept with the world, per player) ----
local unlocked, fresh, world, settled = {}, {}, nil, 0
local function save()
    local list = {}
    for k in pairs(unlocked) do list[#list + 1] = k .. (fresh[k] and "*" or "") end
    table.sort(list)
    mcl.save("mcl:recipes", table.concat(list, ","))
end
local function load()
    unlocked, fresh = {}, {}
    for word in mcl.load("mcl:recipes"):gmatch("[^,]+") do
        local name, new = word:match("^(.-)(%*?)$")
        unlocked[name] = true
        if new == "*" then fresh[name] = true end
    end
end

local toast_at = -10
local function toast()
    if not hud or not hud.show or ui.get_time() - toast_at < 4 then return end
    toast_at = ui.get_time()
    hud.show(engine.get_player_name(), "mcl:recipes", { type = "mcl_recipes", position = "top_right", duration = 4 })
end
if hud and hud.register_type then
    hud.register_type("mcl_recipes", {
        size = function() local s = (hud.style and hud.style.scale or 0.5) * 2 return 190 * s, 36 * s end,
        draw = function(p, x, y, w, h, ctx)
            local s = (hud.style and hud.style.scale or 0.5) * 2
            hud.panel(x, y, w, h, ctx.alpha * 0.9)
            ui.draw_block_icon("crafting_table", x + 6 * s, y + (h - 24 * s) / 2, 24 * s)
            hud.draw_text("New Recipes Unlocked!", x + 36 * s, y + 4 * s, 0.45 * s, 1, 0.95, 0.4, ctx.alpha)
            hud.draw_text("Check your recipe book", x + 36 * s, y + 19 * s, 0.4 * s, 1, 1, 1, ctx.alpha)
        end,
    })
end

local function unlock(name, quiet)
    build()
    if unlocked[name] or not books[name] then return false end
    unlocked[name], fresh[name] = true, true
    if not quiet then toast() end
    return true
end
local function lock(name)
    if not unlocked[name] then return false end
    unlocked[name], fresh[name] = nil, nil
    return true
end
function mcl.recipe_unlocked(name) return unlocked[name] == true end
mcl.restored[#mcl.restored + 1] = load          -- (a guest's book arrives from the host)

function mcl.recipe_allowed(out)          -- doLimitedCrafting: only what you have unlocked
    if engine.get_shared("gamerule.doLimitedCrafting") ~= "true" or creative() then return true end
    build()
    return not books[out] or unlocked[out] == true
end

-- the server's /recipe: it happens in that player's own game
function mcl.game_cmd.recipes(mode, names)
    build()
    local list = {}
    if names == "*" then for _, n in ipairs(order) do list[#list + 1] = n end
    else for n in tostring(names):gmatch("[^,%+]+") do list[#list + 1] = n end end
    local any = false
    for _, n in ipairs(list) do
        if mode == "give" then any = unlock(n, true) or any else any = lock(n) or any end
    end
    if any then save() if mode == "give" then toast() end end
end

local function scan()
    local found = false
    for _, s in ipairs(mcl.carried_stacks()) do
        for _, want in ipairs({ s.name, mcl.alias[s.name] }) do
            for out in pairs(uses[want] or {}) do found = unlock(out, true) or found end
        end
    end
    if found then save() toast() end
end
local previous_update = on_update
local wait = 0
function on_update(dt, ...)
    if previous_update then previous_update(dt, ...) end
    local w = engine.is_in_game() and engine.get_active_world and engine.get_active_world()
    if not w then world = nil return end
    if w ~= world then world, settled, unlocked, fresh = w, 1.5, {}, {} return end
    if settled > 0 then settled = settled - dt if settled <= 0 then load() end return end
    wait = wait - dt
    if wait > 0 then return end
    wait = 1
    build()
    scan()
end

-- ---- the knowledge book: /give only; reading it unlocks what is written in it, and uses it up ----
engine.register_item_use("knowledge_book", function()
    local slot = hotbar.get_active_slot()
    local _, _, meta = hotbar.get_slot(slot)
    local list = tostring(meta or ""):match("recipes=([%w_%+]+)")
    if not list then return true end
    build()
    for n in list:gmatch("[^%+]+") do
        if not books[n] then chat.send("This book names a recipe there is none of: " .. n) return true end
    end
    local any = false
    for n in list:gmatch("[^%+]+") do any = unlock(n, true) or any end
    if not creative() then hotbar.set_slot(slot, "air", 0) end
    if any then save() toast() end
    return true
end)

-- ---------------------------------------------------------------------------
-- The book beside the inventory and the crafting table (sizes in GUI pixels, k screen pixels each)
-- ---------------------------------------------------------------------------
local PW, PH, PAGE = 147, 166, 20
local open, only, tab, page, search, typing = false, false, 1, 0, "", false
local ghost
local TABS = { { "All", "crafting_table" }, { "Equipment", "iron_pickaxe" }, { "Building", "bricks" }, { "Redstone", "redstone" },
               { "Miscellaneous", "bucket" } }
local REDSTONE = { redstone = true, redstone_torch = true, repeater = true, comparator = true, piston = true, sticky_piston = true,
    lever = true, hopper = true, dropper = true, dispenser = true, observer = true, tnt = true, note_block = true, rail = true,
    powered_rail = true, detector_rail = true, activator_rail = true, tripwire_hook = true, trapped_chest = true,
    daylight_detector = true, redstone_lamp = true, iron_door = true, iron_trapdoor = true, redstone_block = true }
local function category(n)
    if REDSTONE[n] or n:find("button") or n:find("pressure_plate") or n:find("fence_gate") then return 4 end
    if (tools.max_wear(n) or 0) > 0 or n == "arrow" or n:find("_arrow$") then return 2 end
    local b = ui.get_block_info and ui.get_block_info(n)
    if n:find("stairs") or n:find("slab") or n:find("planks") or n:find("brick") or n:find("wool") or n:find("concrete")
       or n:find("glass") or n:find("terracotta") or n:find("block") or n:find("fence") or n:find("wall") or n:find("stone")
       or n:find("quartz") or n:find("purpur") or n:find("prismarine") then return 3 end
    return 5
end

local function on_screen(kind) return kind == "inventory" or kind == "table" or kind == "furnace" end
local function title(n) local d = engine.get_block_description(n) return d ~= "" and d or n end

-- what there is to hand: the inventory and what already lies in the grid
local function stock()
    local got = {}
    local function add(s) if s and (s.meta or "") == "" then got[s.name] = (got[s.name] or 0) + s.count end end
    for _, slot in ipairs(mcl.player_slots()) do add(slot.get()) end
    for i = 1, 9 do add(mcl.window_grid(i)) end
    return got
end
local function fits(v, size)
    if v.r.need then return #v.list <= size * size end
    return v.r.w <= size and v.r.h <= size
end
-- which carried item to use for each thing a variant wants, `times` over; nil if there is not enough
local function pick(v, got, times)
    local left, chosen = {}, {}
    for k, n in pairs(got) do left[k] = n end
    for want, n in pairs(v.need) do
        local best
        if (left[want] or 0) >= n * times then best = want
        else for item, have in pairs(left) do if have >= n * times and serves(item, want) then best = item break end end end
        if not best then return nil end
        chosen[want] = best
        left[best] = left[best] - n * times
    end
    return chosen
end
local function craftable(name, got, size)
    for _, v in ipairs(books[name]) do
        if fits(v, size) then local c = pick(v, got, 1) if c then return v, c end end
    end
end

local function smeltable(name, got)
    for _, from in ipairs(smelts[name] or {}) do
        if (got[from] or 0) > 0 then return from end
    end
end
local function shown_list(size, got)
    local out, wanted = {}, search:lower()
    if shape == "furnace" then
        for _, name in ipairs(sorder) do
            if unlocked["smelt:" .. name] and (tab == 1 or category(name) == tab)
               and (wanted == "" or title(name):lower():find(wanted, 1, true)) and (not only or smeltable(name, got)) then
                out[#out + 1] = name
            end
        end
        return out
    end
    for _, name in ipairs(order) do
        if unlocked[name] and (tab == 1 or category(name) == tab) then
            local any = false
            for _, v in ipairs(books[name]) do if fits(v, size) then any = true break end end
            if any and (wanted == "" or title(name):lower():find(wanted, 1, true)) and (not only or craftable(name, got, size)) then
                out[#out + 1] = name
            end
        end
    end
    return out
end

-- where each ingredient of a variant goes in the grid: cell -> wanted
local function layout_of(v, size)
    local cells = {}
    if v.r.need then
        for i, n in ipairs(v.list) do cells[i] = n end
    else
        for y = 0, v.r.h - 1 do
            for x = 0, v.r.w - 1 do
                local c = v.r.cells[y * v.r.w + x + 1]
                if c ~= "" then cells[y * size + x + 1] = c end
            end
        end
    end
    return cells
end

local function clear_grid()
    for i = 1, 9 do
        local s = mcl.window_grid(i)
        if s then
            local left = mcl.give(s.name, s.count, s.meta)
            mcl.set_window_grid(i, left > 0 and { name = s.name, count = left, meta = s.meta } or nil)
            if left > 0 then return false end
        end
    end
    return true
end
local function take(item, n)
    for _, slot in ipairs(mcl.player_slots()) do
        local s = slot.get()
        if n > 0 and s and s.name == item and (s.meta or "") == "" then
            local m = math.min(n, s.count)
            n = n - m
            slot.set(s.count > m and { name = item, count = s.count - m, meta = "" } or nil)
        end
    end
end

local function fill(name, all)
    local size = mcl.grid_size()
    ghost = nil
    local v = craftable(name, stock(), size)
    if not v then                                           -- not enough: show where things would go
        for _, w in ipairs(books[name]) do if fits(w, size) then v = w break end end
        if v and clear_grid() then ghost = { cells = layout_of(v, size), out = name } end
        return
    end
    if not clear_grid() then return end
    local got = stock()
    local chosen = pick(v, got, 1)
    if not chosen then return end
    local times = 1
    if all then
        while times < 64 do
            local c = pick(v, got, times + 1)
            if not c then break end
            local fine = true
            for want, item in pairs(c) do if times + 1 > mcl.max_stack(item) then fine = false end end
            if not fine then break end
            times, chosen = times + 1, c
        end
    end
    for cell, want in pairs(layout_of(v, size)) do
        take(chosen[want], times)
        mcl.set_window_grid(cell, { name = chosen[want], count = times, meta = "" })
    end
end

local function hit(mx, my, x, y, w, h) return mx >= x and mx < x + w and my >= y and my < y + h end
local function panel_at(x0, y0, k) return x0 - (PW + 1) * k, y0 end
local function button_at(x0, y0, k, kind)
    if kind == "furnace" then return x0 + 20 * k, y0 + 34 * k end
    if kind == "table" then return x0 + 5 * k, y0 + 34 * k end
    return x0 + 104 * k, y0 + 61 * k
end

local book = {}
function book.offset(kind) return (open and on_screen(kind)) and (PW + 1) / 2 or 0 end
function book.typing() return open and typing end

function book.press(ev, x0, y0, k, kind)
    if not on_screen(kind) then return false end
    shape = kind == "furnace" and "furnace" or "craft"
    local bx, by = button_at(x0, y0, k, kind)
    if ev.button == "left" and hit(ev.x, ev.y, bx, by, 20 * k, 18 * k) then
        open, typing, ghost = not open, false, nil
        return true
    end
    if not open then return false end
    local px, py = panel_at(x0, y0, k)
    typing = false
    for i = 1, #TABS do
        if hit(ev.x, ev.y, px - 30 * k, py + (3 + (i - 1) * 27) * k, 30 * k, 26 * k) then tab, page = i, 0 return true end
    end
    if not hit(ev.x, ev.y, px, py, PW * k, PH * k) then ghost = nil return false end
    build()
    local size = mcl.grid_size()
    if hit(ev.x, ev.y, px + 25 * k, py + 12 * k, 82 * k, 16 * k) then
        typing = true
        if ev.button == "right" then search, page = "", 0 end
    elseif hit(ev.x, ev.y, px + 110 * k, py + 12 * k, 27 * k, 18 * k) then only, page = not only, 0
    elseif hit(ev.x, ev.y, px + 40 * k, py + 137 * k, 12 * k, 17 * k) then page = math.max(0, page - 1)
    elseif hit(ev.x, ev.y, px + 95 * k, py + 137 * k, 12 * k, 17 * k) then page = page + 1
    else
        local list = shown_list(size, stock())
        for i = 0, PAGE - 1 do
            local name = list[page * PAGE + i + 1]
            if name and hit(ev.x, ev.y, px + (11 + (i % 5) * 25) * k, py + (31 + floor(i / 5) * 25) * k, 25 * k, 25 * k) then
                if mcl.window_cursor() then return true end
                local mark = shape == "furnace" and "smelt:" .. name or name
                if fresh[mark] then fresh[mark] = nil save() end
                local input = ui.is_key_down(ui.keys.LEFT_SHIFT) or ui.is_key_down(ui.keys.RIGHT_SHIFT)
                if shape == "furnace" then
                    local from = smeltable(name, stock())
                    if from and mcl.smelt_fill then mcl.smelt_fill(from) end
                else fill(name, input) end
            end
        end
    end
    return true
end

local function part(img, u, v, w, h, x, y, k)
    ui.draw_image(img, x, y, w * k, h * k, u / 256, v / 256, (u + w) / 256, (v + h) / 256)
end
local function write(t, x, y, k, r, g, b) ui.draw_text(t, x, y + 7 * k, k * 0.4, r or 1, g or 1, b or 1, 1) end
local function centred(t, px, y, k, r, g, b) write(t, px + (PW * k - ui.text_width(t, k * 0.4)) / 2, y, k, r, g, b) end

-- returns the tooltip's text when the mouse is on something with one
function book.draw(x0, y0, k, mx, my, kind, grid_at)
    if not on_screen(kind) then return end
    shape = kind == "furnace" and "furnace" or "craft"
    local bx, by = button_at(x0, y0, k, kind)
    local over = hit(mx, my, bx, by, 20 * k, 18 * k)
    part("mcl_recipe_button.png", 0, over and 19 or 0, 20, 18, bx, by, k)
    local tip = over and "Recipe Book" or nil
    -- the faded recipe you have not the things for
    if ghost then
        local empty = true
        for i = 1, 9 do if mcl.window_grid(i) then empty = false end end
        if not empty then ghost = nil
        else
            for cell, want in pairs(ghost.cells) do
                local x, y = grid_at(cell)
                if x then
                    ui.draw_rect(x, y, 16 * k, 16 * k, 0.8, 0.1, 0.1, 0.35)
                    ui.draw_block_icon(want, x, y, 16 * k)
                    ui.draw_rect(x, y, 16 * k, 16 * k, 0.5, 0.45, 0.45, 0.4)
                end
            end
        end
    end
    if not open then return tip end
    build()
    local px, py = panel_at(x0, y0, k)
    local got, size = stock(), mcl.grid_size()
    for i, t in ipairs(TABS) do
        local y = py + (3 + (i - 1) * 27) * k
        local on = tab == i
        part("mcl_recipe_book.png", on and 188 or 153, 2, 35, 27, px - (on and 32 or 30) * k, y, k)
        ui.draw_block_icon(t[2], px - (on and 24 or 23) * k, y + 5 * k, 16 * k)     -- (in the middle of what shows of the tab)
        if hit(mx, my, px - 30 * k, y, 30 * k, 26 * k) then tip = t[1] end
    end
    part("mcl_recipe_book.png", 1, 1, PW, PH, px, py, k)
    local cursor = typing and floor(ui.get_time() * 2) % 2 == 0 and "_" or ""
    local text = (search == "" and not typing) and "Search..." or search
    while ui.text_width(text, k * 0.4) > 70 * k do text = text:sub(2) end
    write(text .. cursor, px + 26 * k, py + 16 * k, k, search == "" and 0.6 or 1, search == "" and 0.6 or 1, search == "" and 0.6 or 1)
    local f_over = hit(mx, my, px + 110 * k, py + 12 * k, 27 * k, 18 * k)
    part("mcl_recipe_book.png", only and 180 or 152, f_over and 60 or 41, 28, 18, px + 110 * k, py + 12 * k, k)
    if f_over then tip = only and "Showing craftable" or "Showing all" end
    local list = shown_list(size, got)
    local pages = math.max(1, math.ceil(#list / PAGE))
    page = math.min(page, pages - 1)
    for i = 0, PAGE - 1 do
        local name = list[page * PAGE + i + 1]
        if name then
            local x, y = px + (11 + (i % 5) * 25) * k, py + (31 + floor(i / 5) * 25) * k
            local mark = shape == "furnace" and "smelt:" .. name or name
            local v
            if shape == "furnace" then v = smeltable(name, got) else v = craftable(name, got, size) end
            part("mcl_recipe_book.png", 29, v and 206 or 231, 25, 25, x, y, k)
            ui.draw_block_icon(name, x + 4 * k, y + 4 * k, 16 * k)
            local n = shape == "furnace" and 1 or books[name][1].r.count
            if n > 1 then write(tostring(n), x + 14 * k, y + 12 * k, k) end
            if fresh[mark] then write("!", x + 18 * k, y + 1 * k, k, 1, 1, 0.3) end
            if hit(mx, my, x, y, 25 * k, 25 * k) then tip = title(name) end
        end
    end
    if #list == 0 then centred("Nothing unlocked here", px, py + 70 * k, k, 0.8, 0.8, 0.8) end
    if pages > 1 then
        if page > 0 then part("mcl_recipe_book.png", 15, 208, 12, 17, px + 40 * k, py + 137 * k, k) end
        if page < pages - 1 then part("mcl_recipe_book.png", 1, 208, 12, 17, px + 95 * k, py + 137 * k, k) end
        centred((page + 1) .. "/" .. pages, px, py + 141 * k, k)
    end
    return tip
end

function book.key(key)
    if not (open and typing) or key == ui.keys.ESCAPE then return false end
    if key == ui.keys.BACKSPACE then search, page = search:sub(1, -2), 0 end
    return true
end
function book.char(code)
    if not (open and typing) then return false end
    if #search < 30 and code >= 32 and code < 127 then search, page = search .. string.char(code), 0 end
    -- (1.12) a secret word: the whole game talks like a pirate (Settings > Language to turn it back)
    if search:lower() == "excitedze" and lang and lang.set then
        lang.set("en_pt")
        search = ""
    end
    return true
end
function book.closed() typing, ghost = false, nil end
mcl.book = book

-- ---- (1.12) pirate names for this game's things, made from the English ones ----
local PIRATE = {
    Sword = "Cutlass", Pickaxe = "Rock Poker", Axe = "Chopper", Shovel = "Spade o' Diggin'", Hoe = "Land Scratcher",
    Bow = "Arrr Flinger", Arrow = "Pointy Stick", Gold = "Doubloon", Golden = "Gilded", Diamond = "Sparkler", Iron = "Cannon Metal",
    Emerald = "Green Gem", Chest = "Treasure Chest", Bed = "Bunk", Boat = "Dinghy", Map = "Treasure Chart", Compass = "Way Finder",
    Clock = "Time Teller", Book = "Log Book", Bread = "Hardtack", Apple = "Scurvy Cure", Fish = "Catch", Beef = "Salt Beef",
    Porkchop = "Salt Pork", Wool = "Sailcloth", Planks = "Deck Boards", Log = "Timber", Door = "Hatch", Torch = "Lantern Stick",
    Furnace = "Galley Stove", TNT = "Powder Keg", Bucket = "Bilge Bucket", Helmet = "Noggin Guard", Chestplate = "Ribcage Guard",
    Leggings = "Britches", Boots = "Sea Boots", Glass = "Spyin' Pane", Water = "Briny Water", Painting = "Portrait",
}
if registry and registry.on_mods_loaded and lang and lang.add then
    registry.on_mods_loaded(function()
        if not (engine.list_blocks and engine.get_block_description) then return end
        local blocks, words = engine.list_blocks(), {}
        if type(blocks) ~= "table" then return end          -- (a dedicated server has no language)
        for _, name in ipairs(blocks) do
            local plain = engine.get_block_description(name) or ""
            local said = plain:gsub("%a+", PIRATE)
            if said ~= plain then words["block." .. name] = said end
        end
        lang.add("en_pt", words)
    end)
end


-- ---------------------------------------------------------------------------
-- /recipe <give|take> <player> <name|*>, and /give <player> knowledge_book 1 0 {Recipes:[...]}
-- ---------------------------------------------------------------------------
local function clean(n) return (n:gsub('["\']', ""):gsub("^%a+:", "")) end
local function targets_of(word, who)
    if word == "@s" or word == "@p" then return { who } end
    local out = {}
    for _, p in ipairs(entities.get_players()) do
        if word == "@a" or p.name == word then out[#out + 1] = p.name end
    end
    return out
end
if chat and chat.register_command then
    chat.register_command("recipe", "/recipe <give|take> <player> <name|*>", "Unlocks or locks recipes (creative)")
end
local previous_command = on_chat_command
function on_chat_command(text, player, is_operator, reply, ...)
    local line = (text or ""):gsub("^/", "")
    local say = reply or function(t) chat.send(t) end
    local who = (player and player ~= "" and player) or engine.get_player_name()
    local allowed = is_operator or (engine.is_creative() and engine.is_authority())
    local mode, target, name = line:match("^recipe%s+(%a+)%s+(%S+)%s+(%S+)%s*$")
    if line == "recipe" or line:find("^recipe%s") then
        build()
        if not allowed then say("You need creative mode or to be an operator") return true end
        if mode ~= "give" and mode ~= "take" then say("Use /recipe <give|take> <player> <name|*>") return true end
        name = clean(name)
        if name ~= "*" and not books[name] then say("No recipe makes " .. name) return true end
        local list = targets_of(target, who)
        if #list == 0 then say("No player " .. target) return true end
        for _, p in ipairs(list) do mcl.tell(p, "recipes", mode, name) end
        say((mode == "give" and "Unlocked " or "Locked ") .. (name == "*" and "every recipe" or "[" .. title(name) .. "]") .. " for " .. table.concat(list, ", "))
        return true
    end
    local to, data = line:match("^give%s+(%S+)%s+[%a_:]*knowledge_book%s*%d*%s*%d*%s*(%b{})%s*$")
    if to then
        build()
        if not allowed then say("You need creative mode or to be an operator") return true end
        local names = {}
        for word in (data:match("Recipes%s*:%s*%[(.-)%]") or ""):gmatch("[^,%s]+") do
            local n = clean(word)
            if not books[n] then say("No recipe makes " .. n) return true end
            names[#names + 1] = n
        end
        if #names == 0 then say('Use /give <player> knowledge_book 1 0 {Recipes:["torch"]}') return true end
        local list = targets_of(to, who)
        for _, p in ipairs(list) do mcl.tell(p, "knowledge_book", table.concat(names, "+")) end
        say("Gave a knowledge book to " .. table.concat(list, ", "))
        return true
    end
    if previous_command then return previous_command(text, player, is_operator, reply, ...) end
    return false
end
function mcl.game_cmd.knowledge_book(list)
    if type(list) == "string" and list:match("^[%w_%+]+$") then mcl.give("knowledge_book", 1, "recipes=" .. list) end
end

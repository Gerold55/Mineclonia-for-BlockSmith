-- Book and quill, and written books (1.3). Write up to 100 pages (typing at the end, as it was), "Done" keeps them,
-- "Sign" names the book and closes it for good. What is written travels with the item.
local PAGES, LINES, WIDTH, PAGE_CHARS, TITLE_CHARS = 100, 13, 116, 256, 15

mcl.item("writable_book", "Book and Quill")
mcl.item("written_book", "Written Book")
mcl.stack_size.writable_book = 1
mcl.stack_size.written_book = 16
mcl.shapeless("writable_book", 1, { "book", "ink_sac", "feather" })
registry.on_mods_loaded(function() mcl.creative_add("Ingredients", { "writable_book" }) end)

-- ---- the item's data: "book~title~author~page~page..." ----
local function enc(s) return (s:gsub("[%%%c |;=~\"]", function(c) return string.format("%%%02X", c:byte()) end)) end
local function dec(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
local function pack(title, author, pages, gen)
    local t = { "book" .. ((gen or 0) > 0 and gen or ""), enc(title), enc(author) }
    for _, p in ipairs(pages) do t[#t + 1] = enc(p) end
    return table.concat(t, "~")
end
local function unpack_book(meta)
    local t = {}
    for part in ((meta or "") .. "~"):gmatch("([^~]*)~") do t[#t + 1] = part end
    local gen = (t[1] or ""):match("^book(%d?)$")
    if not gen then return "", "", { "" }, 0 end
    local pages = {}
    for i = 4, #t do pages[#pages + 1] = dec(t[i]) end
    if #pages == 0 then pages[1] = "" end
    return dec(t[2] or ""), dec(t[3] or ""), pages, tonumber(gen) or 0
end
mcl.read_book = unpack_book

mcl.tooltip_lines[#mcl.tooltip_lines + 1] = function(stack, lines)
    if stack.name ~= "written_book" then return end
    local title, author, _, gen = unpack_book(stack.meta)
    lines[1] = title
    lines[#lines + 1] = "by " .. author
    lines[#lines + 1] = gen == 0 and "Original" or gen == 1 and "Copy of original" or "Copy of a copy"
end

-- ---- copying, at a crafting grid: a written book and books with quills make copies; the original stays ----
-- (a copy of a copy can't be copied again)
mcl.special_recipes[#mcl.special_recipes + 1] = function(grid, size, metas)
    local meta, quills = nil, 0
    for i = 1, size * size do
        local n = grid[i]
        if n == "written_book" and not meta then meta = metas and metas[i] or ""
        elseif n == "writable_book" then quills = quills + 1
        elseif n ~= "" then return end
    end
    if not meta or quills == 0 then return end
    local title, author, pages, gen = unpack_book(meta)
    if gen >= 2 or title == "" then return end
    return "written_book", quills, pack(title, author, pages, gen + 1)
end
mcl.stays = mcl.stays or {}
function mcl.stays.written_book(grid)
    for _, s in pairs(grid) do if s.name == "writable_book" then return true end end
end

-- ---- the screen ----
local B      -- { slot, name, pages, page, title, author, signing }

local function chars(s) return utf8.len(s) or #s end
local function chop(s) local n = utf8.offset(s, -1) return n and s:sub(1, n - 1) or "" end

-- the page as lines that fit, breaking between words where it can
local function wrap(text, scale, width)
    local out = {}
    for para in (text .. "\n"):gmatch("([^\n]*)\n") do
        local line = ""
        for space, word in para:gmatch("( *)([^ ]*)") do
            if space ~= "" or word ~= "" then
                if ui.text_width(line .. space .. word, scale) <= width then line = line .. space .. word
                else
                    if line ~= "" then out[#out + 1] = line end
                    line = word
                    while ui.text_width(line, scale) > width and chars(line) > 1 do      -- a word longer than a line
                        local cut = line
                        while ui.text_width(cut, scale) > width and chars(cut) > 1 do cut = chop(cut) end
                        out[#out + 1] = cut
                        line = line:sub(#cut + 1)
                    end
                end
            end
        end
        out[#out + 1] = line
    end
    return out
end

local function size(W, H) return math.max(1, math.floor(math.min(W / 210, H / 230))) end
local SW, SH = 1280, 720                 -- as last drawn
local function frame()
    local W, H = SW, SH
    local k = size(W, H)
    return math.floor((W - 146 * k) / 2), math.floor((H - 205 * k) / 2), k
end
local function text_scale(k) return 8 * k / math.max(0.01, ui.text_height(1)) end

local function fits(text)
    local _, _, k = frame()
    return chars(text) <= PAGE_CHARS and #wrap(text, text_scale(k), WIDTH * k) <= LINES
end

local function write_back(name, meta)
    if not B then return end
    local held = hotbar.get_slot(B.slot)
    if held == "writable_book" then hotbar.set_slot(B.slot, name, 1, meta) end
end

local function save()
    local pages = B.pages
    while #pages > 1 and pages[#pages] == "" do pages[#pages] = nil end
    write_back("writable_book", pack("", "", pages))
end

local function buttons()
    local x, y, k = frame()
    local by = y + 184 * k
    if B.name == "written_book" then
        return { { "Done", x + 23 * k, by, 100 * k, 20 * k, function() mcl.close_screen() end } }
    end
    if B.signing then
        return { { "Sign and Close", x - 2 * k, by, 72 * k, 20 * k, function()
                       if B.title:match("%S") then
                           write_back("written_book", pack(B.title, engine.get_player_name() or "Player", B.pages))
                           B.signed = true
                           mcl.close_screen()
                       end
                   end, not B.title:match("%S") },
                 { "Cancel", x + 76 * k, by, 72 * k, 20 * k, function() B.signing = false end } }
    end
    return { { "Sign", x - 2 * k, by, 72 * k, 20 * k, function() B.signing = true end },
             { "Done", x + 76 * k, by, 72 * k, 20 * k, function() mcl.close_screen() end } }
end

local function arrows()
    local x, y, k = frame()
    return { { -1, x + 30 * k, y + 154 * k, 18 * k, 12 * k }, { 1, x + 96 * k, y + 154 * k, 18 * k, 12 * k } }
end
local function can_turn(d)
    if d < 0 then return B.page > 1 end
    return B.page < (B.name == "written_book" and #B.pages or PAGES)
end
local function turn(d)
    if not B or B.signing or not can_turn(d) then return end
    B.page = B.page + d
    if not B.pages[B.page] then B.pages[B.page] = "" end
    mcl.sound("mcl_book_page_turn", nil, 0.6)
end

local function hit(mx, my, x, y, w, h) return mx >= x and mx < x + w and my >= y and my < y + h end

local function render(W, H)
    if not B then return end
    SW, SH = W, H
    local mx, my = ui.get_mouse()
    for _, ev in ipairs(ui.get_mouse_events()) do
        if ev.pressed and ev.button == 0 or ev.pressed and ev.button == "left" then
            for _, b in ipairs(buttons()) do
                if not b[7] and hit(ev.x, ev.y, b[2], b[3], b[4], b[5]) then b[6]() break end
            end
            if not mcl.window_open("book") then return end
            for _, a in ipairs(arrows()) do if hit(ev.x, ev.y, a[2], a[3], a[4], a[5]) then turn(a[1]) end end
        end
    end
    local x, y, k = frame()
    local scale = text_scale(k)
    ui.draw_rect(0, 0, W, H, 0, 0, 0, 0.55)
    ui.draw_image("mcl_gui_book.png", x, y, 146 * k, 180 * k, 10 / 128, 0, 83 / 128, 90 / 128)
    local function ink(text, tx, ty, shade) ui.draw_text(text, tx, ty, scale, shade or 0.05, shade or 0.04, shade or 0.03, 1) end
    local function centred(text, ty, shade) ink(text, x + 73 * k - ui.text_width(text, scale) / 2, ty, shade) end
    local caret = math.floor(ui.get_time() * 3) % 2 == 0 and "_" or ""

    if B.signing then
        centred("Enter Book Title:", y + 36 * k)
        centred(B.title .. (caret == "" and " " or caret), y + 52 * k)
        centred("by " .. (engine.get_player_name() or "Player"), y + 66 * k, 0.35)
        for i, l in ipairs(wrap("Note! When you sign the book, it will no longer be editable.", scale, WIDTH * k)) do
            ink(l, x + 16 * k, y + (86 + (i - 1) * 9) * k)
        end
    else
        local count = string.format("Page %d of %d", B.page, math.max(#B.pages, B.page))
        ink(count, x + 130 * k - ui.text_width(count, scale), y + 17 * k)
        local lines = wrap(B.pages[B.page] or "", scale, WIDTH * k)
        if B.name == "writable_book" and caret ~= "" then lines[#lines] = lines[#lines] .. caret end
        for i, l in ipairs(lines) do
            if i > LINES then break end
            ink(l, x + 16 * k, y + (30 + (i - 1) * 9) * k)
        end
        for _, a in ipairs(arrows()) do
            if can_turn(a[1]) then
                local over = hit(mx, my, a[2], a[3], a[4], a[5])
                local u, v = (over and 16 or 4), (a[1] > 0 and 96 or 103)
                if a[1] < 0 then u = over and 14 or 2 end
                ui.draw_image("mcl_gui_book.png", a[2] + 4 * k, a[3], 10 * k, 12 * k, u / 128, v / 128, (u + 5) / 128, (v + 6) / 128)
            end
        end
    end
    for _, b in ipairs(buttons()) do
        local over = not b[7] and hit(mx, my, b[2], b[3], b[4], b[5])
        ui.draw_button(b[2], b[3], b[4], b[5], over)
        local v = b[7] and 0.55 or 1
        ui.draw_text(b[1], b[2] + (b[4] - ui.text_width(b[1], scale)) / 2, b[3] + 13 * k, scale, v, v, over and 0.6 or v, 1)
    end
end

-- every key stays with the book while it is being written in (or E would close it)
local function on_key(key, action)
    if not B then return false end
    if key == ui.keys.ESCAPE then
        if B.signing then
            if action == ui.actions.PRESS then B.signing = false end
            return true
        end
        return false
    end
    if action == ui.actions.RELEASE then return true end
    if B.name == "written_book" then
        if key == ui.keys.LEFT then turn(-1) return true end
        if key == ui.keys.RIGHT then turn(1) return true end
        return false
    end
    if key == ui.keys.BACKSPACE then
        if B.signing then B.title = chop(B.title) else B.pages[B.page] = chop(B.pages[B.page]) end
    elseif key == ui.keys.ENTER and not B.signing then
        local text = B.pages[B.page] .. "\n"
        if fits(text) then B.pages[B.page] = text end
    elseif key == ui.keys.LEFT then turn(-1)
    elseif key == ui.keys.RIGHT then turn(1)
    end
    return true
end

local previous_char = on_char_input
function on_char_input(code, ...)
    if B and mcl.window_open("book") and B.name == "writable_book" then
        if B.fresh then return end
        if code >= 32 and code ~= 127 then
            local c = utf8.char(code)
            if B.signing then
                if chars(B.title) < TITLE_CHARS then B.title = B.title .. c end
            else
                local text = B.pages[B.page] .. c
                if fits(text) then B.pages[B.page] = text end
            end
        end
        return
    end
    if previous_char then return previous_char(code, ...) end
end

mcl.register_window("book", {
    title = "Book", tx = 8, ty = 6, h = 166, inv_y = 84,
    render = function(W, H) if B then B.fresh = nil end render(W, H) end,
    key = on_key,
    closed = function()
        if B and B.name == "writable_book" and not B.signed then save() end
        B = nil
    end,
})

-- things a right-click opens or works: a book in the hand doesn't get in their way
local USES = { "chest", "furnace", "crafting_table", "dispenser", "brewing_stand", "enchanting_table", "door", "gate",
               "lever", "button", "repeater", "bed", "note_block", "jukebox", "cake", "cauldron", "trapdoor" }
local function open(pointed)
    local u = pointed.under
    if u and not pointed.sneaking then
        for _, w in ipairs(USES) do if u.name:find(w, 1, true) then return false end end
    end
    if pointed.repeat_click then return true end
    local name, _, meta = hotbar.get_slot(pointed.slot)
    local title, author, pages = unpack_book(meta)
    mcl.open_window("book")
    if mcl.window_open("book") then
        B = { slot = pointed.slot, name = name, pages = pages, page = 1, title = "", author = author, fresh = true }
    end
    return true
end
engine.register_item_use("writable_book", open)
engine.register_item_use("written_book", open)

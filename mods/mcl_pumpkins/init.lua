-- Pumpkins and jack-o'-lanterns. Since 1.13 a pumpkin grows plain: shears carve its face (and four seeds fall
-- out). A torch inside a carved one makes a lantern, and a carved one can be worn on the head.

local function pumpkin(name, description, extra)
    local def = { description = description, model = "models/mcl_" .. name .. ".json", rotation = "facing",
        hardness = 1, tool = "axe", transparent = true, groups = { pumpkin = 1 } }
    for k, v in pairs(extra or {}) do def[k] = v end
    engine.register_block(name, 1, 1, 1, "mcl_pumpkin_side.png", nil, def)
end
pumpkin("pumpkin", "Pumpkin")
pumpkin("carved_pumpkin", "Carved Pumpkin")
pumpkin("jack_o_lantern", "Jack o'Lantern", { light = 15, light_color = "#ffc070" })
mcl.shaped("jack_o_lantern", 1, { "p", "t" }, { p = "carved_pumpkin", t = "torch" })

-- worn on the head (put it in the helmet slot): no protection, and you look out through its face
mcl.armor.add("carved_pumpkin", 1, 0, "mcl_armor_pumpkin_1.png")

local previous_click = on_right_click_block
function on_right_click_block(x, y, z, block, held, sneaking, repeat_click, ...)
    if block == "pumpkin" and held == "shears" and not sneaking then
        if not repeat_click then
            local px, _, pz = engine.get_player_position()           -- (the face looks at whoever cuts it)
            local dx, dz = px - x - 0.5, pz - z - 0.5
            local f = math.abs(dx) > math.abs(dz) and (dx > 0 and 1 or 3) or (dz > 0 and 2 or 0)
            engine.set_block_meta(x, y, z, "carved_pumpkin", f)
            entities.drop_item("pumpkin_seeds", 4, x + 0.5, y + 1.1, z + 0.5)
            mcl.sound("mcl_sounds_dug_wood", { x + 0.5, y + 0.5, z + 0.5 }, 0.8, 1.2)
            if not engine.is_creative() then mcl.game_cmd.wear_held(1) end
        end
        return true
    end
    if previous_click then return previous_click(x, y, z, block, held, sneaking, repeat_click, ...) end
    return false
end
registry.on_mods_loaded(function() mcl.creative_add("Natural Blocks", { "carved_pumpkin" }) end)

-- the part of the full-screen view that falls in one rectangle
local function view(W, H, x, y, w, h)
    if w > 0 and h > 0 then
        ui.draw_image("mcl_pumpkin_view.png", x, y, w, h, x / W, y / H, (x + w) / W, (y + h) / H)
    end
end

local previous_hud = render_hud
function render_hud(W, H, ...)
    local head = mcl.armor.slot(1).get()
    if head and head.name == "carved_pumpkin" and engine.get_camera_mode() == "first" then
        -- The whole screen, except the hotbar: the engine has drawn it already. Everything else on the HUD
        -- (hearts, hunger, messages) is drawn after this, so it stays on top.
        local bx, by, bw, bh = hotbar.get_rect(W, H)
        if not bx then bx, by, bw, bh = 0, H, 0, 0 end
        view(W, H, 0, 0, W, by)
        view(W, H, 0, by, bx, bh)
        view(W, H, bx + bw, by, W - bx - bw, bh)
        view(W, H, 0, by + bh, W, H - by - bh)
    end
    if previous_hud then previous_hud(W, H, ...) end
end

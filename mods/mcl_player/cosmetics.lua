-- the game's own figure, for the Skins screen: a skin called "Alex" or ending in "_slim" shows the slim arms
wardrobe.register_model{ name = "mineclonia:player", default = true, label = "Steve / Alex", model = "mcl_player.geo.json",
    texture = "mcl_player_skin.png", height = 32,
    on_preview = function(model, skin)
        local name = tostring(skin ~= "" and skin or ""):lower()
        local slim = name == "alex" or name:sub(-5) == "_slim"
        for _, side in ipairs({ "arm_right", "arm_left" }) do
            local wide, thin = model:get_bone(side .. "_wide"), model:get_bone(side .. "_slim")
            if wide then wide:set_visible(not slim) end
            if thin then thin:set_visible(slim) end
        end
    end }

-- ---- capes ----
-- The pictures use Minecraft's cape layout (64 x 32: the outside at 1,1 and the lining at 12,1, each 10 x 16), so a cape
-- picture made for Minecraft works here too: add its file to textures/ and a line below. Its wing art (22,0 to 46,22) is
-- what the elytra shows while the cape is chosen (mcl_elytra).
local face = function(x, y, w, h) return { uv = { x, y }, uv_size = { w, h } } end
for _, c in ipairs({ { "red", "Red cape" }, { "blue", "Sky cape" }, { "green", "Forest cape" }, { "purple", "Dragon cape" }, { "gold", "Miner's cape" } }) do
    accessories.register{ name = "mineclonia:cape_" .. c[1], label = c[2], slot = "cape", anchor = "cape", swing = 45,
        texture = "mcl_cape_" .. c[1] .. ".png", texture_size = { 64, 32 },
        boxes = { { from = { -5, -16, 0 }, size = { 10, 16, 1 }, uv = {
            south = face(1, 1, 10, 16), north = face(12, 1, 10, 16), west = face(0, 1, 1, 16), east = face(11, 1, 1, 16),
            up = face(1, 0, 10, 1), down = face(11, 0, 10, 1) } } } }
end

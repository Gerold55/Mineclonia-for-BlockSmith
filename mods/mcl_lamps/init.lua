-- The redstone lamp (1.2): four redstone round glowstone. It shines while it is powered.
engine.register_block("redstone_lamp", 1, 1, 1, "mcl_redstone_lamp.png", nil,
    { description = "Redstone Lamp", hardness = 0.3 })
engine.register_block("redstone_lamp_on", 1, 1, 1, "mcl_redstone_lamp_on.png", nil,
    { description = "Redstone Lamp", hardness = 0.3, light = 15, light_color = "#ffd090", drops = "redstone_lamp", in_creative = false })
mcl.shaped("redstone_lamp", 1, { " r ", "rgr", " r " }, { r = "redstone", g = "glowstone" })

local function follow(x, y, z)
    local name, on = engine.get_block_name(x, y, z), mcl.redstone_powered(x, y, z)
    local want = on and "redstone_lamp_on" or "redstone_lamp"
    if name ~= want then
        engine.set_block(x, y, z, want)
        mcl.redstone_update(x, y, z)
    end
end
mcl.redstone_watch.redstone_lamp = follow
mcl.redstone_watch.redstone_lamp_on = follow

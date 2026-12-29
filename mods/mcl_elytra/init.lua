-- Elytra (1.9): worn where a chestplate goes. Jump again while falling and the wings open; look down to gather
-- speed, look up to spend it climbing. They wear a point a second in the air, and stop working (not break) when spent.

local accessories = require("accessories")
local LASTS = 432

mcl.item("elytra", "Elytra", "mcl_elytra.png")
mcl.stack_size.elytra = 1
mcl.armor.add("elytra", 2, 0, "")
mcl.armor.set_durability("elytra", LASTS)
if mcl.creative_add then mcl.creative_add("Combat", { "elytra" }) end

-- ---- the wings on the back: folded, or spread while gliding; everybody sees them ----
-- Like Minecraft, they take the cape's place and wear the design of the cape picked on the Skins screen. That is done
-- here with the ordinary accessory rules: the left wing goes into the "cape" slot, so the cape comes off while the
-- elytra is on and comes back after. (A cape whose picture has no wing art here shows the plain elytra.)
local DESIGNS = { red = true, blue = true, green = true, purple = true, gold = true }    -- mineclonia:cape_<name>
local made = {}
-- the wing art is drawn for the right wing: the left one is its mirror image
local face = function(x, y, w, h) return { uv = { x, y }, uv_size = { w, h } } end
local UV = {
    r = { south = face(36, 2, 10, 20), north = face(24, 2, 10, 20), west = face(22, 2, 2, 20), east = face(34, 2, 2, 20),
          up = face(24, 0, 10, 2), down = face(34, 0, 10, 2) },
    l = { south = face(46, 2, -10, 20), north = face(34, 2, -10, 20), west = face(36, 2, -2, 20), east = face(24, 2, -2, 20),
          up = face(34, 0, -10, 2), down = face(44, 0, -10, 2) },
}
local function wing(state, side, design)
    local name = "mcl:elytra_" .. state .. "_" .. side .. (design and "_" .. design or "")
    if not made[name] then
        made[name] = true
        local sign, spread, tilt = side == "l" and -1 or 1, state == "open" and 78 or 14, state == "open" and 20 or 0
        accessories.register{ name = name, slot = side == "l" and "cape" or "wing_r",
            bone = "upper_body", offset = { -sign, 23, 3.2 }, rotation = { -tilt, 0, -sign * spread },   -- (the bone's x is mirrored)
            boxes = { { from = { sign < 0 and -9 or -1, -20, 0 }, size = { 10, 20, 2 }, uv = UV[side] } },
            texture = design and "mcl_cape_" .. design .. ".png" or "mcl_elytra_wings.png", texture_size = { 64, 32 } }
    end
    return name
end
local function design()
    local cape = accessories.picked and accessories.picked("cape")
    local d = cape and cape:match("^mineclonia:cape_(.+)$")
    return d and DESIGNS[d] and d or nil
end

local left = nil               -- what the "cape" slot should show instead of the cape, or nil
accessories.bind("cape", function() return left end, { priority = 100, id = "mcl:elytra" })

local function wings() local s = mcl.armor.slot(2).get() return s and s.name == "elytra" and s or nil end
local function spent(s) return (tonumber(tostring(s.meta or ""):match("wear=(%d+)")) or 0) >= LASTS - 1 end

function mcl.world_cmd.glide(who, on) engine.set_player_gliding(who, on == true) end

local shown, held, tick = "", false, 0
local previous = on_update
function on_update(dt, ...)
    if mcl.playing() and engine.is_in_game() then
        local p = engine.get_player_state()
        if p then
            local s = wings()
            if p.jumping and not held and s and not p.on_ground and not p.flying and not p.feet_fluid
               and not p.gliding then                                   -- (1.15: on the way up too)
                if not spent(s) then mcl.ask_world("glide", true) end
            end
            held = p.jumping
            if p.gliding then
                tick = tick + (dt or 0)
                if tick >= 1 then
                    tick = tick - 1
                    if s and not spent(s) and not engine.is_creative() then mcl.armor.wear(2, 1) end
                end
                s = wings()
                if not s or spent(s) then mcl.ask_world("glide", false) end
            else tick = 0 end
            local want = not wings() and "" or p.gliding and "open" or "folded"
            local key = want ~= "" and want .. ":" .. (design() or "") or ""
            if key ~= shown and accessories.available() then
                shown = key
                if want == "" then
                    left = nil
                    accessories.remove("wing_r")
                else
                    left = wing(want, "l", design())
                    accessories.wear(wing(want, "r", design()))
                end
                accessories.update()
            end
        end
    end
    if previous then return previous(dt, ...) end
end

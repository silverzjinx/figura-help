
animations.model.armpos:play()

local body = models.model.root.midpoint.Body

--==============================================================================
-- config
--==============================================================================

-- [ MAIN ARMS (1) ]
local main_swing_scale  = 0.6    -- global multiplier on vanilla arm swing for all pairs (1.0 = full)
local attack_scale1     = 1.0    -- pair 1 swing multiplier during attack/mining

-- [ MIDDLE ARMS (2) ]
local delay_ticks2      = 0      -- ticks behind vanilla arm
local angle_scale2      = 4.0    -- x swing multiplier (2 = like pair 1)
local attack_scale2     = 0.1    -- swing multiplier during attack/mining (1 = normal)
local p2_hold_z_offset  = 10     -- Z degrees when arm holds an item
local p2_main_hold_x    = 0      -- extra x on arm when main hand holds an item

-- [ GENERAL PHYSICS ]
local hold_swing_comp = 1        -- swing compensation when main hand holds an item
local equip_smoothing = 0.1      -- lerp factor for pair 2 rotation per frame

-- [ TOOL USE  (crossbow, trident) ]
local PAIR_BACK_X     = 15       -- backward rot (0 = neutral)
local PAIR_BACK_SWING = 0.5      -- walking during override (0 = frozen, 1 = full)

-- [ FILTER (don't edit) ]
local slow_r_arm_x = 0
local slow_l_arm_x = 0
local SLOW_LERP    = 0.05

local state_angle_mod = 1.0      -- arms 2 swing multiplier (1.0 normal, 0.4 swim/crawl, 0.2 vehicle)

--==============================================================================
-- delay
--==============================================================================
local l_history = {}
local r_history = {}
local swing_history = {}
local max_history = 15
local history_index = 1

for i = 1, max_history do
    l_history[i] = vectors.vec3(0,0,0)
    r_history[i] = vectors.vec3(0,0,0)
    swing_history[i] = false
end

local function get_past_rot(buffer, delay, delta)
    local idx1 = history_index - delay
    if idx1 < 1 then idx1 = idx1 + max_history end
    local idx2 = history_index - delay - 1
    if idx2 < 1 then idx2 = idx2 + max_history end
    return math.lerp(buffer[idx2], buffer[idx1], delta)
end

local function was_attacking(delay)
    local idx = history_index - delay
    if idx < 1 then idx = idx + max_history end
    return swing_history[idx]
end

--==============================================================================
-- lerp
--==============================================================================

local function lerpAngle(a, b, t)
    local delta = (b - a) % 360
    if delta > 180 then delta = delta - 360 end
    local result = a + delta * t
    return ((result + 180) % 360) - 180
end

local function lerpRot(v1, v2, t)
    return vectors.vec3(
        lerpAngle(v1.x, v2.x, t),
        lerpAngle(v1.y, v2.y, t),
        lerpAngle(v1.z, v2.z, t)
    )
end

--==============================================================================
-- init and item detection
--==============================================================================

body.arms.rightarms.rightarm_1.RightItemPivot:setScale(0.8)
body.arms.leftarms.leftarm_1.LeftItemPivot:setScale(0.8)

local rightItem2 = body.arms.rightarms.rightarm_2.R_ItemPivot2:newItem("HotbarItem2"):setScale(0.8)
local leftItem2 = body.arms.leftarms.leftarm_2.L_ItemPivot2:newItem("HotbarItem3"):setScale(0.8)

rightItem2:setDisplayMode("THIRD_PERSON_RIGHT_HAND")
leftItem2:setDisplayMode("THIRD_PERSON_LEFT_HAND")

local right2_current_rot = vectors.vec3()
local left2_current_rot = vectors.vec3()

local current_right2_id = "minecraft:air"
local current_left2_id = "minecraft:air"

function pings.syncExtraItems(r2, l2)
    current_right2_id = r2
    current_left2_id = l2

    rightItem2:setItem(r2)
    leftItem2:setItem(l2)
end


--==============================================================================
-- more item stuff
--==============================================================================

local function tick_record_history()
    history_index = (history_index % max_history) + 1
    l_history[history_index] = vanilla_model.LEFT_ARM:getOriginRot()
    r_history[history_index] = vanilla_model.RIGHT_ARM:getOriginRot()
    swing_history[history_index] = player:getSwingTime() > 0

    if player:isVisuallySwimming() then
        state_angle_mod = 0.4      -- dampen arms 2, swimming/crawling
    elseif player:getVehicle() then
        state_angle_mod = 0.2
    else
        state_angle_mod = 1.0
    end
end

local function tick_inventory_sync()
    if host:isHost() then
        local main_id = player:getHeldItem(false).id
        local pool = {
            host:getSlot("hotbar.0").id, host:getSlot("hotbar.1").id,
            host:getSlot("hotbar.2").id
        }

        local found = false
        for i = 1, 3 do
            if pool[i] == main_id and not found then
                table.remove(pool, i)
                found = true
                break
            end
        end

        local r2_check = pool[1] or "minecraft:air"
        local l2_check = pool[2] or "minecraft:air"

        if r2_check ~= current_right2_id or l2_check ~= current_left2_id then
            pings.syncExtraItems(r2_check, l2_check)
        end
    end
end

local function render_arm_physics(delta, context)
    local firstPerson = context == "FIRST_PERSON"
    vanilla_model.RIGHT_ARM:setVisible(firstPerson)
    vanilla_model.RIGHT_SLEEVE:setVisible(firstPerson)
    vanilla_model.LEFT_ARM:setVisible(firstPerson)
    vanilla_model.LEFT_SLEEVE:setVisible(firstPerson)

    local r_rot = vanilla_model.RIGHT_ARM:getOriginRot()
    local l_rot = vanilla_model.LEFT_ARM:getOriginRot()
    local is_attacking_now = player:getSwingTime() > 0

    -- delay == 0 => live rot
    -- or arms 2 tick lag behind arms 1
    local r_past2, l_past2, was_atk2
    if delay_ticks2 == 0 then
        r_past2, l_past2, was_atk2 = r_rot, l_rot, is_attacking_now
    else
        r_past2 = get_past_rot(r_history, delay_ticks2, delta)
        l_past2 = get_past_rot(l_history, delay_ticks2, delta)
        was_atk2 = was_attacking(delay_ticks2)
    end

    local mult1 = is_attacking_now and attack_scale1 or 1.0
    local mult2 = was_atk2 and attack_scale2 or 1.0

    local v_right_arm = vectors.vec3(r_rot.x * main_swing_scale * mult1, r_rot.y, r_rot.z)
    local v_left_arm  = vectors.vec3(l_rot.x * main_swing_scale * mult1, l_rot.y, l_rot.z)

    local main_r_held = player:getHeldItem(false).id ~= "minecraft:air"
    local main_l_held = player:getHeldItem(true).id ~= "minecraft:air"
    local r2_held = current_right2_id ~= "minecraft:air"
    local l2_held = current_left2_id ~= "minecraft:air"

    local r_comp = main_r_held and hold_swing_comp or 1.0
    local l_comp = main_l_held and hold_swing_comp or 1.0

    -- detect forward poses = rot arms 2 slightly backward instead of vanilla 90
    local main_item = player:getHeldItem(false)
    local off_item  = player:getHeldItem(true)
    local active    = player:getActiveItem()
    local active_hand = player:getActiveHand()

    -- crossbow load detection (NBT differs by MC version)
    local function is_crossbow_loaded(item)
        if item.id ~= "minecraft:crossbow" or not item.tag then return false end
        if item.tag.Charged == 1 then return true end                                              -- pre-1.20.5 byte
        if item.tag.ChargedProjectiles and next(item.tag.ChargedProjectiles) then return true end  -- pre-1.20.5 list
        local cp = item.tag["minecraft:charged_projectiles"]                                       -- 1.20.5+ component
        if cp and type(cp) == "table" and next(cp) then return true end
        return false
    end

    --   * crossbow → loading & loaded
    --   * trident  → throw windup
    local using_aimed = active.id == "minecraft:trident" or active.id == "minecraft:crossbow"

    local r_pair_back = is_crossbow_loaded(main_item)
                     or (using_aimed and active_hand == "MAIN_HAND")
    local l_pair_back = is_crossbow_loaded(off_item)
                     or (using_aimed and active_hand == "OFF_HAND")

    slow_r_arm_x = slow_r_arm_x + (r_rot.x - slow_r_arm_x) * SLOW_LERP
    slow_l_arm_x = slow_l_arm_x + (l_rot.x - slow_l_arm_x) * SLOW_LERP
    local r_arm_swing = (r_rot.x - slow_r_arm_x) * PAIR_BACK_SWING
    local l_arm_swing = (l_rot.x - slow_l_arm_x) * PAIR_BACK_SWING

    -- [ arms 1 ]
    local right_main_target = v_right_arm
    local left_main_target = v_left_arm

    -- primary arms during tool use (crossbow/trident) reach full aim poses
    if r_pair_back or l_pair_back then
        right_main_target = vectors.vec3(r_rot.x * mult1, r_rot.y, r_rot.z)
        left_main_target  = vectors.vec3(l_rot.x * mult1, l_rot.y, l_rot.z)
    end

    if main_r_held then right_main_target.x = right_main_target.x - p2_main_hold_x end
    if main_l_held then left_main_target.x = left_main_target.x - p2_main_hold_x end

    body.arms.rightarms.rightarm_1:setRot(right_main_target)
    body.arms.leftarms.leftarm_1:setRot(left_main_target)

    -- [ arms 2 ] (swim/vehicle damps all axes)
    local right2_target = vectors.vec3((r_past2.x - slow_r_arm_x) * main_swing_scale * angle_scale2 * state_angle_mod * mult2 * (r_comp/2), v_right_arm.y * state_angle_mod, v_right_arm.z * state_angle_mod)
    local left2_target  = vectors.vec3((l_past2.x - slow_l_arm_x) * main_swing_scale * angle_scale2 * state_angle_mod * mult2 * (l_comp/2), v_left_arm.y  * state_angle_mod, v_left_arm.z  * state_angle_mod)

    if r2_held then right2_target.z = right2_target.z + p2_hold_z_offset end
    if l2_held then left2_target.z = left2_target.z - p2_hold_z_offset end
    if main_r_held then right2_target.x = right2_target.x + p2_main_hold_x end
    if main_l_held then left2_target.x = left2_target.x + p2_main_hold_x end

    -- force arms 2 when arms 1 in forward (tool) pose
    if r_pair_back or l_pair_back then
        right2_target.x = PAIR_BACK_X + r_arm_swing; right2_target.y = 0
        left2_target.x  = PAIR_BACK_X + l_arm_swing; left2_target.y  = 0
    end

    right2_current_rot = lerpRot(right2_current_rot, right2_target, equip_smoothing)
    left2_current_rot = lerpRot(left2_current_rot, left2_target, equip_smoothing)

    body.arms.rightarms.rightarm_2:setRot(right2_current_rot)
    body.arms.leftarms.leftarm_2:setRot(left2_current_rot)
end

--==============================================================================
-- events run
--==============================================================================

function events.tick()
    tick_record_history()
    tick_inventory_sync()
end

function events.render(delta, context)
    render_arm_physics(delta, context)
end

--==============================================================================
-- arm lean (drag from velocity)
--==============================================================================

local LEAN_FOR_SCALE  = 15   -- forward-vel → forward tilt scale
local LEAN_SIDE_SCALE = 20   -- side-vel    → side tilt scale
local LEAN_MAX        = 10   -- max forward tilt
local LEAN_MIN        = -5  -- min (negative) tilt
local ARM_DRAG_X      = 1.5  -- forTilt     → arm X drag (negative-only via clamp)
local ARM_SWAY_Z      = 0.6  -- sideTilt    → arm Z sway
local ARM_FLARE_Z     = 0.3  -- |forTilt|   → arm Z flare

local lean_forVel, lean_sideVel = 0, 0
local lean_vel1, lean_vel2 = 0, 0
local lean_value = 0

function events.tick()
    if not player:isLoaded() then return end
    lean_forVel  = player:getVelocity():dot((player:getLookDir().x_z):normalize())
    lean_sideVel = (player:getVelocity() * matrices.rotation3(0, player:getRot().y, 0)).x
    lean_value   = math.lerp(lean_value, lean_forVel ~= 0 and 5 or 0, 0.025)
end


--==============================================================================
-- arm gravity (and jump) (and lean cont.)
--==============================================================================

local grav_configs = {
    {part = body.arms.rightarms.rightarm_1, side = "right", stiffness = 0.25, damping = 0.60, strength = 10, max = 55, pos = 0, vel = 0},
    {part = body.arms.rightarms.rightarm_2, side = "right", stiffness = 0.25, damping = 0.50, strength = 20, max = 45, pos = 0, vel = 0},
    {part = body.arms.leftarms.leftarm_1,   side = "left",  stiffness = 0.25, damping = 0.60, strength = 10, max = 55, pos = 0, vel = 0},
    {part = body.arms.leftarms.leftarm_2,   side = "left",  stiffness = 0.25, damping = 0.50, strength = 20, max = 45, pos = 0, vel = 0},
}

function events.tick()
    local yvel = math.clamp(-player:getVelocity().y, -1.5, 0.2)
    for _, arm in ipairs(grav_configs) do
        if arm.part then
            local target = yvel * arm.strength
            arm.vel = (arm.vel + (target - arm.pos) * arm.stiffness) * arm.damping
            arm.pos = math.clamp(arm.pos + arm.vel, -arm.max, arm.max)
        end
    end
end

function events.render()
    lean_vel1 = math.lerp(lean_vel1, lean_forVel,  0.06)
    lean_vel2 = math.lerp(lean_vel2, lean_sideVel, 0.04)

    local forTilt  = math.clamp(lean_value * lean_vel1 * LEAN_FOR_SCALE,  LEAN_MIN, LEAN_MAX)
    local sideTilt = math.clamp(lean_value * lean_vel2 * LEAN_SIDE_SCALE, LEAN_MIN, LEAN_MAX)

    local arm_drag_x  = forTilt * ARM_DRAG_X
    local arm_sway_z  = sideTilt * ARM_SWAY_Z
    local arm_flare_z = math.abs(forTilt) * ARM_FLARE_Z

    local raw_right_z = arm_sway_z - arm_flare_z
    local raw_left_z  = arm_sway_z + arm_flare_z

    -- x cap to prevent clipping
    body.arms.rightarms:setRot(math.min(0, arm_drag_x), 0, math.max(0, raw_right_z))
    body.arms.leftarms :setRot(math.min(0, arm_drag_x), 0, math.min(0, raw_left_z))

    for _, arm in ipairs(grav_configs) do
        if arm.part then
            local z = arm.side == "right" and arm.pos or -arm.pos
            arm.part:setOffsetRot(0, 0, z)
        end
    end
end

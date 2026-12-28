--!strict
-- FreeOrbitCam 1.0 — Smooth 360-degree Orbit Camera around the Player (Shower / Interiors / Anywhere)
-- Does NOT freeze the character, so shower & idle animations keep playing live!
--
-- Controls:
--   F9                  : Toggle 360° Orbit Camera ON / OFF
--   Arrow Keys / I J K L: Orbit 360° horizontally & -75°..+75° vertically (plus gamepad right stick)
--   W / S               : Zoom in / out (0.6 m .. 3.5 m)
--   Q / E               : Raise / lower look target height (full body / torso / head)
--   R                   : Reset angle, height & zoom

local VK_F9 = 0x78
local VK_LEFT = 0x25
local VK_UP = 0x26
local VK_RIGHT = 0x27
local VK_DOWN = 0x28
local VK_W = 0x57
local VK_S = 0x53
local VK_Q = 0x51
local VK_E = 0x45
local VK_I = 0x49
local VK_J = 0x4A
local VK_K = 0x4B
local VK_L = 0x4C
local VK_R = 0x52

local DEFAULT_CAM_HASH = vise.joaat("DEFAULT_SCRIPTED_CAMERA")
local ROT_ORDER_ZYX = 2

local active = false
local cam_handle: number? = nil
local key_down: { [number]: boolean } = {}

local orbit_yaw = 0.0        -- degrees, full 360° unrestricted
local orbit_pitch = 10.0     -- degrees, -75°..+75°
local orbit_dist = 1.65      -- meters
local target_z_off = 0.25    -- meters relative to ped center
local fov = 55.0

local smooth_yaw = 0.0
local smooth_pitch = 10.0
local smooth_dist = 1.65
local smooth_z_off = 0.25

local last_gp_yaw: number? = nil
local last_gp_pitch: number? = nil

local function clamp(v: number, lo: number, hi: number): number
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function wrap_deg(d: number): number
    while d > 180.0 do d -= 360.0 end
    while d < -180.0 do d += 360.0 end
    return d
end

local function key_pressed(vk: number): boolean
    local down = vise.input.is_key_down(vk)
    local was = key_down[vk] == true
    key_down[vk] = down
    return down and not was
end

local function get_player_ped(): string?
    local ok, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
    if not ok or not vise.native.handle_valid(ped) then
        return nil
    end
    return ped
end

local function is_blocked_ui(): boolean
    local ok_p, paused = pcall(vise.native.call, "HUD::IS_PAUSE_MENU_ACTIVE", "->b")
    if ok_p and paused == true then return true end
    local ok_c, cut = pcall(vise.native.call, "CUTSCENE::IS_CUTSCENE_ACTIVE", "->b")
    if ok_c and cut == true then return true end
    return false
end

local function destroy_orbit(reason: string)
    if cam_handle ~= nil then
        local cam = cam_handle
        pcall(vise.native.call, "CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, true, 200, true, false, 0)
        local ok_ex, exists = pcall(vise.native.call, "CAMERA::DOES_CAM_EXIST", "i32->b", cam)
        if ok_ex and exists then
            pcall(vise.native.call, "CAMERA::SET_CAM_ACTIVE", "i32,b->", cam, false)
            pcall(vise.native.call, "CAMERA::DESTROY_CAM", "i32,b->", cam, false)
        end
        cam_handle = nil
    end
    active = false
    last_gp_yaw = nil
    last_gp_pitch = nil
    vise.log("[OrbitCam] OFF (" .. reason .. ")")
end

local function compute_cam_pos(px: number, py: number, pz: number, yaw_deg: number, pitch_deg: number, dist: number, z_off: number): (number, number, number, number, number, number)
    local tx, ty, tz = px, py, pz + z_off
    local yr = math.rad(yaw_deg)
    local pr = math.rad(pitch_deg)
    local cp = math.cos(pr)
    local cx = tx + math.sin(yr) * cp * dist
    local cy = ty - math.cos(yr) * cp * dist
    local cz = tz + math.sin(pr) * dist
    return cx, cy, cz, tx, ty, tz
end

local function enable_orbit()
    local ped = get_player_ped()
    if not ped then return end

    local ok_p, px, py, pz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if not ok_p then return end

    -- Initialize orbit angle from current rendered/gameplay camera position relative to ped
    local ok_c, gx, gy, gz = pcall(vise.native.call, "CAMERA::GET_FINAL_RENDERED_CAM_COORD", "->v3")
    if not ok_c then
        ok_c, gx, gy, gz = pcall(vise.native.call, "CAMERA::GET_GAMEPLAY_CAM_COORD", "->v3")
    end

    if ok_c then
        local dx = gx - px
        local dy = gy - py
        local dz = gz - (pz + 0.25)
        local horiz = math.sqrt(dx * dx + dy * dy)
        local d3 = math.sqrt(horiz * horiz + dz * dz)
        orbit_dist = clamp(d3, 0.85, 3.0)
        orbit_yaw = math.deg(math.atan2(dx, -dy))
        orbit_pitch = clamp(math.deg(math.atan2(dz, math.max(horiz, 0.05))), -65.0, 65.0)
    else
        orbit_dist = 1.65
        orbit_yaw = 0.0
        orbit_pitch = 10.0
    end

    target_z_off = 0.25
    local ok_f, gfov = pcall(vise.native.call, "CAMERA::GET_FINAL_RENDERED_CAM_FOV", "->f32")
    fov = (ok_f and gfov >= 25.0 and gfov <= 95.0) and gfov or 55.0

    smooth_yaw = orbit_yaw
    smooth_pitch = orbit_pitch
    smooth_dist = orbit_dist
    smooth_z_off = target_z_off

    local cx, cy, cz, tx, ty, tz = compute_cam_pos(px, py, pz, smooth_yaw, smooth_pitch, smooth_dist, smooth_z_off)
    local ok_cam, cam = pcall(
        vise.native.call,
        "CAMERA::CREATE_CAMERA_WITH_PARAMS",
        "u32,v3,v3,f32,b,i32->i32",
        DEFAULT_CAM_HASH,
        cx, cy, cz,
        0.0, 0.0, 0.0,
        fov,
        true,
        ROT_ORDER_ZYX
    )
    if not ok_cam or not cam or cam == 0 then
        vise.log("[OrbitCam] failed to create camera")
        return
    end

    cam_handle = cam
    pcall(vise.native.call, "CAMERA::POINT_CAM_AT_COORD", "i32,v3->", cam, tx, ty, tz)
    pcall(vise.native.call, "CAMERA::SET_CAM_ACTIVE", "i32,b->", cam, true)
    pcall(vise.native.call, "CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", true, true, 180, true, false, 0)

    local ok_r, rx, _, rz = pcall(vise.native.call, "CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", ROT_ORDER_ZYX)
    if ok_r then
        last_gp_pitch = math.deg(rx)
        last_gp_yaw = math.deg(rz)
    else
        last_gp_pitch = nil
        last_gp_yaw = nil
    end

    active = true
    vise.log(string.format("[OrbitCam] ON (F9) dist=%.2f yaw=%.1f pitch=%.1f", orbit_dist, orbit_yaw, orbit_pitch))
end

vise.events.on("vise.mods.restore_all", function()
    if active then destroy_orbit("restore_all") end
end)

vise.on_unload(function()
    if active then destroy_orbit("unload") end
end)

vise.on_tick(function(dt: number)
    if not vise.native.available() then return end

    if key_pressed(VK_F9) then
        if active then
            destroy_orbit("toggled off")
        else
            enable_orbit()
        end
        return
    end

    if not active or cam_handle == nil then return end

    if is_blocked_ui() then
        destroy_orbit("pause or cutscene")
        return
    end

    local ped = get_player_ped()
    if not ped then
        destroy_orbit("ped lost")
        return
    end

    local ok_ex, exists = pcall(vise.native.call, "CAMERA::DOES_CAM_EXIST", "i32->b", cam_handle)
    if not ok_ex or not exists then
        cam_handle = nil
        destroy_orbit("released by game")
        return
    end

    local step_dt = clamp((type(dt) == "number" and dt > 0.0) and dt or (1.0 / 60.0), 0.001, 0.08)

    if key_pressed(VK_R) then
        orbit_pitch = 10.0
        orbit_dist = 1.65
        target_z_off = 0.25
    end

    -- 1. Keyboard orbit (Arrows or I/J/K/L)
    local yaw_in = 0.0
    local pitch_in = 0.0
    if vise.input.is_key_down(VK_LEFT) or vise.input.is_key_down(VK_J) then yaw_in -= 1.0 end
    if vise.input.is_key_down(VK_RIGHT) or vise.input.is_key_down(VK_L) then yaw_in += 1.0 end
    if vise.input.is_key_down(VK_UP) or vise.input.is_key_down(VK_I) then pitch_in += 1.0 end
    if vise.input.is_key_down(VK_DOWN) or vise.input.is_key_down(VK_K) then pitch_in -= 1.0 end

    -- 2. Gamepad right stick (if connected)
    if type(vise.input.pad_connected) == "function" and vise.input.pad_connected() and type(vise.input.pad_axis) == "function" then
        local ok_rx, rx_val = pcall(vise.input.pad_axis, "rx")
        local ok_ry, ry_val = pcall(vise.input.pad_axis, "ry")
        if ok_rx and type(rx_val) == "number" and math.abs(rx_val) > 0.12 then
            yaw_in += rx_val * 1.4
        end
        if ok_ry and type(ry_val) == "number" and math.abs(ry_val) > 0.12 then
            pitch_in -= ry_val * 1.4
        end
    end

    -- 3. Follow live mouse-look delta whenever gameplay camera is not locked
    local ok_r, grx, _, grz = pcall(vise.native.call, "CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", ROT_ORDER_ZYX)
    if ok_r then
        local gp_pitch = math.deg(grx)
        local gp_yaw = math.deg(grz)
        if last_gp_yaw ~= nil and last_gp_pitch ~= nil then
            local dy = wrap_deg(gp_yaw - last_gp_yaw)
            local dp = gp_pitch - last_gp_pitch
            if math.abs(dy) < 45.0 then orbit_yaw -= dy end
            if math.abs(dp) < 45.0 then orbit_pitch = clamp(orbit_pitch - dp, -75.0, 75.0) end
        end
        last_gp_yaw = gp_yaw
        last_gp_pitch = gp_pitch
    end

    local rot_speed = 135.0
    orbit_yaw += yaw_in * rot_speed * step_dt
    orbit_pitch = clamp(orbit_pitch + pitch_in * rot_speed * step_dt, -75.0, 75.0)

    -- Zoom (W / S) and target height (Q / E)
    if vise.input.is_key_down(VK_W) then orbit_dist = clamp(orbit_dist - 1.6 * step_dt, 0.55, 3.5) end
    if vise.input.is_key_down(VK_S) then orbit_dist = clamp(orbit_dist + 1.6 * step_dt, 0.55, 3.5) end
    if vise.input.is_key_down(VK_E) then target_z_off = clamp(target_z_off + 0.9 * step_dt, -0.65, 0.95) end
    if vise.input.is_key_down(VK_Q) then target_z_off = clamp(target_z_off - 0.9 * step_dt, -0.65, 0.95) end

    -- Smooth interpolation
    local alpha = 1.0 - math.exp(-14.0 * step_dt)
    smooth_yaw += (orbit_yaw - smooth_yaw) * alpha
    smooth_pitch += (orbit_pitch - smooth_pitch) * alpha
    smooth_dist += (orbit_dist - smooth_dist) * alpha
    smooth_z_off += (target_z_off - smooth_z_off) * alpha

    local ok_p, px, py, pz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if not ok_p then return end

    local cx, cy, cz, tx, ty, tz = compute_cam_pos(px, py, pz, smooth_yaw, smooth_pitch, smooth_dist, smooth_z_off)
    pcall(vise.native.call, "CAMERA::SET_CAM_COORD", "i32,v3->", cam_handle, cx, cy, cz)
    pcall(vise.native.call, "CAMERA::POINT_CAM_AT_COORD", "i32,v3->", cam_handle, tx, ty, tz)
    -- Re-assert script cam rendering in case shower script tries to reclaim camera
    pcall(vise.native.call, "CAMERA::SET_CAM_ACTIVE", "i32,b->", cam_handle, true)
    pcall(vise.native.call, "CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", true, false, 0, true, false, 0)
end)

vise.log("[OrbitCam] loaded FreeOrbitCam 1.0 (press F9 for 360° orbit camera)")

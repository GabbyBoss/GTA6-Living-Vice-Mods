-- Vice City FM Telemetry v2 (read-only; zero world/save modifications).
-- Uses only binary-verified, zero-hazard GTA VI 1.0.2.1 natives from sdk/luau/vise.d.luau.
local ticks = 0
local last_veh = nil
local last_body = -1

local function read(name, fmt, ...)
    local ok, x = pcall(vise.native.call, name, fmt, ...)
    if ok then return x end
    return nil
end

local function number(x, low, high, scale)
    if type(x) == "number" and x == x and x >= low and x <= high then
        return math.floor(x * scale + 0.5)
    end
    return -1
end

local function flag(x)
    return if x == true then 1 else 0
end

vise.on_tick(function()
    ticks += 1
    if ticks < 75 then return end
    ticks = 0
    if not vise.native.available() then return end

    local ped = read("PLAYER::PLAYER_PED_ID", "->h")
    if not ped or not vise.native.handle_valid(ped) then return end

    local hour = number(read("CLOCK::GET_CLOCK_HOURS", "->i32"), 0, 23, 1)
    local minute = number(read("CLOCK::GET_CLOCK_MINUTES", "->i32"), 0, 59, 1)
    local rain = number(read("MISC::GET_RAIN_LEVEL", "->f32"), 0, 1, 100)
    local wind = number(read("MISC::GET_WIND_SPEED", "->f32"), 0, 100, 1)
    local wanted = number(read("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped), 0, 5, 1)
    local water = flag(read("ENTITY::IS_ENTITY_IN_WATER", "h->b", ped))

    local ok_pos, px, py, pz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    local alt = if ok_pos and type(pz) == "number" and pz == pz then math.floor(pz + 0.5) else -1

    local veh = read("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    local driving = veh and vise.native.handle_valid(veh)
    local speed = -1
    local vclass = -1
    local siren = 0
    local body = -1
    local engine = -1
    local crash = 0
    local air = 0

    if driving then
        speed = number(read("ENTITY::GET_ENTITY_SPEED", "h->f32", veh), 0, 180, 3.6)
        vclass = number(read("VEHICLE::GET_VEHICLE_CLASS", "h->i32", veh), 0, 30, 1)
        siren = flag(read("VEHICLE::IS_VEHICLE_SIREN_ON", "h->b", veh))
        -- GTA VI 1.0.2.1 returns normalized [0.0..1.0] body/engine health (verified in vehicle_helpers.luau)
        body = number(read("VEHICLE::GET_VEHICLE_BODY_HEALTH", "h->f32", veh), 0, 1.5, 100)
        engine = number(read("VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "h->f32", veh), -1, 1.5, 100)
        local collided = flag(read("ENTITY::HAS_ENTITY_COLLIDED_WITH_ANYTHING", "h->b", veh))
        local on_wheels = read("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", "h->b", veh)
        if on_wheels == false and speed >= 30 then
            air = 1
        end
        if collided == 1 and speed >= 15 then
            crash = 1
        elseif last_veh == veh and last_body >= 0 and body >= 0 and (last_body - body) >= 4 then
            crash = 1
        end
        last_veh = veh
        last_body = body
    else
        last_veh = nil
        last_body = -1
    end

    vise.log(string.format(
        "vicefm hour=%d min=%d rain=%d wind=%d speed=%d wanted=%d vclass=%d siren=%d body=%d eng=%d crash=%d air=%d water=%d z=%d",
        hour, minute, rain, wind, speed, wanted, vclass, siren, body, engine, crash, air, water, alt
    ))
end)

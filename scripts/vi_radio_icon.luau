--!strict
-- Loads the custom station icon for the Yandex Music radio mod.
-- The key is used by the yandex_radio orderfix companion as the radio tile asset.

local attempts = 0
local ready_ticks = 0
local done = false

vise.on_tick(function(_dt)
    if done then return end
    attempts += 1

    if type(vise.gameui) ~= "table"
        or type(vise.gameui.available) ~= "function"
        or not vise.gameui.available()
    then
        if attempts >= 7200 then
            done = true
            vise.log("vi_radio_icon: game ui unavailable")
        end
        return
    end

    ready_ticks += 1
    -- Try immediately on the first available tick, then retry every 10 ticks
    -- so yandex_radio_orderfix never hits its picture lookup timeout.
    if ready_ticks > 1 and (ready_ticks - 1) % 10 ~= 0 then return end

    local ok, key, why = pcall(vise.gameui.picture_load, "vi_radio_sunset.png", "vi_radio_sunset")
    if ok and type(key) == "string" then
        done = true
        vise.log("vi_radio_icon: loaded " .. key)
    elseif attempts >= 7200 then
        done = true
        local reason = key
        if ok then reason = why end
        vise.log("vi_radio_icon: failed " .. tostring(reason))
    end
end)

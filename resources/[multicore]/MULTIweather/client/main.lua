-- ============================================================
-- MULTIweather :: client
-- Applies the server's one clock and one weather. Between syncs the
-- clock keeps running here at the speed the server sent.
-- GPL v3, part of MULTIcore by RINGO (RINGOscripting).
-- ============================================================

local N = {
    NETWORK_CLOCK_TIME_OVERRIDE = 0x669E223E64B1903C, -- _NETWORK_CLOCK_TIME_OVERRIDE (hour, minute, second, transitionMs, pauseClock)
    SET_WEATHER_TYPE_FROZEN = 0xD74ACDF7DB8114AF,     -- _SET_WEATHER_TYPE_FROZEN (toggle)
    SET_CLOCK_DATE = 0x02AD3092562941E2,              -- SET_CLOCK_DATE (day, month 0-11, year)
}

--- Config.Time.RealDate: the server's date (GlobalState.multiDate) written to the game.
--- Checked every second and written again whenever the game's date differs (the game can put
--- its own date back, e.g. after loading in or at its midnight).
local function wantedDate()
    local date = GlobalState.multiDate
    if type(date) ~= 'table' or not date.d then return nil end
    return math.floor(date.d), math.floor(date.m) - 1, math.floor(date.y)   -- the game counts months 0-11
end

local function applyDate()
    local d, m, y = wantedDate()
    if not d then return end
    if GetClockDayOfMonth() == d and GetClockMonth() == m and GetClockYear() == y then return end
    Citizen.InvokeNative(N.SET_CLOCK_DATE, d, m, y)
end

-- F8 console: /gamedate prints the game's date and the date the server wants (for bug reports)
RegisterCommand('gamedate', function()
    local d, m, y = wantedDate()
    print(('[MULTIweather] game date %02d.%02d.%d (month %d) | server date %s'):format(
        GetClockDayOfMonth(), GetClockMonth() + 1, GetClockYear(), GetClockMonth(),
        d and ('%02d.%02d.%d'):format(d, m + 1, y) or 'off (Config.Time.RealDate = false)'))
end, false)

local ready = false
local clock = nil        -- { s, r, at = GetGameTimer() when received }
local appliedWeather = nil
local appliedClock, appliedMinute = nil, nil    -- clock table / minute last written to the game
local syncOff = false     -- weathersync face: setSyncEnabled(false) / setMyTime / setMyWeather hold this player's own sky

local function applyWeather(data, instant)
    if not ready or syncOff or type(data) ~= 'table' or not data.w then return end
    if data.w == appliedWeather then return end
    local blend = instant and 0.0 or (tonumber(data.t) or Config.Weather.TransitionSeconds) + 0.0
    -- SET_WEATHER_TYPE (hash, p1, p2, transition, transitionTime, p5)
    Citizen.InvokeNative(N.SET_WEATHER_TYPE_FROZEN, false)
    SetWeatherType(joaat(data.w), true, false, true, blend, false)
    -- frozen: the game must not drift to its own weather between server changes
    Citizen.InvokeNative(N.SET_WEATHER_TYPE_FROZEN, true)
    appliedWeather = data.w
end

local function takeClock(data)
    if type(data) ~= 'table' or not data.s then return end
    clock = { s = data.s, r = tonumber(data.r) or 0, at = GetGameTimer() }
end

AddStateBagChangeHandler('multiClock', 'global', function(_, _, value) takeClock(value) end)
AddStateBagChangeHandler('multiWeather', 'global', function(_, _, value) applyWeather(value, false) end)
-- a new day: write the clock (and with it the date) again on the next tick
AddStateBagChangeHandler('multiDate', 'global', function() appliedClock = nil end)

CreateThread(function()
    Wait(Config.ApplyDelayMs)
    ready = true
    takeClock(GlobalState.multiClock)
    applyWeather(GlobalState.multiWeather, true)

    while true do
        -- another script (e.g. MULTIhorses' buy preview) holds the clock for a moment:
        -- LocalPlayer.state.multiweatherHold = true. Our time is written again as soon as it lets go.
        if LocalPlayer.state.multiweatherHold or syncOff then
            appliedClock = nil
        elseif clock then
            local s = clock.s
            if clock.r > 0 then s = s + (GetGameTimer() - clock.at) / 1000.0 * 60.0 / clock.r end
            s = math.floor(s) % 86400
            -- the override is only written when the minute turns, a new clock came in,
            -- or the game's clock wandered more than 30 s from ours
            local minute = s // 60
            local write = clock ~= appliedClock or minute ~= appliedMinute
            if not write then
                local g = GetClockHours() * 3600 + GetClockMinutes() * 60 + GetClockSeconds()
                local drift = math.abs(g - s)
                write = math.min(drift, 86400 - drift) > 30
            end
            if write then
                appliedClock, appliedMinute = clock, minute
                Citizen.InvokeNative(N.NETWORK_CLOCK_TIME_OVERRIDE, s // 3600, (s % 3600) // 60, s % 60, 0, true)
            end
            applyDate()
        end
        Wait(1000)
    end
end)

-- the same weather again after a long load screen or a respawn far away
AddEventHandler('playerSpawned', function()
    if not ready then return end
    appliedWeather = nil
    applyWeather(GlobalState.multiWeather, true)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    Citizen.InvokeNative(N.SET_WEATHER_TYPE_FROZEN, false)
    ClearOverrideWeather()
    NetworkClearClockTimeOverride()
end)

exports('GetWeather', function() return appliedWeather end)

-- ---------------------------------------------------------------
-- weathersync face (fxmanifest `provide 'weathersync'`)
-- exports.weathersync:x from scripts written for weathersync, answered through
-- '__cfx_export_weathersync_<name>'. setMyTime / setMyWeather give this player
-- their own time or sky (sync stops for them) until setSyncEnabled(true).
-- Written from weathersync's public export list; none of its code is used.
-- ---------------------------------------------------------------

local function ws(name, fn)
    AddEventHandler(('__cfx_export_weathersync_%s'):format(name), function(setCB) setCB(fn) end)
end

local function setSync(on)
    syncOff = on == false
    if syncOff then return end
    appliedClock, appliedMinute, appliedWeather = nil, nil, nil
    Citizen.InvokeNative(N.SET_WEATHER_TYPE_FROZEN, false)
    ClearOverrideWeather()
    applyWeather(GlobalState.multiWeather, false)
end

ws('setSyncEnabled', setSync)
ws('isSyncEnabled', function() return not syncOff end)
ws('getTime', function()
    return { day = 0, hour = GetClockHours(), minute = GetClockMinutes(), second = GetClockSeconds() }
end)
ws('getWeather', function() return appliedWeather end)
-- setMyTime(hour, minute, second, transition, freeze)
ws('setMyTime', function(h, m, s, transition, freeze)
    syncOff = true
    Citizen.InvokeNative(N.NETWORK_CLOCK_TIME_OVERRIDE, math.floor(tonumber(h) or 0), math.floor(tonumber(m) or 0),
        math.floor(tonumber(s) or 0), math.floor(tonumber(transition) or 0), freeze ~= false)
end)
-- setMyWeather(type, transition, permanentSnow)
ws('setMyWeather', function(w, transition)
    if type(w) ~= 'string' then return end
    syncOff = true
    Citizen.InvokeNative(N.SET_WEATHER_TYPE_FROZEN, false)
    SetWeatherType(joaat(w:lower()), true, false, true, (tonumber(transition) or 0) + 0.0, false)
    Citizen.InvokeNative(N.SET_WEATHER_TYPE_FROZEN, true)
end)

-- MULTIhud client: felt temperature (world + clothes - wet clothes) and wet clothes.
-- Config.Clothing and Config.Wetness. With both off the felt temperature is the world temperature, as before.
--
-- Natives (all checked in femga natives.json):
--   _GET_NUM_COMPONENT_CATEGORIES_IN_PED  0xA622E66EEE92A08D (ped) -> int
--   _GET_PED_COMPONENT_CATEGORY_BY_INDEX  0xCCB97B51893C662F (ped, index) -> Hash
--       "Returns category hash that each ped component has. Hash examples: MASKS, HATS ..."
--       UNVERIFIED in game: that the index runs 0 .. count-1 of the category count above.
--   _GET_NUM_COMPONENTS_IN_PED            0x90403E8107B60E81 (ped) -> int   (fallback count)
--   IS_PED_SWIMMING            0x9DE327631295B4C2   IS_ENTITY_IN_WATER        0xDDE5C125AC446723
--   GET_ENTITY_SUBMERGED_LEVEL 0x4A77C3F73FD9E831 (1.0 = whole entity)
--   GET_RAIN_LEVEL             0x931B5F4CC130224B (range not documented; treated as 0..1)
--   GET_INTERIOR_FROM_ENTITY   0xB417689857646F61 (0 = outside)
--   GET_NUMBER_OF_FIRES_IN_RANGE 0xF9617BC6FAE61E08 (x, y, z, radius) -> int
--   GET_CLOSEST_OBJECT_OF_TYPE 0xE143FA2249364369 (x, y, z, radius, model, mission, scriptHost, network) -> Object
-- Clothing category names / hashes: femga cloth_hash_names.lua (category hash = joaat(name)).
-- The game has no native that reads how wet a ped is (only setters: SET_PED_WETNESS_HEIGHT, _SET_PED_WETNESS_AMOUNT,
-- CLEAR_PED_WETNESS), so MULTIhud keeps its own 0-100 wetness.

local N_NUM_CATS = 0xA622E66EEE92A08D
local N_CAT_AT = 0xCCB97B51893C662F
local N_NUM_COMPS = 0x90403E8107B60E81

Hud.wet = 0             -- 0-100
Hud.clothWarmth = 0     -- degrees C the clothes add (already minus Config.Clothing.Neutral)
Hud.worn = {}           -- [category hash (unsigned)] = true
Hud.felt = nil          -- felt temperature, degrees C (nil until the world temperature is known)
Hud.nearFire = false

local function u32(h) return (tonumber(h) or 0) & 0xFFFFFFFF end

-- config category names -> unsigned hashes
local function hashList(tbl)
    local out = {}
    for name, v in pairs(tbl or {}) do
        if type(name) == 'string' and tonumber(v) then out[u32(joaat(name))] = tonumber(v) end
    end
    return out
end
local WARMTH = hashList(Config.Clothing and Config.Clothing.Warmth)
local RAIN_PROTECT = hashList(Config.Wetness and Config.Wetness.RainProtection)

local function clothingOn() return Config.Clothing and Config.Clothing.Enabled end
local function wetOn() return Config.Wetness and Config.Wetness.Enabled end

--- cold / hot / mild for a temperature in degrees C
function Hud.Band(c)
    if not c then return 'mild' end
    if c <= Config.Temperature.Cold then return 'cold' end
    if c >= Config.Temperature.Hot then return 'hot' end
    return 'mild'
end

--- the temperature that decides the band: felt when clothes / wetness are on, else the world temperature
function Hud.FeltTemp()
    if (clothingOn() or wetOn()) and Hud.felt then return Hud.felt end
    return Hud.temp
end

-- the categories the ped wears now
local function readWorn(ped)
    local worn = {}
    local n = Citizen.InvokeNative(N_NUM_CATS, ped, Citizen.ResultAsInteger()) or 0
    if n <= 0 then n = Citizen.InvokeNative(N_NUM_COMPS, ped, Citizen.ResultAsInteger()) or 0 end
    for i = 0, math.min(n, 64) - 1 do
        local h = Citizen.InvokeNative(N_CAT_AT, ped, i, Citizen.ResultAsInteger())
        if h and h ~= 0 then worn[u32(h)] = true end
    end
    return worn
end

local function warmthOf(worn)
    local w = 0
    for h in pairs(worn) do w = w + (WARMTH[h] or 0) end
    local extra = w - (Config.Clothing.Neutral or 0)
    return math.min(extra, Config.Clothing.MaxWarmth or 20)
end

local function rainShield(worn)
    local p = 0
    for h in pairs(worn) do p = p + (RAIN_PROTECT[h] or 0) end
    return math.min(0.9, math.max(0, p))
end

-- the world temperature plus clothes, before the wet chill
local function baseTemp()
    if not Hud.temp then return nil end
    return Hud.temp + (clothingOn() and Hud.clothWarmth or 0)
end

local function computeFelt()
    local b = baseTemp()
    if not b then Hud.felt = nil return end
    local chill = 0
    if wetOn() then chill = (Hud.wet / 100) * (Config.Wetness.MaxChill or 0) end
    Hud.felt = b - chill
end

---------------------------------------------------------------------------
-- clothes
---------------------------------------------------------------------------
if clothingOn() then
    CreateThread(function()
        while true do
            if Hud.loggedIn then
                local ped = PlayerPedId()
                Hud.worn = readWorn(ped)
                Hud.clothWarmth = warmthOf(Hud.worn)
                computeFelt()
            end
            Wait(Config.Clothing.CheckMs or 5000)
        end
    end)
    -- MULTIinventory tells us when the character changes clothes: read again soon
    AddEventHandler('MULTIinventory:client:clothingApplied', function()
        SetTimeout(500, function()
            if not Hud.loggedIn then return end
            Hud.worn = readWorn(PlayerPedId())
            Hud.clothWarmth = warmthOf(Hud.worn)
            computeFelt()
        end)
    end)
end

---------------------------------------------------------------------------
-- wet clothes
---------------------------------------------------------------------------
local fireModels = {}
for _, m in ipairs((Config.Wetness and Config.Wetness.FireModels) or {}) do fireModels[#fireModels + 1] = joaat(m) end

local function fireNear(ped)
    local c = GetEntityCoords(ped)
    local r = (Config.Wetness.FireRadius or 4.0) + 0.0
    if (GetNumberOfFiresInRange(c.x, c.y, c.z, r) or 0) > 0 then return true end
    for i = 1, #fireModels do
        local obj = GetClosestObjectOfType(c.x, c.y, c.z, r, fireModels[i], false, false, false)
        if obj and obj ~= 0 then return true end
    end
    return false
end

--- one wetness step of dt seconds (exposed for tests)
function Hud.WetStep(ped, dt)
    local W = Config.Wetness
    local wet = Hud.wet
    local outdoors = (GetInteriorFromEntity(ped) or 0) == 0
    local rain = tonumber(GetRainLevel()) or 0
    local raining = outdoors and rain > 0.05
    if IsPedSwimming(ped) then
        wet = math.max(wet, W.SwimSoak or 100)
    elseif IsEntityInWater(ped) then
        local lvl = math.max(0, math.min(1, tonumber(GetEntitySubmergedLevel(ped)) or 0))
        local target = lvl * 100
        if wet < target then wet = math.min(target, wet + (W.InWaterPerSecond or 20) * dt) end
    end
    if raining then
        wet = wet + (W.RainPerSecond or 0) * math.min(1, rain) * (1 - rainShield(Hud.worn)) * dt
    elseif not IsEntityInWater(ped) then
        local rate = W.DryPerSecond or 0
        local b = baseTemp()
        if b and b > (W.WarmDryFrom or 20) then rate = rate * (1 + (b - (W.WarmDryFrom or 20)) * (W.WarmDryPerDegree or 0)) end
        if not outdoors then rate = rate * (W.IndoorDryMultiplier or 1) end
        if Hud.nearFire then rate = rate * (W.FireDryMultiplier or 1) end
        wet = wet - rate * dt
    end
    Hud.wet = math.max(0, math.min(100, wet))
end

if wetOn() then
    CreateThread(function()
        local last = GetGameTimer()
        local nextFire = 0
        while true do
            Wait(Config.Wetness.CheckMs or 1000)
            local now = GetGameTimer()
            local dt = math.min(10, (now - last) / 1000)
            last = now
            if Hud.loggedIn then
                local ped = PlayerPedId()
                if now >= nextFire then
                    nextFire = now + (Config.Wetness.FireCheckMs or 3000)
                    Hud.nearFire = fireNear(ped)
                end
                Hud.WetStep(ped, dt)
                computeFelt()
            end
        end
    end)
end

-- keep the felt value in step with the world temperature (read in client/main.lua)
CreateThread(function()
    while true do
        Wait(Config.Temperature.ReadMs or 3000)
        computeFelt()
    end
end)

---------------------------------------------------------------------------
-- client exports
--   exports.MULTIhud:GetWetness()          -> 0-100
--   exports.MULTIhud:GetFeltTemperature()  -> degrees C or nil
--   exports.MULTIhud:SetWetness(value)     -> another script (a bath, a towel) sets the local wetness 0-100
---------------------------------------------------------------------------
exports('GetWetness', function() return math.floor(Hud.wet + 0.5) end)
exports('GetFeltTemperature', function() return Hud.FeltTemp() end)
exports('SetWetness', function(v)
    v = tonumber(v)
    if not v or v ~= v then return false end
    Hud.wet = math.max(0, math.min(100, v))
    computeFelt()
    return true
end)

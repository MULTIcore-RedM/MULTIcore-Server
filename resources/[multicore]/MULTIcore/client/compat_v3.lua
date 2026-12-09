-- ============================================================
-- MULTIcore :: RSG v3 compatibility (client)
-- RSG v3 (rsg-core 3.x) scripts call a few client functions and exports
-- that rsg-core 2.x did not have. This file fills them in:
--   * every export of rsg-core 3.8.1's client/api.lua that MULTIcore has
--     (exports['rsg-core']:GetPlayerData() ...)
--   * AwaitCallback, ProgressBar / ProgressCircle / CancelProgress /
--     IsProgressActive (MULTIcore's own progress bar), RegisterKey /
--     UnregisterKey, IsRagdolling / StopRagdoll / SetRagdollBlocked
--     (MULTIemotes has the ragdoll key), the client lib helpers
--     (RequestModel, Raycast, GetNearbyPeds ...), IsTextShown
--   * the RSGCore:Client:Notify event and the RSGCore:Client:OnPlayerDied
--     death hint
-- Loaded last. A name MULTIcore already has (a RSGCore.Functions entry or
-- an export) is never replaced. Names, argument shapes and results follow
-- rsg-core 3.8.1 (GPL v3); the lib helpers, progress checks and key
-- mapping code are taken from it.
-- ============================================================

local RESOURCE = GetCurrentResourceName()

-- some ped natives return 1/0 in RedM, and 0 is truthy in Lua
local function yes(v) return v == true or v == 1 end

-- is an export of that name already answered (by MULTIcore, or under rsg-core)?
local function hasExport(name)
    local found = false
    for _, res in ipairs({ RESOURCE, 'rsg-core' }) do
        TriggerEvent(('__cfx_export_%s_%s'):format(res, name), function() found = true end)
    end
    return found
end

-- export by name (also under rsg-core, shared/alias.lua); looks the function up on every call
-- so a later SetMethod or Notify override is followed
local function exportFn(name)
    if hasExport(name) or type(RSGCore.Functions[name]) ~= 'function' then return end
    exports(name, function(...) return RSGCore.Functions[name](...) end)
end

-- RSGCore.Functions entry, only when MULTIcore has none of that name
local function define(name, fn)
    if RSGCore.Functions[name] == nil then RSGCore.Functions[name] = fn end
end

-- ------------------------------------------------------------
-- lib helpers (rsg-core 3.8.1 client/lib.lua)
-- ------------------------------------------------------------
local function waitFor(check, name, timeout)
    timeout = timeout or 10000
    local start = GetGameTimer()
    while not check() do
        if GetGameTimer() - start > timeout then
            error(('[MULTIcore] failed to load "%s" after %dms'):format(tostring(name), timeout), 3)
        end
        Wait(0)
    end
end

---Load a model (hash or name). Errors after timeout. Returns the hash.
define('RequestModel', function(model, timeout)
    local hash = type(model) == 'number' and model or joaat(model)
    if HasModelLoaded(hash) then return hash end
    if not IsModelValid(hash) and not IsModelInCdimage(hash) then
        error(('[MULTIcore] invalid model "%s"'):format(tostring(model)), 2)
    end
    RequestModel(hash, false)
    waitFor(function() return HasModelLoaded(hash) end, model, timeout)
    return hash
end)

-- RequestAnimDict: MULTIcore's own (lib.requestAnimDict, same arguments and result)

define('RequestAnimSet', function(set, timeout)
    if HasAnimSetLoaded(set) then return set end
    RequestAnimSet(set)
    waitFor(function() return HasAnimSetLoaded(set) end, set, timeout)
    return set
end)

define('RequestNamedPtfxAsset', function(asset, timeout)
    local hash = type(asset) == 'number' and asset or joaat(asset)
    if HasNamedPtfxAssetLoaded(hash) then return asset end
    RequestNamedPtfxAsset(hash)
    waitFor(function() return HasNamedPtfxAssetLoaded(hash) end, asset, timeout)
    return asset
end)

---Play an animation. Loads the dict and releases it afterwards.
define('PlayAnimOnPed', function(ped, dict, name, blendIn, blendOut, duration, flag, rate, lockX, lockY, lockZ)
    RSGCore.Functions.RequestAnimDict(dict)
    TaskPlayAnim(ped, dict, name, blendIn or 8.0, blendOut or -8.0, duration or -1, flag or 0, rate or 0.0, lockX or false, lockY or false, lockZ or false)
    RemoveAnimDict(dict)
end)

define('RequestStreamedTextureDict', function(dict, timeout)
    if HasStreamedTextureDictLoaded(dict) then return dict end
    RequestStreamedTextureDict(dict, false)
    waitFor(function() return HasStreamedTextureDictLoaded(dict) end, dict, timeout)
    return dict
end)

local function rotToDirection(rot)
    local x, z = math.rad(rot.x), math.rad(rot.z)
    local c = math.abs(math.cos(x))
    return vec3(-math.sin(z) * c, math.cos(z) * c, math.sin(x))
end

---Shape-test between two points. Yields until the result is ready (call from a thread).
---@return boolean hit, number entityHit, vector3 endCoords, vector3 surfaceNormal
define('Raycast', function(from, to, flags, ignore)
    local handle = StartShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, flags or 511, PlayerPedId(), ignore or 4)
    while true do
        local status, hit, endCoords, normal, entity = GetShapeTestResult(handle)
        if status ~= 1 then
            hit = hit == true or hit == 1
            return hit, entity or 0, hit and endCoords or to, normal
        end
        Wait(0)
    end
end)

---Raycast from the gameplay camera forward (distance default 10.0).
define('RaycastCamera', function(flags, ignore, distance)
    local from = GetGameplayCamCoord()
    local to = from + rotToDirection(GetGameplayCamRot(2)) * (distance or 10.0)
    return RSGCore.Functions.Raycast(from, to, flags, ignore)
end)

local function nearby(pool, key, coords, maxDistance, filter)
    local out, n = {}, 0
    local list = GetGamePool(pool)
    for i = 1, #list do
        local e = list[i]
        if not filter or filter(e) then
            local c = GetEntityCoords(e)
            local d = #(coords - c)
            if d <= maxDistance then
                n = n + 1
                out[n] = { [key] = e, coords = c, distance = d }
            end
        end
    end
    return out
end

---Non-player peds within maxDistance: { { ped, coords, distance } }
define('GetNearbyPeds', function(coords, maxDistance)
    return nearby('CPed', 'ped', coords, maxDistance or 2.0, function(e) return not IsPedAPlayer(e) end)
end)

---Vehicles (wagons, carts, boats) within maxDistance. includePlayerVehicle defaults to false.
define('GetNearbyVehicles', function(coords, maxDistance, includePlayerVehicle)
    local own
    if not includePlayerVehicle then
        local veh = GetVehiclePedIsIn(PlayerPedId(), false)
        if veh and veh ~= 0 then own = veh end
    end
    return nearby('CVehicle', 'vehicle', coords, maxDistance or 2.0, own and function(e) return e ~= own end or nil)
end)

---Objects within maxDistance: { { object, coords, distance } }
define('GetNearbyObjects', function(coords, maxDistance)
    return nearby('CObject', 'object', coords, maxDistance or 2.0)
end)

-- ------------------------------------------------------------
-- AwaitCallback(name, timeout?, ...) -> the server's answer, nothing on timeout
-- timeout defaults to 10000 ms; false / 0 waits forever. Call it from a thread.
-- ------------------------------------------------------------
define('AwaitCallback', function(name, timeout, ...)
    local p = promise.new()
    local done = false
    RSGCore.Functions.TriggerCallback(name, function(...)
        if done then return end
        done = true
        p:resolve(table.pack(...))
    end, ...)

    timeout = timeout == nil and 10000 or timeout
    if timeout and timeout > 0 then
        SetTimeout(timeout, function()
            if done then return end
            done = true
            print(('^3[MULTIcore] callback "%s" timed out after %dms^7'):format(tostring(name), timeout))
            p:resolve(table.pack())
        end)
    end

    local result = Citizen.Await(p)
    return table.unpack(result, 1, result.n)
end)

-- ------------------------------------------------------------
-- progress bar / circle, RSG v3 shape:
--   RSGCore.Functions.ProgressBar({ duration, label, position?, useWhileDead?, allowRagdoll?,
--       allowSwimming?, allowCuffed?, allowFalling?, allowMounted?, canCancel?,
--       anim = { dict, clip, flag? ... } | { scenario }, prop = { model, bone?, pos?, rot? } | { {...}, {...} },
--       disable = { move?, sprint?, mount?, combat?, mouse? } })
--   -> true when finished, false when cancelled or interrupted. Call it from a thread.
-- Drawn by MULTIcore's progress bar (lib.progressBar, client/multi/ui.lua), which plays the
-- animation; the props, control locks and interruptions are handled here as rsg-core 3.8.1 does.
-- ------------------------------------------------------------
local progressCfg = RSGConfig.Progress or {}
local CANCEL_KEY = progressCfg.CancelKey or 0x8CC9CD42 -- X

-- control hashes (rsg-core 3.8.1 client/progress.lua)
local DISABLE = {
    move   = { 0x4D8FB4C1, 0xFDA83190, 0xD9D0E1C0, 0x06052D11, 0xDB096B85, 0xDE794E3E }, -- MOVE_LR, MOVE_UD, JUMP, DIVE, DUCK, COVER
    sprint = { 0x8FFC75D6 },                                                          -- SPRINT
    mount  = { 0x126796EB, 0x3BBDEFEF, 0x5AA007D7, 0x5B9FD4E2, 0x6E1F639B, 0xFEFAB9B4 }, -- HORSE_MOVE_LR/UD, HORSE_SPRINT, VEH_ACCELERATE/BRAKE, VEH_EXIT
    combat = { 0x07CE1E61, 0xF84FA74F, 0xB2F377E8, 0x60C81CDE, 0xE30CD707, 0xFD0F0C2C, 0xCC1075A7, 0xAC4BD4F1 }, -- ATTACK, AIM, MELEE, HORSE_ATTACK, RELOAD, NEXT/PREV_WEAPON, WHEEL
    mouse  = { 0xA987235F, 0xD2047988 },                                              -- LOOK_LR, LOOK_UD
}

local progressRun = nil -- { cancelled = bool, running = bool } while a v3 progress bar runs

-- props: a numeric bone is a bone index, a string bone a bone name (as rsg-core 3.8.1 does)
local function spawnProps(ped, prop)
    local list, ents = {}, {}
    if type(prop) ~= 'table' then return ents end
    if prop.model then list = { prop } else list = prop end
    local coords = GetEntityCoords(ped)
    for _, p in ipairs(list) do
        if type(p) == 'table' and p.model then
            local ok, hash = pcall(RSGCore.Functions.RequestModel, p.model)
            if ok then
                local obj = CreateObject(hash, coords.x, coords.y, coords.z, true, true, false)
                SetModelAsNoLongerNeeded(hash)
                local bone = type(p.bone) == 'string' and GetEntityBoneIndexByName(ped, p.bone) or (p.bone or GetEntityBoneIndexByName(ped, 'SKEL_R_Hand'))
                local pos, rot = p.pos or vec3(0, 0, 0), p.rot or vec3(0, 0, 0)
                AttachEntityToEntity(obj, ped, bone, pos.x, pos.y, pos.z, rot.x, rot.y, rot.z, true, true, false, true, p.rotOrder or 1, true)
                ents[#ents + 1] = obj
            end
        end
    end
    return ents
end

local N_IS_PED_CUFFED = 0x74E559B3BC910685  -- IS_PED_CUFFED
local N_IS_PED_HOGTIED = 0x3AA24CCC0D451379 -- IS_PED_HOGTIED

local function interrupted(ped, data)
    if not data.useWhileDead and yes(IsEntityDead(ped)) then return true end
    if not data.allowRagdoll and yes(IsPedRagdoll(ped)) then return true end
    if not data.allowSwimming and yes(IsPedSwimming(ped)) then return true end
    if not data.allowFalling and yes(IsPedFalling(ped)) then return true end
    if not data.allowCuffed and (yes(Citizen.InvokeNative(N_IS_PED_CUFFED, ped, Citizen.ResultAsInteger()))
        or yes(Citizen.InvokeNative(N_IS_PED_HOGTIED, ped, Citizen.ResultAsInteger()))) then
        return true
    end
    return false
end

local function libProgressActive()
    local ok, on = pcall(lib.progressActive)
    return ok and on == true
end

local function libCancelProgress()
    if libProgressActive() then pcall(lib.cancelProgress) end
end

local function runProgress(kind, data)
    if progressRun or libProgressActive() then return false end
    if type(data) ~= 'table' or type(data.duration) ~= 'number' or data.duration <= 0 then return false end

    local ped = PlayerPedId()
    if interrupted(ped, data) then return false end
    if data.allowMounted == false and yes(IsPedOnMount(ped)) then return false end

    local invoker = GetInvokingResource()
    local run = { cancelled = false, running = true }
    progressRun = run

    local controls = {}
    for key, on in pairs(type(data.disable) == 'table' and data.disable or {}) do
        if on and DISABLE[key] then
            for _, c in ipairs(DISABLE[key]) do controls[#controls + 1] = c end
        end
    end

    local props = spawnProps(ped, data.prop)

    -- control locks, cancel key and interruption checks while the bar runs
    CreateThread(function()
        local nextCheck = 0
        while run.running do
            for i = 1, #controls do DisableControlAction(0, controls[i], true) end
            local stop = run.cancelled
            if not stop and data.canCancel and (IsControlJustPressed(0, CANCEL_KEY) or IsDisabledControlJustPressed(0, CANCEL_KEY)) then
                stop = true
            end
            local now = GetGameTimer()
            if not stop and now >= nextCheck then -- state checks every 100 ms
                nextCheck = now + 100
                stop = interrupted(PlayerPedId(), data) or (invoker ~= nil and GetResourceState(invoker) ~= 'started')
            end
            if stop then
                run.cancelled = true
                libCancelProgress()
            end
            Wait(0)
        end
    end)

    local show = kind == 'circle' and lib.progressCircle or lib.progressBar
    local ok, done = pcall(show, {
        duration = data.duration,
        label = data.label,
        position = data.position,
        useWhileDead = data.useWhileDead,
        allowRagdoll = data.allowRagdoll,
        allowSwimming = data.allowSwimming,
        allowCuffed = data.allowCuffed,
        allowFalling = data.allowFalling,
        canCancel = data.canCancel,
        anim = data.anim,
    })
    if not ok then print(('^1[MULTIcore] progress error: %s^7'):format(tostring(done))) end

    run.running = false
    for _, obj in ipairs(props) do
        if DoesEntityExist(obj) then DetachEntity(obj, true, true) DeleteEntity(obj) end
    end
    progressRun = nil
    return ok and done == true and not run.cancelled
end

define('ProgressBar', function(data) return runProgress('bar', data) end)
define('ProgressCircle', function(data) return runProgress('circle', data) end)
define('IsProgressActive', function() return progressRun ~= nil or libProgressActive() end)
define('CancelProgress', function()
    if progressRun then progressRun.cancelled = true end
    libCancelProgress()
end)

RegisterNetEvent('rsg-core:client:CancelProgress', function() RSGCore.Functions.CancelProgress() end)

-- ------------------------------------------------------------
-- RegisterKey(name, description, defaultKey, onPress?, onRelease?, opts?) -> ok
-- A rebindable key (RegisterKeyMapping + a +name / -name command pair), rsg-core 3.8.1 client/keys.lua.
-- opts = { mapper?, requireLogin? (default true), allowWhileNui?, canTrigger? }
-- UnregisterKey(name): the key does nothing any more (the mapping stays until the next restart).
-- ------------------------------------------------------------
local keys = {}       -- [name] = { press, release, owner, opts, down }
local registered = {} -- [name] = true once the command pair and mapping exist (they can't be removed)

local function canTrigger(entry)
    local opts = entry.opts
    if opts.requireLogin ~= false and not LocalPlayer.state.isLoggedIn then return false end
    if not opts.allowWhileNui and IsNuiFocused() then return false end
    if opts.canTrigger then
        local ok, result = pcall(opts.canTrigger)
        if not ok or not result then return false end
    end
    return true
end

local function callKey(fn, name)
    if not fn then return end
    local ok, err = pcall(fn)
    if not ok then print(('^1[MULTIcore] key "%s" handler error: %s^7'):format(name, tostring(err))) end
end

define('RegisterKey', function(name, description, defaultKey, onPress, onRelease, opts)
    if type(name) ~= 'string' or name == '' or type(defaultKey) ~= 'string' then
        print('^1[MULTIcore] RegisterKey needs a name and a default key^7')
        return false
    end

    -- handlers from a stopped resource are dropped (onResourceStop), so a restart can register again
    keys[name] = {
        press = onPress,
        release = onRelease,
        owner = GetInvokingResource(),
        opts = type(opts) == 'table' and opts or {},
        down = false,
    }

    if registered[name] then return true end
    registered[name] = true

    RegisterCommand('+' .. name, function()
        local entry = keys[name]
        if not entry or not canTrigger(entry) then return end
        entry.down = true
        callKey(entry.press, name)
    end, false)

    RegisterCommand('-' .. name, function()
        local entry = keys[name]
        if not entry or not entry.down then return end
        entry.down = false
        callKey(entry.release, name)
    end, false)

    RegisterKeyMapping('+' .. name, description or name, (type(opts) == 'table' and opts.mapper) or 'keyboard', defaultKey)
    return true
end)

define('UnregisterKey', function(name)
    keys[name] = nil
end)

-- ------------------------------------------------------------
-- ragdoll: MULTIemotes has the ragdoll key (RSGConfig.Ragdoll stays off)
--   IsRagdolling()          -> true while MULTIemotes holds the player down
--   StopRagdoll()           -> nothing to stop here: MULTIemotes lets the player up with its key
--   SetRagdollBlocked(on)   -> remembered per resource; MULTIemotes has no block switch, so it changes nothing yet
-- ------------------------------------------------------------
local ragdollBlockers = {} -- [resource] = true while that resource asks for no ragdoll

define('IsRagdolling', function()
    if GetResourceState('MULTIemotes') ~= 'started' then return false end
    local ok, down = pcall(function() return exports.MULTIemotes:IsRagdolled() end)
    return ok and down == true
end)

define('StopRagdoll', function() end)

define('SetRagdollBlocked', function(state)
    local resource = GetInvokingResource() or RESOURCE
    ragdollBlockers[resource] = state and true or nil
end)

-- ------------------------------------------------------------
-- IsTextShown() -> true while the DrawText prompt is on screen
-- ------------------------------------------------------------
define('IsTextShown', function()
    local ok, open = pcall(lib.isTextUIOpen)
    return ok and open == true
end)

-- ------------------------------------------------------------
-- RSGCore:Client:Notify (server: TriggerClientEvent('RSGCore:Client:Notify', src,
-- { title, description, type, duration, icon })) -> MULTIcore's notifications
-- ------------------------------------------------------------
RegisterNetEvent('RSGCore:Client:Notify', function(...)
    RSGCore.Functions.Notify(...)
end)

-- ------------------------------------------------------------
-- death: RSGCore:Client:OnPlayerDied (killerServerId|nil, weaponHash), a local hint only.
-- Raised from MULTIcore's own death check (client/vorp/core.lua); the server side
-- (RSGCore:Server:OnPlayerDeath / OnPlayerKilled) is in server/compat_v3.lua.
-- ------------------------------------------------------------
local deathCfg = RSGConfig.Death or {}
local N_SOURCE_OF_DEATH = 0x93C8B64DEB84728C -- GET_PED_SOURCE_OF_DEATH

if deathCfg.Enabled then
    AddEventHandler('vorp_core:Client:OnPlayerDeath', function(killerId, cause)
        killerId = tonumber(killerId)
        TriggerEvent('RSGCore:Client:OnPlayerDied', (killerId and killerId > 0) and killerId or nil, cause)
    end)

    -- the server asks the (claimed) killer's client whether it really killed victimServerId
    RSGCore.Functions.CreateClientCallback('RSGCore:Client:ConfirmKill', function(cb, victimServerId)
        local player = GetPlayerFromServerId(tonumber(victimServerId) or -1)
        if not player or player < 0 then return cb(false) end
        local victimPed = GetPlayerPed(player)
        if not victimPed or victimPed == 0 or not yes(IsEntityDead(victimPed)) then return cb(false) end
        cb(Citizen.InvokeNative(N_SOURCE_OF_DEATH, victimPed, Citizen.ResultAsInteger()) == PlayerPedId())
    end)
end

-- ------------------------------------------------------------
-- exports: rsg-core 3.8.1 client/api.lua, lib.lua, progress.lua and drawtext.lua names
-- (served under rsg-core too). A name MULTIcore already exports is left as it is.
-- ------------------------------------------------------------
for _, name in ipairs({
    -- client/api.lua
    'GetPlayerData', 'HasItem', 'GetCoords', 'GetClosestPlayer', 'GetClosestPed', 'GetClosestVehicle',
    'GetClosestObject', 'GetPlayersFromCoords', 'PlayAnim', 'LookAtEntity', 'SpawnVehicle', 'DeleteVehicle',
    'GetGroundZCoord', 'GetCardinalDirection', 'GetCurrentTime',
    'TriggerCallback', 'AwaitCallback', 'CreateClientCallback',
    'RegisterKey', 'UnregisterKey',
    'IsRagdolling', 'StopRagdoll', 'SetRagdollBlocked',
    -- client/lib.lua
    'RequestModel', 'RequestAnimDict', 'RequestAnimSet', 'RequestNamedPtfxAsset', 'RequestStreamedTextureDict',
    'Raycast', 'RaycastCamera', 'GetNearbyPeds', 'GetNearbyVehicles', 'GetNearbyObjects',
    -- client/progress.lua
    'ProgressBar', 'ProgressCircle', 'IsProgressActive', 'CancelProgress',
    -- client/drawtext.lua
    'IsTextShown',
}) do
    exportFn(name)
end

AddEventHandler('onResourceStop', function(resource)
    for name, entry in pairs(keys) do
        if entry.owner == resource then keys[name] = nil end
    end
    ragdollBlockers[resource] = nil
end)

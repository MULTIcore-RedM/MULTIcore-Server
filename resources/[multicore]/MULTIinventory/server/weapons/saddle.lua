-- ============================================================
-- MULTIinventory :: server/weapons/saddle.lua
--
-- Guns on the horse (Config.Weapons.saddle). A long gun (rifle, repeater, shotgun, sniper, bow) can go
-- on the player's OWN horse and come back. The gun itself moves between the player's grid and the
-- horse's saddle container (Weapons.moveTo: same row, serial, parts, condition, magazine), so nothing is
-- created or deleted and nothing can be doubled. The server decides every move:
--   * the horse script (the "saddle provider") says which container belongs to the horse, how many guns
--     it holds and whether the horse is the player's own one within reach;
--   * this file checks the player is loaded, owns the gun, the gun fits a saddle, the horse entity is
--     within Config.Weapons.saddle.distance of the player's ped, and the saddle has room.
-- The client (client/saddle.lua) hands the horse's guns to the game's own horse inventory (weapon wheel)
-- and reports a wheel pick / a native put-away; the prompt at the horse's side is the fallback.
--
-- Exports:
--   RegisterSaddleProvider(exportName)        the calling resource answers exports[res][exportName](src, netId, purpose)
--        purpose 'use' (player at the horse) | 'show' (ownership only) -> { ok = true, container, slots, fitted, name }
--        or { ok = false, why = 'text for the player' }
--   SaddleStow(src, netId, weaponId) -> true (queued; the result reaches the player as a notice)
--   SaddleDraw(src, netId, weaponId, opts) -> true (queued) opts = { equip = true, draw = true }
--   RefreshSaddle(src, netId, containerId)   republish the horse's state bag (horse spawned / changed elsewhere)
--   IsSaddleGun(name) -> bool
-- State bag on the horse entity: multiSaddle = { owner = serverId, guns = { { id, name } } }
-- Server event (local): MULTIinventory:saddleChanged (src, netId, containerId)
-- Client events: MULTIinventory:saddle:cl:stowed (netId, { id, name }) / :drawn (netId, { id, name }) /
--   :denied (weaponName, why)
-- Actions (MULTIinventory:sv:action): saddleStow { netId, weaponId, how } / saddleDraw { netId, weaponId, how }
-- Written fresh for MULTIinventory. GPL v3.
-- ============================================================

Saddle = Saddle or {}
local S = Saddle

local function cfg() return (Config.Weapons or {}).saddle or {} end
local function on() return cfg().enabled ~= false end

local MSG = {
    saddle_off        = 'Guns on the horse are switched off.',
    saddle_no_horse   = 'Your horse has to be right here for that.',
    saddle_not_long   = 'Only rifles, repeaters, shotguns and bows go on the saddle.',
    saddle_no_weapon  = 'You are not carrying that gun.',
    saddle_not_there  = 'That gun is not on your saddle.',
    saddle_full       = 'There is no more room on the saddle.',
    saddle_no_holster = 'Your horse has no saddle holster.',
    saddle_busy       = 'One thing at a time.',
    saddle_stowed     = '%s goes on the saddle.',
    saddle_taken      = 'You take %s from the saddle.',
    saddle_no_room    = 'You cannot carry another weapon.',
    saddle_failed     = 'It will not move. Try again.',
}
local function msg(key, ...)
    local s = L and L(key) or key
    if s == key then s = MSG[key] or key end
    if select('#', ...) > 0 then s = s:format(...) end
    return s
end

-- ------------------------------------------------------------
-- provider (the horse script)
-- ------------------------------------------------------------
local provider = nil   -- { res, export }

function S.setProvider(res, exportName)
    if type(res) ~= 'string' or type(exportName) ~= 'string' or exportName == '' then return false end
    provider = { res = res, export = exportName }
    return true
end

function S.hasProvider()
    return provider ~= nil and GetResourceState(provider.res) == 'started'
end

AddEventHandler('onResourceStop', function(res)
    if provider and provider.res == res then provider = nil end
end)

---Ask the horse script about src's horse netId. -> info table | nil, why
function S.ask(src, netId, purpose)
    if not S.hasProvider() then return nil, msg('saddle_no_horse') end
    local ok, res = pcall(function()
        local ex = exports[provider.res]
        return ex[provider.export](ex, src, netId, purpose or 'use')
    end)
    if not ok then
        if Config.Debug then print(('^3[MULTIinventory] saddle provider %s failed: %s^7'):format(provider.res, tostring(res))) end
        return nil, msg('saddle_no_horse')
    end
    if type(res) ~= 'table' or res.ok ~= true or type(res.container) ~= 'string' or res.container == '' then
        return nil, (type(res) == 'table' and type(res.why) == 'string') and res.why or msg('saddle_no_horse')
    end
    return res
end

-- ------------------------------------------------------------
-- checks
-- ------------------------------------------------------------
---Does this weapon go on a saddle? Long arms + bows per Config.Weapons.saddle.groups; sidearms never.
function S.isSaddleGun(def)
    if type(def) == 'string' then def = WeaponDefs.get(def) end
    if not def or WeaponDefs.isHandgun(def) then return false end
    local groups = cfg().groups or { rifle = true, repeater = true, sniper = true, shotgun = true, bow = true }
    return groups[def.group] == true
end

---The horse entity when it is within reach of src's ped (server coordinates). nil otherwise.
function S.horseNear(src, netId, reach)
    netId = tonumber(netId)
    if not netId then return nil end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return nil end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return nil end
    local a, b = GetEntityCoords(ped), GetEntityCoords(ent)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    if math.sqrt(dx * dx + dy * dy + dz * dz) > (reach or 3.5) then return nil end
    return ent
end

local function gunsIn(cid)
    local out = {}
    for _, r in ipairs(Weapons.recordsIn(cid)) do out[#out + 1] = { id = r.id, name = r.name } end
    return out
end
S.gunsIn = gunsIn

---Republish the horse's state bag (who owns it, which guns are on it).
function S.publish(src, netId, cid)
    local ent = NetworkGetEntityFromNetworkId(tonumber(netId) or 0)
    if not ent or ent == 0 or not DoesEntityExist(ent) or type(cid) ~= 'string' then return false end
    local guns = gunsIn(cid)
    pcall(function() Entity(ent).state:set('multiSaddle', { owner = tonumber(src), guns = guns }, true) end)
    return true
end

local busy = {}
AddEventHandler('playerDropped', function() busy[source] = nil end)

local function fail(src, key, ...)
    Sync.notify(src, msg(key, ...), 'error')
    return false, key
end

local function changed(src, netId, cid)
    S.publish(src, netId, cid)
    TriggerEvent('MULTIinventory:saddleChanged', src, tonumber(netId), cid)
end

-- ------------------------------------------------------------
-- put a gun on the saddle
-- ------------------------------------------------------------
---src's gun weaponId goes on the horse netId. how = 'prompt' | 'native' | 'menu'. May yield (waits for the
---gun's final ammo report when it was on the ped). -> ok, err
function S.stow(src, netId, weaponId, how)
    src = tonumber(src)
    if not on() then return fail(src, 'saddle_off') end
    if not State.get(src) then return false, 'player_not_loaded' end
    if busy[src] then return fail(src, 'saddle_busy') end
    netId = tonumber(netId)
    if not S.horseNear(src, netId, (cfg().distance or 3.5) + 1.0) then return fail(src, 'saddle_no_horse') end
    local r = Weapons.ownedBy(src, weaponId)
    if not r then return fail(src, 'saddle_no_weapon') end
    if not S.isSaddleGun(r.name) then return fail(src, 'saddle_not_long') end
    local h, why = S.ask(src, netId, 'use')
    if not h then Sync.notify(src, why, 'error') return false, 'provider' end
    if h.fitted == false then return fail(src, 'saddle_no_holster') end
    local cap = math.max(1, math.floor(tonumber(h.slots) or tonumber(cfg().slots) or 2))
    if #Weapons.recordsIn(h.container) >= cap then return fail(src, 'saddle_full') end
    busy[src] = true
    local ok, a, b = pcall(function()
        local wasOn = r.equipped ~= nil
        if wasOn then
            Weapons.holster(src, r.id)
            -- wait for its final report (the magazine goes back into the row) - at most ~2 s
            local s = Weapons._sessions[src]
            for _ = 1, 40 do
                if not (s and s.onPed[r.id]) then break end
                Wait(50)
            end
            if s then s.onPed[r.id] = nil end
        end
        -- still this player's gun after the wait?
        if Weapons.ownedBy(src, r.id) ~= r then return false, 'saddle_no_weapon' end
        if #Weapons.recordsIn(h.container) >= cap then return false, 'saddle_full' end
        local okM, err = Weapons.moveTo(r.id, h.container, { src = src, reason = 'saddle' })
        if not okM then
            if wasOn then Weapons.equip(src, r.id) end
            return false, err == 'slots' and 'saddle_full' or 'saddle_failed'
        end
        return true
    end)
    busy[src] = nil
    if not ok then
        print(('^1[MULTIinventory] saddle stow failed: %s^7'):format(tostring(a)))
        return fail(src, 'saddle_failed')
    end
    if not a then return fail(src, b or 'saddle_failed') end
    InvLog.write('weapon_saddle', { actorSrc = src, from = 'player', to = h.container, item = r.name, count = 1,
                                    data = { weaponId = r.id, serial = r.serial, how = how, horse = netId } })
    Sync.notify(src, msg('saddle_stowed', Weapons.displayLabel(r)), 'success')
    TriggerClientEvent('MULTIinventory:saddle:cl:stowed', src, netId, { id = r.id, name = r.name })
    changed(src, netId, h.container)
    return true
end

-- ------------------------------------------------------------
-- take a gun from the saddle
-- ------------------------------------------------------------
---The gun weaponId on src's horse netId comes back to src. opts = { equip = true, draw = true }. -> ok, err
function S.draw(src, netId, weaponId, opts)
    src = tonumber(src)
    opts = opts or {}
    local name
    do local r0 = Weapons.get(weaponId); name = r0 and r0.name end
    local function deny(key, ...)
        TriggerClientEvent('MULTIinventory:saddle:cl:denied', src, name, key)
        return fail(src, key, ...)
    end
    if not on() then return deny('saddle_off') end
    if not State.get(src) then return false, 'player_not_loaded' end
    if busy[src] then return deny('saddle_busy') end
    netId = tonumber(netId)
    if not S.horseNear(src, netId, (cfg().distance or 3.5) + 1.0) then return deny('saddle_no_horse') end
    local h, why = S.ask(src, netId, 'use')
    if not h then
        TriggerClientEvent('MULTIinventory:saddle:cl:denied', src, name, 'provider')
        Sync.notify(src, why, 'error')
        return false, 'provider'
    end
    local r = Weapons.get(weaponId)
    if not r or r.container ~= h.container then return deny('saddle_not_there') end
    busy[src] = true
    local ok, a, b = pcall(function()
        local okM, err = Weapons.moveTo(r.id, src, { src = src, reason = 'saddle' })
        if not okM then return false, (err == 'weapon_limit' or err == 'slots' or err == 'weight') and 'saddle_no_room' or 'saddle_failed' end
        if opts.equip ~= false then Weapons.equip(src, r.id, { draw = opts.draw ~= false }) end
        return true
    end)
    busy[src] = nil
    if not ok then
        print(('^1[MULTIinventory] saddle draw failed: %s^7'):format(tostring(a)))
        return deny('saddle_failed')
    end
    if not a then return deny(b or 'saddle_failed') end
    InvLog.write('weapon_saddle', { actorSrc = src, from = h.container, to = 'player', item = r.name, count = 1,
                                    data = { weaponId = r.id, serial = r.serial, how = opts.how, horse = netId } })
    Sync.notify(src, msg('saddle_taken', Weapons.displayLabel(r)), 'success')
    TriggerClientEvent('MULTIinventory:saddle:cl:drawn', src, netId, { id = r.id, name = r.name })
    changed(src, netId, h.container)
    return true
end

-- ------------------------------------------------------------
-- wiring
-- ------------------------------------------------------------
Config.Log = Config.Log or {}
Config.Log.actions = Config.Log.actions or {}
Config.Log.actions.weapon_saddle = true

Actions.register('saddleStow', function(src, d)
    return S.stow(src, d.netId, d.weaponId, d.how == 'native' and 'native' or 'prompt')
end)
Actions.register('saddleDraw', function(src, d)
    return S.draw(src, d.netId, d.weaponId, { equip = true, draw = true, how = d.how == 'native' and 'native' or 'prompt' })
end)

exports('RegisterSaddleProvider', function(exportName)
    return S.setProvider(GetInvokingResource(), exportName)
end)
exports('SaddleStow', function(src, netId, weaponId)
    CreateThread(function() S.stow(src, netId, weaponId, 'menu') end)
    return true
end)
exports('SaddleDraw', function(src, netId, weaponId, opts)
    opts = type(opts) == 'table' and opts or {}
    CreateThread(function() S.draw(src, netId, weaponId, { equip = opts.equip ~= false, draw = opts.draw == true, how = 'menu' }) end)
    return true
end)
exports('RefreshSaddle', function(src, netId, containerId)
    if not on() then return false end
    Weapons.ensureLoaded()
    return S.publish(src, netId, containerId)
end)
exports('IsSaddleGun', function(name) return S.isSaddleGun(name) end)

---How many guns are on a horse's saddle container.
exports('SaddleGunCount', function(containerId)
    if type(containerId) ~= 'string' or not Weapons.ensureLoaded() then return 0 end
    return #Weapons.recordsIn(containerId)
end)

---Every gun on a horse's saddle container goes back to the player (the horse is sold, dies or is given up).
----> moved, left (guns that did not fit stay on the container)
exports('SaddleEmptyTo', function(src, containerId)
    src = tonumber(src)
    if not src or type(containerId) ~= 'string' or not State.get(src) or not Weapons.ensureLoaded() then return 0, 0 end
    local moved, left = 0, 0
    for _, r in ipairs(Weapons.recordsIn(containerId)) do
        local ok = Weapons.moveTo(r.id, src, { src = src, reason = 'saddle' })
        if ok then
            moved = moved + 1
            InvLog.write('weapon_saddle', { actorSrc = src, from = containerId, to = 'player', item = r.name, count = 1,
                                            data = { weaponId = r.id, serial = r.serial, how = 'emptied' } })
        else
            left = left + 1
        end
    end
    return moved, left
end)

-- ============================================================
-- MULTIinventory :: client/saddle.lua
--
-- Guns on the horse (Config.Weapons.saddle), the client half. The server (server/weapons/saddle.lua)
-- owns every move; this file only
--   1) hands the guns on your own horse (state bag multiSaddle on the horse) to the game's own horse
--      inventory, so the weapon wheel near the horse can list them, and shows them on the horse;
--   2) notices a saddle gun picked from the wheel / drawn by the game and asks the server to move it
--      back to you (the server equips + draws it; a refusal takes it off the ped again);
--   3) notices a long gun the game itself put back on the horse and asks the server to move it there;
--   4) offers the fallback prompt at the horse's side: "Put gun on saddle" / "Take gun from saddle".
--
-- Natives (hash + signature checked in the RDR3 native list):
--   _SEND_WEAPON_TO_INVENTORY 0xE9BD19F8121ADE3E (ped, weaponHash)
--       native notes: sends the weapon to the horse holster, reachable on the weapon wheel (not drawn on the horse)
--   _ATTACH_WEAPON_TO_HORSE_HOLSTER 0x14FF0C2545527F9B (horse, weaponHash, ownerPed)
--       native notes: shows it on the horse; pair it with 0xE9BD19F8121ADE3E first
--   _GET_WEAPON_FROM_HORSE_HOLSTER 0xAFFD0CCF31F469B8 (horse) -> Hash (first holster slot, 0 = empty)
--   _HUD_GET_INVENTORY_WHEEL_CURRENTLY_HIGHLIGHTED 0x9C409BBC492CB5B1 () -> Hash (while the wheel is open)
--   _GET_SADDLE_HORSE_FOR_PLAYER 0xB48050D326E9A2F3 (player) -> Ped
--   _SET_PED_AS_SADDLE_HORSE_FOR_PLAYER 0xD2CB0FB0FDCB473D (player, mount)
--   _SET_PLAYER_OWNS_MOUNT 0xE6D4E435B56D5BD0 (player, mount)
--       the wheel only reaches saddle guns on an *owned* mount (0x23BF601A42F329A0 _CAN_PED_ACCESS_MOUNT_WEAPONS);
--       a horse script that lets two players ride may not set it, so it is set here while you are near your horse
--   INPUT_OPEN_WHEEL_MENU 0xAC4BD4F1 (control)
-- How the game's horse side of the wheel behaves in multiplayer is UNVERIFIED: the prompt always works.
-- ============================================================

local C = (Config.Weapons or {}).saddle or {}
if C.enabled == false then return end

local N <const> = {
    SendToInventory   = 0xE9BD19F8121ADE3E,
    AttachToHolster   = 0x14FF0C2545527F9B,
    HolsterWeapon     = 0xAFFD0CCF31F469B8,
    WheelHighlighted  = 0x9C409BBC492CB5B1,
    GetSaddleHorse    = 0xB48050D326E9A2F3,
    SetSaddleHorse    = 0xD2CB0FB0FDCB473D,
    SetOwnsMount      = 0xE6D4E435B56D5BD0,
    CanAccessMountWeapons = 0x23BF601A42F329A0,
}
local OPEN_WHEEL <const> = 0xAC4BD4F1
local WN = WeaponNatives
local UNARMED = GetHashKey('WEAPON_UNARMED')
local RES = GetCurrentResourceName()

local native = {}      -- [horseEnt] = { [weaponId] = hash }  guns handed to the game's horse inventory
local backoff = {}     -- [weaponId] = game time before which the gun is not handed again / not re-asked
local pending = {}     -- [weaponId] = true while a request is on its way
local horse = nil      -- nearest own saddle horse: { ent, netId, guns = { { id, name, hash } }, dist }

local function inv(...) return pcall(Citizen.InvokeNative, ...) end
local function now() return GetGameTimer() end

local function isSaddleGun(name)
    local def = WeaponDefs and WeaponDefs.get(name)
    if not def or WeaponDefs.isHandgun(def) then return false end
    local g = C.groups or { rifle = true, repeater = true, sniper = true, shotgun = true, bow = true }
    return g[def.group] == true
end

---Weapons on the body: { [hash] = { id, name } } (client/weapons.lua export).
local function equipped()
    local out = {}
    local ok, list = pcall(function() return exports[RES]:GetEquippedWeapons() end)
    if ok and type(list) == 'table' then
        for _, w in ipairs(list) do if w.name then out[GetHashKey(w.name)] = w end end
    end
    return out
end

local function currentHash(p)
    local _, cur = Citizen.InvokeNative(WN.GetCurrentPedWeapon, p, Citizen.PointerValueInt(), true, 0, true)
    return cur
end

local function slotAttach(name)
    local def = WeaponDefs.get(name)
    local slots = (Config.Weapons or {}).slots or {}
    local s = def and def.group == 'bow' and slots.bow or slots.back
    return (s and s.attach) or 9
end

-- ------------------------------------------------------------
-- the game's horse inventory
-- ------------------------------------------------------------
local function wantAttach(ent)
    local a = C.nativeAttach
    if a == 'auto' then
        local ok, other = pcall(function() return Entity(ent).state.ringoHolster end)
        return not (ok and other)   -- another script draws the guns for everyone: no second model
    end
    return a == true
end

local function handNative(ent, gun)
    local p = PlayerPedId()
    if C.setSaddleHorse ~= false then
        local okG, cur = inv(N.GetSaddleHorse, PlayerId(), Citizen.ResultAsInteger())
        if not okG or cur ~= ent then inv(N.SetSaddleHorse, PlayerId(), ent) end
    end
    -- the gun goes to the ped first (holstered, no rounds: the ped's ammo pool is the gunbelt), then to the horse
    inv(WN.GiveWeaponToPed, p, gun.hash, 0, false, true, slotAttach(gun.name), false, 0.5, 1.0, GetHashKey('ADD_REASON_DEFAULT'), true, 0.0, false)
    inv(N.SendToInventory, p, gun.hash)
    if wantAttach(ent) then inv(N.AttachToHolster, ent, gun.hash, p) end
    native[ent] = native[ent] or {}
    native[ent][gun.id] = gun.hash
end

---Take a gun handed to the game back out of the ped's inventory (it left the horse some other way).
local function dropNative(hash, eq)
    if eq[hash] then return end   -- a gun of that model is on the body: leave the ped alone
    local p = PlayerPedId()
    if currentHash(p) == hash then inv(WN.SetCurrentPedWeapon, p, UNARMED, true, 0, false, false) end
    inv(WN.RemoveWeaponFromPed, p, hash, true, GetHashKey('REMOVE_REASON_DEFAULT'))
end

local function forgetHorse(ent, eq)
    for _, h in pairs(native[ent] or {}) do dropNative(h, eq) end
    native[ent] = nil
end

-- ------------------------------------------------------------
-- finding your own saddle horse (state bag multiSaddle, published by the server)
-- ------------------------------------------------------------
local function saddleState(ent) return Entity(ent).state.multiSaddle end
local function isHorse(ent)
    local r = IsThisModelAHorse(GetEntityModel(ent))
    return r == true or r == 1
end

-- The whole ped pool is only walked every few seconds, and only horses are looked at; in
-- between, only the horses found last time are checked again (a town has 100+ peds).
local FULL_SCAN_MS = 3000
local known, lastFull = {}, 0

local function scan()
    local me = GetPlayerServerId(PlayerId())
    local p = PlayerPedId()
    local pc = GetEntityCoords(p)
    local best, bestD
    local seen = {}
    local list
    local t = now()
    if t - lastFull >= FULL_SCAN_MS then
        lastFull = t
        list = {}
        for _, ent in ipairs(GetGamePool('CPed')) do
            if ent ~= p and isHorse(ent) and not IsPedAPlayer(ent) then list[#list + 1] = ent end
        end
    else
        list = {}
        for ent in pairs(known) do if DoesEntityExist(ent) then list[#list + 1] = ent end end
    end
    local found = {}
    for _, ent in ipairs(list) do
        do
            local ok, st = pcall(saddleState, ent)
            if ok and type(st) == 'table' and tonumber(st.owner) == me then
                found[ent] = true
                local d = #(GetEntityCoords(ent) - pc)
                if d <= (C.syncDistance or 30.0) and not IsEntityDead(ent) then
                    seen[ent] = st
                    if not bestD or d < bestD then best, bestD = ent, d end
                end
            end
        end
    end
    known = found
    return best, bestD, seen
end

local function gunsOf(st)
    local out = {}
    for _, g in ipairs(type(st) == 'table' and type(st.guns) == 'table' and st.guns or {}) do
        if tonumber(g.id) and type(g.name) == 'string' then
            out[#out + 1] = { id = tonumber(g.id), name = g.name, hash = GetHashKey(g.name) }
        end
    end
    return out
end

-- ------------------------------------------------------------
-- asking the server
-- ------------------------------------------------------------
local function ask(action, netId, weaponId, how)
    if pending[weaponId] then return end
    pending[weaponId] = true
    CreateThread(function()
        local ok, err = InvClient.request(action, { netId = netId, weaponId = weaponId, how = how })
        pending[weaponId] = nil
        if not ok then
            backoff[weaponId] = now() + 5000
            -- the game already moved the gun off the body but the server said no: rebuild the body from the server
            if action == 'saddleStow' and how == 'native' then InvClient.request('weaponLoadout', {}) end
            if Config.Debug then print(('[MULTIinventory] saddle %s %s: %s'):format(action, tostring(weaponId), tostring(err))) end
        end
    end)
end

local function gunByHash(h, hash)
    for _, g in ipairs(h and h.guns or {}) do if g.hash == hash then return g end end
end

local function drawFromSaddle(h, g, how)
    if not h or not g or (backoff[g.id] or 0) > now() then return end
    backoff[g.id] = now() + 3000
    ask('saddleDraw', h.netId, g.id, how)
end

-- the server confirmed: the gun left the horse for the body / went on the horse
RegisterNetEvent('MULTIinventory:saddle:cl:drawn', function(_, gun)
    if type(gun) ~= 'table' then return end
    for _, set in pairs(native) do set[tonumber(gun.id) or -1] = nil end
end)
RegisterNetEvent('MULTIinventory:saddle:cl:stowed', function(_, gun)
    if type(gun) ~= 'table' then return end
    backoff[tonumber(gun.id) or -1] = nil   -- the next sync hands it to the game's horse inventory
end)
-- refused (not your horse / too far / no room): the gun the game put in your hands comes off again
RegisterNetEvent('MULTIinventory:saddle:cl:denied', function(name)
    if type(name) ~= 'string' then return end
    local hash = GetHashKey(name)
    local eq = equipped()
    if eq[hash] then return end
    local p = PlayerPedId()
    if currentHash(p) == hash then inv(WN.SetCurrentPedWeapon, p, UNARMED, true, 0, false, false) end
    inv(WN.RemoveWeaponFromPed, p, hash, true, GetHashKey('REMOVE_REASON_DEFAULT'))
    for _, set in pairs(native) do for id, h in pairs(set) do if h == hash then set[id] = nil end end end
end)

-- a new loadout (spawn / respawn / restart) clears the ped: hand the horse's guns to the game again
RegisterNetEvent('MULTIinventory:weapons:cl:loadout', function()
    SetTimeout(3000, function() native = {} end)
end)

-- ------------------------------------------------------------
-- sync loop: hand / take back guns, remember the nearest own horse
-- ------------------------------------------------------------
local lastHolster = {}   -- [ent] = hash last read from the horse's first holster slot
local ownedEnt = nil      -- the horse last made our owned mount
CreateThread(function()
    while true do
        Wait(1000)
        local ok, err = pcall(function()
            if not (InvClient and InvClient.charId) then horse = nil return end
            local p = PlayerPedId()
            if IsEntityDead(p) then return end
            local best, bestD, seen = scan()
            local eq = equipped()
            -- horses gone / far away: their guns leave the game's inventory
            for ent in pairs(native) do if not seen[ent] then forgetHorse(ent, eq) end end
            if not best then horse = nil return end
            local st = seen[best]
            horse = { ent = best, netId = NetworkGetNetworkIdFromEntity(best), guns = gunsOf(st), dist = bestD }
            -- the wheel only reaches saddle guns on an owned mount: own it while you stand near it with guns on it
            if C.ownMount ~= false and #horse.guns > 0 and bestD <= (C.distance or 3.5) + 6.0 and not IsPedOnMount(p) and ownedEnt ~= best then
                if inv(N.SetOwnsMount, PlayerId(), best) then ownedEnt = best end
                if Config.Debug then
                    local okA, can = inv(N.CanAccessMountWeapons, p, Citizen.ResultAsInteger())
                    print(('[MULTIinventory] saddle: own mount set, wheel access %s'):format(tostring(okA and can)))
                end
            end
            if C.nativeWheel == false then return end
            local want = {}
            for _, g in ipairs(horse.guns) do
                want[g.id] = true
                local set = native[best]
                if not (set and set[g.id]) and not eq[g.hash] and (backoff[g.id] or 0) <= now() then handNative(best, g) end
            end
            for id, h in pairs(native[best] or {}) do
                if not want[id] then
                    native[best][id] = nil
                    if not eq[h] then dropNative(h, eq) end
                end
            end
            -- a long gun the game itself put back on the horse (base-game put-away): move it there on the server too
            if C.detectNativeStow ~= false then
                local okH, hh = inv(N.HolsterWeapon, best, Citizen.ResultAsInteger())
                if okH and hh and hh ~= 0 and hh ~= lastHolster[best] then
                    local mine = false
                    for _, h in pairs(native[best] or {}) do if h == hh then mine = true end end
                    local w = eq[hh]
                    if not mine and w and isSaddleGun(w.name) and currentHash(p) ~= hh and bestD <= (C.distance or 3.5) + 2.0 then
                        ask('saddleStow', horse.netId, w.id, 'native')
                    end
                end
                lastHolster[best] = okH and hh or nil
            end
        end)
        if not ok and Config.Debug then print('[MULTIinventory] saddle sync: ' .. tostring(err)) end
    end
end)

-- ------------------------------------------------------------
-- wheel pick / drawn by the game -> ask the server for it
-- ------------------------------------------------------------
CreateThread(function()
    local lastHl, lastInHand = 0, 0
    local held = false   -- the wheel key was down last tick (the release is seen by it going up)
    while true do
        local h = horse
        if not h or #h.guns == 0 or h.dist > (C.distance or 3.5) + 6.0 then
            lastHl, held = 0, false
            Wait(500)
        else
            -- every frame only while the wheel is open, else a few times a second
            Wait(held and 0 or 100)
            local p = PlayerPedId()
            -- the wheel: remember what was highlighted, act on release
            if IsControlPressed(0, OPEN_WHEEL) or IsDisabledControlPressed(0, OPEN_WHEEL) then
                held = true
                local ok, hl = inv(N.WheelHighlighted, Citizen.ResultAsInteger())
                if ok and hl and hl ~= 0 then lastHl = hl end
            elseif held then
                held = false
                local g = gunByHash(h, lastHl)
                lastHl = 0
                if g and not equipped()[g.hash] then drawFromSaddle(h, g, 'native') end
            end
            -- in hand without being on the body: the game drew it from the horse
            local t = now()
            if t - lastInHand > 250 then
                lastInHand = t
                local cur = currentHash(p)
                local g = cur and cur ~= UNARMED and gunByHash(h, cur)
                if g and not equipped()[g.hash] then drawFromSaddle(h, g, 'native') end
            end
        end
    end
end)

-- ------------------------------------------------------------
-- fallback prompt at the horse's side
-- ------------------------------------------------------------
local P = C.prompt or {}
if P.enabled ~= false then
    local group, putP, takeP
    local text = P.text or {}
    local function makePrompt(key, label)
        local pr = PromptRegisterBegin()
        PromptSetControlAction(pr, key)
        PromptSetText(pr, CreateVarString(10, 'LITERAL_STRING', label))
        PromptSetEnabled(pr, true)
        PromptSetVisible(pr, true)
        PromptSetHoldMode(pr, true)
        PromptSetGroup(pr, group)
        PromptRegisterEnd(pr)
        return pr
    end
    local function ensure()
        if group then return end
        group = GetRandomIntInRange(0, 0xffffff)
        putP = makePrompt(P.putKey or 0x760A9C6F, text.put or 'Put gun on saddle')
        takeP = makePrompt(P.takeKey or 0x84543902, text.take or 'Take gun from saddle')
    end

    local function playAnim(a)
        if type(a) ~= 'table' or not a[1] then return end
        local dict, clip, ms = a[1], a[2] or 'base', tonumber(a[3]) or 1200
        if not DoesAnimDictExist(dict) then return end
        RequestAnimDict(dict)
        local t = now() + 1500
        while not HasAnimDictLoaded(dict) and now() < t do Wait(25) end
        if not HasAnimDictLoaded(dict) then return end
        local p = PlayerPedId()
        TaskPlayAnim(p, dict, clip, 4.0, -4.0, ms, 0, 0, false, false, false)
        Wait(ms)
        StopAnimTask(p, dict, clip, 1.0)
        RemoveAnimDict(dict)
    end

    ---The long gun to put away: the one in hand, else the first saddle gun on the body.
    local function gunToPut()
        local eq = equipped()
        local cur = currentHash(PlayerPedId())
        if eq[cur] and isSaddleGun(eq[cur].name) then return eq[cur] end
        for _, w in pairs(eq) do if isSaddleGun(w.name) then return w end end
    end

    local working = false
    local function take(h, g)
        working = true
        CreateThread(function()
            local p = PlayerPedId()
            local set = native[h.ent]
            if set and set[g.id] and C.nativeWheel ~= false then
                -- let the game draw it from the horse itself (its own animation); the watcher above tells the server
                inv(WN.SetCurrentPedWeapon, p, g.hash, false, 0, false, false)
                local t = now() + (tonumber(C.nativeDrawWaitMs) or 2500)
                while now() < t and currentHash(p) ~= g.hash do Wait(100) end
            end
            if currentHash(p) ~= g.hash then
                playAnim((C.anims or {}).take)
                drawFromSaddle(h, g, 'prompt')
            end
            Wait(500)
            working = false
        end)
    end

    local function pickAndTake(h)
        if #h.guns == 1 then return take(h, h.guns[1]) end
        local opts = {}
        for _, g in ipairs(h.guns) do
            local def = WeaponDefs.get(g.name)
            opts[#opts + 1] = { title = def and def.label or g.name, icon = 'fa-solid fa-gun',
                                onSelect = function() take(h, g) end }
        end
        lib.registerContext({ id = 'multiinv_saddle_take', title = text.group or 'Saddle', options = opts })
        lib.showContext('multiinv_saddle_take')
    end

    CreateThread(function()
        while true do
            local h = horse
            local sleep = 500
            local p = PlayerPedId()
            if h and not working and h.dist <= (P.distance or 2.2) and not IsPedOnMount(p) and not IsPedInAnyVehicle(p, false)
                and not IsEntityDead(p) and not IsPlayerFreeAiming(PlayerId()) and not (InvClient.isOpen and InvClient.isOpen()) then
                sleep = 0
                ensure()
                local put = gunToPut()
                PromptSetEnabled(putP, put ~= nil)
                PromptSetVisible(putP, put ~= nil)
                PromptSetEnabled(takeP, #h.guns > 0)
                PromptSetVisible(takeP, #h.guns > 0)
                if put or #h.guns > 0 then
                    PromptSetActiveGroupThisFrame(group, CreateVarString(10, 'LITERAL_STRING', text.group or 'Saddle'))
                end
                if put and PromptHasHoldModeCompleted(putP) then
                    working = true
                    local w, netId = put, h.netId
                    CreateThread(function()
                        playAnim((C.anims or {}).put)
                        ask('saddleStow', netId, w.id, 'prompt')
                        Wait(750)
                        working = false
                    end)
                elseif #h.guns > 0 and PromptHasHoldModeCompleted(takeP) then
                    pickAndTake(h)
                    Wait(500)
                end
            end
            Wait(sleep)
        end
    end)

    AddEventHandler('onResourceStop', function(res)
        if res ~= RES then return end
        if putP then PromptDelete(putP) end
        if takeP then PromptDelete(takeP) end
    end)
end

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    local eq = equipped()
    for ent in pairs(native) do forgetHorse(ent, eq) end
end)

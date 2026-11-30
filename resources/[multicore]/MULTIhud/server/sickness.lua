-- MULTIhud server: getting sick from staying cold in wet clothes (Config.Sickness).
-- The server decides everything that is saved: clients only report their activity, temperature band and
-- wetness (MULTIhud:server:activity, server/needs.lua). Sickness lives in the character metadata
-- (Config.Sickness.MetaKey: seconds left, -1 = until cured, 0 = healthy) and is mirrored to the player's
-- state bag as 'hudSick' so the client can show it and apply its effects. The server never reads the state bag.

local RSGCore = exports['rsg-core']:GetCoreObject()

Sick = {}

local S = Config.Sickness or {}
local KEY = S.MetaKey or 'sick'
local STATE = 'hudSick'

local left = {}     -- [src] = seconds left (-1 = until cured); nil / 0 = healthy
local chill = {}    -- [src] = seconds spent cold and wet
local warned = {}   -- [src] = true once warned for this chill

local function on() return S.Enabled == true and Config.Wetness and Config.Wetness.Enabled == true end

local function dbg(...)
    if Config.Debug then print('[MULTIhud:sick]', ...) end
end

local function P_(src) return RSGCore.Functions.GetPlayer(tonumber(src)) end

local function write(src, P, value)
    src = tonumber(src)
    value = math.floor(tonumber(value) or 0)
    left[src] = value ~= 0 and value or nil
    if P then
        P.Functions.SetMetaData(KEY, value)
        P.PlayerData.metadata[KEY] = value
    end
    Player(src).state:set(STATE, value, true)
end

---Seconds of sickness left (-1 = until cured, 0 = healthy).
function Sick.Get(src)
    return left[tonumber(src)] or 0
end

function Sick.IsSick(src) return Sick.Get(src) ~= 0 end

---Make a character sick (minutes nil = Config.Sickness.DurationMinutes; 0 = until cured).
function Sick.Start(src, minutes)
    local P = P_(src)
    if not P then return false end
    minutes = tonumber(minutes) or S.DurationMinutes or 30
    local v = minutes > 0 and math.floor(minutes * 60) or -1
    write(src, P, v)
    chill[tonumber(src)], warned[tonumber(src)] = 0, nil
    if S.Notify then TriggerClientEvent('MULTIhud:client:sickness', src, 'start') end
    TriggerEvent('MULTIhud:server:sickChanged', tonumber(src), true)
    dbg('sick', src, v)
    return true
end

---Cure a character. reason: 'time' | 'item' | 'revive' | 'export'
function Sick.Cure(src, reason)
    src = tonumber(src)
    local was = Sick.IsSick(src)
    local P = P_(src)
    if not P then left[src] = nil return false end
    chill[src], warned[src] = 0, nil
    if not was then return false end
    write(src, P, 0)
    if S.Notify then TriggerClientEvent('MULTIhud:client:sickness', src, 'cured', reason) end
    TriggerEvent('MULTIhud:server:sickChanged', src, false, reason)
    dbg('cured', src, reason)
    return true
end

---------------------------------------------------------------------------
-- the clock: cold + wet adds up, sickness counts down (only while the character is online and alive)
---------------------------------------------------------------------------
---One tick of `secs` seconds for one player (exposed for tests).
function Sick.Tick(src, P, secs)
    if P.PlayerData.metadata.isdead then return end
    local s = left[src] or 0
    if s ~= 0 then
        if s > 0 then
            s = s - secs
            if s <= 0 then Sick.Cure(src, 'time') else write(src, P, s) end
        end
        return
    end
    local a = Needs.Activity(src)
    local wetLine = Config.Wetness.WetLine or 40
    if a and a.temp == 'cold' and (a.wet or 0) >= wetLine then
        chill[src] = (chill[src] or 0) + secs
        local need = math.max(1, (S.ColdWetMinutes or 5) * 60)
        local warnAt = (S.WarnAtPercent or 0) / 100 * need
        if S.Notify and warnAt > 0 and not warned[src] and chill[src] >= warnAt and chill[src] < need then
            warned[src] = true
            TriggerClientEvent('MULTIhud:client:sickness', src, 'warn')
        end
        if chill[src] >= need then
            chill[src], warned[src] = 0, nil
            if math.random(1, 100) <= (S.ChancePercent or 100) then Sick.Start(src) end
        end
    else
        chill[src] = math.max(0, (chill[src] or 0) - secs)
        if chill[src] == 0 then warned[src] = nil end
    end
end

if on() then
    CreateThread(function()
        while true do
            Wait(Config.TickSeconds * 1000)
            for src, P in pairs(RSGCore.Functions.GetRSGPlayers()) do
                if P and not P.Offline then Sick.Tick(tonumber(src), P, Config.TickSeconds) end
            end
        end
    end)
end

---------------------------------------------------------------------------
-- cures
---------------------------------------------------------------------------
-- MULTIinventory fires this (server-local) after every successful item use, whichever script handles the item
AddEventHandler('MULTIinventory:itemUsed', function(src, item)
    if not on() or type(item) ~= 'table' then return end
    local name = tostring(item.name or item.item or ''):lower()
    if (S.CureItems or {})[name] and Sick.IsSick(src) then Sick.Cure(src, 'item') end
end)

if S.CureOnRevive then
    -- MULTImedic (any revive or respawn) and MULTIcore's own revive / respawn
    AddEventHandler('MULTImedic:server:onRevive', function(src) Sick.Cure(src, 'revive') end)
    AddEventHandler('vorp_core:Server:OnPlayerRevive', function(src) Sick.Cure(src, 'revive') end)
    AddEventHandler('vorp_core:Server:OnPlayerRespawn', function(src) Sick.Cure(src, 'revive') end)
end

---------------------------------------------------------------------------
-- load / unload
---------------------------------------------------------------------------
local function load(src, P)
    src = tonumber(src)
    chill[src], warned[src] = 0, nil
    local v = tonumber(P.PlayerData.metadata[KEY]) or 0
    if not on() then v = 0 end
    left[src] = v ~= 0 and v or nil
    Player(src).state:set(STATE, v, true)
end

AddEventHandler('RSGCore:Server:PlayerLoaded', function(P)
    load(P.PlayerData.source, P)
end)

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src, P in pairs(RSGCore.Functions.GetRSGPlayers()) do
        if P and not P.Offline then load(src, P) end
    end
end)

local function forget(src)
    src = tonumber(src)
    if not src then return end
    left[src], chill[src], warned[src] = nil, nil, nil
end
AddEventHandler('RSGCore:Server:OnPlayerUnload', function(src) forget(src) end)
AddEventHandler('playerDropped', function() forget(source) end)

---------------------------------------------------------------------------
-- Exports (server)
--   exports.MULTIhud:IsSick(src)                  -> bool
--   exports.MULTIhud:GetSickness(src)             -> seconds left (-1 = until cured, 0 = healthy)
--   exports.MULTIhud:SetSick(src, bool, minutes?) -> true / false  (minutes nil = config, 0 = until cured)
--   exports.MULTIhud:CureSickness(src)            -> true when the character was sick
--   exports.MULTIhud:GetWetness(src)              -> 0-100, the player's last report
-- Event (server-local): MULTIhud:server:sickChanged (src, isSick, reason)
---------------------------------------------------------------------------
exports('IsSick', function(src) return Sick.IsSick(src) end)
exports('GetSickness', function(src) return Sick.Get(src) end)
exports('SetSick', function(src, sick, minutes)
    if not on() then return false end
    if sick then return Sick.Start(src, minutes) end
    Sick.Cure(src, 'export')
    return true
end)
exports('CureSickness', function(src) return Sick.Cure(src, 'export') end)
exports('GetWetness', function(src)
    local a = Needs.Activity(src)
    return a and a.wet or 0
end)

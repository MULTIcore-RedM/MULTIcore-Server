-- ============================================================
-- MULTIcore :: RSG v3 compatibility (server)
-- RSG v3 (rsg-core 3.x) scripts call a few server functions and exports
-- that rsg-core 2.x did not have. This file fills them in:
--   * every export of rsg-core 3.8.1's server/api.lua that MULTIcore has
--     (exports['rsg-core']:GetPlayer(src) ...), and its nil-safe helpers
--     AddMoney / RemoveMoney / GetMoney / GetMetaData / SetMetaData /
--     GetJob / GetGang (src, ...)
--   * AwaitClientCallback, CreateCron / StopCron, IsValidPermission,
--     CanJoinClosed, SetServerClosed, AdminLog, GetPlaytime, GetLastDeath,
--     QueuePayout, SetJobs / SetItems / SetGangs
--   * the multi-job functions (AddPlayerJob ...), answered by MULTIjobs
--   * the death events RSGCore:Server:OnPlayerDeath / OnPlayerKilled,
--     raised from MULTIcore's own death report (server/vorp/events.lua)
-- Loaded last. A name MULTIcore already has (a RSGCore.Functions entry or
-- an export) is never replaced. Names, argument shapes and results follow
-- rsg-core 3.8.1 (GPL v3); the cron scheduler, kill check and admin log
-- are taken from it.
-- ============================================================

local RESOURCE = GetCurrentResourceName()

-- is an export of that name already answered (by MULTIcore, or under rsg-core)?
local function hasExport(name)
    local found = false
    for _, res in ipairs({ RESOURCE, 'rsg-core' }) do
        TriggerEvent(('__cfx_export_%s_%s'):format(res, name), function() found = true end)
    end
    return found
end

-- export a function by name (also under rsg-core, shared/alias.lua) unless that name is taken
local function exportIfFree(name, fn)
    if not hasExport(name) then exports(name, fn) end
end

-- export RSGCore.Functions[name]; looks it up on every call so a later SetMethod is followed
local function exportFn(name)
    if type(RSGCore.Functions[name]) ~= 'function' then
        return print(('^3[MULTIcore] RSG v3: RSGCore.Functions.%s is missing, export skipped^7'):format(name))
    end
    exportIfFree(name, function(...) return RSGCore.Functions[name](...) end)
end

-- RSGCore.Functions entry, only when MULTIcore has none of that name
local function define(name, fn)
    if RSGCore.Functions[name] == nil then RSGCore.Functions[name] = fn end
end

local function getPlayer(src) return RSGCore.Functions.GetPlayer(tonumber(src)) end

-- ------------------------------------------------------------
-- AwaitClientCallback(name, source, timeout?, ...) -> the client's answer, nothing on timeout
-- timeout defaults to 10000 ms; false / 0 waits forever. Call it from a thread.
-- ------------------------------------------------------------
define('AwaitClientCallback', function(name, source, timeout, ...)
    local p = promise.new()
    local done = false
    local function answer(...)
        if done then return end
        done = true
        p:resolve(table.pack(...))
    end
    RSGCore.Functions.TriggerClientCallback(name, source, answer, ...)

    timeout = timeout == nil and 10000 or timeout
    if timeout and timeout > 0 then
        SetTimeout(timeout, function()
            if done then return end
            local key = RSGCore.Functions.ClientCallbackKey(source, name)
            if RSGCore.ClientCallbacks[key] == answer then RSGCore.ClientCallbacks[key] = nil end
            print(('^3[MULTIcore] client callback "%s" for %s timed out after %dms^7'):format(tostring(name), tostring(source), timeout))
            answer()
        end)
    end

    local result = Citizen.Await(p)
    return table.unpack(result, 1, result.n)
end)

-- ------------------------------------------------------------
-- permissions, closed server, admin log
-- ------------------------------------------------------------
---True if the permission is one of RSGConfig.Server.Permissions
define('IsValidPermission', function(permission)
    if type(permission) ~= 'string' then return false end
    for _, v in ipairs(RSGCore.Config.Server.Permissions) do
        if v == permission then return true end
    end
    return false
end)

---May this player join (or stay on) a closed server? ACE rsgadmin.join or the whitelist permission.
define('CanJoinClosed', function(src)
    return IsPlayerAceAllowed(src, 'rsgadmin.join') or RSGCore.Functions.HasPermission(src, RSGCore.Config.Server.WhitelistPermission)
end)

---Open or close the server. Closing kicks everyone who fails CanJoinClosed.
define('SetServerClosed', function(closed, reason)
    RSGCore.Config.Server.Closed = closed and true or false
    if not closed then return end
    reason = type(reason) == 'string' and reason ~= '' and reason or Lang:t('info.no_reason')
    RSGCore.Config.Server.ClosedReason = reason
    for src in pairs(RSGCore.Players) do
        if not RSGCore.Functions.CanJoinClosed(src) then
            RSGCore.Functions.Kick(src, reason)
        end
    end
end)

---Audit entry on the console and the rsg-log channel RSGConfig.AdminLogChannel
define('AdminLog', function(src, action, details)
    src = tonumber(src)
    local name = (src and src > 0) and (GetPlayerName(src) or 'unknown') or 'console'
    local msg = ('**%s** (id %s) used **%s**%s'):format(name, tostring(src), tostring(action), details and (' - ' .. tostring(details)) or '')
    print(('[MULTIcore:admin] %s (%s) %s %s'):format(name, tostring(src), tostring(action), details and tostring(details) or ''))
    TriggerEvent('rsg-log:server:CreateLog', RSGCore.Config.AdminLogChannel or 'admin', 'Admin command', 'orange', msg)
end)

-- ------------------------------------------------------------
-- cron scheduler (rsg-core 3.8.1 server/cron.lua)
-- CreateCron(expression, job, options?) -> task (task:stop(), task:run(), task:isActive(), task.id)
-- StopCron(taskOrId) -> true if it was running
-- expression: 5 fields 'min hour day month weekday' (server local time): *, n, a-b, a,b,c, */n,
-- a-b/n, jan-dec, sun-sat (0 or 7 = sunday), @yearly @annually @monthly @weekly @daily @midnight
-- @hourly. ox_lib's lib.cron is not used: it counts weekdays 1-7, has no @macros and starts
-- stopped tasks again at midnight, so RSG v3 schedules would run on the wrong days.
-- Tasks stop by themselves when the resource that made them stops.
-- ------------------------------------------------------------
local cronTasks = {}
local cronNextId = 0

local CRON_MACROS = {
    ['@yearly'] = '0 0 1 1 *', ['@annually'] = '0 0 1 1 *',
    ['@monthly'] = '0 0 1 * *', ['@weekly'] = '0 0 * * 0',
    ['@daily'] = '0 0 * * *', ['@midnight'] = '0 0 * * *',
    ['@hourly'] = '0 * * * *',
}

local CRON_NAMES = {
    month = { jan = 1, feb = 2, mar = 3, apr = 4, may = 5, jun = 6, jul = 7, aug = 8, sep = 9, oct = 10, nov = 11, dec = 12 },
    wday = { sun = 0, mon = 1, tue = 2, wed = 3, thu = 4, fri = 5, sat = 6 },
}

local CRON_RANGES = {
    { 0, 59 },  -- minute
    { 0, 23 },  -- hour
    { 1, 31 },  -- day of month
    { 1, 12 },  -- month
    { 0, 7 },   -- day of week (0 / 7 = sunday)
}

local function cronNumber(value, names)
    local n = tonumber(value)
    if n then return n end
    return names and names[value:lower()]
end

-- one field -> lookup set { [value] = true }; nil on error
local function cronField(field, index)
    local min, max = CRON_RANGES[index][1], CRON_RANGES[index][2]
    local names = (index == 4 and CRON_NAMES.month) or (index == 5 and CRON_NAMES.wday) or nil
    local set = {}

    for part in field:gmatch('[^,]+') do
        local base, step = part:match('^(.-)/(%d+)$')
        base = base or part
        step = tonumber(step) or 1
        if step < 1 then return nil end

        local lo, hi
        if base == '*' then
            lo, hi = min, max
        else
            local a, b = base:match('^(%w+)-(%w+)$')
            if a then
                lo, hi = cronNumber(a, names), cronNumber(b, names)
            else
                lo = cronNumber(base, names)
                hi = (part:find('/') and max) or lo
            end
        end

        if not lo or not hi or lo < min or hi > max or lo > hi then return nil end
        for v = lo, hi, step do set[v] = true end
    end

    if index == 5 and set[7] then set[0] = true end
    return set
end

local function cronParse(expression)
    if type(expression) ~= 'string' then return nil end
    expression = CRON_MACROS[expression:lower()] or expression

    local fields = {}
    for f in expression:gmatch('%S+') do fields[#fields + 1] = f end
    if #fields ~= 5 then return nil end

    local parsed = {}
    for i = 1, 5 do
        parsed[i] = cronField(fields[i], i)
        if not parsed[i] then return nil end
    end
    -- standard cron: when both day fields are restricted, either may match
    parsed.domAny = fields[3] == '*'
    parsed.dowAny = fields[5] == '*'
    return parsed
end

local function cronMatches(p, t)
    if not (p[1][t.min] and p[2][t.hour] and p[4][t.month]) then return false end
    local dom, dow = p[3][t.day], p[5][t.wday - 1]
    if p.domAny or p.dowAny then return dom and dow end
    return dom or dow
end

local CronTask = {}
CronTask.__index = CronTask

function CronTask:run(date)
    local ok, err = pcall(self.job, self, date or os.date('*t'))
    if not ok then
        print(('^1[MULTIcore] cron task %s (%s) from %s failed: %s^7'):format(self.id, self.expression, self.resource, tostring(err)))
    elseif self.debug then
        print(('^2[MULTIcore] cron task %s (%s) from %s ran^7'):format(self.id, self.expression, self.resource))
    end
end

function CronTask:stop() cronTasks[self.id] = nil end

function CronTask:isActive() return cronTasks[self.id] ~= nil end

define('CreateCron', function(expression, job, options)
    local parsed = cronParse(expression)
    if not parsed then
        error(('MULTIcore cron: invalid expression "%s"'):format(tostring(expression)), 2)
    end
    if type(job) ~= 'function' and type(job) ~= 'table' then
        error('MULTIcore cron: job must be a function', 2)
    end

    cronNextId = cronNextId + 1
    local task = setmetatable({
        id = cronNextId,
        expression = expression,
        parsed = parsed,
        job = job,
        debug = type(options) == 'table' and options.debug or false,
        resource = GetInvokingResource() or RESOURCE,
    }, CronTask)
    cronTasks[task.id] = task
    return task
end)

-- by id too: task methods may not survive the trip through an export
define('StopCron', function(id)
    if type(id) == 'table' then id = id.id end
    if not cronTasks[id] then return false end
    cronTasks[id] = nil
    return true
end)

CreateThread(function()
    local lastMinute
    while true do
        local key = os.date('%Y%m%d%H%M')
        if key ~= lastMinute then
            lastMinute = key
            local t = os.date('*t')
            for _, task in pairs(cronTasks) do
                if cronMatches(task.parsed, t) then
                    CreateThread(function() task:run(t) end)
                end
            end
        end
        Wait(1000)
    end
end)

-- ------------------------------------------------------------
-- playtime: GetPlaytime(citizenid) -> seconds (yields for an offline character)
-- Counted in the VORP face's hours (metadata.vorp.hours), one minute at a time while the
-- character is in the world, so VORP scripts reading character.hours see it too.
-- RSGConfig.Playtime.Enabled = false stops the counting.
-- ------------------------------------------------------------
local function vorpHours(metadata)
    local v = type(metadata) == 'table' and metadata.vorp
    return type(v) == 'table' and tonumber(v.hours) or 0
end

define('GetPlaytime', function(citizenid)
    if type(citizenid) ~= 'string' or citizenid == '' then return 0 end
    local Player = RSGCore.Functions.GetPlayerByCitizenId(citizenid)
    if Player then return math.floor(vorpHours(Player.PlayerData.metadata) * 3600) end
    local raw = MySQL.scalar.await('SELECT `metadata` FROM `players` WHERE `citizenid` = ?', { citizenid })
    if not raw then return 0 end
    local ok, metadata = pcall(json.decode, raw)
    return math.floor(vorpHours(ok and metadata or nil) * 3600)
end)

if RSGConfig.Playtime and RSGConfig.Playtime.Enabled then
    CreateThread(function()
        while true do
            Wait(60000)
            for _, Player in pairs(RSGCore.Players) do
                local v = Player.PlayerData and Player.PlayerData.metadata and Player.PlayerData.metadata.vorp
                -- saved with the character's next save (metadata), no event per minute
                if type(v) == 'table' then v.hours = (tonumber(v.hours) or 0) + 1 / 60 end
            end
        end
    end)
end

-- ------------------------------------------------------------
-- QueuePayout(citizenid, moneytype, amount, reason?) -> true when accepted
-- Online: paid at once. Offline: added to the saved money (cents kept, gold whole numbers).
-- It does not check that the citizen id exists.
-- ------------------------------------------------------------
define('QueuePayout', function(citizenid, moneytype, amount, reason)
    if type(citizenid) ~= 'string' or citizenid == '' then return false end
    if type(moneytype) ~= 'string' then return false end
    moneytype = moneytype:lower()
    if RSGCore.Config.Money.MoneyTypes[moneytype] == nil or not moneytype:match('^[%w_]+$') then return false end
    amount = tonumber(amount)
    if not amount or amount ~= amount or amount <= 0 then return false end
    if moneytype == 'gold' then amount = math.floor(amount) else amount = math.floor(amount * 100 + 0.5) / 100 end
    if amount <= 0 then return false end

    local Player = RSGCore.Functions.GetPlayerByCitizenId(citizenid)
    if Player then
        return Player.Functions.AddMoney(moneytype, amount, reason or 'payout') and true or false
    end
    local path = '$.' .. moneytype
    MySQL.update('UPDATE `players` SET `money` = JSON_SET(`money`, ?, ROUND(IFNULL(JSON_EXTRACT(`money`, ?), 0) + ?, 2)) WHERE `citizenid` = ? AND JSON_VALID(`money`)',
        { path, path, amount, citizenid })
    return true
end)

-- ------------------------------------------------------------
-- SetJobs / SetItems / SetGangs(map) -> ok, reason
-- Add or overwrite many entries at once. Items go through MULTIcore's AddItem / UpdateItem
-- (one client update per tick); nothing that is not in the map is touched.
-- ------------------------------------------------------------
local function checkNames(entries)
    if type(entries) ~= 'table' then return false end
    for name in pairs(entries) do
        if type(name) ~= 'string' then return false end
    end
    return true
end

local function setMany(tableName, prefix)
    local invalid = ('invalid_%s_name'):format(prefix)
    return function(entries)
        if not checkNames(entries) then return false, invalid end
        for name, data in pairs(entries) do
            RSGCore.Shared[tableName][name] = data
        end
        TriggerClientEvent('RSGCore:Client:OnSharedUpdateMultiple', -1, tableName, entries)
        TriggerEvent('RSGCore:Server:UpdateObject')
        return true, 'success'
    end
end

define('SetJobs', setMany('Jobs', 'job'))
define('SetGangs', setMany('Gangs', 'gang'))
define('SetItems', function(entries)
    if not checkNames(entries) then return false, 'invalid_item_name' end
    for name, data in pairs(entries) do
        if RSGCore.Shared.Items[name] then
            RSGCore.Functions.UpdateItem(name, data)
        else
            RSGCore.Functions.AddItem(name, data)
        end
    end
    return true, 'success'
end)

-- ------------------------------------------------------------
-- multi-job (rsg-core 3.x has it built in): answered by MULTIjobs, which also serves these
-- names under rsg-core. These entries let RSGCore.Functions.AddPlayerJob(...) work as well.
-- Without MULTIjobs they answer like a missing player.
-- ------------------------------------------------------------
local function viaMultijobs(name, ...)
    if GetResourceState('MULTIjobs') ~= 'started' then return nil end
    local ok, a, b, c = pcall(function(...) return exports.MULTIjobs[name](exports.MULTIjobs, ...) end, ...)
    if not ok then
        print(('^3[MULTIcore] MULTIjobs %s failed: %s^7'):format(name, tostring(a)))
        return nil
    end
    return true, a, b, c
end

local multijobMissing = {
    AddPlayerJob = function() return false, 'player_not_found' end,
    RemovePlayerJob = function() return false, 'player_not_found' end,
    GetPlayerJobs = function() return {} end,
    HasPlayerJob = function() return false, nil end,
    CanTakePlayerJob = function() return false, 'player_not_found' end,
    GetPlayerJobCount = function() return 0, 0 end,
    GetJobDefinition = function(name) return type(name) == 'string' and RSGCore.Shared.Jobs[name] or nil end,
    GetJobDefinitions = function() return RSGCore.Shared.Jobs end,
    SaveJobDefinition = function() return nil, 'not_loaded' end,
    DeleteJobDefinition = function() return false, 'not_loaded', 0 end,
}

for name, fallback in pairs(multijobMissing) do
    define(name, function(...)
        local ok, a, b, c = viaMultijobs(name, ...)
        if ok then return a, b, c end
        return fallback(...)
    end)
end

-- ------------------------------------------------------------
-- death and kill events (rsg-core 3.8.1 server/death.lua)
--   RSGCore:Server:OnPlayerDeath (victim, killer|nil, data)   every reported death
--   RSGCore:Server:OnPlayerKilled (victim, killer, data)      only confirmed player-vs-player kills
--   data = { weapon = hash, coords = vector3, confirmed = bool }
--   exports['rsg-core']:GetLastDeath(src) -> { killer, weapon, coords, time, confirmed } | nil
-- Raised from MULTIcore's own death report (MULTIcore:vorp:died, server/vorp/events.lua), so
-- clients can not fire them. A kill counts only in range, in the same routing bucket, with PVP
-- on, and when the killer's own client confirms it (RSGConfig.Death).
-- ------------------------------------------------------------
local deathCfg = RSGConfig.Death or {}
local lastDeathReport = {} -- [src] = GetGameTimer() of the last accepted report
local lastDeath = {}       -- [src] = { killer, weapon, coords, time, confirmed }

local function playerCoords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

local function resolveKiller(src, killer)
    if type(killer) ~= 'number' or killer ~= math.floor(killer) or killer <= 0 or killer == src then return nil end
    if not RSGCore.Players[killer] then return nil end
    if not RSGCore.Config.Server.PVP then return nil end
    if GetPlayerRoutingBucket(src) ~= GetPlayerRoutingBucket(killer) then return nil end

    local a, b = playerCoords(src), playerCoords(killer)
    if not a or not b or #(a - b) > (tonumber(deathCfg.MaxKillDistance) or 500.0) then return nil end

    if deathCfg.RequireKillerConfirm ~= false then
        local ok, confirmed = pcall(RSGCore.Functions.AwaitClientCallback, 'RSGCore:Client:ConfirmKill', killer, deathCfg.ConfirmTimeout or 3000, src)
        if not ok or confirmed ~= true then return nil end
    end
    return killer
end

--- Called by server/vorp/events.lua after a client's own death report was accepted.
function MULTI.OnDeathV3(src, killerId, cause)
    if not deathCfg.Enabled or not RSGCore.Players[src] then return end
    local now = GetGameTimer()
    if lastDeathReport[src] and now - lastDeathReport[src] < (tonumber(deathCfg.MinSecondsBetween) or 8) * 1000 then return end
    lastDeathReport[src] = now

    CreateThread(function()
        local weapon = tonumber(cause)
        if weapon and weapon ~= weapon then weapon = nil end
        local victimCoords = playerCoords(src)
        local killerSrc = resolveKiller(src, tonumber(killerId))
        if not RSGCore.Players[src] then return end -- left while the killer was asked

        local data = { weapon = weapon, coords = victimCoords, confirmed = killerSrc ~= nil }
        lastDeath[src] = { killer = killerSrc, weapon = weapon, coords = victimCoords, time = os.time(), confirmed = data.confirmed }

        TriggerEvent('RSGCore:Server:OnPlayerDeath', src, killerSrc, data)
        if killerSrc then TriggerEvent('RSGCore:Server:OnPlayerKilled', src, killerSrc, data) end
    end)
end

define('GetLastDeath', function(src) return lastDeath[tonumber(src)] end)

AddEventHandler('playerDropped', function()
    local src = source
    lastDeathReport[src] = nil
    lastDeath[src] = nil
end)

-- ------------------------------------------------------------
-- exports: rsg-core 3.8.1 server/api.lua and the other v3 server exports
-- (served under rsg-core too). A name MULTIcore already exports is left as it is.
-- ------------------------------------------------------------
for _, name in ipairs({
    -- players
    'GetPlayer', 'GetPlayerByCitizenId', 'GetOfflinePlayerByCitizenId', 'GetPlayerByLicense',
    'GetPlayerByAccount', 'GetPlayerByCharInfo', 'GetPlayers', 'GetRSGPlayers',
    'GetPlayersOnDuty', 'GetDutyCount', 'GetIdentifier', 'GetSource',
    -- permissions / access
    'HasPermission', 'AddPermission', 'RemovePermission', 'GetPermission', 'IsValidPermission',
    'IsWhitelisted', 'IsPlayerBanned', 'CanJoinClosed', 'SetServerClosed', 'Kick',
    -- items and notifications
    'CreateUseableItem', 'CanUseItem', 'UseItem', 'Notify',
    -- routing buckets
    'SetPlayerBucket', 'SetEntityBucket', 'GetPlayersInBucket', 'GetEntitiesInBucket',
    -- misc
    'AdminLog', 'AddPlayerMethod', 'AddPlayerField',
    -- cron, playtime, payouts, deaths, shared tables (other rsg-core 3.8.1 files)
    'CreateCron', 'StopCron', 'GetPlaytime', 'QueuePayout', 'GetLastDeath',
    'SetJobs', 'SetItems', 'SetGangs',
}) do
    exportFn(name)
end

-- Money helpers by server id: nil-safe, so callers don't need to fetch the player object first.
-- Return values match Player.Functions (false when the player is offline or the change is refused).
exportIfFree('AddMoney', function(src, moneytype, amount, reason)
    local Player = getPlayer(src)
    if not Player then return false end
    return Player.Functions.AddMoney(moneytype, amount, reason) and true or false
end)

exportIfFree('RemoveMoney', function(src, moneytype, amount, reason)
    local Player = getPlayer(src)
    if not Player then return false end
    return Player.Functions.RemoveMoney(moneytype, amount, reason) and true or false
end)

exportIfFree('GetMoney', function(src, moneytype)
    local Player = getPlayer(src)
    if not Player then return 0 end
    return Player.Functions.GetMoney(moneytype) or 0
end)

exportIfFree('GetMetaData', function(src, key)
    local Player = getPlayer(src)
    return Player and Player.Functions.GetMetaData(key) or nil
end)

exportIfFree('SetMetaData', function(src, key, value)
    local Player = getPlayer(src)
    if not Player or type(key) ~= 'string' then return false end
    Player.Functions.SetMetaData(key, value)
    return true
end)

-- the player's current job table (name, label, payment, type, onduty, isboss, grade) or nil
exportIfFree('GetJob', function(src)
    local Player = getPlayer(src)
    return Player and Player.PlayerData.job or nil
end)

exportIfFree('GetGang', function(src)
    local Player = getPlayer(src)
    return Player and Player.PlayerData.gang or nil
end)

AddEventHandler('onResourceStop', function(resource)
    for id, task in pairs(cronTasks) do
        if task.resource == resource then cronTasks[id] = nil end
    end
end)

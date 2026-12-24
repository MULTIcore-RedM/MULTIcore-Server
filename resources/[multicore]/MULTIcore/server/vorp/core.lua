-- ============================================================
-- MULTIcore :: VORP face - the core object
-- exports.vorp_core:GetCore() returns this. Written from VORP's public
-- API documentation; no VORP code is used.
-- ============================================================

MULTI.Vorp = MULTI.Vorp or {}
local V = MULTI.Vorp

local Core = {}

function Core.getUser(src)
    return V.BuildUser(src)
end

--- The user whose current character has this id (players.id), if online.
function Core.getUserByCharId(charId)
    charId = tonumber(charId)
    if not charId then return nil end
    for src, P in pairs(RSGCore.Players) do
        if P.PlayerData.id == charId then return V.BuildUser(src) end
    end
    return nil
end

--- Every online player that has a character, keyed by source.
function Core.getUsers()
    local out = {}
    for src in pairs(RSGCore.Players) do out[src] = V.BuildUser(src) end
    return out
end

-- Notifications
for name, fn in pairs(V.Notify) do Core[name] = fn end

-- Callbacks
Core.Callback = V.Callback
--- Old VORP name (still used by older scripts, e.g. dnl-pedmenu): Core.addRpcCallback(name, fn(source, cb, ...)).
function Core.addRpcCallback(name, fn) return V.Callback.Register(name, fn) end

--- Registers jobs and grades. Accepts { jobName = { label = ..., grades = { [0] = { name = ... } } } }
--- and simple lists of names.
function Core.RegisterJobs(jobs, _resource)
    if type(jobs) ~= 'table' then return false end
    for k, j in pairs(jobs) do
        local name = type(k) == 'string' and k or (type(j) == 'table' and (j.name or j.job)) or j
        if type(name) == 'string' then
            -- VORP writes these in capitals (JOB_LABEL, GRADES, LABEL, PAYMENT, IS_BOSS); accept both
            local label = type(j) == 'table' and (j.label or j.JOB_LABEL) or nil
            local grades = type(j) == 'table' and (j.grades or j.GRADES) or nil
            MULTI.Jobs.Ensure(name, 0, label)
            if type(grades) == 'table' then
                for g, gd in pairs(grades) do
                    local level = tonumber(g) or tonumber(type(gd) == 'table' and (gd.grade or gd.GRADE)) or 0
                    MULTI.Jobs.Ensure(name, level, label)
                    local job = RSGCore.Shared.Jobs[name:lower()]
                    local grade = job and job.grades[tostring(level)]
                    if grade and type(gd) == 'table' then
                        grade.name = gd.label or gd.name or gd.LABEL or grade.name
                        grade.payment = tonumber(gd.payment or gd.PAYMENT) or grade.payment
                        if gd.isboss or gd.IS_BOSS then grade.isboss = true end
                    end
                end
            end
        end
    end
    return true
end

--- Every job MULTIcore knows, in VORP's REGISTERED_JOBS shape:
--- { [name] = { JOB_LABEL, TYPE, RESOURCE, GRADES = { [level] = { LABEL, PAYMENT, IS_BOSS } } } }.
--- Scripts read it to list jobs (RINGOtownhall's job board, job menus).
function Core.GetRegisteredJobs()
    local out = {}
    for name, job in pairs(RSGCore.Shared.Jobs or {}) do
        if type(name) == 'string' and type(job) == 'table' then
            local grades = {}
            for k, g in pairs(job.grades or {}) do
                local level = tonumber(k)
                if level and type(g) == 'table' then
                    grades[level] = { LABEL = g.name or g.label or ('Grade ' .. level),
                        PAYMENT = tonumber(g.payment) or 0, IS_BOSS = g.isboss == true }
                end
            end
            out[name] = { JOB_LABEL = job.label or name, TYPE = job.type, RESOURCE = 'MULTIcore', GRADES = grades }
        end
    end
    return out
end

--- Puts a player in a routing bucket (0 = the shared world).
function Core.instancePlayers(src, bucket)
    return RSGCore.Functions.SetPlayerBucket(src, tonumber(bucket) or 0)
end

-- Client Core.instancePlayers(n) asks for its own bucket. 0 = shared world; others are kept within a sane range.
RegisterNetEvent('MULTIcore:vorp:instance', function(n)
    n = math.floor(tonumber(n) or 0)
    if n < 0 or n > 2000000 then return end
    Core.instancePlayers(source, n)
end)

--- Sends a message to a Discord webhook.
function Core.AddWebhook(title, webhook, description, color, name, logo, footerlogo, avatar)
    if type(webhook) ~= 'string' or not webhook:find('^https://') then return end
    local embed = {
        {
            color = tonumber(color) or 4777493,
            title = title,
            description = description,
            thumbnail = logo and { url = logo } or nil,
            footer = footerlogo and { text = name or 'MULTIcore', icon_url = footerlogo } or nil,
        }
    }
    PerformHttpRequest(webhook, function() end, 'POST',
        json.encode({ username = name or 'MULTIcore', avatar_url = avatar, embeds = embed }),
        { ['Content-Type'] = 'application/json' })
end

-- Health: the client face carries these out (phase 4); the events fire here for server scripts
Core.Player = {
    Heal = function(src)
        TriggerClientEvent('MULTIcore:vorp:heal', src)
        TriggerEvent('vorp_core:Server:OnPlayerHeal', src)
    end,
    Revive = function(src)
        TriggerClientEvent('MULTIcore:vorp:revive', src)
        TriggerEvent('vorp_core:Server:OnPlayerRevive', src)
    end,
    -- coords (vector4) is optional; without it the player goes to the nearest MULTIConfig.Vorp.RespawnPoints
    Respawn = function(src, coords)
        TriggerClientEvent('MULTIcore:vorp:respawn', src, coords)
        TriggerEvent('vorp_core:Server:OnPlayerRespawn', src)
    end,
}

-- Whitelist: not part of MULTIcore yet. The functions exist so scripts that call them don't fail.
Core.Whitelist = {
    getEntry = function() return nil end,
    whitelistUser = function() return false end,
    unWhitelistUser = function() return false end,
}

V.Core = Core

-- exports.vorp_core:GetCore() / ServerRpcCall(), and the old event form
MULTI.ExportAs('vorp_core', 'GetCore', function() return Core end)
MULTI.ExportAs('vorp_core', 'ServerRpcCall', function() return V.Callback end)
AddEventHandler('getCore', function(cb) if cb then cb(Core) end end)

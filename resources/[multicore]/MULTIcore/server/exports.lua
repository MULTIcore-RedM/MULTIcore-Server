-- Add or change (a) method(s) in the RSGCore.Functions table
local function SetMethod(methodName, handler)
    if type(methodName) ~= 'string' then
        return false, 'invalid_method_name'
    end

    RSGCore.Functions[methodName] = handler

    TriggerEvent('RSGCore:Server:UpdateObject')

    return true, 'success'
end

RSGCore.Functions.SetMethod = SetMethod
exports('SetMethod', SetMethod)

-- Add or change (a) field(s) in the RSGCore table
local function SetField(fieldName, data)
    if type(fieldName) ~= 'string' then
        return false, 'invalid_field_name'
    end

    RSGCore[fieldName] = data

    TriggerEvent('RSGCore:Server:UpdateObject')

    return true, 'success'
end

RSGCore.Functions.SetField = SetField
exports('SetField', SetField)

-- Grade keys are text in RSG ('0', '1' ...). Scripts often add jobs with number keys ([0], [1] ...),
-- which the job menus and SetJob could not find ("no such grade"). Turn them into text keys, and give
-- a job with no grades a grade 0, so every job can be set.
local function FixGrades(job)
    if type(job) ~= 'table' then return job end
    if type(job.grades) ~= 'table' then job.grades = {} end
    local fixed = {}
    for k, g in pairs(job.grades) do
        local key = tonumber(k) and tostring(math.floor(tonumber(k))) or k
        if fixed[key] == nil or type(k) == 'string' then fixed[key] = g end
    end
    if next(fixed) == nil then fixed['0'] = { name = 'Grade 0', payment = 0 } end
    job.grades = fixed
    return job
end

-- Single add job function which should only be used if you planning on adding a single job
local function AddJob(jobName, job)
    if type(jobName) ~= 'string' then
        return false, 'invalid_job_name'
    end

    if RSGCore.Shared.Jobs[jobName] then
        return false, 'job_exists'
    end

    job = FixGrades(job)
    RSGCore.Shared.Jobs[jobName] = job

    TriggerClientEvent('RSGCore:Client:OnSharedUpdate', -1, 'Jobs', jobName, job)
    TriggerEvent('RSGCore:Server:UpdateObject')
    return true, 'success'
end

RSGCore.Functions.AddJob = AddJob
exports('AddJob', AddJob)

-- Multiple Add Jobs
local function AddJobs(jobs)
    local shouldContinue = true
    local message = 'success'
    local errorItem = nil

    for key, value in pairs(jobs) do
        if type(key) ~= 'string' then
            message = 'invalid_job_name'
            shouldContinue = false
            errorItem = jobs[key]
            break
        end

        if RSGCore.Shared.Jobs[key] then
            message = 'job_exists'
            shouldContinue = false
            errorItem = jobs[key]
            break
        end

        jobs[key] = FixGrades(value)
        RSGCore.Shared.Jobs[key] = jobs[key]
    end

    if not shouldContinue then return false, message, errorItem end
    TriggerClientEvent('RSGCore:Client:OnSharedUpdateMultiple', -1, 'Jobs', jobs)
    TriggerEvent('RSGCore:Server:UpdateObject')
    return true, message, nil
end

RSGCore.Functions.AddJobs = AddJobs
exports('AddJobs', AddJobs)

-- Single Remove Job
local function RemoveJob(jobName)
    if type(jobName) ~= 'string' then
        return false, 'invalid_job_name'
    end

    if not RSGCore.Shared.Jobs[jobName] then
        return false, 'job_not_exists'
    end

    RSGCore.Shared.Jobs[jobName] = nil

    TriggerClientEvent('RSGCore:Client:OnSharedUpdate', -1, 'Jobs', jobName, nil)
    TriggerEvent('RSGCore:Server:UpdateObject')
    return true, 'success'
end

RSGCore.Functions.RemoveJob = RemoveJob
exports('RemoveJob', RemoveJob)

-- Single Update Job
local function UpdateJob(jobName, job)
    if type(jobName) ~= 'string' then
        return false, 'invalid_job_name'
    end

    if not RSGCore.Shared.Jobs[jobName] then
        return false, 'job_not_exists'
    end

    job = FixGrades(job)
    RSGCore.Shared.Jobs[jobName] = job

    TriggerClientEvent('RSGCore:Client:OnSharedUpdate', -1, 'Jobs', jobName, job)
    TriggerEvent('RSGCore:Server:UpdateObject')
    return true, 'success'
end

RSGCore.Functions.UpdateJob = UpdateJob
exports('UpdateJob', UpdateJob)

-- Item changes: RSGCore.Shared.Items is updated at once, but telling the clients and firing
-- RSGCore:Server:UpdateObject is held to the next tick, so a burst of AddItem calls at startup
-- (hundreds of items from other resources) sends one client update and one UpdateObject instead of
-- one per item.
local pendingItems, flushQueued, objQueued = nil, false, false

local function flushShared()
    flushQueued = false
    local items = pendingItems
    pendingItems = nil
    if items and next(items) then
        TriggerClientEvent('RSGCore:Client:OnSharedUpdateMultiple', -1, 'Items', items)
    end
    if objQueued then
        objQueued = false
        TriggerEvent('RSGCore:Server:UpdateObject')
    end
end

local function queueFlush()
    objQueued = true
    if not flushQueued then
        flushQueued = true
        SetTimeout(0, flushShared)
    end
end

local function queueItem(itemName, item)
    pendingItems = pendingItems or {}
    pendingItems[itemName] = item
    queueFlush()
end

-- Single add item
local function AddItem(itemName, item)
    if type(itemName) ~= 'string' then
        return false, 'invalid_item_name'
    end

    if RSGCore.Shared.Items[itemName] then
        return false, 'item_exists'
    end

    RSGCore.Shared.Items[itemName] = item

    queueItem(itemName, item)
    return true, 'success'
end

RSGCore.Functions.AddItem = AddItem
exports('AddItem', AddItem)

-- Single update item
local function UpdateItem(itemName, item)
    if type(itemName) ~= 'string' then
        return false, 'invalid_item_name'
    end
    if not RSGCore.Shared.Items[itemName] then
        return false, 'item_not_exists'
    end
    RSGCore.Shared.Items[itemName] = item
    queueItem(itemName, item)
    return true, 'success'
end

RSGCore.Functions.UpdateItem = UpdateItem
exports('UpdateItem', UpdateItem)

-- Multiple Add Items
local function AddItems(items)
    -- check every item first, then add them all: a failed call changes nothing (before 0.2.0 the
    -- items checked before the bad one were stored but never sent to the clients)
    for key in pairs(items) do
        if type(key) ~= 'string' then return false, 'invalid_item_name', items[key] end
        if RSGCore.Shared.Items[key] then return false, 'item_exists', items[key] end
    end

    for key, value in pairs(items) do
        RSGCore.Shared.Items[key] = value
        queueItem(key, value)
    end
    return true, 'success', nil
end

RSGCore.Functions.AddItems = AddItems
exports('AddItems', AddItems)

-- Single Remove Item
local function RemoveItem(itemName)
    if type(itemName) ~= 'string' then
        return false, 'invalid_item_name'
    end

    if not RSGCore.Shared.Items[itemName] then
        return false, 'item_not_exists'
    end

    RSGCore.Shared.Items[itemName] = nil

    -- an add / update of this item still waiting for the next tick must not reach the clients after the removal
    if pendingItems then pendingItems[itemName] = nil end
    TriggerClientEvent('RSGCore:Client:OnSharedUpdate', -1, 'Items', itemName, nil)
    queueFlush()
    return true, 'success'
end

RSGCore.Functions.RemoveItem = RemoveItem
exports('RemoveItem', RemoveItem)

-- Single Add Gang
local function AddGang(gangName, gang)
    if type(gangName) ~= 'string' then
        return false, 'invalid_gang_name'
    end

    if RSGCore.Shared.Gangs[gangName] then
        return false, 'gang_exists'
    end

    RSGCore.Shared.Gangs[gangName] = gang

    TriggerClientEvent('RSGCore:Client:OnSharedUpdate', -1, 'Gangs', gangName, gang)
    TriggerEvent('RSGCore:Server:UpdateObject')
    return true, 'success'
end

RSGCore.Functions.AddGang = AddGang
exports('AddGang', AddGang)

-- Multiple Add Gangs
local function AddGangs(gangs)
    local shouldContinue = true
    local message = 'success'
    local errorItem = nil

    for key, value in pairs(gangs) do
        if type(key) ~= 'string' then
            message = 'invalid_gang_name'
            shouldContinue = false
            errorItem = gangs[key]
            break
        end

        if RSGCore.Shared.Gangs[key] then
            message = 'gang_exists'
            shouldContinue = false
            errorItem = gangs[key]
            break
        end

        RSGCore.Shared.Gangs[key] = value
    end

    if not shouldContinue then return false, message, errorItem end
    TriggerClientEvent('RSGCore:Client:OnSharedUpdateMultiple', -1, 'Gangs', gangs)
    TriggerEvent('RSGCore:Server:UpdateObject')
    return true, message, nil
end

RSGCore.Functions.AddGangs = AddGangs
exports('AddGangs', AddGangs)

-- Single Remove Gang
local function RemoveGang(gangName)
    if type(gangName) ~= 'string' then
        return false, 'invalid_gang_name'
    end

    if not RSGCore.Shared.Gangs[gangName] then
        return false, 'gang_not_exists'
    end

    RSGCore.Shared.Gangs[gangName] = nil

    TriggerClientEvent('RSGCore:Client:OnSharedUpdate', -1, 'Gangs', gangName, nil)
    TriggerEvent('RSGCore:Server:UpdateObject')
    return true, 'success'
end

RSGCore.Functions.RemoveGang = RemoveGang
exports('RemoveGang', RemoveGang)

-- Single Update Gang
local function UpdateGang(gangName, gang)
    if type(gangName) ~= 'string' then
        return false, 'invalid_gang_name'
    end

    if not RSGCore.Shared.Gangs[gangName] then
        return false, 'gang_not_exists'
    end

    RSGCore.Shared.Gangs[gangName] = gang

    TriggerClientEvent('RSGCore:Client:OnSharedUpdate', -1, 'Gangs', gangName, gang)
    TriggerEvent('RSGCore:Server:UpdateObject')
    return true, 'success'
end

RSGCore.Functions.UpdateGang = UpdateGang
exports('UpdateGang', UpdateGang)

local resourceName = GetCurrentResourceName()
local function GetCoreVersion(InvokingResource)
    local resourceVersion = GetResourceMetadata(resourceName, 'version')
    if InvokingResource and InvokingResource ~= '' then
        print(('%s called rsgcore version check: %s'):format(InvokingResource or 'Unknown Resource', resourceVersion))
    end
    return resourceVersion
end

RSGCore.Functions.GetCoreVersion = GetCoreVersion
exports('GetCoreVersion', GetCoreVersion)

local function ExploitBan(playerId, origin)
    local name = GetPlayerName(playerId) or ('ID ' .. tostring(playerId))
    MySQL.insert('INSERT INTO bans (name, license, discord, ip, reason, expire, bannedby) VALUES (?, ?, ?, ?, ?, ?, ?)', {
        name,
        RSGCore.Functions.GetIdentifier(playerId, 'license'),
        RSGCore.Functions.GetIdentifier(playerId, 'discord'),
        RSGCore.Functions.GetIdentifier(playerId, 'ip'),
        origin,
        2147483647,
        'Anti Cheat'
    })
    DropPlayer(playerId, Lang:t('info.exploit_banned', { discord = RSGCore.Config.Server.Discord }))
    TriggerEvent('rsg-log:server:CreateLog', 'anticheat', 'Anti-Cheat', 'red', name .. ' has been banned for exploiting ' .. origin, true)
end

exports('ExploitBan', ExploitBan)

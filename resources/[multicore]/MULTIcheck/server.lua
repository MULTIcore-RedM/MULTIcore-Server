-- MULTIcheck: runs a few seconds after the server has started every resource, and again with
-- `multicheck` in the server console. It only reads and prints; it changes nothing.

local NEED_CORE = '0.2.1'   -- the MULTIcore version this download ships with

local problems = {}
local function bad(text) problems[#problems + 1] = text end

local function verNum(v)
    local a, b, c = tostring(v or ''):match('(%d+)%.(%d+)%.?(%d*)')
    if not a then return 0 end
    return tonumber(a) * 10000 + tonumber(b) * 100 + (tonumber(c) or 0)
end

local function path(name)
    local p = GetResourcePath(name)
    if not p or p == '' then return nil end
    return (p:gsub(string.char(92), "/"))
end

local function needStarted(name, where)
    local state = GetResourceState(name)
    if state == 'started' then return true end
    if state == 'missing' then
        bad(('%s was not found. Copy the %s folder from the download into your server. It must sit inside resources/ or inside a [bracket] folder in resources/, not in a folder without brackets.'):format(name, where))
    else
        bad(('%s is there but not running (%s). Check that server.cfg has "ensure %s" (see server.cfg.example for the order), then scroll up in the console to the first red line that mentions %s: that is why it did not start.'):format(name, state, name, name))
    end
    return false
end

local function run()
    problems = {}

    local base = needStarted('oxmysql', 'resources/[standalone]/oxmysql')
    local lib  = needStarted('ox_lib', 'resources/[standalone]/ox_lib')
    if not base and GetResourceState('oxmysql') ~= 'missing' then
        bad(('oxmysql did not start. The usual reason is an old server version (this one is %s): oxmysql needs a current one. Download the latest recommended server build (artifact) for your system, replace your server files with it (the folder with FXServer.exe, not your resources), then restart. An end-of-life version also stops players joining from the server list.'):format(GetConvar('version', '?')))
    end
    if GetConvar('onesync', 'off') == 'off' then
        bad('OneSync is off. ox_lib needs it, and MULTIcore needs ox_lib. txAdmin: Settings > FXServer > OneSync "On". Without txAdmin: start the server with +set onesync on.')
    end

    local core = needStarted('MULTIcore', 'resources/[multicore]/MULTIcore')
    if not core and (not base or not lib) then
        bad('MULTIcore needs oxmysql and ox_lib running first. Fix those and MULTIcore starts too.')
    end

    if core then
        local v = GetResourceMetadata('MULTIcore', 'version', 0)
        if verNum(v) < verNum(NEED_CORE) then
            bad(('MULTIcore is version %s, this download has %s. An old copy is still running from %s. Replace that folder with the new one (and remove any second MULTIcore folder).'):format(tostring(v), NEED_CORE, path('MULTIcore') or '?'))
        end

        -- vorp_core and redem_roleplay are answered by MULTIcore itself (provide in its fxmanifest).
        for _, name in ipairs({ 'vorp_core', 'redem_roleplay' }) do
            local p = path(name)
            if p and p ~= path('MULTIcore') then
                bad(('A separate %s folder is in your server at %s. It takes the name away from MULTIcore, so scripts cannot find it. Delete that folder and any "ensure %s" line: MULTIcore is %s.'):format(name, p, name, name))
            elseif GetResourceState(name) ~= 'started' then
                bad(('%s does not answer although MULTIcore runs. Send the console from the top to MULTIcore support.'):format(name))
            end
        end

        local ok = pcall(function() return exports.vorp_core:GetCore() end)
        if not ok then
            bad('exports.vorp_core:GetCore() does not answer. MULTIcore stopped with an error while starting: scroll up to the first red [script:MULTIcore] line.')
        end
    end

    -- rsg-core must be the small stand-in from [multicore], started right after MULTIcore.
    if needStarted('rsg-core', 'resources/[multicore]/rsg-core') then
        local author = GetResourceMetadata('rsg-core', 'author', 0) or ''
        if not author:find('RINGO') then
            bad(('The rsg-core at %s is the real RSG core, not the MULTIcore stand-in. Delete it and copy resources/[multicore]/rsg-core from the download instead.'):format(path('rsg-core') or '?'))
        end
    end

    if #problems == 0 then
        print(('^2[MULTIcheck] All good: oxmysql, ox_lib, MULTIcore %s, rsg-core and vorp_core are running.^7'):format(GetResourceMetadata('MULTIcore', 'version', 0) or '?'))
        return
    end
    print('^1[MULTIcheck] ======================================================================^7')
    print(('^1[MULTIcheck] %d problem(s) found. Fix them from the top, then restart the server.^7'):format(#problems))
    for i, text in ipairs(problems) do
        print(('^3[MULTIcheck] %d. %s^7'):format(i, text))
    end
    print(('^1[MULTIcheck] Server build %s. Type multicheck in this console to check again.^7'):format(GetConvar('version', '?')))
    print('^1[MULTIcheck] ======================================================================^7')
end

CreateThread(function()
    Wait(10000)   -- let server.cfg finish starting everything
    run()
end)

RegisterCommand('multicheck', function(source)
    if source ~= 0 then return end   -- server console only
    run()
end, true)

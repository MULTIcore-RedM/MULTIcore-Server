-- ============================================================
-- MULTIcore :: RSG v3 settings (shared)
-- RSG v3 scripts read a few RSGConfig tables that rsg-core 2.x did not
-- have. Each one is filled in here only where config.lua does not set it
-- (a whole table, or a single key inside one), so a value written in
-- config.lua always wins. Values from rsg-core 3.8.1 (GPL v3).
-- RSGConfig.Ragdoll stays off: MULTIemotes has the ragdoll key, and a
-- second one would clash.
-- ============================================================

local defaults = {
    -- death and kill events (RSGCore:Server:OnPlayerDeath / OnPlayerKilled, export GetLastDeath)
    Death = {
        Enabled = true,
        MaxKillDistance = 500.0,    -- metres between victim and claimed killer
        RequireKillerConfirm = true, -- the killer's own client must confirm the kill
        ConfirmTimeout = 3000,      -- ms to wait for the killer's client
        MinSecondsBetween = 8,      -- ignore repeat reports from the same victim inside this window
    },
    -- read by RSG v3 scripts only: MULTIcore's notifications are set in config_notify.lua
    Notify = {
        Position = 'top-right',
        Duration = 5000,
        MaxVisible = 5,
        Sound = true,
    },
    -- RSGCore.Functions.ProgressBar / ProgressCircle (drawn by MULTIcore's own progress bar)
    Progress = {
        CancelKey = 0x8CC9CD42,     -- X
        CancelLabel = 'X',
    },
    Limits = {
        DutyCooldownMs = 2000,
        SpawnPermission = 'admin',
        SpawnCooldownMs = 5000,
        SpawnMaxDistance = 50.0,
        MeCooldownMs = 2000,
        OocCooldownMs = 2000,
        OocRange = 20.0,
    },
    -- ragdoll toggle: off, MULTIemotes has it (exports['rsg-core']:IsRagdolling() asks MULTIemotes)
    Ragdoll = {
        Enabled = false,
        Command = 'ragdoll',
        UseKeyMapping = true,
        Key = '',
        MaxDuration = 10000,
        MinDuration = 1000,
        Cooldown = 5000,
        ClearTasks = true,
        DetachFromObjects = true,
        Unfreeze = false,
        ResetInvBusy = true,
        AllowMounted = false,
    },
    -- character playtime (exports['rsg-core']:GetPlaytime): counted in the VORP face's hours
    Playtime = { Enabled = true },
    Ban = {
        CheckDiscord = true,
        CheckIP = false,
    },
    AdminLogChannel = 'admin',      -- rsg-log channel for exports['rsg-core']:AdminLog
}

for key, value in pairs(defaults) do
    local current = RSGConfig[key]
    if current == nil then
        RSGConfig[key] = value
    elseif type(current) == 'table' and type(value) == 'table' then
        for k, v in pairs(value) do
            if current[k] == nil then current[k] = v end
        end
    end
end

-- MULTIhud client: the minimap only shows while the player carries a compass (Config.MapItem).
--
-- Natives (femga natives.json):
--   DISPLAY_RADAR 0x1B3DA717B9AFF828 (BOOL toggle) - "If Minimap / Radar should be displayed."
-- Items are counted with MULTIcore's client API (exports.MULTIcore:CountItem -> MULTIinventory's satchel cache);
-- display only, nothing is taken or given here. Without an inventory running the minimap is left alone.
-- Other scripts (character select, menus, handcuffs) also switch the radar; while the player has no compass this
-- turns it off again every second, and it only turns it back on once, when a compass is picked up.

local M = Config.MapItem or {}
-- Mode: 'normal' | 'item' | 'off' (an older config with Enabled = true means 'item')
local mode = tostring(M.Mode or (M.Enabled and 'item') or 'normal'):lower()
if mode ~= 'item' and mode ~= 'off' then return end

if mode == 'off' then
    -- no minimap for anyone; other scripts switch the radar back on, so keep it off
    CreateThread(function()
        while true do
            Wait(1000)
            if Hud.loggedIn then DisplayRadar(false) end
        end
    end)
    AddEventHandler('onResourceStop', function(res)
        if res == GetCurrentResourceName() then DisplayRadar(true) end
    end)
    exports('HasMapItem', function() return false end)
    return
end

local items = {}
for _, name in ipairs(type(M.Items) == 'table' and M.Items or { M.Items }) do
    if type(name) == 'string' and name ~= '' then items[#items + 1] = name end
end
if #items == 0 then return end

local hasMap = nil        -- nil = not known yet
local hiddenByUs = false
local recount = true      -- count the satchel on the next pass

---true / false, or nil when no inventory can be asked
local function carries()
    if GetResourceState('MULTIinventory') ~= 'started' then return nil end
    for i = 1, #items do
        local ok, n = pcall(function() return exports.MULTIcore:CountItem(items[i]) end)
        if not ok then return nil end
        if (tonumber(n) or 0) > 0 then return true end
    end
    return false
end

-- the satchel changed: count again soon
AddEventHandler('MULTIinventory:client:synced', function() recount = true end)
AddEventHandler('MULTIinventory:client:delta', function() recount = true end)

CreateThread(function()
    local nextCount = 0
    while true do
        Wait(1000)
        if Hud.loggedIn then
            local now = GetGameTimer()
            if recount or now >= nextCount then
                recount = false
                nextCount = now + (M.CheckMs or 3000)
                local has = carries()
                if has ~= nil and has ~= hasMap then
                    local before = hasMap
                    hasMap = has
                    if has then
                        if hiddenByUs then DisplayRadar(true) end
                        hiddenByUs = false
                        if M.Notify and before == false then exports.MULTIcore:Notify(_L('map_back'), 'info') end
                    elseif M.Notify then
                        exports.MULTIcore:Notify(_L('map_no_compass'), 'info')
                    end
                end
            end
            if hasMap == false then
                DisplayRadar(false)
                hiddenByUs = true
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and hiddenByUs then DisplayRadar(true) end
end)

-- client export: exports.MULTIhud:HasMapItem() -> true / false / nil (not known yet)
exports('HasMapItem', function() return hasMap end)

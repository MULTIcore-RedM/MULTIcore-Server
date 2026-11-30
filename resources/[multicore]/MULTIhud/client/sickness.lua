-- MULTIhud client: what being sick does (Config.Sickness). Whether the character is sick is decided on the
-- server (server/sickness.lua) and arrives in the state bag as 'hudSick' (seconds left, -1 = until cured).
--
-- Natives (femga natives.json):
--   TASK_PLAY_EMOTE_WITH_HASH 0xB31A277C1AC7B7FF (ped, emoteType, playbackMode, emote, isSecondaryTask,
--                              canBreakOut, disableEarlyOutAnimTag, ignoreInvalidMainTask, destroyProps)
--       eEmoteType EMOTE_TYPE_REACT = 0, eEmotePlaybackMode EMOTE_PM_UPPERBODY = 0 (from the native's comment)
--   _CHANGE_PED_STAMINA, _GET/_SET_ATTRIBUTE_CORE_VALUE: see HudN in client/main.lua
-- Emote names: joaat('KIT_EMOTE_REACTION_HURL_1') = -1118911493 ("Gag") and joaat('KIT_EMOTE_REACTION_HANGOVER_1')
-- = -78874669 are both in redm-info emotes.lua. No cough or sneeze animation exists in the local game data.

local S = Config.Sickness or {}
local N_PLAY_EMOTE = 0xB31A277C1AC7B7FF

local function sickLeft() return tonumber(LocalPlayer.state.hudSick) or 0 end
function Hud.IsSick() return sickLeft() ~= 0 end

RegisterNetEvent('MULTIhud:client:sickness', function(what)
    if not S.Notify then return end
    if what == 'start' then
        exports.MULTIcore:Notify(_L('sick_start'), 'warning')
    elseif what == 'warn' then
        exports.MULTIcore:Notify(_L('sick_warn'), 'warning')
    elseif what == 'cured' then
        exports.MULTIcore:Notify(_L('sick_cured'), 'success')
    end
end)

local function canAct(ped)
    if IsEntityDead(ped) or LocalPlayer.state.isdead then return false end
    if IsPedOnMount(ped) or IsPedInAnyVehicle(ped, false) then return false end
    if IsPedSwimming(ped) or IsPedRagdoll(ped) or IsPedShooting(ped) then return false end
    if IsPlayerFreeAiming(PlayerId()) then return false end
    return true
end

if S.Enabled then
    -- health / stamina drain
    CreateThread(function()
        while true do
            Wait(math.max(5, S.IntervalSeconds or 20) * 1000)
            if Hud.loggedIn and Hud.IsSick() then
                local ped = PlayerPedId()
                if not IsEntityDead(ped) and not LocalPlayer.state.isdead then
                    local hp = GetEntityHealth(ped)
                    local floor = S.MinHealth or 30
                    if (S.HealthDrain or 0) > 0 and hp > floor then
                        SetEntityHealth(ped, math.max(floor, hp - S.HealthDrain), 0)
                    end
                    if (S.StaminaDrain or 0) > 0 then
                        Citizen.InvokeNative(HudN.CHANGE_PED_STAMINA, ped, -(S.StaminaDrain + 0.0))
                    end
                    if (S.HealthCoreDrain or 0) > 0 then
                        local c = Hud.Core(ped, HudCore.HEALTH) - S.HealthCoreDrain
                        Citizen.InvokeNative(HudN.SET_ATTRIBUTE_CORE_VALUE, ped, HudCore.HEALTH, math.max(0, c))
                    end
                    if (S.StaminaCoreDrain or 0) > 0 then
                        local c = Hud.Core(ped, HudCore.STAMINA) - S.StaminaCoreDrain
                        Citizen.InvokeNative(HudN.SET_ATTRIBUTE_CORE_VALUE, ped, HudCore.STAMINA, math.max(0, c))
                    end
                end
            end
        end
    end)

    -- now and then a gag / sore-head emote (upper body, so walking goes on)
    local emotes = type(S.Emotes) == 'table' and S.Emotes or {}
    if #emotes > 0 then
        CreateThread(function()
            local span = type(S.EmoteEverySeconds) == 'table' and S.EmoteEverySeconds or { 120, 240 }
            local lo = math.max(10, tonumber(span[1]) or 120)
            local hi = math.max(lo, tonumber(span[2]) or lo)
            while true do
                Wait(math.random(lo, hi) * 1000)
                if Hud.loggedIn and Hud.IsSick() then
                    local ped = PlayerPedId()
                    if canAct(ped) then
                        local name = emotes[math.random(1, #emotes)]
                        Citizen.InvokeNative(N_PLAY_EMOTE, ped, 0, 0, joaat(name), true, true, false, false, false)
                    end
                end
            end
        end)
    end
end

---------------------------------------------------------------------------
-- client exports
--   exports.MULTIhud:IsSick()      -> bool
--   exports.MULTIhud:GetSickness() -> seconds left (-1 = until cured, 0 = healthy)
---------------------------------------------------------------------------
exports('IsSick', function() return Hud.IsSick() end)
exports('GetSickness', function() return sickLeft() end)

-- MULTIhud client: hide the aiming dot (reticle) and the hit / kill cross (Config.Crosshair).
--
-- UNVERIFIED: RDR2 has no native that hides only the reticle. What exists (femga natives.json):
--   _ENABLE_HUD_CONTEXT_THIS_FRAME  0xC9CAEAEEC1256E54 (Hash context) - applies one HUD context for this frame
--   _GET_HUD_VISIBILITY_SLOT_STATE  0x7EC0D68233E391AC (int slot) -> int; the slot number of the reticle
--                                   (18 here) is UNVERIFIED: the enum (eHudVisibilitySlotType) is not in the local data
--   IS_PLAYER_FREE_AIMING 0x936F967D4BE1CE9D, IS_AIM_CAM_ACTIVE 0x698F456FB909E077, IS_PED_SHOOTING 0x34616828CD07F1A1
-- HUD context names: redm-info hud.lua. Which one hides the reticle is found in game with /crosshairprobe and then
-- written in Config.Crosshair.Contexts. With no contexts set nothing is hidden and /crosshair says so.
-- The per-frame loop only runs while the player has a gun in hand; unarmed it looks twice a second.

local C = Config.Crosshair or {}
if not C.Enabled then return end

local N_CTX_THIS_FRAME = 0xC9CAEAEEC1256E54
local N_SLOT_STATE = 0x7EC0D68233E391AC
local SLOT_RETICLE = 18   -- UNVERIFIED (see above)
local KVP = 'multihud_crosshair'   -- 0 / missing = server default, 1 = hidden, 2 = shown
local UNARMED = joaat('WEAPON_UNARMED')

local function hashOf(v)
    if type(v) == 'number' then return math.tointeger(v) or v end
    if type(v) == 'string' and v ~= '' then
        if v:match('^0[xX]%x+$') then return tonumber(v) end
        return joaat(v)
    end
    return nil
end

local contexts = {}
for _, c in ipairs(type(C.Contexts) == 'table' and C.Contexts or {}) do
    local h = hashOf(c)
    if h then contexts[#contexts + 1] = h end
end

local pref = GetResourceKvpInt(KVP)

---what is hidden now: dot, hitMarker
local function wanted()
    if pref == 1 then return true, true end
    if pref == 2 then return false, false end
    return C.HideDot == true, C.HideHitMarker == true
end

local function armed(ped)
    local _, wep = GetCurrentPedWeapon(ped, true, 0, false)
    return wep ~= nil and wep ~= 0 and wep ~= UNARMED
end

local function aiming()
    return IsPlayerFreeAiming(PlayerId()) or IsAimCamActive()
end

local probing = false

---one frame (exposed for tests): returns true when the contexts were applied
function Hud.CrosshairFrame(state, ped, now)
    local dot, hit = wanted()
    if hit and IsPedShooting(ped) then state.shotUntil = now + math.max(100, tonumber(C.HitMarkerMs) or 1200) end
    if (dot and aiming()) or (hit and now < (state.shotUntil or 0)) then
        for i = 1, #contexts do Citizen.InvokeNative(N_CTX_THIS_FRAME, contexts[i]) end
        return true
    end
    return false
end

CreateThread(function()
    local state = { shotUntil = 0 }
    while true do
        local dot, hit = wanted()
        local ped = PlayerPedId()
        if probing or #contexts == 0 or not (dot or hit) or not Hud.loggedIn or not armed(ped) then
            Wait(500)
        else
            Hud.CrosshairFrame(state, ped, GetGameTimer())
            Wait(0)
        end
    end
end)

if C.Command then
    RegisterCommand(C.Command, function()
        if #contexts == 0 then
            exports.MULTIcore:Notify(_L('crosshair_unavailable'), 'info')
            return
        end
        local dot, hit = wanted()
        pref = (dot or hit) and 2 or 1
        SetResourceKvpInt(KVP, pref)
        exports.MULTIcore:Notify(_L(pref == 1 and 'crosshair_hidden' or 'crosshair_shown'), 'info')
    end, false)
end

---------------------------------------------------------------------------
-- /crosshairprobe: set-up helper. Aim a gun at nothing and keep aiming; every HUD context is applied for a few
-- frames and the ones that change the reticle slot state are printed to the F8 console (developer tool, English).
---------------------------------------------------------------------------
local ALL = {
    'HUD_CTX_CODE_TOOLS', 'HUD_CTX_CRAFTING_SEQUENCE', 'HUD_CTX_FADED_GAMEPLAY', 'HUD_CTX_FIREFIGHT_CUTSCENE',
    'HUD_CTX_FISHING', 'HUD_CTX_GOLD_CURRENCY_CHANGE', 'HUD_CTX_HACK_RADAR_FORCE_HIDE', 'HUD_CTX_HONOR_SHOW',
    'HUD_CTX_IN_CAMP_WARDROBE', 'HUD_CTX_IN_CAMP_WITH_SUPPLIES', 'HUD_CTX_IN_CATALOGUE_SHOP_MENU',
    'HUD_CTX_IN_COMBAT_RESTRICTED_SHOP', 'HUD_CTX_IN_FAST_TRAVEL_MENU', 'HUD_CTX_IN_GUARMA_AND_BROKE',
    'HUD_CTX_IN_LOBBY', 'HUD_CTX_IN_MINIGAME', 'HUD_CTX_IN_MINIGAME_POKER_INTRO', 'HUD_CTX_IN_MINIGAME_POKER_OUTRO',
    'HUD_CTX_IN_MISSION_CUTSCENE', 'HUD_CTX_IN_MP_GAME_MODE', 'HUD_CTX_IN_MP_TUTORIAL_CUTSCENE',
    'HUD_CTX_IN_PLAYER_CAMP', 'HUD_CTX_IN_QUICK_TIME_EVENT', 'HUD_CTX_IN_RESPAWN', 'HUD_CTX_IN_SHOP',
    'HUD_CTX_INFINITE_AMMO', 'HUD_CTX_INFO_CARD', 'HUD_CTX_INPUT_REVEAL_HUD', 'HUD_CTX_INSPECT_ITEM',
    'HUD_CTX_ITEM_CONSUMPTION_DEADEYE', 'HUD_CTX_ITEM_CONSUMPTION_DEADEYE_CORE', 'HUD_CTX_ITEM_CONSUMPTION_HEALTH',
    'HUD_CTX_ITEM_CONSUMPTION_HEALTH_CORE', 'HUD_CTX_ITEM_CONSUMPTION_HORSE_HEALTH',
    'HUD_CTX_ITEM_CONSUMPTION_HORSE_HEALTH_CORE', 'HUD_CTX_ITEM_CONSUMPTION_HORSE_STAMINA',
    'HUD_CTX_ITEM_CONSUMPTION_HORSE_STAMINA_CORE', 'HUD_CTX_ITEM_CONSUMPTION_STAMINA',
    'HUD_CTX_ITEM_CONSUMPTION_STAMINA_CORE', 'HUD_CTX_LOBBY_TEAM_SELECT', 'HUD_CTX_MAYOR2_CUTSCENE_OBJECTIVES',
    'HUD_CTX_MINIGAME_SHOOTING', 'HUD_CTX_MISSION_CONTROLLER', 'HUD_CTX_MISSION_CONTROLLER_CUTSCENE',
    'HUD_CTX_MISSION_CONTROLLER_INTRO', 'HUD_CTX_MISSION_CONTROLLER_OUTRO', 'HUD_CTX_MISSION_CREATOR',
    'HUD_CTX_MISSION_CUTSCENE_WITH_RADAR', 'HUD_CTX_MP_MATCHMAKING_TRANSITION', 'HUD_CTX_MP_OUT_OF_AREA_BOUNDS',
    'HUD_CTX_MP_RACES', 'HUD_CTX_MP_SPECTATING', 'HUD_CTX_MP_UGC_PLAYER_OUTRO', 'HUD_CTX_NO_ALIVE_PLAYER_HORSE',
    'HUD_CTX_PLAYER_CAMERA_MODE', 'HUD_CTX_PROMPT_MONEY', 'HUD_CTX_RESTING_BY_FIRE', 'HUD_CTX_ROBBERY_ACTION',
    'HUD_CTX_SCRIPT_CME_CUTSCENE', 'HUD_CTX_SCRIPTED_IN_GAME_CUTSCENE', 'HUD_CTX_SCRIPTED_PLAYER_CONTROL_DISABLED',
    'HUD_CTX_SHARP_SHOOTER_EVENT', 'HUD_CTX_SHOP_OBJECTIVE', 'HUD_CTX_SKINNING_PROCESS', 'HUD_CTX_TITHING',
    'HUD_CTX_TITHING_NOGANG_CASH', 'HUD_CTX_TRANSLATE_OVERLAY',
}

local function slot()
    return Citizen.InvokeNative(N_SLOT_STATE, SLOT_RETICLE, Citizen.ResultAsInteger())
end

if C.ProbeCommand then
    RegisterCommand(C.ProbeCommand, function(_, args)
        if probing then return end
        probing = true
        CreateThread(function()
            local function say(s) print('[MULTIhud] ' .. s) end
            local one = args and args[1]
            say('crosshair probe: aim a gun at nothing and keep aiming...')
            local t = GetGameTimer() + 15000
            while not aiming() and GetGameTimer() < t do Wait(0) end
            if not aiming() then say('crosshair probe: you did not aim - stopped.') probing = false return end
            if one then
                say(('crosshair probe: holding %s for 10 s - look at the reticle, ammo and minimap.'):format(one))
                local h, stop = hashOf(one), GetGameTimer() + 10000
                while GetGameTimer() < stop do Citizen.InvokeNative(N_CTX_THIS_FRAME, h) Wait(0) end
                say('crosshair probe: done.')
                probing = false
                return
            end
            local base
            for _ = 1, 10 do base = slot() Wait(0) end
            say(('crosshair probe: reticle slot %d while aiming = %s'):format(SLOT_RETICLE, tostring(base)))
            local hits = {}
            for _, name in ipairs(ALL) do
                if not aiming() then say('crosshair probe: stopped aiming - stopped.') probing = false return end
                local h, changed = joaat(name), false
                for _ = 1, 6 do
                    Citizen.InvokeNative(N_CTX_THIS_FRAME, h)
                    Wait(0)
                    if slot() ~= base then changed = true end
                end
                if changed then hits[#hits + 1] = name end
                for _ = 1, 4 do Wait(0) end
            end
            if #hits == 0 then
                say('crosshair probe: no context changed the reticle slot. Try them one by one: /' .. C.ProbeCommand .. ' HUD_CTX_NAME')
            else
                say('crosshair probe: these change the reticle: ' .. table.concat(hits, ', '))
                say('Check one by eye with /' .. C.ProbeCommand .. ' <name>, then put it in Config.Crosshair.Contexts.')
            end
            probing = false
        end)
    end, false)
end

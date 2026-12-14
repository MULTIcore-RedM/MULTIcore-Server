-- ============================================================
-- MULTIinventory :: weapon damage
-- Applies Config.Weapons.damage to the local player: all guns, melee,
-- explosives and single weapons. 1.0 everywhere changes nothing.
-- ============================================================

local function num(v)
    v = tonumber(v)
    if not v or v < 0 then return 1.0 end
    return v + 0.0
end

local function applyDamage()
    local cfg = Config.Weapons and Config.Weapons.damage
    if type(cfg) ~= 'table' then return end
    local player = PlayerId()
    Citizen.InvokeNative(0x94D529F7B73D7A85, player, num(cfg.all))       -- SET_PLAYER_WEAPON_DAMAGE_MODIFIER
    Citizen.InvokeNative(0xE4CB5A3F18170381, player, num(cfg.melee))     -- SET_PLAYER_MELEE_WEAPON_DAMAGE_MODIFIER
    Citizen.InvokeNative(0x2D3ACE3DE0A2B622, player, num(cfg.explosive)) -- _SET_PLAYER_EXPLOSIVE_WEAPON_DAMAGE_MODIFIER
    for name, mult in pairs(cfg.perWeapon or {}) do
        if type(name) == 'string' then
            Citizen.InvokeNative(0xD04AD186CE8BB129, player, GetHashKey(name:upper()), num(mult)) -- SET_PLAYER_WEAPON_TYPE_DAMAGE_MODIFIER
        end
    end
end

AddEventHandler('RSGCore:Client:OnPlayerLoaded', function() SetTimeout(2000, applyDamage) end)
AddEventHandler('playerSpawned', function() SetTimeout(2000, applyDamage) end)
CreateThread(function()
    Wait(3000)
    applyDamage()  -- resource restart while a character is loaded
end)

fx_version 'cerulean'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
game 'rdr3'

lua54 'yes'

name 'MULTIhud'
author 'RINGO (RINGOscripting)'    -- founder of MULTIcore
description 'MULTIcore HUD and needs: health, stamina, hunger, thirst, stress, cleanliness, temperature (clothes and wet clothes), sickness, horse, money, voice, minimap compass, aiming dot. Stands in for vorp_metabolism and answers the rsg-hud events.'
version '0.2.1'
license 'GPL-3.0-or-later'

-- VORP food and drink scripts talk to vorp_metabolism; this resource answers in its place.
-- Do not run vorp_metabolism or rsg-hud on the same server.
provide 'vorp_metabolism'
provide 'rsg-hud'
provide 'redemrp_status'

shared_scripts {
    '@MULTIcore/shared/i18n.lua',  -- _L / _LT / _LCode
    'config.lua',
    'locales/*.lua',
}

client_scripts {
    'client/main.lua',     -- HUD: reads the game, sends to the NUI page
    'client/climate.lua',  -- felt temperature: clothes and wet clothes
    'client/needs.lua',    -- activity / shooting reports, starving effects
    'client/compat.lua',   -- vorp_metabolism events, rsg-hud events
    'client/sickness.lua', -- what being sick does (the server decides who is sick)
    'client/map.lua',      -- minimap needs a compass (Config.MapItem)
    'client/crosshair.lua',-- hide the aiming dot / hit marker (Config.Crosshair)
}

server_scripts {
    'server/needs.lua',    -- decay loop, writes through the RSGCore player metadata
    'server/sickness.lua', -- cold + wet clothes -> sick, cures, saved on the character
    'server/compat.lua',   -- rsg-hud server events, exports
    'server/redem.lua',    -- redemrp_status events
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/hud.css',
    'html/hud.js',
    'html/custom.css',
}

dependencies {
    'MULTItarget',   -- MULTIcore's target system (every MULTI script needs it)
    'MULTIcore',
}

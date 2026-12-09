fx_version 'cerulean'
game 'rdr3'
lua54 'yes'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'

name 'rsg-core'
author 'RINGO (RINGOscripting)'    -- founder of MULTIcore
description 'MULTIcore stand-in: holds the name rsg-core and the shared files RSG v3 scripts include (@rsg-core/shared/locale.lua ...). MULTIcore answers every rsg-core export and event.'
version '3.8.1'                    -- the rsg-core release the shared files below come from
license 'GPL-3.0-or-later'

-- Holds the name (GetResourceState, dependency, @rsg-core/... includes) while MULTIcore answers
-- every export and event under it (MULTIcore/shared/alias.lua). No scripts run here: the files
-- below run inside the resource that includes them. MULTIcore has no `provide 'rsg-core'`, so
-- `ensure rsg-core` starts this folder and a script's `dependency 'rsg-core'` finds it.
-- Start it right after MULTIcore, before any script that includes from it.

files {
    'shared/locale.lua',   -- shared_scripts { '@rsg-core/shared/locale.lua' } : locale('key') from the script's locales/*.json
    'shared/require.lua',  -- shared_scripts { '@rsg-core/shared/require.lua' } : require 'path.to.module'
    'shared/table.lua',    -- shared_scripts { '@rsg-core/shared/table.lua' } : table.type / clone / contains / wipe
    'client/zones.lua',    -- client_scripts { '@rsg-core/client/zones.lua' } : zones.sphere / box / poly
    'client/points.lua',   -- client_scripts { '@rsg-core/client/points.lua' } : points.new
}

dependencies {
    'MULTIcore',   -- answers every rsg-core export and event
}

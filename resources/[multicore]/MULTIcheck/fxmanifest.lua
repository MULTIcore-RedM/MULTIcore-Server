fx_version 'cerulean'
game 'rdr3'
lua54 'yes'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'

name 'MULTIcheck'
author 'RINGO (RINGOscripting)'    -- founder of MULTIcore
description 'Start-up check: says in plain words why MULTIcore, rsg-core or vorp_core is not running, and what to change.'
version '1.0.1'

-- No dependencies on purpose: it has to run even when MULTIcore cannot start.
server_script 'server.lua'

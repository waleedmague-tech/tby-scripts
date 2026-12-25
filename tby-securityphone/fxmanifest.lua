fx_version 'cerulean'
game 'gta5'
version '0.1.0'
description 'TBY Security Phone for Qbox'
dependencies { '/onesync', 'ox_lib', 'oxmysql', 'qbx_core', 'ox_inventory' }

shared_scripts { '@ox_lib/init.lua', 'config/settings.lua', 'shared/logic.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', 'server/store.lua', 'server/teams.lua', 'server/phone.lua' }
client_scripts { 'client/phone.lua', 'client/guards.lua' }

ui_page 'web/dist/index.html'
files { 'web/dist/index.html', 'web/dist/assets/*' }

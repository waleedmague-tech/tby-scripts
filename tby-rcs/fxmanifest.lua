fx_version("cerulean")
game("gta5")
lua54("yes")
name("TBY RCS")
author("TBY Scripts")
description("Persistent vehicle reaction control. Requires tby_lib from your TBY Scripts download package.")
version("2.0.0")
shared_scripts({
    "shared/dependency.lua",
    "@tby_lib/init.lua",
    "@ox_lib/init.lua",
    "configuration/advanced.lua",
    "config.lua",
})
client_scripts({
    "client/math.lua",
    "client/input.lua",
    "client/physics.lua",
    "client/assist.lua",
    "client/thrusters.lua",
    "client/main.lua",
    "client/items.lua",
    "client/effects.lua",
    "client/bootstrap.lua",
})
server_scripts({
    "@oxmysql/lib/MySQL.lua",
    "bridge/framework.lua",
    "bridge/custom_inventory.lua",
    "bridge/inventory.lua",
    "server/storage.lua",
    "server/installations.lua",
    "server/main.lua",
    "server/setup.lua",
})
ui_page("web/index.html")
files({ "web/index.html", "web/style.css", "web/app.js", "web/assets/*", "stream/*.ypt" })
dependencies({ "/onesync", "tby_lib", "ox_lib", "oxmysql" })
escrow_ignore({ "config.lua", "configuration/*.lua", "bridge/*.lua" })
dependency("/assetpacks")

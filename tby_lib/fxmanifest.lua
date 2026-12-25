fx_version("cerulean")
game("gta5")
lua54("yes")

name("TBY Library")
author("TBY Scripts")
description("Shared runtime and server service tickets for TBY resources")
version("1.0.0")

shared_script("shared/runtime.lua")
client_script("client/notifications.lua")
server_script("server/tickets.lua")
files({ "init.lua" })

-- The import must remain readable for other resources. Core implementations
-- remain eligible for Cfx Asset Escrow when the author uploads this resource.
escrow_ignore({ "init.lua", "installation/**" })
dependency("/assetpacks")

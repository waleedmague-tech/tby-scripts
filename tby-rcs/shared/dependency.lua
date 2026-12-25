-- Copy this file into each TBY resource as shared/dependency.lua.
-- Keep the hard dependency too: FiveM blocks a missing library before Lua runs.
local resource = GetCurrentResourceName()
TBY = TBY or {}
TBY.Ready = false

local function setupError(reason)
    local message = ([=[

========== TBY SCRIPTS - LIBRARY REQUIRED ==========
Resource: %s
%s

Download tby_lib from your TBY Scripts download package.
Put the tby_lib folder in your server's resources. Do not rename it.
In server.cfg, put: ensure tby_lib
Place that line BEFORE: ensure %s
In this script's fxmanifest.lua, keep: dependency 'tby_lib'
After installing it, refresh resources and restart this script.
==================================================
]=]):format(resource, reason, resource)
    print(message)
    if IsDuplicityVersion() then
        StopResource(resource)
    end
    error("TBY setup incomplete: tby_lib is required. Follow the instructions printed above.", 0)
end

local declared = false
for index = 0, GetNumResourceMetadata(resource, "dependency") - 1 do
    if GetResourceMetadata(resource, "dependency", index) == "tby_lib" then
        declared = true
        break
    end
end
if not declared then
    setupError("Missing manifest dependency: dependency 'tby_lib'.")
end
if GetResourceState("tby_lib") ~= "started" then
    setupError("The required tby_lib resource is missing or is not running.")
end
local ok, version = pcall(function()
    return exports.tby_lib:GetApiVersion()
end)
if not ok or version ~= 1 then
    setupError("The installed tby_lib is broken or incompatible. Download the API 1 release supplied with this script.")
end

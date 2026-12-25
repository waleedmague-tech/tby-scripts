-- Public import: shared_script '@tby_lib/init.lua'
-- Declare dependency 'tby_lib' in the consuming resource's manifest too.
local consumer = GetCurrentResourceName()
assert(consumer ~= "tby_lib", "Import tby_lib/init.lua in the consuming resource, not in the library itself.")

TBY = TBY or {}
TBY.Ready = false
assert(
    GetResourceState("tby_lib") == "started",
    ("[%s] Download tby_lib from your TBY Scripts package, put it in resources, add dependency 'tby_lib' to fxmanifest.lua and ensure tby_lib before this script in server.cfg."):format(
        consumer
    )
)
local ok, api = pcall(function()
    return exports.tby_lib:GetApiVersion()
end)
assert(
    ok and api == 1,
    ("[%s] Requires tby_lib API 1. Download the matching library from your TBY Scripts package; ensure tby_lib before this script and keep dependency 'tby_lib' in fxmanifest.lua."):format(
        consumer
    )
)
TBY.Ready = true
TBY.ApiVersion = api

if IsDuplicityVersion() then
    AddEventHandler("onResourceStop", function(name)
        if name == "tby_lib" then
            TBY.Ready = false
            print(
                ("[%s] tby_lib stopped; stopping this dependent resource. Start tby_lib, then this resource again."):format(
                    consumer
                )
            )
            StopResource(consumer)
        end
    end)
else
    AddEventHandler("onClientResourceStop", function(name)
        if name == "tby_lib" then
            TBY.Ready = false
            TriggerEvent("tby_lib:dependencyLost")
        end
    end)
end

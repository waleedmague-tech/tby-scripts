local working = false
local function notify(message)
    RCS.notify(tostring(message))
end
RegisterNetEvent("tby_rcs:notify", notify)
local function use(action, data)
    if working or RCS.servicing then
        return notify("Finish the current RCS service first.")
    end
    working = true
    local ok, result = xpcall(function()
        local service = lib.callback.await("tby_rcs:beginService", false, action, data and data.slot)
        if not service then
            return
        end
        local complete = lib.progressCircle({
            duration = service.duration,
            label = action == "install" and Config.Text.Installing or Config.Text.Removing,
            canCancel = true,
            disable = { move = true, car = true, combat = true },
        })
        if complete then
            TriggerServerEvent("tby_rcs:finishService", service.token)
        else
            TriggerServerEvent("tby_rcs:cancelService")
        end
    end, debug.traceback)
    if not ok then
        TriggerServerEvent("tby_rcs:cancelService")
        print("[tby_rcs] Item service error: " .. tostring(result))
        notify("Service unavailable. Please try again.")
    end
    working = false
end
exports("installModule", function(data)
    use("install", data)
end)
exports("removeModule", function(data)
    use("remove", data)
end)
RegisterNetEvent("tby_rcs:useItem", function(name, slot)
    if name == Config.Installation.ModuleItem then
        use("install", { slot = slot })
    elseif name == Config.Installation.ToolItem then
        use("remove", { slot = slot })
    end
end)
RegisterNetEvent("tby_rcs:serviceState", function(active)
    RCS.servicing = active == true
    if active then
        RCS.enabled = false
    end
end)
RegisterNetEvent("tby_rcs:serviceResult", function(success, message)
    RCS.servicing = false
    notify(message)
end)
AddEventHandler("onResourceStop", function(name)
    if name == GetCurrentResourceName() and working and lib.progressActive() then
        lib.cancelProgress()
    end
end)

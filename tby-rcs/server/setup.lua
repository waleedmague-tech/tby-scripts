local function diagnose()
    local B, S = TBYRCS.Bridge, TBYRCS.Storage
    local failed = 0
    local function check(ok, label, detail)
        if not ok then
            failed = failed + 1
        end
        print(("[tby_rcs] %s %s%s"):format(ok and "OK" or "FAIL", label, detail and (" - " .. tostring(detail)) or ""))
    end
    for _, name in ipairs({ "tby_lib", "ox_lib", "oxmysql" }) do
        check(GetResourceState(name) == "started", name)
    end
    check(B.ready, "Framework/inventory adapters", B.framework .. " / " .. B.inventory)
    check(S.ready, "Persistent storage", S.error or (S.profile and S.profile.vehicleTable))
    if S.ready then
        check(
            S.profile.idColumn ~= false,
            "Stable vehicle key",
            "Plate-only keys require explicit migration when plates change"
        )
    end
    for _, name in ipairs({ Config.Installation.ModuleItem, Config.Installation.ToolItem }) do
        local ok, item = pcall(function()
            if B.inventory == "ox_inventory" then
                return exports.ox_inventory:Items(name)
            end
            if B.framework == "qbcore" then
                return B.core.Shared.Items[name]
            end
            if B.framework == "esx" then
                return B.core.Items and B.core.Items[name]
            end
            return nil
        end)
        if B.inventory == "custom" or (B.inventory == "qs-inventory" and B.framework == "qbox") then
            print("[tby_rcs] CHECK inventory item registry manually: " .. name)
        else
            check(
                ok and type(item) == "table",
                "Item definition " .. name,
                "Import the matching installation/items/ snippet and reload the inventory"
            )
        end
    end
    for _, name in ipairs({ "InstallMs", "RemoveMs" }) do
        local ms = Config.Installation[name]
        check(
            type(ms) == "number" and ms >= 500 and ms <= 60000,
            "Service duration " .. name,
            "Use 500..60000 milliseconds"
        )
    end
    for _, name in ipairs({
        "web/index.html",
        "web/app.js",
        "web/style.css",
        "stream/trcs_l_nozzle_b66c87fd.ypt",
        "stream/trcs_l_cloud_3d3de559.ypt",
    }) do
        check(LoadResourceFile(GetCurrentResourceName(), name) ~= nil, "File " .. name)
    end
    print(("[tby_rcs] Setup check: %s failure(s). Run clean-server acceptance tests before launch."):format(failed))
    return failed
end
RegisterCommand("rcsdoctor", function(src)
    diagnose()
    local B, S = TBYRCS.Bridge, TBYRCS.Storage
    print(
        ("[tby_rcs] Framework: %s | Inventory: %s | Storage: %s"):format(
            B.framework,
            B.inventory,
            S.ready and "ready" or tostring(S.error)
        )
    )
    if src > 0 then
        TriggerClientEvent("tby_rcs:notify", src, "Setup details printed in the server console.")
    end
end, true)
CreateThread(function()
    Wait(5000)
    diagnose()
end)

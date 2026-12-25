local records, rates, active = {}, {}, {}
local S, I = TBYRCS.Storage, TBYRCS.Installations
local function finite(n)
    return type(n) == "number" and n == n and n >= 0 and n <= 1
end
local function vehicleFor(src, netId)
    if type(netId) ~= "number" or netId % 1 ~= 0 or netId <= 0 then
        return
    end
    local ped = GetPlayerPed(src)
    if ped == 0 then
        return
    end
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if vehicle == 0 or not DoesEntityExist(vehicle) or GetEntityType(vehicle) ~= 2 then
        return
    end
    if GetPedInVehicleSeat(vehicle, -1) ~= ped then
        return
    end
    if GetPlayerRoutingBucket(src) ~= GetEntityRoutingBucket(vehicle) then
        return
    end
    return vehicle
end
local function recordFor(vehicle)
    local record = records[vehicle]
    local identity = ("%s:%s"):format(GetEntityModel(vehicle), GetVehicleNumberPlateText(vehicle))
    if record and record.identity ~= identity then
        records[vehicle] = nil
        record = nil
    end
    if record and record.loading then
        return
    end
    if record and record.loaded and (record.installed or GetGameTimer() < (record.retryAt or 0)) then
        return record
    end
    record = record or { charge = 1.0, seq = 0, identity = identity }
    records[vehicle] = record
    record.loading = true
    local ok, reason = pcall(function()
        local saved = S.vehicle(vehicle)
        if not saved then
            record.vehicleId = nil
            record.installed = false
            record.retryAt = GetGameTimer() + 5000
            return
        end
        local installation = S.get(saved.id)
        record.vehicleId = saved.id
        record.installed = installation.installed
        record.charge = installation.charge
        record.revision = installation.revision
        record.savedAt = GetGameTimer()
        record.retryAt = GetGameTimer() + 5000
    end)
    record.loading = false
    record.loaded = ok
    if not ok then
        print("[tby_rcs] Installation lookup failed: " .. tostring(reason))
        return
    end
    if records[vehicle] ~= record or not DoesEntityExist(vehicle) then
        return
    end
    Entity(vehicle).state:set("tbyRcsInstalled", record.installed == true, true)
    return record
end
local function saveCharge(record)
    if record and record.installed and record.dirty and record.vehicleId then
        S.saveCharge(record.vehicleId, record.charge, record.revision)
        record.dirty = false
        record.savedAt = GetGameTimer()
    end
end
local function visualCommand(value)
    if value == nil then
        return { 0, 0, 0, 0, 0, 0 }
    end
    if type(value) ~= "table" then
        return
    end
    local command = {}
    for i = 1, 6 do
        local n = value[i]
        if type(n) ~= "number" or n ~= n or n < -1 or n > 1 then
            return
        end
        command[i] = n
    end
    return command
end
local function publish(vehicle, record, intensity, fx)
    record.seq = record.seq + 1
    Entity(vehicle).state:set(
        "tbyRcs",
        { intensity = intensity, seq = record.seq, fx = fx or { 0, 0, 0, 0, 0, 0 } },
        true
    )
end
local function clear(src)
    local vehicle = active[src]
    if vehicle and DoesEntityExist(vehicle) and records[vehicle] and records[vehicle].driver == src then
        saveCharge(records[vehicle])
        publish(vehicle, records[vehicle], 0)
        records[vehicle].driver = nil
        TriggerClientEvent("tby_rcs:expired", src, NetworkGetNetworkIdFromEntity(vehicle))
    end
    active[src] = nil
end
RegisterNetEvent("tby_rcs:request", function(netId)
    local src = source
    local now = GetGameTimer()
    rates[src] = rates[src] or {}
    if rates[src].request and now - rates[src].request < 750 then
        return
    end
    rates[src].request = now
    local vehicle = vehicleFor(src, netId)
    if not vehicle then
        return
    end
    if not S.ready then
        TriggerClientEvent("tby_rcs:installation", src, netId, false, "LOADING")
        return
    end
    if I.busy(src) then
        return
    end
    if active[src] and active[src] ~= vehicle then
        clear(src)
    end
    local record = recordFor(vehicle)
    -- Identity/database lookups yield. Revalidate the driver after they finish.
    if not record or vehicleFor(src, netId) ~= vehicle then
        return
    end
    if not record.installed or I.locked(record.vehicleId) then
        TriggerClientEvent("tby_rcs:installation", src, netId, false, "NOT INSTALLED")
        return
    end
    if not GetIsVehicleEngineRunning(vehicle) then
        clear(src)
        TriggerClientEvent('tby_rcs:installation',src,netId,true,'ENGINE OFF')
        return
    end
    record.driver = src
    record.last = now
    active[src] = vehicle
    TriggerClientEvent("tby_rcs:ready", src, netId, record.charge)
end)
RegisterNetEvent("tby_rcs:sync", function(netId, charge, intensity, fx)
    local src = source
    if not finite(charge) or not finite(intensity) then
        return
    end
    fx = visualCommand(fx)
    if not fx then
        return
    end
    local now = GetGameTimer()
    rates[src] = rates[src] or {}
    if rates[src].sync and now - rates[src].sync < 150 then
        return
    end
    rates[src].sync = now
    local vehicle = vehicleFor(src, netId)
    if not vehicle or active[src] ~= vehicle then
        return
    end
    if not GetIsVehicleEngineRunning(vehicle) then clear(src); return end
    local record = recordFor(vehicle)
    if not record or not record.installed or I.busy(src) then
        return
    end
    record.charge = charge
    record.last = now
    record.driver = src
    record.dirty = true
    publish(vehicle, record, intensity, fx)
end)
RegisterNetEvent("tby_rcs:release", function(netId)
    local src = source
    local vehicle = active[src]
    if vehicle and DoesEntityExist(vehicle) and NetworkGetNetworkIdFromEntity(vehicle) == netId then
        clear(src)
    end
end)
AddEventHandler("playerDropped", function()
    clear(source)
    rates[source] = nil
end)
AddEventHandler("entityRemoved", function(entity)
    saveCharge(records[entity])
    records[entity] = nil
    for src, vehicle in pairs(active) do
        if vehicle == entity then
            active[src] = nil
        end
    end
end)
I.liveCharge = function(vehicle)
    return records[vehicle] and records[vehicle].charge
end
I.onChange = function(vehicle, installation, src)
    if not DoesEntityExist(vehicle) then
        return
    end
    -- Replace the cache object so an older yielding lookup cannot overwrite a
    -- freshly committed installation when it resumes with stale database data.
    local previous = records[vehicle]
    local record = {
        seq = previous and previous.seq or 0,
        driver = previous and previous.driver,
        last = previous and previous.last,
    }
    record.vehicleId = installation.vehicle_id
    record.installed = installation.installed
    record.identity = ("%s:%s"):format(GetEntityModel(vehicle), GetVehicleNumberPlateText(vehicle))
    record.charge = installation.charge
    record.revision = installation.revision
    record.loaded = true
    record.loading = false
    record.dirty = false
    record.savedAt = GetGameTimer()
    records[vehicle] = record
    Entity(vehicle).state:set("tbyRcsInstalled", record.installed, true)
    publish(vehicle, record, 0)
    for src, activeVehicle in pairs(active) do
        if activeVehicle == vehicle then
            clear(src)
        end
    end
    if src then
        TriggerClientEvent("tby_rcs:installation", src, NetworkGetNetworkIdFromEntity(vehicle), record.installed)
    end
end
CreateThread(function()
    while true do
        Wait(500)
        local now = GetGameTimer()
        for src, vehicle in pairs(active) do
            local record = records[vehicle]
            if not DoesEntityExist(vehicle) or not record then
                active[src] = nil
            elseif
                now - (record.last or 0) > Config.Network.EffectTimeoutMs
                or not record.installed
                or not GetIsVehicleEngineRunning(vehicle)
                or GetPedInVehicleSeat(vehicle, -1) ~= GetPlayerPed(src)
            then
                clear(src)
            end
        end
        for _, record in pairs(records) do
            if now - (record.savedAt or 0) >= Config.Installation.ChargeSaveMs then
                saveCharge(record)
            end
        end
    end
end)
AddEventHandler("onResourceStop", function(name)
    if name ~= GetCurrentResourceName() then
        return
    end
    for vehicle in pairs(records) do
        saveCharge(records[vehicle])
        if DoesEntityExist(vehicle) then
            Entity(vehicle).state:set("tbyRcs", nil, true)
        end
    end
end)

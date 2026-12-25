local T, M, settings = RCS.Thrusters, RCS.M, Config.Effects
local E = { observed = {}, assets = {}, requested = {}, failures = 0 }
RCS.Effects = E
local ZERO = { 0, 0, 0, 0, 0, 0 }
local function stopLayer(layer)
    if layer.handle then
        StopParticleFxLooped(layer.handle, false)
        layer.handle = nil
    end
end
function E.stop(entry)
    for _, jet in ipairs(entry.jets) do
        stopLayer(jet.pressure)
        stopLayer(jet.vapor)
    end
end
function E.stopAll()
    for _, entry in pairs(E.observed) do
        E.stop(entry)
    end
    E.observed = {}
end
function E.load(now)
    for _, dictionary in ipairs({ settings.Dictionary, settings.VaporDictionary }) do
        if not HasNamedPtfxAssetLoaded(dictionary) and now >= (E.requested[dictionary] or 0) then
            RequestNamedPtfxAsset(dictionary)
            E.requested[dictionary] = now + 2000
        end
    end
    local pressure = HasNamedPtfxAssetLoaded(settings.Dictionary)
    local vapor = HasNamedPtfxAssetLoaded(settings.VaporDictionary)
    if pressure then
        E.assets.pressure = { dictionary = settings.Dictionary, name = settings.Name }
    elseif vapor then
        E.assets.pressure = { dictionary = settings.VaporDictionary, name = settings.FallbackName }
    else
        E.assets.pressure = nil
    end
    E.assets.vapor = vapor and { dictionary = settings.VaporDictionary, name = settings.VaporName } or nil
    E.status = pressure and (vapor and "custom pressure + white vapor" or "custom pressure; vapor loading")
        or (vapor and "custom white pressure fallback" or "custom particle banks loading")
end
local function mounting(model)
    local mount = {}
    for key, value in pairs(settings.Mount) do
        mount[key] = value
    end
    for name, override in pairs(settings.ModelMounts) do
        if (type(name) == "number" and name == model) or (type(name) == "string" and GetHashKey(name) == model) then
            for key, value in pairs(override) do
                mount[key] = value
            end
            break
        end
    end
    return mount
end
function E.entry(vehicle, now)
    local entry = E.observed[vehicle]
    if entry then
        return entry
    end
    local model = GetEntityModel(vehicle)
    local lo, hi = GetModelDimensions(model)
    entry = { jets = {}, seq = nil, at = now, model = model }
    for _, port in ipairs(T.layout(lo, hi, mounting(model))) do
        entry.jets[#entry.jets + 1] = { port = port, value = 0, pressure = {}, vapor = {} }
    end
    E.observed[vehicle] = entry
    return entry
end
local function updateLayer(vehicle, jet, layer, asset, value, vapor, now)
    if not asset then
        stopLayer(layer)
        return
    end
    local key = asset.dictionary .. "/" .. asset.name
    if layer.asset ~= key then
        stopLayer(layer)
        layer.asset = key
    end
    if layer.handle and not DoesParticleFxLoopedExist(layer.handle) then
        layer.handle = nil
    end
    local port = jet.port
    local pos = port.pos - (vapor and port.force * 0.12 or vector3(0, 0, 0))
    local scale = (settings.Scale + (settings.MaxScale - settings.Scale) * value) * (vapor and settings.VaporScale or 1)
    if not layer.handle and now >= (layer.retry or 0) then
        UseParticleFxAssetNextCall(asset.dictionary)
        local handle = StartParticleFxLoopedOnEntity(
            asset.name,
            vehicle,
            pos.x,
            pos.y,
            pos.z,
            port.pitch,
            0.0,
            port.yaw,
            scale,
            false,
            false,
            false
        )
        if handle and handle ~= 0 then
            layer.handle = handle
            SetParticleFxLoopedColour(handle, settings.Color.r, settings.Color.g, settings.Color.b, true)
        else
            layer.retry = now + 1500
            E.failures = E.failures + 1
            if E.failures == 1 then
                print("[tby_rcs] Custom jet could not start; check /rcsfx and streamed particle banks.")
            end
        end
    end
    if layer.handle then
        SetParticleFxLoopedScale(layer.handle, scale)
        SetParticleFxLoopedAlpha(
            layer.handle,
            (vapor and settings.VaporAlpha or settings.Alpha) * M.clamp(value * 3, 0, 1)
        )
    end
end
function E.update(vehicle, entry, command, dt, now)
    for _, jet in ipairs(entry.jets) do
        local target = T.strength(jet.port, command)
        local seconds = target > jet.value and settings.RiseSeconds or settings.FallSeconds
        jet.value = jet.value + (target - jet.value) * (1 - math.exp(-dt / math.max(seconds, 0.001)))
        if jet.value > 0.025 then
            updateLayer(vehicle, jet, jet.pressure, E.assets.pressure, jet.value, false, now)
            updateLayer(vehicle, jet, jet.vapor, E.assets.vapor, jet.value, true, now)
        else
            stopLayer(jet.pressure)
            stopLayer(jet.vapor)
        end
    end
end
local function read(vehicle)
    if vehicle == RCS.vehicle then
        return T.read(RCS.fx), 0, true
    end
    local state = Entity(vehicle).state.tbyRcs
    if type(state) == "table" and type(state.seq) == "number" then
        return T.read(state.fx), state.seq, false
    end
end
function E.scan(now)
    local playerPos = GetEntityCoords(PlayerPedId())
    local candidates = {}
    for _, vehicle in ipairs(GetGamePool("CVehicle")) do
        local distance = #(GetEntityCoords(vehicle) - playerPos)
        if distance < settings.Range then
            local command, seq, owned = read(vehicle)
            if T.active(command) then
                candidates[#candidates + 1] = { vehicle = vehicle, distance = owned and -1 or distance, seq = seq }
            end
        end
    end
    table.sort(candidates, function(a, b)
        return a.distance < b.distance
    end)
    local seen = {}
    for i = 1, math.min(#candidates, settings.MaxVehicles) do
        local vehicle = candidates[i].vehicle
        seen[vehicle] = true
        E.entry(vehicle, now)
    end
    for vehicle, entry in pairs(E.observed) do
        if not seen[vehicle] then
            E.stop(entry)
            E.observed[vehicle] = nil
        end
    end
end
RegisterNUICallback("rcsAudioStatus", function(data, cb)
    RCS.audioStatus = tostring(data.state or "unknown"):sub(1, 80)
    cb({ ok = true })
end)
RegisterCommand("rcsfx", function()
    local count = 0
    for _, entry in pairs(E.observed) do
        for _, jet in ipairs(entry.jets) do
            if jet.pressure.handle then
                count = count + 1
            end
            if jet.vapor.handle then
                count = count + 1
            end
        end
    end
    RCS.notify(
        ("Audio: %s | Visuals: %s | %d emitters | %d start failures"):format(
            RCS.audioStatus or "waiting for NUI",
            E.status or "not started",
            count,
            E.failures
        )
    )
end, false)
CreateThread(function()
    if not settings.Enabled then
        return
    end
    local nextScan, last, started = 0, GetGameTimer(), GetGameTimer()
    local warned = false
    while true do
        local now = GetGameTimer()
        E.load(now)
        if not E.assets.pressure and now - started > 8000 and not warned then
            print(
                "[tby_rcs] Custom pressure banks unavailable. Physics remains active; refresh/restart tby_rcs to stream its .ypt files."
            )
            warned = true
        end
        if now >= nextScan then
            E.scan(now)
            nextScan = now + settings.ScanMs
        end
        local dt = M.clamp((now - last) / 1000, 0.001, 0.25)
        last = now
        for vehicle, entry in pairs(E.observed) do
            if not DoesEntityExist(vehicle) or GetEntityModel(vehicle) ~= entry.model then
                E.stop(entry)
                E.observed[vehicle] = nil
            else
                local command, seq, owned = read(vehicle)
                if seq and entry.seq ~= seq then
                    entry.seq = seq
                    entry.at = now
                end
                if not owned and now - entry.at >= Config.Network.EffectTimeoutMs then
                    command = nil
                end
                if IsPauseMenuActive() then
                    command = nil
                end
                E.update(vehicle, entry, command or ZERO, dt, now)
            end
        end
        Wait(settings.IntervalMs)
    end
end)
AddEventHandler("onResourceStop", function(name)
    if name ~= GetCurrentResourceName() then
        return
    end
    E.stopAll()
    RemoveNamedPtfxAsset(settings.Dictionary)
    if settings.VaporDictionary ~= settings.Dictionary then
        RemoveNamedPtfxAsset(settings.VaporDictionary)
    end
end)

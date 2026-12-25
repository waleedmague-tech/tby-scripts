local C = SecurityConfig
local open, opening = false, false
local animation = 'cellphone@'
local roadNodeFlags = 8 -- Ignore switched-off dead ends.

local function close()
    if not open then return end
    open = false
    TriggerServerEvent('tby-sp:close')
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'close' })
    StopAnimTask(PlayerPedId(), animation, 'cellphone_text_read_base', 1.0)
end

local function animate()
    CreateThread(function()
        local ped = PlayerPedId()
        if IsPedInAnyVehicle(ped, false) then return end
        RequestAnimDict(animation)
        local deadline = GetGameTimer() + 1400
        while open and not HasAnimDictLoaded(animation) and GetGameTimer() < deadline do Wait(50) end
        if open and HasAnimDictLoaded(animation) and not IsPedInAnyVehicle(ped, false) then
            TaskPlayAnim(ped, animation, 'cellphone_text_read_base', 4.0, 4.0, -1, 49, 0.0, false, false, false)
        end
        RemoveAnimDict(animation)
    end)
end

exports('openPhone', function(data, slot)
    if opening or open or IsEntityDead(PlayerPedId()) then return end
    opening = true
    local ok, err = pcall(function()
        exports.ox_inventory:useItem(data, function(item)
            if not item then return end
            local response = lib.callback.await('tby-sp:open', false, item.slot or (slot and slot.slot))
            if not response or not response.ok then
                return lib.notify({ type = 'error', description = response and response.message or 'Agency service unavailable.' })
            end
            if IsEntityDead(PlayerPedId()) then return end
            open = true
            SetNuiFocus(true, true)
            SendNUIMessage({ type = 'open', data = response.data })
            animate()
        end)
    end)
    opening = false
    if not ok then lib.notify({ type = 'error', description = 'Agency service unavailable.' }) print(err) end
end)

local function point(value)
    return { x = value.x, y = value.y, z = value.z }
end

function SecurityNearbyRoad(distance)
    local ped = PlayerPedId()
    local origin = GetEntityCoords(ped)
    local direction = distance < 0 and -1 or 1
    for i = 1, 6 do
        local side = (i - 1) % 3
        local forward = distance + direction * (7 + math.floor((i - 1) / 3) * 12)
        local sample = GetOffsetFromEntityInWorldCoords(ped, side == 0 and 0 or (side == 1 and -9 or 9), forward, 0.0)
        local ok, node, heading = GetClosestVehicleNodeWithHeading(sample.x, sample.y, sample.z, roadNodeFlags, 4.0, 1.0)
        if ok and math.abs(node.z - origin.z) <= 8 and #(node - origin) >= 10 and #(node - origin) <= 85
            and not IsAnyVehicleNearPoint(node.x, node.y, node.z, 5.0) then
            local p = point(node)
            p.heading = heading
            return p
        end
    end
end

local function waypoint()
    if not IsWaypointActive() then return end
    local blip = GetFirstBlipInfoId(8)
    if not DoesBlipExist(blip) then return end
    local at = GetBlipInfoIdCoord(blip)
    local found, ground = GetGroundZFor_3dCoord(at.x, at.y, 1000.0, false)
    local height = found and ground or at.z
    local ok, node = GetClosestVehicleNode(at.x, at.y, height, roadNodeFlags, found and 4.0 or 0.05, 1.0)
    if ok and (node.x - at.x)^2 + (node.y - at.y)^2 <= 120^2 then return point(node) end
end

local function pickupRoad()
    local at = GetEntityCoords(PlayerPedId())
    local found, node = GetClosestVehicleNode(at.x, at.y, at.z, roadNodeFlags, 4.0, 1.0)
    if found and math.abs(node.z - at.z) <= 8 and #(node - at) <= 35.0 then return point(node) end
end

local function guardSpawnPoints(origin, nearRoad)
    local points = {}
    for i = 0, (nearRoad and 23 or 63) do
        local samples = nearRoad and 12 or 8
        local angle = 2 * math.pi * (i % samples) / samples
        local radius = nearRoad and (i < 12 and 8.0 or 14.0) or (2.4 + math.floor(i / samples) * 3.0)
        local x, y = origin.x + math.cos(angle) * radius, origin.y + math.sin(angle) * radius
        local found, at = GetSafeCoordForPed(x, y, origin.z, nearRoad, nearRoad and 14 or 0)
        if found and math.abs(at.z - origin.z) <= (nearRoad and 5.0 or 2.0)
            and not IsAnyVehicleNearPoint(at.x, at.y, at.z, 4.5) then
            local p = point(at)
            p.z = p.z + 0.15
            points[#points + 1] = p
        end
    end
    return points
end

RegisterNUICallback('close', function(_, reply) close() reply({ ok = true }) end)

RegisterNUICallback('action', function(data, reply)
    if not open or type(data) ~= 'table' or type(data.name) ~= 'string' then
        return reply({ ok = false, message = 'Phone is closed.' })
    end
    local args = type(data.args) == 'table' and data.args or {}
    local name = data.name
    if name == 'deploy' or name == 'deployVehicle' then
        args.road = SecurityNearbyRoad(name == 'deploy' and -43.0 or -12.0)
        if name == 'deploy' then
            args.pickupPoint = pickupRoad()
            args.footPoints = guardSpawnPoints(GetEntityCoords(PlayerPedId()), false)
            if args.road then args.dispatchPoints = guardSpawnPoints(args.road, true) end
        end
    elseif name == 'command' and args.mode == 'follow' then
        args.pickupPoint = pickupRoad()
    elseif name == 'drive' and args.mode == 'navigate' then
        args.point = waypoint()
        if not args.point then return reply({ ok = false, message = 'Set a map waypoint on a reachable road first.' }) end
        local car = GetVehiclePedIsIn(PlayerPedId(), false)
        if car ~= 0 then
            args.seats = GetVehicleMaxNumberOfPassengers(car)
            args.escortRoad = SecurityNearbyRoad(-12.0) or SecurityNearbyRoad(24.0)
        end
    elseif name == 'drive' and args.mode == 'pullOver' then
        local ped = PlayerPedId()
        local car = GetVehiclePedIsIn(ped, false)
        if car == 0 then return reply({ ok = false, message = 'Get in the chauffeur’s car first.' }) end
        local origin = GetEntityCoords(car)
        for _, distance in ipairs({ 24.0, 40.0, 13.0 }) do
            local at = GetOffsetFromEntityInWorldCoords(car, 0.0, distance, 0.0)
            local found, side = GetPointOnRoadSide(at.x, at.y, at.z, -1)
            if found and math.abs(side.z - origin.z) < 5 and #(side - origin) > 5
                and #(side - origin) <= 85 and not IsAnyVehicleNearPoint(side.x, side.y, side.z, 3.0) then
                args.point = point(side)
                break
            end
        end
        if not args.point then return reply({ ok = false, message = 'No clear roadside stop found ahead.' }) end
    elseif name == 'drive' and args.mode == 'escort' then
        local ped = PlayerPedId()
        local car = GetVehiclePedIsIn(ped, false)
        local ahead = GetOffsetFromEntityInWorldCoords(car, 0.0, 14.0, 0.0)
        local closest, best = 0, 20.0
        for _, candidate in ipairs(GetGamePool('CVehicle')) do
            local distance = #(GetEntityCoords(candidate) - ahead)
            if candidate ~= car and distance < best and NetworkGetEntityIsNetworked(candidate) then
                closest, best = candidate, distance
            end
        end
        if closest == 0 then return reply({ ok = false, message = 'No nearby networked vehicle ahead.' }) end
        args.target = NetworkGetNetworkIdFromEntity(closest)
    end
    local ok, response = pcall(lib.callback.await, 'tby-sp:action', false, name, args)
    if ok and response then
        if response.message == 'Phone session expired.' then close() end
        if response.ok and name == 'contract' then
            local contract = response.data.contracts[args.choice]
            if contract then SetNewWaypoint(contract.x, contract.y) end
        end
        return reply(response)
    end
    reply({ ok = false, message = 'Agency service unavailable.' })
end)

CreateThread(function()
    while true do
        Wait(650)
        if open and IsEntityDead(PlayerPedId()) then close() end
    end
end)
local quickOrders = {
    { 'Follow / pick me up', 'follow' }, { 'Hold position', 'hold' },
    { 'Board my vehicle', 'board' }, { 'Exit vehicles', 'leave' },
    { 'Arm team', 'draw' }, { 'Holster team', 'holster' },
    { 'Stand down', 'standDown' }, { 'Regroup', 'regroup' }
}
local options = {}
for _, order in ipairs(quickOrders) do
    local title, mode = order[1], order[2]
    options[#options + 1] = { title = title, onSelect = function()
        local point = mode == 'follow' and pickupRoad() or nil
        local ok, result = pcall(lib.callback.await, 'tby-sp:quickOrder', false, mode, point)
        lib.notify({ type = ok and result and result.ok and 'success' or 'error',
            description = ok and result and result.message or 'Agency service unavailable.' })
    end }
end
lib.registerContext({ id = 'tby_security_quick_orders', title = 'Guard orders', options = options })
RegisterCommand('guardorders', function()
    if not open then lib.showContext('tby_security_quick_orders') end
end, false)
RegisterKeyMapping('guardorders', 'Security guards: quick orders', 'keyboard', 'F7')

RegisterNetEvent('qbx_core:client:playerLoggedOut', close)
local headquarters
if C.headquarters.blip then
    local at = C.headquarters
    headquarters = AddBlipForCoord(at.x, at.y, at.z)
    SetBlipSprite(headquarters, 475)
    SetBlipColour(headquarters, 27)
    SetBlipAsShortRange(headquarters, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Security headquarters')
    EndTextCommandSetBlipName(headquarters)
end
AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    close()
    if headquarters then RemoveBlip(headquarters) end
end)

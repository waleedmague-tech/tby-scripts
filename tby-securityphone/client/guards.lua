local C, L = SecurityConfig, SecurityLogic
local orders, appearance, preparedVehicles = {}, {}, {}
local pistol, propModel, unarmed = joaat(C.weapon), joaat(C.holster), joaat('WEAPON_UNARMED')
local guardRelationship = joaat('TBY_SECURITY_GUARD')
AddRelationshipGroup('TBY_SECURITY_GUARD')
SetRelationshipBetweenGroups(0, guardRelationship, guardRelationship)

local function entity(net)
    if type(net) ~= 'number' or net == 0 or not NetworkDoesEntityExistWithNetworkId(net) then return 0 end
    return NetworkGetEntityFromNetworkId(net)
end

local function prepareVehicle(car, ped, command, now)
    if car == 0 or ped == 0 or not NetworkHasControlOfEntity(car)
        or GetPedInVehicleSeat(car, -1) ~= ped then return end
    local state = Entity(ped).state.tbySecurityGuard
    if not state or state.token ~= command.token then return end
    local key = ('%s:%d'):format(command.token, command.revision)
    local previous = preparedVehicles[car]
    if previous and previous.token == command.token and command.revision < previous.revision then return end
    if not previous or previous.key ~= key then
        if command.mode == 'park' or command.mode == 'leave' then
            BringVehicleToHalt(car, math.max(5.0, GetEntitySpeed(car) * 1.25), 3, false)
        else
            StopBringVehicleToHalt(car)
            SetVehicleHandbrake(car, false)
            SetVehicleEngineOn(car, true, true, false)
        end
        preparedVehicles[car] = { key = key, token = command.token, revision = command.revision, expires = now + 10000 }
    else
        previous.expires = now + 10000
        if L.drivingModes[command.mode] and not GetIsVehicleEngineRunning(car) then
            SetVehicleEngineOn(car, true, true, false)
        end
    end
end

RegisterNetEvent('tby-sp:prepareVehicle', function(command)
    if source ~= 65535 or type(command) ~= 'table' or not (L.drivingModes[command.mode] or command.mode == 'park'
        or (command.mode == 'leave' and command.park))
        or type(command.revision) ~= 'number' then return end
    prepareVehicle(entity(command.car), entity(command.guard), command, GetGameTimer())
end)

local function eraseProp(look)
    if look.prop and DoesEntityExist(look.prop) then DeleteEntity(look.prop) end
    look.prop = nil
end

AddStateBagChangeHandler('tbySecurityGuard', nil, function(bag, _, data)
    if type(data) == 'table' and type(data.token) == 'string' then
        local look = appearance[bag]
        if look and look.token ~= data.token then eraseProp(look) look = nil end
        look = look or { token = data.token, since = GetGameTimer() }
        look.armed = data.armed == true
        look.name = type(data.name) == 'string' and data.name:gsub('~', '') or nil
        appearance[bag] = look
    elseif appearance[bag] then
        eraseProp(appearance[bag])
        appearance[bag] = nil
    end
end)

local function initialize(ped, command)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCanRagdoll(ped, true)
    SetPedAccuracy(ped, math.min(58, 12 + math.floor(command.combat / 2)))
    SetDriverAbility(ped, math.min(1.0, 0.55 + command.driving / 240))
    SetDriverAggressiveness(ped, 0.0)
    SetPedCanBeDraggedOut(ped, false)
    SetPedRelationshipGroupHash(ped, guardRelationship)
    SetCanAttackFriendly(ped, false, false)
    SetPedDropsWeaponsWhenDead(ped, false)
    RemoveAllPedWeapons(ped, true)
    SetPedCanSwitchWeapon(ped, false)
end

local function friendlyInFireLane(ped, target, protectedSource)
    local from, to = GetEntityCoords(ped), GetEntityCoords(target)
    local protectedPlayer = protectedSource and GetPlayerFromServerId(protectedSource) or -1
    if protectedPlayer ~= -1 then
        local vip = GetPlayerPed(protectedPlayer)
        if vip ~= 0 and vip ~= target and L.inFireLane(from, to, GetEntityCoords(vip), 1.6) then return true end
    end
    for bag in pairs(appearance) do
        local ally = GetEntityFromStateBagName(bag)
        if ally ~= 0 and ally ~= ped and ally ~= target and not IsEntityDead(ally)
            and L.inFireLane(from, to, GetEntityCoords(ally), 1.6) then return true end
    end
    return false
end

local function equip(ped, order, authorized, clearShot)
    if authorized and not order.armed then
        GiveWeaponToPed(ped, pistol, 72, false, false)
        order.armed = true
    elseif not authorized and order.armed then
        RemoveAllPedWeapons(ped, true)
        order.armed = nil
    end
    local weapon = authorized and clearShot and pistol or unarmed
    if order.weapon ~= weapon or GetSelectedPedWeapon(ped) ~= weapon then
        SetPedCanSwitchWeapon(ped, weapon == pistol)
        SetCurrentPedWeapon(ped, weapon, true)
        order.weapon = weapon
    end
end

RegisterNetEvent('tby-sp:task', function(command)
    if source ~= 65535 or type(command) ~= 'table' or type(command.token) ~= 'string'
        or type(command.revision) ~= 'number' then return end
    local order = orders[command.guard]
    if not order or order.token ~= command.token then order = { token = command.token } orders[command.guard] = order end
    if order.revision and command.revision < order.revision then return end
    if command.revision ~= order.revision then
        order.command, order.revision, order.applied, order.attempts, order.lastMotion = command, command.revision, nil, 0, nil
        order.braked, order.moveAnchor, order.rejoinUntil, order.pace = nil, nil, nil, nil
    end
    order.expires = GetGameTimer() + 7500
end)

local function follow(ped, order, now)
    local c = order.command
    local target = GetPlayerFromServerId(c.player)
    local leader = target ~= -1 and GetPlayerPed(target)
    if not leader or leader == 0 then return false end

    local at = GetEntityCoords(ped)
    local gap = L.distance(at, GetOffsetFromEntityInWorldCoords(leader, c.x, c.y, 0.0))
    if not order.moveAnchor or L.distance(at, order.moveAnchor) >= 0.9 then
        order.moveAnchor, order.lastMotion = at, now
    end

    if order.rejoinUntil then
        if now < order.rejoinUntil and L.distance(at, GetEntityCoords(leader)) > 3.5 then return false end
        order.rejoinUntil, order.applied, order.lastMotion = nil, nil, now
    end

    local speed = (gap > 8 or c.urgent) and 4.0 or math.max(1.35, math.min(3.6, GetEntitySpeed(leader) + 0.6))
    if order.applied then
        if gap < 1.0 then
            order.lastMotion = now
            return false
        end
        if gap > 5.0 and now - order.lastMotion >= 4000 - (c.discipline or 25) * 20 then
            -- An exact formation slot may be blocked by a wall or furniture.
            -- Approach the leader on the navmesh, then try the slot again.
            TaskGoToEntity(ped, leader, 3000, 2.5, speed, 0.0, 0)
            order.rejoinUntil, order.lastMotion = now + 3000, now
            return true
        end
        if math.abs(speed - (order.pace or speed)) < 0.9
            and (now - order.applied < 1500 or GetScriptTaskStatus(ped, joaat('SCRIPT_TASK_ANY')) == 1) then return false end
    end

    TaskFollowToOffsetOfEntity(ped, leader, c.x, c.y, 0.0, speed, -1, 0.55, true)
    order.pace = speed
    return true
end

local function issue(ped, order, now)
    local c = order.command
    if c.mode == 'spawn' then
        if not order.frozenForSpawn then
            FreezeEntityPosition(ped, true)
            order.frozenForSpawn = true
        end
        if now < (order.spawnPoll or 0) then return end
        order.spawnPoll = now + 1000
        local at = GetEntityCoords(ped)
        RequestCollisionAtCoord(at.x, at.y, at.z)
        if HasCollisionLoadedAroundEntity(ped) and GetEntityHealth(ped) > 0 then
            if not order.spawnHealthSet then
                SetPedMaxHealth(ped, C.guardHealth)
                SetEntityHealth(ped, C.guardHealth)
                order.spawnHealthSet = true
            end
            TriggerServerEvent('tby-sp:spawnReady', c.token)
        end
        return
    end
    if order.frozenForSpawn then
        FreezeEntityPosition(ped, false)
        order.frozenForSpawn, order.spawnPoll = nil, nil
    end
    local car, target = entity(c.car), entity(c.target)
    local mode = c.mode
    local onFoot = GetVehiclePedIsIn(ped, false) == 0
    local validTarget = mode == 'defend' and onFoot and target ~= 0 and IsEntityAPed(target) and not IsEntityDead(target)
        and (not IsPedAPlayer(target) or (C.defendAgainstPlayers and c.playerThreat))
        and not Entity(target).state.tbySecurityGuard
    local armed = c.armed == true and onFoot and (mode ~= 'defend' or validTarget)
    equip(ped, order, armed, not (armed and validTarget and friendlyInFireLane(ped, target, c.player)))
    if order.activeMode == 'defend' and mode ~= 'defend' then
        ClearPedTasks(ped)
        order.activeMode = nil
    end
    if mode == 'follow' then
        if not onFoot or not follow(ped, order, now) then return end
    elseif mode == 'guardLocation' or mode == 'protectVehicle' then
        if mode == 'protectVehicle' and car == 0 then return end
        local p = c.point or GetOffsetFromEntityInWorldCoords(car, c.x, c.y, 0.0)
        if L.distance(p, GetEntityCoords(ped)) < 1.5 then return end
        if order.applied and now - order.applied < 5500 then return end
        TaskFollowNavMeshToCoord(ped, p.x, p.y, p.z, 1.5, 5000, 1.0, 0, 0.0)
    elseif mode == 'seatDriver' then
        if car == 0 or GetVehiclePedIsIn(ped, false) ~= car or GetEntitySpeed(car) > 1.3
            or GetPedInVehicleSeat(car, -1) ~= 0 or not IsVehicleSeatFree(car, -1, true)
            or (order.applied and now - order.applied < 1500) then return end
        SetPedIntoVehicle(ped, car, -1)
    elseif mode == 'board' then
        if not onFoot then return end
        local canBoard = car ~= 0 and GetEntitySpeed(car) <= 1.6 and c.seat >= -1
            and c.seat < GetVehicleMaxNumberOfPassengers(car) and IsVehicleSeatFree(car, c.seat, false)
        if order.activeMode == 'board' and (not canBoard or order.activeCar ~= car or order.activeSeat ~= c.seat) then
            ClearPedTasks(ped)
            order.activeMode, order.applied = nil, nil
        end
        if not canBoard then return end
        if c.assistBoard and IsVehicleSeatFree(car, c.seat, true)
            and HasCollisionLoadedAroundEntity(car) and L.distance(GetEntityCoords(ped), GetEntityCoords(car)) < 22
            and (not order.applied or now - order.applied >= 1200) then
            ClearPedTasks(ped)
            SetPedIntoVehicle(ped, car, c.seat)
        else
            if order.applied and (now - order.applied < 1200
                or (now - order.applied < C.seatTimeout * 1000 and IsPedGettingIntoAVehicle(ped))) then return end
            if not IsVehicleSeatFree(car, c.seat, true) then return end
            TaskEnterVehicle(ped, car, C.seatTimeout * 1000, c.seat, 2.0, 1, 0)
        end
        order.activeCar, order.activeSeat = car, c.seat
    elseif mode == 'leave' then
        if car == 0 or GetVehiclePedIsIn(ped, false) ~= car then return end
        if GetEntitySpeed(car) > 1.3 then
            if c.park and GetPedInVehicleSeat(car, -1) == ped and not order.braked then
                ClearPedTasks(ped)
                prepareVehicle(car, ped, c, now)
                order.braked = true
            end
            return
        end
        if order.applied and now - order.applied < 4200 then return end
        TaskLeaveVehicle(ped, car, 0)
    elseif mode == 'park' or L.drivingModes[mode] then
        if car == 0 or GetPedInVehicleSeat(car, -1) ~= ped then return end
        if mode == 'escort' and (target == 0 or not IsEntityAVehicle(target)) then
            if order.activeMode and L.drivingModes[order.activeMode] then
                ClearPedTasks(ped)
                if NetworkHasControlOfEntity(car) and GetEntitySpeed(car) > 1.3 then
                    BringVehicleToHalt(car, math.max(5.0, GetEntitySpeed(car) * 1.25), 3, false)
                    preparedVehicles[car] = nil
                end
                order.activeMode, order.applied = nil, nil
            end
            return
        end
        if mode ~= 'park' or order.applied then prepareVehicle(car, ped, c, now) end
        if c.dispatch and not HasCollisionLoadedAroundEntity(car) then
            local at = GetEntityCoords(car)
            RequestCollisionAtCoord(at.x, at.y, at.z)
            return
        end
        local retryRoute = c.dispatch or mode == 'navigate'
        if order.applied then
            if mode == 'park' then return end
            local at = GetEntityCoords(car)
            if not order.moveAnchor then order.moveAnchor = at end
            if L.distance(at, order.moveAnchor) >= 3.0 then
                order.moveAnchor, order.lastMotion, order.attempts = at, now, 0
            end
            if mode == 'escort' and GetEntitySpeed(target) < 1.0
                and L.distance(at, GetEntityCoords(target)) < (c.spacing or 15.0) + 8.0 then
                order.lastMotion, order.attempts = now, 0
                return
            end
            if GetEntitySpeed(car) >= 0.75 or order.attempts >= 2
                or now - math.max(order.applied, order.lastMotion or 0) < (retryRoute and 4500 or 7500) then return end
        end
        local style = c.style or C.driveStyle
        if mode == 'park' then
            ClearPedTasks(ped)
            prepareVehicle(car, ped, c, now)
        else
            order.moveAnchor = GetEntityCoords(car)
            local speed = mode == 'pullOver' and 5.0 or c.speed
            local estimatedMax = GetVehicleEstimatedMaxSpeed(car)
            if estimatedMax > 0 then speed = math.min(speed, estimatedMax) end
            SetDriverAggressiveness(ped, style == C.recklessStyle and 0.8 or 0.0)
            if mode == 'escort' then
                TaskVehicleEscort(ped, car, target, -1, speed, style, c.spacing or 15.0, 0, 0.0)
            elseif mode == 'cruise' then
                TaskVehicleDriveWander(ped, car, speed, style)
            else
                local p = c.point
                if c.dispatch or (retryRoute and order.attempts > 0) then ClearPedTasks(ped) end
                if mode == 'pullOver' or (retryRoute and order.attempts > 0) then
                    TaskVehicleDriveToCoord(ped, car, p.x, p.y, p.z, speed, 0, GetEntityModel(car), style, mode == 'pullOver' and 2.0 or 4.0, 0.0)
                else
                    TaskVehicleDriveToCoordLongrange(ped, car, p.x, p.y, p.z, speed, style, 4.0)
                end
                if c.dispatch then SetPedKeepTask(ped, true) end
            end
        end
    elseif mode == 'defend' then
        if not validTarget then
            if order.activeMode == 'defend' then
                ClearPedTasks(ped)
                order.activeMode, order.applied = nil, nil
            end
            return
        end
        if order.applied and (now - order.applied < 1250 or IsPedInCombat(ped, target)) then return end
        TaskCombatPed(ped, target, 0, 16)
    elseif not order.applied then
        ClearPedTasks(ped)
        if mode == 'hold' and not IsPedInAnyVehicle(ped, false) then TaskStandStill(ped, -1) end
    else
        return
    end
    order.applied, order.attempts, order.activeMode = now, order.attempts + 1, mode
end

CreateThread(function()
    while true do
        Wait(next(orders) and 200 or 900)
        local now = GetGameTimer()
        for car, preparation in pairs(preparedVehicles) do
            if now >= preparation.expires or not DoesEntityExist(car) or not NetworkHasControlOfEntity(car) then
                preparedVehicles[car] = nil
            end
        end
        for net, order in pairs(orders) do
            local ped = entity(net)
            if now >= order.expires then
                if ped ~= 0 and NetworkHasControlOfEntity(ped) then
                    local state = Entity(ped).state.tbySecurityGuard
                    if state and state.token == order.token then
                        ClearPedTasks(ped)
                        RemoveAllPedWeapons(ped, true)
                    end
                end
                orders[net] = nil
            elseif ped ~= 0 and IsEntityAPed(ped) and not IsPedAPlayer(ped) and NetworkHasControlOfEntity(ped) then
                local state = Entity(ped).state.tbySecurityGuard
                if state and state.token == order.token then
                    if not order.initialized and order.command.mode ~= 'spawn' then
                        initialize(ped, order.command)
                        order.initialized = true
                    end
                    issue(ped, order, now)
                end
            else
                order.applied, order.initialized, order.armed, order.weapon, order.activeMode = nil, nil, nil, nil, nil
                order.attempts, order.moveAnchor, order.rejoinUntil = 0, nil, nil
            end
        end
    end
end)

CreateThread(function()
    while true do
        Wait(next(appearance) and 750 or 1500)
        for bag, look in pairs(appearance) do
            local ped = GetEntityFromStateBagName(bag)
            if ped == 0 and GetGameTimer() - look.since > 3500 then
                eraseProp(look)
                appearance[bag] = nil
            elseif ped ~= 0 and (look.armed or IsEntityDead(ped)) then
                eraseProp(look)
            elseif ped ~= 0 and not look.prop and IsModelInCdimage(propModel) then
                if not HasModelLoaded(propModel) then
                    RequestModel(propModel)
                else
                    local pos = GetEntityCoords(ped)
                    local obj = CreateObjectNoOffset(propModel, pos.x, pos.y, pos.z, false, false, false)
                    if obj ~= 0 then
                        local o = C.holsterOffset
                        SetEntityCollision(obj, false, false)
                        AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, 51826),
                            o.x, o.y, o.z, o.rx, o.ry, o.rz, false, false, false, false, 2, true)
                        look.prop = obj
                    end
                end
            end
        end
    end
end)

CreateThread(function()
    local previous
    local nextRoad, nextInspect = 0, 0
    while true do
        Wait(150)
        local ped = PlayerPedId()
        local car = GetVehiclePedIsIn(ped, false)
        local net = car ~= 0 and NetworkGetEntityIsNetworked(car) and VehToNet(car) or 0
        local now = GetGameTimer()
        if previous ~= net or (net ~= 0 and now >= nextInspect) then
            nextInspect = now + 850
            local hint
            if C.autoFleet and net ~= 0 and (previous ~= net or now >= nextRoad) then
                hint = SecurityNearbyRoad(-12.0) or SecurityNearbyRoad(24.0)
                nextRoad = now + 1700
            end
            TriggerServerEvent('tby-sp:inspect', net, net ~= 0 and GetVehicleMaxNumberOfPassengers(car) or 0, false, hint)
        end
        previous = net
    end
end)

AddEventHandler('gameEventTriggered', function(name, args)
    if name ~= 'CEventNetworkEntityDamage' or args[2] ~= PlayerPedId() then return end
    local target = args[1]
    if DoesEntityExist(target) and IsEntityAPed(target) and NetworkGetEntityIsNetworked(target) then
        TriggerServerEvent('tby-sp:assistHit', NetworkGetNetworkIdFromEntity(target))
    end
end)

local guardBlips = {}

RegisterNetEvent('tby-sp:guardBlips', function(markers)
    if source ~= 65535 then return end
    local present = {}
    for _, guard in ipairs(markers) do
        present[guard.token] = true
        local blip = guardBlips[guard.token]
        if blip then
            SetBlipCoords(blip, guard.x, guard.y, guard.z)
        else
            blip = AddBlipForCoord(guard.x, guard.y, guard.z)
            SetBlipSprite(blip, 1)
            SetBlipColour(blip, 27)
            SetBlipScale(blip, 0.75)
            SetBlipAsShortRange(blip, false)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(guard.name)
            EndTextCommandSetBlipName(blip)
            guardBlips[guard.token] = blip
        end
    end
    for token, blip in pairs(guardBlips) do
        if not present[token] then
            RemoveBlip(blip)
            guardBlips[token] = nil
        end
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for _, look in pairs(appearance) do eraseProp(look) end
    for _, blip in pairs(guardBlips) do RemoveBlip(blip) end
    SetModelAsNoLongerNeeded(propModel)
end)

CreateThread(function()
    while true do
        local drawing = false
        local player = PlayerPedId()
        local position = GetEntityCoords(player)
        for bag, look in pairs(appearance) do
            local guard = GetEntityFromStateBagName(bag)
            local distance = look.name and guard ~= 0 and L.distance(position, GetEntityCoords(guard))
            if distance and distance < 25.0 and not IsEntityDead(guard) and HasEntityClearLosToEntity(player, guard, 17) then
                drawing = true
                local head = GetPedBoneCoords(guard, 31086, 0.0, 0.0, 0.0)
                SetDrawOrigin(head.x, head.y, head.z + 0.43, 0)
                SetTextScale(0.0, 0.31)
                SetTextFont(4)
                SetTextColour(227, 207, 255, 255)
                SetTextCentre(true)
                SetTextOutline()
                BeginTextCommandDisplayText('STRING')
                AddTextComponentSubstringPlayerName(('%s · %d m'):format(look.name, math.floor(distance + 0.5)))
                EndTextCommandDisplayText(0.0, 0.0)
                ClearDrawOrigin()
            end
        end
        Wait(drawing and 0 or 250)
    end
end)

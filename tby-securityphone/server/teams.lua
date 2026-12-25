SecurityTeams = { active = {}, losses = {}, released = {} }
local T, C, L = SecurityTeams, SecurityConfig, SecurityLogic
local serial = 0
local pendingSpawns = {}

local function valid(entity)
    return entity and entity ~= 0 and DoesEntityExist(entity)
end

local function player(source, allowDowned)
    local ped = GetPlayerPed(source)
    if valid(ped) and GetEntityHealth(ped) > (allowDowned and 0 or 100) then return ped end
end

local function token()
    serial = serial + 1
    return ('%s:%d'):format(GetGameTimer(), serial)
end

local function delete(entity)
    if valid(entity) then DeleteEntity(entity) end
end

local function removeGuard(team, index, injured)
    local guard = team.guards[index]
    pendingSpawns[guard.token] = nil
    team.dispatch = nil
    if team.driver == guard.id then team.driver, team.order = nil, nil end
    delete(guard.entity)
    table.remove(team.guards, index)
    if injured then
        T.losses[team.citizen] = T.losses[team.citizen] or {}
        table.insert(T.losses[team.citizen], guard.id)
    end
end

local function occupiedByPlayer(car)
    for _, id in ipairs(GetPlayers()) do
        local ped = GetPlayerPed(tonumber(id))
        if valid(ped) and GetVehiclePedIsIn(ped, false) == car then return true end
    end
    return false
end

local function removeCar(entry)
    if valid(entry.entity) and occupiedByPlayer(entry.entity) then
        SetEntityOrphanMode(entry.entity, 0)
        T.released[entry.entity] = entry
        return
    end
    delete(entry.entity)
end

function T.clear(source)
    local team = T.active[source]
    if not team then return end
    T.active[source] = nil
    TriggerClientEvent('tby-sp:guardBlips', source, {})
    for i = #team.guards, 1, -1 do removeGuard(team, i, false) end
    for _, entry in ipairs(team.cars) do removeCar(entry) end
    delete(team.enemy)
end

function T.guard(team, id)
    for _, guard in ipairs(team.guards) do if guard.id == id then return guard end end
end

function T.recall(team, id)
    for i, guard in ipairs(team.guards) do
        if guard.id == id then removeGuard(team, i, false) return end
    end
end

function T.total()
    local count = 0
    for _, team in pairs(T.active) do count = count + #team.guards end
    return count
end

local function getTeam(source, citizen, agency)
    local team = T.active[source]
    if team and team.citizen ~= citizen then T.clear(source) team = nil end
    if not team then
        team = { source = source, citizen = citizen, bucket = GetPlayerRoutingBucket(source),
            guards = {}, cars = {}, formation = C.formations[agency.formation] or agency.custom,
            nextDispatch = 0, panicUntil = 0, status = 'Standby' }
        T.active[source] = team
    end
    team.fleet = agency.fleet
    return team
end

function T.road(source, position, hint)
    local point = L.point(hint)
    local heading = type(hint) == 'table' and hint.heading
    if not point or type(heading) ~= 'number' or heading ~= heading or math.abs(heading) > 360
        or L.distance(point, position) < 9 or L.distance(point, position) > 85
        or math.abs(point.z - position.z) > 18 then return end
    local bucket = GetPlayerRoutingBucket(source)
    for _, vehicle in ipairs(GetAllVehicles()) do
        if valid(vehicle) and GetEntityRoutingBucket(vehicle) == bucket and L.distance(GetEntityCoords(vehicle), point) < 5 then return end
    end
    point.heading = heading
    return point
end

local function spawnCar(team, spec, pos, heading, fleetId, condition)
    local car = CreateVehicleServerSetter(joaat(spec.model), 'automobile', pos.x, pos.y, pos.z, heading)
    if not valid(car) then return end
    SetEntityRoutingBucket(car, team.bucket)
    SetEntityOrphanMode(car, 2)
    if condition and condition < 1000 then SetVehicleBodyHealth(car, condition + 0.0) end
    -- Qbox uses this state to distinguish initialized locks from ambient NPC cars.
    Entity(car).state:set('doorslockstate', 1, true)
    SetVehicleDoorsLocked(car, 1)
    Entity(car).state:set('fuel', 100, true)
    if GetResourceState('qbx_vehiclekeys') == 'started' then
        local ok, err = pcall(function() exports.qbx_vehiclekeys:GiveKeys(team.source, car, true) end)
        if not ok and C.debug then print(err) end
    end
    local entry = { entity = car, seats = spec.seats, id = fleetId, citizen = team.citizen }
    team.cars[#team.cars + 1] = entry
    return entry
end

local function spawnGuard(team, employee, pos, heading)
    local model = L.guardOutfit(employee)
    local ped = CreatePed(4, joaat(model), pos.x, pos.y, pos.z, heading, true, true)
    if not valid(ped) then return end
    SetEntityRoutingBucket(ped, team.bucket)
    SetEntityOrphanMode(ped, 2)
    FreezeEntityPosition(ped, true)
    local id = token()
    Entity(ped).state:set('tbySecurityGuard', { token = id, armed = false, name = employee.name }, true)
    local guard = { id = employee.id, entity = ped, token = id, name = employee.name, mode = 'follow', spawnDeadline = os.time() + 12,
        driving = employee.driving, combat = employee.combat, awareness = employee.awareness,
        discipline = employee.discipline, trait = employee.trait, role = employee.role, armor = math.min(55, 20 + math.floor(employee.xp / 30)) }
    SetPedArmour(ped, guard.armor)
    team.guards[#team.guards + 1] = guard
    pendingSpawns[id] = guard
    return guard
end

local function deployPoints(team, candidates, count, origin, clientPosition, road)
    local result, blocked = {}, {}
    if type(candidates) ~= 'table' then return result end
    for _, vehicle in ipairs(GetAllVehicles()) do
        if valid(vehicle) and GetEntityRoutingBucket(vehicle) == team.bucket then
            local pos = GetEntityCoords(vehicle)
            if L.distance(pos, origin) < 28 then blocked[#blocked + 1] = pos end
        end
    end
    for i = 1, math.min(#candidates, road and 24 or 64) do
        local p = L.point(candidates[i])
        if p and math.abs(p.z - origin.z) <= (road and 5.5 or 2.0)
            and L.distance(p, origin) <= (road and 20 or 26)
            and L.distance(p, clientPosition) >= (road and 3 or 1.8) and (not road or L.distance(p, road) >= 6) then
            local clear = true
            for _, pos in ipairs(blocked) do if L.distance(pos, p) < 4.5 then clear = false break end end
            for _, pos in ipairs(result) do if L.distance(pos, p) < 1.8 then clear = false break end end
            for _, guard in ipairs(team.guards) do
                if valid(guard.entity) and L.distance(GetEntityCoords(guard.entity), p) < 2 then clear = false break end
            end
            if clear then
                result[#result + 1] = p
                if #result == count then break end
            end
        end
    end
    return result
end

RegisterNetEvent('tby-sp:spawnReady', function(id)
    local owner = source
    local guard = type(id) == 'string' and pendingSpawns[id]
    if not guard or not valid(guard.entity) or NetworkGetEntityOwner(guard.entity) ~= owner
        or os.time() >= guard.spawnDeadline or GetEntityHealth(guard.entity) <= 0 then return end
    FreezeEntityPosition(guard.entity, false)
    guard.healthConfirmed = true
    pendingSpawns[id] = nil
end)

function T.deploy(source, citizen, agency, ids, road, destination, footPoints, dispatchPoints)
    local ped = player(source)
    if not ped then return nil, 'Your character is unavailable.' end
    local team = getTeam(source, citizen, agency)
    local now = os.time()
    if now < team.nextDispatch then return nil, 'Dispatch is on cooldown.' end
    if #team.guards + #ids > L.capacity(agency.level) or T.total() + #ids > C.globalLimit then
        return nil, 'Active deployment capacity reached.'
    end
    local at, heading = GetEntityCoords(ped), GetEntityHeading(ped)
    local original = #team.guards
    local dispatch
    local positions = deployPoints(team, footPoints, #ids, at, at)
    if #positions < #ids and original == 0 and road and destination and L.distance(road, destination) >= 18.0 and #team.cars == 0 then
        local roadside = deployPoints(team, dispatchPoints, #ids, road, at, road)
        if #roadside == #ids then
            dispatch = spawnCar(team, C.dispatchVehicle, road, road.heading)
            if dispatch then positions = roadside end
        end
    end
    if #positions == 0 then return nil, 'No safe spawn point found nearby.' end
    local count = math.min(#positions, #ids)
    for i = 1, count do
        if not spawnGuard(team, ids[i], positions[i], heading) then
            for j = #team.guards, original + 1, -1 do removeGuard(team, j, false) end
            if dispatch then removeCar(dispatch) table.remove(team.cars) end
            return nil, 'OneSync could not create the team.'
        end
    end
    if dispatch then
        team.dispatch = { car = dispatch.entity, count = math.min(#ids, dispatch.seats + 1),
            deadline = now + 60, boardUntil = now + 20, phase = 'boarding', target = destination }
    end
    team.nextDispatch = now + C.dispatchCooldown
    team.status = dispatch and 'Dispatch boarding' or 'Team deployed'
    return function()
        team.dispatch = nil
        team.nextDispatch = now
        for i = #team.guards, original + 1, -1 do removeGuard(team, i, false) end
        if dispatch then removeCar(dispatch) table.remove(team.cars) end
    end, nil, count
end

function T.vehicle(source, citizen, agency, asset, road)
    local team = getTeam(source, citizen, agency)
    if #team.cars >= C.maxEscortVehicles + 1 then return nil, 'Fleet deployment limit reached.' end
    for _, entry in ipairs(team.cars) do if entry.id == asset.id then return nil, 'This vehicle is already deployed.' end end
    for _, entry in pairs(T.released) do
        if entry.id == asset.id and entry.citizen == citizen then
            return nil, 'The previous vehicle is still occupied.'
        end
    end
    local spec = C.fleet[asset.spec]
    if not road or not spec then return nil, 'No suitable nearby road position.' end
    local entry = spawnCar(team, spec, road, road.heading, asset.id, asset.condition)
    if not entry then return nil, 'Vehicle creation failed.' end
    return entry
end

function T.storeCar(team, id)
    for i, entry in ipairs(team.cars) do
        if entry.id == id then
            if valid(entry.entity) and (occupiedByPlayer(entry.entity) or GetEntitySpeed(entry.entity) > 1.5) then
                return nil, 'Park the vehicle and have every player step out first.'
            end
            local health = valid(entry.entity) and GetVehicleBodyHealth(entry.entity) or 0
            return math.max(0, math.floor(health)), function()
                removeCar(entry)
                table.remove(team.cars, i)
            end
        end
    end
    return nil, 'Vehicle is already in storage.'
end

local function carInfo(car, team, playerCar)
    if not valid(car) then return end
    if car == playerCar then
        return { entity = car, seats = team.seats and team.seats.car == car and team.seats.count or 0 }
    end
    for _, entry in ipairs(team.cars) do if entry.entity == car then return entry end end
end

function T.requestPickup(team, guards, position, hint)
    for _, guard in ipairs(guards) do
        local car = GetVehiclePedIsIn(guard.entity, false)
        local fleetCar = carInfo(car, team)
        local assignedCar = valid(car) and team.driver == guard.id and team.chauffeurCar == car
            and GetEntityRoutingBucket(car) == team.bucket
        if (fleetCar or assignedCar) and (not team.driver or team.driver == guard.id)
            and GetPedInVehicleSeat(car, -1) == guard.entity then
            local point = L.point(hint)
            if not point or L.distance(point, position) > 35.0 then
                return false, 'Move closer to a road to request a pickup.'
            end
            team.dispatch, team.order = nil, nil
            team.driver, team.chauffeurCar = guard.id, car
            team.pickup = { car = car, point = point, deadline = os.time() + 45 }
            if fleetCar then
                Entity(car).state:set('doorslockstate', 1, true)
                SetVehicleDoorsLocked(car, 1)
            end
            team.status = 'Chauffeur coming to pick you up'
            return true
        end
    end
    return false
end

local function send(guard, command)
    local owner = NetworkGetEntityOwner(guard.entity)
    if not owner or owner < 1 then return end
    local now = GetGameTimer()
    local signature = L.orderKey(command)
    if guard.signature ~= signature or guard.owner ~= owner then
        guard.revision = (guard.revision or 0) + 1
        guard.owner, guard.signature, guard.resend = owner, signature, 0
    end
    if now < guard.resend then return end
    guard.resend = now + 2200
    command.token, command.guard = guard.token, NetworkGetNetworkIdFromEntity(guard.entity)
    command.revision = guard.revision
    command.combat, command.driving, command.armor = guard.combat, guard.driving, guard.armor
    if command.car and (L.drivingModes[command.mode] or command.mode == 'park'
        or (command.mode == 'leave' and command.park)) then
        local car = NetworkGetEntityFromNetworkId(command.car)
        if valid(car) and GetPedInVehicleSeat(car, -1) == guard.entity then
            local carOwner = NetworkGetEntityOwner(car)
            if carOwner and carOwner > 0 and carOwner ~= owner then
                TriggerClientEvent('tby-sp:prepareVehicle', carOwner, command)
            end
        end
    end
    TriggerClientEvent('tby-sp:task', owner, command)
end

local function seatsFor(car, reservations)
    reservations[car.entity] = reservations[car.entity] or {}
    return reservations[car.entity]
end

local function canBoard(guard, driver)
    return guard.mode == 'follow' or guard.mode == 'ready' or guard.mode == 'nonlethal'
        or guard.mode == 'close' or guard.mode == 'distance' or guard == driver
end

local function canUseEscort(team, car, driver)
    local occupant = GetPedInVehicleSeat(car, -1)
    if occupant == 0 then return true end
    for _, guard in ipairs(team.guards) do
        if guard.entity == occupant then return guard ~= driver and canBoard(guard, driver) end
    end
    return false
end

local function reachableSeat(car, position)
    return car and GetEntitySpeed(car.entity) < 1.5 and L.distance(GetEntityCoords(car.entity), position) < 40
end

local function allocate(car, reservations, driver)
    if not car then return end
    local used = seatsFor(car, reservations)
    local occupied = {}
    for seat = -1, car.seats - 1 do occupied[seat] = GetPedInVehicleSeat(car.entity, seat) ~= 0 end
    local seat = L.freeSeat(driver and 0 or car.seats, occupied, used, driver)
    if seat ~= nil then used[seat] = true end
    return seat
end

local function inSafeZone(pos)
    for _, zone in ipairs(C.safeZones) do if L.distance(pos, zone) <= zone.radius then return true end end
    return false
end

local function authorizeThreat(team, entity, allowPlayer, duration, priority)
    local client = player(team.source, true)
    if not client or not valid(entity) or entity == client or GetEntityType(entity) ~= 1
        or (IsPedAPlayer(entity) and not allowPlayer)
        or GetEntityHealth(entity) <= 0 or GetEntityRoutingBucket(entity) ~= team.bucket then return false end
    local clientPos, attackerPos = GetEntityCoords(client), GetEntityCoords(entity)
    if inSafeZone(clientPos) or inSafeZone(attackerPos) or L.distance(attackerPos, clientPos) > 35 then return false end
    for _, other in pairs(T.active) do
        for _, guard in ipairs(other.guards) do if guard.entity == entity then return false end end
    end
    local now = os.time()
    local previous = team.threat
    priority = priority or 1
    if previous and previous.untilTime > now and valid(previous.entity) and GetEntityHealth(previous.entity) > 0
        and L.distance(clientPos, GetEntityCoords(previous.entity)) <= 38 and not inSafeZone(GetEntityCoords(previous.entity)) then
        local oldPriority = previous.priority or 1
        if previous.entity == entity then
            previous.untilTime = math.max(previous.untilTime, now + duration)
            previous.priority = math.max(oldPriority, priority)
            return true
        end
        if priority < oldPriority or (priority == oldPriority and now < (previous.switchAfter or 0)) then return false end
    end
    team.threat = { entity = entity, untilTime = now + duration, priority = priority, switchAfter = now + 2 }
    return true
end

AddEventHandler('weaponDamageEvent', function(sender, damage)
    local team = T.active[sender]
    local net = team and type(damage) == 'table' and L.index(damage.hitGlobalId, 65535)
    if net then authorizeThreat(team, NetworkGetEntityFromNetworkId(net), C.defendAgainstPlayers, 15) end
end)

RegisterNetEvent('tby-sp:assistHit', function(net)
    local team = T.active[source]
    if not team or not L.index(net, 65535) then return end
    local target = NetworkGetEntityFromNetworkId(net)
    local attacker = player(source)
    if attacker and valid(target) and GetEntityType(target) == 1 and GetPedSourceOfDamage(target) == attacker then
        authorizeThreat(team, target, C.defendAgainstPlayers, 15)
    end
end)

local function watchDamage(team, state, ped, health)
    local armor = GetPedArmour(ped) or 0
    local damaged = state.ped == ped and (health < state.health or armor < state.armor)
    state.ped, state.health, state.armor = ped, health, armor
    if damaged then
        authorizeThreat(team, GetPedSourceOfDamage(ped), C.defendAgainstPlayers, 15, state == team.clientDamage and 3 or 2)
    end
end

function T.clearOpponent(team)
    if team.threat and team.threat.entity == team.enemy then team.threat = nil end
    delete(team.enemy)
    team.enemy, team.encounter = nil, nil
end

function T.contractOpponent(team, spec, accepted)
    if team.encounter == accepted then return end
    local position = spec.hostile
    if not position or inSafeZone(position) or #team.guards == 0 then return end
    local target = team.guards[1].entity
    if not valid(target) then return end
    local enemy = CreatePed(4, joaat(position.model), position.x, position.y, position.z, 0.0, true, true)
    if not valid(enemy) then return end
    SetEntityRoutingBucket(enemy, team.bucket)
    SetEntityOrphanMode(enemy, 2)
    team.enemy, team.encounter = enemy, accepted
    authorizeThreat(team, enemy, false, 45)
    TaskCombatPed(enemy, target, 0, 16)
end

local function trip(team, car, now)
    local order = team.order
    if not order then return { mode = 'park' } end
    local escort = team.departureEscort
    if escort then
        if now < team.departureUntil and valid(escort) and GetPedInVehicleSeat(escort, -1) == 0 then
            return { mode = 'park' }
        end
        team.departureEscort, team.departureUntil = nil, nil
    end
    if order.mode == 'escort' then
        local target = NetworkGetEntityFromNetworkId(order.target)
        if not valid(target) or GetEntityType(target) ~= 2 or GetEntityRoutingBucket(target) ~= team.bucket
            or target == car or L.distance(GetEntityCoords(target), GetEntityCoords(car)) > C.maxGuardRange then
            team.order = nil
            team.status = 'Follow target unavailable'
            return { mode = 'park' }
        end
    end
    if order.mode == 'navigate' or order.mode == 'pullOver' then
        if L.distance(GetEntityCoords(car), order.point) <= (order.mode == 'pullOver' and 3.0 or 8.0) then
            team.order = nil
            team.status = 'Destination reached'
            team.arriving = team.formation.id == 'arrival'
            return { mode = 'park' }
        end
    end
    if order.mode ~= 'park' then
        local at = GetEntityCoords(car)
        if not team.driveAnchor or L.distance(at, team.driveAnchor) > 4.0 then
            team.driveAnchor, team.driveSince = at, now
        elseif now - team.driveSince > 45 then
            team.order = nil
            team.status = 'Route stalled. Set a new destination.'
            return { mode = 'park' }
        end
    end
    return order
end

local function update(source, team)
    local client = player(source, true)
    if not client or team.bucket ~= GetPlayerRoutingBucket(source) then T.clear(source) return end
    local clientPos, now = GetEntityCoords(client), os.time()
    team.clientDamage = team.clientDamage or {}
    watchDamage(team, team.clientDamage, client, GetEntityHealth(client))
    local vipCar = GetVehiclePedIsIn(client, false)
    if not valid(vipCar) then vipCar = nil end
    if not vipCar and team.lastVipCar and team.driver then
        team.dismountedChauffeur = team.driver
    elseif vipCar then
        team.dismountedChauffeur = nil
    end
    team.lastVipCar = vipCar
    local pickup = team.pickup
    if pickup and (vipCar or not valid(pickup.car) or now >= pickup.deadline) then
        if not vipCar then team.status = 'Pickup ended. Chauffeur on standby.' end
        team.pickup, pickup = nil, nil
    end
    if not vipCar then team.arriving = nil end

    for i = #team.guards, 1, -1 do
        local g = team.guards[i]
        if valid(g.entity) and g.healthConfirmed then
            watchDamage(team, g, g.entity, GetEntityHealth(g.entity))
        end
        if not valid(g.entity) then
            removeGuard(team, i, false)
        elseif not g.healthConfirmed then
            if now >= g.spawnDeadline then
                team.status = 'Guard spawn failed. Redeploy from Dispatch.'
                removeGuard(team, i, false)
            end
        elseif GetEntityHealth(g.entity) <= 0 then
            removeGuard(team, i, true)
        elseif L.distance(clientPos, GetEntityCoords(g.entity)) > C.maxGuardRange * 2 and not team.dispatch then
            team.status = 'Separated guard recalled'
            removeGuard(team, i, false)
        end
    end
    if now >= (team.nextBlips or 0) then
        team.nextBlips = now + 1
        local markers = {}
        for _, guard in ipairs(team.guards) do
            if guard.healthConfirmed then
                local at = GetEntityCoords(guard.entity)
                markers[#markers + 1] = { token = guard.token, name = guard.name, x = at.x, y = at.y, z = at.z }
            end
        end
        TriggerClientEvent('tby-sp:guardBlips', source, markers)
    end
    local primary = carInfo(vipCar or team.chauffeurCar, team, vipCar)
    if not primary and not vipCar and team.driver then
        local assigned = team.chauffeurCar
        if valid(assigned) and GetEntityRoutingBucket(assigned) == team.bucket then
            primary = { entity = assigned, seats = 0 }
        else
            for _, entry in ipairs(team.cars) do
                if valid(entry.entity) and (not primary
                    or L.distance(GetEntityCoords(entry.entity), clientPos) < L.distance(GetEntityCoords(primary.entity), clientPos)) then
                    primary = entry
                end
            end
        end
    end
    local dispatch = team.dispatch
    if dispatch then
        if not valid(dispatch.car) or now >= dispatch.deadline or vipCar == dispatch.car
            or (dispatch.phase == 'boarding' and now >= dispatch.boardUntil
                and GetPedInVehicleSeat(dispatch.car, -1) == 0) then
            team.dispatch, dispatch = nil, nil
            team.status = 'Dispatch regrouping'
        elseif dispatch.phase == 'travel' then
            local at = GetEntityCoords(dispatch.car)
            if L.distance(at, dispatch.target) < 9 then
                team.dispatch, dispatch = nil, nil
                team.status = 'Team arrived'
            elseif L.distance(at, dispatch.motionAnchor) >= 2.5 then
                dispatch.motionAnchor, dispatch.lastMotion = at, now
            elseif now - dispatch.lastMotion >= 16 then
                team.failedDispatchCar = dispatch.car
                team.dispatch, dispatch = nil, nil
                team.status = 'Dispatch vehicle stalled. Guards approaching on foot.'
            end
        end
    end

    local driver = team.driver and T.guard(team, team.driver)
    local convoy = {}
    if vipCar and not dispatch then
        for _, entry in ipairs(team.cars) do
            if valid(entry.entity) and entry.entity ~= vipCar and entry.entity ~= team.failedDispatchCar
                and L.distance(GetEntityCoords(entry.entity), clientPos) < 45 and #convoy < C.maxEscortVehicles
                and canUseEscort(team, entry.entity, driver) then
                convoy[#convoy + 1] = entry
            end
        end
    end
    local reservations, convoyAssignments = {}, {}
    if driver and primary then seatsFor(primary, reservations)[-1] = true end
    local driverCar = primary and primary.entity
    if not team.arriving then
        for _, entry in ipairs(convoy) do
            local escort = entry.entity
            if GetPedInVehicleSeat(escort, -1) == 0 and GetEntitySpeed(escort) < 1.5 then
                local selected, nearest
                for _, guard in ipairs(team.guards) do
                    if guard ~= driver and guard.healthConfirmed and canBoard(guard, driver) and not convoyAssignments[guard] then
                        local current = GetVehiclePedIsIn(guard.entity, false)
                        local canTransfer = team.prioritizeConvoy or guard.escortCar == escort
                        if current == escort or (canTransfer and (current == 0
                            or (current == vipCar and GetEntitySpeed(vipCar) < 1.3
                                and GetPedInVehicleSeat(vipCar, -1) ~= guard.entity))) then
                            local distance = L.distance(GetEntityCoords(escort), GetEntityCoords(guard.entity))
                            local assigned = guard.assignment and guard.assignment.car == escort
                                and guard.assignment.seat == -1 and now < guard.assignment.expires
                            local priority = current == escort and -2 or (assigned and -1 or distance)
                            if distance < 40 and (not nearest or priority < nearest) then
                                selected, nearest = guard, priority
                            end
                        end
                    end
                end
                if selected then
                    convoyAssignments[selected] = entry
                    seatsFor(entry, reservations)[-1] = true
                end
            end
        end
    end
    local convoyCount = 0
    local driveOrder = driver and driverCar and vipCar == driverCar and trip(team, driverCar, now)
    local narrow = team.formation.pattern == 'file' or (team.seats and team.seats.narrow and now - team.seats.at <= 4)
    local function followOrder(guard, index)
        local x, y = L.offset(team.formation, index, #team.guards, narrow)
        if guard.trait == 'Protective' then x, y = x * 0.9, y * 0.9 end
        if guard.mode == 'close' then x, y = x * 0.72, y * 0.72 end
        if guard.mode == 'distance' then x, y = x * 1.35, y * 1.35 end
        return { mode = 'follow', player = source, x = x, y = y, discipline = guard.discipline, urgent = now < team.panicUntil }
    end
    local teamThreat = team.threat
    if teamThreat and (not valid(teamThreat.entity) or GetEntityHealth(teamThreat.entity) <= 0
        or now >= teamThreat.untilTime or inSafeZone(clientPos)
        or L.distance(clientPos, GetEntityCoords(teamThreat.entity)) > 38) then
        team.threat, teamThreat = nil, nil
    end

    local seatedDispatch, dispatchDriverSeated = 0, false
    for i, guard in ipairs(team.guards) do
        local car = GetVehiclePedIsIn(guard.entity, false)
        if valid(car) then
            local info = carInfo(car, team, vipCar)
            if info then
                for seat = -1, info.seats - 1 do
                    if GetPedInVehicleSeat(car, seat) == guard.entity then
                        seatsFor(info, reservations)[seat] = true
                    end
                end
            end
        end
        local command
        local boarding = canBoard(guard, driver)
        local chauffeurOnFoot = not vipCar and team.dismountedChauffeur == guard.id
            and not pickup
        local convoyCar = convoyAssignments[guard]
        local escortActive = vipCar and car ~= vipCar and carInfo(car, team)
            and GetPedInVehicleSeat(car, -1) == guard.entity
        local primaryActive = vipCar and car == vipCar
        local waitingDriver = driver == guard and primary and car == primary.entity
            and GetPedInVehicleSeat(car, -1) == guard.entity
        local moveToDriverSeat = driver == guard and primary and car == primary.entity
            and not waitingDriver and GetPedInVehicleSeat(car, -1) == 0
        if not guard.healthConfirmed then
            command = { mode = 'spawn' }
        elseif dispatch and i <= dispatch.count then
            local seat = i - 2
            if car == dispatch.car and GetPedInVehicleSeat(car, seat) == guard.entity then
                seatedDispatch = seatedDispatch + 1
                if i == 1 then dispatchDriverSeated = true end
                command = { mode = 'seated', car = NetworkGetNetworkIdFromEntity(car), seat = seat }
                if i == 1 and dispatch.phase == 'travel' then
                    command = { mode = 'pickup', car = NetworkGetNetworkIdFromEntity(car),
                        point = dispatch.target, speed = team.reckless and C.recklessSpeed or C.driveSpeed,
                        style = team.reckless and C.recklessStyle or nil, dispatch = true }
                end
            elseif dispatch.phase == 'boarding' and GetPedInVehicleSeat(dispatch.car, seat) == 0 then
                command = { mode = 'board', car = NetworkGetNetworkIdFromEntity(dispatch.car), seat = seat,
                    assistBoard = true }
            end
        elseif valid(car) then
            local carNet = NetworkGetNetworkIdFromEntity(car)
            if chauffeurOnFoot then
                command = { mode = 'leave', car = carNet, park = true }
            elseif moveToDriverSeat then
                command = { mode = 'seatDriver', car = carNet }
            elseif waitingDriver then
                team.chauffeurCar = car
                command = { mode = 'park', car = carNet }
                if team.status == 'Park and free the driver seat' or team.status == 'Chauffeur assigned' then
                    team.status = 'Chauffeur ready'
                end
                if pickup and car == pickup.car then
                    if L.distance(GetEntityCoords(car), pickup.point) > 9.0 then
                        command = { mode = 'pickup', car = carNet, point = pickup.point, speed = math.min(C.driveSpeed, 8.0) }
                    else
                        team.status = 'Pickup arrived. Use a passenger door.'
                        team.pickup, pickup = nil, nil
                    end
                elseif driveOrder then
                    for key, value in pairs(driveOrder) do command[key] = value end
                    local fast = team.reckless and L.drivingModes[command.mode] and command.mode ~= 'pullOver'
                    command.style = fast and C.recklessStyle or nil
                    command.speed = fast and C.recklessSpeed or C.driveSpeed
                end
            elseif guard.mode == 'leave' or (driver == guard and primary and car ~= primary.entity) then
                command = { mode = 'leave', car = carNet, park = true }
            elseif team.arriving or (car == team.failedDispatchCar and car ~= vipCar) then
                command = { mode = 'leave', car = carNet, park = carInfo(car, team) ~= nil }
            elseif convoyCar then
                command = { mode = car == convoyCar.entity and 'seatDriver' or 'leave', car = carNet }
            elseif boarding and not vipCar and guard.escortCar == car
                and GetPedInVehicleSeat(car, -1) == guard.entity
                and L.distance(GetEntityCoords(car), clientPos) < 32 then
                command = { mode = 'park', car = carNet }
            elseif boarding and escortActive then
                guard.escortCar = car
                convoyCount = convoyCount + 1
                command = { mode = 'escort', car = carNet, target = NetworkGetNetworkIdFromEntity(vipCar),
                    speed = C.recklessSpeed, style = C.recklessStyle | 256,
                    spacing = guard.role == 'Convoy support' and 22 or 26 }
            elseif boarding and (primaryActive or (vipCar and carInfo(car, team))) then
                command = { mode = 'seated', car = carNet }
            else
                command = { mode = 'leave', car = carNet, park = carInfo(car, team) ~= nil }
            end
        elseif boarding and (vipCar or (guard == driver and not chauffeurOnFoot)) and not dispatch and not team.arriving then
            local assignment = guard.assignment
            local guardPos = GetEntityCoords(guard.entity)
            local target, seat
            if convoyCar then
                target, seat = convoyCar, -1
            elseif assignment and now < assignment.expires and valid(assignment.car)
                and GetPedInVehicleSeat(assignment.car, assignment.seat) == 0 then
                local info = carInfo(assignment.car, team, vipCar)
                if reachableSeat(info, guardPos) then
                    if guard ~= driver and vipCar and not seatsFor(info, reservations)[assignment.seat] then
                        target, seat = info, assignment.seat
                        seatsFor(info, reservations)[seat] = true
                    elseif guard == driver and assignment.seat == -1 and assignment.car == driverCar then
                        target, seat = info, -1
                    end
                end
            elseif assignment and now >= assignment.expires then
                guard.nextBoard = now + 4
            end
            if not target and now >= (guard.nextBoard or 0) then
                if guard == driver then
                    if reachableSeat(primary, guardPos) and GetPedInVehicleSeat(primary.entity, -1) == 0 then
                        target, seat = primary, -1
                    end
                elseif vipCar and reachableSeat(primary, guardPos) then
                    seat = allocate(primary, reservations, false)
                    if seat ~= nil then target = primary end
                end
                if not target and guard ~= driver then
                    for _, entry in ipairs(convoy) do
                        if reachableSeat(entry, guardPos) then
                            local hasDriver = GetPedInVehicleSeat(entry.entity, -1) ~= 0 or seatsFor(entry, reservations)[-1]
                            seat = allocate(entry, reservations, not hasDriver)
                            if seat ~= nil then target = entry break end
                        end
                    end
                end
            end
            if reachableSeat(target, guardPos) then
                if not assignment or assignment.car ~= target.entity or assignment.seat ~= seat or now >= assignment.expires then
                    guard.assignment = { car = target.entity, seat = seat, expires = now + C.seatTimeout }
                end
                command = { mode = 'board', car = NetworkGetNetworkIdFromEntity(target.entity), seat = seat }
            else
                guard.assignment = nil
                command = followOrder(guard, i)
            end
        elseif guard.mode == 'guard' and guard.guardPoint then
            local x, y = L.offset(team.formation, i, #team.guards, false)
            command = { mode = 'guardLocation', point = { x = guard.guardPoint.x + x, y = guard.guardPoint.y + y, z = guard.guardPoint.z } }
        elseif guard.mode == 'protect' and valid(guard.protectedVehicle) then
            local carTarget = guard.protectedVehicle
            if GetEntitySpeed(carTarget) < 1.5 and L.distance(GetEntityCoords(carTarget), clientPos) < 35.0 then
                local x, y = L.offset(team.formation, i, #team.guards, false)
                command = { mode = 'protectVehicle', car = NetworkGetNetworkIdFromEntity(carTarget), x = x, y = y }
            else
                command = { mode = 'hold' }
            end
        elseif guard.mode == 'hold' and guard.guardPoint
            and L.distance(GetEntityCoords(guard.entity), guard.guardPoint) > 2 then
            command = { mode = 'guardLocation', point = guard.guardPoint }
        elseif guard.mode == 'hold' or guard.mode == 'protect' then
            command = { mode = 'hold', heading = guard.heading }
        else
            command = followOrder(guard, i)
        end

        local threat = teamThreat and teamThreat.entity
        if guard.healthConfirmed and threat and guard.mode ~= 'standDown' and not inSafeZone(GetEntityCoords(threat))
            and L.distance(GetEntityCoords(guard.entity), GetEntityCoords(threat)) < 22 + guard.awareness * 0.13
                + (guard.mode == 'ready' and 4 or 0) then
            if not valid(car) then
                command = { mode = 'defend', target = NetworkGetNetworkIdFromEntity(threat), player = source,
                    armed = guard.weaponReady == true and guard.mode ~= 'nonlethal', playerThreat = IsPedAPlayer(threat) }
            elseif not (waitingDriver and car == vipCar) and GetEntitySpeed(car) < 1.3
                and not (command and (L.drivingModes[command.mode] or command.mode == 'seatDriver')) then
                command = { mode = 'leave', car = NetworkGetNetworkIdFromEntity(car), park = false }
            end
        elseif guard.mode == 'standDown' then
            if valid(car) and GetPedInVehicleSeat(car, -1) == guard.entity then
                command = { mode = 'park', car = NetworkGetNetworkIdFromEntity(car) }
            else
                command = { mode = 'hold' }
            end
        end
        command = command or { mode = 'hold' }
        if command.mode ~= 'defend' then
            command.armed = guard.weaponReady == true and not valid(car) and guard.mode ~= 'standDown'
                and guard.mode ~= 'nonlethal' and guard.healthConfirmed == true and not inSafeZone(clientPos)
        end
        local armed = command.armed == true
        if guard.armed ~= armed then
            guard.armed = armed
            Entity(guard.entity).state:set('tbySecurityGuard', { token = guard.token, armed = armed, name = guard.name }, true)
        end
        guard.state = command.mode == 'spawn' and 'Preparing to deploy' or command.mode
        send(guard, command)
    end
    if dispatch and dispatch.phase == 'boarding' and dispatchDriverSeated
        and (seatedDispatch == dispatch.count or now >= dispatch.boardUntil) then
        dispatch.phase, team.status = 'travel', 'Dispatch en route'
        dispatch.motionAnchor, dispatch.lastMotion = GetEntityCoords(dispatch.car), now
    end
    team.convoyCount = convoyCount
end

function T.inspect(source, net, count, narrow, hint)
    local team = T.active[source]
    local ped = player(source)
    if not team or not ped then return end
    local car = GetVehiclePedIsIn(ped, false)
    if valid(car) and L.index(net, 65535) and NetworkGetNetworkIdFromEntity(car) == net and (count == 0 or L.index(count, 15)) then
        team.seats = { car = car, count = count, narrow = narrow == true, at = os.time() }
        if C.autoFleet and hint and not team.dispatch then
            local driver = team.driver and T.guard(team, team.driver)
            local eligible, available, escorts = {}, 0, 0
            local demand = 0
            for _, guard in ipairs(team.guards) do
                if guard.healthConfirmed and canBoard(guard, driver) and guard ~= driver then
                    eligible[guard.entity], demand = true, demand + 1
                end
            end
            for seat = 0, count - 1 do
                local occupant = GetPedInVehicleSeat(car, seat)
                if occupant == 0 or eligible[occupant] then available = available + 1 end
            end
            local position = GetEntityCoords(ped)
            for _, entry in ipairs(team.cars) do
                if entry.entity ~= car and entry.entity ~= team.failedDispatchCar and valid(entry.entity)
                    and canUseEscort(team, entry.entity, driver) then
                    local nearby = L.distance(GetEntityCoords(entry.entity), position) < 45
                    local driverOnDuty = eligible[GetPedInVehicleSeat(entry.entity, -1)]
                    if nearby or driverOnDuty then
                        for seat = -1, entry.seats - 1 do
                            local occupant = GetPedInVehicleSeat(entry.entity, seat)
                            if eligible[occupant] or (nearby and occupant == 0) then available = available + 1 end
                        end
                        escorts = escorts + 1
                    end
                end
            end
            if (available < demand or (team.prioritizeConvoy and escorts == 0 and demand > 0))
                and escorts < C.maxEscortVehicles then
                local point = T.road(source, position, hint)
                if not point then return end
                local escort
                for _, asset in ipairs(team.fleet or {}) do
                    if asset.condition >= 250 then
                        escort = T.vehicle(source, team.citizen, { fleet = team.fleet }, asset, point)
                        if escort then break end
                    end
                end
                if not escort then
                    local temporary = 0
                    for i = #team.cars, 1, -1 do
                        local entry = team.cars[i]
                        if entry.temporary and entry.entity ~= car then
                            local occupied = valid(entry.entity) and occupiedByPlayer(entry.entity)
                            for _, guard in ipairs(team.guards) do
                                if GetVehiclePedIsIn(guard.entity, false) == entry.entity then occupied = true break end
                            end
                            if not occupied and (not valid(entry.entity)
                                or L.distance(GetEntityCoords(entry.entity), position) >= 45) then
                                removeCar(entry)
                                table.remove(team.cars, i)
                            else
                                temporary = temporary + 1
                            end
                        elseif entry.temporary then
                            temporary = temporary + 1
                        end
                    end
                    if temporary < C.maxEscortVehicles then
                        escort = spawnCar(team, C.dispatchVehicle, point, point.heading)
                        if escort then escort.temporary = true end
                    end
                end
                if escort then
                    if not team.order then team.status = 'Escort vehicle delivered' end
                    return escort
                end
            end
        end
    elseif car == 0 and net == 0 then
        team.seats = { car = 0, count = 0, narrow = narrow == true, at = os.time() }
    end
end

function T.scriptedThreat(source, entity)
    local team = T.active[source]
    return team ~= nil and authorizeThreat(team, entity, false, 15)
end

CreateThread(function()
    while true do
        Wait(C.taskInterval)
        for entity in pairs(T.released) do
            if not valid(entity) then
                T.released[entity] = nil
            elseif not occupiedByPlayer(entity) and GetEntitySpeed(entity) < 1.5 then
                delete(entity)
                T.released[entity] = nil
            end
        end
        for source, team in pairs(T.active) do
            local ok, err = xpcall(update, debug.traceback, source, team)
            if not ok then
                print(('[tby-securityphone] Team %d: %s'):format(source, err))
                T.clear(source)
            end
        end
    end
end)

AddEventHandler('playerDropped', function() T.clear(source) end)
AddEventHandler('qbx_core:server:playerLoggedOut', function(source) T.clear(source) end)
AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then for source in pairs(T.active) do T.clear(source) end end
end)

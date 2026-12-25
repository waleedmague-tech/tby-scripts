-- Run with Lua 5.4 from the resource directory. All engine and framework state is simulated.
local callbacks, events, threads, sent = {}, {}, {}, {}
local clock, now = 1000, 100000
local entities = {
    [1] = { health = 200, model = 1, pos = { x = 0, y = 0, z = 30 }, type = 1, player = true },
    [2] = { health = 200, model = 1, pos = { x = 0, y = 0, z = 30 }, type = 1, player = true }
}
local users = { [1] = 'VIP-A', [2] = 'VIP-B' }
local hasPhone, failures, bank = true, false, 50000
local rows = {}
local serial = 100
local function copy(value)
    if type(value) ~= 'table' then return value end
    local result = {}
    for k, v in pairs(value) do result[k] = copy(v) end
    return result
end

json = { encode = copy, decode = copy }
lib = { callback = { register = function(name, fn) callbacks[name] = fn end } }
MySQL = {
    single = { await = function(_, args) return copy(rows[args[1]]) end },
    update = { await = function(sql, args)
        if sql:find('INSERT', 1, true) then
            rows[args[1]] = rows[args[1]] or { agency = copy(args[2]), revision = 0 }
            return 1
        end
        if failures then failures = false error('Expected test database failure') end
        local row = rows[args[2]]
        if row.revision ~= args[3] then return 0 end
        row.agency, row.revision = copy(args[1]), row.revision + 1
        return 1
    end }
}
local exp = {
    qbx_core = {
        GetPlayer = function(_, src) return users[src] and { PlayerData = { citizenid = users[src], metadata = {} } } end,
        RemoveMoney = function(_, _, _, amount) if amount > bank then return false end bank = bank - amount return true end
    },
    ox_inventory = {
        GetSlot = function(_, _, slot) if hasPhone and slot == 1 then return { count = 1, name = 'security_phone', metadata = {} } end end
    }
}
exports = setmetatable(exp, { __call = function() end })
os.time = function() return now end
function GetGameTimer() return clock end
function GetPlayerPed(id) return entities[id] and id or 0 end
function GetPlayerRoutingBucket() return 0 end
function GetPlayers() return { '1', '2' } end
function DoesEntityExist(e) return entities[e] ~= nil end
function GetEntityHealth(e) return entities[e].health end
function GetEntityType(e) return entities[e].type end
function GetEntityHeading() return 0 end
function GetEntitySpeed(e) return entities[e].speed or 0 end
function GetEntityCoords(e) return assert(entities[e], 'missing entity').pos end
function IsPedAPlayer(e) return entities[e].player == true end
function GetPedArmour(e) return entities[e].armor end
function GetPedSourceOfDamage(e) return entities[e].attacker or 0 end
function SetPedArmour(e, value) entities[e].armor = value end
function GetVehiclePedIsIn(e) return entities[e] and entities[e].car or 0 end
function GetPedInVehicleSeat(e, seat) return entities[e].seats and entities[e].seats[seat] or 0 end
function GetEntityRoutingBucket(e) return entities[e].bucket or 0 end
function GetVehicleBodyHealth(e) return entities[e].body or 1000 end
function SetVehicleBodyHealth(e, v) entities[e].body = v end
function SetVehicleDoorsLocked(e, value) entities[e].lock = value end
function GetAllVehicles()
    local vehicles = {}
    for id, e in pairs(entities) do if e.type == 2 then vehicles[#vehicles+1] = id end end
    return vehicles
end
function SetEntityRoutingBucket(e, bucket) entities[e].bucket = bucket end
function SetEntityOrphanMode() end
function FreezeEntityPosition(e, value) entities[e].frozen = value end
function DeleteEntity(e) entities[e] = nil end
function NetworkGetEntityOwner(e) return entities[e].owner or 1 end
function NetworkGetNetworkIdFromEntity(e) return e end
function NetworkGetEntityFromNetworkId(e) return entities[e] and e or 0 end
function GetResourceState() return 'missing' end
function GetCurrentResourceName() return 'tby-securityphone' end
function Entity(e) return { state = { set = function(_, k, v) entities[e][k] = v end } } end
function joaat(name) return name end
local function create(model, x, y, z, kind)
    serial = serial + 1
    entities[serial] = { model = model, health = 200, pos = { x = x, y = y, z = z }, type = kind, seats = {} }
    return serial
end
function CreateVehicleServerSetter(model, _, x, y, z) return create(model, x, y, z, 2) end
function CreatePed(_, model, x, y, z) return create(model, x, y, z, 1) end
function TaskCombatPed() end
function TriggerClientEvent(name, receiver, command) sent[#sent+1] = { name = name, receiver = receiver, order = copy(command) } end
function RegisterNetEvent(name, fn) events[name] = fn end
function AddEventHandler(name, fn)
    local previous = events[name]
    events[name] = function(...)
        if previous then previous(...) end
        fn(...)
    end
end
function RegisterCommand() end
function CreateThread(fn) threads[#threads+1] = coroutine.create(fn) end
function Wait() coroutine.yield() end

dofile('config/settings.lua')
dofile('shared/logic.lua')
dofile('server/store.lua')
dofile('server/teams.lua')
dofile('server/phone.lua')
local T, C, L = SecurityTeams, SecurityConfig, SecurityLogic
local function call(src, action, args)
    clock = clock + 600
    args = args or {}
    if action == 'deploy' and not args.footPoints then
        local at = entities[src].pos
        args.footPoints = {
            { x = at.x, y = at.y + 8, z = at.z + 0.15 },
            { x = at.x + 3, y = at.y + 8, z = at.z + 0.15 }
        }
    end
    return callbacks['tby-sp:action'](src, action, args)
end
local function open(src, slot)
    clock = clock + 600
    return callbacks['tby-sp:open'](src, slot or 1)
end
local function tick(thread)
    local ok, err = coroutine.resume(threads[thread])
    assert(ok, err)
end
local function seat(car, index, ped)
    entities[car].seats[index], entities[ped].car = ped, car
end
local function leave(car, index, ped)
    entities[car].seats[index], entities[ped].car = nil, nil
end
local function order(ped)
    for i = #sent, 1, -1 do if sent[i].order.guard == ped then return sent[i] end end
end
local function ready(guard, owner)
    source = owner or NetworkGetEntityOwner(guard.entity)
    events['tby-sp:spawnReady'](guard.token)
end

assert(not call(1, 'deposit', { choice = 1 }).ok)
assert(not open(1, 2).ok)
assert(open(1).ok and open(2).ok)
assert(call(1, 'recruit', { choice = 1, price = 0 }).data.balance == C.initialBalance - C.recruits[1].price)
assert(not call(1, 'recruit', { choice = 1 }).ok)
assert(not call(2, 'dismiss', { guard = 1 }).ok)
assert(not call(1, 'deposit', { choice = 2.5 }).ok)
local deposit = call(1, 'deposit', { choice = 2, amount = 5000000 })
assert(deposit.ok and deposit.data.balance == 10000 and bank == 45000)
assert(call(1, 'recruit', { choice = 2 }).ok)
assert(call(1, 'recruit', { choice = 3 }).ok)
hasPhone = false
assert(not call(1, 'deploy').ok)
hasPhone = true
assert(not call(1, 'deploy', { footPoints = {} }).ok)
failures = true
assert(not call(1, 'deploy').ok)
assert(T.total() == 0, 'DB failure must roll back spawned guards')
assert(call(1, 'deploy').ok and T.total() == 2)
assert(not call(1, 'deploy', { guard = 3 }).ok)
assert(not call(2, 'command', { guard = 1, mode = 'hold' }).ok)
assert(not call(1, 'command', { mode = 'attack', target = 2 }).ok)
assert(not T.scriptedThreat(1, 2))
tick(1)
tick(1)
local team = assert(T.active[1])
local first, second = team.guards[1], team.guards[2]
assert(order(first.entity).order.mode == 'spawn' and entities[first.entity].frozen)
ready(first, 2)
assert(not first.healthConfirmed and entities[first.entity].frozen)
ready(first)
ready(second)
assert(first.healthConfirmed and not entities[first.entity].frozen)
tick(1)
assert(order(first.entity).order.mode == 'follow')
assert(call(1, 'command', { mode = 'draw', guard = first.id }).ok)
tick(1)
assert(order(first.entity).order.armed == true and order(first.entity).order.mode == 'follow')
assert(call(1, 'command', { mode = 'holster', guard = first.id }).ok)
tick(1)
assert(order(first.entity).order.armed == false)
assert(call(1, 'command', { mode = 'follow', guard = first.id }).ok)
local npc = create('attacker', 3, 0, 30, 1)
entities[1].attacker, entities[1].health = npc, 185
tick(1)
assert(order(first.entity).order.mode == 'defend' and order(first.entity).order.target == npc)
assert(order(first.entity).order.armed == false and order(second.entity).order.armed == false)
assert(call(1, 'command', { mode = 'draw' }).ok)
tick(1)
assert(order(first.entity).order.armed and order(second.entity).order.armed)
assert(call(1, 'command', { mode = 'holster' }).ok)
tick(1)
assert(not order(first.entity).order.armed and not order(second.entity).order.armed)
DeleteEntity(npc)
entities[1].attacker, entities[1].health = 2, 170
tick(1)
local retaliation = order(first.entity).order
assert(retaliation.mode == 'defend' and retaliation.target == 2 and retaliation.playerThreat)
team.threat = nil
entities[first.entity].owner = 2
tick(1)
assert(order(first.entity).receiver == 2)

local car = create('test-vip', 0, 0, 30, 2)
seat(car, -1, 1)
T.inspect(1, car, 1, false)
assert(call(1, 'chauffeur', { guard = first.id }).ok)
assert(team.status == 'Park and free the driver seat' and GetPedInVehicleSeat(car, -1) == 1)
assert(call(1, 'chauffeur').ok)
assert(call(1, 'command', { mode = 'follow', guard = first.id }).ok)
assert(call(1, 'buyVehicle', { choice = 1 }).ok)
local fleet = call(1, 'snapshot').data.vehicles[1]
T.inspect(1, car, 1, false, { x = 20, y = 0, z = 30, heading = 0 })
assert(#team.cars == 1, 'Overflow should retrieve an owned escort vehicle')
assert(not call(1, 'deployVehicle', { vehicle = fleet.id, road = { x = 40, y = 0, z = 30, heading = 0 } }).ok)
local escort = team.cars[1].entity
assert(entities[escort].lock == 1 and entities[escort].doorslockstate == 1)
tick(1)
assert(order(first.entity).order.mode == 'board' and order(first.entity).order.car == car and order(first.entity).order.seat == 0)
assert(order(second.entity).order.car == escort and order(second.entity).order.seat == -1)
seat(car, 0, first.entity)
seat(escort, -1, second.entity)
tick(1)
assert(order(second.entity).order.mode == 'escort')
assert(not call(1, 'drive', { mode = 'navigate', point = { x = 90, y = 0, z = 30 } }).ok)
leave(car, -1, 1)
tick(1)
assert(order(second.entity).order.mode == 'leave' and order(second.entity).order.park)
entities[escort].lock, entities[escort].doorslockstate = 2, 2
assert(not call(1, 'command', { mode = 'follow', guard = second.id }).ok)
assert(call(1, 'command', { mode = 'follow', guard = second.id, pickupPoint = { x = 0, y = 0, z = 30 } }).ok)
assert(entities[escort].lock == 1 and entities[escort].doorslockstate == 1)
tick(1)
assert(order(second.entity).order.mode == 'pickup')
entities[escort].pos = { x = 6, y = 0, z = 30 }
tick(1)
assert(order(second.entity).order.mode == 'park')
assert(entities[second.entity].tbySecurityGuard.name == 'Morgan Hayes')
leave(car, 0, first.entity)
leave(escort, -1, second.entity)
seat(escort, 0, 1)
T.inspect(1, escort, 3, false)
seat(escort, 1, second.entity)
assert(call(1, 'chauffeur', { guard = second.id }).ok)
tick(1)
assert(order(second.entity).order.mode == 'seatDriver' and GetPedInVehicleSeat(escort, 0) == 1)
leave(escort, 1, second.entity)
seat(escort, -1, second.entity)
entities[escort].owner = 2
assert(call(1, 'drive', { mode = 'navigate', point = { x = 90, y = 0, z = 30 } }).ok)
tick(1)
assert(order(second.entity).order.mode == 'navigate')
local prep = sent[#sent-1]
assert(prep.name == 'tby-sp:prepareVehicle' and prep.receiver == 2 and prep.order.car == escort)
assert(call(1, 'drive', { mode = 'park' }).ok)
assert(not call(1, 'storeVehicle', { vehicle = fleet.id }).ok)
assert(call(1, 'recall').ok and T.total() == 0)
assert(DoesEntityExist(escort), 'Recall must preserve occupied vehicle')
assert(not call(1, 'deployVehicle', { vehicle = fleet.id, road = { x = 40, y = 0, z = 30, heading = 0 } }).ok)
leave(escort, 0, 1)
tick(1)
assert(not DoesEntityExist(escort))

assert(call(1, 'train', { guard = 1, course = 'driving' }).ok)
now = now + C.trainingTime + 1
local trained = call(1, 'snapshot').data.personnel[1]
assert(trained.driving == C.recruits[1].driving + 8 and trained.xp == 35)
assert(not trained.trainingUntil)
assert(call(1, 'deploy', { guard = 1 }).ok)
local redeployed = T.active[1].guards[1].entity
entities[redeployed].health = 0
ready(T.active[1].guards[1])
tick(1)
assert(T.guard(T.active[1], 1), 'Uninitialized guard must not be marked injured')
entities[redeployed].health = 200
ready(T.active[1].guards[1])
tick(1)
entities[redeployed].health = 0
tick(1)
tick(2)
tick(2)
assert(call(1, 'snapshot').data.personnel[1].state == 'Recovering')
assert(not call(1, 'deploy', { guard = 1 }).ok)
local a = rows['VIP-A'].agency
a.balance = 10000
now = now + C.dispatchCooldown
assert(call(1, 'deploy', { guard = 2 }).ok)
ready(T.active[1].guards[1])
local contractSpec = C.contracts[1]
entities[1].pos = contractSpec
entities[T.active[1].guards[1].entity].pos = contractSpec
assert(call(1, 'contract', { choice = 1 }).ok)
local balanceBefore = rows['VIP-A'].agency.balance
for _ = 1, 8 do now = now + 5 tick(2) end
local result = call(1, 'snapshot').data
assert(result.balance == balanceBefore + contractSpec.reward and not result.contract and result.reputation == 1)
assert(not call(1, 'contract', { choice = 1 }).ok)
events['qbx_core:server:playerLoggedOut'](1)
assert(T.total() == 0 and not call(1, 'snapshot').ok)
assert(call(2, 'recruit', { choice = 1 }).ok)
assert(call(2, 'deploy', {
    road = { x = 30, y = 0, z = 30, heading = 0 },
    pickupPoint = { x = 6, y = 0, z = 30 },
    dispatchPoints = { { x = 30, y = 0, z = 30 }, { x = 30, y = 4, z = 30 }, { x = 30, y = 8, z = 30 } }
}).ok)
local dispatchTeam = T.active[2]
local pendingGuard = dispatchTeam.guards[1]
assert(dispatchTeam.dispatch and GetEntityCoords(pendingGuard.entity).y == 8, 'Dispatch must reject positions inside or beside the SUV')
entities[pendingGuard.entity].health = 0
now = now + 13
tick(1)
assert(not DoesEntityExist(pendingGuard.entity) and not T.losses['VIP-B'], 'Spawn timeout must not create a medical injury')
assert(L.point({ x = math.huge, y = 0, z = 0 }) == nil)
assert(L.freeSeat(3, { [0] = true }, { [1] = true }, false) == 2)
assert(L.freeSeat(2, { [0] = true }, { [1] = true }, false) == nil)
for _, formation in ipairs(C.formations) do
    local positions = {}
    for i = 1, 10 do
        local x, y = L.offset(formation, i, 10, false)
        local position = ('%g,%g'):format(x, y)
        assert(not positions[position], formation.label .. ' overlaps a slot')
        positions[position] = true
    end
end
print('Security Phone Lua integration checks passed')

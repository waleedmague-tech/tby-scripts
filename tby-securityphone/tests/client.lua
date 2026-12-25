-- Simulate vehicle ownership and the park-to-drive transition in the client script.
local handlers, threads, calls = {}, {}, {}
local clock, ownsCar, engineOn = 1000, true, false
local collisionReady, frozen, acknowledgements = false, false, 0
local driverSeat, carSpeed, transferred = 10, 0, 0
local weapon, weaponsIssued, attacks, allyY = 'WEAPON_UNARMED', 0, 0, 0
local appearanceChanged
local function record(name) calls[#calls + 1] = name end
function joaat(value) return value end
function AddStateBagChangeHandler(_, _, handler) appearanceChanged = handler end
function AddEventHandler() end
function RegisterNetEvent(name, fn) handlers[name] = fn end
function CreateThread(fn) threads[#threads + 1] = coroutine.create(fn) end
function Wait() coroutine.yield() end
function GetGameTimer() return clock end
function NetworkDoesEntityExistWithNetworkId(net) return net == 10 or net == 20 or net == 40 end
function NetworkGetEntityFromNetworkId(net) return net end
function DoesEntityExist(e) return e == 10 or e == 20 end
function NetworkHasControlOfEntity(e) return e == 10 or (e == 20 and ownsCar) end
function IsEntityAPed(e) return e == 10 or e == 40 end
function IsPedAPlayer() return false end
function IsEntityDead() return false end
function GetPedInVehicleSeat() return driverSeat end
function GetVehiclePedIsIn() return 20 end
function IsVehicleSeatFree() return driverSeat == 0 end
function SetPedIntoVehicle(ped, car, seat)
    assert(ped == 10 and car == 20 and seat == -1 and driverSeat == 0)
    driverSeat, transferred = ped, transferred + 1
end
function GetEntitySpeed() return carSpeed end
function GetEntityCoords(entity)
    if entity == 30 then return { x = 14, y = allyY, z = 30 } end
    if entity == 40 then return { x = 20, y = 0, z = 30 } end
    return { x = 10, y = 0, z = 30 }
end
function GetEntityFromStateBagName() return 30 end
function GetPlayerFromServerId() return -1 end
function GetEntityHealth() return 200 end
function FreezeEntityPosition(_, value) frozen = value end
function RequestCollisionAtCoord() end
function HasCollisionLoadedAroundEntity() return collisionReady end
function TriggerServerEvent(name, id)
    assert(name == 'tby-sp:spawnReady' and id == 'test')
    acknowledgements = acknowledgements + 1
end
function GetIsVehicleEngineRunning() return engineOn end
function Entity(e) return { state = { tbySecurityGuard = e == 10 and { token = 'test' } or nil } } end
function SetBlockingOfNonTemporaryEvents() end
function SetPedFleeAttributes() end
function SetPedCanRagdoll() end
function SetPedAccuracy() end
function SetDriverAbility() end
function SetDriverAggressiveness() end
function SetPedCanBeDraggedOut() end
function AddRelationshipGroup() end
function SetRelationshipBetweenGroups() end
function SetPedRelationshipGroupHash() end
function SetCanAttackFriendly() end
function SetPedDropsWeaponsWhenDead() end
function SetPedCanSwitchWeapon() end
function RemoveAllPedWeapons() weapon = 'WEAPON_UNARMED' end
function GetSelectedPedWeapon() return weapon end
function SetCurrentPedWeapon(_, value) weapon = value end
function GiveWeaponToPed() weaponsIssued = weaponsIssued + 1 end
function TaskCombatPed(_, target) assert(target == 40) attacks = attacks + 1 end
function ClearPedTasks() record('clear') end
function BringVehicleToHalt() record('halt') end
function StopBringVehicleToHalt() record('release') end
function SetVehicleHandbrake(_, value) assert(value == false) record('handbrake') end
function SetVehicleEngineOn(_, value) assert(value == true) engineOn = true record('engine') end
function TaskVehicleDriveToCoordLongrange(_, _, x, y, z)
    assert(x == 34 and y == 10 and z == 30 and engineOn)
    record('drive')
end

dofile('config/settings.lua')
dofile('shared/logic.lua')
dofile('client/guards.lua')

local function tick(ms)
    clock = clock + (ms or 650)
    local ok, err = coroutine.resume(threads[1])
    assert(ok, err)
end
local function command(mode, revision)
    return { token = 'test', guard = 10, car = 20, mode = mode, revision = revision,
        combat = 40, driving = 40, armed = false, point = { x = 34, y = 10, z = 30 }, speed = 8.0 }
end
local function receive(event, value, sender)
    source = sender or 65535
    handlers[event](value)
end

tick()
receive('tby-sp:task', command('spawn', 0))
tick()
assert(frozen and acknowledgements == 0 and #calls == 0)
collisionReady = true
tick(1000)
assert(frozen and acknowledgements == 1 and #calls == 0)
receive('tby-sp:task', command('park', 1))
tick()
assert(not frozen)
assert(table.concat(calls, ',') == 'clear,halt')

local route = command('pickup', 2)
receive('tby-sp:task', route)
tick()
assert(table.concat(calls, ',') == 'clear,halt,release,handbrake,engine,drive')
receive('tby-sp:task', route)
tick()
assert(#calls == 6, 'Repeated heartbeat must preserve the running task')

local retry = command('navigate', 3)
receive('tby-sp:prepareVehicle', retry, 42)
assert(#calls == 6, 'Ignore commands outside the server event')
ownsCar = false
receive('tby-sp:prepareVehicle', retry)
assert(#calls == 6, 'Preparation requires vehicle control')
ownsCar = true
receive('tby-sp:prepareVehicle', retry)
assert(#calls == 9)
receive('tby-sp:task', retry)
tick()
assert(#calls == 10 and calls[10] == 'drive', 'The ped owner must use the existing preparation')

driverSeat, carSpeed = 99, 0
receive('tby-sp:task', command('seatDriver', 4))
tick()
assert(transferred == 0)
driverSeat, carSpeed = 0, 4
tick()
assert(transferred == 0)
carSpeed = 0
tick()
assert(transferred == 1)

local defense = command('defend', 5)
defense.target = 40
receive('tby-sp:task', defense)
tick()
assert(attacks == 1 and weaponsIssued == 0 and weapon == 'WEAPON_UNARMED')
appearanceChanged('ally', nil, { token = 'friendly' })
defense = command('defend', 6)
defense.target, defense.armed = 40, true
receive('tby-sp:task', defense)
tick()
assert(weaponsIssued == 1 and weapon == 'WEAPON_UNARMED', 'Hold fire with an ally in the line of fire')
allyY = 6
tick()
assert(weapon == 'WEAPON_COMBATPISTOL')
defense = command('defend', 7)
defense.target = 40
receive('tby-sp:task', defense)
tick()
assert(weapon == 'WEAPON_UNARMED' and weaponsIssued == 1)
print('Security Phone client driving and defense checks passed')

local S = TBYRCS.Storage
local B = TBYRCS.Bridge
local useRates = {}
local I = { pending = {}, locks = {} }
TBYRCS.Installations = I
local settings = Config.Installation
local refundKey = "tby_rcs:module_refunds:v1"
local _, savedRefunds = pcall(json.decode, GetResourceKvpString(refundKey) or "{}")
I.refunds = type(savedRefunds) == "table" and savedRefunds or {}
local function saveRefunds()
    SetResourceKvp(refundKey, json.encode(I.refunds))
end
local function fail(message)
    error({ userMessage = message }, 0)
end
local function userMessage(reason)
    if type(reason) == "table" and reason.userMessage then
        return reason.userMessage
    end
    print("[tby_rcs] Service error: " .. tostring(reason))
    return "RCS service is unavailable. Please try again."
end
local function notify(src, message, kind)
    TriggerClientEvent("tby_rcs:notify", src, message, kind or "error")
end
local function player(src)
    return B.Identifier(src)
end
local function queueRefund(pending, metadata)
    local id = ("%s:%s:%s:%s"):format(pending.citizenid, os.time(), pending.started, math.random(100000, 999999999))
    metadata.rcsRefundId = id
    I.refunds[id] = { citizenid = pending.citizenid, metadata = metadata }
    saveRefunds()
end
local function deliverRefunds(src)
    local citizenid = player(src)
    if not citizenid then
        return
    end
    for id, refund in pairs(I.refunds) do
        if refund.citizenid == citizenid then
            local found = false
            for _, item in pairs(B.Items(src) or {}) do
                if item.name == settings.ModuleItem and item.metadata and item.metadata.rcsRefundId == id then
                    found = true
                    break
                end
            end
            if
                found
                or (
                    B.CanCarry(src, settings.ModuleItem, 1, refund.metadata)
                    and B.Add(src, settings.ModuleItem, 1, refund.metadata)
                )
            then
                I.refunds[id] = nil
                saveRefunds()
                if not found then
                    notify(src, "Your RCS module refund was returned.", "success")
                end
            end
        end
    end
end
local function release(src, pending)
    if I.pending[src] ~= pending then
        return
    end
    if pending.vehicleId and I.locks[pending.vehicleId] == src then
        I.locks[pending.vehicleId] = nil
    end
    if pending.token then
        pcall(function()
            exports.tby_lib:RevokeTicket(pending.token)
        end)
    end
    I.pending[src] = nil
    TriggerClientEvent("tby_rcs:serviceState", src, false)
end
function I.busy(src)
    return I.pending[src] ~= nil
end
function I.locked(vehicleId)
    return I.locks[vehicleId] ~= nil
end
local function ownerVehicle(src)
    local ped = GetPlayerPed(src)
    if ped == 0 or GetEntityHealth(ped) <= 0 then
        return nil, "You cannot work on the vehicle right now."
    end
    local vehicle = GetVehiclePedIsIn(ped, false)
    if
        vehicle == 0
        or not DoesEntityExist(vehicle)
        or GetEntityType(vehicle) ~= 2
        or GetPedInVehicleSeat(vehicle, -1) ~= ped
    then
        return nil, "Sit in your vehicle's driver seat first."
    end
    if GetVehicleType(vehicle) ~= "automobile" then
        return nil, "RCS requires a compatible car."
    end
    if
        GetPlayerRoutingBucket(src) ~= GetEntityRoutingBucket(vehicle)
        or #GetEntityVelocity(vehicle) > settings.MaxServiceSpeed
    then
        return nil, "Park the vehicle before working on RCS."
    end
    local citizenid = player(src)
    if not citizenid then
        return nil, "Character not ready."
    end
    local row, reason = S.vehicle(vehicle)
    if not row then
        return nil, reason
    end
    if row.citizenid ~= citizenid then
        return nil, "Only the registered owner can install or remove RCS."
    end
    return vehicle, row, citizenid
end
local function slotItem(src, slot, name)
    local item = B.GetSlot(src, slot)
    if not item or item.name ~= name or item.count < 1 then
        return
    end
    return item
end
local function returnMetadata(row, charge)
    local metadata = json.decode(json.encode(row.metadata or {}))
    metadata.rcsCharge = Config.PreservePortableCharge and charge or 1
    return metadata
end
local function begin(src, action, slot)
    if not S.ready then
        notify(src, "The RCS system is still starting.")
        return false
    end
    if I.pending[src] then
        notify(src, "Finish your current RCS service first.")
        return false
    end
    local name = action == "install" and settings.ModuleItem or settings.ToolItem
    if not slotItem(src, slot, name) then
        return false
    end
    local pending = { preparing = true, action = action, slot = slot, name = name, expires = GetGameTimer() + 45000 }
    I.pending[src] = pending
    local ok, reason = xpcall(function()
        local vehicle, row, citizenid = ownerVehicle(src)
        if not vehicle then
            fail(row)
        end
        -- Recheck after the database await before reserving this character/vehicle.
        if I.pending[src] ~= pending or GetVehiclePedIsIn(GetPlayerPed(src), false) ~= vehicle then
            fail("Service cancelled.")
        end
        if I.locks[row.id] then
            fail("This vehicle is already being serviced.")
        end
        pending.vehicleId = row.id
        I.locks[row.id] = src
        local record = S.get(row.id)
        if action == "install" and record.installed then
            fail("This vehicle already has RCS.")
        end
        if action == "remove" and not record.installed then
            fail("This vehicle has no RCS module to remove.")
        end
        if
            action == "remove" and not B.CanCarry(src, settings.ModuleItem, 1, returnMetadata(record, record.charge))
        then
            fail("Make room in your inventory for the RCS module.")
        end
        S.ensure(row.id)
        if I.pending[src] ~= pending or I.locks[row.id] ~= src then
            fail("Service cancelled.")
        end
        pending.vehicle = vehicle
        pending.netId = NetworkGetNetworkIdFromEntity(vehicle)
        pending.citizenid = citizenid
        pending.started = GetGameTimer()
        pending.preparing = false
        pending.duration = action == "install" and settings.InstallMs or settings.RemoveMs
        pending.token = exports.tby_lib:CreateTicket(src, "rcs:service", 45000)
        TriggerClientEvent("tby_rcs:serviceState", src, true)
    end, function(err)
        return err
    end)
    if not ok then
        release(src, pending)
        notify(src, userMessage(reason))
        return false
    end
    return { action = action, vehicle = pending.netId, duration = pending.duration, token = pending.token }
end
lib.callback.register("tby_rcs:beginService", function(src, action, slot)
    local now = GetGameTimer()
    if useRates[src] and now - useRates[src] < 1000 then
        return false
    end
    useRates[src] = now
    if action ~= "install" and action ~= "remove" then
        return false
    end
    if type(slot) ~= "number" and type(slot) ~= "string" then
        return false
    end
    if type(slot) == "string" and #slot > 100 then
        return false
    end
    return begin(src, action, slot)
end)
local function finish(src, name, slot)
    local pending = I.pending[src]
    if not pending or pending.preparing or pending.committing or name ~= pending.name or slot ~= pending.slot then
        return
    end
    pending.committing = true
    local success, message = false, nil
    local removedMetadata
    local ok, reason = xpcall(function()
        if GetGameTimer() < pending.started + pending.duration - 150 or GetGameTimer() > pending.expires then
            fail("RCS service was interrupted.")
        end
        local vehicle, row, citizenid = ownerVehicle(src)
        if not vehicle then
            fail(row)
        end
        if vehicle ~= pending.vehicle or row.id ~= pending.vehicleId or citizenid ~= pending.citizenid then
            fail("The vehicle or owner changed during service.")
        end
        if I.pending[src] ~= pending or pending.cancelled then
            fail("RCS service was cancelled.")
        end
        if not exports.tby_lib:ConsumeTicket(src, pending.token, "rcs:service") then
            fail("The RCS service ticket expired or was cancelled. Please try again.")
        end
        local current = slotItem(src, pending.slot, pending.name)
        if not current then
            fail("The required item is no longer in its slot.")
        end
        local record = S.get(row.id)
        if pending.cancelled or player(src) ~= citizenid or GetVehiclePedIsIn(GetPlayerPed(src), false) ~= vehicle then
            fail("RCS service was cancelled.")
        end
        if pending.action == "install" then
            if record.installed then
                fail("This vehicle already has RCS.")
            end
            local metadata = json.decode(json.encode(current.metadata or {}))
            local charge = Config.PreservePortableCharge and math.max(0, math.min(1, tonumber(metadata.rcsCharge) or 1))
                or 1
            if not B.Remove(src, settings.ModuleItem, 1, current.metadata, pending.slot, false, true) then
                fail("The RCS module could not be consumed.")
            end
            removedMetadata = metadata
            if not S.change(row.id, false, true, charge, metadata, citizenid, record.revision) then
                fail("The vehicle changed. Please try again.")
            end
            removedMetadata = nil
            record = {
                vehicle_id = row.id,
                installed = true,
                charge = charge,
                revision = record.revision + 1,
                metadata = metadata,
            }
            message = "RCS module installed."
        else
            if not record.installed then
                fail("This vehicle has no RCS module to remove.")
            end
            local charge = I.liveCharge and I.liveCharge(vehicle) or record.charge
            local metadata = returnMetadata(record, charge)
            if not B.CanCarry(src, settings.ModuleItem, 1, metadata) then
                fail("Make room in your inventory for the RCS module.")
            end
            if not S.change(row.id, true, false, charge, record.metadata, citizenid, record.revision) then
                fail("The vehicle changed. Please try again.")
            end
            if not B.Add(src, settings.ModuleItem, 1, metadata) then
                if not S.change(row.id, false, true, charge, record.metadata, citizenid, record.revision + 1) then
                    print(
                        ("[tby_rcs] CRITICAL: removal rollback failed for vehicle ID %s; review its installation record."):format(
                            row.id
                        )
                    )
                elseif I.onChange then
                    I.onChange(vehicle, {
                        vehicle_id = row.id,
                        installed = true,
                        charge = charge,
                        revision = record.revision + 2,
                        metadata = record.metadata,
                    }, src)
                end
                fail("The module could not be returned. Removal was cancelled.")
            end
            record = {
                vehicle_id = row.id,
                installed = false,
                charge = charge,
                revision = record.revision + 1,
                metadata = record.metadata,
            }
            message = "RCS removed. The module is back in your inventory."
        end
        if I.onChange then
            I.onChange(vehicle, record, src)
        end
        success = true
    end, function(err)
        return err
    end)
    if removedMetadata then
        local refunded = player(src) == pending.citizenid
            and B.Add(src, settings.ModuleItem, 1, removedMetadata, pending.slot)
        if not refunded then
            queueRefund(pending, removedMetadata)
            notify(src, "Your module refund is saved. It will return when inventory space is available.")
        end
    end
    release(src, pending)
    TriggerClientEvent(
        "tby_rcs:serviceResult",
        src,
        success,
        message or (not ok and userMessage(reason)) or "RCS service failed."
    )
end
RegisterNetEvent("tby_rcs:finishService", function(token)
    local src = source
    local pending = I.pending[src]
    if not pending or pending.token ~= token or type(token) ~= "string" then
        return
    end
    finish(src, pending.name, pending.slot)
end)
B.RegisterItems()
RegisterNetEvent("tby_rcs:cancelService", function()
    local pending = I.pending[source]
    if pending and not pending.committing then
        release(source, pending)
    end
end)
AddEventHandler("playerDropped", function()
    useRates[source] = nil
    local pending = I.pending[source]
    if pending then
        pending.cancelled = true
        if not pending.committing then
            release(source, pending)
        end
    end
end)
CreateThread(function()
    local nextRefundCheck = 0
    while true do
        Wait(1000)
        local now = GetGameTimer()
        for src, pending in pairs(I.pending) do
            if not pending.committing and now > pending.expires then
                release(src, pending)
            end
        end
        if now >= nextRefundCheck then
            for _, src in ipairs(GetPlayers()) do
                deliverRefunds(tonumber(src))
            end
            nextRefundCheck = now + 15000
        end
    end
end)

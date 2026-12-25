SecurityLogic = {}
local L, C = SecurityLogic, SecurityConfig

function L.index(value, limit)
    if type(value) ~= 'number' or value % 1 ~= 0 or value < 1 or value > limit then return nil end
    return value
end

function L.point(value)
    if type(value) ~= 'table' then return nil end
    for _, axis in ipairs({ 'x', 'y', 'z' }) do
        local v = value[axis]
        if type(v) ~= 'number' or v ~= v or math.abs(v) > 12000 then return nil end
    end
    return { x = value.x, y = value.y, z = value.z }
end

function L.distance(a, b)
    return ((a.x-b.x)^2 + (a.y-b.y)^2 + (a.z-b.z)^2)^0.5
end

function L.inFireLane(origin, target, position, width)
    local dx, dy, dz = target.x-origin.x, target.y-origin.y, target.z-origin.z
    local length = dx*dx + dy*dy + dz*dz
    if length < 0.1 then return false end
    local x, y, z = position.x-origin.x, position.y-origin.y, position.z-origin.z
    local along = (x*dx + y*dy + z*dz) / length
    if along < 0 or along > 1.05 then return false end
    return (x-dx*along)^2 + (y-dy*along)^2 + (z-dz*along)^2 < width^2
end

local orderFields = { 'mode', 'car', 'seat', 'target', 'player', 'x', 'y', 'speed', 'spacing', 'style', 'assistBoard', 'dispatch',
    'park', 'armed', 'playerThreat', 'discipline', 'urgent' }
L.drivingModes = { navigate = true, pullOver = true, cruise = true, escort = true, pickup = true }

function L.orderKey(command)
    local values = {}
    for i, field in ipairs(orderFields) do values[i] = tostring(command[field]) end
    local point = command.point
    if point then
        values[#values + 1] = ('%.2f,%.2f,%.2f'):format(point.x, point.y, point.z)
    end
    return table.concat(values, '|')
end

function L.guardOutfit(guard)
    local recruit = C.recruits[guard.recruit]
    local female = recruit and recruit.female == true or false
    local uniform = C.uniforms[guard.uniform]
    if guard.uniform ~= 1 and uniform then
        local model = female and uniform.femaleModel or (not female and uniform.model)
        if model then return model, guard.uniform, female end
    end
    if female then return recruit.model, 1, true end
    local model = recruit and recruit.model
    if model == 's_m_m_highsec_02' then return model, 1, false end
    return C.uniforms[1].model, 1, false
end

function L.capacity(level)
    return math.min(C.activeLimit, 10, C.slots[level] or C.slots[1])
end

function L.rank(xp)
    if xp >= 900 then return 'Specialist' end
    if xp >= 480 then return 'Executive' end
    if xp >= 240 then return 'Elite' end
    if xp >= 90 then return 'Professional' end
    return 'Recruit'
end

function L.offset(formation, slot, count, narrow)
    local row = math.ceil(slot / 2)
    local side = slot % 2 == 0 and 1 or -1
    if narrow or formation.pattern == 'file' then return 0, -formation.depth * slot end
    if formation.pattern == 'diamond' and slot <= 4 then
        if slot == 1 then return 0, formation.depth end
        if slot == 4 then return 0, -formation.depth * 1.4 end
        return side * formation.width, -0.6
    end
    if formation.pattern == 'front' and slot <= 2 then return side * formation.width, formation.depth end
    if formation.pattern == 'box' and count >= 4 and slot <= 2 then
        return side * formation.width, formation.depth
    end
    if formation.pattern == 'front' then row = row - 1 end
    return side * formation.width, -row * formation.depth
end

function L.freeSeat(capacity, occupied, reservations, allowDriver)
    for seat = allowDriver and -1 or 0, capacity - 1 do
        if not occupied[seat] and not reservations[seat] then return seat end
    end
end

function L.record(rows, entry)
    table.insert(rows, 1, entry)
    while #rows > C.historyLimit do table.remove(rows) end
end

function L.spend(agency, amount, label, now)
    if agency.balance < amount then return false end
    agency.balance = agency.balance - amount
    L.record(agency.ledger, { at = now, label = label, amount = -amount })
    return true
end

function L.eligible(guard, now)
    return guard and not guard.dismissed and not guard.deceased and not guard.offDuty
        and (guard.recoveryUntil or 0) <= now and (guard.trainingUntil or 0) <= now
        and (guard.unpaidSince or now) + C.salaryGrace > now
end

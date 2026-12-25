-- Visual nozzle layout and mixer only; never applies vehicle forces.
local M = RCS.M
local T = {}
RCS.Thrusters = T
function T.read(value)
    if type(value) ~= "table" then
        return
    end
    local result = {}
    for i = 1, 6 do
        local n = value[i]
        if not M.finite(n) or math.abs(n) > 1 then
            return
        end
        result[i] = n
    end
    return result
end
function T.active(command)
    if not command then
        return false
    end
    for i = 1, 6 do
        if math.abs(command[i]) > 0.02 then
            return true
        end
    end
    return false
end
function T.strength(port, command)
    local value = 0
    for i = 1, 6 do
        value = value + port.weights[i] * command[i]
    end
    return M.clamp(value, 0, 1)
end
function T.angles(force)
    local exhaust = -force
    return math.deg(math.atan(math.sqrt(exhaust.x ^ 2 + exhaust.y ^ 2), exhaust.z)),
        math.deg(math.atan(exhaust.x, -exhaust.y))
end
function T.layout(lo, hi, mount)
    local ports = {}
    local center = (lo + hi) * 0.5
    local size = hi - lo
    local offset = mount.Offset or { x = 0, y = 0, z = 0 }
    local delta = vector3(offset.x or 0, offset.y or 0, offset.z or 0)
    local x = size.x * mount.Width * 0.5
    local y = size.y * mount.Length * 0.5
    local z = lo.z + size.z * mount.SideHeight
    local function add(name, pos, force, weights)
        local pitch, yaw = T.angles(force)
        ports[#ports + 1] =
            { name = name, pos = pos + delta, force = force, pitch = pitch, yaw = yaw, weights = weights }
    end
    for _, sx in ipairs({ -1, 1 }) do
        for _, sy in ipairs({ -1, 1 }) do
            local weights = { 0, 0, 1, sy * 0.7, -sx * 0.7, 0 }
            add(
                ("bottom_%d_%d"):format(sx, sy),
                vector3(center.x + sx * x, center.y + sy * y, lo.z - mount.Clearance),
                vector3(0, 0, 1),
                weights
            )
            local inverse = { 0, 0, -1, -sy * 0.7, sx * 0.7, 0 }
            add(
                ("top_%d_%d"):format(sx, sy),
                vector3(center.x + sx * x, center.y + sy * y, hi.z + mount.Clearance),
                vector3(0, 0, -1),
                inverse
            )
        end
    end
    for _, sy in ipairs({ -1, 1 }) do
        for _, sign in ipairs({ -1, 1 }) do
            local exit = sign > 0 and lo.x - mount.Clearance or hi.x + mount.Clearance
            add(
                ("side_%d_%d"):format(sy, sign),
                vector3(exit, center.y + sy * y, z),
                vector3(sign, 0, 0),
                { sign, 0, 0, 0, 0, -sign * sy * 0.7 }
            )
        end
    end
    for _, sx in ipairs({ -1, 1 }) do
        for _, sign in ipairs({ -1, 1 }) do
            local exit = sign > 0 and lo.y - mount.Clearance or hi.y + mount.Clearance
            add(
                ("end_%d_%d"):format(sx, sign),
                vector3(center.x + sx * x, exit, z),
                vector3(0, sign, 0),
                { 0, sign, 0, 0, 0, sign * sx * 0.7 }
            )
        end
    end
    return ports
end

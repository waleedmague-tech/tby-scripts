RCS = { vehicle = 0, enabled = Config.Enabled, intensity = 0.0 }
local M = {}
RCS.M = M
function M.clamp(x, lo, hi)
    return math.max(lo, math.min(hi, x))
end
function M.dot(a, b)
    return a.x * b.x + a.y * b.y + a.z * b.z
end
function M.cross(a, b)
    return vector3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
end
function M.unit(v, fallback)
    local n = #v
    if n < 0.0001 then
        return fallback or vector3(0, 0, 1)
    end
    return v / n
end
function M.limit(v, n)
    local l = #v
    if l > n then
        return v * (n / l)
    end
    return v
end
function M.finite(n)
    return type(n) == "number" and n == n and math.abs(n) < 1e9
end
function M.valid(v)
    return M.finite(v.x) and M.finite(v.y) and M.finite(v.z)
end
function M.world(c, v)
    return c.right * v.x + c.forward * v.y + c.up * v.z
end
function M.localVector(c, v)
    return vector3(M.dot(v, c.right), M.dot(v, c.forward), M.dot(v, c.up))
end
function M.rotate(v, axis, angle)
    return v * math.cos(angle) + M.cross(axis, v) * math.sin(angle) + axis * (M.dot(axis, v) * (1 - math.cos(angle)))
end
function M.uprightFrame(heading, up)
    up = up or vector3(0, 0, 1)
    local forward = M.unit(heading - up * M.dot(heading, up), vector3(0, 1, 0))
    local right = M.unit(M.cross(forward, up), vector3(1, 0, 0))
    return { right = right, forward = M.cross(up, right), up = up }
end
local function quaternion(frame)
    local r, f, u = frame.right, frame.forward, frame.up
    local trace = r.x + f.y + u.z
    local w, x, y, z
    if trace > 0 then
        local s = math.sqrt(trace + 1) * 2
        w = s / 4
        x = (f.z - u.y) / s
        y = (u.x - r.z) / s
        z = (r.y - f.x) / s
    elseif r.x > f.y and r.x > u.z then
        local s = math.sqrt(math.max(0, 1 + r.x - f.y - u.z)) * 2
        w = (f.z - u.y) / s
        x = s / 4
        y = (f.x + r.y) / s
        z = (u.x + r.z) / s
    elseif f.y > u.z then
        local s = math.sqrt(math.max(0, 1 + f.y - r.x - u.z)) * 2
        w = (u.x - r.z) / s
        x = (f.x + r.y) / s
        y = s / 4
        z = (u.y + f.z) / s
    else
        local s = math.sqrt(math.max(0, 1 + u.z - r.x - f.y)) * 2
        w = (r.y - f.x) / s
        x = (u.x + r.z) / s
        y = (u.y + f.z) / s
        z = s / 4
    end
    return { w = w, x = x, y = y, z = z }
end
function M.rotationError(current, target)
    -- target * inverse(current): a world-space shortest rotation, including yaw.
    local a, b = quaternion(target), quaternion(current)
    local w = a.w * b.w + a.x * b.x + a.y * b.y + a.z * b.z
    local v = vector3(
        -a.w * b.x + a.x * b.w - a.y * b.z + a.z * b.y,
        -a.w * b.y + a.x * b.z + a.y * b.w - a.z * b.x,
        -a.w * b.z - a.x * b.y + a.y * b.x + a.z * b.w
    )
    if w < 0 then
        w = -w
        v = -v
    end
    local n = #v
    if n < 0.000001 then
        return vector3(0, 0, 0)
    end
    return v * (2 * math.atan(n, M.clamp(w, 0, 1)) / n)
end
function RCS.notify(message)
    return exports.tby_lib:Notify(tostring(message), "RCS")
end

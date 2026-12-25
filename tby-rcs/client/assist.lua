-- Assisted rotation only. No obstacle scans, clearance checks or collision braking.
local M, A, P = RCS.M, Config.Assistance, Config.Physics
local UP = vector3(0, 0, 1)
local AI = {}
RCS.AI = AI
local axes =
    { left = vector3(0, -1, 0), right = vector3(0, 1, 0), forward = vector3(-1, 0, 0), back = vector3(1, 0, 0) }
-- Unit-length compound axes keep diagonal flips at the same rotation speed.
axes.forward_left = M.unit(vector3(-1, -1, 0))
axes.forward_right = M.unit(vector3(-1, 1, 0))
axes.back_left = M.unit(vector3(1, -1, 0))
axes.back_right = M.unit(vector3(1, 1, 0))
function AI.request(c, action)
    if not A.Enabled or not RCS.enabled or not axes[action] or c.ai or c.righting or not c.inAir then
        return false
    end
    if c.up.z < 0.75 or #c.spin > A.MaxStartSpin or (A.StartMaxSpeed > 0 and #c.vel > A.StartMaxSpeed) then
        RCS.notify("Level out before the trick.")
        return false
    end
    if Config.Propellant.Enabled and c.charge < A.MinimumCharge then
        RCS.notify("Not enough fuel to complete a trick.")
        return false
    end
    local now = GetGameTimer()
    local start = M.uprightFrame(c.forward)
    local directions = {
        left = -start.right,
        right = start.right,
        forward_left = M.unit(start.forward - start.right),
        forward_right = M.unit(start.forward + start.right),
    }
    c.ai = {
        action = action,
        axis = axes[action],
        axisWorld = M.world(start, axes[action]),
        start = start,
        phase = "rotate",
        started = now,
        phaseAt = now,
        angle = 0,
        userRequested = true,
        targetAngle = math.pi * 2,
        completedTurns = 0,
        pendingDirection = directions[action],
    }
    c.flightHeading = start.forward
    return true
end
function AI.abort(c, reason, now)
    if not c.ai or c.ai.phase == "recover" then
        return
    end
    c.ai.phase = "recover"
    c.ai.phaseAt = now or GetGameTimer()
    if reason and reason ~= "" then
        RCS.notify(reason)
    end
end
function AI.update(c, input, dt, now)
    local ai = c.ai
    if not ai then
        return
    end
    if not input.enabled or not c.inAir then
        c.ai = nil
        return
    end
    -- Freeze the launch frame for the entire trick and recovery. Reusing A/D
    -- (or its smoothed release tail) as yaw used to rotate the flip axis mid-air.
    -- Steering resumes after recovery; a new chord can request a diagonal trick.
    local previousAxis = ai.axisWorld
    local headingRate = vector3(0, 0, 0)
    c.flightHeading = ai.start.forward
    local accel, status = RCS.flightAcceleration(c, input)
    local level = RCS.poseControl(c, ai.start, headingRate, A.PoseGain, A.MaxPoseCorrectionRate, A.PoseDamping)
    local lowFuel = Config.Propellant.Enabled and c.charge < 0.035
    if lowFuel or (A.MaxDuration > 0 and now - ai.started > A.MaxDuration * 1000) then
        AI.abort(c, "", now)
    end
    ai = c.ai
    local angular = level
    if ai.phase == "rotate" then
        local trackingAxis = M.unit(previousAxis + ai.axisWorld, ai.axisWorld)
        ai.angle = math.max(0, ai.angle + M.dot(M.world(c, c.spin) - headingRate, trackingAxis) * dt)
        local completed = math.floor((ai.angle + 0.005) / (math.pi * 2))
        if completed > ai.completedTurns then
            ai.completedTurns = completed
            ai.phaseAt = now
        end
        local held = input.shift and input.trickDirection == ai.action
        if held then
            if ai.targetAngle - ai.angle < A.RepeatLeadAngle then
                ai.targetAngle = ai.targetAngle + math.pi * 2
            end
        elseif ai.completedTurns > 0 then
            AI.abort(c, "", now)
        else
            ai.targetAngle = math.pi * 2
        end -- a tap completes its initial requested flip
        local error = ai.targetAngle - ai.angle
        local remaining = math.abs(error)
        local rate = (error >= 0 and 1 or -1)
            * math.min(A.RotationRate, math.sqrt(2 * A.RotationBrakeAcceleration * remaining))
        local target = {
            right = M.rotate(ai.start.right, ai.axisWorld, ai.angle),
            forward = M.rotate(ai.start.forward, ai.axisWorld, ai.angle),
            up = M.rotate(ai.start.up, ai.axisWorld, ai.angle),
        }
        angular = RCS.poseControl(
            c,
            target,
            headingRate + ai.axisWorld * rate,
            A.PoseGain,
            A.MaxPoseCorrectionRate,
            A.PoseDamping
        )
        if ai.action == "forward" or ai.action == "back" then
            -- Correct unwanted roll/yaw independently of the requested pitch.
            -- This is torque damping only: never teleport, snap or alter speed.
            local worldAngular = M.world(c, angular)
            local along = ai.axisWorld * M.dot(worldAngular, ai.axisWorld)
            angular = M.localVector(c, along + (worldAngular - along) * 1.5)
        end
        status = "STABILIZED " .. string.upper((ai.action:gsub("_", " ")))
        if
            (not held and remaining < 0.07 and #M.rotationError(c, ai.start) < 0.1 and #c.spin < 0.5)
            or now - ai.phaseAt > P.StuntTimeout * 1000
        then
            AI.abort(c, "", now)
        end
    end
    if ai.phase == "recover" then
        angular = level
        status = "AUTOMATIC LEVELING"
        if
            (#M.rotationError(c, ai.start) < 0.07 and #c.spin < 0.25)
            or now - ai.phaseAt > A.RecoveryMaxDuration * 1000
        then
            c.ai = nil
        end
    end
    local kick = vector3(0, 0, 0)
    if ai.pendingDirection then
        -- Forward/side tricks make only a tiny speed-preserving course change.
        -- Backward variants have no pending direction and preserve momentum.
        local horizontal = vector3(c.vel.x, c.vel.y, 0)
        local speed = #horizontal
        if speed > 0.0001 then
            local angle = math.atan(M.cross(horizontal, ai.pendingDirection).z, M.dot(horizontal, ai.pendingDirection))
            local limit = math.min(
                math.rad(math.max(0, A.MomentumTurnDegrees)),
                2 * math.asin(M.clamp(A.MomentumMaxDeltaSpeed / (2 * speed), 0, 1))
            )
            kick = M.rotate(horizontal, UP, M.clamp(angle, -limit, limit)) - horizontal
        end
        ai.pendingDirection = nil
    end
    return { accel = accel, angular = angular, status = status, kick = kick }
end

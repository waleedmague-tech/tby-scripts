local M, P = RCS.M, Config.Physics
local ZERO, UP = vector3(0, 0, 0), vector3(0, 0, 1)

function RCS.newContext(vehicle)
    local lo, hi = GetModelDimensions(GetEntityModel(vehicle))
    local size = hi - lo
    local mass = GetVehicleHandlingFloat(vehicle, "CHandlingData", "fMass")
    if not M.finite(mass) or mass < 1 then
        mass = 1500.0
    end
    size = vector3(math.max(size.x, 1), math.max(size.y, 1), math.max(size.z, 0.7))
    return {
        vehicle = vehicle,
        mass = mass,
        size = size,
        lo = lo,
        hi = hi,
        inertia = vector3(
            mass * (size.y ^ 2 + size.z ^ 2) / 12,
            mass * (size.x ^ 2 + size.z ^ 2) / 12,
            mass * (size.x ^ 2 + size.y ^ 2) / 12
        ),
        charge = 1.0,
        lastUse = 0,
        airTime = 0,
        nextJump = 0,
        suction = false,
        probes = {},
        hits = {},
        nextProbe = 0,
        jump = nil,
        stunt = nil,
        flight = false,
        hasFlight = false,
        targetHeight = nil,
        smoothSteer = 0,
        smoothThrottle = 0,
        tiltedTime = 0,
        nextRighting = 0,
        recoveryRequested = false,
    }
end

function RCS.telemetry(c, dt)
    -- FiveM returns forward, right, up, position in this order.
    c.forward, c.right, c.up, c.pos = GetEntityMatrix(c.vehicle)
    c.vel = GetEntityVelocity(c.vehicle)
    -- Derive spin from actual orientation changes. The game's rotation-velocity
    -- native has unusual coordinate conversion and must not feed this local PID.
    local worldSpin = ZERO
    if c.previousRight and dt > 0.0001 and dt < 0.25 then
        local axisSin = (
            M.cross(c.previousRight, c.right)
            + M.cross(c.previousForward, c.forward)
            + M.cross(c.previousUp, c.up)
        ) * 0.5
        local cosine = M.clamp(
            (M.dot(c.previousRight, c.right) + M.dot(c.previousForward, c.forward) + M.dot(c.previousUp, c.up) - 1)
                * 0.5,
            -1,
            1
        )
        local sine = #axisSin
        local angle = math.atan(sine, cosine)
        if sine > 0.000001 and angle < P.MaxOrientationStep then
            worldSpin = M.unit(axisSin) * (angle / dt)
        end
    end
    local spinBlend = 1 - math.exp(-math.max(dt, 0) / P.SpinFilterSeconds)
    c.filteredWorldSpin = (c.filteredWorldSpin or ZERO) + (worldSpin - (c.filteredWorldSpin or ZERO)) * spinBlend
    c.spin = M.localVector(c, M.limit(c.filteredWorldSpin, P.MaxMeasuredSpin))
    c.previousRight, c.previousForward, c.previousUp = c.right, c.forward, c.up
    c.inAir = IsEntityInAir(c.vehicle)
    c.grounded = IsVehicleOnAllWheels(c.vehicle) and not c.inAir
    c.airTime = not c.inAir and 0 or c.airTime + dt
    c.localVel = M.localVector(c, c.vel)
    return M.valid(c.pos)
        and M.valid(c.vel)
        and M.valid(c.spin)
        and M.valid(c.right)
        and M.valid(c.forward)
        and M.valid(c.up)
end

local function launchProbe(c, key, a, b, flags)
    c.probes[key] =
        { handle = StartShapeTestRay(a.x, a.y, a.z, b.x, b.y, b.z, flags, c.vehicle, 7), at = GetGameTimer() }
end

function RCS.scan(c, now)
    for key, probe in pairs(c.probes) do
        local status, hit, point, normal, entity = GetShapeTestResult(probe.handle)
        if status == 2 then
            c.hits[key] = (hit == 1 or hit == true) and { point = point, normal = normal, entity = entity, at = now }
                or nil
            c.probes[key] = nil
        elseif status == 0 or now - probe.at > 500 then
            c.probes[key], c.hits[key] = nil, nil
        end
    end
    for key, hit in pairs(c.hits) do
        if now - hit.at > 250 then
            c.hits[key] = nil
        end
    end
    if now < c.nextProbe then
        return
    end
    c.nextProbe = now + 60
    if not c.probes.ground then
        launchProbe(c, "ground", c.pos, c.pos - UP * (P.GroundProbeRange + c.size.z), 17)
    end
end

-- Lift and deliberate tricks use frame impulses. Passive correction uses gentle
-- continuous force pairs with a separate acceleration limit.
local function pointForce(c, f, offset, dt, trick)
    if trick then
        local impulse = f * (dt / c.mass)
        ApplyForceToEntity(
            c.vehicle,
            1,
            impulse.x,
            impulse.y,
            impulse.z,
            offset.x,
            offset.y,
            offset.z,
            0,
            true,
            true,
            true,
            false,
            true
        )
    else
        ApplyForceToEntity(c.vehicle, 0, f.x, f.y, f.z, offset.x, offset.y, offset.z, 0, true, true, false, false, true)
    end
end
local function apply(c, accel, angular, dt, trick, kick)
    if #accel > 0.001 or #angular > 0.001 or #kick > 0.001 then
        ActivatePhysics(c.vehicle)
    end
    if #accel > 0.001 then
        local impulse = accel * dt
        ApplyForceToEntityCenterOfMass(c.vehicle, 1, impulse.x, impulse.y, impulse.z, 0, false, true, false)
    end
    if #kick > 0.001 then
        ApplyForceToEntityCenterOfMass(c.vehicle, 1, kick.x, kick.y, kick.z, 0, false, true, false)
    end
    -- Equal/opposite force pairs create torque without adding linear acceleration.
    local tx, ty, tz = angular.x * c.inertia.x, angular.y * c.inertia.y, angular.z * c.inertia.z
    local a, b = math.max(c.size.y * 0.35, 0.5), math.max(c.size.x * 0.35, 0.5)
    if math.abs(tx) > 0.01 then
        pointForce(c, vector3(0, 0, tx / (2 * a)), vector3(0, a, 0), dt, trick)
        pointForce(c, vector3(0, 0, -tx / (2 * a)), vector3(0, -a, 0), dt, trick)
    end
    if math.abs(ty) > 0.01 then
        pointForce(c, vector3(0, 0, -ty / (2 * b)), vector3(b, 0, 0), dt, trick)
        pointForce(c, vector3(0, 0, ty / (2 * b)), vector3(-b, 0, 0), dt, trick)
    end
    if math.abs(tz) > 0.01 then
        pointForce(c, vector3(0, tz / (2 * b), 0), vector3(b, 0, 0), dt, trick)
        pointForce(c, vector3(0, -tz / (2 * b), 0), vector3(-b, 0, 0), dt, trick)
    end
end

local function attitude(c, desiredUp, yaw)
    local axis = M.cross(c.up, desiredUp)
    local alignment = M.clamp(M.dot(c.up, desiredUp), -1, 1)
    local angle = math.acos(alignment)
    if #axis < 0.01 and alignment < 0 then
        axis = c.forward
    end
    local error = M.localVector(c, M.unit(axis) * angle)
    return vector3(
        (M.clamp(error.x * P.PassiveAttitudeGain, -P.PassiveMaxRate, P.PassiveMaxRate) - c.spin.x) * P.PassiveDamping,
        (M.clamp(error.y * P.PassiveAttitudeGain, -P.PassiveMaxRate, P.PassiveMaxRate) - c.spin.y) * P.PassiveDamping,
        (yaw - c.spin.z) * P.PassiveDamping
    )
end
RCS.attitude = attitude
function RCS.rightingControl(c, up, direction)
    -- Recover around the car's length (local Y), so the roof rolls sideways.
    local alignment = M.clamp(M.dot(c.up, up), -1, 1)
    local rollError = math.atan(M.dot(c.right, up), alignment)
    if alignment < -0.2 and rollError * direction < 0 then
        rollError = direction * math.abs(rollError)
    end
    local rate = M.clamp(rollError * P.RightingGain, -P.RightingRollRate, P.RightingRollRate)
    local pitch = -c.spin.x * P.RightingDamping
    -- Only after the sideways roll is mostly done, gently settle residual pitch.
    if alignment > 0.65 and math.abs(rollError) < 0.4 then
        pitch = M.clamp(attitude(c, up, 0).x, -P.RightingPitchSettle, P.RightingPitchSettle)
    end
    return vector3(pitch, (rate - c.spin.y) * P.RightingDamping, -c.spin.z * P.RightingDamping)
end
function RCS.poseControl(c, target, worldRate, gain, maxCorrection, damping)
    local correction = M.limit(M.localVector(c, M.rotationError(c, target)) * gain, maxCorrection)
    return (M.localVector(c, worldRate) + correction - c.spin) * damping
end
function RCS.fuelCapacity(c)
    return Config.Propellant.CapacityNewtonSeconds
        * (Config.Propellant.ScaleWithMass and c.mass / Config.Propellant.ReferenceMass or 1)
end

-- World-space lift works throughout a roll; body tilt must not switch hover off.
function RCS.flightAcceleration(c, input)
    if not input.enabled or (Config.Propellant.Enabled and c.charge <= 0) then
        return ZERO, "EMPTY / OFF"
    end
    if not c.inAir and (not input.lift or c.up.z < 0.7) then
        return ZERO, "READY"
    end
    local requestedVz = input.lift and P.FlightVerticalSpeed or (input.shift and 0 or -P.SlowDescentSpeed)
    if c.verticalCommand == nil then
        c.verticalCommand = M.clamp(c.vel.z, -P.SlowDescentSpeed, P.FlightVerticalSpeed)
    end
    if c.verticalCommandTime ~= c.stepTime or c.verticalCommandTime == nil then
        local change = P.VerticalCommandRate * (c.stepDt or 1 / 60)
        local previous = c.verticalCommand
        c.verticalCommand = previous + M.clamp(requestedVz - previous, -change, change)
        c.verticalTargetForFrame = (previous + c.verticalCommand) * 0.5
        c.verticalCommandTime = c.stepTime
    end
    local desiredVz = c.verticalTargetForFrame or c.verticalCommand
    local status = input.lift and "ASCENDING" or (input.shift and "HOVERING" or "DESCENDING")
    if c.verticalMode ~= status then
        c.verticalMode = status
        c.verticalCompensation = 0
        c.previousVerticalError = nil
    end
    local error = desiredVz - c.vel.z
    local compensation = c.verticalCompensation or 0
    local raw = P.Gravity + error * P.VerticalDamping + compensation
    -- Integrate once per physics tick, including when the trick controller calls
    -- this same helper a second time. Mode changes clear old ascent bias.
    if c.stepTime and c.verticalUpdatedAt ~= c.stepTime then
        local steady = c.previousVerticalError
            and math.abs(error - c.previousVerticalError) / c.stepDt < P.VerticalSteadyErrorRate
        -- Do not store a large braking transient as a long-lived downward bias.
        local compensate = input.lift or math.abs(error) < P.VerticalIntegralErrorBand or steady
        if compensate and raw > -P.MaxDownwardAcceleration and raw < P.MaxLiftAcceleration then
            compensation = M.clamp(
                compensation + error * P.VerticalIntegralGain * c.stepDt,
                -P.MaxVerticalCompensation,
                P.MaxVerticalCompensation
            )
        end
        c.verticalCompensation = compensation
        c.verticalUpdatedAt = c.stepTime
        c.previousVerticalError = error
    end
    local az =
        M.clamp(P.Gravity + error * P.VerticalDamping + compensation, -P.MaxDownwardAcceleration, P.MaxLiftAcceleration)
    local nudge = ZERO
    if c.inAir and not input.shift and not c.ai and (input.brake or 0) <= 0 then
        if c.nudgeUpdatedAt ~= c.stepTime or c.nudgeUpdatedAt == nil then
            local frame = M.uprightFrame(c.flightHeading or c.forward)
            local command = M.limit(frame.forward * c.smoothThrottle + frame.right * c.smoothSteer, 1)
                * P.AirNudgeAcceleration
            local previous = c.airNudgeVelocity or ZERO
            local nextVelocity = M.limit(previous + command * (c.stepDt or 1 / 60), P.MaxAirNudgeVelocity)
            c.airNudgeVelocity = nextVelocity
            c.cachedNudge = (nextVelocity - previous) / (c.stepDt or 1 / 60)
            c.nudgeUpdatedAt = c.stepTime
        end
        nudge = c.cachedNudge or ZERO
    end
    return nudge + UP * az, status
end

function RCS.airBrakeAcceleration(c, input, dt)
    local strength = M.clamp(input.brake or 0, 0, 1)
    if not input.enabled or not c.flight or not c.inAir or input.lift or c.ai or c.righting or strength <= 0 then
        return ZERO
    end
    local horizontal = vector3(c.vel.x, c.vel.y, 0)
    local speed = #horizontal
    if speed < 0.0001 then
        return ZERO
    end
    -- Oppose actual travel, regardless of where the car points. The per-frame
    -- cap stops at zero rather than pushing the vehicle backwards.
    local deceleration = math.min(P.AirBrakeAcceleration or 8.0, speed / math.max(dt, 0.001)) * strength
    c.coastPrevious = nil
    c.airNudgeVelocity = ZERO
    c.cachedNudge = ZERO
    c.nudgeUpdatedAt = nil
    return -horizontal * (deceleration / speed)
end

function RCS.hoverCoastAcceleration(c, input, dt)
    if not c.flight or not c.inAir or not input.shift or input.lift or c.ai or c.righting or (input.brake or 0) > 0 then
        c.coastPrevious = nil
        return ZERO
    end
    local horizontal = vector3(c.vel.x, c.vel.y, 0)
    local previous = c.coastPrevious
    c.coastPrevious = horizontal
    local speed = #horizontal
    if not previous or speed < P.HoverCoastMinSpeed or #previous < P.HoverCoastMinSpeed then
        return ZERO
    end
    local direction = horizontal / speed
    -- Ignore abrupt turns/losses rather than restoring collision momentum.
    if M.dot(previous / #previous, direction) < 0.995 then
        return ZERO
    end
    local loss = M.dot(previous, direction) - speed
    if loss <= 0 or loss / dt > P.HoverCoastMaxLossRate then
        return ZERO
    end
    local acceleration = math.min(loss / dt * M.clamp(P.HoverCoastCompensation, 0, 0.95), P.HoverCoastMaxAcceleration)
    return direction * acceleration
end

function RCS.step(c, input, dt, now)
    c.stepTime = now
    c.stepDt = dt
    local active = input.enabled
    if active == nil then
        active = RCS.enabled
    end
    input.enabled = active
    local accel, angular, kick = ZERO, ZERO, ZERO
    local status = active and "READY - HOLD SPACE" or "OFF - Q TO START"
    local blend = 1 - math.exp(-dt / P.InputSmoothingSeconds)
    c.smoothSteer = c.smoothSteer + ((input.steer or 0) - c.smoothSteer) * blend
    c.smoothThrottle = c.smoothThrottle + ((input.throttle or 0) - c.smoothThrottle) * blend
    c.suction = false
    c.stunt = nil
    c.jump = nil
    -- A released tap may finish its explicitly requested first flip. Space by
    -- itself cannot create a trick; unauthorized/grounded state is discarded.
    if not active or not c.inAir or (c.ai and not c.ai.userRequested) then
        c.ai = nil
    end
    if not active or not c.inAir then
        c.airNudgeVelocity = ZERO
        c.cachedNudge = ZERO
        c.nudgeUpdatedAt = nil
    end
    c.flight = active
        and (not Config.Propellant.Enabled or c.charge > 0)
        and (c.inAir or (input.lift and c.up.z > 0.7))
        and not c.righting
    if not c.flight then
        c.verticalCompensation = 0
        c.verticalMode = nil
        c.verticalUpdatedAt = nil
        c.flightHeading = nil
        c.verticalCommand = nil
        c.verticalCommandTime = nil
    end
    if c.flight and not c.flightHeading then
        c.flightHeading = M.uprightFrame(c.forward).forward
    end
    local headingRate = ZERO
    if c.flight and c.inAir and not input.shift and not c.ai then
        local yaw = -c.smoothSteer * P.AirYawRate
        c.flightHeading = M.rotate(c.flightHeading, UP, yaw * dt)
        headingRate = UP * yaw
    end
    local ground = c.hits.ground
    local targetUp = UP
    if not c.inAir and ground and ground.normal.z > 0.5 and c.pos.z - ground.point.z < 8 then
        targetUp = ground.normal
    end
    local upright = M.dot(c.up, targetUp)
    local nearGround = ground and ground.normal.z > 0.5 and c.pos.z - ground.point.z < c.size.z + 1.5
    local slow = #c.vel < P.RightingMaxSpeed
    if
        not c.ai
        and not c.righting
        and nearGround
        and slow
        and upright < 0.55
        and now >= c.nextRighting
        and P.AutoRighting
    then
        local side = M.dot(c.right, targetUp)
        local direction
        if math.abs(side) > 0.05 then
            direction = side >= 0 and 1 or -1
        elseif math.abs(c.spin.y) > 0.15 then
            direction = c.spin.y >= 0 and 1 or -1
        else
            direction = c.lastRightingDirection and -c.lastRightingDirection or -1
        end
        c.righting = { started = now, direction = direction }
        c.lastRightingDirection = direction
        c.flight = false
    end
    if c.flight then
        accel, status = RCS.flightAcceleration(c, input)
    end
    if c.inAir and P.AutomaticRecovery then
        if c.flightHeading then
            angular = RCS.poseControl(
                c,
                M.uprightFrame(c.flightHeading),
                headingRate,
                P.PassiveAttitudeGain,
                P.PassiveMaxRate,
                P.PassiveDamping
            )
        else
            angular = attitude(c, targetUp, 0)
        end
    end
    if c.righting then
        local elapsed = (now - c.righting.started) / 1000
        if (upright > 0.95 and #c.spin < 0.2) or elapsed > P.RightingMaxSeconds or not slow then
            c.righting = nil
            c.nextRighting = now + P.RightingCooldown * 1000
        else
            c.flight = false
            accel = ZERO
            c.ai = nil
            if elapsed < 0.5 and c.vel.z < 1.5 then
                accel = UP * (P.Gravity + 5)
            end
            angular = RCS.rightingControl(c, targetUp, c.righting.direction)
            status = c.righting.direction < 0 and "RECOVERING - ROLL LEFT" or "RECOVERING - ROLL RIGHT"
        end
    end
    if c.ai and RCS.AI then
        local command = RCS.AI.update(c, input, dt, now)
        if command then
            accel = command.accel
            angular = command.angular
            status = command.status
            kick = command.kick or ZERO
        end
    end
    local coast = RCS.hoverCoastAcceleration(c, input, dt)
    local braking = RCS.airBrakeAcceleration(c, input, dt)
    accel = accel + coast + braking
    if #braking > 0.0001 then
        status = input.shift and "HOVERING - BRAKING" or "DESCENDING - BRAKING"
    end
    local rotating = c.ai and c.ai.phase == "rotate"
    local intentional = c.ai and c.ai.userRequested
    accel = M.limit(accel, P.MaxAcceleration)
    angular = M.limit(
        angular,
        intentional and P.MaxAngularAcceleration
            or (c.righting and P.RightingMaxAcceleration or P.PassiveMaxAcceleration)
    )
    local effort = c.righting and 0 or c.mass * (#accel + (rotating and #angular * 0.5 or 0))
    local cost = (effort * dt + c.mass * #kick) / RCS.fuelCapacity(c)
    local fraction = 1
    if Config.Propellant.Enabled and cost > 0 then
        fraction = math.min(1, c.charge / cost)
        c.charge = math.max(0, c.charge - cost * fraction)
        if fraction > 0 then
            c.lastUse = now
        end
    end
    if M.valid(accel) and M.valid(angular) and M.valid(kick) then
        apply(c, accel * fraction, angular * (rotating and fraction or 1), dt, intentional, kick * fraction)
    end
    -- Compare the next sample to the velocity after our own compensation, so
    -- only newly observed external loss is counted on the following tick.
    if c.coastPrevious then
        c.coastPrevious = vector3(c.vel.x, c.vel.y, 0) + coast * (fraction * dt)
    end
    local visualLinear = M.localVector(c, accel * fraction) / Config.Effects.LinearReference
    local visualAngular = angular * ((rotating and fraction or 1) / Config.Effects.AngularReference)
    if not c.flight and not c.righting then
        visualLinear = ZERO
        visualAngular = ZERO
    end
    c.fx = {
        M.clamp(visualLinear.x, -1, 1),
        M.clamp(visualLinear.y, -1, 1),
        M.clamp(visualLinear.z, -1, 1),
        M.clamp(visualAngular.x, -1, 1),
        M.clamp(visualAngular.y, -1, 1),
        M.clamp(visualAngular.z, -1, 1),
    }
    c.intensity = M.clamp(#accel * fraction / 30 + #angular * (rotating and fraction or 1) / 18, 0, 1)
    if
        not c.flight
        and not c.righting
        and not c.inAir
        and (not active or not input.lift)
        and Config.Propellant.Enabled
        and now - c.lastUse > Config.Propellant.RechargeDelay * 1000
    then
        c.charge = math.min(1, c.charge + dt / Config.Propellant.RechargeSeconds)
    end
    if active and Config.Propellant.Enabled and c.charge <= 0 and not c.righting then
        status = "FUEL EMPTY - AUTO LEVEL"
    end
    c.status = status
end

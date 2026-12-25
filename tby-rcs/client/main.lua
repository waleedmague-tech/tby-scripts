local M = RCS.M
if type(RCS.AI) ~= "table" or type(RCS.AI.request) ~= "function" then
    print("[tby_rcs] Controller not started: assistant failed to initialize. Refresh/restart the complete resource.")
    return
end
local context, menuOpen, lastSync, lastHud = nil, false, 0, 0
local keys = { primary = false, lift = false, stunt = false }
local lastStuntChord = nil
local keyboardTap = RCS.newTapGesture(Config.Input.TapMaxMs)
local padTap = RCS.newTapGesture(Config.Input.TapMaxMs)
local pendingChord, pendingSince = nil, 0
local function ui(data)
    SendNUIMessage(data)
end
local function resetInput()
    keys = { primary = false, lift = false, stunt = false }
    keyboardTap:reset()
    padTap:reset()
    lastStuntChord = nil
    pendingChord = nil
    pendingSince = 0
end
local function toggle()
    if context and not GetIsVehicleEngineRunning(context.vehicle) then
        RCS.enabled = false
        RCS.notify("Start the engine before using RCS.")
        return false
    end
    if not context or not context.installed or not context.authorized or RCS.servicing then
        if not RCS.servicing then
            RCS.notify("Install an RCS module in this vehicle first.")
        end
        return false
    end
    RCS.enabled = not RCS.enabled
    if context and not RCS.enabled then
        context.ai = nil
        context.flight = false
        context.fx = nil
        RCS.fx = nil
    end
    RCS.notify(
        RCS.enabled and "ON: hold Space to rise, release to descend, Shift + WASD for tricks."
            or "OFF. Ground recovery stays automatic."
    )
    return true
end
local function closeMenu()
    menuOpen = false
    SetNuiFocus(false, false)
    resetInput()
    ui({ type = "menu", open = false })
end
local function eligible(v, ped)
    return v ~= 0
        and DoesEntityExist(v)
        and GetPedInVehicleSeat(v, -1) == ped
        and Config.Classes[GetVehicleClass(v)]
        and not IsThisModelABike(GetEntityModel(v))
        and not IsEntityDead(v)
        and GetEntitySubmergedLevel(v) < 0.5
end
local function releaseVehicle()
    if context and context.netId then
        TriggerServerEvent("tby_rcs:release", context.netId)
    end
    context = nil
    RCS.enabled = false
    RCS.vehicle = 0
    RCS.intensity = 0
    RCS.fx = nil
    resetInput()
    closeMenu()
    ui({ type = "hide" })
end
for _, binding in ipairs({
    { "primary", Config.Input.Primary },
    { "lift", Config.Input.Lift },
    { "stunt", Config.Input.StuntModifier },
}) do
    local key = binding[1]
    RegisterCommand("+tbyrcs_" .. key, function()
        if context and not menuOpen then
            keys[key] = true
            if key == "primary" then
                keyboardTap:update(true, GetGameTimer())
            end
        end
    end, false)
    RegisterCommand("-tbyrcs_" .. key, function()
        if key == "primary" and keyboardTap:update(false, GetGameTimer()) and keys.primary then
            toggle()
        end
        keys[key] = false
    end, false)
    RegisterKeyMapping("+tbyrcs_" .. key, "RCS: " .. key, "keyboard", binding[2])
end
RegisterCommand("rcs", toggle, false)
RegisterCommand("rcshelp", function()
    RCS.notify(
        "Tap Q to toggle; hold Q for the vehicle radio. Space rises; release descends. Hold S to brake while hovering/descending. Space+Shift+S backflips. Shift+A/D rolls. Tap a trick once or hold to chain."
    )
end, false)
RegisterCommand("rcsmenu", function()
    if menuOpen then
        closeMenu()
        return
    end
    if not context or RCS.servicing then
        return
    end
    menuOpen = true
    resetInput()
    SetNuiFocus(true, true)
    ui({
        type = "menu",
        open = true,
        enabled = RCS.enabled,
        installed = context.installed == true,
        charge = context.charge,
        plate = GetVehicleNumberPlateText(context.vehicle),
        engineRunning = GetIsVehicleEngineRunning(context.vehicle),
        fullChargePercent = Config.Propellant.FullChargePercent,
    })
end, false)
RegisterKeyMapping("rcsmenu", "RCS: controls", "keyboard", Config.Input.Menu)
RegisterNUICallback("close", function(_, cb)
    closeMenu()
    cb({ ok = true })
end)
RegisterNUICallback("toggle", function(_, cb)
    local changed = toggle()
    cb({ ok = changed, enabled = RCS.enabled })
end)
RegisterNetEvent("tby_rcs:ready", function(netId, charge)
    if context and context.netId == netId then
        context.charge = M.clamp(tonumber(charge) or 1, 0, 1)
        context.authorized = true
        context.installed = true
    end
end)
RegisterNetEvent("tby_rcs:installation", function(netId, installed, status)
    if not context or context.netId ~= netId then
        return
    end
    context.installed = installed == true
    context.authorized = false
    context.nextRequest = GetGameTimer() + (installed and 0 or 5000)
    context.ai = nil
    context.flight = false
    context.fx = nil
    RCS.fx = nil
    RCS.intensity = 0
    RCS.enabled = false
    context.status = status or (installed and "CONNECTING" or "NOT INSTALLED")
    ui({ type = "installation", installed = context.installed, enabled = false })
end)
RegisterNetEvent("tby_rcs:expired", function(netId)
    if context and context.netId == netId then
        context.authorized = false
        context.nextRequest = 0
    end
end)
local function axis(id)
    local normal = GetControlNormal(0, id)
    local disabled = GetDisabledControlNormal(0, id)
    return math.abs(disabled) > math.abs(normal) and disabled or normal
end
local function holdingTrick(action, throttle, steer)
    return (not action:find("forward", 1, true) or throttle > 0.55)
        and (not action:find("back", 1, true) or throttle < -0.55)
        and (not action:find("left", 1, true) or steer < -0.55)
        and (not action:find("right", 1, true) or steer > 0.55)
end
local function readInput(now)
    now = now or GetGameTimer()
    local pad = Config.Input.Gamepad and not IsUsingKeyboard(0)
    if pad then
        if padTap:update(IsDisabledControlPressed(0, Config.Input.PadPrimary), now) then
            toggle()
        end
    else
        padTap:reset()
    end
    local lift = keys.lift or IsControlPressed(0, 76) or IsDisabledControlPressed(0, 76)
    if pad then
        lift = lift or IsControlPressed(0, Config.Input.PadLift) or IsDisabledControlPressed(0, Config.Input.PadLift)
    end
    local shift = keys.stunt or (pad and IsDisabledControlPressed(0, Config.Input.PadStuntModifier))
    local reverse = axis(72)
    local throttle = axis(71) - reverse
    -- S brakes in hover/descent. Space + Shift + S still requests a backflip.
    local braking = RCS.enabled and context.inAir and not lift and not context.ai and reverse > 0.1
    if braking then
        throttle = math.max(0, throttle)
    end
    local steer = axis(59)
    local directSteer = axis(64) - axis(63)
    if math.abs(directSteer) > math.abs(steer) then
        steer = directSteer
    end
    if IsUsingKeyboard(0) then
        local left = IsControlPressed(0, 63) or IsDisabledControlPressed(0, 63)
        local right = IsControlPressed(0, 64) or IsDisabledControlPressed(0, 64)
        if left or right then
            steer = (right and 1 or 0) - (left and 1 or 0)
        end
    end
    local chord = nil
    if RCS.enabled and shift and context.inAir then
        if throttle > 0.55 and steer < -0.55 then
            chord = "forward_left"
        elseif throttle > 0.55 and steer > 0.55 then
            chord = "forward_right"
        elseif throttle < -0.55 and steer < -0.55 then
            chord = "back_left"
        elseif throttle < -0.55 and steer > 0.55 then
            chord = "back_right"
        elseif steer < -0.55 then
            chord = "left"
        elseif steer > 0.55 then
            chord = "right"
        elseif throttle > 0.55 then
            chord = "forward"
        elseif throttle < -0.55 then
            chord = "back"
        end
    end
    -- Once a trick starts, adding steering must not replace it with a diagonal.
    -- Keep its chord while its original keys are held.
    if chord and context.ai and holdingTrick(context.ai.action, throttle, steer) then
        chord = context.ai.action
    end
    -- Allow the second driving key to arrive before committing a single-axis flip.
    if not chord then
        if
            pendingChord
            and pendingChord ~= lastStuntChord
            and not context.ai
            and RCS.enabled
            and context.inAir
            and now - pendingSince >= Config.Input.TrickTapMs
        then
            RCS.AI.request(context, pendingChord)
        end
        pendingChord = nil
        lastStuntChord = nil
    elseif context.ai then
        pendingChord = chord
        pendingSince = now
        lastStuntChord = context.ai.action
    elseif chord ~= pendingChord then
        pendingChord = chord
        pendingSince = now
    elseif chord ~= lastStuntChord and now - pendingSince >= Config.Input.TrickChordMs then
        RCS.AI.request(context, chord)
        lastStuntChord = chord
    end
    return {
        enabled = RCS.enabled,
        lift = lift,
        shift = shift,
        trickDirection = chord,
        throttle = throttle,
        steer = steer,
        brake = braking and reverse or 0,
    }
end
CreateThread(function()
    while true do
        local now = GetGameTimer()
        local ped = PlayerPedId()
        local vehicle = GetVehiclePedIsIn(ped, false)
        if not TBY.Ready or not eligible(vehicle, ped) or IsEntityDead(ped) then
            if context then
                releaseVehicle()
            end
            Wait(200)
        else
            if not context or context.vehicle ~= vehicle then
                if context then
                    releaseVehicle()
                end
                context = RCS.newContext(vehicle)
                RCS.vehicle = vehicle
                RCS.enabled = false
                context.installed = false
                if NetworkGetEntityIsNetworked(vehicle) then
                    context.netId = VehToNet(vehicle)
                end
                context.nextRequest = 0
            end
            local frameDt = GetFrameTime()
            local dt = M.clamp(frameDt, 0.001, 0.05)
            local valid = RCS.telemetry(context, frameDt)
            local controlled = NetworkHasControlOfEntity(vehicle)
            if not context.authorized and context.netId and now >= context.nextRequest then
                TriggerServerEvent("tby_rcs:request", context.netId)
                context.nextRequest = now + 1000
            end
            local engineRunning = GetIsVehicleEngineRunning(vehicle)
            if not engineRunning then
                RCS.enabled = false
            end
            local blocked = not engineRunning
                or menuOpen
                or RCS.servicing
                or IsPauseMenuActive()
                or IsNuiFocused()
                or not IsPlayerControlOn(PlayerId())
            if valid and controlled and context.authorized and not blocked then
                -- Leave INPUT_VEH_RADIO_WHEEL (85) available for a held Q.
                if Config.Input.Gamepad and not IsUsingKeyboard(0) then
                    DisableControlAction(0, Config.Input.PadPrimary, true)
                    if RCS.enabled then
                        DisableControlAction(0, Config.Input.PadStuntModifier, true)
                        DisableControlAction(0, Config.Input.PadLift, true)
                    end
                end
                local input = readInput(now)
                if RCS.enabled then
                    if input.lift or context.inAir then
                        DisableControlAction(0, 76, true)
                    end
                    if context.inAir then
                        for _, control in ipairs({ 59, 60, 61, 62, 63, 64, 71, 72, 107, 108, 109, 110, 111, 112 }) do
                            DisableControlAction(0, control, true)
                        end
                    end
                end
                RCS.scan(context, now)
                RCS.step(context, input, dt, now)
                RCS.intensity = context.intensity
                RCS.fx = context.fx
            else
                resetInput()
                context.intensity = 0
                RCS.intensity = 0
                context.flight = false
                context.ai = nil
                context.coastPrevious = nil
                context.fx = nil
                RCS.fx = nil
                context.status = not engineRunning and "ENGINE OFF"
                    or (blocked and "PAUSED" or (context.installed and "CONNECTING" or "NOT INSTALLED"))
            end
            if now - lastSync >= Config.Network.UpdateMs and context.netId and context.authorized then
                TriggerServerEvent("tby_rcs:sync", context.netId, context.charge, RCS.intensity, context.fx)
                lastSync = now
            end
            if now - lastHud >= 80 then
                ui({
                    type = "sound",
                    intensity = RCS.intensity,
                    volume = Config.Effects.Volume,
                    audio = Config.Effects.Audio and context.installed and context.authorized and not blocked,
                })
                ui({
                    type = "hud",
                    visible = Config.Hud.Enabled
                        and context.installed
                        and context.authorized
                        and not RCS.servicing
                        and not IsPauseMenuActive()
                        and not IsNuiFocused(),
                    charge = context.charge,
                    fullChargePercent = Config.Propellant.FullChargePercent,
                    status = context.status,
                    enabled = RCS.enabled,
                    installed = context.installed,
                    plate = GetVehicleNumberPlateText(context.vehicle),
                    engineRunning = GetIsVehicleEngineRunning(context.vehicle),
                    reserve = 0,
                    unlimited = not Config.Propellant.Enabled,
                    right = Config.Hud.Right,
                    bottom = Config.Hud.Bottom,
                    left = Config.Hud.Left,
                    top = Config.Hud.Top,
                    intensity = RCS.intensity,
                    audio = Config.Effects.Audio,
                    volume = Config.Effects.Volume,
                })
                lastHud = now
            end
            Wait(0)
        end
    end
end)
AddEventHandler("onResourceStop", function(name)
    if name == GetCurrentResourceName() then
        SetNuiFocus(false, false)
    end
end)

AddEventHandler("tby_lib:dependencyLost", function()
    releaseVehicle()
end)

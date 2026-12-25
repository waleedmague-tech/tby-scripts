-- Advanced defaults. Normal setup belongs in config.lua.
-- Loaded BEFORE config.lua, so buyer settings take precedence.
Config = {}
Config.Enabled = false -- Only cars with a saved RCS installation can use the system.
-- BASIC SETUP: auto detects a single running framework/inventory.
Config.Framework = "auto" -- auto | qbox | qbcore | esx
Config.Inventory = "auto" -- auto | ox_inventory | qb-inventory | ps-inventory | qs-inventory | esx | custom
-- Consistent across metadata-less inventories: recovered modules refill on
-- reinstallation. Charge of an installed module is still saved normally.
Config.PreservePortableCharge = false -- true requires a metadata-capable inventory
-- PS has no exported capacity check. Match these to your ps-inventory config.
Config.PSLimits = { MaxWeight = 120000, Slots = 41 }
Config.Text = { Installing = "Installing RCS module", Removing = "Removing RCS module" }
Config.Database = { InstallationTable = "tby_rcs_modules", LegacyTable = "city_rcs_installations" }
-- Standard Qbox/QBCore and ESX vehicle schemas are selected automatically.
-- Custom garages: set exact column names; IdColumn=false uses a plate key.
Config.Vehicles = {
    Table = "auto",
    OwnerColumn = "auto",
    IdColumn = "auto",
    PlateColumn = "plate",
    ModelColumn = "vehicle",
    ModelIsJSON = "auto",
    AutoAddStableId = true, -- ESX without an ID: add an RCS UUID column/index
}
Config.Installation = {
    ModuleItem = "tby_rcs_module",
    ToolItem = "tby_rcs_tool",
    InstallMs = 8000,
    RemoveMs = 6000,
    MaxServiceSpeed = 0.5,
    ChargeSaveMs = 10000,
}
Config.Assistance = {
    Enabled = true,
    StartMaxSpeed = 0.0,
    MaxStartSpin = 3.0,
    MinimumCharge = 0.18, -- 0 removes the trick speed gate
    MaxDuration = 0.0,
    RecoveryMaxDuration = 3.0,
    RotationRate = 5.5, -- held chains use fuel, not a whole-sequence timeout
    RotationBrakeAcceleration = 8.0,
    PoseGain = 5.0,
    MaxPoseCorrectionRate = 2.0,
    PoseDamping = 8.0,
    RepeatLeadAngle = 1.7, -- tricks never add a speed boost
    MomentumTurnDegrees = 1.0,
    MomentumMaxDeltaSpeed = 0.25, -- tiny direction adjustment once per trick
}
-- No job or model whitelist. Only the registered owner can install/remove the module.
-- Cars, vans, SUVs, trucks, buses and compatible add-on cars are eligible.
-- Bikes, boats, trains, aircraft and trailers without a driver are not cars.
Config.Classes = {
    [0] = true,
    [1] = true,
    [2] = true,
    [3] = true,
    [4] = true,
    [5] = true,
    [6] = true,
    [7] = true,
    [9] = true,
    [10] = true,
    [11] = true,
    [12] = true,
    [17] = true,
    [18] = true,
    [19] = true,
    [20] = true,
    [22] = true,
}

Config.Input = {
    -- Q toggle; Space ascend; release Space descend; Shift + WASD assisted direction.
    Primary = "Q",
    Lift = "SPACE",
    Menu = "F7",
    StuntModifier = "LSHIFT",
    TrickChordMs = 50,
    TrickTapMs = 15, -- tap queue preserves short presses; diagonals still take priority
    Gamepad = true,
    PadPrimary = 80,
    PadLift = 76,
    PadStuntModifier = 86,
}
Config.Physics = {
    Gravity = 9.81,
    JumpHeight = 4.0,
    JumpAcceleration = 25.0,
    JumpTimeout = 1.2,
    Cooldown = 0.8,
    MaxAcceleration = 100.0,
    MaxAngularAcceleration = 26.0,
    PassiveMaxAcceleration = 4.0,
    PassiveAttitudeGain = 2.0,
    PassiveDamping = 3.0,
    PassiveMaxRate = 1.0,
    MaxOrientationStep = 0.8,
    MaxMeasuredSpin = 16.0,
    SpinFilterSeconds = 0.025,
    AttitudeGain = 4.0,
    AngularDamping = 8.0,
    MaxAttitudeRate = 2.0,
    InputSmoothingSeconds = 0.035,
    AirNudgeAcceleration = 2.0,
    MaxAirNudgeVelocity = 3.0,
    AirYawRate = 1.8,
    HoverCoastCompensation = 0.65,
    HoverCoastMaxAcceleration = 2.0,
    HoverCoastMaxLossRate = 8.0,
    HoverCoastMinSpeed = 1.0,
    FlightVerticalSpeed = 8.0,
    SlowDescentSpeed = 6.0,
    VerticalDamping = 6.0,
    MaxLiftAcceleration = 65.0,
    MaxDownwardAcceleration = 22.0,
    VerticalCommandRate = 24.0,
    VerticalIntegralGain = 9.0,
    MaxVerticalCompensation = 20.0,
    VerticalIntegralErrorBand = 0.35,
    VerticalSteadyErrorRate = 0.25,
    StuntTimeout = 4.0,
    AutoRighting = true,
    RightingDelay = 0.0,
    RightingMaxSpeed = 3.0,
    RightingMaxSeconds = 5.0,
    RightingCooldown = 2.0,
    RightingRollRate = 2.8,
    RightingGain = 4.0,
    RightingDamping = 5.0,
    RightingMaxAcceleration = 12.0,
    RightingPitchSettle = 1.0,
    LandingMaxAcceleration = 42.0,
    LandingContactSpeed = 1.8,
    GroundProbeRange = 6.0,
    AutomaticRecovery = true,
    RecoveryDelay = 0.0,
}
Config.Propellant = {
    -- Original usable tank; state stays normalized 0..1 for database/inventory saves.
    Enabled = true,
    CapacityNewtonSeconds = 260000.0,
    FullChargePercent = 100,
    Reserve = 0.0,
    ScaleWithMass = true,
    ReferenceMass = 1500.0,
    RechargeSeconds = 10.0,
    RechargeDelay = 0.0,
}
Config.Effects = {
    Enabled = true,
    Dictionary = "trcs_l_nozzle_b66c87fd",
    Name = "ent_amb_steam",
    VaporDictionary = "trcs_l_cloud_3d3de559",
    VaporName = "rcs_vapor_white",
    FallbackName = "rcs_pressure_white", -- custom white bank, never stock purple steam
    Scale = 0.45,
    MaxScale = 1.10,
    VaporScale = 0.85,
    VaporAlpha = 0.20,
    Color = { r = 1.0, g = 1.0, b = 1.0 },
    Alpha = 0.75,
    LinearReference = 30.0,
    AngularReference = 8.0,
    RiseSeconds = 0.04,
    FallSeconds = 0.08,
    Mount = { Width = 0.84, Length = 0.72, Clearance = 0.08, SideHeight = 0.32, Offset = { x = 0, y = 0, z = 0 } },
    ModelMounts = {}, -- ['model_name'] = {Width=0.8, Offset={x=0,y=0,z=-0.1}}
    Range = 100.0,
    MaxVehicles = 6,
    ScanMs = 250,
    IntervalMs = 50,
    Audio = true,
    Volume = 0.12,
}
Config.Hud = { Enabled = true, Left = "50%", Top = "auto", Right = "auto", Bottom = "32px" }
Config.Network = { UpdateMs = 250, EffectTimeoutMs = 1500 }

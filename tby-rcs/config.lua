-- TBY RCS | QUICK SETUP
-- Normal installations only need this file and installation/START_HERE.md.
-- Advanced handling/database defaults: configuration/advanced.lua.

-- 1. SERVER INTEGRATION
Config.Framework = "auto" -- auto, qbox, qbcore, esx
Config.Inventory = "auto" -- auto, ox_inventory, qb-inventory, ps-inventory, qs-inventory, esx, custom

-- 2. INVENTORY ITEMS & SERVICE TIMES (milliseconds)
Config.Installation.ModuleItem = "tby_rcs_module"
Config.Installation.ToolItem = "tby_rcs_tool"
Config.Installation.InstallMs = 8000
Config.Installation.RemoveMs = 6000

-- 3. DEFAULT KEYS (players can rebind in FiveM settings)
Config.Input.Primary = "Q" -- Switch RCS on/off
Config.Input.Lift = "SPACE" -- Hold to rise; release to descend
Config.Input.StuntModifier = "LSHIFT" -- Hold with movement keys for tricks
Config.Input.Menu = "F7" -- Open the control panel
Config.Input.Gamepad = true

-- 4. FLIGHT & TRICKS
Config.Physics.FlightVerticalSpeed = 8.0 -- Rise speed, metres/second
Config.Physics.SlowDescentSpeed = 6.0 -- Descent speed, metres/second
Config.Assistance.Enabled = true
Config.Assistance.RotationRate = 5.5 -- Trick speed, radians/second
Config.Physics.AutoRighting = true -- Recover an overturned car

-- 5. PROPELLANT
Config.Propellant.Enabled = true
Config.Propellant.RechargeSeconds = 10.0 -- Park on the ground to recharge

-- 6. EFFECTS & SOUND
Config.Effects.Enabled = true
Config.Effects.Audio = true
Config.Effects.Volume = 0.12 -- 0.0 silent ... 1.0 loud

-- 7. BOTTOM-CENTRE HUD
Config.Hud.Enabled = true
Config.Hud.Left = "50%"
Config.Hud.Top = "auto"
Config.Hud.Right = "auto"
Config.Hud.Bottom = "32px"

-- Tap Q for power; holds of 300ms or more stay available to the radio.
Config.Input.TapMaxMs = 300
Config.Physics.AirBrakeAcceleration = 8.0 -- S braking strength, metres/second squared

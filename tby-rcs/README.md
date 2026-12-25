# TBY RCS

Persistent reaction control for saved vehicles: lift, flip, roll and recover, with propellant, effects and a Stealth interface.

**Requires the separate tby_lib resource (included in the testing bundle).**

**Start with [installation/START_HERE.md](installation/START_HERE.md).** All item entries and inventory pictures are in that folder.

```text
tby-rcs/
  config.lua       <- normal buyer settings
  installation/    <- guide, inventory entries and pictures
  configuration/   <- optional advanced defaults and upgrade help
  bridge/          <- editable framework/inventory adapters
  client/          <- vehicle controls and effects
  server/          <- validation and persistent storage
  web/             <- HUD and F7 panel
  stream/          <- nozzle effects
```

## Controls

| Key | Action |
| --- | --- |
| Q | Tap to switch RCS on/off; hold for the vehicle radio |
| Space | Hold to rise; release to descend |
| Shift + W | Forward flip; heading locked |
| Space + Shift + S | Backward flip; heading locked |
| S while hovering / descending | Brake horizontal movement |
| Shift + A / D | Left / right roll |
| Shift + diagonal movement | Diagonal trick |
| F7 or /rcsmenu | Open controls; F7 or Escape closes |

Tap for one trick; hold to chain. Steering resumes after leveling. Changing config defaults does not overwrite a player's saved FiveM bindings.
Commands: /rcs, /rcsmenu, /rcshelp, /rcsfx. Server console: rcsdoctor, rcsmigratev1.

## Integrations

| Framework | Built-in inventories |
| --- | --- |
| Qbox | Ox; Quasar with Qbox support |
| QBCore | Ox; QB; upstream PS; Quasar |
| ESX Legacy | Default ESX; Ox; Quasar |

The inventory itself must support your framework. Other forks use the editable custom adapter. Simulated checks passed; test your exact framework, inventory, garage and anti-cheat versions in-game before launch.

## Help

- Can't install? Be parked in the driver's seat of a saved car registered to you.
- Can't activate? Start/hotwire the engine, then press Q. Engine shutdown switches RCS off.
- Missing items? Import installation/items entries, copy installation/images PNGs and reload inventory definitions.
- Storage issue? Run rcsdoctor. Don't delete tables. See configuration/README.md for upgrades/custom garages.

Only equipped cars can use RCS; other drivers can operate an equipped car. Recovered modules refill on reinstallation by default. Installed vehicle charge persists normally.
Do not run city_rcs and tby-rcs together. The editable source/upload ZIP is not encrypted; publish the processed Cfx asset yourself when ready.

TBY Scripts.

Missing-library startup error? See [installation/LIBRARY_REQUIRED.txt](installation/LIBRARY_REQUIRED.txt). Download tby_lib from your TBY Scripts package, put it in resources, ensure it before RCS, and keep the supplied manifest dependency. FiveM names a completely absent dependency before Lua runs.

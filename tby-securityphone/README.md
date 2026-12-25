# TBY Security Phone

A Qbox resource for managing an in-game protection agency through a standalone inventory phone. Its four tabs are Team, Transport, Personnel, and Agency. Hiring, training, recovery, agency upgrades, vehicle purchases, salary transactions and contract awards persist in MariaDB.

Start with [installation](INSTALL.md). Recruit a guard from **Personnel**, then deploy from **Team**. Team orders apply to every deployed guard. Open a guard's profile in Personnel for individual orders or **Team → More orders → Formation** to set spacing. Where there is a clear road, the first group boards a dispatch vehicle, drives toward the request site and dismounts. Both vehicle and foot deployments place guards on walkable ground away from vehicles. A guard waits for collision to load before receiving movement orders. If deployment reports insufficient clear ground, move to an open area.

For a chauffeur trip, deploy an agency vehicle, assign a deployed guard and enter a passenger seat. For a player-driven trip, the player retains the driver seat and guards reserve available passenger seats. With `autoFleet` enabled, a parked VIP car can request a purchased vehicle from storage for overflow when there is a clear nearby road. Escort drivers follow the VIP vehicle while the owner is aboard. When the owner gets out, escort drivers stop, guards dismount at low speed, and the team regroups. VIP arrival formation dismounts the other guards on waypoint arrival and keeps the chauffeur on standby.

Server-owned entities and per-guard seat reservations keep team assignments separate. The server sends tasks to each ped's current network owner. The client verifies its ownership and the entity token before issuing a native task. Driver commands move through boarding, waiting, cruising, navigating, following, pulling over and standby. Lost targets or a stalled trip return to standby. Guard orders expire on the client if their server lease stops renewing. The server recalls teams on bucket changes, character unload and disconnect.

Contracts count on-site time when the client and an active guard are in range. The observatory contract creates a hostile NPC and authorizes a short defensive encounter. Other server resources can use `exports['tby-securityphone']:AuthorizeNpcThreat(source, pedHandle)` to register an existing NPC in the same bucket near the client. The server rejects player peds and agency guards. The phone offers emergency regroup without issuing an attack order and offers evacuation when there is an authorized threat and an available chauffeur.

## Configuration

Edit `config/settings.lua`. The defaults include two active slots, ten maximum per player, a server cap of 64, twelve recruit profiles, optional character binding and recovery after defeat. Set `permanentDeath = true` for permanent loss. Configure formations, recruitment prices, salary intervals, treatment fees, safe zones, training, fleet models, driving speed, convoy limits and contract sites in the same file. The supplied headquarters map blip is optional. Formation values are local offsets in metres and GTA driving speed is in metres per second.

Agency funds are held separately from the character's bank. Deposits use the Qbox bank export and record a credit in the agency ledger. Deposits are one-way. Agency changes use revision-checked writes. A bank debit and agency write cross two persistence boundaries. If a write fails after a successful debit, the server logs the character and amount for staff reconciliation. Verify the Qbox transaction and agency ledger before making a correction.

## Limits and live verification

- Browser tests used simulated NUI responses. Lua integration tests used simulated entities and framework exports. An isolated FXServer used real ox_lib, oxmysql and MariaDB with Qbox and inventory stubs. The in-game phone item, GTA pathfinding, holster alignment, dispatch, seat entry, collision behavior and multiplayer movement still require real FiveM clients.
- Guards can respond when OneSync reports health or armor loss and identifies a nearby NPC or player attacker. Safe zones and friendly guard checks still apply. Set `defendAgainstPlayers = false` in `config/settings.lua` to disable retaliation against players. Combat behavior and stray hits require live testing.
- Guards defend unarmed on a new deployment. Use **Arm team** on Team or **Draw pistol** on an individual guard's page to authorize pistols. **Holster team** returns the group to unarmed defense. **Stand down** disarms guards and pauses retaliation. Guards share a friendly relationship and withhold the pistol when another guard or the protected player is in the line of fire.
- Routes and seat entry depend on streamed GTA roads and usable doors. Deployment tries nearby road positions. In tight or obstructed terrain, park, pick a clear roadway and regroup. Vehicle reservations are checked on both sides before tasks are issued. GTA can still interrupt a task if a seat becomes occupied as a guard approaches it.
- Fleet damage is recorded when stored. Unstored fleet damage and outstanding injuries can be lost on a crash. Live guard and convoy entities are temporary. Rosters, agency balances and purchased assets persist. Reconnect through the phone and redeploy.
- The current build uses avatar initials, model-based uniform presets, English text, a headquarters blip, and the fuel and keys integrations described in the source. Custom clothing components, voice packs, full fatigue and staffing schedules, external garages and advanced automatic threat attribution remain outside this build.

## Troubleshooting

- **Resource missing**. Run `refresh` and verify the discoverable directory contains `fxmanifest.lua`. Ordinary parent directories are not scanned as FiveM categories.
- **Inventory opens but the item fails**. Check the exact item key, export name and inventory definition. Verify the active character owns that item in its original slot and the SQL migration was applied.
- **Chauffeur waits**. Use a valid car with a clear driver door and a free driver seat. Board as a passenger before issuing a route. For a waypoint, place the pin on a road that is available to the client.
- **Guards stand by beside the car**. Park and check available seats. Deploy a nearby fleet vehicle for overflow and regroup. Check routing bucket and server console if the entire team disappears.
- **Agency storage error**. Check oxmysql connection and the migration. For deposit failures, consult the server log and reconcile before retrying.

References: [OneSync](https://docs.fivem.net/docs/scripting-reference/onesync/), [Qbox server exports](https://docs.qbox.re/resources/qbx_core/exports/server), [ox_inventory item integration](https://overextended.dev/docs/ox_inventory/Guides/creatingItems), [NUI callbacks](https://docs.fivem.net/docs/scripting-manual/nui-development/nui-callbacks/), [vehicle escort native](https://github.com/citizenfx/natives/blob/master/TASK/TaskVehicleEscort.md).

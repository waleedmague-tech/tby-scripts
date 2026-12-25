# Advanced configuration

Normal buyers only edit the root config.lua. It overrides advanced.lua's defaults.

| Section | When to edit |
| --- | --- |
| Database / Vehicles | Custom garage schemas or City RCS migration |
| PSLimits | Match your PS Inventory weight and slot limits |
| PreservePortableCharge | Optional portable charge on metadata-capable inventories |
| Classes | Restrict eligible vehicle classes |
| Physics / Assistance | Specialist handling tuning |
| Effects | Nozzle placement, colours and particle limits |
| Network | Network update intervals |

Never change storage table names to resolve a temporary error: that creates a different installation history.
AutoAddStableId adds an RCS UUID to ESX tables without an ID. This keeps installations when plates change. Explicit plate-only storage cannot do that reliably.

For City RCS v1, leave Database.LegacyTable pointing to city_rcs_installations and run **rcsmigratev1** in the server console. It imports matching saved QB vehicles without deleting/overwriting records. Review the result in a test server. Existing player inventory item names also need explicit migration before renaming them.

For unsupported inventories, select custom and implement bridge/custom_inventory.lua. Its Configured flag must be set before startup. Default ESX has no portable charge metadata; leave PreservePortableCharge=false.

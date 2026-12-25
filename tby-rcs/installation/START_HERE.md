# Install TBY RCS

## 1 — Add the resource

Put the **tby-rcs** folder in resources. Keep that name. Install the supplied **tby_lib** folder alongside tby-rcs. You also need OneSync, ox_lib and oxmysql.
Your framework and inventory must start before TBY RCS.

## 2 — Add the two items

Choose **one** file from `items/`:

| Inventory | File | Where to paste it |
| --- | --- | --- |
| Ox | ox_items.lua | Inside ox_inventory/data/items.lua's returned table |
| QB / PS / Quasar QB mode | qb_items.lua | Inside qb-core/shared/items.lua's item table |
| Default ESX | esx_items.sql | Run the SQL in your database |
| Quasar ESX / custom forks | Your inventory item registry | Register the two supplied items using your inventory's format |

These are entries, not replacement files. Keep all your other inventory items.

Copy **both PNGs from images/** into your inventory's image directory:

- Ox: ox_inventory/web/images/
- QB / PS / Quasar: its own image directory, usually html/images/
- Default ESX: its inventory UI's image directory, if supported

Item names: **tby_rcs_module** and **tby_rcs_tool**. Reload your inventory's item definitions.

## 3 — Choose settings

Open the root **config.lua**. Framework and inventory normally detect automatically.
With multiple inventories installed, select yours explicitly. The other defaults are ready to use.
Only custom garages or specialist handling adjustments need configuration/advanced.lua.

## 4 — Start it

Add this after your framework and inventory in server.cfg:

```cfg
ensure tby_lib
ensure tby-rcs
```

The database table is created automatically. Permissions: CREATE, SELECT, INSERT, UPDATE.
ESX garages without a vehicle ID also need ALTER once for a stable RCS vehicle identifier.

## 5 — Check it

Run **rcsdoctor** in the server console; resolve FAIL messages.
Give yourself one module and one tool through your inventory/admin menu.

1. Sit in the driver's seat of a **saved car you own**, while parked.
2. Use the module. Start/hotwire the engine normally, then press **Q**.
3. Hold **Space** to rise. **Shift + W** forward flips; **Space + Shift + S** backflips; **Shift + A/D** rolls. Hold **S** while hovering/descending to brake. Tap **Q** for power, hold **Q** for the vehicle radio.
4. Press **F7** for controls. Store/retrieve the car and restart your test server to check persistence.
5. Use the tool while parked to recover the module.

Do not run city_rcs alongside this resource. Upgrade/custom garage details are in configuration/README.md.
Follow your anti-cheat provider's resource integration procedure, then test vehicle flight, forces and effects before automated punishments. This package does not include another server's private anti-cheat imports.

If you stop/restart tby_lib, restart RCS afterwards. Both resources remain editable until you process them through Cfx Asset Escrow. Keep your editable originals; publish the processed assets rather than these source ZIPs.

Missing-library startup error? See [LIBRARY_REQUIRED.txt](LIBRARY_REQUIRED.txt). Download tby_lib from your TBY Scripts package, put it in resources, ensure it before RCS, and keep the supplied manifest dependency. FiveM names a completely absent dependency before Lua runs.

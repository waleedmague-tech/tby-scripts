# Install TBY Security Phone

1. Install or update Qbox, oxmysql, ox_lib and ox_inventory for your FXServer build. Enable OneSync.
2. Put the resource directory at `resources/tby-securityphone` or `resources/[local]/tby-securityphone`. On the supplied Windows server the source is under `resources/TBY/tby-securityphone` and a junction at `resources/tby-securityphone` makes the resource visible to FXServer. Use only one discoverable copy.
3. Back up the target database and apply `database/001_agencies.sql` to the database used by oxmysql. Reapplying this migration is safe.
4. Add the `security_phone` entry from `install/ox_inventory-item.lua` to the returned item table in `ox_inventory/data/items.lua`. Copy `assets/security_phone.png` to `ox_inventory/web/images/security_phone.png` or to the directory used by your inventory image path.
5. Ensure the resources in this order, with your existing Qbox dependencies started according to the Qbox recipe.

   ```cfg
   set onesync on
   ensure oxmysql
   ensure ox_lib
   ensure qbx_core
   ensure ox_inventory
   ensure tby-securityphone
   ```

6. On an existing server, apply the inventory change during maintenance when ox_inventory can reload safely. Run `refresh` and `ensure tby-securityphone` after the dependencies are available. Grant `security_phone` to a test character using your inventory administration tools. The character opens it from inventory. Ordinary gameplay requires no ACE or chat command.

The production UI bundle is included. To rebuild it after changing `web/src`, run `npm ci` and `npm run build` from `web`.

Grant operators `add_ace group.admin tby.security.admin allow` if needed. The console command `tbysecurity` lists deployments. `tbysecurity recall <serverId>` recalls one team.

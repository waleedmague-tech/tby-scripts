# Development progress

Implemented the resource, 17-screen NUI, inventory export, migration, roster, entity lifecycle, formations, basic dispatch, automatic seats and escort assignments, NPC chauffeur, convoy and arrival behavior, PvE threat authorization, agency economy, fleet, contracts and operator inspection.

Executed TypeScript checks and a production Vite build. Browser tests covered opening and closing the phone, all application routes, recruit confirmation and personnel detail. Lua 5.4 tests exercised the server modules with simulated dependency and entity state. A temporary MariaDB instance accepted the migration. An isolated FXServer started the resource and exercised persistence and stale-revision rejection using actual oxmysql and ox_lib plus Qbox and inventory stubs.

Next validation is the client work in `tests/LIVE.md`. Begin with a stock four-door car, two guards and one chauffeur. Verify driver ownership and movement on a short route, then test passenger seat preservation, convoy overflow, exit and regrouping with two clients. Record evidence before tuning task cadence and declaring multiplayer readiness.

Remaining scope includes richer ambient and PvP threat verification, custom portraits and clothing, advanced convoy recovery and dispatch staging, broader payroll reconciliation, staffing schedules, optional fatigue, localization, and performance measurements at capacity.

# FiveM acceptance checklist

Use a staging Qbox server with two clients, separate characters, a stock four-door sedan, and two agency SUVs. Record player IDs, models, routing bucket, route, active counts, observed results and any F8 or server errors.

1. Give each character a phone. Open and close it with the close button and Escape. Move the item to another slot while open. Confirm the next refresh closes the phone. Try using it after a character swap.
2. Hire two guards, attempt duplicate hiring, deploy, recall, reopen and confirm the roster and finances persist. Exercise all personnel orders and each formation with four guards. Walk through a narrow area, run and separate briefly.
3. Park, enter as driver and observe natural passenger boarding. Occupy a passenger seat on the second client and verify that seat is preserved. Repeat at ten guards with two SUVs. Check overflow standby, follower order, low-speed exit, regrouping and occupied-car recall.
4. Assign a chauffeur, board as passenger, navigate around a turn, then try cruise, pull over, standby, resume, preset destinations, waypoint changes and follow. Change the vehicle or driver during a trip and verify the task clears. Repeat with VIP Arrival formation.
5. Take the observatory contract. Observe weapon visibility and NPC defense, stand down, re-enter defensive ready, and check that guards do not deliberately engage the other client. Defeat a guard and verify recovery and replacement. Test a safe zone and the trusted NPC threat export.
6. Finish a contract at the marked site with a guard present. Confirm one payment across refresh and resource restart. Leave the site before completion and verify progress resets. Test training, automatic payroll, overdue suspension, fleet repair, agency upgrades and optional character binding.
7. With two independent teams, leave scope and return, switch buckets, logout and restart. Verify entity cleanup and ensure guards do not take commands from the other character. Observe network ownership and task behavior during migration.
8. At your configured entity cap, record server profiler and client resource monitor samples in idle, foot formation, traffic, and combat. Tune update interval and global limits using measured results.

The Lua simulation is `lua5.4 tests/server.lua` from the resource directory. It covers validation, revision-backed state, dispatch rollback, ownership routing, seat planning, convoy assignments, chauffeur orders, payroll-related state, injuries, contracts and cleanup.

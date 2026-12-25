# 2.0.0 release candidate

- Added Qbox, QBCore and ESX framework adapters.
- Added Ox, QB, PS, Quasar, default ESX and custom inventory paths.
- Unified installation/removal with server-validated timed actions, source-bound completion tokens, capacity checks and rollback/refund handling.
- Added framework-specific saved-vehicle schema selection and persistent string installation keys.
- Removed private city dependencies and Reaper imports from the customer copy.
- Grouped customer settings and supplied item registration snippets.
- Restricted escrow exclusions to configuration and integration hooks.

Runtime acceptance and Cfx encryption are separate release gates. This is not a claim of completed clean-server certification.

- Added stable ESX UUID vehicle keys that survive registration changes and transfers.
- Added repeat-safe v1 migration and adoption of existing v2 plate keys.
- Added startup diagnostics for dependencies, item definitions, storage and assets.
- Standardized portable module refill behavior across metadata-less inventories.
- Rejected unconfigured custom adapters and unsupported metadata combinations at startup.
- Verified production storage SQL against isolated real MariaDB tables for all three framework schemas.

- Added TBY Stealth bottom-centre HUD and matching F7 panel, with engine status and accessible power states.

## 2026-10-29 — buyer usability and Stealth revision

- Put inventory entries, pictures and instructions together in installation/.
- Shortened the buyer config; separated advanced defaults and upgrade notes.
- Fixed flip launch-frame drift, added cross-axis damping for pitch tricks and removed their momentum kick.
- Rebuilt HUD/F7 with generated graphite panel textures, aligned controls and visible system status.
- Complete panel fits 1280x720 without scrolling; power, engine-off, missing-module and F7 close tested.
- Passed 24 controller simulations, eight integration simulations and production SQL tests on isolated MariaDB tables.
- Actual GTA handling still needs an in-game test. No live restart or Cfx upload performed.

## Air braking and shared radio key

- S applies horizontal braking while hovering/descending, without changing descent speed or reversing travel.
- Braking takes priority over a backward trick in hover/descent; Space + Shift + S retains backward flips.
- Q toggles on a short release (under 300ms). Longer holds do not toggle; native radio-wheel control is left available.
- Updated buyer settings, UI/help text, manifest input-module order and live City RCS copy.
- Verified actual key callbacks, quick taps between frames, hold/repeat/cancel behavior, radio control passthrough and nine brake simulations across 30/60/144 FPS. In-game radio and handling testing remains.

## TBY Library dependency

- Added manifest/API dependency on tby_lib API 1 and real library-backed notifications/service tickets.
- Tickets are resource-, player- and purpose-scoped, expire and can only be consumed once; revoked on cancellation.
- Preserved city_rcs legacy Ox item and persistence flow; commercial adapters remain separate.
- Added library-stop cleanup and city startup order. No live resource restarted.
- Verified client/server import gates, ticket isolation/replays/expiry/cancellation and the actual City RCS install/remove flow in mocks.
- Source packages remain plaintext. Escrow is performed by the author later; dependencies alone do not prevent copying/modification.

## Dependency installation guidance

Added a self-contained product startup check and a reusable future-script template. Invalid setups print instructions to download tby_lib, add its folder to resources, ensure it before the script, and declare its manifest dependency. Missing/stopped/incompatible libraries and missing dependency metadata were tested on both client/server paths. Kept hard dependencies: completely absent dependencies are blocked by FiveM before custom Lua runs, so installer notices explain the built-in error too. No live restart performed.

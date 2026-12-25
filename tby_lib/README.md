# TBY Library 1.0

Shared dependency for TBY Scripts. Keep this resource named **tby_lib**.
No framework, inventory, database, UI, API key or account configuration is required.

## Installation

1. Put tby_lib in your resources directory.
2. Add `ensure tby_lib` before any TBY resource in server.cfg.
3. Start your framework/inventory and other dependencies before resources that require them.

```cfg
ensure tby_lib
# Start the framework/inventory and required dependencies before RCS too.
ensure tby-rcs
```

The city-specific legacy RCS folder remains city_rcs; use that name instead of tby-rcs on the author's city. Never run both RCS versions together.
If you restart the library, restart its dependent resources afterwards. They deliberately stop when their required library stops. Active RCS flight ends when RCS stops; do maintenance while vehicles are safely parked.

## Shared services

- API compatibility check on both client and server.
- Client native notifications.
- Server-only service tickets: tied to the calling resource, player and purpose; expiring and single-use.
- Ticket cancellation, replacement, disconnect and resource-stop cleanup.

RCS uses the library for notifications and installation/removal validation. It cannot operate as supplied without it.
To integrate future scripts, see installation/DEVELOPERS.md.

## Protection

This is a software dependency, not a licence server or copy-protection guarantee. A plaintext copy can be modified to remove dependencies. Escrow both core resources and distribute legitimate Cfx entitlements for stronger protection. The author keeps editable originals. No remote activation endpoint, hardware collection or kill switch is included.
The import init.lua stays readable; runtime implementations remain eligible for escrow. Cfx entitlement checks happen through the platform after you upload/process the resource. This folder is editable source, not an already encrypted asset.

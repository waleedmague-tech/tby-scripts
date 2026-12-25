# New TBY resource checklist

In fxmanifest.lua:

```lua
dependency 'tby_lib'
shared_script 'shared/dependency.lua' -- copy installation/template/dependency.lua here
shared_script '@tby_lib/init.lua' -- before your own runtime files
```

Require API major 1. TBY.Ready becomes false if the library stops. The server import stops the dependent resource, while the client emits the local event tby_lib:dependencyLost for immediate cleanup. Restart dependent resources after restarting the library.

The local dependency check prints download, installation, server.cfg ordering and manifest instructions when setup is wrong. Keep it before the library import. With a completely absent hard dependency, FiveM refuses to start the resource before running Lua: its own missing-dependency message names tby_lib. Custom Lua cannot replace that engine message. Include the missing-library installation notice with every product download; do not remove the hard dependency just to display a custom banner.

Client notification:

```lua
exports.tby_lib:Notify('Ready.', 'TBY')
```

Server-only service tickets:

```lua
local token = exports.tby_lib:CreateTicket(source, 'example:service', 45000)
-- Save the token alongside your validated pending operation.
-- Revalidate ownership, distance, inventory and duration on completion.
local valid = exports.tby_lib:ConsumeTicket(source, token, 'example:service')
-- On cancellation:
exports.tby_lib:RevokeTicket(token)
```

Source must be an integer player ID. Lifetime is 100..120000 milliseconds. One active ticket per calling resource + player + purpose; creating a replacement invalidates the old ticket. Wrong-player/resource/purpose attempts fail without consuming the legitimate ticket. Successful consumption is single-use. Tickets are not persisted across restarts and are not substitutes for server-side gameplay validation.

Do not create client events that issue arbitrary tickets. Do not promise an unbreakable licence check. Add real library-backed functionality to new resources, keep editable originals, and escrow both core implementations when publishing.

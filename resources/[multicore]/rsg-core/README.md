# rsg-core (MULTIcore stand-in)

Scripts written for RSG-Core look for a resource called `rsg-core`: they call its exports, check that it is started, list it as a dependency, and RSG v3 scripts include its shared files:

```lua
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/require.lua', '@rsg-core/shared/table.lua' }
client_scripts { '@rsg-core/client/zones.lua', '@rsg-core/client/points.lua' }
```

This small resource carries that name on MULTIcore.

- It is **not** a core: it runs no scripts. MULTIcore answers every `exports['rsg-core']` call (`GetCoreObject` and the rest) and every `RSGCore:*` event.
- It serves the five shared files above, copied unchanged from rsg-core 3.8.1 (GPL v3, see `LICENSE`). They run inside the script that includes them.
- MULTIcore does not `provide 'rsg-core'`, so `ensure rsg-core` starts this folder and `dependency 'rsg-core'` finds it; it starts MULTIcore first.

Start it right after MULTIcore, before any script that includes from it:

```
ensure MULTIcore
ensure rsg-core
```

Do not run it next to the real rsg-core: two resources with the same name cannot run together, and MULTIcore replaces rsg-core.

GPL-3.0-or-later, part of MULTIcore by RINGO (RINGOscripting).

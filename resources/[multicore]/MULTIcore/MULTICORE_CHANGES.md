# MULTIcore changes to rsg-core 2.4.1

MULTIcore starts from rsg-core 2.4.1 (GPL v3, see CREDITS.md and LICENSE). What changed:

- **Resource name and provides:** the resource is `MULTIcore` and provides `vorp_core` and `redem_roleplay`. The name `rsg-core` is held by the stand-in resource `[multicore]/rsg-core` (see "RSG v3 compatibility").
- **Export aliases** (`shared/alias.lua`): every export is also registered under `rsg-core`.
- **Character id:** every character has a whole-number id (`players.id`, `PlayerData.id`). A new character's row is written at once to get it (`RSGCore.Player.InsertNew`).
- **Money:**
  - cash, bank, gold and role tokens (`rol`, new) keep cents;
  - money is a number, not an inventory item (`EnableMoneyItems = false`);
  - a currency added to the config later starts at 0 for existing characters.
- **Accounts** (`server/multi/accounts.lua`): a `users` table in the shape VORP scripts expect. The account group is mirrored to an ACE principal. The `superadmin` group is mirrored to `group.god`. The other way round, staff set up in server.cfg (`group.god` or `group.admin`, `group.mod`) show as `admin` or `mod` to VORP scripts when their stored group is lower (`Accounts.EffectiveGroup`).
- **God-only commands** (`server/commands.lua`): commands for the `god` level (`/addpermission`, `/removepermission`) check the god permission too, so the `command` ace that admins get does not open them.
- **Jobs** (`server/multi/jobs.lua`): a job or grade set by a script that isn't in `shared/jobs.lua` is added on the spot.
- **Appearance** (`server/multi/appearance.lua`): looks are stored in the format of the creator that wrote them.
- **Database tables** (`server/multi/schema.lua`): missing tables are created on start.
- **VORP face** (`server/vorp/`):
  - written from VORP's public API documentation; no VORP code is used;
  - covers `GetCore`, users, characters, currency, jobs, groups, experience, skills, callbacks, notifications and the VORP events.
- **Players without a name** (test players) get a fallback name instead of an error.
- **Test hooks** (`server/multi/testhooks.lua`): only active with `setr multicore_selftest true`.

- **VORP client face** (`client/vorp/`):
  - written from VORP's public API documentation and from how scripts call it; no VORP code is used;
  - `exports.vorp_core:GetCore()` / `ClientRpcCall()` / `DisplayTipRight()` on the client, and the old `getCore` event;
  - every VORP `Notify*` kind and the old `vorp:TipRight`-style client events go through MULTIcore's own notifications (`exports.MULTIcore:Notify`), so VORP scripts look like the rest;
  - `Core.Callback` (TriggerAsync, TriggerAwait, Register) over MULTIcore's own callback events;
  - heal, revive and respawn (nearest town) for `Core.Player.*`, with VORP's `OnPlayerHeal` / `OnPlayerRevive` / `OnPlayerRespawn` / `OnPlayerSpawned` / `OnPlayerDeath` client events;
  - a revive or respawn brings the player's own body back (no dead copy is left lying in the world for other players) with full health and cores; client exports `exports.MULTIcore:ResurrectAt(x, y, z, heading)` and `exports.MULTIcore:FillHealth(percent)` do the same for other scripts;
  - a character that comes into the world (login, new character) gets full health and cores (`MULTIConfig.SpawnHealth`), since a freshly put-on player model starts with only part of its health;
  - `LocalPlayer.state.Character` is set by the server face (CharId, names, job, group, money, gold, rol, age, gender, nickname, description); client `Core.instancePlayers(n)` handled by the server.
- **Character login API** (`server/multi/login.lua`): list / create / select / delete characters and save looks in MULTIcore's own format; see docs/BASE_SET.md.
- **Language helper** (`shared/i18n.lua`), shared UI theme (`html/theme/multi.css`), creator game data (`data/`).
- **RSG player-loaded events** (`client/multi/loaded.lua`): `RSGCore:Client:OnPlayerLoaded` / `RSGCore:Server:OnPlayerLoaded` fire once per login when the character is in the world (after MULTIcharacter's spawn, `MULTIcore:spawned`, or a fallback timer), as rsg-spawn does on RSG.
- **Inventory checks** use `GetResourceState('rsg-inventory') == 'started'` instead of "not missing", so a present-but-stopped inventory is never called.
- **Prompt reach** (`client/prompts.lua`): `createPrompt(name, coords, key, text, options)` reads an optional `options.distance` (metres) for that prompt; without it `RSGConfig.PromptDistance` is used, as on RSG.
- **World interaction helper** (`lib/interact.lua`, loaded by MULTI scripts as `@MULTIcore/lib/interact.lua`) and the `/mcinteract` command (`client/multi/interact.lua`, `server/multi/interact.lua`), see README "World interactions".

## RSG v3 compatibility (0.2.0)

Scripts written for RSG v3 (rsg-core 3.x) run next to RSG v2 scripts. Names, argument shapes and results follow rsg-core 3.8.1 (GPL v3).

- **Stand-in `[multicore]/rsg-core`:** holds the name `rsg-core` (like `[multicore]/rsg-inventory` for MULTIinventory) and serves the files v3 scripts include: `@rsg-core/shared/locale.lua`, `shared/require.lua`, `shared/table.lua`, `client/zones.lua`, `client/points.lua` (unchanged from 3.8.1). It runs no scripts. MULTIcore no longer has `provide 'rsg-core'`, so `ensure rsg-core` starts the stand-in; it depends on MULTIcore. Every `exports['rsg-core']` call still reaches MULTIcore (`shared/alias.lua`). `ensure rsg-core` comes right after `ensure MULTIcore` in server.cfg.
- **Settings** (`shared/compat_v3.lua`): `RSGConfig.Death`, `Notify`, `Progress`, `Limits`, `Ragdoll` (off: MULTIemotes has the ragdoll key), `Playtime`, `Ban` and `AdminLogChannel` get v3's values only where config.lua does not set them.
- **Client** (`client/compat_v3.lua`): the v3 client exports (`GetPlayerData`, `HasItem`, `TriggerCallback` ...), `AwaitCallback`, `ProgressBar` / `ProgressCircle` / `CancelProgress` / `IsProgressActive` (MULTIcore's progress bar; v3 props, control locks and interruptions), `RegisterKey` / `UnregisterKey`, `IsRagdolling` (asks MULTIemotes) / `StopRagdoll` / `SetRagdollBlocked`, the lib helpers (`RequestModel`, `Raycast`, `GetNearbyPeds` ...), `IsTextShown`, the `RSGCore:Client:Notify` event and the `RSGCore:Client:OnPlayerDied` death hint.
- **Server** (`server/compat_v3.lua`): the v3 server exports (`GetPlayer`, `GetPlayerByCitizenId` ...) and the nil-safe `AddMoney` / `RemoveMoney` / `GetMoney` / `GetMetaData` / `SetMetaData` / `GetJob` / `GetGang (src, ...)`, `AwaitClientCallback`, `CreateCron` / `StopCron` (v3's scheduler: ox_lib's counts weekdays differently), `IsValidPermission`, `CanJoinClosed`, `SetServerClosed`, `AdminLog`, `GetPlaytime` (counted in the VORP face's `hours`), `GetLastDeath`, `QueuePayout` (an offline character's saved money), `SetJobs` / `SetItems` / `SetGangs` (add or overwrite, nothing else is touched).
- **Deaths:** MULTIcore's own death report also raises `RSGCore:Server:OnPlayerDeath` and, for a kill the killer's client confirms, `RSGCore:Server:OnPlayerKilled`.
- **Multi-job:** `AddPlayerJob`, `RemovePlayerJob`, `GetPlayerJobs`, `HasPlayerJob`, `CanTakePlayerJob`, `GetPlayerJobCount`, `GetJobDefinition(s)`, `SaveJobDefinition`, `DeleteJobDefinition` are answered by MULTIjobs under `rsg-core`, and as `RSGCore.Functions.*` here.
- A name MULTIcore already has is never replaced.

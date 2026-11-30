# MULTIhud

The HUD and needs system for MULTIcore. GPL v3.

- Compact gauges (rings or bars) for health, stamina, hunger, thirst, stress, cleanliness and the temperature where the player stands.
- Horse health and stamina while riding.
- Cash, gold and bank: always, while the game's "reveal HUD" key is held, or off. It also shows for a moment when money changes.
- Voice indicator when MULTIvoice (or pma-voice) is running (talking, voice range, radio).
- Hidden in the pause menu, in cutscenes, during fades and loading screens, and before a character is loaded. `/hud` hides or shows it for that player.
- Server-side needs: hunger, thirst and cleanliness drop over time, faster when running, sprinting or swimming, and faster in cold or heat. At 0 hunger or thirst the player loses health. Shooting raises stress, which goes down again after a quiet spell.
- Clothes keep you warm: the temperature you feel is the world temperature plus what you wear (coat, poncho, gloves, hat, scarf, vest ...) minus wet clothes. The felt value decides cold / hot, so a heavy coat in the desert makes you hot (more thirst) and a shirt in the snow makes you cold (more hunger).
- Wet clothes: swimming, wading and rain make your clothes wet; they dry over time, faster in warm weather, indoors and next to a fire or campfire. The temperature gauge shows a small drop while you are wet.
- Getting sick: staying cold in wet clothes for a while makes the character sick (saved on the character). Sick drains health (never below a floor) and stamina, shows a "Sick" gauge, and now and then the character gags. It wears off after a while of play, or medicine cures it.
- Optional: the minimap only shows while the player carries a compass.
- Optional: hide the aiming dot and hit marker, server-wide or per player with `/crosshair` (needs a one-time in-game set-up, see below).
- Stands in for **vorp_metabolism** (`provide 'vorp_metabolism'`), so VORP food and drink scripts work.
- Answers the **rsg-hud** events RSG scripts send (`provide 'rsg-hud'`), so rsg-consume, rsg-canteen, rsg-bathing, rsg-essentials and rsg-medic work.

Needs are stored in the character's RSGCore metadata (`hunger`, `thirst`, `cleanliness`, `stress`, 0-100) and mirrored to the player's state bag (`LocalPlayer.state.hunger` ...), the same as rsg-core does.

## Setup
1. Put `MULTIhud` in `resources/[multicore]`.
2. In `server.cfg`, start it after MULTIcore (see MULTIcore's base set order): `ensure MULTIhud`.
3. Do **not** run `vorp_metabolism` or `rsg-hud` as well; MULTIhud takes their place.
4. Optional: `setr multicore_locale de` picks the language for all MULTI scripts.

## Config
Everything is in `config.lua`, one comment per option:
- `Config.TickSeconds`, `Config.Decay` (per minute), `Config.ActivityMultiplier`, `Config.Defaults`.
- `Config.Starving`: damage at 0 hunger / thirst, whether it can kill, notification.
- `Config.Stress`: stress from shooting, cooldown, exempt jobs, recovery.
- `Config.Temperature`: units, cold / hot limits and their effect on decay; `ShowFelt` shows the felt temperature on the HUD.
- `Config.Clothing` (on): warmth in degrees C per worn clothing category (`coats`, `coats_closed`, `ponchos`, `cloaks`, `gloves`, `hats`, `neckwear`, `vests` ...), `Neutral` (the warmth of an everyday outfit, which changes nothing), `MaxWarmth`. Worn clothes are read from the game ped, so any clothing script works.
- `Config.Wetness` (on): how fast swimming, wading and rain soak you, how much a poncho / coat / hat keeps the rain off, drying speed (warm weather, indoors, next to a fire), the fire props that count, `MaxChill` (degrees colder at 100 % wet) and `WetLine` (from when you count as wet).
- `Config.Sickness` (on): minutes cold and wet before getting sick, chance, how long it lasts (`DurationMinutes`, 0 = until cured), health / stamina / core drain and the health floor, the emotes, `CureItems` (default `medicine`, `herbal_medicine`, `herbal_tonic`, `antibiotic`, `special_medicine`, `ginseng_elixier`), `CureOnRevive`, notifications. Saved in the character metadata key `sick` (seconds left, -1 = until cured).
- `Config.MapItem.Mode`: `'normal'` (default, the game's minimap as usual), `'item'` (the minimap only shows while the player carries one of `Items`) or `'off'` (no minimap for anyone). For `'item'`: `Items` (default `{ 'compass' }`, any one shows the minimap; add `'map'` or others), `CheckMs`, `Notify`. The general store sells the compass ($1.00).
- `Config.Crosshair`: `HideDot` / `HideHitMarker` server defaults (off), `HitMarkerMs`, `Command`, `Contexts`, `ProbeCommand`.
- `Config.Hud`: style (`ring` / `bar`), position and offsets, scale, gauge size, colours, which gauges show and their order.
- `Config.Money`: when the money panel shows.
- `Config.Vorp`, `Config.Rsg`: turn the compatibility layers on or off.

Text is in `locales/<lang>.lua` (all 32 MULTIcore languages, English is the master). Extra styling goes in `html/custom.css`.

## Commands
- `/hud` (name in `Config.Hud.Command`): hide / show the HUD. Remembered on the player's PC.
- `/hudedit` (`Config.Hud.EditCommand`): move the HUD. Drag it with the mouse, mouse wheel = size, then Save (Enter), Standard place (R) or Cancel (Esc). Saved on the player's PC.
- `/hudreset` (`Config.Hud.ResetCommand`): put the HUD back in its standard place (`Config.Hud.Position`, centre bottom by default).
- `/crosshair` (`Config.Crosshair.Command`): turn the aiming dot and hit marker off / on for yourself (saved on your PC; until you use it the server default applies).
- `/crosshairprobe` (`Config.Crosshair.ProbeCommand`): set-up helper for the server owner. RDR2 has no native that hides only the reticle, so MULTIhud applies a HUD context while you aim. Aim a gun at nothing and run `/crosshairprobe`: it tries every HUD context and prints the ones that switch the reticle off to the F8 console. Check one by eye with `/crosshairprobe HUD_CTX_NAME`, put it in `Config.Crosshair.Contexts`, then set `ProbeCommand = false`. Until `Contexts` has an entry nothing is hidden.

## Events it answers
VORP (client, from the vorp_metabolism docs; Hunger and Thirst 0-1000, Metabolism -10000..10000):
- `vorpmetabolism:changeValue (status, amount)`, `vorpmetabolism:setValue (status, value)`
- `vorpmetabolism:getValue (status, cb)` (local only)
- `vorpmetabolism:setHud (visible)`
- Besides `Hunger`, `Thirst` and `Metabolism`, it also accepts `InnerCoreHealth`, `InnerCoreStamina`, `OuterCoreHealth`, `OuterCoreStamina` and `Stamina` and applies them to the player's own cores.

RSG (as RSG v2 scripts send them; values 0-100):
- client: `hud:client:UpdateHunger (v)`, `hud:client:UpdateThirst (v)`, `hud:client:UpdateCleanliness (v)`, `hud:client:UpdateStress (v)`, `hud:client:UpdateNeeds (hunger, thirst, cleanliness)`, `hud:client:RelieveStress (amount)`, `hud:client:GainStress (amount)`, `hud:client:OnMoneyChange`
- server: `hud:server:GainStress (amount)`, `hud:server:RelieveStress (amount)`

## Exports
Server:
- `exports.MULTIhud:GetNeeds(src)` returns `{ hunger, thirst, cleanliness, stress, metabolism }`
- `exports.MULTIhud:GetNeed(src, key)`
- `exports.MULTIhud:SetNeed(src, key, value)` / `AddNeed(src, key, delta)` / `SetNeeds(src, { hunger = 100 })`
- `exports.MULTIhud:IsSick(src)` -> bool, `GetSickness(src)` -> seconds left (-1 = until cured, 0 = healthy)
- `exports.MULTIhud:SetSick(src, bool, minutes)` (minutes optional, 0 = until cured), `CureSickness(src)` -> true when the character was sick
- `exports.MULTIhud:GetWetness(src)` -> 0-100 (the player's last report)
- Event (server-local): `MULTIhud:server:sickChanged (src, isSick, reason)`; a medic script can call `CureSickness`.

Client:
- `exports.MULTIhud:GetNeeds()`
- `exports.MULTIhud:GetWetness()` -> 0-100, `SetWetness(value)` (a bath or towel script), `GetFeltTemperature()` -> degrees C
- `exports.MULTIhud:IsSick()`, `GetSickness()`
- `exports.MULTIhud:HasMapItem()` -> true / false / nil (`Config.MapItem.Mode` `'item'` or `'off'`)
- `exports.MULTIhud:SetVisible(bool)`: hide the HUD from another script (for example while a menu is open)
- `exports.MULTIhud:ShowMoney(seconds)`

## Credits
Event names and argument orders for the RSG side come from how the RSG v2 framework scripts (GPL v3) call them; no code was copied. The VORP side follows the public vorp_metabolism documentation; no VORP code was used.

## RedEM:RP (redemrp_status)

RedEM:RP scripts change needs with the same events as redemrp_status: `redemrp_status:server:AddHungerThirst` (client), `redemrp_status:server:AddHungerThirstForId` and `redemrp_status:server:FeedMe` (server), `AddStress` / `RelieveStress`. Players get `redemrp_status:UpdateStatus (thirst, hunger, stress)` every 30 seconds. Client changes are limited like the rsg-hud events (`Config.ClientWrites`).


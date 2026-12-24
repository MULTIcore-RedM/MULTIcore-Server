# MULTIinventory

The inventory of MULTIcore: a slot and weight satchel with stashes, worn clothing slots, weapons
with a gunbelt for spare ammo, ground drops, hand crafting and a crafting journal. It answers as
**rsg-inventory**, **vorp_inventory**, **redemrp_inventory** and **RINGOinventory** at the same time,
so scripts written for RSG, VORP and RedEM:RP give, take, check and use the same items from the same
satchel. Four small stand-in resources next to it carry those names and serve the item pictures at
each framework's own path; MULTIinventory answers every export and event under them.

Part of MULTIcore by RINGO (RINGOscripting). Licence: GPL-3.0-or-later (see `LICENSE`).

## Install

1. Remove the real `rsg-inventory`, `vorp_inventory` and `redemrp_inventory` if you have them
   (MULTIcore's stand-ins of the same names replace them).
2. `server.cfg`, after MULTIcore and MULTItarget:
   ```
   ensure MULTItarget
   ensure MULTIimages
   ensure MULTIinventory
   ensure vorp_inventory      # MULTIcore stand-ins: they hold the names and serve the pictures
   ensure rsg-inventory
   ensure redemrp_inventory
   ensure RINGOinventory
   ```
   (MULTIstores, MULTItailor and the other MULTI scripts come after it.)
3. The tables are made on start (`sql/install.sql`, applied automatically): `multiinv_*` plus an
   empty VORP-style `items` table, so VORP item install SQL works on a MULTIcore server.
4. Item pictures: put your `.png` files in `MULTIimages/images/`, named as each item's `image`
   field (`bread.png`). The stand-ins copy them when they start, so scripts written for other
   frameworks show them too (`nui://vorp_inventory/html/img/items/`, `nui://rsg-inventory/html/images/`,
   `nui://redemrp_inventory/html/items/`, `nui://RINGOinventory/html/img/items/`).

## Moving from the old inventory

On the first start, items saved by the old MULTIinventory (or rsg-inventory) are copied over:
satchels in `players.inventory` and stashes in the `inventories` table. Items keep their slot,
amount and info; weapons keep their serial, parts, condition and loaded rounds; loose rounds and
ammo boxes stay items (use them to fill the gunbelt). Stash ids stay the same (`foo` becomes
`stash:foo`; `trunk:`, `glovebox:` and `custom:` ids are kept), so saddlebags, wagon storage, camp
chests and bank boxes find their items. The old data is not changed. The console prints one
summary line. `Config.MigrateOld = false` turns it off. To run it again, delete the
`old_multiinventory` row from `multiinv_migration` and restart; inventories that already hold
items are skipped.

## Keys and commands

| Key / command | What it does |
|---|---|
| `I` (`Config.Player.openKey`) | open the satchel |
| `1`-`5` | use the hotbar slots |
| `/inventory` | open the satchel (MULTIradial's satchel button uses it) |
| `/closeinv` | close it |
| `/giveitem [id] [item] [amount]` | admin: give a player any item or weapon |

The satchel does not open while another script holds `LocalPlayer.state.inv_busy`, and sets it while open.

## Configuration

| File | What |
|---|---|
| `config.lua` | language, commands, satchel size and keys, item pop-ups, drops, decay, stacking, saving, images, admin |
| `config/weapons.lua` | weapons, gunbelt ammo items (`ammoItems`), throwables, dual wield, cleaning |
| `config/secondary.lua` | stashes, saddlebags, trunks, searching players |
| `config/clothing.lua` | clothing as items and the worn slots |
| `config/rsg.lua` | rsg-inventory behaviour (force drop when full, PlayerData mirror, echo events) |
| `config/aliases.lua` | other names scripts use for your items, weapons and ammo types (add your own there) |
| `config/aliases_rsg3.lua` | RSG v3 item names that are MULTIcore items under another name (comes with updates) |
| `items_custom.lua` | **your own items** (yours: keep it when updating, see "Your own items") |
| `config_handcraft*.lua`, `config_workshop.lua` | hand crafting recipes, crafting journal, work stations |

Language: `setr multicore_locale "de"` in `server.cfg` (de, en, es, fr, it, nl, pl, pt-br, ru, tr).

## Items

- Item definitions come from MULTIcore's item list (`RSGCore.Shared.Items`) and from the `items`
  table; a row in `items` wins over the list for the same name (its weight is in kilograms).
- Your own items go in `items_custom.lua` (see below), never in MULTIcore's `shared/items.lua`.
- `exports.MULTIinventory:RegisterItem(def)` adds an item at runtime to both MULTIinventory and
  `RSGCore.Shared.Items`, so every script sees it.
- Unique items never stack; the rest stack when name and metadata match.

## Dropping items

A dropped item lies on the ground for anyone to pick up (hold **E**) until `Config.Drop.lifetimeSeconds`
runs out. A pile of one item shows the item itself: a weapon shows that weapon, a bottle or food that
MULTIconsumables has a prop for shows that prop, and an item with its own `prop` field (for example in
`items_custom.lua`) shows that. Everything else, and a pile of several items, shows a bag. Set your own
props in `Config.Drop.propByItem` (`{ item_name = 'p_model' }`), or turn this off with
`Config.Drop.itemProps = false`. A model the game doesn't know falls back to the bag.

## Your own items (`items_custom.lua`)

`items_custom.lua` in this folder is **yours**: MULTIinventory ships it empty, so **keep your copy when
you update** (copy it back over the new version). Put the items there that MULTIcore does not have, for
example the ones a script made for RSG v3 needs:

```lua
return {
    my_lantern_oil = { name = 'my_lantern_oil', label = 'Lantern Oil', weight = 250, type = 'item', image = 'my_lantern_oil.png', unique = false, useable = true, shouldClose = true, description = 'Keeps a lantern burning.', category = 'tools' },
    ['my_letter']  = { name = 'my_letter', label = 'Sealed Letter', weight = 10, unique = true },
}
```

- Same format as an RSG `items.lua` (`name = { ... }` and `['name'] = { ... }` both work; a file that
  starts with `RSGShared.Items = {` is read too). Weight is in grams.
- What you leave out is filled in: `label` = the name, `weight` 100, `type` `'item'`, `unique` false,
  `useable` false, `shouldClose` true, `description` `''`, `category` `'general'`, `image` `<name>.png`.
- Pictures: `image` is used without its extension and the inventory looks for
  `MULTIimages/images/<image>.png` (png, not webp: RSG v3 ships .webp, convert them). The console lists
  the items that have no picture; the inventory shows its placeholder for them until you add one.
- They are added to MULTIcore in one go on start (and again when MULTIcore restarts), so every script
  and every player sees them. After editing the file: `restart MULTIinventory`.

What happens with a name MULTIcore already has:

- **MULTIcore's item stays as it is.** Only your `label` and `description` are used, so you can
  translate an item (`bread = { label = 'Brot' },`). Weight, picture, usable and the rest stay MULTIcore's.
- The console prints one line for each of these, then a total:
  `[MULTIinventory] items_custom: 'bread' is already a MULTIcore item, kept MULTIcore's (label/description only)`.
- A name written twice in `items_custom.lua` is reported too: Lua keeps only the last copy, silently.
- An RSG v3 name of a MULTIcore item (list below) is skipped: scripts using it get MULTIcore's item.

**Never paste another framework's whole item list into `MULTIcore/shared/items.lua`** (or into
`items_custom.lua`). Hundreds of names end up there twice, the last copy silently replaces MULTIcore's
item (often without `category`, `shouldClose` or the right picture), and MULTIcore's own scripts stop
working right. Copy only the items you are missing into `items_custom.lua`. If you already did it,
put MULTIcore's original `shared/items.lua` back and move your extra items here.

### RSG v3 item names (`config/aliases_rsg3.lua`)

RSG v3 spells some items differently. A v3 script that gives, takes, counts, checks or uses one of these
names gets MULTIcore's item. It works like `config/aliases.lua`; a name you put there wins over this list
(`['bottle_beer'] = false,` there turns that one off):

| RSG v3 | MULTIcore |
|---|---|
| `bottle_beer` | `beer` |
| `bottle_colachry` | `bottle_cola_cherry` |
| `bottle_sasparil` | `bottle_sarsaparilla` |
| `bottle_sodaorg` | `bottle_soda_orange` |
| `glass_lemonrasp` | `lemonade_raspberry` |
| `glass_mintjulip` | `mint_julip` |
| `herbal_tea_mint` / `herbal_tea_sage` | `tea_mint` / `tea_sage` |
| `moonshine_plumb` / `moonshine_wildcider` | `moonshine_plum` / `moonshine_wild_cider` |
| `candy_chocolates` | `chocolate` |
| `candy_lemondrops` | `lemondrops` |
| `candy_licorice_blk` / `candy_licorice_red` | `licorice_black` / `licorice_red` |
| `candy_peanuts` | `peanuts_roasted` |
| `canned_salmon` | `can_salmon` |
| `fish_n_chips` | `fishnchips` |
| `teabag` | `tea_bag` |
| `chewingtobacco` / `pipetobacco` | `chewing_tobacco` / `pipe_tobacco` |
| `rolling_papers` | `rollingpaper` |
| `resource_gold_claim_license` | `goldclaimlicense` |
| `resource_paydirt` | `paydirt` |
| `tool_goldrocker` | `goldrocker` |
| `resource_wood` | `wood` |
| `legendary_alligator_skin` | `resource_skin_alligator_legendary` |
| `legendary_bison_pelt` | `resource_skin_buffalo_legendary` |
| `legendary_boar_pelt` | `resource_skin_boar_legendary` |

The other RSG v3 items MULTIcore does not have (cigarette cards, bee keeping, moonshining, weed, seeds,
the legendary trophies and more) are not added for you: put the ones your scripts need in `items_custom.lua`.

## Weapons and the gunbelt

- Every weapon is its own slot with a serial number, condition, parts and loaded rounds.
- Spare ammo lives on the character's **gunbelt**, per ammo type. Ammo boxes and arrow bundles
  (`ammo_box_revolver`, `ammo_arrow` ...) are used to put their rounds on the belt; loose rounds
  (`ammo_revolver`, `ammo_arrow_single` ...) put the whole stack on the belt when used. The list is
  `Config.Weapons.ammoItems`.
- Throwables (dynamite, fire bottles, knives, tomahawks, bolas) are one stack per kind; its number is
  how many you can throw.

### Guns on the horse (`Config.Weapons.saddle`)

- A rifle, repeater, shotgun, sniper rifle or bow can go on your own horse and come back. The gun
  itself moves into the horse's saddle container, so it keeps its serial, parts, condition and rounds.
- Near your horse the guns on it are handed to the game's own horse inventory, so the weapon wheel can
  list them; picking one draws it and the server moves it back to you. A long gun the game puts back on
  the horse is moved there on the server too.
- Fallback at the horse's side: hold **G** "Put gun on saddle" / the second interact key "Take gun from saddle".
- The server checks every move: your own horse (asked from the horse script), within `distance`, the gun
  is yours and is a long gun, and there is room (`slots`, or what the horse script says).
- MULTIhorses does this on MULTIcore (`Config.SaddleGuns` there). Another horse script answers which container belongs to a horse:
  `exports.MULTIinventory:RegisterSaddleProvider('MyExport')`, then
  `exports['<your resource>']:MyExport(src, netId, purpose)` returns
  `{ ok = true, container = 'my_saddle_12', slots = 2, fitted = true }` or `{ ok = false, why = 'text' }`
  (`purpose` is `'use'` at the horse, `'show'` for ownership only). Other exports: `SaddleStow(src, netId, weaponId)`,
  `SaddleDraw(src, netId, weaponId, { equip, draw })`, `RefreshSaddle(src, netId, containerId)`, `IsSaddleGun(name)`,
  `SaddleGunCount(containerId)`, `SaddleEmptyTo(src, containerId)` (every gun back to the player: moved, left).
  Server event `MULTIinventory:saddleChanged (src, netId, containerId)`; horse state bag `multiSaddle`.
- `enabled = false` turns it off.

## Export API (server)

`exports.MULTIinventory:<Name>(...)`. An inventory id is `player:<charId>` (from `PlayerInv(src)`),
or a stash id such as `stash:<name>`, `trunk:<plate>`, `custom:horse_<id>`, `custom:camp:<citizenid>`,
`custom:safedeposit:<citizenid>:<bank>`. A player's server id works as their satchel id too.

| Function | Returns |
|---|---|
| `IsReady()` | bool |
| `PlayerInv(src)` | `'player:<charId>'` or nil |
| `Get(id)` / `Exists(id)` | inventory view (Get makes an empty stash) / only when it exists |
| `Create(id, { label, slots, maxWeight, coords, reach, acceptWeapons, shared })`, `Configure(id, data)`, `Delete(id)` | view / view / bool. `maxWeight` in grams, `reach` = metres from `coords` within which items may be moved (default 5) |
| `Open(src, id or { id, type, label, slots, maxWeight, coords, reach }, opts?)` | `true` or `false, err` (`in_use` when someone else has it open) |
| `Close(src)`, `OpenPlayer(officer, target)` | - / bool |
| `AddItem(id, name, amount, info?, slot?, reason?)` | `true, nil, slot` or `false, err` |
| `RemoveItem(id, name, amount, slot?, infoMatch?, reason?)` | `true, nil, info` or `false, err` |
| `Count(id, name, infoMatch?)`, `ItemCount(id, { skipWeapons, skipAmmo })` | number |
| `CanAdd(id, name, amount, info?)` | `true` or `false, err` |
| `FindItems(id, name, infoMatch?)` (= `Find`), `GetSlot(id, slot)` | stacks / stack |
| `SetInfo(id, slot, info)` (merge), `ReplaceInfo(id, slot, info)` | bool |
| `Move(src, fromId, fromSlot, toId, toSlot?, amount?)`, `CanAccess(src, id)` | `true` or `false, err` / bool |
| `Use(src, slot)`, `UseByName(src, name, stack?)` | `true` or `false, err` |
| `RegisterUsable(name, fn(src, stack, invId), { builtin = true }?)`, `UnregisterUsable(name, resource?)`, `IsUsable(name)` | a `builtin` use only runs when nothing else handles the item |
| `RegisterUsables({ names }, fn(src, stack, invId), { builtin = true }?)` | number registered. `RegisterUsable` for many items in one call (use it at startup instead of one call per item) |
| `GetItemDef(name)`, `GetItems()`, `RegisterItem(def)` | definition in rsg-core's shape (weight in grams, `type` `'item'` / `'weapon'`) |
| `HasItemDef(name)` | bool. Same as `GetItemDef(name) ~= nil`, without building the definition (cheap check for many items) |
| `ItemBox(src, name, amount, 'add' or 'remove' or 'use')` | item pop-up on the player's screen |
| `WeaponNew(name, info?)` | info for `AddItem(id, weaponName, 1, info)`; the serial is given when it is added |
| `WeaponFindById(id)`, `WeaponFindBySerial(serial)` | `invId, slot, stack` |
| `GetWeaponData(name?)` | `{ [weapon_name] = { name, hash, group, label, ammoTypes, ammoType, thrown, melee, noAmmo, weight (g), clip } }` |
| `GetAmmoData()` | see below |
| `Save(id?, await?)`, `Weight(id)` | bool / grams |
| `GetAmmo(src)`, `AddAmmo(src, type, n)`, `RemoveAmmo(src, type, n)` | gunbelt `{ [AMMO_X] = n }` / `ok, count` |
| `GetCharId(src)` | MULTIcore numeric character id |
| clothing: `CreateClothingItem`, `CreateOutfitBundle`, `EquipClothing`, `UnequipClothing`, `GetWorn`, `ReapplyClothing`, `GetOutfits`, `SaveOutfit`, `WearOutfit`, `RenameOutfit`, `DeleteOutfit`, `ImportOutfit` (a copy of another player's outfit) | |

Stack shape: `{ name, amount, info, label, description, weight (grams per unit), type, unique, useable, image, slot, id }`;
a weapon has `info.serie` (serial), `info.components`, `info.quality`.

Inventory view: `{ id, type, kind, label, slots, maxWeight (grams), weight (grams), items = { [slot] = stack }, isOpen, viewers, coords, reach }`.

Errors: `unknown_item`, `bad_amount`, `too_heavy`, `no_space`, `limit`, `not_allowed`, `no_inventory`,
`not_enough`, `no_item`, `in_use`, `too_far`, `no_access`, `no_player`.

`GetAmmoData()`:
```lua
{
  gunbelt = true,
  ammo   = { AMMO_REVOLVER = { name, label, max, item = 'ammo_revolver', refill = 12 }, ... },
  boxes  = { ammo_box_revolver = { ammo = 'AMMO_REVOLVER', rounds = 12 }, ... },  -- one used = rounds on the belt
  rounds = { ammo_revolver = 'AMMO_REVOLVER', ... },                              -- loose rounds: the stack goes on the belt
  items  = { [every item that feeds the belt] = 'AMMO_X' },
}
```

`ClearOnDeath(src, opts)` -> `true, { items, weapons }` or `false, err`: what a player loses on a respawn
(MULTImedic calls it; its `Config.Respawn` decides). `opts.keep` = item names that stay (this resource's
`Config.Death.keepItems` stay too), `opts.items = false` = ordinary items stay, `opts.weapons` = weapons go
(satchel and body), `opts.ammo` = the gunbelt and loaded rounds go, `opts.worn` = worn clothing goes.
Logged as `death_clear`.

Server events: `MULTIinventory:ready`, `MULTIinventory:opened (src, id)`, `MULTIinventory:closed (src, id)`,
`MULTIinventory:used (src, name, slot)`, `MULTIinventory:itemAdded / itemRemoved (id, name, count, meta, reason, ownerSrc)`,
`MULTIinventory:clothingChanged`.

Client: `exports.MULTIinventory:GetItemCount(name)`, `GetImagePaths()`, `GetItems()`, `IsOpen()`, `Open()`, `Close()`,
`ReapplyClothing`, `PreviewClothing`, `ClearPreview`; event `MULTIinventory:client:itembox (def, amount, kind)`.

## RSG scripts (rsg-inventory)

`exports['rsg-inventory']:` `AddItem` (a full satchel drops the item on the ground and returns `true, 'dropped'`),
`RemoveItem`, `HasItem`, `GetItemCount`, `CanAddItem` (`false, 'weight'|'slots'`), `GetFreeWeight`, `GetSlots`,
`GetItemBySlot`, `GetItemByName`, `GetItemsByName`, `GetItemWeight`, `GetTotalWeight`, `GetSlotsByItem`,
`GetFirstSlotByItem`, `SetItemData`, `SetInventory`, `ClearInventory`, `UseItem`, `CreateUseableItem`,
`LoadInventory`, `SaveInventory`, `OpenInventory`, `OpenInventoryById`, `CloseInventory`, `CreateInventory`,
`RegisterStash`, `DeleteInventory`, `RemoveInventory`, `GetInventory`, `GetStashItems`, `ClearStash`,
`SaveStash`, `ForceDropItem`. Shop exports (`CreateShop`, `OpenShop`, `DoesShopExist`, `RestockShop`) are passed
on to MULTIstores. A stash name `x` is the inventory `stash:x`.

`Player.Functions.AddItem / RemoveItem / GetItemByName / GetItemsByName / GetItemBySlot / ClearInventory / SetInventory`,
and `Player.PlayerData.items` mirrors the satchel. Client: `HasItem`, `GetItemCount`, `GetPlayerItems`, `IsOpen`,
`OpenInventory`, `CloseInventory`, `ItemBox`; events `rsg-inventory:client:ItemBox`, `closeInv`, `giveAnim`.

## VORP scripts (vorp_inventory)

Items, weapons, ammo (the gunbelt), custom inventories and permissions, with an optional callback on every
export: `addItem`, `subItem`, `subItemById` / `subItemID`, `getItem`, `getItemByName`, `getItemById` /
`getItemByMainId`, `getItemContainingMetadata`, `getItemMatchingMetadata`, `getItemCount`, `getItemDB`,
`getUserInventoryItems` / `getUserInventory`, `canCarryItem(s)`, `setItemMetadata`, `registerUsableItem`,
`createWeapon`, `giveWeapon`, `subWeapon`, `deleteWeapon`, `getUserInventoryWeapons` / `getUserWeapons`,
`getUserWeapon` / `getWeapon`, `setWeaponSerialNumber` / `setWeaponSerial`, the component and ammo exports,
`registerInventory` and the custom inventory exports, `vorp_inventoryApi()` and the `vorpCore:*` events.
Client: `closeInventory`, `getInventoryItems`, `getInventoryItem`, `getServerItem`.

## RedEM:RP scripts (redemrp_inventory)

`TriggerEvent('redemrp_inventory:getData', function(Inv) ... end)` with `getItem(src, name, meta)`
(`ItemAmount`, `AddItem`, `RemoveItem`, `ChangeMeta`, `getAllItemOfName`), `getItemData`, `getPlayerInventory`,
`removePlayerInventory`; `exports.redemrp_inventory:GetItemsList()`, `GetStashWeight(id)`; client event
`redemrp_inventory:OpenStash(id, kg)`. A usable item nothing else handles fires `RegisterUsableItem:<name>`.

## Credits

Weapon and ammo data use public RedM game names; native references from the RedM community (femga's rdr3 discoveries).

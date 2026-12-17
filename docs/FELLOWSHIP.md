# Fellowships, Houses and the Soulforge ("Alive World" update)

Design contract for the update built from `~/Desktop/Update notes/Alive_world_update.txt` and
`soulsforge.txt`. Raids (stealth, the five raid locations) are the second pass and are not in here
beyond the material ids they will drop.

No middle dots (U+00B7) or round bullets anywhere in code, UI text or docs.

## 1. How the two notes fit together

* The **Soulforge** is not an NPC smithy. It is a **construction inside a fellowship house** (the
  house's enchanting facility). You infuse gear there: item + essence = infused item.
* **Essences** drop from enemies (shared per dungeon or biome family, stacks of up to 16, 1 to 3 at a
  time in the gray bag) and from bosses (one boss essence each kill, its own look, also stacks to 16).
* Essences are also alchemy ingredients, so the Alchemy Table and the Soulforge share one ingredient
  economy with the new **materials** (herbs, ore, crystals...) that drop in gray bags next to the
  health and magic potions.
* Everything in the house (tier upgrades, constructions, upgrades, crafting, research) costs Dots and
  materials, and takes real time on the account service's clock. That is the long-term grind and the
  main Dots sink. Shop prices go up so Dots matter.

## 2. Who owns what (and where it lives)

Everything shared lives in the **account service** (`void_of_exile_account`, Python, SQLite), never on
a game server, so it survives restarts and works across servers. Game servers relay and cache.

| Personal (account) | Shared (fellowship) |
|---|---|
| Dots, account XP, characters and their items, Chambers vault, pets they bought, personal recipes | name, members and ranks, treasury (Dots), house tier, slots and constructions with levels, running projects and their contributors, crafting jobs (owned by the member who started them), fellowship research, chests and their items, cosmetics, transaction log |

* A member who leaves keeps everything personal. Donations, constructions and chest contents stay.
  Crafting jobs they started stay theirs: they can claim them later only while still a member; if they
  left, the job's output is mailed into their Chambers vault (the account service does this on leave).
* Fellowship pets (later phase): pets stay owned by the account that bought them; the Pet Yard shows
  the pets of the members.

## 3. Shared catalogue

`scripts/fellowship/fellowship_catalog.json` (game) is copied **verbatim** to
`void_of_exile_account/server/fellowship_catalog.json`; a test in the account repo checks they are
identical (same as the Legacy catalogue). All prices, times, capacities, slot lists, recipes, research
and cosmetics are in it. The account service validates every cost against it; the game reads it for
the UI (`FellowshipCatalog` in `scripts/fellowship/fellowship_catalog.gd`).

Main sections (see the file for every field):

* `rules`: creation cost, name rules, member cap, default rank permissions, contribution XP rates.
* `tiers[1..5]`: name, upgrade cost `{dots, items}`, build time (s), max facility level, max chests,
  slot ids unlocked at this tier.
* `slots`: `id -> {size: S|M|L|XL|bench|yard, area: inside|yard, floor: 0|1, tier}`. Slot ids are
  stable across tiers; positions come from the house model's layout (game only,
  `scripts/fellowship/house_layouts.json`). A slot accepts a construction whose size fits
  (S < M < L < XL; `bench` and `yard` only their own kind).
* `constructions`: `id -> {name, kind, size, tier, max (count per fellowship by tier), levels[]}`.
  Each level: `{cost: {dots, items}, time, tier (house tier needed)}` plus what it gives
  (`capacity`, `queue`, `speed`, `grade`, `pets`...). Kinds: `bench`, `storage`, `crafter`
  (with `facility`), `soulforge`, `research`, `decor`, `display`, `pet_yard`.
* `recipes`: `id -> {facility, level, inputs: {item: n}, dots, time, output: {item: n}, xp, unlock}`.
  `unlock` "" = known to everyone, otherwise the research id that teaches it.
* `research`: `id -> {name, scope: fellowship, levels[{cost, time, effect}]}`.
* `cosmetics`: `part -> [{id, name, color or style, cost, tier}]` for wall, roof, trim, door, window,
  banner, lights, floor, wallpaper, particles.

## 4. Fellowship state (account service)

Tables (see the account repo for the SQL): `fellowships` (id, name UNIQUE NOCASE, created, treasury,
data JSON, revision), `fellowship_members` (account_id PK, fellowship_id, rank, joined, contributed),
`fellowship_invites`, `fellowship_chests` (fellowship_id, slot, items JSON, name, min_rank),
`fellowship_log`, `fellowship_leases` (fellowship_id, server, until).

`data` JSON:

```
{tier: 1,
 tier_project: null | Project,
 slots: {slot_id: {c: construction id, lvl: 1, project: null | Project}},
 jobs: [{id, slot, recipe, account, started, ends}],
 research: {research_id: level}, research_project: null | Project,
 cosmetics: {part: cosmetic id}, owned_cosmetics: [ids],
 next_job: 1}
Project = {kind: tier|build|upgrade|research, target, to_level,
           needs: {dots, items}, paid: {dots, items}, contrib: {account_id: points},
           started: 0 | t, ends: 0 | t}
```

A project is **funding** until `paid` covers `needs`, then the timer starts on its own
(`started`, `ends` = started + time). It is **ready** once `ends <= now`; any member claims it, which
applies it (tier up, construction placed or levelled, research level) and pays account XP to the
contributors by their share of `contrib` (points = Dots + item value). Only one tier project and one
project per slot at a time; at most `rules.parallel_projects[tier]` projects building at once.

### API (game server to account service)

One endpoint, `POST /server/fellowship`, body `{character_id, op, args, data?}`. The character must be
leased by the calling server; its account is the actor. `data` (the character's save) is present for
ops that move items or Dots between the character and the fellowship and is saved in the same
transaction. Every answer carries `{fellowship: <client view>, me: {rank, account_id}, dots}`
(`fellowship` is null when not in one, with `invites`). Ops:

* social: `state`, `create {name}`, `invite {username}`, `respond {fellowship_id, accept}`,
  `leave`, `kick {username}`, `set_rank {username, rank}`, `transfer {username}`, `disband`,
  `set_permission {action, rank}`.
* treasury: `deposit {dots}`, `withdraw {dots}` (permission `bank`).
* house: `start {kind, target, slot?}` (start funding a tier upgrade, a construction in a slot or an
  upgrade of one), `fund {project, dots, items, from_treasury}` (items from the character, saved
  with `data`), `cancel {project}` (funding only; refunds what was paid to the treasury),
  `claim {project}`, `move {from_slot, to_slot}` (swap compatible constructions, keeps levels and
  jobs), `remove {slot}` (empty storage only, no refund), `cosmetic {part, id}` (buys if not owned).
* crafting: `craft {slot, recipe}` (inputs from `data`, job queued if the facility has room),
  `collect {job}` (output into `data`, the job's owner only, once ready).
* storage: `lease` / `release` (this server holds the chests), `chests` (contents),
  `store {chests: {slot: items}, characters: [{character_id, data}]}` (one transaction; refused
  without the lease; for untrusted servers the total of items over chests plus characters may not grow),
  `chest_settings {slot, name, min_rank}`.
* `log {limit}`.

The **client view** hides nothing a member may not see: members (name, rank, online flag from the
game servers' last heartbeats, contributed), treasury, data, permissions, `now` (service clock).

## 5. Game side

* `FellowshipServer` (`scripts/fellowship/fellowship_server.gd`, child of NetServer): action
  `"fellowship"` relays ops, caches each fellowship's view, pushes `["fellowship", view]` to every
  online member on this server, refreshes members' name tags, polls the service every 30 s for
  fellowships with members online here.
* `FellowshipClient` (`scripts/fellowship/fellowship_client.gd`, `Main.fellowship`): last view,
  `changed` signal, `send(op, args)`, helpers (my rank, can(action), project state, time left on
  the service clock).
* Name tags show `[Name]` under the player name (remote players get `fellowship` in their looks).
* UI: Fellowship tab in the Social panel (button beside Friends and Party), the Registrar dialog
  (create), House Bench (`HouseBenchPanel`: overview, constructions, projects, storage, cosmetics,
  edit mode), a shared `FacilityPanel` for every crafter (recipes, queue, collect), the
  `SoulforgePanel` (item + essence = infused item), chests (vault-style bags).
* Travel: the Tavern's realm gate and the valley gate open the **world map** (`WorldTravelMap`),
  a semi-3D miniature of Tavern, Surface and Fellowship Valley; choosing one travels.
* **Fellowship Valley** (`FellowshipValleyWorld`, realm ids `fvl_<n>`): a cosy valley in 0.25 m
  voxels with 10 plots. The server assigns a fellowship to a plot of an instance when its first member
  arrives, keeps every member of that fellowship in that instance, opens another instance when all
  10 plots are taken, and frees the plot when the last member leaves. Visitors can walk in but not
  change anything.
* The house on a plot is a walk-in voxel model per tier (`house_t1` ... `house_t5`, roof as its own
  model so it hides indoors). Constructions are physical voxel props standing on the slot anchors
  with an InteractionTarget each.

## 6. The Soulforge (infusion)

* Item ids: lesser essences `E_<family>` (e.g. `E_fungal`), boss essences `EB_<boss id>`.
  Slot `essence`, stack 16. Boss essences are bigger, brighter 8x8 icons, each its own look.
* An infusion is per item instance: `Item.infusion` (essence id), saved as `inf` in the item's data.
  It adds the essence's stats (`Essences.stats(id)`), shown in a green section of the tooltip above
  the Divine set bonus, and an 8x8-in-a-corner symbol at the bottom right of the item icon.
* Infusing: gear item (weapon, armor, spell, bonus) + essences (`count` of them: lesser 6, boss 1)
  + Dots, at a Soulforge whose level is at least the essence's grade (lesser 1-2, boss 1-5 by
  `Loot.BOSS_GRADES`). Re-infusing replaces the old one. Instant, done by the game server, which
  spends the Dots (`EconomyServer.spend`) and saves the character.

## 7. Materials and potions

Materials: slot `material`, stack 16, gray bag. Raw: `M_herb`, `M_mushroom`, `M_wood`, `M_ore`,
`M_crystal`, `M_gem`, `M_bone`, `M_hide`, `M_dust`, `M_seed`, `M_fragment`. Refined (Refinery):
`M_plank`, `M_ingot`, `M_prism`, `M_arcane`, `M_leather`. Grown (Greenhouse): `M_moonpetal`.
Raid-only (second pass, defined now): `M_spectral_silk`, `M_whisperwood`, `M_runeforged_steel`,
`M_ancient_bone`, `M_astral_shard`.
Brewed potions (slot `consumable`, stack 8, timed buffs): `P_might`, `P_swift`, `P_regen`, `P_ward`,
`P_focus`, `P_fortune`, `P_pet`. Pet food: `F_pet_treat`, `F_pet_feast`.

## 8. Phases (this update)

1. Fellowship core: service tables and ops, Fellowship tab, Registrar in the Fellowship Hall, tags.
2. World map travel, Fellowship Valley, plots and instances.
3. Houses: tiers, House Bench, slots, projects, timers, contributions, treasury.
4. Chests and the Vault, edit mode (camera, roof and walls hidden, floor selector, move/swap),
   exterior cosmetics.
5. Materials, essences, Soulforge, alchemy, refinery, cooking, greenhouse, research, account XP.
6. Market (account service listings, Market Hall in the Tavern), shop prices up.
   Pets on the plot's Pet Yard.
7. (Second pass) Stealth raids.

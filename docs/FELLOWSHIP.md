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
* `buy {kind, target, slot?, dots, items, from_treasury}`: `start` and `fund` in one transaction (the House
  screen's Buy). A build without a slot takes the smallest free unlocked slot that fits (the client sends the one
  it showed, `FellowshipCatalog.free_slot`). A project that needs no time is completed at once (`result.done`).
  A new build carries `fresh: true` on its slot entry until `seen {slot}` (any member; not logged), which the
  game sends the first time someone uses or picks up the piece: its green "NEW" beacon (`HouseBeacon`).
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
* The House screen (`HouseScreen`, full screen, built on `GameScreen` in scripts/ui/game_screen.gd): a rail
  of categories with their own colours: Home (the house, ready to claim, working now), Shop (buy constructions;
  thumbnails in props/fellowship/thumbs/), Upgrades (tier and levels), Planner (`HousePlanner`: each floor from
  above, drag a piece onto another spot to `move` it), Research, Treasury (Dots, members, `log`) and Style
  (cosmetics). Opened from the House Bench (and the Research Desk).
* In the house, a member who may decorate taps the interact key on a construction to use it and holds it to
  pick it up (`InteractionTarget.tap_hold`): `HouseCarry` floats the piece over their head, lights every spot it
  fits, and sends `move` when they press the key at one (Esc puts it back).
* The house and the Tavern walk-ins stand a few centimetres above the ground so their floors never z-fight
  with it (`FellowshipHouse.LIFT`, `TavernWalkIns.LIFT`).
* UI: Fellowship tab in the Social panel (button beside Friends and Party), the Registrar dialog
  (create), House Bench (opens the House screen), a shared `FacilityPanel` for every crafter (recipes, queue, collect), the
  `SoulforgePanel` (item + essence = infused item), chests (vault-style bags).
* Travel: the Tavern's realm gate and the valley gate lead onto the **travel map**. Online the
  character leaves its world through the loading screen (realm `map`: `TravelMapServer` on the
  server, an empty `TravelMapWorld` on the client, nobody sees you there) and `TravelMapScreen`
  covers everything: Codex-painted art (`assets/ui/travel_map`) under three cloud layers that
  shift with the mouse, the places as cards (1-3), a place's page from the left (E Enter, Esc back).
  Party members on the map with you can **enter together**: one asks (T), all on the map answer
  Y or N in 30 s, and when all say yes the server picks one Surface and sends everyone there.
  Offline the map opens over the world. Test: `--map-test=<dir> --map-role=lead|follow` (two
  games, `TravelMapTest`); look: `tools/dev/travel_map_preview.tscn -- <dir> [place]`.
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
  validates the gear and boss essence grade. The account service consumes the
  essences, pays the Dots and saves the infused item in one transaction.
* House purchases, crafting, Pet Yard add-ons, cosmetics and infusions use the
  treasury first. If it falls short, a confirmation shows the remaining Dots
  from your account. The personal charge cannot exceed that confirmed amount;
  a changed treasury balance requires a new confirmation. Spending on a house
  action follows that action's permission, while withdrawing Dots still needs
  the treasury withdrawal permission. Older clients retain their payment mode.
* House, fellowship and workshop screens only rebuild when their visible data
  changes. Actions stay disabled until their matching reply or error arrives;
  background state syncs do not unlock a pending action.

## 7. Materials and potions

Materials: slot `material`, stack 16, gray bag. Raw: `M_herb`, `M_mushroom`, `M_wood`, `M_ore`,
`M_crystal`, `M_gem`, `M_bone`, `M_hide`, `M_dust`, `M_seed`, `M_fragment`. Refined (Refinery):
`M_plank`, `M_ingot`, `M_prism`, `M_arcane`, `M_leather`. Grown (Greenhouse): `M_moonpetal`.
Raid-only (second pass, defined now): `M_spectral_silk`, `M_whisperwood`, `M_runeforged_steel`,
`M_ancient_bone`, `M_astral_shard`.
Brewed potions (slot `consumable`, stack 8, timed buffs): `P_might`, `P_swift`, `P_regen`, `P_ward`,
`P_focus`, `P_fortune`, `P_pet`. Pet food: `F_pet_treat`, `F_pet_feast`.

## Market

`MarketServer` relays network action `"market"` with `[op, args]` to
`POST /server/market`. `search {query, category, sort, page}` and `mine {}` work
anywhere. `list {place: {kind: "pack"|"quick", key: int}, count, price}`,
`buy {listing_id, price}` and `cancel {listing_id}` require being within 4 m of
the Market Clerk in the same Tavern instance. A price is the total Dots for
the listing. Listings survive logout and server restarts on the account service.

The relay saves dirty inventory first, holds the inventory/save lock while
moving items, and sends the resulting character save with the operation. A
refusal restores the inventory. Buy/cancel use server-cached listings from the
last search or own-listings response and require enough backpack capacity,
including compatible partial stacks. Refresh before choosing an uncached listing.
Soulbound, lent/marked, infused, story and key items cannot be listed; gear is
limited to grades 1 to 4. The service permits 20 open listings per account and
prices from 1 to 10,000,000 Dots. Buyers pay the full price; sellers receive it
immediately less a 5% fee, rounded up to whole Dots.

Success is `["market", {op, result, dots, now}]`; refusal is
`["market_error", op, text]`. Dots also use the ordinary economy balance message.
`MarketClient.events.changed(op)` and `failed(op, text)` drive the screen;
`last_search` holds `{listings, page, total}` and `mine` holds `{open, history}`.
Client requests queue until the previous answer arrives, including search/mine
requests made together when opening the screen; connecting resets the cache.
`suggested_price(id, count)` uses the cheapest unit price on the current search
page, falling back to material, forge and shop values. Mutations update cached
rows; search/mine refreshes supply the complete authoritative views.

`MarketHall.build` places the clerk on the fountain square's east side, facing
the fountain, behind a cream/teal striped voxel stall with crates. Its collider
boxes and navigation exclusion keep players and residents out of the counter
and crates. Tavern players currently have no server-side HallWorld; MarketServer
registers MarketHall's shared placement for all Tavern instances without loading
the scene, stall meshes or NPC artwork. Regenerate only this prop with
`PYTHONDONTWRITEBYTECODE=1 python3 tools/fellowship_art/make_market_stall.py`.
The clerk calls `get_tree().call_group("market_screen_opener", "open_market", target)`.
The screen host must join that group and expose `open_market(target)`, forwarding
to `MarketScreen.open(host, stats, target)` with its local UI host and player stats.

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

## 9. Soulbound sharing (update notes 10)

A soulbound item's first fellowship chest deposit sets `sb` to the depositor's account id and
`sid` to a persistent random loan id. The account service verifies the deposit against that
owner's saved inventory and records the identity in `soulbound_loans`. Both fields survive
stack splits, saves, gear changes, chest transfers and mail. Stacks only merge when their loan
identities match. Tooltips show `Lent by <owner>` to a borrower.

Members can carry and equip loans through their fellowship's chests. A potion cabinet still
accepts only consumables. Borrowers cannot consume, dismantle, sell, market, discard, trade or
put loans in their personal Chambers. Owners can consume or dismantle their own items and use
their Chambers; the ownership mark remains on every surviving instance. Marked items stay out
of expiring ground bags. Character saves and atomic storage saves reject forged ownership,
missing marks, duplicates and transfers outside the owner's fellowship, including requests
from unofficial servers. New chest deposits must already exist in the depositor's saved inventory.

Leaving or being kicked recalls that account's loans from shared chests and all members'
backpacks, quickslots, equipment and any legacy vault storage. Loans held by the departing
account return to a compatible fellowship chest, with overflow mailed to their original owner.
Disbanding mails marked items to their original owners. Returns, membership changes and item
index updates share one transaction. Mail is claimed into the owner's backpack on a later login
or travel when there is room. Character death and deletion also mail marked items to their owners;
returned loans award no death item XP.

Membership changes require the fellowship storage lease to be closed. If an affected character
is still leased, its holder must log out first or return the loans to a chest before leaving the
valley. No live inventory is rewritten underneath a server. Modified offline character leases
are invalidated, so a delayed save cannot restore a recalled item. Storage retains participants
through travel/logout, flushes before death, and pauses inventory transfers while saving or when
the storage lease is uncertain.

Integration in `FellowshipServer.on_join`: use
`if r.ok: await _deliver_mail_atomic(p, r.data.get("result", {}).get("mail", []))`
in place of its `_deliver_mail` call. The appended helper locks inventory actions during the claim
and rolls back failed deliveries by complete loan identity and quantity. This call-site change is
reserved for the developer currently editing that file.

## 10. Caring for pets (update notes 11)

The plot's Pet Yard shows nearby pet names and levels. Its small interaction prompt
offers `Pet` (a client-only hop and brief voxel hearts) and backpack food choices.
Any member can feed a displayed member's pet while its owner is alive and online
on this game server with a persistent pet account. Offline pets remain decorative;
their prompt says the owner is offline. We never write a stale offline snapshot.

One Pet Treat gives 15 bites and one Pet Feast gives 120 bites. A bite is 10 XP.
`PetDefs.YARD_LEVELS` holds each level's `xp_bonus`: 1.0, 1.1, 1.2, 1.35, 1.5.
The two fellowship catalogues are unchanged. The feeder's active Pet Tonic also
boosts immediate food XP. Food already comes from Cooking Station recipes and
can be traded; gathering supplies its ingredients.

`PetYardCare` checks live membership, the server's yard bounds, displayed owner/pet
identity, item ownership and save locks. Only the feeder's backpack is used;
borrowed food is refused. It saves the deduction through `NetServer.save_record`
(including the atomic fellowship chest save when applicable) before adding XP
through the same level/cap code used by ordinary feeding. It then saves the live
owner's pet account. Both accounts reject overlapping pet actions while this runs.
The existing service has separate inventory and pet saves: a crash after the food
save and before the pet save can lose that food's XP, but cannot award free XP or
duplicate food. A failed food save restores the stack and awards no XP; failed
pet saves retain the existing dirty-state retry behaviour.

Yard level 2 unlocks a training post; each further level adds one, up to four.
Posts are shared interaction points, with one active training pet per account.
The small `PetTrainingDialog` uses UIModal and offers 1 h, 4 h or 8 h at 60 bites
per hour times the yard bonus. Training is free and does not snapshot potion
bonuses. The server stores its UTC start, end and fixed XP rate in the pet's own
record. Training continues offline and across restarts. The pet is unequipped
until collected, with early collection for partial XP or automatic collection
when a completed session next loads. Collection removes the timer and applies
XP in one account pet save, so repeated collection cannot pay twice. Training
pets are prioritised in yard display snapshots and labelled `Training`.

The existing pet action route, HUD dialog host and plot updates are reused.
No wiring changes are required in the protected house, fellowship UI or network
files. Headless checks: `tools/fellowship/check_pet_care.tscn`.

## 11. Fellowship look and menus

- **Fellowship red** (`UIStyle.FELLOWSHIP`): everything that belongs to the fellowship is red, never the
  character's lime. Button skins `fellowship` (main buttons) and `fellowship_tab` (red when chosen). GameScreens
  with `fellowship = true` (House screen, crafting, Registrar) turn the chosen rail entry, main buttons, chips
  and emblem red; categories keep their own colours for headers and icons.
- **Names**: fellows' names are red over heads and in chat (`SocialClient.name_color`): you, then party
  (purple), then fellowship (red), then friends.
- **Character menu (U), Fellowship tab**: `FellowshipView`: level badge, name, house tier, score tiles,
  member cards (latest character's class and level, rank, last seen, given), rank actions, invite, leave.
  The backdrop's bright band turns red on this tab.
- **Score and level** (`FellowshipCatalog.score`, client side): a tenth of all members' contributions,
  400 per house tier past the first, 60 per construction level, 150 per research level. Level n starts at
  100 (n-1)^2.
- **Fellowship Registrar**: a full GameScreen (Found with a live name preview, Invitations, Guide; for members
  their FellowshipView).
- **Party tab**: "Invite fellowship" invites every fellow on this game server not yet in the party.
- **Menus and the mouse**: full screens (`GameScreen`), dialogs (`UIModal`), the Social panel and anything in
  the `cursor_ui` group set `player.ui_blocked` through the Hud, so the camera frees the mouse in first person
  and over the shoulder. GameScreens mount on a `ResponsiveUILayer` (`GameScreen.mount`) that follows the GUI
  size (never below their designed size on windows 1500 px wide or more) and hide the HUD while open.
- Account service: fellowship members now carry `class` and `level` of their latest character.
- Stills: `--ui-tour=<dir>` (FellowshipUITour) on an online client; tools/dev/house_screen_preview.tscn
  `--registrar[=outsider]`.

## 12. Houses, spots, plot fence and the valley (remade 2026-12-18)

* **Houses** (`tools/fellowship_art/make_fellowship_houses.py`, five tiers): simple and clean. Three voxel
  walls in a straight timber frame (no diagonal braces), a gable roof that starts on the wall plate and
  climbs at most one voxel a column (walls and gables closed up to it; the pitch is capped on wide
  houses), framed glass windows in rows with sills and planter boxes, no dormers or gable windows.
  Decorations are fixed to something: lanterns on wall brackets, banners on poles, ivy on the corner
  posts, a stone chimney built against the back gable, towers (tiers 4 and 5) on the ground. Window
  panes are glass (`shaders/house_glass.gdshader`) that glows warm at night. Look:
  `tools/dev/house_model_preview.tscn -- <dir> [tiers]`.
* **One kind of spot**: every regular spot takes any building of its area (indoors or the yard); only
  the House Bench, the Pet Yard, the Fellowship Vault and the plot's wall keep their own place
  (`FellowshipCatalog.SPECIAL_SIZES`, account service `_f_fits`). Spots stand 1.15 m off the walls.
* **Plot fence** (`PlotFence`, art `make_plot_fences.py`): a white picket fence round every
  fellowship plot, painted the fellowship's Fence colour (Style page). The **Plot Wall** construction
  upgrades it to a stone wall, then a grand wall with iron railings and lantern pillars; the double
  gate matches. Fellows open and close the gate (interact); it closes itself when nobody is near;
  anyone else finds it locked. The Pet Yard's fence is white pickets in the same colour.
* **Chests**: the house's chest is the Chambers' big chest (`FellowshipChestModel`, its lid opens as
  you come up); the storage bag behind it is never drawn.
* **The valley** (island, 2026-12-19): the valley is an island like the Tavern's, its coast about
  `COAST` m out (`coast_depth`, a rounded square with a wobble), sandy beaches down to the water and
  a seafloor under it; the water stops walking (`RIM` is only a backstop out at sea). One water mesh
  (`FellowshipValleyDressing._water`): river and pond in half metres, the sea in 2 m cells, then wide
  quads to the horizon. The river flows from Willow Pond north out to the sea. The mountains are far
  off across the water, low-detail scenery only (`FellowshipValleyNature._mountains`, 600 to 1900 m,
  `horizon_range.gdshader` haze, like the Surface's `SurfaceHorizon`). Look: `--valley-look=<dir>`
  (`ValleyLook`, a `--test` server; `--look-only=sea` for the beach views).
* **Demo stacks**: account config `"fellowship_free_materials": true` (Play Fellowship sets it):
  projects need only Dots.

## 13. Clear menus and buying whole (2026-12-19)

* **Bought whole**: a construction, an upgrade, the next house tier and a study are paid in full at once
  (account op `buy`: the Dots in full from the buyer or the treasury, every material from the buyer's
  bags; otherwise refused and nothing is paid). Nothing is started early and funded over time. The
  game server checks the bags first ("You need every material in your bags to buy it."). `start` and
  `fund` stay in the service for old unpaid projects (the House screen shows them with Pay the rest and
  Cancel) and for tests. The view carries `free_materials` so a demo stack shows and charges Dots only.
* **Help, not blurbs**: GameScreens have no blurb under page titles, no page title (the rail shows the
  page) and no rail tips. Each screen's `_help(page)` gives a few short lines behind a round **?** in
  the bottom right corner (bold words with `[b]`). A screen with one page hides its rail.
* **No joined status lines**: no "A  -  B" or "A  /  B" strings in the fellowship menus, the party and
  friends lists or pet labels. Facts are tags, chips and separate labels.
* **No contribution logs**: members' "Gave", the fellowship's "Given" and the treasury's activity log
  are gone from the UI (the service still counts contributions for account XP and score).
* **House screen**: Home (the house, the treasury with Put in / Take out, Ready, At work), Shop,
  Upgrades, Planner, Research, Style. Cards have fixed sizes so rows line up; each foot shows the build
  time and the button, or in red what is missing. The pay sheet shows the full cost, Treasury or My
  Dots, and stays locked until everything is there.
* **Fellowship tab / Registrar**: banner with the level badge, name, your rank tag, the house and its
  pips, points to the next level; tiles Score, Members (online), Treasury, Buildings, Research; member
  cards with class, a level chip and an online dot; rank actions behind **Manage**. The Registrar for
  members is that one page.
* **Crafting** (`FacilityPanel`): one page, At work (every place, free or busy, Collect) over the
  recipes; each recipe says what it makes and does (potion effects from `BrewedPotions`).
* **Soulforge**: a GameScreen like the others (gear left, altar middle, essences right).
* **Celebrations** (`FellowshipCelebration`): a small card at the top centre that slides in and fades (no rays, sparks or full-width band over menus); a newer one replaces the old.
* **Item texts**: essences and materials use bold labels and coloured words like weapons: Infuses,
  Soulforge level, Drops from, Use; Made at, Found in, Used for. Ability lines "Label: text" show the
  label in bold. Look: `house_screen_preview.tscn -- --tooltips=E_fungal,M_wood,P_swift`.

## 14. Door, Pet Yard add-ons, builders, sounds and quiet indoors (2026-12-19)

* **Builders**: unlimited (`rules.parallel_projects` 99 at every tier): every paid project builds at once.
* **The house door** (`HouseDoor`, in the shell's space): two plank leaves in the doorway in the Door
  colour, swinging outward. Fellows open and close it with interact; it closes itself after 8 s with
  nobody near; visitors find it locked. Closed, it blocks. Each game's own, like the plot gate. The
  art's open leaves (part `door`) are hidden. Layout `door` x is the doorway centre (tier 5: -9).
* **Pet Yard** (`PetYardFence`): the plot's white picket art round the yard with colliders, a picket
  gate that swings in by itself as you come up, the food bowl, training posts (yard level), and the
  **add-ons** the fellowship owns (`data.pet_addons`, catalogue `pet_addons`: Hatching Station, Feeding
  Trough, Toy Ball, Pet House, Scratching Post; each needs a yard level). Account op `pet_addon {id,
  from_treasury}` pays whole (materials from the bags through the game server). The yard itself has no
  interaction; the **Hatching Station** has: Hatch an egg (PetServer.hatch accepts the station in your
  own yard) and Your pets (PetPanel). Plot wires carry `pet_addons`.
* **House screen, Pets page**: the Pet Yard (build or upgrade), who lives there, and the add-ons. The Pet
  Yard is no longer in the Shop or Upgrades.
* **Sounds** (`tools/build_fellowship_sounds.py`): new `fellowship.door_open/close`, `gate_open/close`,
  `hatch`; wired chest lid open/close, infuse, tier up (claiming a tier), travel map open/hover; the
  construction loop is louder (-19 dB).
* **Indoors**: in any walk-in house (`world.first_person_at`: towns, the Tavern's, bars, fellowship houses)
  the world ambience fades to silence and returns outside (`GameAudio._inside`).
* **Music**: the Tavern, the Pet Yard and Fellowship Valley play the Chambers' track; the main theme
  (`music.tavern`) plays in the Lily Thief's opening film and in The Realm Breathes.
* Looks: `look.sh` with `ONLY=door,petyard`; shop pictures `house_screen_preview.tscn -- --thumbs`.

## 15. Close shoulder camera, torches, the Soulforge outside, instant tiers (2026-12-19)

* **No first person on foot**: walk-in houses (towns, the Tavern's, bars, fellowship houses) force the
  close shoulder view (`ShoulderCameraSmoothing.CLOSE_OFFSET/CLOSE_FOV`, eased by `close_view`) in
  GroundView and on foot in Space (pilot and turret seats keep their own views). The Theory of
  Everything's ships keep the regular third person camera, with the flashlight carried at the chest.
  Overhead, shoulder and close views glide into each other (`SpatialController.blend_view`, 0.6 s).
* **Depth of field**: free-look views focus on what the crosshair is on, at most 40 m away; in the close
  view the band is shallow (near-lens look) and the see-through window is off.
* **Wall torches** (`HouseTorches`): an iron bracket and torch with a small live flame on every timber
  post of the back and side walls, each storey (never over the stairwell).
* **The Soulforge is outside** (catalogue `area: "yard"`; the service rehomes an indoor one to a free
  yard spot, `_f_rehome`) and stands as `SoulforgeShrine`: the forge 1.35x on an octagonal stone
  platform, four rune pillars and two soul-fire braziers.
* **House tiers are instant** (tier `time` 0): buying the next tier completes at once; one already
  building is ready to claim.
* **Ambience**: Fellowship Valley sounds like the Surface's woods (`ambience.wind`), with outdoor reverb.
* Looks: `look.sh` with `ONLY=inside,soulforge,door,petyard`.

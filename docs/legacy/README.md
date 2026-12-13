# Legacy and Crystal Blessings

The implementation follows Hugo's current instructions over `Desktop/example_chatgpt.txt`: **25 points**, one global blessing every two hours, one blessing per character, and free changes only at a branch's latest purchased tier.

## Playing

- **U:** toggle the full-screen Character / Legacy Tree / Map dossier.
- **M:** open the dossier's Map tab. The same round map keeps its markers, zoom and travel actions. The Astral chart remains available from that tab.
- **Shift:** Void Step, after choosing it in Void Arts Tier III. It is separate from the equipped ability.
- **Ctrl:** the equipped Legacy ability. Select it in the Legacy tab. One active ability can be equipped; unlocked dash and ability timers use small clipped-corner artwork squares immediately left of the actual HP/mana bars. Circular rings show cooldown progress, and a red overlay marks active use. Successful dash, Battle Focus, Purification and Phantom Trail each have a distinct sound; failed requests play no activation cue.
- Interact with a crystal using the normal NPC interaction key. Costs appear on the left, benefits on the right, and a crystal countdown shows when the next offer arrives. Your backpack stays closed.

The Character tab uses the real equipped model, four draggable equipment slots, real backpack capacity, effective stats, fortune bonuses, and a painted Blessed badge with the held blessing's effects.

## Points and choices

One point is earned at each even Account Level from 2 through 50: 25 in total. Existing accounts automatically receive credit for their level; nothing is awarded repeatedly on login or death. Account XP after level 50 retains its existing rewards.

Each of the five branches has five tiers, with three alternatives per tier. Tier costs are **1, 1, 2, 2, 3**, totalling nine for a complete branch. All five branches cost 45 points; 25 allows two complete branches plus seven elsewhere. A choice needs the preceding tier in its branch. The first and next available tiers stay in colour, even when points are unavailable. Only future tiers are grey with padlocks. Hover the artwork for names; click to select a perk and read its side card. The smaller artwork buttons use clipped-corner frames, with a thicker white frame for the selection. In a purchased tier, unchosen alternatives are muted so the path remains clear. Purchased and locked choices have no purchase action; the latest tier keeps its two free alternatives available. The purchase button shows a gold point card and numeric cost.

Unlocked active abilities appear as artwork in the equipped-ability card, docked at the bottom of the sidebar; only one can be selected. The detail card fills the space above it. Its text scrolls internally while the purchase action stays fixed at the bottom. Hovering never changes the purchase target or equipped ability.

The latest purchased tier in each branch can be exchanged for another alternative for free. Buying the next tier locks its parent. There is no full reset that bypasses these locks. Choices and equipped abilities cannot change until eight seconds have passed without attacking or taking damage.

Battle Focus gives 15% fire rate for 10 seconds on a 25-second cooldown. Purification instantly removes one eligible harmful status on a 20-second cooldown. Phantom Trail grants 20% movement speed for up to 12 seconds outside combat on a 20-second cooldown; attacking or taking damage still ends it. These are the first three equipped abilities. Void Step remains separate. Switching a selected ability, character, world or server does not clear an account cooldown. Cooldowns are spent before activation is acknowledged. A death, disconnect or world transfer during that write can consume the cooldown without carrying an effect into another life/world.

Void Step travels up to 6 metres (9 with Void Ascendant), takes 0.24 seconds and costs exactly 100 MP with no cooldown. The game server validates the unlock and current restrictions, sweeps the full capsule, checks walkability, hazards, height changes and sealed gates/barriers, then pays mana only for a valid dash. It has no account-service cooldown write or HTTP round trip. Old saved dash cooldowns are ignored. Insufficient mana or a blocked route spends nothing. It supplies no immunity and cannot be used while frozen, silenced, interacting, seated, flying or jetpacking. Grounded spatial worlds use their local gravity frame. The Tavern uses collision shapes copied from its authored scene, without running a second visual Tavern or NPC simulation.

## Review of the example tree

The 75 current choices and their exact numbers are in [perks.md](perks.md). They are initial tuning values, with explicit trade-offs and condition wording.

- Combat retains opener/execute damage, health and mana thresholds, unharmed focus, boss specialisation and glass-cannon choices. Precision is sustained conditional damage rather than a next-projectile random proc, avoiding ambiguity with multi-projectile and charged weapons.
- Survival uses effective maximum health, Defence, health/mana regeneration, Burning resistance and low-health reduction. Low-health protection checks health before a hit; it cannot rescue an otherwise fatal triggering hit. Purification removes a normal removable harmful status, never a blessing cost.
- Exploration replaces redundant Surface map discovery, shrine reveals and blessing rerolls with out-of-combat travel/recovery, gameplay Account XP, personal consumable rolls and blessing attunement. Combat means attacks as well as damage taken, so shooting while unharmed is not travelling outside combat.
- Fortune separates graded equipment, consumables, Legendary, Divine and egg chances. Boss Hunter requires twice that boss's normal damage threshold and improves only the participant's graded equipment chances. Grade perks upgrade an existing eligible personal item, retaining its kind.
- Void Arts uses mana/health trade-offs, conditional speed and damage, mana thresholds, and the approved dash. Void Ascendant specifically requires the Void Step choice at Tier III.

These additional systems remain design proposals for Hugo's review; no points are sold for unimplemented effects:

| Proposal | System needed / balancing constraint |
| --- | --- |
| Soul Strike / retaliation procs | Server attack-action IDs shared by all projectiles, persistent proc cooldowns, and an authoritative secondary-damage budget. One attack must not receive the bonus once per projectile. |
| Soul Barrier / Guardian Echo | A distinct damage-absorption resource with expiry, ownership, replication and fatal-hit ordering. It must not resurrect. |
| Adaptive Resistance | Damage-type tagging on every applicable attack and a capped single active resistance. |
| Soul fragments / Combat Trance | Eligible-kill tracking and personal pickups, with caps and no activation on summoned/farmable reward-free enemies. |
| Projectile warnings / Temporal Rift | Nearby hostile-projectile indexing, protected boss projectile flags, and consistent speed changes on server and clients. |
| Soul Echo / Gravity Well | Decoy targeting or authoritative displacement, boss immunity and no reward generation by decoys. |
| Astral Projection / Riftwalker | Persistent return/portal anchors, distance/zone checks and revalidation of gates, walls and occupied endpoints. |
| Hidden caches / landmark rewards | Authored undiscovered content and account-owned completion records. Public map visibility alone is not a suitable unlock. |
| Bad-luck protection | Account-owned eligible completion counters and a defined qualifying drop/reset policy; retries and server changes must not advance twice. |

## Blessings

The account service owns ten reviewed offers. A stable shuffled deck selects one per UTC two-hour window; adjacent offers always differ and a restart cannot reroll the offer. Every offer has explicit stat values and equal summed budget weights on its negative and positive sides. Weights are a tuning aid, not proof that every class/build values the trade equally.

The crystal menu shows icon-led stat rows, large signed values, short conditional captions and a two-hour countdown ring. Full wording and the offer lore remain available on hover. The held blessing uses a compact icon strip for comparison.

A character can hold one blessing. The old blessing does not expire with the offer. At any crystal the player can remove it, take the current offer instead, or reclaim it after removal. A claim includes the offer's window, so a rollover cannot silently grant an unseen offer. Dead characters retain the blessing in their archived record; living-character blessing state is deleted on death. Another character on the same account receives no blessing from it.

Mira's Tavern crystal, the Rootwell orb, the Mother's Sanctum orb, the hand-placed pedestal orbs, all 19 Surface settlements with plazas, eight Astral town sites and Vesperis's three districts have authority anchors. Existing surface landmarks remain in place. Town sites are deterministic and avoid planned houses, props, trees and residents; magician feet follow the actual terrain. Magician models stream near the camera and advertise the current offer and changes. Willowmere, Fernhollow and Elderglen also have small native voxel travelling libraries.

## Modifiers and loot guarantees

`CharacterModifiers` combines named sources from Legacy, a blessing, active abilities and future timed items. Fractional stat bonuses apply to unmodified permanent/equipment totals; `<stat>_flat` adds points. Condition checks are shared between the HUD and authoritative combat. The server applies outgoing damage after validating the base attack, and applies incoming reductions before subtracting health. Burning has a separate modifier. Gameplay Account XP uses fractional accumulation, so small XP orbs do not round away a bonus; death bonuses are not multiplied. Dismantling bonuses are recomputed by the account service from canonical selections and are capped at 15%.

Future server-owned effects can use:

```gdscript
GameServer.grant_modifier_source(player_id, "fortune_flask", [
    {stat = "equipment_chance", value = 0.10},
    {stat = "grade_one", value = 0.08},
], 60.0)
```

The same source ID refreshes rather than stacks. Runtime timed sources replicate to the character's client and expire. Like the existing temporary status effects, they are not accepted as permanent character-save data. Legacy and blessings are reconstructed from canonical service records, never from supplied modifier amounts.

Loot chance bonuses are **relative**: 1% with a 10% bonus becomes 1.1%. Legacy caps are +20% graded equipment, +10% Legendary, +10% Divine, +20% eggs and +15% dismantling. Blessing/temporary totals have separate bounds so a reviewed +50% equipment blessing can function. Equipment, rarity, consumable and egg bonuses are independent; grade promotion has its own stream. Grade promotions select +2 first, then +1 from disjoint probability intervals, cap at G8, and never convert an item into Divine, Legendary or Artifact gear.

Each entry/player/category has a deterministic random stream derived from the kill's seed. Changing an egg, consumable or grade bonus cannot consume equipment's randomness. Guaranteed and story rewards, rare ownership, contribution thresholds and other players' rolls stay protected. Bonus-only drops cannot turn an otherwise shared equipment bag private. Public equipment is only promoted after it would already have become the top contributor's personal reward without bonuses. Rewards are not truncated to a fixed number of item slots.

## Authority, saves and maintenance

The account service creates `legacy_progression` and `character_blessings` tables automatically. Its administrative `grant-legacy USER TOTAL` command raises the permanent earned-point floor up to 25 without changing XP or other rewards. Repeating a grant is safe; spent points stay spent. The game preserves that floor when gameplay XP changes. Point spending, prerequisite/choice checks, revisions, equipped ability and cooldown writes are transactional and require the owning live character lease. Singleplayer keys retain their account restriction. The game server additionally checks combat state, crystal reach, movement, ability restrictions and current character/world across asynchronous writes. Failed/stale writes do not predict a purchase, play its success animation or grant its effects. A stale revision fetches canonical state for a retry.

`tools/legacy/build_catalog.py` authors the game and account-service JSON copies; edit it and regenerate both. Keep IDs stable or add an explicit migration. The tests compare the copies. Existing characters and other account rewards remain compatible.

The account deployment script now includes `legacy_store.py` and `legacy_catalog.json` along with `void_accounts.py`. Deploy the service and matching game server/client together when a release is requested. The editor's offline sandbox has its own local save and cannot write account progression; real Singleplayer uses the normal account service.

[art.md](art.md) records the generated backdrop, prompt and native artwork sources. [../../tools/legacy](../../tools/legacy) contains the checks and isolated network fixture.

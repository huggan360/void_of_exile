# The endgame: Realm close, the Hollow Castle, the Reliquary and the Hollow Heart

Our answer to Realm of the Mad God's endgame (realm closes, Oryx's Castle, the Wine Cellar, Oryx's Sanctuary).
Same rhythm, our own story: the King who was offered something in his throne room (realm_history film).

```
Surface (realm_N)                 all stronghold lords fall -> Morgrave calls everyone (chat), 30 s
  -> The Hollow Castle (public)   start outside in the Ashwood at one of four camps; the March; the bridge;
                                  the gate, knights, champions, the Throne Key; Morgrave
  -> The Reliquary                Morgrave always opens it (2 minutes). Cellar under the throne; Ysolde
  -> The Hollow Heart             Ysolde always opens it. One of four wings (random per run), its courtier
                                  miniboss, then the Heart: Veyl
```

## Names

| RotMG | Ours | Who |
| --- | --- | --- |
| Oryx's Castle | The Hollow Castle | Morgrave, the King who listened (was "the Hollow King") |
| Wine Cellar | The Reliquary | Ysolde, his queen, who drinks the black wine of the offer |
| Oryx's Sanctuary | The Hollow Heart | Veyl, the one who offered |
| Chancellor Dammah | Orsolt (Wing of Words) | took the King's word: portals, decrees, a floating cranium |
| Treasurer Gemsbok | Aurik (Wing of Gold) | took the King's gold: coins, decoys, hidden cutthroats |
| Archbishop Leucoryx | Ilvane (Wing of Faith) | took the King's faith: two forms, dawn and dusk orbs that empower |
| Chief Beisa | Brannoc (Wing of Iron) | took the King's army: elite squads, banners, thrown star-maces |

Bosses go by their name only, no epithets (user, 2026-11-25).

## 1. Realm close (server)

- Every public Surface (`realm_<n>`) counts its stronghold lords (the `*_lair` leaders: Blue Dragon, Rimeheart
  Prism, Vharok, Scarab Regent, The Hollow Crown, and any later ones). When the last one falls Morgrave speaks
  in the chat (like Oryx) and a short notice "MORGRAVE CALLS YOU" shows; no countdown clock and no word "realm"
  on screen (user, 2026-11-26). 30 s later ("TO THE CASTLE" at 5 s) everyone goes.
- At zero: a public castle instance `cst_pub_<serial>` (CastleWorld, `public = true`) opens and every living
  player on that Surface is sent in (party or not). Dead/switching players are skipped. The Surface stays up.
- The Surface then wakes its strongholds again (lairs and guards forgotten, gates reset), so the cycle repeats.
- Exits from the castle chain return to that Surface (origin), or the Tavern if it closed.

## 2. The Hollow Castle (public and campaign), rebuilt 2026-12-06

Built from the instance seed (CastleMap, scripts/world/castle/): everything fixed except where you start, like
Oryx's Castle. Two of four camps in the **Amberwood** are picked per run; from each a sunken lane (10 m, dry-stone
banks 3.25 m high you can't climb, amber/ember maples and gold oaks on top) winds past two clearings to the
**Crossing**; one cobbled road runs to the bridgehead; the **Last Bridge** (76 m, parapets, torches) crosses the chasm
(lava far below) to the gatehouse; inside the **Guardians' Court** (two sealed alcoves in its side walls) and the
**throne hall** (48 x 41 m floor, the throne on a dais, four arrow banks on each side wall). Voxels: CastleTerrain
(0.25 m); trees and torches: CastleDressing (clients); walking/enemies/server use CastleMap's 1 m grid; enemies are
held to the floor (no terrain sliding). The authored hollow_castle.tscn is only the campaign films' stage now.

Stages (CastleEncounter.stage): WOODS, BRIDGE, ENTRANCE, KNIGHTS, CHAMPIONS, KEY, THRONE, KING, DONE.
- **Woods**: players are dealt to the two camps. Each lane's warband (March Standard + footmen, archers, hounds)
  musters at its first clearing (22 s / 34 s) and marches to the bridgehead; camp guards hold the second clearing
  and the Crossing (don't count). Each arrival makes Morgrave 2% tougher (max 30%); stragglers arrive after 150 s.
- **Bridge**: the garrison and every arrival hold the bridge; clearing it raises the Gate of Ash.
- **Court**: stepping in drops the portcullis; two **Oathsworn Knights** (castle_guardian.gd: shield bash lane,
  oath fan, ring with a marked gap, quake circle; the survivor of a pair avenges, faster), then the alcoves burst
  and two **Ashen Champions** (hammerfall circles under everyone, flame wheel, marked leap, cross of ash lanes).
  The last champion drops the Throne Key; the door opens with it.
- **Morgrave** (hollow_king.gd, about 6.5/10, 60k): Iron Court (100-70%), Spellblade (70-40%, sigils), the Iron
  Barrage at 40% (he sits the throne, the banks of one wall fire six waves, only an unmarked band is safe and it
  narrows), Last Coronation (40-0%). Every arrow-bank volley shows its lane across the floor 1.2 s before firing.
- **Morgrave's death** always opens the Reliquary portal (120 s). In the campaign the Reliquary (Ysolde) and the
  Hollow Heart (Veyl) are an optional side quest; Morgrave and his heart finish the tale.
- The campaign climbs the Mother Mount through Rootstep, Highbough, Lumenrise and Petalfall, then enters
  through Aurelian's crowned gate beside the Mother's Sanctum on the Mother Tree's summit apron
  (DungeonPortal style crown_gate). The return gate brings the party back to that summit for the heart
  handover. See [campaign Surface routes](campaign_surface.md). Realm close shows
  "THE SURFACE IS CLOSED".
Checks: tools/boss_watch/check_castle.tscn (the run), tools/castle_review/check_castle_map.gd (grid connectivity),
tools/castle_review/castle_review.tscn (stills), watcher tools/boss_watch/watch_king.sh.

## 3. The Reliquary (Wine Cellar)

Look (homage): pale lavender-grey flagstones in a diamond pattern, dark oak panelled walls with red and green
stained-glass niches, casks and racks of reliquary urns, black-wine stains on the floor, candle sconces. Layout
`cellar`: you start in the bottom-left or bottom-right gallery, long halls and side vaults, a central Tasting
Hall at the top where Ysolde waits.

Creatures: cask_mimic (barrel on crab legs), wine_wraith (spilled black wine), tasting_steward (gaunt butler,
goblet rings), vintner (hulking cellar brute with a mallet), reliquary_knight (royal guard in plum tabard).

**Ysolde** (rating 9.5, 120k): three acts.
1. *The Toast*: walks the hall with two Cellar Knights; goblet fans, a wine ring with gaps, "pour" lanes.
2. *The Drinking*: kneels at the great cask, immune; casks round the hall burst one by one into wine pools
   that slow; servants rush in; she rises flushed red (variant `drunk`).
3. *Last Call*: spirals of wine and broken glass, dash to a player and a 24-shot ring, shrinking safe ring.
   Her death opens The Hollow Heart.

## 4. The Hollow Heart (Sanctuary)

Look: dark navy brick floors and walls, columns, arches and tall teal glass windows that throw coloured light;
each wing has its own carpet and banner colour (Words violet, Gold gold, Faith white and black, Iron red).
Layout `sanctuary`: the party spawns in one random wing (the other three are sealed). Each wing: entry hall,
three minion halls, the courtier's hall, a sealed gate into the Heart. The gate opens when the courtier falls.

Minions (three per wing): Words heart_scribe, heart_envoy, heart_magistrate; Gold heart_noble,
heart_coinkeeper, heart_patrician; Faith heart_deacon, heart_cleric, heart_cardinal; Iron heart_officer,
heart_sergeant, heart_major.

Courtiers:
- **Orsolt** (Words): opens four rift portals round the hall that fire with him; "Decree" phase (immune, reads
  a scroll; written lines of text-shaped shots sweep the room); his cranium follows the closest player.
- **Aurik** (Gold): coin rings and spirals, gold decoys (shots fly out of fake Auriks), cutthroats that turn
  invisible and strike from behind; vault doors open and coin rain falls in marked squares.
- **Ilvane** (Faith): Dawn form (slow white homing orbs, healing beams) and Dusk form (fast black lances).
  Orbs of Dawn and Dusk float in; whichever lives empowers that form. Switches forms at 66% and 33%.
- **Brannoc** (Iron): calls elite squads (brute, falconer, cutthroat), plants a war banner that buffs them,
  throws star-maces in arcs that return, a shield charge.

**Veyl** (rating 10, 200k, the hardest fight in the game). Three Heart-Spires stand round the arena; while all
three stand Veyl is immune, two: armoured, one: normal, none: armour broken. Every attack opens with a taunt
in the boss bar and a telegraph, and leads into one of three follow-ups depending on what happened (players
close / far / spread). Attacks: Splendor (quake bombs N, E, S, W), Cosmos (falling stars), Inner Turn (rotating
lanes), Slashes (wide arcs), Fury (shotguns), Shield Bash (charge, boomerang shots), Gaze (aimed lances that
silence), Control (weaken, slow chase), Nowhere to Run (leaps to the nearest player). Guard: raises the shield;
shots into it come back. Stagger: enough damage in the opening of an attack knocks him down for 3 s (double
damage). At 60% the Dance (rotating arms), at 50% Exalted (variant `exalted`, everything faster), at 40% the
Celestial (rises, pillars of light fall on the floor), at 20% the Heavens (beam walls between lightning), at 5%
he kneels in the middle and beams sweep the floor until he falls.

## Boss movement and animation (2026-11-26)

Endgame bosses (EndgameBoss, Morgrave) set `holds_middle`: "chase"/"dart" become short sidesteps round the
middle of the room (Boss._hold_move), skirmishers keep their weave on a 7 m leash (the user liked Aurik's),
before every rest between stages they walk back to the middle, they hold their facing through windups and rests
and turn in quick steps. The "cantor" rig style snaps into a windup in a fifth of the pose, trembles, and strikes.

## Royal halls (2026-11-26)

The Hollow Heart and the Reliquary lay carpets from the layout (DungeonLayout.runners / round_rugs): the wing's
colour down its whole route into the Heart with a gold border and a diamond every 3 m, a round crimson rug in
the Heart, crimson runners down every Reliquary passage. Hollow Heart walls: dark oak panelling with a gold rail
(theme `wainscot`), crimson banners with sconces, warm candle light.

## Loot

Morgrave keeps his table. Ysolde, each courtier and Veyl roll grade 7 and 8, stat potions, and their own Divine
items (later pass).

## 5. The Surface next (after the endgame)

Larger Surface, five new biomes with their creatures, beacons in every biome (click on the minimap to travel),
click a player on the minimap to travel to them, town markers only where a steward lets you set home, roads,
bridges and stairs rebuilt so they sit right on walls and slopes. Each biome gets a once-per-realm biome lord
(no stronghold) that drops that biome's stronghold key and always opens a big dangerous-but-cosy dungeon
(our take on Lost Halls, Shatters, Cultist Hideout, Moonlight Village).

## 6. Portals stand up (after the endgame art)

Every dungeon portal is an upright, animated 3D gate you enter with its Enter prompt (DungeonPortalStyles). Each one is a
pixel-art swirl (shaders/dungeon_gate_swirl.gdshader: three colours turning round a dark eye, a one-pixel
rim, sparkles) cut to one opening shape (arch, pointed, rect, oval, diamond, keyhole, rift), with a voxel
frame grown round that same shape (`_frame`) and a few themed details. Most are medium, about 2.4 m (a
little taller than a player), simple, some symmetrical and some not: Nocturne is a red torii round a red
moon (our Moonlight Village), the Theory of Everything a turning wireframe cube (our Third Dimension). The
Reliquary (cellar door) and the Hollow Heart (horned navy arch) are built 1.3x larger (`LARGE`). Goblins
Cave and the Sporewomb keep a hole in the ground.

## 7. Biome lords (built 2026-11-25)

`BiomeLords`: one lord per biome per realm in a stone circle (its den, `<id>_den`, never respawns until the
realm closes). Stronghold biomes: Azuryth (Bluelay), Hrimgard (Fosen), Morthax (Doom), Sekhara (Desert),
Noctra (Deep Dark): grown versions of their strongest creatures; each fighter gets the fortress key (the only
public way to open a stronghold, so the realm close is reachable). Outer biomes: Howlmother (Moonmoor),
Wickerfell (Emberleaf), Kaldrith (Shatterpeaks), Asharu (Goldsteppe), Aldamar (Pale Ruins): their own art; they
will open the five outer dungeons. One fight script (`bosses/biome_lord.gd`) in four styles (coils, quake, rays,
pounce), biome creatures from the second stage. Watchers: tools/boss_watch/watch_<id>.sh.

## 8. The outer dungeons (built 2026-11-25)

Each outer biome lord always opens its dungeon for two minutes (`BigDungeonEnemies`, `portal_drop.always`):

| Dungeon | Opened by | Rating | Homage | Miniboss | Boss |
| --- | --- | ---: | --- | --- | --- |
| Nocturne | Howlmother (Moonmoor) | 8.0 | Moonlight Village | The Night Watch | Vesperine: moon phases, crescents, star tears |
| The Pyre | Wickerfell (Emberleaf) | 8.5 | Cultist Hideout | The Butler | Malverne: returning sickles, the rite (immune while four acolytes chant), burning wicker |
| The Fracture | Kaldrith (Shatterpeaks) | 9.0 | The Shatters | The Twin Gargoyle | Ostrael: crystal sword arcs, the floor shatters into turning lanes, he steps out of the air |
| Drowned Sun | Asharu (Goldsteppe) | 8.5 | (our own) | The Temple Guardian | Ankhara: sun rays, pounces, the eclipse |
| The Undercroft | Aldamar (Pale Ruins) | 9.5 | Lost Halls | The Vault Keeper | Nhul: void tendrils, shard halo, three void eyes shield it, void cracks |

Themes in Dungeons.THEMES and FineScenery; upright gates in DungeonPortalStyles.UPRIGHT. Watchers:
tools/boss_watch/watch_<boss>.sh.

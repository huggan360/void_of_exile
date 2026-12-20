# The Ferryman and The Forgotten

## The Ferryman

One per Surface realm, somewhere in the Woods, at least 320 m from every town and off the
Mother Mount (`FerrymanSite`, rolled from the realm's spawn seed). He looks like Death: the
Umbral Reaper's model drawn ink-black with white highlights (`EnemyDef.ink`). He is shy
(`behavior = "shy"`): he only sees what is in front of him (or someone right behind him at
arm's length), and when he sees you he runs, weaving, until he is far enough away, then walks
back. You can creep up behind him. Shoot him and he knows you are there and runs. He never
fights. Killed, he always opens the portal to The Forgotten (black and white, its magic swirl
pulling inward) for 90 seconds, and he does not come back to that realm.

## The Forgotten (8.5)

A dark, depressing, wet place under an overcast sky, not pitch dark: grey light, thin grey
fog, colours washed out (`saturation` 0.45), mud floors, puddles with reeds, old stone tiles
showing through, rusted iron cages and a broken cart (FineScenery "forgotten"). There are no
walls of rock: six large rooms are walled in by dead forest, a ring of bare trees with grey
moss hanging from them round every room and dead roots in the forest's edge.

The far room holds a large wooden square on posts; every other room a small wooden plate.

- One **monument** (an obelisk, the Dune Monolith's model in ink) stands on a plate. It has no
  shots: you only have to break it.
- Broken, a ring of light runs out from it and long black grass shoots up behind the ring
  (`ForgottenBloom`), and a **boss** comes to the wooden square.
- When the boss falls, the next monument rises in a room that has not had one (never the same
  room twice; the order comes from the run's seed).
- After the boss of the last room, the way out opens on the square.

There are four rounds. The rooms in between have their keepers: lost souls, creepers, wights,
mourners and lantern keepers in black and white, with dark shots and white edges.

**Bosses**, one rolled per monument, all black, with dark magic that has white in it
(`scripts/enemies/bosses/forgotten_boss.gd`). There is no intro camera
(`BossDef.no_intro_camera`):

| Boss | Model | Health | Fights with | Set chance |
| --- | --- | ---: | --- | --- |
| Grief | Elegy's | 58,000 | rings of ink, drifting white wisps, grey mourners in the second stage | 0.55 |
| The Mire King | Jarl Hrimvald's | 62,000 | heavy spreads, mud pools, charges in the last stage | 0.55 |
| The Unwept (25% of rolls) | the Choirless Seraph's | 78,000 | everything faster and denser: spiralling quills, eclipse orbs | 0.85 |

All three can drop the black **Forgotten** Divine set (`DungeonDivineSets`): The Last Toll (bow),
Grey Lantern Wand, Mire Pike (trident), Mantle of the Forgotten (cloak), Mourning Robe, The Eye
Nobody Missed (eye) and Grey Hour (spell). They also drop boss essences and sometimes a Hoard Key.

## Files

`scripts/enemies/forgotten_enemies.gd`, `scripts/enemies/bosses/forgotten_boss.gd`,
`scripts/dungeons/forgotten_world.gd`, `scripts/dungeons/forgotten_bloom.gd`,
`scripts/world/surface/ferryman_site.gd`; the ink look in `shaders/voxel_model.gdshader`
(`ink`, `CreatureModel.set_ink`); the definition and theme in `Dungeons`. Icons for the set and
the three boss essences in `items/textures/`. Checks: `tools/raids/check_raids.tscn`.

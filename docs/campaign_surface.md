# Campaign routes on the rebuilt Surface

Updated 2026-12-08 against the existing 4096 m bake. The map is read-only.
See [WORLD.md](WORLD.md) and [campaign authoring](../scripts/campaign/README.md).

The Hidden Power keeps its six map pieces, Morgrave reveal, necklace choice,
Ember Oath, choir choice, bosses, optional encounters and rewards.

| Mission | Route and placement |
| --- | --- |
| The Lily Thief | Gerald's Tavern garden, the highway to Willowmere, its nearby woodland clearing, Maribel and Old Wren in Willowmere, the goblin camp in the clearing west of Maplewick, then the Goblin King's burrow portal in the gravel yard outside the southern Rootwell mouth. The necklace's forge branch visits the capital Hearthwick. |
| The Frozen Whisper | The northern highway and Fosen beacon lead to Snowbell. Tobias and the home steward remain there; Halvard's cabin and guarded ice-shrine chest use clear northern foothill and tundra ground. The key opens the actual Crown of the Rime. This chapter's northern summit anchor is distinct from the Mother Mount. |
| The Sunken Court | Sunveil via the southwestern highway and Sunreach beacon. Raiders are outside the town perimeter; the Court portal is on open ground northeast of the beacon. The Vizier still guards the key to the Regent's Court of the Sun. |
| The Ember Oath | Doom's highway and beacon lead to Kael, the braziers and cultists on the entrance side of the Cinder Bastion. Its actual rotated gate determines that side. The Depths, optional Encore, key, Vharok and oath choice retain their order. Kael sends the party west through Kettlecove toward Bluelay. |
| The Drowned Choir | Kettlecove, the Bluelay beacon road, then south to the Azure Crucible. Mirela, Oskar, the helmet, bells and encounters use dry ground on the fortress's entrance side. Grotto, pearl, Spire, Crucible key and Blue Dragon retain their order. |
| The Hollow Hour | The highway through Elderglen and Deep Dark beacon leads toward Wick, the whispering stones and Hollow Throne approach. The key chest is outside the actual gate. The completed map returns to the Stranger in Hearthwick's capital plaza. |
| The Hollow Castle | Follow Aurelian's wards through Rootstep, Highbough, Lumenrise and Petalfall using the stone flights and village spurs. Continue to the Mother Tree and meet Aurelian on the apron outside the Mother's Sanctum. His completed conversation opens the crowned gate beside him. Return through the castle exit to the same summit gate and hand over Morgrave's heart there. |

The finale's placements derive from `mother_tree.temple`, including WorldPlan
moves, with a small search constrained to the summit height. Current positions
are approximately Aurelian `(-62.1, 203.25, -44.8)` and gate
`(-66.7, 203.0, -35.6)`, in Godot X/Y/Z metres. Placement rejects the baked tree
capsules, the Sanctum footprint, water, cliffs, planned props and other obstacles.
The full gate footprint is checked separately. No encounter uses an old fixed
world coordinate or a town offset that would clamp it into the plaza.

The launchworks also reject actual house and barn footprints beyond town feature
radii, so Orin's Surface prologue does not overlap the rebuilt capital's farms.
The later Reach missions keep their existing planet locations.

The finale revision migrates unfinished numeric saves by step id. A save awaiting
Aurelian resumes at Rootstep; saves already in the castle or carrying the heart
keep that progress. Completed tales and stars are retained.

Campaign world saves now carry the Surface layout version. Old gate, pack and
fog coordinates are kept in an archive rather than applied to the rebuilt map.
Death-based loot and dungeon-return checkpoints recover at their mission's new
authored site without resetting the objective.

Verification commands are in the campaign README. They cover quest authority,
save migration, actual NPCs and markers, quest-pack spawn counts, campaign and
film anchors, and an on-foot route up the baked road and stone-flight network.
The balance fixture distinguishes the existing heavier lobbed bombs from normal
80-point god projectiles; this work does not change enemy combat tuning.
`tools/check_reach_campaigns.tscn` runs the existing Reach contracts after the
project autoloads have initialized, avoiding the standalone scripts' circular
autoload compilation. Their private-world expectations match the current Reach.

A live playthrough still needs to check camera framing beneath the Mother Tree,
the visual gate reveal after Aurelian's conversation, the complete village climb,
quest trails while terrain streams, and a party's castle entry, return and heart
handover. No window or game server is required by the headless checks.

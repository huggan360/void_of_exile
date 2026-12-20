# Cutscenes

A film is a plain dictionary. All of them live in `films/*.gd` (one `const FILMS`
per file, listed in `Cutscenes.SOURCES`). The server sends only a film's id;
every client looks it up in `Cutscenes`, builds a `FilmSet` for it in its own
world and plays it with `CampaignCinematic`.

- **Opening a tale:** give the campaign `intro = "<film id>"` (Campaigns.LIST).
  Each tale's opening plays once, when it starts fresh.
- **After a step:** give the step `cutscene = "<film id>"`.
- **To watch one:** `godot --path . -- --watch-cutscene=<film id>`. Every film
  gets a viewer automatically; Desktop launchers are in
  `~/Desktop/Cutscene Watchers/` (see `tools/cutscene_watch/`).

## A film

| key | what |
|---|---|
| `title` | its name |
| `world` | where it is shot: `"tavern"` (the party's own Tavern), `"surface"`, `"space"`, `"castle"` or `"any"`. A client keeps the film until its player is in such a world, then plays it. |
| `campaign` | the tale it opens: a chapter card comes first ("Chapter Three", then the title over the pack's name) |
| `loading` | `{title, subtitle}`: a title card for films that open no tale |
| `look` | the film's look (below) |
| `stage`, `stage_offset`, `stage_lights` | a scene loaded far from the world for its shots (the Hollow Castle) |
| `show_map` | hold up the six map pieces first |
| `fireworks` | fireworks over `village` shots |
| `astral_station` | (viewer hint) the Surface with Orin's launch station |
| `fov` | the film's field of view (default 55) |
| `music` | a GameAudio music event played once from the start, in place of the world's music (`music.intro` for the realm history) |
| `shots`, `actors` | below |

## A shot

Every picture fades up from black only when its place has streamed in (Surface
chunks and voxel terrain meshed, a moment for Space to build round the camera),
so a cut never shows an empty world. Captions are timed against the shot; a
shot is stretched when its last caption needs longer to be read.

Where the camera stands (one of):

| form | meaning |
|---|---|
| `place = <anchor>`, `from`, `to`, `look`, `look_to` | the Surface: any `Campaigns.resolve` anchor (`{village}`, `{stronghold = biome}`, `{summit}`, `{cabin}`, `{glade}`, `{beacon}`, `{rootwell = 0}`, `{mother = "aurelian"}`, `{astral = "rocket"}`). Offsets are metres from it, heights above its ground; `turn` rotates them (degrees). Stronghold anchors with `approach = true` rotate their anchor offset toward the actual gate. |
| `space = {at, planet, place, from, to, look, look_to}` | the Reach: `at` = `orbit` (the planet's centre), `town` (+`spot`), `dock`, `pad`, `fort`, `place` (a `SpaceLayout.PLACES` name in `place`), `nexus` or `diner` |
| `stage_at = {from, to, look}` | offsets on the stage |
| `from_marker`, `to_marker`, `look_marker` | the stage scene's Marker3D names |
| `village = "Hearthwick"` | a ready-made slow glide down to a town |
| `from`, `to`, `look_from`, `look_to` | world positions (the Tavern films) |
| `title`, `subtitle` (no camera) | words on black between pictures; the next picture streams in behind them |

The camera glides from `from` to `to` looking from `look` to `look_to`, and never
dips into the ground or a planet. Also on a shot:

- `duration` (seconds), `cards = [{text, at, hold}]` (TextMarkup: `[npc]`, `[place]`,
  `[enemy]`, `[b]`, `[i]`)
- `focus`: where the lens is sharp (same space as `look`; default the look point).
  Nearer and farther things go soft, if the player's Graphics setting allows depth of field.
- `fov`, `fov_to`; `sound` (a GameAudio event at the start); `cut = true`
  (a hard cut from the previous shot, for the same place)
- `grade` (this shot's look) and `grade_to` (blends to it over the shot)

## Look

`{vignette, grain, mono, old, warmth, contrast}` (shaders/film_look.gdshader),
drawn over the world only, never over the captions. `mono` 1 = black and
white; `old` 1 = a worn reel on an old television (flicker, scan lines,
dust, scratches, a rounded tube). Every film gets a light vignette and grain
by default. `realm_history.gd` shows a film turning from an old reel to colour.

## Actors

`{model, yaw, scale, walk = [radius, speed] | march = Vector3, variant, pose}` placed with
`stage = Vector3`, `space = {..., at_local}` or `place = <anchor>` (+`at`, on the
ground). `shots = [indexes]` shows an actor only in those shots (a hard cut
can swap who sits on a throne). `pose` is a boss pose ("sit").

`shadow = {size, light, toward}` with `march`, `seconds`, `delay`: something
enormous that never comes into frame. Only its shadow does, thrown by a cold
light behind it, and it starts walking when its first shot begins.

## Acting (2026-12-20)

Films can be acted scenes rather than captions over places: people who walk to marks,
turn, look at each other, gesture in big toy-figure poses (bending at the waist, twisting,
whole-arm swings) and talk, with cameras framed on them. `scene_films.gd` and the opening
of The Lily Thief are written this way; `Cutscenes.arrival` and `Cutscenes.stronghold_entry`
are made on the server for one place and sent whole.

**`cast`** (FilmActor, `scripts/cinematic/film_actor.gd`):

| key | what |
|---|---|
| `id`, `name` | who they are in beats and lines; the name shown over their lines |
| `model` / `hero` | a creature or NPC model, or a player class (`hero = "wizard"`, with `weapon`, `armor`) |
| `party = true` | every party member as themselves (class and gear from `party_members`, which the server adds), ids `p1`..`p4`, `lead` = p1, `party` = all of them, in a loose file (`spacing`) |
| `place` / `pos` / `stage`, `turn`, `at`, `yaw` | where they stand: the frame their marks are measured in, the offset in it and their turn. Local -Z is "forward" |
| `keep_height` | no ground following (decks, the Rootwell under the mountain) |
| `stands_in` | hides the story NPC standing there while the film plays |
| `shots` | only in these shots |

**`beats`** on a shot, at seconds into it: `{at, who, do, ...}` with `do` = `walk` (`to`, a mark
in the actor's frame; `run`, `speed`), `face` (`to` or `toward` someone), `look` (`toward` or
`point`; `look` alone looks ahead again), `gesture` (`name`, `time`): wave, point, shrug, bow,
nod, shake, look_around, crouch, hands_up, cheer, think, give, fist, beckon, aim, startle,
rub_chin, sweep), `talk`, `hop`, `hide`, `show`. `who = "party"` gives every party actor the
beat (marks keep their place in the file).

**`lines`** on a shot: `{at, who, text, mood}`. The speaker's name over the words at the bottom,
written out with their gibberish voice (DialogueVoice, `mood` or guessed from the words); the
speaker talks with their hands meanwhile. A shot stretches until its lines can be read.

**`frame`** on a shot, instead of from/to: the lens follows the actors live. `{kind, on, with,
side (1 / -1), dist, height}` with `kind` = `wide` (the group), `close` (a face), `two` (two people
side on), `over` (over `on`'s shoulder toward `with`), `low` (an action angle from the ground),
`track` (beside and behind someone walking), `orbit` (`turn` degrees round the group over the
shot, from `from_angle`), `push` (from far to close).

**`fit_music`** (with `music`): every shot stretches or shrinks so the last one ends exactly
when the score does, whatever streaming took (What the Realm Remembers = its 124 s).

**Party films.** `CampaignServer.film_party(members, film, realm, at)` sends one film to the
whole party at once with everyone's look; when a member's film ends (`film_done`) they stand at
`at` (a small fan round it). This is the only way the tales move people now: arriving together
before a fight, a shared conversation or a vote (`Cutscenes.arrival`, which replaced the old
pulls), a step's `cutscene` with `spawn` (an anchor where the tale goes on), and unlocking a
fortress gate (`Cutscenes.stronghold_entry`: the party walks in under the gate and looks round
the yard). Tale openings are party films too, so the whole party is cast in them.

Checks: `godot --headless --path . res://tools/cinematic/check_acting.tscn`.

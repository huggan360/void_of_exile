Realm streaming and remote movement
==================================

IslandWorld now schedules obstacle generation in 8 by 8 tiles, individual
houses, trees and NPCs, and separate decor generation and mesh groups. It
checks a 2 ms main thread budget between operations. Decorations still share
one MultiMesh per prefab/biome group within a chunk. Initial realm entry can
finish the queue synchronously behind the existing transition.

Distant chunks retire one per streaming update, including their enemy sites
and obstacle references. Unfinished work is cancelled when its chunk retires.
Clients retain the existing extra chunk of hysteresis to prevent border
thrashing. Servers rebuild their desired set only when occupied chunk centers
change and prioritize chunks nearest to any player.

The voxel engine's main thread budget is 4 ms. Completed worker results use
at most half of it; mesh and collision installation uses the remaining time.
Previously the result stage could use twice the configured budget and then
mesh installation another full budget (12 ms at a 4 ms setting). The clock
is now checked after every result rather than every eight results.
VoxelViewer continues to bound terrain residency by view distance.
Navigation caches have fixed limits: 16,384 columns and 128 obstacle-box
chunks. Column eviction uses a circular insertion-order queue. Box geometry
and its spatial index are evicted together. Immutable shared prefab meshes
remain cached to avoid repeatedly loading and meshing the same assets.

Remote players retain the existing 120 ms snapshot delay. Short snapshot gaps
use measured velocity, capped at 20 metres per second, eased to zero over
100 ms. This adds at most one metre after the last authoritative position;
long outages hold there and stop walking animation. Prediction is disabled
across teleports, frozen states, and snapshot intervals above 250 ms. Late
snapshots are ignored. Frame-rate independent position/facing smoothing
softens resumed updates, while corrections of six metres or more snap.
These changes do not predict the local player's combat or change authority.

Validation
----------
Run from the project directory:

    /home/hugo/Godot/godot.sh --headless --path . tools/test_streaming_smoothing.tscn
    /home/hugo/Godot/godot.sh --headless --path . tools/test_town_npc_placement.tscn
    /home/hugo/Godot/godot.sh --headless --path . tools/test_quest_guide.tscn
    /home/hugo/Godot/godot.sh --headless --path . tools/test_quest_realm_navigation.tscn

Budgets are cooperative: a single asset load, mesh creation, physics update,
or GPU upload can exceed them. Headless timing covers CPU scheduling only.
For graphics validation, travel through towns and multiple biomes while
watching Godot's frame-time profiler; repeat the route after assets are warm.
Check that terrain keeps ahead of the player, memory stabilizes after leaving
an area, remote players stop during sustained packet loss, and large
teleports do not slide through intervening geometry. The two existing quest
scenes currently report resource/RID cleanup warnings on headless exit.

Surface frame pacing (2026-12-10)
--------------------------------
The Surface generator already runs in native C++. A GPU walking trace showed
VoxelEngineUpdater taking 11-13 ms on long frames, while GPU work averaged
about 7.5 ms. Pausing voxel streaming reduced the long frames substantially.
The shared engine budget fixes that result/installation overrun without
changing terrain generation or the collision priority added on December 9.

Near trees now gather sites and trunk collision in 8 m areas, then upload one
species at a time. Species still share one set of draw batches per whole
chunk: splitting work does not multiply the mesh draw calls. FarForest fills
instance buffers on workers even for a newly encountered species and uploads
species under a cooperative 1 ms budget, instead of uploading a whole tile.
Forest batch visibility is swept 64 batches per frame instead of checking
every batch on the same half-second frame.

First arrival renders the 115 project spatial shaders on representative mesh
and MultiMesh instances in an offscreen viewport behind the loading screen.
The material resources remain alive for the session; subsequent arrivals only
wait for arriving pipelines to settle. Headless servers skip warmup. This
covers common spatial shader variants, not every possible particle, mesh
format, graphics setting or third-party effect variant. Shader resources
alone do not warm draw pipelines: see Godot's pipeline compilation guide:
https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html

The shoulder camera reach increases from 4.6 m to 5.5 m. Tavern volumetric
haze drops from 0.0012 to 0.0002; the separate sunlight haze is reduced by
roughly 73-75% at each quality level. Outdoor atmospheric fog is reduced by 60%
and horizon ranges retain more colour. Rootwell lighting now has an explicit
retain_day_sky flag: cave lighting stays dark while the outdoor sky continues
using the Surface palette and clock, instead of switching to a night sky.

Additional checks:

    /home/hugo/Godot/godot.sh --headless --path . tools/test_tree_streaming.tscn
    /home/hugo/Godot/godot.sh --path . tools/test_render_arrival.tscn
    /home/hugo/Godot/godot.sh --headless --path . tools/probe/surface_movement.tscn -- --assert
    /home/hugo/Godot/godot.sh --headless --path . tools/probe/collision_lag_probe.tscn -- --speeds=24,30 --seconds=10

The tree check compares exact sites and draw batch counts. Arrival checks
cover cave entry at noon, the clock advancing underground, local cave light,
Tavern haze and warmup completion. The movement probe passed its slope,
stair, headroom and wall checks. With the shared budget split equally,
collision remained under the feet in every sampled tick at both 24 m/s and
30 m/s; minimum solid lead was 4 m and 0 m respectively. These are short
stress routes, not a guarantee for every biome or machine. Existing isolated
probe teardown can report resource/RID cleanup warnings.

Measured GPU route on this machine (RTX 5060, High, 1600 x 900): before,
12 frames exceeded 25 ms in the eight-second walking sample (p99 26.0 ms,
worst 34.3 ms). After the shared budget and forest changes, one exceeded
25 ms (p99 18.3 ms, worst 28.6 ms). That remaining frame had NPC/player
physics work and no pending voxel tasks. These runs are indicative rather
than controlled benchmarks: the shared day/night clock and background work
can vary. Logs are retained under /home/hugo/tmp/void-smooth-before and
/home/hugo/tmp/void-smooth-verify-gpu.log.

Town walkers (2026-12-10)
-------------------------
Visible TownNPC bodies now move every physics tick and interpolate their
visuals at the display rate. The former three-tick distance batching and
one-frame pause at each path point are removed. Acceleration, arrival braking
and walk cycles follow actual displacement; standing shopkeepers skip ground
rays and sliding once settled. Threat scans are staggered and share spatial
buckets instead of scanning every creature for each person.

TownNavigation includes native natural-tree sites and generated Tavern market
footprints. Authored stations resolve to nearby open cells connected to the
plaza when new obstacles cover them. Paths simplify only across segments with
body clearance. Residents choose shorter local errands, prefer street goals,
pause between trips, steer round nearby people and replan around temporary
obstructions rather than repeatedly running into the same prop. Only terrain
can be stepped up, with landing/headroom checks; counters cannot be climbed.
Story actor authority and conversation facing remain separate.

`tools/test_town_npc_motion.tscn` checks a real obstacle detour, uninterrupted
walking beyond the previous distance threshold, dialogue facing and spatial
threat lookup. `tools/test_town_npc_placement.tscn` checks the current 135
residents (752 placement/reachability/collision checks), using each settlement's
planned steward count, including hamlets without a steward.

Streaming pass (2026-12-11)
---------------------------
Ideas taken from Minecraft's performance mods (Sodium: never build or draw
what has nothing in it; Lithium: skip work whose result is known; Paper: keep
the server's main thread free of chunk work) and from voxel engines generally:

- Terrain collision shapes are built on the meshing workers, Jolt's BVH
  included (engine/patches/voxel_threaded_collision.patch,
  godot_jolt_threaded_shape_build.patch). The main thread only attaches them.
  Servers gain the most: they build collision round every moving player.
- All-air and all-rock blocks skip the task queues, and all-one-value mesh
  blocks skip meshing (voxel_uniform_blocks.patch).
- The castle's terrain is C++ (CastleVoxelGenerator).
- Far forest impostor materials (atlas decode, mipmaps, texture upload) are
  made on the tile's worker; a new species stalled a frame by up to ~75 ms.
- The minimap's contact discovery does its biome and fog lookups twice a
  second for nearby creatures only, not for every loaded creature every frame.
- The first falling leaves (a particle process shader) are drawn during the
  arrival warmup.

Probes (headless, debug build):

    godot --headless --path . res://tools/probe/collision_lag_probe.tscn -- --speeds=18,24,30 --seconds=10
    godot --headless --path . res://tools/probe/castle_stream_probe.tscn -- --speed=16 [--gd]
    godot --headless --path . res://tools/probe/stream_hitch_probe.tscn -- --seconds=25
    godot --headless --path . res://tools/probe/realm_open_probe.tscn

Before -> after: collision ahead at 18 m/s 0.5 m -> 40 m, at 30 m/s ground
missing 71% -> 0% of ticks (generation queue ~34k -> 0); castle first area
4.5 s -> 0.9 s; walking p99 107 ms -> 27 ms, worst 214 -> 43 ms, frames with
3+ physics steps 154 -> 0 (the "before" ran beside an engine build).
Opening a second Surface realm still holds the server's main thread ~0.65 s
(debug); the first one is built at server start.

Depth of field and haze (same day): depth of field was off in every
free-look view (over the shoulder, first person, shoulder zones), so most play
had none; those views now focus on what the crosshair is on (far blur only)
and the overhead blur is stronger (0.028 -> 0.06). The sun haze is back near
its old strength (0.002-0.0035 -> 0.0055-0.009 per quality), shafts 0.45 ->
0.55, biome volumetric fog keeps 40% instead of 20% (plain fog stays at 20%),
the Tavern's haze 0.0002 -> 0.0008.

Effect warmup (2026-12-11)
--------------------------
PipelineWarmup (scripts/effects/pipeline_warmup.gd) now compiles, in a hidden
32 x 32 viewport with a shadowed sun and lamp: every spatial and particle shader
in the project (not only res://shaders: the Binbun packs, props, creatures),
the falling leaves, and every combat effect via EffectWarmup
(scripts/effects/effect_warmup.gd): fire in all palettes, fireballs,
explosions, space warps, hazards, ripples, every spell's cast/hit/ring/shield,
healing, summoning, the beam, orbs, every weapon's projectile, every distinct
enemy and boss bullet (themed bosses, thrown bombs), special gear auras,
status auras, level-up, damage numbers and the Binbun scenes the game uses.
Materials are kept for the session (generated shaders die with their last
material). About 1,270 pipeline compilations move out of play.

It costs ~49 s on a cold cache and ~13 s warm (RTX 5060, with vsync; it now
turns vsync off between its frames). It runs at launch: the logo fades in,
a loading bar under it counts "Shaders N of total", the bar fades out and
only then does the logo move into the menu (scripts/ui/launch_intro.gd).
Effect sounds stay silent meanwhile (GameAudio.effects_muted). Paths that
skip the menu warm on arrival instead (user://shader_warmup.cfg decides
whether an arrival waits for a run already under way).
Checks: tools/test_effect_warmup.tscn (headless: code paths; with a display:
the real warmup, timed).

Smooth camera and character (2026-12-13)
----------------------------------------
Walking felt uneven (faster, slower) every second or two. Two causes, apart
from terrain streaming:

- The free-look camera (over the shoulder, first person) was placed only in
  physics ticks, so it turned in 60 Hz steps: on a frame without a tick it
  stood still, the next it turned twice as far. It is now placed every drawn
  frame (GroundView.place_camera) from the body's in-between position and the
  latest mouse turn. The model's facing blends between its last two ticks and
  the walk animation (stride, bounce, sway) advances every drawn frame. Space
  and its traversals keep their own steps. After an obstruction pulled the
  shoulder camera in, it eases back out (ShoulderCameraSmoothing.constrain_eased)
  instead of snapping.
- physics/common/physics_jitter_fix is 0, as Godot advises when drawing
  between ticks: at 0.5 a model step still changed speed by up to ~80% from
  one frame to the next.

`tools/probe/smooth_camera_probe.tscn -- --fps=144 --view=shoulder` walks and
turns at a steady rate and reports how evenly the camera's turn, the camera
and model's travel and the stride advance per frame. Headless, before -> after:
at 144 fps the camera turn stood still in 283 of 734 frames and changed by
more than 25% in 564; now 0 and 0. The stride: 547 -> 0. At 60 fps 84 -> 0.

Physics scripts: tools/probe/physics_scripts_probe.tscn times _physics_process
by script. Near a town the slow ticks were town_npc.gd ~6 ms (14 residents)
and player.gd ~3 ms; the Jolt step itself stays under ~2.5 ms. Nearly all of
it is move_and_slide against the 0.25 m voxel terrain (FrameTrace npc/slide,
player/slide): ~0.30 ms per NPC call, ~0.57 ms per player tick. With
physics/jolt_physics_3d/motion_queries/use_enhanced_internal_edge_removal off
(motion queries only; simulation and ray/shape queries keep it) they are
~0.15 and ~0.31 ms. surface_movement --assert is identical (0 failures, same
stalls and visual jerk) and walk_probe's numbers stay within their run-to-run
noise. walk_frame_probe (25 s, this laptop, headless): frames over 25 ms
23 -> 8, p99 28.3 -> 22.4 ms, physics p99 12.2 -> 7.3 ms.

Still open: one frame ~2.4 s into the probe's walk spends ~14 ms in the
deferred mesh view queue although its budget is 3 ms (a single costly view or
unview, or an unbudgeted flush; not yet known), and frames with slow
non-terrain processing (~10 ms) near towns.

GPU load and uploads (2026-12-14)
---------------------------------
Measured on this laptop's Intel Iris Xe (1600 x 900, Medium) with
tools/probe/gpu_cost_probe.tscn (each phase hides one thing; `--triangles`
counts what each part of the world holds). The frame was ~75 ms of GPU and
5.8 M triangles. The far forest alone was 3.1 M of them: a 256 m tile's 3D
trees were one batch, kept visible while the tile's centre was within 240 m
of the 128-320 m band, so every tree went through the vertex shader to be
dropped there. Now the 3D trees come in 64 m cells whose batches exist only
while the cell overlaps the band (FarForest._update_near; exact rectangle
distances, made within the GPU upload budget). Forest: 3.1 M -> 0.34 M
triangles, 18 -> ~2 ms; whole frame 5.8 -> 3.0 M triangles, 75 -> 60 ms.

Terrain faces merge (engine/patches/voxel_greedy_merge.patch): 0.465 M ->
0.055 M triangles, 9.0 -> 4.1 ms, same image (cinematic_shot before and
after). Remaining big costs here: chunk content (houses, props, trees,
plants ~1.9 M triangles with shadows, ~23 ms), shadows (~10 ms) and per-pixel
effects. Low preset: ~43 ms.

Meshes and textures for the GPU are no longer made on worker threads: Godot
only queues such an upload and runs it on the main thread at its next
RenderingServer call, outside every budget. Workers prepare (PreparedMesh,
decoded images); the main thread uploads within one budget per frame
(GpuUploads: middle terrain tiles, river and lake chunks, impostor textures,
forest cells). MultiMeshes get custom AABBs from bounds the workers worked out
(else Godot visits every instance on the main thread, ~0.25 ms per batch).

Headless probes never draw, so the renderer's per-frame update of changed
instances never runs and the first instance freed pays for seconds of them
(~10 ms once, ~2.4 s into walk_frame_probe's walk). That frame is an artifact.

Overhead frame on Iris Xe (2026-12-14/15)
-----------------------------------------
tools/probe/scene_cost_probe.tscn stands still with the overhead camera (Tavern by
default, --world=realm for the Surface spawn) and switches one feature or kind of
object off per phase (1080p, Medium: FSR 85%). The overhead view only shows about
42 x 26 m of ground, so per-pixel effects and dense small geometry matter more
than draw distance.
- Depth of field at full size was ~10 ms in both places (12 samples cost the same
  as 24: the full-size passes are the cost). Medium now uses Fast (half size,
  ~2 ms). Tavern GPU 30 -> 21 ms.
- Ground cover was ~11 of ~42 ms on the Surface: tiny boxes drawn two-sided with
  discards, unshared vertices, a 24-pusher loop per vertex. One-sided, indexed,
  loop breaks at the last pusher: ~1.5-2 ms. Surface GPU ~41.5 -> ~33 ms.
- Left at Medium: SDFGI low ~6 ms, shadows ~8-10 ms (casters, two cascades),
  render scale 67% would save ~10 ms; lights, particles, NPCs, meshes ~1 ms each.
- CPU: physics 10-12 ms a drawn frame at 25 fps (60 ticks/s: town_npc 1.2 ms and
  player 1.2 ms a tick near a town, plus the Jolt step).
- Lamp shadows and the sun's four cascades are High only now; streaming budgets
  scale with the frame time (FrameBudget, voxel_runtime_budget.patch).

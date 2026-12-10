# Portal travel

All destinations use `Transition.fade_in()` and `Transition.reveal()`. Departure
fades directly to the loading screen in 0.18 seconds. Once the world's terrain
and presentation are ready, arrival fades back in 0.3 seconds. HUD visibility
and player input remain controlled by Main throughout travel.

The breakup, world capture, fragment meshing and reconstruction code and their
shaders have been removed. Travel never alters the camera or its visibility mask.
Small ship boarding moves keep their separate plain black fade.

The loading screen has an authored Mother Mount landscape, destination title,
monotonic measured progress and a square four-pixel bottom-edge bar. The existing
six-pose bow, wand and trident loops remain. Progress resets for each journey.
Startup uses the title landscape with a short logo reveal into the top left.

## Loading work

`WorldLoader` uses threaded resource loading and one preparation worker for
terrain plans, navigation, scenery plans, creature/prop mesh resources and fog
maps. Only the main thread instantiates scenes and publishes rendering nodes.
The old world stops processing while detached replacement data is prepared.

Ground dressing and Chambers dressing publish in queued steps. Realm streaming
uses its bounded build queue instead of forcing every nearby chunk into one
frame. Old trees detach immediately and free incrementally. The main loop can
therefore keep presenting the portal while expensive CPU preparation runs.
Publishing still requires the main thread; first-use driver shader compilation
or an unusually expensive individual publication step can cause a brief hitch.

Thread ownership follows Godot's [thread-safe API guidance](https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html).

## Short smoke check

`tools/test_portal_transition.tscn` checks worker responsiveness, both fade
boundaries, progress monotonicity, camera preservation and clearing an earlier
ship-move blackout. `-- --prepare-worlds` also checks every destination type.
With a renderer it writes the loading screen to `/tmp/void_portal_loader.png`.
The fixture uses isolated world records and does not change account data.

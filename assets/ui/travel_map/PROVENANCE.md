# Travel map artwork provenance

Generated on 2026-12-18 with the built-in image generation tool. Four separate generation calls produced the four final images. All seven supplied references were inspected with the image viewer before generation. They supplied visual direction for the prompts; the tool calls generated new scenes without image-edit inputs.

All original PNGs are 1536x1024, landscape 3:2, and are retained in `/home/hugo/tmp/travel_art_src/`. The background JPEG is 1920x1080; the three place JPEGs are 1200x800. ImageMagick resized and center cropped the images, stripped metadata, and encoded JPEG quality 88. No game code, scenes, shaders or import files were edited.

## Sources and visual references

- `assets/ui/tactical/mother_tree_title.png`
- `assets/ui/tactical/mother_tree_loading.png`
- `assets/ui/chronicler/packs/hidden_power.jpg`
- `/home/hugo/Desktop/World Concept Shots/Mother Tree - concept viewpoint.png`
- `/home/hugo/tmp/travel_art_src/ref_tavern_ingame.png`
- `/home/hugo/tmp/travel_art_src/ref_valley_ingame.png`
- `/home/hugo/tmp/travel_art_src/ref_world_layout.png`

The approved title/loading images and Hidden Power supplied the cinematic voxel style. The Mother Tree viewpoint supplied in-game terrain and foliage construction. Tavern and Valley gameplay screenshots supplied settlement details; their HUD elements were excluded. The world layout supplied mainland biome positions and the two eastern islands.

## Conversion commands

```sh
magick /home/hugo/tmp/travel_art_src/background.png -resize 1920x1080^ -gravity center -extent 1920x1080 -strip -quality 88 assets/ui/travel_map/background.jpg
magick /home/hugo/tmp/travel_art_src/realm_1.png -resize 1200x800^ -gravity center -extent 1200x800 -strip -quality 88 assets/ui/travel_map/places/realm_1.jpg
magick /home/hugo/tmp/travel_art_src/hall.png -resize 1200x800^ -gravity center -extent 1200x800 -strip -quality 88 assets/ui/travel_map/places/hall.jpg
magick /home/hugo/tmp/travel_art_src/fellowship_valley.png -resize 1200x800^ -gravity center -extent 1200x800 -strip -quality 88 assets/ui/travel_map/places/fellowship_valley.jpg
```

## World background

File: `background.jpg`

PNG source: `/home/hugo/tmp/travel_art_src/background.png`

Original generated artifact: `/home/hugo/.codex/generated_images/01a289ce-5483-77a3-a9e6-42836c8e81dd/exec-30820ca2-344d-41e0-9487-93142194e77b.png`

Prompt used:

```text
Use case: stylized-concept.
Asset type: finished travel-map artwork for the voxel fantasy game Void of Exile.
Output: exactly one image, landscape 3:2, 1536x1024 pixels.
Art direction: match the approved Mother Tree title and loading key art and Hidden Power story art inspected in this conversation, with the distinctive construction of the real in-game references. Polished cinematic game key art with atmospheric depth, beautiful physically lit materials, soft volumetric light, rich but restrained color. Clearly cuboid voxel construction throughout: stepped block terrain, cubic leaf clusters on block trunks, squared timber, stone masonry blocks and small block-built houses. Dense foliage can form rounded overall crowns but every leaf cluster is visibly cubic. Daylight or golden hour, inviting and luminous, never gloomy. Spacious scenic illustration, readable large silhouettes at card size.
Constraints: no text, letters, numbers, logos, UI, borders, frames or watermark anywhere. No close-up faces; any people must be tiny distant figures. Avoid smooth generic fantasy terrain or foliage, flat pixel art, toy tabletop diorama, overly saturated colors and clutter. Do not copy any HUD from the gameplay references.

Scene: the whole world seen from high above at an oblique angle from the clouds, like a beautifully painted travel map rendered as a living voxel world in a sunlit sea. Use the inspected world-layout reference for geographic relationships: the large Surface continent occupies the middle and left; concentric terraced green Mother Mount rises at its heart beneath an enormous luminous violet Mother Tree with a pale golden branching trunk. Snowy white peaks and pale violet crystal mountains lie in the north (upper part); dark volcanic land and small smoking volcanoes on the east edge (right); golden desert in the south; a frozen blue-white western coast. Many winding rivers connect the green forests and biome regions and reach the sea. Off the east coast on the right, two clearly separate small islands: the upper island is a round green Tavern town with colorful roofs, a tiny central fountain plaza and a large warm tavern; the lower island is a green Fellowship Valley enclosed by snowy block mountains, with little cottages. The mainland remains much larger than either island. Soft drifting white clouds partially veil coastlines and ocean. Warm daylight, turquoise sea, distant haze.
Composition: a wide coherent oblique aerial world panorama, no parchment or map symbols. North is toward the top, east toward the right. Keep all major landmarks within the central vertical 75 percent so a later centered 16:9 crop preserves them. The LEFT third MUST be calmer and lower in detail, with western coastal haze, pale clouds and subdued ocean/land silhouettes, no main focal point. The BOTTOM fifth MUST be quiet, soft sunlit sea and drifting mist, with no islands, buildings or important landforms there. Focus the detailed continent around the middle and show both small east-coast islands clearly in the middle-right. Balance the actual geographic layout with the required calm overlay space; no drawn panels or UI.
```

## The Surface

File: `places/realm_1.jpg`

PNG source: `/home/hugo/tmp/travel_art_src/realm_1.png`

Original generated artifact: `/home/hugo/.codex/generated_images/01a289ce-5483-77a3-a9e6-42836c8e81dd/exec-e63db9d8-49e3-45e6-a951-a4691cd3a8a8.png`

Prompt used:

```text
Use case: stylized-concept.
Asset type: finished travel-map artwork for the voxel fantasy game Void of Exile.
Output: exactly one image, landscape 3:2, 1536x1024 pixels.
Art direction: match the approved Mother Tree title and loading key art and Hidden Power story art inspected in this conversation, with the distinctive construction of the real in-game references. Polished cinematic game key art with atmospheric depth, beautiful physically lit materials, soft volumetric light, rich but restrained color. Clearly cuboid voxel construction throughout: stepped block terrain, cubic leaf clusters on block trunks, squared timber, stone masonry blocks and small block-built houses. Dense foliage can form rounded overall crowns but every leaf cluster is visibly cubic. Daylight or golden hour, inviting and luminous, never gloomy. Spacious scenic illustration, readable large silhouettes at card size.
Constraints: no text, letters, numbers, logos, UI, borders, frames or watermark anywhere. No close-up faces; any people must be tiny distant figures. Avoid smooth generic fantasy terrain or foliage, flat pixel art, toy tabletop diorama, overly saturated colors and clutter. Do not copy any HUD from the gameplay references.

Scene: The Surface. A vast voxel land under a large sunlit sky. The terraced Mother Mount dominates the middle distance, crowned by the enormous luminous violet Mother Tree, its wide cubic-leaf canopy and pale golden branching trunk clearly silhouetted against the sky. Faithfully echo the inspected real Mother Tree viewpoint and approved key art: many concentric stepped stone-and-grass terraces, colorful cubic forests of green, amber, burgundy and lilac, broad substantial stone stairs climbing toward the tree, rivers and layered waterfalls crossing the terraces. Far snowy block peaks span the northern horizon; a distant smoking volcano on the right horizon hints at danger without darkening the scene. Clear water and beautiful sunlit stone in the foreground, trails leading toward the mountain. A sweeping, inhabited fantasy world with immense scale, adventure and danger beyond the inviting landscape. Warm daylight with soft golden sunbeams and layered atmospheric haze. Wide scenic vista from an elevated foothill, the giant tree and mount fully readable, big sky and distant biomes; no close-up people.
```

## The Tavern

File: `places/hall.jpg`

PNG source: `/home/hugo/tmp/travel_art_src/hall.png`

Original generated artifact: `/home/hugo/.codex/generated_images/01a289ce-5483-77a3-a9e6-42836c8e81dd/exec-c172706e-95bd-4116-8d16-78f17cc843e9.png`

Prompt used:

```text
Use case: stylized-concept.
Asset type: finished travel-map artwork for the voxel fantasy game Void of Exile.
Output: exactly one image, landscape 3:2, 1536x1024 pixels.
Art direction: match the approved Mother Tree title and loading key art and Hidden Power story art inspected in this conversation, with the distinctive construction of the real in-game references. Polished cinematic game key art with atmospheric depth, beautiful physically lit materials, soft volumetric light, rich but restrained color. Clearly cuboid voxel construction throughout: stepped block terrain, cubic leaf clusters on block trunks, squared timber, stone masonry blocks and small block-built houses. Dense foliage can form rounded overall crowns but every leaf cluster is visibly cubic. Daylight or golden hour, inviting and luminous, never gloomy. Spacious scenic illustration, readable large silhouettes at card size.
Constraints: no text, letters, numbers, logos, UI, borders, frames or watermark anywhere. No close-up faces; any people must be tiny distant figures. Avoid smooth generic fantasy terrain or foliage, flat pixel art, toy tabletop diorama, overly saturated colors and clutter. Do not copy any HUD from the gameplay references.

Scene: The Tavern town on its round green island, surrounded by a sandy beach and turquoise sea. Elevated three-quarter panoramic view that shows the settlement and its circular island shape while retaining readable buildings. The big Grand Tavern is a substantial welcoming block-built timber-and-stone building with colorful warm terracotta roof volumes, multiple gables, chimneys and glowing amber windows, visibly larger than surrounding cottages. It faces a central cobbled plaza with a working blue-water fountain, simple benches and lanterns. Small voxel houses with colorful teal, red, blue and ochre stepped roofs stand along connecting paths around the green island. Market stalls with striped cloth awnings flank the plaza. A glowing violet realm gate arch of squared stone stands at the town's edge beside a path; it is a secondary focal point clearly distinct from the fountain. Cubic trees and modest gardens soften the town. Tiny distant residents optional. Cosy and safe in warm late afternoon sunlight; warm lamps visible without turning this into a night scene. Preserve the island town, fountain plaza and path relationships shown in the inspected world-layout and Tavern gameplay references, elevating them into approved cinematic key art. No signs or writing on any buildings or stalls.
```

## Fellowship Valley

File: `places/fellowship_valley.jpg`

PNG source: `/home/hugo/tmp/travel_art_src/fellowship_valley.png`

Original generated artifact: `/home/hugo/.codex/generated_images/01a289ce-5483-77a3-a9e6-42836c8e81dd/exec-06ffdd65-f3c9-443d-8f09-cc7fdfec6bf3.png`

Prompt used:

```text
Use case: stylized-concept.
Asset type: finished travel-map artwork for the voxel fantasy game Void of Exile.
Output: exactly one image, landscape 3:2, 1536x1024 pixels.
Art direction: match the approved Mother Tree title and loading key art and Hidden Power story art inspected in this conversation, with the distinctive construction of the real in-game references. Polished cinematic game key art with atmospheric depth, beautiful physically lit materials, soft volumetric light, rich but restrained color. Clearly cuboid voxel construction throughout: stepped block terrain, cubic leaf clusters on block trunks, squared timber, stone masonry blocks and small block-built houses. Dense foliage can form rounded overall crowns but every leaf cluster is visibly cubic. Daylight or golden hour, inviting and luminous, never gloomy. Spacious scenic illustration, readable large silhouettes at card size.
Constraints: no text, letters, numbers, logos, UI, borders, frames or watermark anywhere. No close-up faces; any people must be tiny distant figures. Avoid smooth generic fantasy terrain or foliage, flat pixel art, toy tabletop diorama, overly saturated colors and clutter. Do not copy any HUD from the gameplay references.

Scene: Fellowship Valley. A peaceful green voxel valley ringed by tall snowy block mountains, seen as a welcoming wide landscape from a gently elevated viewpoint inside the valley. Silverfall is a graceful waterfall descending from stepped stone cliffs in the middle distance into a stream that meanders toward a willow pond. A willow has cubic cascading leaf clusters and squared branches. Winding paths and little timber or stone bridges link cosy voxel cottages with distinct garden plots around a central shared green. Houses use squared timber and stone construction, stepped warm roofs and amber windows; flowers and small vegetable gardens stay neatly on their plots. A small fenced grassy pet yard contains a few tiny block-built pets, recognizable as small dogs or cats at a distance, secondary to the valley landscape. Snowy mountain ring shelters the green basin; home and fellowship, tranquil and lived-in. Soft morning light, fresh grass, pale sky, atmospheric mountain depth. Keep the plot-and-path organization, grassy central area and enclosed valley character of the inspected world-layout and Valley gameplay references, translated into approved polished key art. No faces in close-up, no signs or writing.
```


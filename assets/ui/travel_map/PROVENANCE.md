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

Generated on: 2026-12-19 with the built-in image generation tool.

PNG source: `/home/hugo/tmp/travel_art_src2/fellowship_valley.png`

Original generated artifact: `/home/hugo/.codex/generated_images/01a28fa6-6db8-7f50-9088-431729eb6740/exec-848169de-3840-40c7-a655-2fd25aca98b6.png`

Kept try 2 of 2 generated images. It preserves the approved warm voxel style while showing a low round island, pale sandy beaches, a calm river mouth and distant hazy ranges separated by open sea. The first try retained small stepped cascades; the selected image has no waterfalls or enclosing cliffs.

References inspected with the image viewer before generation:

- `/home/hugo/tmp/travel_art_src2/old_fellowship_valley.png`
- `/home/hugo/tmp/travel_art_src2/sea_east.png`
- `/home/hugo/tmp/travel_art_src2/sea_high.png`
- `/home/hugo/tmp/travel_art_src2/sea_north.png`
- `/home/hugo/tmp/travel_art_src2/sea_south.png`
- `/home/hugo/tmp/travel_art_src2/sea_west.png`
- `assets/ui/tactical/mother_tree_title.png`
- `assets/ui/tactical/mother_tree_loading.png`
- `assets/ui/chronicler/packs/hidden_power.jpg`

The approved old picture supplies the primary art style, lighting, voxel construction and quality. The five island gameplay stills supply the beach, sea, haze and distant ranges; their HUD and character were excluded. The title/loading images and Hidden Power reinforce the original cinematic voxel art direction. The generation tool accepts at most five image inputs, so the old picture, sea_north.png and the three style references were passed directly; all five sea stills were inspected and informed the scene description.

Conversion command for this replacement:

```sh
magick ~/tmp/travel_art_src2/fellowship_valley.png -resize 1200x800^ -gravity center -extent 1200x800 -strip -quality 88 assets/ui/travel_map/places/fellowship_valley.jpg
```

Prompt used:

```text
Use case: stylized-concept.
Asset type: finished travel-map artwork for the voxel fantasy game Void of Exile.
Output: exactly one image, landscape 3:2, 1536x1024 pixels.
Art direction: match the approved Mother Tree title and loading key art and Hidden Power story art inspected in this conversation, with the distinctive construction of the real in-game references. Polished cinematic game key art with atmospheric depth, beautiful physically lit materials, soft volumetric light, rich but restrained color. Clearly cuboid voxel construction throughout: stepped block terrain, cubic leaf clusters on block trunks, squared timber, stone masonry blocks and small block-built houses. Dense foliage can form rounded overall crowns but every leaf cluster is visibly cubic. Daylight or golden hour, inviting and luminous, never gloomy. Spacious scenic illustration, readable large silhouettes at card size.
Constraints: no text, letters, numbers, logos, UI, borders, frames or watermark anywhere. No close-up faces; any people must be tiny distant figures. Avoid smooth generic fantasy terrain or foliage, flat pixel art, toy tabletop diorama, overly saturated colors and clutter. Do not copy any HUD from the gameplay references.

Scene: Fellowship Valley rebuilt as a peaceful round green island surrounded on every side by calm blue sea. Use old_fellowship_valley.png as the primary reference for its exact approved art style, soft warm morning light, voxel construction, material detail, inviting mood and finished quality; change only the geography and raise the viewpoint a little. A gently elevated wide scenic viewpoint reveals the coast curving around the settlement and sea all round, while the cosy cottages and shared central green remain readable in the middle ground rather than becoming a tiny tabletop diorama. Preserve the same green middle: little block-built cottages with squared timber and stone construction, stepped warm roofs and amber windows on distinct flower and vegetable garden plots around a shared grassy central green with a leafy voxel tree. White picket fences surround the plots. Winding paths and little timber or stone bridges link the cottages, gardens, willow pond and a small fenced grassy pet yard containing a few tiny block-built dogs or cats. The willow has cubic cascading leaf clusters and squared branches. A single calm river runs FROM Willow Pond outward through the low green land, crosses a pale sandy beach and joins the sea at a visible river mouth. Its water surface is level, continuous and placid all the way from pond to sea: no stepped water, no weirs, no rapids, no whitewater, no cascades and no waterfalls even in miniature. Upstream of the pond there is green grass and cottages, not a second cascading stream. The flat low island has no elevation change that could support a waterfall. The ground eases gradually down from the green to pale sandy beaches about 140 metres out from the central green; the island is low and gently sloping, with no cliffs, no enclosing rock walls, no Silverfall and no waterfall anywhere. Show beaches and open sea beyond the middle-ground cottages, with the sandy shore also curving around the visible sides of the island so its round island geography is unmistakable. The sea_*.png gameplay references supply the pale beach, calm sea, light haze and remote broken mountain silhouettes only; ignore their HUD and character. Mountains exist ONLY far away across broad uninterrupted open water: broken low-detail pale blue hazy ranges along parts of the horizon, some with a little snow, clearly separated from the island by an extensive visible band of sea. No mountains touch the island, no mountain ring around the green, no land bridge to the horizon. Soft light haze, pale blue sky with soft clouds, calm blue sea meeting a pale blue horizon. The elevated viewpoint is unobstructed, with open water in the immediate foreground rather than an extra foreground cliff or a tree rooted on separate land. Keep the approved original's luminous natural materials, rich restrained greens, flowers, warm cottage roofs and tranquil lived-in feeling. No faces in close-up, no signs or writing.
```


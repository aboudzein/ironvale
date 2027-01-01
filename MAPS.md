# Make an Ironvale map

A battlefield is a single UTF-8 JSON file. The two shipped examples are [Twin Lakes](native/maps/twin-lakes.json), a compact valley, and [Highland Reach](native/maps/highland-reach.json), a 11520 × 7680 region with nine times the area and four suggested HQ sites. Both use the same unit sizes, speeds and weapon ranges.

## Play or import

Try [Foundry Plains](examples/maps/foundry-plains.json) as a ready-to-import map example. Save the JSON file on your device, then choose **N → Import Map**. This 7680 × 5120 plain has three suggested sites, a refinery close to ore and a wide open center.

Choose **New Game** at launch or press **N** during play. Highland Reach is selected on a fresh launch. Use the arrows to change maps. **Next Start** cycles through the numbered HQ sites. You can also click another open location or keep the built-in outpost. Cancel to return to the current game.

1. Copy either example outside the game. Change `id` and `name` before editing the layout.
2. Choose **Import Map** and select the new `.json` file. Ironvale validates it and copies it into `user://maps/<id>.json`. Existing files and map IDs are protected. No editor, download or rebuild is needed.
3. Inspect the preview and deploy. Try every suggested site and the outpost. Check that each enemy approach can reach HQ and a vehicle can get to every supply cache. The game checks routes again when you deploy or build.

On Linux the default map directory is `~/.local/share/ironvale/maps`. On macOS it is `~/Library/Application Support/ironvale/maps`. To distribute an update without breaking existing saves, give the revision a new ID and keep the older file installed. To remove a local map, move its file out of the maps directory.

## Plan for two headquarters

In Skirmish, the red diamond previews the rival HQ for the selected site. Before you select a site, the preview uses the original outpost. Try selecting the marked location yourself. The rival relocates to the farthest viable alternative. The eight wave entrances still belong in the map file so the same map works in Classic and No Rush.

Leave open ground around at least two widely separated starts. The rival needs a clear HQ, refinery, factory and an exit for its vehicles. Ironvale first checks numbered starts, then looks for fallback sites across the interior. It checks that the rival can march to your HQ and that Vanguard can reach the rival base. If both routes cannot be found, try a different start or give the bases more room.

Run `godot --headless --path native --script res://tests/union_base_test.gd -- /absolute/path/to/map.json` to check the outpost and every suggested site on your own map.

## Authoring coordinates

The origin is the upper-left corner. Increasing X moves east and increasing Y moves south. Each point is an array `[x, y]`. Due to the angled camera, 100 horizontal units and 72 vertical units cover the same distance on the ground. Landmarks use the same scale on every map. Rocks and groves use a ground radius. Edges use two explicitly projected radii.

All fields in the table are required. Use empty arrays for optional scenery. A map can contain up to 128 KiB. The loader rejects unknown fields, paths in IDs, linked files, out-of-bounds coordinates and malformed geometry. Map data cannot load scripts or request external assets.

| Field | Format and limits |
| --- | --- |
| `api` | `1`, or `2` for a map with a [sea](#maps-with-a-sea). |
| `id` | 1–40 characters. Start with a lowercase ASCII letter, then use lowercase letters, digits, hyphens or underscores. |
| `name` | Display name of 1–40 characters without leading or trailing whitespace, control characters or square brackets. |
| `world` | Whole numbers `[width, height]`. Width 1920–16384, height 1280–12288. Width must be 0.75–3 times the height. |
| `starts` | 1–8 suggested HQ points, in marker order. They are choices for a single player. |
| `start` | The five fixed outpost positions in order of HQ, cannon, Tesla coil, power plant and refinery. |
| `tank_start` | One point for Vanguard at the outpost. Custom HQ sites get an automatically placed escort. |
| `fronts` | Eight enemy approaches in the order used by the waves. Keep at least 510 ground units from every suggested HQ and the outpost HQ. |
| `ore`, `supplies`, `camps` | Up to 64 points per array. Ore and lookout posts occupy ground. Vanguard can drive over supplies to collect them. |
| `groves` | Up to 144 groups of trees `[x, y, radius]`, radius 20–250. Units can move through them and buildings can replace them. |
| `rocks` | Up to 96 solid boulders `[x, y, radius]`, radius 12–110. |
| `edges` | Up to 192 blocked ellipses `[x, y, x_radius, y_radius]`, radii 12–1800. They form hills, cliffs or water. Overlap ellipses to shape a ridge or basin. |
| `lakes` | Up to 64 unique zero-based indices into `edges`. The identified ellipses form water. |
| `roads` | Up to 32 decorative dirt tracks, each an array of 2–40 points. Tracks guide the eye while vehicles navigate freely. The city adds its own paved roads. |

Keep the sum of squared grove radii below 2,300,000. The sum of X radius times Y radius for edges must be at most 17,000,000. Road rendering also has a work limit. If the loader flags a long diagonal, add intermediate points. Keep buildings, approaches and supply locations on clear ground.

## Maps with a sea

[Kestrel Sound](native/maps/kestrel-sound.json) is a format 2 map, written by [a script](scripts/kestrel-sound.gd) that places every point of its coast by hand and lines the rock with cliffs. Set `api` to `2` and add two fields:

| Field | Format and limits |
| --- | --- |
| `sea` | 1 to 4 outlines of open water, each 3 to 400 points. Outlines don't cross, and one inside another is an island. Points may lie up to 400 units outside the world, so that a sea runs off the map |
| `deposits` | 0 to 32 offshore deposits, at least 160 units from the shore and 400 from each other |

You don't mark beaches. The game looks at the 100 units behind each stretch of coast. Where a soldier can stand, it draws sand and a Landing Craft can unload. Where `edges` or `rocks` block the ground, it draws a cliff. So line a coast with overlapping ellipses to close it, with their centers about 95 units inland. Rocks in the water become reefs.

The two starts farthest from each other need a route by land, and at least two starts have to lie within 900 units of the same sea. These maps are for Skirmish only.

## Map identity

The simulation uses one active map at a time. Changing it invalidates cached terrain and navigation data. The [catalog](native/kernel/maps.gd) reads bundled maps first, then local maps. Each city save records the map ID and a SHA-256 digest of sorted, normalized JSON. Whitespace, filename and key order do not matter. Editing a value or reordering a list changes the digest. Saves from before map selection use Twin Lakes.

Numbered start sites and map identity provide a basis for future multiplayer. Current skirmishes are single-player. Contributors can run `godot --headless --path native --script res://tests/maps_test.gd` after importing the project to exercise both maps and local installation in a temporary directory.

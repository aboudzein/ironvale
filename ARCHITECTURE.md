# Ironvale architecture

[Godot 4.8](native/project.godot) owns rendering, audio playback, window management, input events, asset import and native exports. The game implements the Twin Lakes rules in GDScript. The desktop project is self-contained under `native/`. A small kernel loads optional features without any imports from the mission.

## Where to work

| Responsibility | Entry point |
| --- | --- |
| Assemble the application and start a fresh mission | [app/main.gd](native/app/main.gd) |
| Scan packs, persist selections and validate manifests | [kernel/extensions.gd](native/kernel/extensions.gd) and [kernel/manifest.gd](native/kernel/manifest.gd) |
| Load trusted modules, fan out events and release nodes | [kernel/modules.gd](native/kernel/modules.gd) |
| Define starting forces, blueprints, income and upgrades | [game/catalog.gd](native/game/catalog.gd) |
| Author the map, supplies, ore and incoming formations | [game/terrain.gd](native/game/terrain.gd) and [game/waves.gd](native/game/waves.gd) |
| Validate HQ sites and track line of sight | [game/deployment.gd](native/game/deployment.gd) and [game/recon.gd](native/game/recon.gd) |
| Resolve orders, the economy and victory | [game/mission.gd](native/game/mission.gd) |
| Run No Rush income, crew, stockpiles and vehicle production | [game/industry.gd](native/game/industry.gd) |
| Deploy and command formations | [game/army.gd](native/game/army.gd) |
| Rebuild a saved city and manage the local file | [game/city.gd](native/game/city.gd) and [app/city_store.gd](native/app/city_store.gd) |
| Plan routes and resolve weapon fire | [game/navigation.gd](native/game/navigation.gd) and [game/combat.gd](native/game/combat.gd) |
| Map input to camera movements and mission orders | [client/input](native/client/input/) |
| Generate the terrain mesh, water and instanced scenery | [client/terrain](native/client/terrain/) |
| Build and cache meshes for vehicles, structures and turrets | [client/models](native/client/models/) |
| Present the world, sunlight, shroud, targeting and effects | [client/world](native/client/world/) |
| Display the right sidebar, radar, survey and modal screens | [client/ui](native/client/ui/) |
| Add a bundled weapon, sound effect or off-screen marker | [Longbow](native/extensions/longbow/), [sound](native/modules/sound/) and [threats](native/modules/threats/) |
| Verify rules, packs and interaction | [tests](native/tests/) |

## One skirmish

1. The application discovers trusted source modules and data packs. The kernel validates each pack, checks for duplicate IDs and applies the player's saved preferences. Every mission receives its own catalog. A rescan can change the next skirmish without altering an active one.
2. The player can keep the outpost or use the survey screen to select a new site. Deployment validates the HQ, escort and all enemy routes before replacing the current game. Construction checks explored terrain, footprints, funds and power. The mission computes routes for every entrance and active hostile before accepting a building. Vehicles use straight paths where possible and Godot's AStarGrid2D to find detours.
3. The mission runs fixed 1/60-second ticks. It owns health, damage, positions, purchases, deployment and outcomes. Camera movement uses elapsed time even at triple combat speed. Modal screens pause the simulation.
4. Each frame the application drains the event queue once. Visuals and audio consume the same batch of events. Each trusted listener receives a separate copy. Gameplay changes belong in the game rules or the validated content catalog.
5. Restarting replaces the mission, camera, orders and battlefield. Source modules receive a fresh `start` event. Exiting frees those modules and their child nodes.

## Two economies, one mission

The native application starts in No Rush. A fixed simulation tick advances the city's ten-second production cycle in both preparation and combat. Classic uses the same map and battle rules, with income at the end of a wave. No Rush stages enemies only when the player launches a wave. A paused menu freezes game time.

Each Vehicle Works has a queue keyed by its position. Orders reserve crew, alloy and credits. Selling an occupied factory or housing needed for reserved crews is rejected. A finished vehicle waits when all exits are blocked. A movement order proposes reachable formation slots before assigning any paths. Negative IDs distinguish Vanguard and its allies from the enemy column. Enemy formations currently target HQ. Friendly vehicles can cross one another in transit and occupy separate destination slots.

A manual No Rush save is available during preparation. The game stores progress, unit orders and queue state in `user://city.iv`. The application writes and reads back a temporary file before replacing that slot. Loading reconstructs a fresh mission using the installed catalog. Incompatible layouts and missing weapon types reject the load while leaving the live city intact. Object deserialization is disabled.

## Battlefield coordinates and visibility

Mission orders, navigation and pack ranges use the original 3840 × 2560 map coordinates. [The camera](native/client/input/camera.gd) converts the ground plane to metres in 3D, with one metre per 100 horizontal map units and a vertical map scale of 0.72. The camera projects selection rings, roof hit areas and markers and converts pointer positions back to ground coordinates. The radar always faces north and projects the four corners of the playable viewport to show the current heading.

Recon keeps explored territory for the whole skirmish. It rebuilds fixed sight from buildings and captured posts when those change, then adds mobile sight when Vanguard or another friendly vehicle crosses a cell boundary. Construction uses explored ground. Enemy models, radar contacts and marker providers use live sight. The world and radar share one visibility texture.

The [valley renderer](native/client/terrain/valley.gd) builds static meshes once and groups plants and rocks by region. Godot can skip entire groups outside the view. Only blocked terrain rises above the playable plane. The lake shader samples a depth and canopy map for shallows and reflections. [Detail settings](native/client/terrain/detail.gd) change decorative geometry, antialiasing and shadows at launch. They never change resources, routes or saves. Each city gets its own ground cover so roads can clear grass and selling lots can restore it without changing another skirmish.

## Extension boundary

Apply the deletion test. If Twin Lakes can still accept orders and finish a battle after a feature is removed, consider putting it in a pack or module.

- **Player content** lives in `user://extensions/<id>/extension.json`. The native game reads data through a versioned schema. Scripts, arbitrary assets and unknown fields are rejected. Bundled packs follow the same schema under `res://extensions/`.
- **Trusted source modules** live in `res://modules/<id>/module.gd`. They can run code with the application's permissions. Keep dependencies local to the module and use the documented events or marker interface. A source module ships in a new build.
- **Core rules** depend on Godot primitives and the game folder alone. They can run headlessly. They do not read files, create windows, check extension IDs or depend on a concrete renderer.

See [the extension guide](native/EXTENSIONS.md) for a complete pack and module. Run [the native test script](scripts/test-native.sh) to verify both the full project and a fresh copy with both optional directories absent.

## Earlier prototype

The [browser implementation](WEB-ARCHITECTURE.md) stays available for reference. It shares source artwork with Godot. Its TypeScript runtime, plugins and browser saves are independent of native builds.

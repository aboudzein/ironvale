# Ironvale architecture

[Godot 4.8](native/project.godot) owns rendering, audio playback, window management, input events, asset import and native exports. The game implements its rules in GDScript. Skirmish has its own [simulation](#skirmish). No Rush and Classic share the older [mission](native/game/mission.gd), which stays as it is so their saved games keep replaying. The desktop project is self-contained under `native/`. A small kernel loads optional features without any imports from the mission.

## Dependency direction

The [application](native/app/main.gd) connects the layers. The simulation can run a campaign with only Godot, the shared contracts and map data. The kernel can discover maps and validate packs before any battlefield exists.

| Layer | Responsibilities and permitted dependencies |
| --- | --- |
| [contracts](native/contracts/) | Stateless map decoding, validation, ground geometry, weapon identifiers and the limits of every building. Only contracts and map data. |
| [kernel](native/kernel/) | Discover content, validate manifests, manage trusted modules and read preferences. Uses contracts and map data. |
| [game](native/game/) | Own the mission, decisions, fixed ticks, economy, combat and save state. Uses contracts and map data. |
| [client](native/client/) | Interpret input and present the game. May use game, contracts and assets. |
| [app](native/app/) | Wire the game, client and kernel together. Own local save files and startup. |
| [modules](native/modules/) | Each trusted module may use its own files and shared contracts. The kernel delivers events and requests markers at runtime. |

The [architecture suite](native/tests/architecture_test.gd) checks literal resource references in native scripts, scenes, resources and shaders. It rejects cycles, forbidden dependencies and project-global script classes. Prefer an explicit preload. Dynamic discovery is covered by extension tests and a clean build with optional directories removed. These checks guide contributors. A trusted module can still execute arbitrary code.

## Where to work

| Responsibility | Entry point |
| --- | --- |
| Assemble the application and start a fresh mission | [app/main.gd](native/app/main.gd) |
| Scan packs, persist selections and validate manifests | [kernel/extensions.gd](native/kernel/extensions.gd) and [kernel/manifest.gd](native/kernel/manifest.gd) |
| Limit what a building's rules may say, in the game and in packs | [contracts/building_schema.gd](native/contracts/building_schema.gd) |
| Load trusted modules, fan out events and release nodes | [kernel/modules.gd](native/kernel/modules.gd) |
| Add or tune a Skirmish building or unit | [game/structures](native/game/structures/), [game/units](native/game/units/) and [how to add one](CONTRIBUTING.md#add-a-building) |
| Define starting forces, blueprints, income and upgrades for the wave modes | [game/catalog.gd](native/game/catalog.gd) |
| Create terrain, starting positions, supplies and ore fields | [Map format](MAPS.md), [bundled maps](native/maps/) and [catalog](native/kernel/maps.gd) |
| Check a footprint or change incoming formations | [game/terrain.gd](native/game/terrain.gd) and [game/waves.gd](native/game/waves.gd) |
| Change vehicle marks, running gear or factory tooling | [models](native/client/models/) and [workshop](native/client/world/workshop.gd) |
| Validate HQ sites and track line of sight | [game/deployment.gd](native/game/deployment.gd) and [game/recon.gd](native/game/recon.gd) |
| Resolve orders, the economy and victory | [game/mission.gd](native/game/mission.gd) |
| Place the rival base and direct the Union | [start.gd](native/game/skirmish/start.gd) and [commander](native/game/skirmish/commander/) |
| Resolve Skirmish orders, ownership and combat | [skirmish.gd](native/game/skirmish/skirmish.gd), [side.gd](native/game/skirmish/side.gd) and [jobs](native/game/skirmish/jobs/) |
| Scan, launch, shield and intercept | [jobs/strategic.gd](native/game/skirmish/jobs/strategic.gd) and [jobs/interception.gd](native/game/skirmish/jobs/interception.gd) |
| Connect Skirmish input, sidebar and battlefield | [commands.gd](native/client/skirmish/commands.gd), [console](native/client/skirmish/console/) and [field.gd](native/client/skirmish/field.gd) |
| Run No Rush income, crew, stockpiles and vehicle production | [game/industry.gd](native/game/industry.gd) |
| Plan harvester routes, load ore and credit deliveries | [game/haul_routes.gd](native/game/haul_routes.gd) and [game/hauling.gd](native/game/hauling.gd) |
| Animate the cutter, cargo, dump bed and grate | [models/harvester.gd](native/client/models/harvester.gd) and [models/intake.gd](native/client/models/intake.gd) |
| Configure and execute standing orders | [policy.gd](native/game/automation/policy.gd), [census.gd](native/game/automation/census.gd) and [directives.gd](native/game/directives.gd) |
| Mark future construction and send new arrivals to a rally point | [game/dispatch.gd](native/game/dispatch.gd) |
| Draw priorities, goals and reserve controls | [standing_panel.gd](native/client/ui/standing_panel.gd) |
| Deploy and command formations | [game/army.gd](native/game/army.gd) |
| Draw the title, pause and save browser | [client/ui/game_menu.gd](native/client/ui/game_menu.gd) |
| Rebuild a saved game and manage local files | [game/city.gd](native/game/city.gd), [game/wave_save.gd](native/game/wave_save.gd) and [app/city_store.gd](native/app/city_store.gd) |
| Choose an enemy action, acquire a target and track ammunition | [game/behavior.gd](native/game/behavior.gd) and [game/waves.gd](native/game/waves.gd) |
| Tune weapon priorities, radar detection and shields | [game/defenses.gd](native/game/defenses.gd) and [game/combat.gd](native/game/combat.gd) |
| Plan routes and resolve weapon fire | [game/navigation.gd](native/game/navigation.gd) and [game/combat.gd](native/game/combat.gd) |
| Map input to camera movements and mission orders | [client/input](native/client/input/) |
| Generate the terrain mesh, water and instanced scenery | [client/terrain](native/client/terrain/) |
| Build and cache meshes for vehicles, structures and turrets | [client/models](native/client/models/) |
| Present the world, sunlight, shroud, targeting and effects | [client/world](native/client/world/) |
| Display the right sidebar, radar, survey and modal screens | [client/ui](native/client/ui/) |
| Add a bundled weapon, sound effect, music or off-screen marker | [Longbow](native/extensions/longbow/), [sound](native/modules/sound/), [music](native/modules/music/) and [threats](native/modules/threats/) |
| Set and keep the volumes | [client/ui/sound_page.gd](native/client/ui/sound_page.gd) and [app/loudness.gd](native/app/loudness.gd) |
| Verify rules, packs and interaction | [tests](native/tests/) |

## From launch to restart

1. The application discovers trusted source modules and data packs. The kernel validates each pack, checks for duplicate IDs and applies the player's saved preferences. Every mission receives its own catalog. A rescan can change the next skirmish without altering an active one.
2. The player can keep the outpost or use the survey screen to select a new site. Deployment validates the HQ, the escort and the rival base or enemy routes before it replaces the current game. Vehicles use straight paths where possible and Godot's AStarGrid2D to find detours.
3. The game runs fixed 1/60-second ticks. It owns health, damage, positions, purchases, deployment and outcomes. Camera movement uses elapsed time even at triple combat speed. Modal screens pause the simulation.
4. Each frame the application drains the event queue once. Visuals and audio consume the same batch of events. Each trusted listener receives a separate copy. Gameplay changes belong in the game rules or the validated content catalog.
5. Restarting replaces the mission, camera, orders and battlefield. Source modules receive a fresh `start` event. Exiting frees those modules and their child nodes.

## Skirmish

A [match](native/game/skirmish/skirmish.gd) owns two [sides](native/game/skirmish/side.gd), and both are the same object. Each has its own structures, credits, crews, queues, units, fog and standing orders, and takes the same commands. A command returns an empty string or the reason it was refused. The player's input and the [Union commander](native/game/skirmish/commander/commander.gd) call the same ones, so the rival pays, waits and scouts like the player. The commander only reads its own fog. The chosen rival size limits what it builds before war.

- **Rules are data.** The [catalogs](native/game/catalogs/) list the files in [structures](native/game/structures/) and [units](native/game/units/). Each file names the jobs its building does. The simulation asks for a job, such as `weapon` or `truck`, and never for a building by name. That is also why a pack can add buildings: theirs pass the same [check](native/contracts/building_schema.gd) as the game's own and then work like them.
- **Ids are permanent.** Every building, unit and truck gets the next whole number when it appears. Selection, orders, alerts, saves and captured buildings refer to it by that number, and it is never used twice.
- **An angle is how far a building is turned.** Every record has one, in radians, clockwise on the ground. At 0 it looks the way everything did before 0.16, and only a player ever asks for anything else. [door.gd](native/game/skirmish/jobs/door.gd) says where units come out and `Library.heading()` how the model stands. Walls and gates keep the angle of their line and a Shipyard that of its shore.
- **Nobody comes out into a gap.** [door.gd](native/game/skirmish/jobs/door.gd) tries the front first and then the places beside it, and takes the first one that hangs together with a large piece of land. A gate of their own counts as open for this, so they stay inside their walls while it is shut. The match, the preview and the commander's planner ask the same file, each with the buildings that it may know. A base can still close a gap around units that already stand there. If no ordinary road leads on, every order looks for a tight way out of the whole gap, in [regions.gd](native/game/skirmish/regions.gd).
- **Order within a tick.** Commanders decide first. Each side then builds, runs its standing orders and, once a second, collects taxes. Production, movement, trucks, sight, repairs and gates follow. During war, weapons fire last, and everything that died is removed together. All loops run in id order, and chance comes from one seeded generator, so the same orders give the same match.
- **Power is recalculated on change.** [power.gd](native/game/skirmish/jobs/power.gd) adds up supply and demand, switches off groups in the side's chosen order and derives crews, taxes, radar and shields from what is still on.
- **Hackers have no body.** [hack.gd](native/game/skirmish/jobs/hack.gd) keeps them in a list on their side, seated in a Bureau or carried by a Field Operator. What they do to a building is in its `spell`, which the other jobs ask: power for a blackout, production for a lock, weapons for whose gun it is. What its owner may know is in its `breaches`. Both are rebuilt from the hackers and never saved. The [operations](native/game/catalogs/operations.gd) and the Lab's [projects](native/game/catalogs/projects.gd) are tables that the rules and the sidebar share.
- **Routes are shared.** [routes.gd](native/game/skirmish/routes.gd) keeps one grid for each side and unit size and updates only the cells around a change. Gates are open on their owner's grid and closed on the other. When no way in exists, an attack takes the route that costs the least to shoot open. Lines and approaches that were worked out once are kept until something near them changes, and a [test](native/tests/skirmish_routes_test.gd) compares them with a planner that remembers nothing.
- **Land and sea don't mix.** [coast.gd](native/contracts/coast.gd) knows where the land ends. `Terrain.blocked()` keeps buildings and everything that drives out of the water, and `Terrain.afloat()` keeps ships off the land. Ships have route grids of their own. So no order, no loaded game and no falling building can push a unit onto the wrong element.
- **In sight isn't the same as known.** A submarine that nobody has found is in the list of units, and its place may well be in sight. `game.shows(record)` is the one answer to what the player may know of something as it is now. Panels, marks, sounds and the pointer ask it first, and the Union asks the same of its own side.
- **A missile outlives its Silo.** [strategic.gd](native/game/skirmish/jobs/strategic.gd) keeps what is in the air, every scan, every shield and every burnt place in one list for the match, with the numbers they started with. A side never reads that list. It asks `countdowns()`, `missiles()`, `scans()`, `domes()` and `craters()`, and each answer leaves out what that side can't know, such as where an enemy Silo stands.
- **Burnt ground is a fact of the match.** The rules remember each impact with its time, so a game saved half a second after a hit shows the rest of the same explosion when it is loaded, and the ground stays burnt for as long as the match lasts.

[field.gd](native/client/skirmish/field.gd) draws a match from its records and events and never changes them. [estate.gd](native/client/skirmish/estate.gd) keeps a model for each building the player may know about, [ranks.gd](native/client/skirmish/ranks.gd) moves what drives and walks between ticks, [wing.gd](native/client/skirmish/wing.gd) what flies and [armada.gd](native/client/skirmish/armada.gd) what sails, [fire.gd](native/client/skirmish/fire.gd) draws shots, [wire.gd](native/client/skirmish/wire.gd) the lines of the player's hackers, [launches.gd](native/client/skirmish/launches.gd), [domes.gd](native/client/skirmish/domes.gd) and [scans.gd](native/client/skirmish/scans.gd) the strategic weapons, and [grounds.gd](native/client/skirmish/grounds.gd) pours one paved yard for each side. Everything painted on a building is drawn in one call by [whole.gd](native/client/models/whole.gd), which tells the graphics card where each moving part stands. [wear](native/client/world/wear/) shows construction, damage, fires, power cuts, collapse and ruins for any model that says where its walls and flames are. A building the Union owns is drawn as it was last seen until someone sees it again.

A graphics card compiles a shader the first time something is drawn with it, and that can take longer than several frames. [rehearsal.gd](native/client/skirmish/rehearsal.gd) therefore draws one of everything into a small hidden picture beforehand: in quiet moments of the menus, then behind the loading picture. Anything new that is drawn in its own way needs a step there, and its [test](native/tests/rehearsal_test.gd) names what is missing.

The depth pre-pass is off. Intel's driver rounds vertices differently in that pass than in the one for color, and the surfaces in between are never drawn. Software drawing and Apple chips don't show it, so look at new models on a real Linux machine as well.

The [console](native/client/skirmish/console/) reads cards, hints and panels from the rules files. [commands.gd](native/client/skirmish/commands.gd) turns clicks and keys into commands and holds what belongs to the screen, such as the selection, control groups and the way the next building will stand.

The [match tests](native/tests/skirmish_match_test.gd) play whole games on the bundled maps and Foundry Plains, and [union-matches.sh](scripts/union-matches.sh) runs tournaments between commanders.

## Tick order and local queries in the wave modes

[Mission.update](native/game/mission.gd) advances the command vehicle first. In No Rush, industry, standing orders, friendly movement and fire, sight and hauling follow. During war or a wave the hostile decision system runs next, then enemy movement and reinforcements. Projectile impacts, Vanguard and defensive weapons fire before the mission resolves kills and breaches.

- [Spacing](native/game/spatial/spacing.gd) inserts each leader at its final position, including stopped shooters. Cell size covers the greatest spacing plus a full stride. Followers check the adjacent cells and still apply the exact projected ground distance. Short columns use a direct scan.
- [Targeting](native/game/spatial/targets.gd) builds a grid on demand. The friendly army sees the column before it moves. Towers and arriving shells get a new view after movement and reinforcement. Earlier shots can kill targets, so the index holds column positions and reads current health. Exact range, column order, spotters and weapon priorities decide hits. Small columns and broad queries use direct scans.
- [Recon](native/game/recon.gd) counts observers per cell. Moving a source updates the difference between its old and new footprints. The last observer leaving restores memory. Large rebuilds record where each visible row segment starts and ends, then sum those changes once across the grid. A cell crossing also applies pending fractional movement from the rest of the army. A change of sight radius or roster triggers a refresh.

Only authoritative state belongs in a save. Rebuild these indexes at their owning phase or when loading the map and sources. Keep future unit behaviors independent of camera position and visual detail.

## Vehicle decisions in the wave modes

Every hostile owns its route, heading, current action, target, time remaining and number of shots used. Shared rules define its role. On each fixed tick the behavior system resolves decisions before navigation moves vehicles. Scouts keep advancing. Tanks scan every 0.2 seconds, claim an available defense and recheck it when firing. Siege vehicles deploy within range of HQ, aim and fire twice. Units hold their place through deployment, aim, fire and recovery. They resume their route after spending their ammunition.

The [enemy readout](native/client/world/threat_readout.gd) only describes units in direct sight. The renderer turns the turret separately from the hull and reads the same action clock for warning cues. Saving captures the current decision and the route. Loading validates the action against the unit’s role and restores the remaining time. Older snapshots with no decision data resume on the march.

Building, selling and loading refresh the radar and shield indexes. Terrain sight, radar detection and build permission are separate. A jam suppresses a weapon or station for two seconds. The first covering shield with charge absorbs a jam or spends one charge per point of HQ damage. Batteries and shield generators share their normal upgrade and standing-order rules with the other defenses.

## City and wave modes

The title screen runs a disposable outpost on the opening map chosen by [the main scene](native/app/main.tscn). New Game selects Skirmish by default. In the wave modes a fixed simulation tick advances the city's ten-second production cycle in both preparation and combat. Classic uses the same map and battle rules, with income at the end of a wave. No Rush stages enemies only when the player launches a wave. A paused menu freezes game time.

In No Rush each Vehicle Works has a queue keyed by its position. Orders reserve crew, alloy and credits. Selling an occupied factory or housing needed for reserved crews is rejected. A finished vehicle waits when all exits are blocked. A movement order proposes reachable formation slots before assigning any paths. Negative IDs distinguish Vanguard and its allies from the enemy column. Friendly vehicles can cross one another in transit and occupy separate destination slots.

In No Rush the ten-second city payout covers regular production. The proximity bonus is exclusive to Classic. Each No Rush refinery owns one harvester keyed by its location. A layout change or discovery of ore triggers planning over the known deposits. The planner reuses vehicle navigation and looks for a clear dock and mining face. Multiple trucks prefer different approaches to the same seam. Harvesters yield to construction and keep their loads through detours. They have no combat or crew role. Only the final unloading tick adds credits and alloy, increments the delivery count and emits a `delivery` event. The client drives all moving machinery from that state.

## Saved games

[Wave saves](native/game/wave_save.gd) derive unit types from the scripted column. [Skirmish saves](native/game/skirmish/save.gd) restore both sides and the Union commander. Skirmish saves carry a format number, and [upgrades.gd](native/game/skirmish/upgrades.gd) brings an older one up to date one step at a time. The [releases suite](native/tests/skirmish_releases_test.gd) opens saves written by every released version. For a 0.10 Skirmish the [converter](native/game/skirmish/legacy.gd) first validates the original city and rival layout, then rebuilds the match from installed rules. The original slot stays untouched until the player saves over it.

Save Game works during preparation and combat. Five local slots use `user://city.iv` and `user://city-2.iv` through `user://city-5.iv`. Slot 1 also reads previous single-city saves. Save metadata includes the map name, mode, wave, phase and time. Listing slots leaves the running terrain binding alone. Continue chooses the newest readable entry.

The store verifies a temporary file before replacing the chosen slot. New files carry a checksum. Older files retain their original length-prefixed format. Object deserialization is disabled. The game reconstructs a fresh mission against the original map digest and installed catalog. It validates movement paths, truck loads, paid work, enemy positions, reinforcement timing, airstrike state, weapon cooldowns and missiles still in flight. A failed load preserves the live game. A city saved before harvesters existed gets one empty truck per refinery.

## Command automation

Skirmish uses [per-side standing orders](native/game/skirmish/orders.gd). Each No Rush mission owns its policy, planned sites and rally point. The commander chooses the goals and the simulation does the work. Use the same mission methods for a manual order and its automatic counterpart. This keeps the treasury, power grid, housing, unit queues and route validation authoritative.

1. After each industry tick, send only newly trained vehicles to the active rally point. The formation resolver reserves nearby destinations. If no arrival slot is reachable the unit stays at the factory and the player gets a warning.
2. Every 60 enabled ticks, count vehicles in the field and in paid queues. Index idle factories by tier, then use the commander's priority to choose whether construction or production spends first.
3. Attempt one city purchase. Consider marked sites in order, skipping blocked sites. Then consider authorized upgrades to existing power plants, refineries, housing, factories and defenses. An automatic purchase must leave the requested credit and alloy floors untouched. A manual command can spend those reserves.
4. Each free production line can start one job. Assign low-tier factories first and try the heaviest compatible missing class first per line. Update the counts on every successful purchase. A paid order occupies its line and contributes to its target until the unit deploys.
5. Save the settings, partial decision interval, marked sites and rally point. Validate the saved plan after restoring the buildings, explored land and claimed supplies. Older cities start with spending disabled.

The console is a paused view. Drawing it reads a report and never issues a purchase. The field and minimap show marked sites and rally points. Real-time receipts summarize automatic purchases. Trusted code that adds a new type of automation should provide a bounded decision step, a reason it may be waiting, and validated save and restore behavior.

## Battlefield coordinates and visibility

[Map files](MAPS.md) describe a battlefield in game units. The catalog validates and normalizes each definition before the app binds one map to the simulation. It records the map ID and digest in each save. The New Game screen pauses the active mission and uses a separate terrain scene while previewing another map. Cancel restores the previous binding. A failed restore leaves the running mission intact.

Map size determines the route grid, fog texture, camera limits and radar projection. A terrain change invalidates the cached navigation masks, scenery and radar artwork. The desktop app currently supports one live battlefield at a time. Concurrent matches in a server process will need per-match terrain state.

Mission orders, navigation and pack ranges use the same scale across maps. [The camera](native/client/input/camera.gd) converts the ground plane to metres in 3D, with one metre per 100 horizontal map units and a vertical map scale of 0.72. The camera projects selection rings, roof hit areas and markers and converts pointer positions back to ground coordinates. The radar always faces north and projects the four corners of the playable viewport to show the current heading.

Construction uses explored ground. Direct sight reveals enemy models. Radar can add contacts without surveying terrain. The world and radar share one [visibility texture](native/client/world/shroud.gd). On consecutive revisions the client patches only changed alpha values before uploading the image. It resynchronizes from the full grid after a station rebuild or skipped revisions, including fast-forward. An empty patch needs no upload.

The [valley renderer](native/client/terrain/valley.gd) builds static meshes once and groups plants and rocks by region. Godot can skip entire groups outside the view. Only blocked terrain rises above the playable plane. The lake shader samples a depth and canopy map for shallows and reflections. [Detail settings](native/client/terrain/detail.gd) change decorative geometry, antialiasing and shadows at launch. They never change resources, routes or saves. Both modes clear vegetation in the proposed footprint. Cancelling, moving a preview or selling a lot restores the underlying cover. Streets can clear additional ground in No Rush.

Box selection projects candidates into screen space. The input layer checks visible mesh bounds near the edge of the rectangle at release. Vanguard can join trained vehicles. A box containing only structures exposes a combined upgrade cost. Views receive group membership separately from mission data.

The factory view reads queue progress from industry. The service rig reads refit progress from the army, so resuming a city rebuilds a partly upgraded vehicle. Building construction and rollout use short presentation timers. They do not delay placement, stat changes or orders.

## Extension boundary

Apply the deletion test. If Twin Lakes can still accept orders and finish a battle after a feature is removed, consider putting it in a pack or module.

- **Player content** lives in `user://extensions/<id>/extension.json`. The native game reads data through a versioned schema. Scripts, arbitrary assets and unknown fields are rejected. Bundled packs follow the same schema under `res://extensions/`. API 1 adds weapons to every mode. API 2 adds buildings to Skirmish, with any job of the game's own except walls, gates and a headquarters. Saves name the packs they need.
- **Trusted source modules** live in `res://modules/<id>/module.gd`. They can run code with the application's permissions. Keep dependencies local to the module and use the documented events or marker interface. A source module ships in a new build.
- **Core rules** use Godot primitives, shared contracts and map data. They can run headlessly. The app supplies the catalog and handles local file access.

One idea for the next release is to let jobs share a statistic when their values agree at every level. For example, `mend` and `recover` both set `reach`. Today the validator rejects the pair. A combined station would also need to service both vehicles and infantry.

See [the pack guide](native/EXTENSIONS.md) for a complete building and [trusted source modules](native/MODULES.md) for a working listener and the event lists. Run [the native test script](scripts/test-native.sh) to verify both the full project and a fresh copy with both optional directories absent.

## Measuring scale

Run the [headless benchmark](scripts/benchmark-native.gd) using the [contributor instructions](CONTRIBUTING.md#measure-simulation-cost). It separates a normal wave from synthetic formations of up to 1,000 units per side. Dense cells can still require pairwise comparisons. Moving every observer together costs much more than moving a single scout. Renderer load, order latency, path planning and memory need separate measurements on the target device before raising playable army sizes.

The [large city test](native/tests/large_city_test.gd) stages 159 buildings and 1,000 friendly vehicles on Highland Reach, then gives eight vehicles a move order while a factory works during wave 12. It saves through the desktop store and compares the resumed game with uninterrupted play for twenty intervals. Setup bypasses construction time. This checks simulation and save compatibility only.

## Earlier prototype

The [browser implementation](WEB-ARCHITECTURE.md) stays available for reference. It shares source artwork with Godot. Its TypeScript runtime, plugins and browser saves are independent of native builds.

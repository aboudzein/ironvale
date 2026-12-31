# Ironvale roadmap

The player commands a city that keeps working while they scout, plan and fight. Give every recurring task a clear goal, spending limits, a way to see why work has stopped and a manual override. The order below is proposed. Each milestone has a playable test.

## Factions and game modes

- [x] Play a fresh [Skirmish](README.md#command-a-faction) on either map. Build under a ceasefire, fight a rival with limited production, disrupt its industry and destroy its headquarters.
- [x] Resume either side of a declaration with the same stock, damage, production, orders and fog. Preserve No Rush and Classic saves.
- [ ] Give friendly armor health, repairs and replacement orders. Let the rival rebuild, respond to scouting and choose between strategies.
- [ ] Support multiple opponents and selectable faction doctrines. Test allied targeting and ownership before adding networked multiplayer.
- [ ] Add a separate Living World mode. Return to a named empire after a fresh skirmish with its territories, industry and relationships intact.

## Defending a working city

- [x] [Mark future sites](.github/build-plan.png) before income arrives. Fund the city or army first and keep a reserve.
- [x] [Set standing orders](.github/standing-orders.png) for building tiers and army composition. Count paid orders before assigning idle factories.
- [x] Assemble new vehicles at a rally point. Keep manual control over purchases, deployment and waves.
- [x] Pause automatic spending and save the plan. Resume older cities without authorizing new spending.

- [x] Choose an HQ site, explore Twin Lakes or Highland Reach, capture lookouts and build through soft vegetation.
- [x] Load [local maps](MAPS.md) from JSON and match saved cities to their original terrain.
- [x] Watch [vehicle assembly](.github/assembly.png), inspect models and pay for field refits.
- [x] Box-select Vanguard with trained vehicles or upgrade several buildings in a single order.
- [x] Keep the camera, radar and tactical controls aligned as the 3D view rotates.
- [x] Let housing, power and ore refineries support parallel vehicle factories. Keep Classic Defense available.
- [x] Make every tier visible. Train three vehicle classes, select a group and issue orders.
- [x] Open New Game on Highland Reach. Give the outpost room to expand and retain the smaller Twin Lakes map.
- [x] Follow a harvester, see it fill and tip its bed, and collect payment on delivery. Replan when buildings or known ore change.
- [x] Save and resume all three modes in five slots, including active combat, loaded harvesters and paid jobs.
- [x] Give [scouts, tanks and siege vehicles](native/game/behavior.gd) distinct decisions. Show aiming and deployment, preserve each action through a save and test full campaigns.
- [x] Add [five of the 20 defense concepts](DEFENSES.md), with three visible upgrade tiers, radar contacts, mortar spotting, shield charges and suppression.
- [x] Check the [environment](.github/shoreline.png), [factory controls](.github/twin-lakes.png) and [deployment view](.github/deployment.png) at strategic and close zoom.
- [x] Complete the desktop acceptance run on Linux and Apple silicon, including a clean build with optional features removed.

**Acceptance run.** Start at the original outpost. Build a Vehicle Works, queue a scout, add housing and connect a refinery to ore. Upgrade the factory while it works. Save with a tank in production and reload. Order the group across the valley, defend the first wave and check that the next wave waits for your command.

## Architecture work in progress

- [x] Put shared map and weapon contracts below the loader and simulation. Check dependency direction and run a standalone campaign in CI.
- [x] Use local queries for large columns and targeting. Track overlapping sight incrementally. Test these rules against reference scans.
- [x] Provide a [repeatable benchmark](CONTRIBUTING.md#measure-simulation-cost) for sparse and contested fronts.
- [ ] Profile congested formation orders, moving armies, memory use and rendered frames on Apple silicon. Measure simulation and presentation separately.
- [ ] Isolate terrain per match and evaluate compact entity storage with stable IDs. Check replay and save compatibility at each migration.
- [ ] Budget visible models and effects by distance. Verify that camera movement leaves battle outcomes unchanged.

## Proposed next milestones

| Priority | What the player gains | Test before moving on |
| --- | --- | --- |
| 1 · Logistics | Choose a preferred deposit for each refinery and set a minimum ore stockpile. | A manual ore assignment survives reload. Returning to automatic dispatch restores route choice. A reserve limits spending without interrupting paid production. |
| 2 · Army command | Assign different rally points to factories, recall groups, set repair thresholds and replace losses. | Move two formations independently through a narrow pass. Damaged units can return for repairs. Replacements reach the assigned rally point. |
| 3 · Opponents and maps | Scout an enemy that can change its plan and exploit an exposed flank. | Two maps support complete games. Scouting gives advance warning. Repeating a seed and orders reproduces the same outcome. |
| 4 · Creator tools | Build and share units and production rules as removable packs. | A sample pack can be installed and removed without editing the game. A save that needs a missing pack identifies it. Clean builds still run on both desktop targets. |
| 5 · Scale | Command larger armies without losing responsiveness. | Record frame time, order latency, memory and simulation cost at increasing unit counts on both targets. Publish the measurements and choose optimizations from the bottlenecks. |

100,000 moving units is a long-term research target. We have no measured capacity claim for it. See [the architecture](ARCHITECTURE.md) for the current boundaries and [contributing](CONTRIBUTING.md) for the test commands.

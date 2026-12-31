# Ironvale roadmap

The player commands a city that keeps working while they scout, plan and fight. Give every recurring task a clear goal, spending limits, a way to see why work has stopped and a manual override. The order below is proposed. Each milestone has a playable test.

## Current development · Standing orders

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
- [x] Save in preparation and restore the economy, production queues, army and explored ground.
- [x] Check the [environment](.github/shoreline.png), [factory controls](.github/twin-lakes.png) and [deployment view](.github/deployment.png) at strategic and close zoom.
- [x] Complete the desktop acceptance run on Linux and Apple silicon, including a clean build with optional features removed.

**Acceptance run.** Start at the original outpost. Build a Vehicle Works, queue a scout, add housing and connect a refinery to ore. Upgrade the factory while it works. Save with a tank in production and reload. Order the group across the valley, defend the first wave and check that the next wave waits for your command.

## Proposed next milestones

| Priority | What the player gains | Test before moving on |
| --- | --- | --- |
| 1 · Logistics | Assign harvesters to supply a refinery and choose a minimum ore stockpile. | A round trip changes inventory. A blocked route gives a useful warning. Moving a refinery changes measured output. Save and reload two supply lines. |
| 2 · Army command | Assign different rally points to factories, recall groups, set repair thresholds and replace losses. | Move two formations independently through a narrow pass. Damaged units can return for repairs. Replacements reach the assigned rally point. |
| 3 · Opponents and maps | Scout an enemy that can change its plan and exploit an exposed flank. | Two maps support complete games. Scouting gives advance warning. Repeating a seed and orders reproduces the same outcome. |
| 4 · Creator tools | Build and share units and production rules as removable packs. | A sample pack can be installed and removed without editing the game. A save that needs a missing pack identifies it. Clean builds still run on both desktop targets. |
| 5 · Scale | Command larger armies without losing responsiveness. | Record frame time, order latency, memory and simulation cost at increasing unit counts on both targets. Publish the measurements and choose optimizations from the bottlenecks. |

100,000 moving units is a long-term research target. We have no measured capacity claim for it. See [the architecture](ARCHITECTURE.md) for the current boundaries and [contributing](CONTRIBUTING.md) for the test commands.

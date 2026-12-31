# Browser prototype architecture

Ironvale uses a custom TypeScript engine. The simulation advances in fixed 1/60-second steps. A Canvas 2D client draws the battlefield at the browser's refresh rate. The sound plugin uses Web Audio. esbuild bundles the game, styles, fonts and images into one offline HTML file.

The kernel handles the lifecycle of optional features. The game owns every rule that decides the outcome of a battle. A browser client and a headless test can run the same mission.

## Find the owner of a change

| Change | Start here |
| --- | --- |
| Choose which plugins ship | [app/main.ts](src/app/main.ts) |
| Install, dispatch or dispose plugins | [kernel/index.ts](src/kernel/index.ts) |
| Add a typed hook or a UI capability | [contracts/index.ts](src/contracts/index.ts) |
| Edit the map, starting forces or attack formations | [game/content/twin-lakes.ts](src/game/content/twin-lakes.ts) |
| Tune costs, damage, power or range | [game/content/balance.ts](src/game/content/balance.ts) |
| Change line of sight, pathfinding or collision | [game/world](src/game/world) |
| Change movement, wave deployment or combat | [game/systems](src/game/systems) |
| Handle player orders, economy or mission transitions | [game/game.ts](src/game/game.ts) |
| Validate or migrate saved state | [game/checkpoint.ts](src/game/checkpoint.ts) |
| Change camera gestures or key bindings | [client/input](src/client/input) |
| Draw units, terrain, minimap or effects | [client/render](src/client/render) |
| Change the HUD, menus or layout | [client/ui](src/client/ui) |
| Add sounds, persist saves or mark threats | [plugins](src/plugins) |

## Allowed dependencies

Each row lists what a module can import from other parts of the source tree. Use the public `index.ts` when crossing a module boundary. The same rules apply to types and re-exports.

| Module | Allowed dependencies |
| --- | --- |
| `kernel` | None |
| `game` | None |
| `contracts` | Kernel and game types |
| `client` | Contracts, game and assets |
| Each plugin | Contracts, game and assets |
| `app` | Kernel, contracts, client and the plugins selected in `main.ts` |

Only [the composition root](src/app/main.ts) imports concrete plugins. Each plugin owns its implementation, UI contributions and cleanup. A plugin cannot import a sibling or reach inside the browser client. For example, the threat overlay gets a narrow camera interface through the mount hook. It can project a position or reveal a unit without importing the Canvas renderer.

The game has its own dependency order. The model defines state and events. Content describes the scenario and tuning. World code turns content into navigable terrain. Systems use those layers to resolve movement and combat. The Game class sequences the systems, and the checkpoint codec reconstructs a validated game. The [content entry](src/game/content/index.ts) selects one scenario at build time.

## What happens during play

1. The app installs the chosen plugins. The client requests a saved mission and starts a fresh one if no plugin returns a valid checkpoint.
2. The client mounts its UI and shares the toolbar, overlay slot, icon function and camera interface. Audio waits for a user gesture.
3. Input issues orders to the simulation. Each frame advances fixed ticks and drains the resulting game events once. The renderer, HUD and plugins consume the same batch. Camera movement uses real time even when combat runs at 3× speed.
4. The checkpoint plugin writes preparation states to browser storage. The game owns the versioned data format. Reloading during battle returns to the previous preparation.
5. A restart swaps the game and battlefield inside the existing session. Leaving the page releases listeners, camera observers and plugin resources. A browser restoring a cached page resumes the original session.

## Add a plugin

Apply the deletion test. A feature belongs in a plugin when the mission can still start, accept orders, progress through combat and finish without it. Changing an attack's actual damage belongs in the game. Displaying an extra battle report can be a plugin.

Create a folder under `src/plugins` with an `index.ts`. This example adds a preparation tip to the field manual.

```ts
import type { GamePlugin } from '../../contracts/index.ts'

export const scoutingTip: GamePlugin = {
  id: 'scouting-tip',
  install({ on }) {
    on('help', (tips) => {
      tips.push('Send Vanguard to a green supply marker before the first wave.')
    })
  },
}
```

Import the new entry in [app/main.ts](src/app/main.ts) and include it in the list passed to `start`. Add a test under `tests/plugins`. Keep any plugin styles beside its code and import them from the plugin entry. Returning a cleanup function from `install` releases any owned nodes, timers or platform resources.

Hooks are synchronous and run in registration order. Duplicate IDs fail before installation. The browser host reports and disables a plugin that throws from a hook. Tests can omit the error reporter to get an immediate failure. Normal shutdown cleans up in reverse order. Plugins are trusted code bundled at build time. This release has no runtime mod loader or security sandbox.

## Verify a change

```sh
npm ci
npm run check
npm test
npm run build
npm run build:core
```

The second type check compiles the kernel and game with only ECMAScript types. [Architecture tests](tests/architecture) parse TypeScript imports, check dependency directions and cycles, and inspect the minimal bundle for accidental plugin dependencies. [Kernel tests](tests/kernel) cover lifecycle ordering, isolation, failure handling and teardown.

Open `dist/ironvale.html` for the shipped configuration. Open `dist/ironvale-core.html` for the same mission without sound, local saves or edge markers. Both builds should allow building, scouting, combat, victory, defeat and replay. The default GitHub Pages workflow publishes only the full build.

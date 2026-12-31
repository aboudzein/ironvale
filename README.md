# Ironvale

[**Play Ironvale in your browser**](https://aboudzein.github.io/ironvale/) · [Field controls](#controls) · [Engine architecture](ARCHITECTURE.md) · [Contribute](CONTRIBUTING.md)

![Twin Lakes with the blue Vanguard tank at headquarters and supplies to the west](.github/twin-lakes.png)

**Ironvale** is an open-source, isometric strategy game that combines base building with tower defense. Hold the command center through 12 waves of scouts, tanks and siege armor.

Before the first wave, try sending your Vanguard tank west to pick up a supply crate. Spend the credits on a forward cannon, or build a refinery near a gold deposit to earn more each wave. A refinery in an ore field pays an extra 55 credits per wave. Each supply crate is worth 100 credits once.

Twin Lakes is one continuous battlefield. Build on clear ground, use forests and rock formations to shape the approach, and watch for attacks from eight directions. Vehicles find new routes around construction, so leave a path to headquarters open from each direction. Later waves can split across four fronts at once.

The current prototype has one single-player map, one commandable tank and five buildable structures. There’s no campaign or multiplayer yet.

## Play

Open the [live game](https://aboudzein.github.io/ironvale/) on desktop or mobile. Take as long as you like to explore and prepare, then choose **Start Wave**. If browser storage is available, reloading in combat restores the start of that wave. Twin Lakes uses its own save slot and leaves earlier River Pass saves intact.

### Run locally

With Node.js 22.18 or newer and npm installed, run these commands from the repository root.

```sh
npm ci
npm start
```

The first install needs network access unless the packages are cached. `npm start` builds and opens **`dist/ironvale.html`** in your browser. You can copy that single file to another computer and play offline without Node.js or a server. Use `npm run build` to create the file without opening it.

## Controls

| Action | Control |
| --- | --- |
| Explore | Drag the terrain, use `WASD` or the arrow keys, or move to an edge. Pinch or scroll to zoom. |
| Jump to a flank | Tap the minimap or a red threat marker. Press `Home` or use the minimap’s focus button to return to HQ. |
| Command Vanguard | Select **Vanguard** or press `T`, then tap open ground or a supply crate. You can also right-click the terrain or minimap to send the tank. It fires automatically. |
| Build | Select a card or press `1`–`5`, then tap clear ground. Hold `Shift` while placing to build more of the same type. |
| Upgrade or sell | Select a building to see its options. HQ upgrades improve power, income and tank damage. |
| Start a wave | Press `Space` during preparation. |
| Call an airstrike | Press `Space` during combat, then click the target. One strike is available per wave. |
| Cycle speed · mute · pause | `F` · `M` · `P` |
| Cancel a selection or pause | `Esc` |
| Open the field manual | `?` |

## Engine

Ironvale runs a custom TypeScript simulation at 60 fixed ticks per second. The browser client uses Canvas 2D. A small plugin kernel connects Web Audio, checkpoint storage and offscreen threat markers. The [architecture guide](ARCHITECTURE.md) maps each system to its folder and explains how to add a feature.

Run `npm run build:core` to create `dist/ironvale-core.html` with every optional plugin removed. The game rules and mission are identical to the regular build.

## Contributing

Run `npm run check` for TypeScript checks and `npm test` for architecture, kernel, game, camera and plugin tests. See [Contributing](CONTRIBUTING.md) for playtesting and commit guidelines.

## License

Ironvale uses the [MIT license](LICENSE). The [asset notes](assets/README.md) document the AI-generated terrain and sprites, their prompts, and the synthesized sound effects. Barlow and Barlow Condensed are distributed under the [SIL Open Font License 1.1](assets/Barlow-OFL.txt).

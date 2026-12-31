# Ironvale

[**Play Ironvale in your browser**](https://aboudzein.github.io/ironvale/) · [Field controls](#controls) · [Contribute](CONTRIBUTING.md)

![A scout column approaches the first bend of the River Pass defenses](.github/river-pass.png)


The first convoy is waiting on the bridge. A cannon on the inside bend can hit it twice. A refinery on that same plot could pay for your next line of defenses. Which do you build?

**Ironvale** is an open-source, isometric tower defense game. Hold River Pass for 12 waves as scouts give way to tanks and siege armor. Build power plants to support more weapons, upgrade headquarters to open new sites, and call in one airstrike per wave.

The current game is a single-player prototype with one map, a fixed enemy route and five buildable structures. There’s no campaign or multiplayer yet.

## Play

Open the [live game](https://aboudzein.github.io/ironvale/) on desktop or mobile. Landscape mode shows the entire valley. You can pan around the map in portrait mode. If browser storage is available, the game saves your setup between waves. Reloading during combat takes you back to the start of that wave.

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
| Build | Click a **+** site and a building card in either order. Keys `1`–`5` select cards. |
| Upgrade or sell | Click an existing building to inspect its options. |
| Start a wave | Press `Space` during preparation. |
| Call an airstrike | Press `Space` during combat, then click the target on the battlefield. |
| Move the camera | Drag to pan, scroll to zoom, or click the minimap. |
| Cycle speed · mute · pause | `F` · `M` · `P` |
| Cancel a selection or pause | `Esc` |
| Open the field manual | `?` |

## Contributing

Run `npm run check` for TypeScript checks and `npm test` for the simulation tests. See [Contributing](CONTRIBUTING.md) for playtesting and commit guidelines.

## License

Ironvale uses the [MIT license](LICENSE). The [asset notes](assets/README.md) document the AI-generated terrain and sprites, their prompts, and the synthesized sound effects. Barlow and Barlow Condensed are distributed under the [SIL Open Font License 1.1](assets/Barlow-OFL.txt).

# Ironvale

[Play on desktop](#play-on-desktop) · [Controls](#controls) · [Make an extension](native/EXTENSIONS.md) · [Architecture](ARCHITECTURE.md) · [Contribute](CONTRIBUTING.md)

![Twin Lakes in 3D with the blue Vanguard tank, the starting outpost and the command sidebar](.github/twin-lakes.png)

Ironvale is an open-source 3D strategy and tower defense game built with Godot. Scout Twin Lakes, grow an industrial outpost and keep headquarters standing through 12 waves of scouts, tanks and siege armor.

Start with a working outpost and 850 credits, or press **N** to [survey the valley](.github/deployment.png). Pick clear ground outside the red zones and choose **Deploy HQ** to start with Vanguard and 1,800 credits. All eight enemy approaches adapt to your base. Press **Esc** before deploying to return to your current game.

Send Vanguard to a gold flag to capture one of five lookouts. Scouted ground stays open for construction. Enemies disappear when they leave your line of sight, so a lookout can give you early warning after Vanguard moves on. Supply crates hold 100 credits each. Refineries near gold ore earn 55 extra credits per wave. Keep a path to HQ open from each approach.

The native game includes one single-player map, one commandable tank, five core structures you can build and a removable Longbow artillery pack. Each launch starts a new skirmish. Extension preferences persist between sessions.

## Play on desktop

Both desktop packages run offline and include Godot.

- **Apple silicon Mac** — Extract the locally built Mac zip and open `Ironvale.app`. You can move it to your Applications folder. The build script signs the app locally for use on your own Mac. It does not notarize it for distribution.
- **Linux x86-64** — Extract the Linux zip and launch `Ironvale.x86_64`. Run `./install.sh` inside the extracted folder to add Ironvale to Applications and install the `ironvale` command for your user.

### Run from source

Use Godot 4.8 Standard. Import [native/project.godot](native/project.godot) in the editor and press **F5**, or run these commands from the repository root.

```sh
godot --headless --path native --import
godot --path native
```

For an offline package, install the matching Godot 4.8 export templates. On a Mac, run `scripts/build-macos.sh` for `dist/Ironvale-macOS-arm64.zip`. On Linux, install the `zip` command and run `scripts/build-native.sh` for `dist/Ironvale-linux-x86_64.zip`. Set `GODOT` to your editor executable if needed.

## Controls

| Action | Control |
| --- | --- |
| Choose a new HQ | Press `N` or select **Choose HQ Site** in the right sidebar before wave one. Deploying replaces the current game. |
| Explore | Drag the ground, move to a screen edge, use `WASD` or the arrow keys, or pan on a trackpad. Scroll or pinch to zoom around the pointer. |
| Rotate | Press `Q` or `R` to turn the view by 45°. Radar stays north-up. |
| Jump to a flank | Click the minimap or a threat marker. Press `0` or `Home` to return to HQ and reset the view. |
| Scout | Press `T` and click open ground, a lookout or a supply crate. You can also right-click terrain or the minimap. Vanguard fires automatically. |
| Build | Select a card or press `1`–`6`, then click explored, clear ground. Hold `Shift` to repeat. Use `[` and `]` to page through extra cards. |
| Upgrade or sell | Select a building. HQ upgrades increase power, income and tank damage. |
| Start a wave | Press `Space` during preparation. |
| Call an airstrike | Press `Space` in combat, then click the target. You get one strike per wave. |
| Cycle combat speed · mute · pause | `F` · `M` · `P` |
| Cancel a selection or pause | `Esc` |
| Field manual · extensions · fullscreen | `H` · `E` · `F11` |

## Make an extension

Press **E → Open Folder**. Copy the whole [harbor](examples/harbor/) folder there. Select **Rescan**, then **Apply & Restart** and confirm. Find the Watchtower on the next page of building cards. Edit its cost or range in `extension.json` and rescan to try your own balance.

Player packs provide weapons and field tips using validated JSON. Trusted GDScript modules can add custom behavior from the source project. See the [extension guide](native/EXTENSIONS.md) for the API, examples and safety boundaries. The mission also runs with every optional feature removed.

## Development

Run `scripts/test-native.sh` for simulation, extension, controls and core-only checks. The [architecture guide](ARCHITECTURE.md) maps features to folders. See [Contributing](CONTRIBUTING.md) for the workflow.

The [earlier browser prototype](https://aboudzein.github.io/ironvale/) remains playable. It has separate browser saves and its own TypeScript runtime. With Node.js 22.18 or newer, use `npm ci` and `npm start` to run that version.

## License

Ironvale uses the [MIT license](LICENSE). The [asset notes](assets/README.md) document the original generated terrain, sprites, fonts and synthesized effects. Barlow and Barlow Condensed use the [SIL Open Font License 1.1](native/assets/fonts/OFL.txt). Desktop packages include the Godot Engine and third-party notices.

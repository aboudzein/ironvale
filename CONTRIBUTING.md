# Contributing to Ironvale

Start with [desktop setup and controls](README.md#play-on-desktop). A useful bug report includes the game version, operating system, active packs, wave number, buildings and upgrades, steps to reproduce and what you expected to happen.

## Choose a home for your feature

Use a [JSON pack or trusted source module](native/EXTENSIONS.md) for removable features. The [architecture guide](ARCHITECTURE.md) covers the game rules, client, extension kernel and launch sequence. Keep presentation out of the simulation. Put tests alongside the relevant suite under `native/tests/`.

## Test a change

With Godot 4.8 on your path, run these from the repository root.

```sh
scripts/test-native.sh
godot --path native
```

The script imports the project, runs the simulation, industry, army, save, model, registry and client tests, then imports a clean copy without packs or source modules. Set `GODOT` to an alternate editor executable if needed. For packaging changes, run `scripts/build-macos.sh` on Apple silicon or `scripts/build-native.sh` on Linux and test the extracted game.

Try an extension with a new skirmish, disable it, then start another. Check that changes never rewrite a battle in progress. For a balance change, describe the trade-off and give a reproducible build order or automated test. For a layout change, check a windowed game and fullscreen. Try a custom HQ, rotate the camera and check selection, construction, radar and fog alignment.

For the earlier browser prototype or shared artwork, also run `npm ci`, `npm run check`, `npm test`, `npm run build` and `npm run build:core`. Open the standalone files in `dist/` offline and play the affected scenario.

## Sharing work

- Keep each commit focused, independently meaningful and runnable. Explain why a gameplay change helps the player.
- Maintainers push directly to `main` after testing. Outside contributors can submit a pull request from a fork. Preserve individual commits. Squash merging is disabled. Never force-push to `main`.
- Keep credentials, tokens, generated builds, Godot's local cache and dependency directories out of version control. Commit the source assets, their import settings and script UIDs.
- Include the origin and license of new assets in the [asset notes](assets/README.md). Use original or compatibly licensed material that others can redistribute and modify.

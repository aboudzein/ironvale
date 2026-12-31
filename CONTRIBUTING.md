# Contributing to Ironvale

Start with the [setup and controls](README.md#play). A useful bug report includes the browser, wave number, buildings and upgrades, steps to reproduce, and what you expected to happen.

## Where code belongs

Start with the [engine architecture](ARCHITECTURE.md). Put gameplay rules and authored content in the headless game, browser presentation in the client, and removable features in their own plugin folders. Keep plugin registration in `src/app/main.ts` and use public module entries. Mirror the relevant ownership area under `tests/`. Dependency checks run with the rest of the tests.

## Testing a change

Run these checks from the repository root after `npm ci`.

```sh
npm run check
npm test
npm run build
npm run build:core
```

Open `dist/ironvale.html` and `dist/ironvale-core.html` offline and play through the affected scenario. For a balance change, describe the trade-off and give a reproducible build order or automated test. For a control or layout change, verify the affected actions at desktop and narrow window sizes.

## Sharing work

- Keep each commit focused, independently meaningful and runnable. Explain why a gameplay change helps the player.
- Maintainers push directly to `main` after testing. Outside contributors can submit a pull request from a fork. Preserve individual commits. Squash merging is disabled. Never force-push to `main`.
- Keep credentials, tokens, local settings, generated builds and dependency directories out of version control.
- Include the origin and license of new assets in the [asset notes](assets/README.md). Use original or compatibly licensed material that others can redistribute and modify.

#!/usr/bin/env bash
# Compare the complete decoded maps and interleave old and new collision queries.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch"/{game,previous}
cp -R native/{contracts,maps} scripts/benchmark-coast.gd "$scratch/"
cp native/game/terrain.gd "$scratch/game/"
git show 2b897dd:native/contracts/map_definition.gd > "$scratch/previous/map_definition.gd"
git show 2b897dd:native/game/terrain.gd | sed 's@res://contracts/@res://previous/@g' > "$scratch/previous/terrain.gd"
printf 'config_version=5\n' > "$scratch/project.godot"
"${GODOT:-godot}" --headless --path "$scratch" --script res://benchmark-coast.gd -- \
    "$PWD/native/maps/twin-lakes.json" "$PWD/native/maps/highland-reach.json" "$PWD/examples/maps/foundry-plains.json"

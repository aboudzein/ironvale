#!/usr/bin/env bash
# Alternate the released and current simulation in the same process.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
git archive 2b897dd native/game native/tests/support/stage.gd | tar -x -C "$scratch"
mv "$scratch/native/game" "$scratch/released"
mv "$scratch/native/tests/support/stage.gd" "$scratch/released/"
find "$scratch/released" -name '*.gd' -exec sed -i.bak 's@res://game/@res://released/@g' {} +
cp -R native/{contracts,game,maps} scripts/{skirmish-load,benchmark-sea,benchmark-air,benchmark-fleet}.gd "$scratch"
mkdir -p "$scratch/tests/support"
cp native/tests/support/stage.gd "$scratch/tests/support/"
printf 'config_version=5\n' > "$scratch/project.godot"
"${GODOT:-godot}" --headless --path "$scratch" --script "res://benchmark-${1:-sea}.gd"

#!/usr/bin/env bash
# Compare 0.13 with the released rules in one process. Pass replay or benchmark.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
git archive 55e36f4 native/game | tar -x -C "$scratch"
mv "$scratch/native/game" "$scratch/released"
find "$scratch/released" -name '*.gd' -exec sed -i.bak 's@res://game/@res://released/@g' {} +
cp -R native/{contracts,game,maps} native/tests/fixtures/skirmish-012 scripts/skirmish-load.gd "scripts/${1:-replay}-air.gd" "$scratch"
printf 'config_version=5\n' > "$scratch/project.godot"
"${GODOT:-godot}" --headless --path "$scratch" --script "res://${1:-replay}-air.gd"

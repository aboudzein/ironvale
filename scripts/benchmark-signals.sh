#!/usr/bin/env bash
# Isolate the released rules so both games can take turns in the same process.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
git archive "${1:-6d8af3c}" native/game | tar -x -C "$scratch"
mv "$scratch/native/game" "$scratch/released"
find "$scratch/released" -name '*.gd' -exec sed -i.bak 's@res://game/@res://released/@g' {} +
cp -R native/{contracts,game,maps} scripts/{skirmish-load,benchmark-signals}.gd "$scratch"
printf 'config_version=5\n' > "$scratch/project.godot"
"${GODOT:-godot}" --headless --path "$scratch" --script res://benchmark-signals.gd

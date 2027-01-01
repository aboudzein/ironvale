#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
git archive 2b897dd native/game | tar -x -C "$scratch"
mv "$scratch/native/game" "$scratch/released"
find "$scratch/released" -name '*.gd' -exec sed -i.bak 's@res://game/@res://released/@g' {} +
cp -R native/{contracts,game,maps} native/tests/fixtures/skirmish-01{1,2,3} scripts/replay-sea.gd "$scratch"
printf 'config_version=5\n' > "$scratch/project.godot"
if [[ $# == 0 ]]; then set -- 011 012 013; fi
"${GODOT:-godot}" --headless --path "$scratch" --script "res://replay-sea.gd" -- "$@"

#!/usr/bin/env bash
# Buildings that nobody turns have to play exactly like those of f6f9346, before they
# could. JOBS says how many matches run at a time.
#
# Three of these matches are expected to differ, because a unit used to be held in the gap
# beside its door: twin-lakes with seed 2, late.iv of 0.13 and 0.14, and wings.iv of 0.13
# to 0.15. No other match may.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
git archive f6f9346 native/game | tar -x -C "$scratch"
mv "$scratch/native/game" "$scratch/released"
find "$scratch/released" -name '*.gd' -exec sed -i.bak 's@res://game/@res://released/@g' {} +
cp -R native/{contracts,game,maps} native/tests/fixtures scripts/replay-turning.gd "$scratch"
printf 'config_version=5\n' > "$scratch/project.godot"
if [[ $# == 0 ]]; then
  for map in "$PWD"/native/maps/*.json "$PWD"/examples/maps/foundry-plains.json; do
    for seed in 1 2 3; do printf '%s %s\n' "$map" "$seed"; done
    printf '%s %s start\n' "$map" 4
  done
  ls "$scratch"/fixtures/skirmish-01{1,2,3,4,5}/*.iv
else
  printf '%s\n' "$*"
fi > "$scratch/list"
export scratch godot="${GODOT:-godot}"
xargs -P "${JOBS:-2}" -L 1 bash -c '"$godot" --headless --max-fps 0 --path "$scratch" --script res://replay-turning.gd -- "$@" 2>&1 | grep -v "^Godot Engine\|^$"; exit "${PIPESTATUS[0]}"' _ < "$scratch/list"

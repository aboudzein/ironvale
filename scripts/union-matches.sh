#!/usr/bin/env bash
# Single match: scripts/union-matches.sh highland-reach medium 3 shadow rush
# No arguments: ten ranked games per map and all three player openings on every map.
# For a fresh comparison keep the original pairing order and vary only seeds.
# FIRST_SEED=41 ROUNDS=20 RANKED_ONLY=1 TIMING=1 scripts/union-matches.sh
# SWAP=1 RANKED_ONLY=1 scripts/union-matches.sh
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# -gt 0 ]]; then
  map="native/maps/$1.json"
  [[ -f "$map" ]] || map="examples/maps/$1.json"
  [[ -f "$map" && $# -ge 5 ]] || { echo 'Expected map size seed Union-style player-policy [time] [decisions] [swap]' >&2; exit 2; }
  shift
  exec "${GODOT:-godot}" --headless --path native --script res://tests/union_match.gd -- "$PWD/$map" "$@"
fi
logs="${LOGS:-$(mktemp -d)}"
mkdir -p "$logs"
echo "Match logs in $logs"
# Run both sides of every style pairing. Rotate size and opponent so
# seeds six apart never repeat the same matchup on the same map.
styles=(armor air shadow)
opponents=(air shadow air shadow armor armor shadow armor armor air)
matches=()
for map in highland-reach twin-lakes foundry-plains; do
  for ((round=0; round<${ROUNDS:-10}; round++)); do
    seed=$((${FIRST_SEED:-1} + round))
    # Repeat the same ten pairings for each new block of seeds.
    pairing=$((round % 10))
    union=${styles[$((pairing%3))]}
    opponent=${opponents[$pairing]}
    size=medium
    if ((pairing % 2 == 1)); then size=large; fi
    matches+=("$map $size $seed $union $opponent")
  done
  if [[ ${RANKED_ONLY:-0} != 1 ]]; then
    for size in small medium large; do
      for opening in idle rush builder; do
        matches+=("$map $size 42 armor $opening")
      done
    done
  fi
done
export logs
printf '%s\n' "${matches[@]}" | xargs -P "${JOBS:-4}" -n 5 bash -c '
  file="$logs/$1-$2-$3-$4-$5.log"
  flags=()
  if [[ ${TIMING:-0} == 1 || ${DECISIONS:-0} == 1 ]]; then flags+=(time); fi
  if [[ ${DECISIONS:-0} == 1 ]]; then flags+=(decisions); fi
  if [[ ${SWAP:-0} == 1 ]]; then flags+=(swap); fi
  scripts/union-matches.sh "$@" "${flags[@]}" > "$file" 2>&1
  result=$?
  grep "^RESULT" "$file" || result=1
  if grep -q "ERROR:" "$file"; then result=1; fi
  if ((result)); then echo "Check $file" >&2; fi
  exit "$result"
' _

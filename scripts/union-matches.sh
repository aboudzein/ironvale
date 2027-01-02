#!/usr/bin/env bash
# Single match: scripts/union-matches.sh highland-reach medium 3 shadow rush
# No arguments: ten ranked games per map and all three player openings on every map.
# For a fresh comparison keep the original pairing order and vary only seeds.
# FIRST_SEED=41 ROUNDS=20 RANKED_ONLY=1 TIMING=1 scripts/union-matches.sh
# SWAP=1 RANKED_ONLY=1 scripts/union-matches.sh
# HACK_PAIRS=1 FIRST_SEED=91 scripts/union-matches.sh
# AIR_PAIRS=1 FIRST_SEED=151 scripts/union-matches.sh
# SMALL_ONLY=1 FIRST_SEED=121 scripts/union-matches.sh
# SHADOW_OPENINGS=1 scripts/union-matches.sh
# CEASEFIRES=1 JOBS=4 scripts/union-matches.sh  # 45 minutes of peace on each map in each style
# STRATEGIC_SERIES=1 JOBS=4 scripts/union-matches.sh  # 40 ranked, 30 Small, 10 rich and 36 openings
# SEA_PAIRS=1 scripts/union-matches.sh   # twenty distinct fleet games
# SEA_SERIES=1 JOBS=4 scripts/union-matches.sh   # ranked, openings, pairs and manual starts
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# -gt 0 ]]; then
  map="native/maps/$1.json"
  [[ -f "$map" ]] || map="examples/maps/$1.json"
  [[ -f "$map" && $# -ge 5 ]] || { echo 'Expected map size seed Union-style player-policy [time] [decisions] [swap] [early] [bank]' >&2; exit 2; }
  shift
  exec "${GODOT:-godot}" --headless --max-fps 0 --path native --script res://tests/union_match.gd -- "$PWD/$map" "$@"
fi
logs="${LOGS:-$(mktemp -d)}"
mkdir -p "$logs"
echo "Match logs in $logs"
# Run both sides of every style pairing. Rotate size and opponent so
# seeds six apart never repeat the same matchup on the same map.
styles=(armor air shadow)
opponents=(air shadow air shadow armor armor shadow armor armor air)
matches=()
maps=(highland-reach twin-lakes foundry-plains kestrel-sound)
if [[ ${CEASEFIRES:-0} == 1 ]]; then
  for map in "${maps[@]}"; do
    path="native/maps/$map.json"
    [[ -f "$path" ]] || path="examples/maps/$map.json"
    for style in "${styles[@]}"; do
      printf '%s\0' "$PWD/$path" "$style" "$logs/$map-$style.log"
    done
  done | nice -n 5 xargs -0 -P "${JOBS:-4}" -n 3 bash -c '
    status=0
    "${GODOT:-godot}" --headless --max-fps 0 --path native --script res://tests/union_strategy_test.gd -- ceasefire "$1" "$2" >"$3" 2>&1 || status=1
    grep "^QUIET" "$3" || status=1
    if grep -q "ERROR:" "$3"; then status=1; fi
    if ((status)); then echo "Check $3" >&2; fi
    exit "$status"
  ' _
  exit
fi
if [[ ${SEA_SERIES:-0} == 1 || ${SEA_PAIRS:-0} == 1 ]]; then
  # Compare fleets on five openings at each size. Swap who may buy
  # ships within each pairing, with a fresh seed for every battle.
  sizes=(medium large)
  shores=("" swap start=1 start=2 start=3)
  for ((i=0; i<10; i++)); do
    for leg in 0 1; do
      seed=$((${SEA_SEED:-211} + i + leg*10))
      fleet=rival-sails
      if ((leg)); then fleet=player-sails; fi
      shore=${shores[i%5]}
      matches+=("kestrel-sound ${sizes[i/5]} $seed ${styles[i%3]} ${opponents[i]} $fleet${shore:+ $shore}")
    done
  done
fi
if [[ ${SEA_SERIES:-0} == 1 ]]; then
  # Seven replays per inland map and nine battles on the Sound.
  sizes=(medium large)
  for ((i=0; i<30; i++)); do
    map=$((i%4))
    j=$((i/4+map))
    if ((i>=28)); then map=3; j=$((i/4+i-25)); fi
    seed=$((${FIRST_SEED:-141}+i))
    matches+=("${maps[map]} ${sizes[j%2]} $seed ${styles[j%3]} ${opponents[j%10]}")
  done
  for size in small medium large; do
    for opening in idle rush builder; do
      matches+=("kestrel-sound $size 42 armor $opening")
    done
  done
  for site in 0 1 2 3; do
    matches+=("kestrel-sound medium 191 shadow shadow start=$site")
  done
elif [[ ${STRATEGIC_SERIES:-0} == 1 ]]; then
  sizes=(medium large)
  for ((i=0; i<80; i++)); do
    map=$((i%4))
    j=$(((i/4+map)%10))
    size=${sizes[j%2]}
    bonus=
    if ((i>=70)); then
      bonus=" bank"
    elif ((i>=40)); then
      size=small
    fi
    seed=$((${FIRST_SEED:-241}+i))
    matches+=("${maps[map]} $size $seed ${styles[j%3]} ${opponents[j]}$bonus")
  done
  for map in "${maps[@]}"; do
    for size in small medium large; do
      for opening in idle rush builder; do
        matches+=("$map $size 42 armor $opening")
      done
    done
  done
elif [[ ${SEA_PAIRS:-0} == 1 ]]; then
  : # Only the fleet comparisons above.
elif [[ ${SEA_REPLAY:-0} == 1 ]]; then
  # The original 0.14 cases remain available as regressions.
  sizes=(medium large)
  for ((i=0; i<10; i++)); do
    matches+=("kestrel-sound ${sizes[i/2%2]} $((181+i)) shadow shadow pair")
  done
elif [[ ${AIR_PAIRS:-0} == 1 ]]; then
  for ((round=0; round<10; round++)); do
    seed=$((${FIRST_SEED:-151} + round))
    size=medium
    if ((round / 2 % 2)); then size=large; fi
    matches+=("${maps[$((round%3))]} $size $seed air air")
  done
elif [[ ${HACK_PAIRS:-0} == 1 ]]; then
  for ((round=0; round<10; round++)); do
    seed=$((${FIRST_SEED:-91} + round))
    size=medium
    if ((round / 2 % 2)); then size=large; fi
    style=${styles[$((round%2))]}
    matches+=("${maps[$((round%3))]} $size $seed $style $style")
  done
elif [[ ${SHADOW_OPENINGS:-0} == 1 ]]; then
  for map in "${maps[@]}"; do
    for opening in idle rush builder; do
      matches+=("$map small 42 shadow $opening")
    done
  done
else
  for map in "${maps[@]}"; do
    for ((round=0; round<${ROUNDS:-10}; round++)); do
      seed=$((${FIRST_SEED:-1} + round))
      # Repeat the same ten pairings for each new block of seeds.
      pairing=$((round % 10))
      union=${styles[$((pairing%3))]}
      opponent=${opponents[$pairing]}
      size=medium
      if ((pairing % 2 == 1)); then size=large; fi
      if [[ ${SMALL_ONLY:-0} == 1 ]]; then size=small; fi
      matches+=("$map $size $seed $union $opponent")
    done
    if [[ ${RANKED_ONLY:-0} != 1 && ${SMALL_ONLY:-0} != 1 ]]; then
      for size in small medium large; do
        for opening in idle rush builder; do
          matches+=("$map $size 42 armor $opening")
        done
      done
    fi
  done
fi
export logs
printf '%s\n' "${matches[@]}" | nice -n 5 xargs -P "${JOBS:-4}" -L 1 bash -c '
  file="$logs/$1-$2-$3-$4-$5.log"
  if [[ ${6:-} == *-sails ]]; then file="${file%.log}-$6.log"; fi
  if [[ ${6:-} == pair ]]; then
    status=0
    starts=()
    if (($3 % 2 == 0)); then starts=(swap); fi
    for fleet in rival-sails player-sails; do
      pair="${file%.log}-$fleet.log"
      scripts/union-matches.sh "${@:1:5}" "$fleet" "${starts[@]}" >"$pair" 2>&1 || status=1
      grep "^RESULT" "$pair" || status=1
      if grep -q "ERROR:" "$pair"; then status=1; fi
    done
    exit "$status"
  fi
  if [[ ${6:-} == start=* ]]; then file="${file%.log}-$6.log"; fi
  if [[ ${AIR_PAIRS:-0} == 1 ]]; then
    status=0
    flyer=rival
    defender=player
    if (($3 % 2 == 0)); then flyer=player; defender=rival; fi
    # Replay the same starts, first with neither wing and then changing
    # one purchasing decision at a time.
    for config in ground open covered both; do
      flags=("$flyer-flies")
      if [[ $config == ground ]]; then flags=(ground-only); fi
      if [[ $config == covered || $config == both ]]; then flags+=("$defender-covers"); fi
      if [[ $config == both ]]; then flags+=("$defender-flies"); fi
      pair="${file%.log}-$config.log"
      scripts/union-matches.sh "$@" "${flags[@]}" > "$pair" 2>&1 || status=1
      grep "^RESULT" "$pair" || status=1
      if grep -q "ERROR:" "$pair"; then status=1; fi
    done
    exit "$status"
  fi
  if [[ ${HACK_PAIRS:-0} == 1 ]]; then
    status=0
    for hacker in rival-hacks player-hacks; do
      pair="${file%.log}-$hacker.log"
      scripts/union-matches.sh "$@" "$hacker" > "$pair" 2>&1 || status=1
      grep "^RESULT" "$pair" || status=1
      if grep -q "ERROR:" "$pair"; then status=1; fi
    done
    exit "$status"
  fi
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

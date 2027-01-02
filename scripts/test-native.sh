#!/usr/bin/env bash
# Runs every suite, several at once, then checks two smaller copies of the game.
#   scripts/test-native.sh              half of the processors, one suite at a time on a small computer
#   JOBS=4 scripts/test-native.sh       this many at once
#   LOGS=folder scripts/test-native.sh  keep the complete log of every suite in this folder
# Every suite has its own folder for saves, settings and temporary files. The totals
# appear in the order of the list. One failure does not stop the others. All failures
# are shown at the end, and the exit code is only 0 if everything ran and passed.
# It is written for the old bash of macOS too.
set -euo pipefail
cd "$(dirname "$0")/.."
godot="${GODOT:-godot}"
jobs="${JOBS:-$(($(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2) / 2))}"
if [[ -z ${JOBS:-} ]] && ((jobs < 1)); then jobs=1; fi
[[ $jobs =~ ^[1-9][0-9]*$ ]] || { echo "JOBS has to be a number from 1, not '$jobs'" >&2; exit 2; }
scratch="$(mktemp -d)"
logs="${LOGS:-$scratch/logs}"
mkdir -p "$logs" "$scratch"/{results,taken,homes}
logs="$(cd "$logs" && pwd)"
workers=()

finish() {
  local pid
  for pid in ${workers[@]+"${workers[@]}"}; do kill "$pid" 2>/dev/null || true; done
  wait 2>/dev/null || true
  rm -rf "$scratch"
}
trap finish EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

# One suite to a line, so that two branches can each add theirs.
suites=(
  architecture
  coast
  shore
  seascape
  skirmish_catalogs
  every_building
  strategic
  strategic_save
  strategic_orders
  coast_orders
  skirmish_air
  skirmish_sea
  sea_combat
  sea_dock
  sea_match
  sea_routes
  sea_mix
  skirmish_anti_air
  skirmish_sorties
  skirmish_flight
  skirmish_base
  turning
  skirmish_routes
  skirmish_industry
  skirmish_combat
  skirmish_orders
  skirmish_service
  skirmish_save
  skirmish_signals
  skirmish_projects
  skirmish_intrusions
  skirmish_freight
  skirmish_directives
  skirmish_legacy
  skirmish_releases
  skirmish_slots
  union
  union_roads
  union_strategy
  union_defense
  union_signals
  union_air
  union_sea
  spacing
  vision
  targeting
  simulation
  extensions
  pack_buildings
  skirmish_modules
  music
  army
  industry
  models
  library
  fort
  freight_veil
  air_models
  sea_models
  rocketry
  station_models
  grounds
  city
  large_city
  save_slots
  wave_save
  behavior
  defenses
  haul_routes
  hauling
  terrain
  selection
  skirmish_commands
  skirmish_air_input
  skirmish_sea_input
  skirmish_input
  skirmish_strategic_input
  skirmish_signal_input
  dispatch
  automation
  planning_input
  turning_input
  draws
  wear
  blasts
  field
  sky
  marks
  wing
  armada
  launches
  rehearsal
  menu_rehearsal
  client
  skirmish_client
  skirmish_sea_client
  console
  console_pace
  console_strategic
)
# These fail if something takes too long, so they run by themselves at the end.
alone=(
  grounds
)
# The slowest ones start first, so that nobody waits for a late one at the end.
slowest=(
  console
  fresh_copy
  skirmish_match
  field
  skirmish_releases
  console_pace
  rehearsal
  skirmish_client
)

# Some script failures only show up in Godot's log, even on a zero exit.
# Nobody looks at a headless picture, so nothing has to wait for the next one.
# Without a window Godot rests 7 ms after each frame, unless frames have a fixed length.
child=
run() {
  local code=0 part="$home/log"
  "$godot" --headless --max-fps 0 --fixed-fps 60 --path "$@" > "$part" 2>&1 &
  child=$!
  wait "$child" || code=$?
  child=
  cat "$part" >> "$log"
  if ((code)); then
    problem="exit code $code"
  elif grep -Eq '(^|[[:space:]])(SCRIPT )?ERROR:|instances were leaked' "$part"; then
    problem="errors in its log"
  elif [[ " $* " != *" --import "* ]] && ! grep -q 'passed, .*failed' "$part"; then
    problem="ended without a total"
  else
    return 0
  fi
  return 1
}

suite() {
  local maps=()
  case "$1" in
    maps | union_base) maps=(-- "$PWD"/examples/maps/*.json) ;;
    skirmish_match) maps=(-- "$PWD/examples/maps/foundry-plains.json") ;;
  esac
  run native --script "res://tests/$1_test.gd" ${maps[@]+"${maps[@]}"}
}

# Run the campaign without the application, loader, display or optional code.
standalone_simulation() {
  local rules="$home/rules"
  mkdir -p "$rules/tests" &&
    printf 'config_version=5\n' > "$rules/project.godot" &&
    cp -R native/{contracts,game,maps} "$rules/" &&
    cp native/tests/simulation_test.gd "$rules/tests/" &&
    cp native/game/structures/district.gd "$rules/game/structures/annex.gd" &&
    cp native/tests/skirmish_extra_test.gd "$rules/tests/" &&
    run "$rules" --import &&
    run "$rules" --script res://tests/skirmish_extra_test.gd &&
    run "$rules" --script res://tests/simulation_test.gd
}

# Import from scratch with both optional directories physically absent. Then one
# rules file and one model file must be all that a new building takes.
fresh_copy() {
  local core="$home/core"
  mkdir "$core" &&
    cp -R native/{app,assets,client,contracts,game,kernel,maps,tests,project.godot} "$core/" &&
    run "$core" --import &&
    run "$core" --script res://tests/client_test.gd &&
    run "$core" --script res://tests/skirmish_client_test.gd &&
    cp native/game/structures/yard.gd "$core/game/structures/annex.gd" &&
    cp native/client/models/structures/yard.gd "$core/client/models/structures/annex.gd" &&
    run "$core" --import &&
    run "$core" --script res://tests/skirmish_addition_test.gd
}

# Plays one entry and leaves a line with its seconds and its problem, if it has one.
play() {
  local name="$1" problem= began=$SECONDS
  local home="$scratch/homes/$name" log="$logs/$name.log"
  mkdir -p "$home"/{data,config,cache,tmp}
  export XDG_DATA_HOME="$home/data" XDG_CONFIG_HOME="$home/config" XDG_CACHE_HOME="$home/cache" TMPDIR="$home/tmp"
  : > "$log"
  case "$name" in
    import) run native --import ;;
    standalone_simulation | fresh_copy) "$name" ;;
    *) suite "$name" ;;
  esac || problem="${problem:-could not prepare its copy}"
  rm -rf "$home"
  echo "$((SECONDS - began)) $problem" > "$scratch/results/$name.part"
  mv "$scratch/results/$name.part" "$scratch/results/$name"
}

# Takes the next entry that nobody has until none is left.
work() {
  local name
  trap 'if [[ -n $child ]]; then kill "$child" 2>/dev/null; fi; exit 1' TERM
  for name in "$@"; do
    if mkdir "$scratch/taken/$name" 2>/dev/null; then play "$name"; fi
  done
}

working() {
  local pid
  for pid in "${workers[@]}"; do
    if kill -0 "$pid" 2>/dev/null; then return 0; fi
  done
  return 1
}

failed=()
# Waits for each entry in turn and shows what it counted.
show() {
  local name seconds problem
  for name in "$@"; do
    until [[ -f $scratch/results/$name ]]; do
      if ! working && [[ ! -f $scratch/results/$name ]]; then
        echo "0 stopped before it had a result" > "$scratch/results/$name"
      fi
      sleep 0.2
    done
    read -r seconds problem < "$scratch/results/$name"
    case "$name" in
      standalone_simulation) echo "Checking the standalone simulation" ;;
      fresh_copy) echo "Checking a fresh copy without source modules or content packs, then with one more building" ;;
    esac
    grep 'passed, .*failed' "$logs/$name.log" 2>/dev/null || true
    if [[ -n $problem ]]; then
      echo "FAILED $name: $problem"
      failed+=("$name: $problem")
    fi
  done
}

# Starts this many workers on the entries and shows the results.
together() {
  local count="$1" i
  shift
  workers=()
  for ((i = 0; i < count; i++)); do
    work "${order[@]}" &
    workers+=($!)
  done
  show "$@"
  wait "${workers[@]}" || true
}

listed() {
  local name="$1" each
  shift
  for each in "$@"; do if [[ $each == "$name" ]]; then return 0; fi; done
  return 1
}

began=$SECONDS
order=(import)
together 1 import
if ((${#failed[@]} == 0)); then
  entries=()
  for name in maps union_base skirmish_match "${suites[@]}" standalone_simulation fresh_copy; do
    if ! listed "$name" "${alone[@]}"; then entries+=("$name"); fi
  done
  order=("${slowest[@]}" "${entries[@]}")
  together "$jobs" "${entries[@]}"
  order=("${alone[@]}")
  together 1 "${alone[@]}"
fi

played=("$scratch"/results/*)
for entry in ${failed[@]+"${failed[@]}"}; do
  printf '\n===== %s =====\n' "$entry" >&2
  cat "$logs/${entry%%:*}.log" >&2 || true
done
echo
for entry in "${played[@]}"; do cat "$logs/$(basename "$entry").log"; done | awk -v runs="${#played[@]}" -v jobs="$jobs" -v took="$((SECONDS - began))" '
  match($0, /[0-9]+ passed, [0-9]+ failed/) { split(substr($0, RSTART, RLENGTH), n, " "); good += n[1]; bad += n[3]; totals++ }
  END { printf "%d runs with %d totals: %d checks passed, %d failed. %d min %02d s with %d at once.\n", runs, totals, good, bad, took / 60, took % 60, jobs }'
echo "Slowest: $(for entry in "${played[@]}"; do read -r seconds _ < "$entry"; echo "$seconds $(basename "$entry")"; done | sort -rn | head -n 8 | awk '{ printf "%s%s %d s", (NR > 1 ? ", " : ""), $2, $1 }')"
if ((${#failed[@]})); then
  echo "${#failed[@]} failed:"
  printf '  %s\n' "${failed[@]}"
  exit 1
fi
echo "Everything passed"

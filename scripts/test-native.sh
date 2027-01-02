#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
godot="${GODOT:-godot}"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

# Some script failures only show up in Godot's log, even on a zero exit.
# Nobody looks at a headless picture, so nothing has to wait for the next one.
run() {
  if ! "$godot" --headless --max-fps 0 --path "$@" > "$scratch/log" 2>&1 ||
      grep -Eq '(^|[[:space:]])(SCRIPT )?ERROR:|instances were leaked' "$scratch/log"; then
    cat "$scratch/log" >&2
    exit 1
  fi
  grep 'passed, .*failed' "$scratch/log" || true
}

run native --import
run native --script res://tests/maps_test.gd -- "$PWD"/examples/maps/*.json
run native --script res://tests/union_base_test.gd -- "$PWD"/examples/maps/*.json
run native --script res://tests/skirmish_match_test.gd -- "$PWD/examples/maps/foundry-plains.json"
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
for suite in "${suites[@]}"; do
  run native --script "res://tests/${suite}_test.gd"
done

# Run the campaign without the application, loader, display or optional code.
echo "Checking the standalone simulation"
mkdir -p "$scratch/rules/tests"
printf 'config_version=5\n' > "$scratch/rules/project.godot"
cp -R native/{contracts,game,maps} "$scratch/rules/"
cp native/tests/simulation_test.gd "$scratch/rules/tests/"
cp native/game/structures/district.gd "$scratch/rules/game/structures/annex.gd"
cp native/tests/skirmish_extra_test.gd "$scratch/rules/tests/"
run "$scratch/rules" --import
run "$scratch/rules" --script res://tests/skirmish_extra_test.gd
run "$scratch/rules" --script res://tests/simulation_test.gd

# Import from scratch with both optional directories physically absent.
echo "Checking a fresh copy without source modules or content packs"
mkdir "$scratch/core"
cp -R native/{app,assets,client,contracts,game,kernel,maps,tests,project.godot} "$scratch/core/"
run "$scratch/core" --import
run "$scratch/core" --script res://tests/client_test.gd
run "$scratch/core" --script res://tests/skirmish_client_test.gd

# One rules file and one model file must be all that a new building takes.
echo "Checking a copy with one more building"
cp native/game/structures/yard.gd "$scratch/core/game/structures/annex.gd"
cp native/client/models/structures/yard.gd "$scratch/core/client/models/structures/annex.gd"
run "$scratch/core" --import
run "$scratch/core" --script res://tests/skirmish_addition_test.gd

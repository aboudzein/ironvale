#!/usr/bin/env bash
# Runs only the suites that a change can affect, with the rules of test-native.sh.
#   scripts/test-changed.sh           all changes since this branch left main, committed or not
#   scripts/test-changed.sh COMMIT    since this commit, for example the last one you tested
#   scripts/test-changed.sh --list    only says which suites, and why. A commit can follow
# JOBS and LOGS work as in test-native.sh. In doubt a suite runs. Before a release run
# them all with TRACE=1 scripts/test-native.sh, which also checks the choice made here.
set -euo pipefail
cd "$(dirname "$0")/.."
godot="${GODOT:-godot}"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
only=run
case "${1:-}" in
  --list) only=list; shift ;;
  --check) only=check; opened="$2"; shift 2 ;;
esac

changes() {
  git -c core.quotePath=false diff --name-only --no-renames "$1" --
  git -c core.quotePath=false ls-files --others --exclude-standard
}

# Whether a file is still the same when one leaves out the lines that sed is told.
same_but() {
  [[ -f $2 ]] && cmp -s <(git show "$1:$2" 2>/dev/null | sed "$3") <(sed "$3" "$2")
}

# Godot reads the text of the files without opening the game.
ask() {
  mkdir -p "$scratch"/{empty,home}
  printf 'config_version=5\n' > "$scratch/empty/project.godot"
  git -c core.quotePath=false ls-files --cached --others --exclude-standard | sort -u > "$scratch/files"
  scripts/test-native.sh --names > "$scratch/names"
  XDG_DATA_HOME="$scratch/home" XDG_CONFIG_HOME="$scratch/home" XDG_CACHE_HOME="$scratch/home" \
    "$godot" --headless --quit-after 2 --path "$scratch/empty" --script "$PWD/scripts/affected.gd" -- \
    root="$PWD" files="$scratch/files" suites="$scratch/names" "$@" > "$scratch/said" 2>&1 || return 1
  ! grep -q 'ERROR:' "$scratch/said"
}

if [[ $only == check ]]; then
  result=0
  ask traces="$opened" || result=1
  grep -v '^Godot Engine\|^$' "$scratch/said" || true
  exit "$result"
fi

if [[ $# -gt 0 ]]; then
  base="$(git rev-parse --verify --quiet "$1^{commit}")" || { echo "There is no commit '$1'" >&2; exit 2; }
else
  # The latest commit that is also in main, here or as published. On main itself only the
  # published one counts.
  base=
  for main in main origin/main; do
    if [[ $main == "$(git branch --show-current)" ]] || ! git rev-parse --verify --quiet "$main" >/dev/null; then continue; fi
    found="$(git merge-base HEAD "$main")" || continue
    if [[ -z $base ]] || git merge-base --is-ancestor "$base" "$found"; then base="$found"; fi
  done
  if [[ -z $base ]]; then echo "Say since which commit, there is no main here" >&2; exit 2; fi
fi
changes "$base" | sort -u > "$scratch/changed"
echo "$(grep -c . "$scratch/changed" || true) files changed since $(git log -1 --format='%h %s' "$base")"
# Two changes that nearly every branch makes, and that cannot reach everything.
if grep -qx scripts/test-native.sh "$scratch/changed" && same_but "$base" scripts/test-native.sh '/^suites=(/,/^)/d'; then
  echo "Only the list of suites changed in scripts/test-native.sh"
  sed -i.old '\#^scripts/test-native.sh$#d' "$scratch/changed"
fi
if grep -qx native/project.godot "$scratch/changed" && same_but "$base" native/project.godot '/^config\/version=/d'; then
  echo "Only the version changed in native/project.godot. It counts as a change of the scripts that show it"
  sed -i.old '\#^native/project.godot$#d' "$scratch/changed"
  git grep -l 'config/version' -- 'native/*.gd' >> "$scratch/changed"
fi
if ! ask changed="$scratch/changed" out="$scratch/picked" || [[ ! -f $scratch/picked ]]; then
  cat "$scratch/said" >&2
  echo "The choice failed. Run scripts/test-native.sh" >&2
  exit 1
fi
echo "Suites that can notice each of them:"
grep -v '^Godot Engine\|^$' "$scratch/said" | sort -rn || true
picked=()
while read -r name; do picked+=("$name"); done < "$scratch/picked"
if ((${#picked[@]} == 0)); then
  echo "No suite can notice these changes"
  exit
fi
echo
echo "${#picked[@]} of $(grep -c . "$scratch/names") suites: ${picked[*]}"
if [[ $only == list ]]; then exit; fi
echo
scripts/test-native.sh "${picked[@]}"

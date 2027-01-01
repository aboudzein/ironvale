#!/usr/bin/env bash
# Make a local Apple silicon build. Sign the complete bundle after adding licenses.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]]; then
  echo "Run this script on macOS with Godot 4.8 and the matching export templates." >&2
  exit 1
fi
godot="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
if [[ -z "${GODOT:-}" && ! -x "$godot" ]]; then
  godot=godot
fi
mkdir -p dist
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
app="$scratch/Ironvale.app"
resources="$app/Contents/Resources"
"$godot" --headless --path native --import
"$godot" --headless --path native --export-release macOS "$app"
"$godot" --headless --path native --script "$PWD/scripts/godot-notices.gd" -- "$resources/GODOT-NOTICES.txt"
cp LICENSE "$resources/"
cp native/assets/fonts/OFL.txt "$resources/BARLOW-OFL.txt"
/usr/bin/codesign --force --sign - --timestamp=none "$app"
/usr/bin/codesign --verify --strict "$app"
"$app/Contents/MacOS/Ironvale" --headless --quit-after 4
# Count what the packaged game can find against what is in the source. Release
# builds refuse outside scripts, so the editor opens the package instead.
"$godot" --headless --main-pack "$resources/Ironvale.pck" --script "$PWD/scripts/check-package.gd" -- \
  $(ls native/game/structures/*.gd | wc -l) $(ls native/game/units/*.gd | wc -l) \
  $(ls native/client/models/{structures,units}/*.gd | wc -l)
/usr/bin/ditto -c -k --keepParent "$app" "$scratch/Ironvale-macOS-arm64.zip"
mv "$scratch/Ironvale-macOS-arm64.zip" dist/
echo "Mac build ready in $PWD/dist/Ironvale-macOS-arm64.zip"

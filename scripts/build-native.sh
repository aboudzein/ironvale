#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
godot="${GODOT:-godot}"
mkdir -p dist
out="$PWD/dist"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
package="$scratch/Ironvale"
mkdir -p "$package"
"$godot" --headless --path native --import
"$godot" --headless --path native --export-release Linux "$package/Ironvale.x86_64"
"$godot" --headless --path native --script "$PWD/scripts/godot-notices.gd" -- "$package/GODOT-NOTICES.txt"
cp LICENSE native/app/icon.svg "$package/"
repo="https://github.com/aboudzein/ironvale"
sed -E "s@\]\(([a-zA-Z.][^:)]*)\)@]($repo/blob/main/\1)@g" README.md > "$package/README.md"
sed -E "s@\]\(\.\./examples/@](examples/@g; s@\]\(\.\./@]($repo/blob/main/@g; s@\]\((MODULES\.md|extensions/[^)]+)\)@]($repo/blob/main/native/\1)@g" native/EXTENSIONS.md > "$package/EXTENSIONS.md"
cp native/assets/fonts/OFL.txt "$package/BARLOW-OFL.txt"
cp scripts/install-linux.sh "$package/install.sh"
mkdir -p "$package/examples"
cp -R examples/harbor examples/relief examples/maps "$package/examples/"
sed -E "s@\]\((native/[^)]+)\)@]($repo/blob/main/\1)@g" MAPS.md > "$package/MAPS.md"
chmod +x "$package/Ironvale.x86_64"
"$package/Ironvale.x86_64" --headless --quit-after 4
# Count what the packaged game can find against what is in the source. Release
# builds refuse outside scripts, so the editor opens the package instead.
"$godot" --headless --main-pack "$package/Ironvale.x86_64" --script "$PWD/scripts/check-package.gd" -- \
  $(ls native/game/structures/*.gd | wc -l) $(ls native/game/units/*.gd | wc -l) \
  $(ls native/client/models/{structures,units}/*.gd | wc -l)
(cd "$scratch" && zip -qr Ironvale-linux-x86_64.zip Ironvale)
install -m755 "$package/Ironvale.x86_64" "$out/Ironvale.x86_64"
mv "$scratch/Ironvale-linux-x86_64.zip" "$out/"
echo "Linux build ready in $out/Ironvale-linux-x86_64.zip"

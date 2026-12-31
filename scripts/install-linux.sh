#!/usr/bin/env bash
# Run from the extracted Linux package. No administrator permissions needed.
set -euo pipefail
cd "$(dirname "$0")"
base="$HOME/.local/opt/ironvale"
apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
command="$HOME/.local/bin/ironvale"
if [[ -e "$command" || -L "$command" ]]; then
  if [[ ! -L "$command" || "$(readlink "$command")" != "$base/Ironvale.x86_64" ]]; then
    echo "Another program already uses $command" >&2
    exit 1
  fi
fi
mkdir -p "$base" "$apps" "$HOME/.local/bin"
install -m755 Ironvale.x86_64 "$base/Ironvale.x86_64.new"
mv "$base/Ironvale.x86_64.new" "$base/Ironvale.x86_64"
install -m644 icon.svg LICENSE GODOT-NOTICES.txt BARLOW-OFL.txt EXTENSIONS.md "$base/"
ln -sfn "$base/Ironvale.x86_64" "$command"
cat > "$apps/ironvale.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Ironvale
Comment=Build a city, train vehicles and defend your headquarters
Exec="$base/Ironvale.x86_64"
Icon=$base/icon.svg
Terminal=false
Categories=Game;StrategyGame;
StartupWMClass=Ironvale
DESKTOP
echo "Launch Ironvale from Applications or run $command"

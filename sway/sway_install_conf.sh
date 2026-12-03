#!/usr/bin/env bash
set -Eeuo pipefail
DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CFG="$HOME/.config"
for item in "sway:$DIR/config" "waybar:$DIR/../waybar/config" "wayvnc:$DIR/../wayvnc/config"; do
    install -Dm644 "${item#*:}" "$CFG/${item%%:*}/config"
done
[[ "${1:-}" == "vnc" ]] && "$DIR/../wayvnc/wayvnc_install_service.sh"
echo "Installation completed."
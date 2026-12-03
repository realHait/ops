#!/usr/bin/env bash
set -Eeuo pipefail

DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}"

# alacritty, sway, waybar
for pair in \
    "$DIR/../alacritty/alacritty.toml:$CFG/alacritty/alacritty.toml" \
    "$DIR/config:$CFG/sway/config" \
    "$DIR/../waybar/config:$CFG/waybar/config" \
do
    install -Dm644 -- "${pair%%:*}" "${pair#*:}"
done

install -m 700 "$DIR/../wayvnc/wayvnc_install_service.sh"
[[ ${1:-} != vnc ]] || "$DIR/../wayvnc/wayvnc_install_service.sh"

echo "Installation completed."

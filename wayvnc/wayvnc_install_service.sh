#!/usr/bin/env bash
set -Eeuo pipefail

: "${HOME:?HOME must be set}"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="$HOME/.config"
WAYVNC_DIR="$CONFIG_DIR/wayvnc"
UNIT_DIR="$CONFIG_DIR/systemd/user"

for file in config wayvnc_headless_sway.sh; do
  [[ -r "$SCRIPT_DIR/$file" ]] || { printf 'Missing required file: %s\n' "$SCRIPT_DIR/$file" >&2; exit 1; }
done
command -v systemctl >/dev/null || { echo 'systemctl is required' >&2; exit 1; }

mkdir -p "$WAYVNC_DIR" "$UNIT_DIR"
install -m 600 "$SCRIPT_DIR/config" "$WAYVNC_DIR/config"
install -m 700 "$SCRIPT_DIR/wayvnc_headless_sway.sh" "$WAYVNC_DIR/wayvnc_headless_sway.sh"

# Install and start the user service without interactive prompts.
cat > "$UNIT_DIR/wayvnc.service" <<'EOF'
[Unit]
Description=WayVNC headless session

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=%h/.config/wayvnc/wayvnc_headless_sway.sh

[Install]
WantedBy=default.target
EOF

systemctl --user daemon-reload
systemctl --user enable --now wayvnc.service

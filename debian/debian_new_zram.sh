#!/bin/bash
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "请以 root 运行" >&2; exit 1; }

apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y systemd-zram-generator

cat >/etc/systemd/zram-generator.conf <<'EOF'
[zram0]
zram-size = ram * 0.4
compression-algorithm = zstd
swap-priority = 100
EOF

systemctl daemon-reload
systemctl start dev-zram0.swap
zramctl
mkdir -p ~/.config/wayvnc
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cp $SCRIPT_DIR/config ~/.config/wayvnc/config
cp $SCRIPT_DIR/wayvnc_headless_sway.sh ~/.config/wayvnc/

# 创建服务文件
cat > ~/.config/systemd/user/wayvnc.service <<'EOF'
[Unit]
Description=My startup script

[Service]
Type=oneshot
ExecStart=%h/.config/wayvnc/wayvnc_headless_sway.sh

[Install]
WantedBy=default.target
EOF

# 重新加载配置，并启用服务
systemctl --user daemon-reload
systemctl --user enable --now start-script.service
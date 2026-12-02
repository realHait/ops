#!/usr/bin/env bash
set -Eeuo pipefail
[[ $EUID -eq 0 ]] || { echo "请以 root 运行。" >&2; exit 1; }
export DEBIAN_FRONTEND=noninteractive

# 安装字体与 sway 桌面组件
apt-get update
apt-get install -y fonts-noto-cjk wget unzip alacritty sway swayidle \
  swaylock wofi waybar brightnessctl wayvnc

# 下载并安装 JetBrains Mono Nerd Font
dir="/usr/share/fonts/JetBrainsMonoNerdFont"
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
wget -q 'https://github.com/ryanoasis/nerd-fonts/releases/download/v3.5.1/JetBrainsMono.zip' -O "$tmp"
install -d "$dir"
unzip -oq "$tmp" -d "$dir"
fc-cache -f "$dir"

# 移除不需要的桌面组件并清理依赖
apt-get purge -y foot wmenu
apt-get autoremove --purge -y

#!/usr/bin/env bash
set -Eeuo pipefail
[[ $EUID -eq 0 ]] || { echo "请以 root 运行。" >&2; exit 1; }
export DEBIAN_FRONTEND=noninteractive

# 安装字体与 sway 桌面组件
apt-get update
apt-get install -y fonts-noto-cjk-extra wget unzip alacritty sway swayidle \
  swaylock wofi waybar brightnessctl wayvnc

# 下载并安装 Source Code Pro Nerd Font
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
wget -q https://github.com/ryanoasis/nerd-fonts/releases/download/latest/SourceCodePro.zip \
  -O "$tmp/SourceCodePro.zip"
install -d /usr/share/fonts/truetype/source-code-pro-nerd
unzip -oq "$tmp/SourceCodePro.zip" -d /usr/share/fonts/truetype/source-code-pro-nerd
fc-cache -f

# 移除不需要的桌面组件并清理依赖
apt-get purge -y foot wmenu
apt-get autoremove --purge -y
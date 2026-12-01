#!/usr/bin/env bash
set -Eeuo pipefail

# Arch Linux Base Setup
# Execution order:
# 1. Check environment and script directory
# 2. Install rsync and reflector, update mirrors
# 3. Install base applications
# 4. Configure timezone, locale, hostname and network
# 5. Configure resolv.conf and clean journal logs
# 6. Disable unnecessary systemd services
# 7. Copy application configuration files
# 8. Enable services and set root shell

# 1. Environment
[[ $EUID -eq 0 ]] || { echo "Run as root!"; exit 1; }
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

# 2. Update mirrors
pacman -Syu --needed --noconfirm rsync reflector

reflector --verbose --threads 16 --score 128 -f 8 \
  --sort rate --completion-percent 100 --age 3 --delay 0.25 \
  --protocol https --ipv4 --save /etc/pacman.d/mirrorlist

# 3. Install applications
pacman -S --needed --noconfirm \
  dosfstools exfatprogs xfsprogs \
  htop lm_sensors fastfetch parted \
  rsync vim tree \
  zsh zsh-syntax-highlighting zsh-autosuggestions \
  zsh-completions starship \
  nftables iptables-nft \
  cronie openssh

# 4. System configuration
ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime

printf '%s\n' \
  'en_US.UTF-8 UTF-8' \
  'zh_CN.UTF-8 UTF-8' \
  'zh_CN.GB18030 GB18030' > /etc/locale.gen

locale-gen

cat > /etc/locale.conf <<'EOF'
LANG=en_US.UTF-8
LC_CTYPE=en_US.UTF-8
LC_ALL=en_US.UTF-8
EOF

echo 'FONT=sun12x22' > /etc/vconsole.conf

. /etc/os-release
echo "$ID" > /etc/hostname

sed -i 's/^AlternativeNamesPolicy/#AlternativeNamesPolicy/' \
  /usr/lib/systemd/network/99-default.link

# 5. Convert resolv.conf to an immutable regular file
if [[ -e /etc/resolv.conf || -L /etc/resolv.conf ]]; then
  chattr -i /etc/resolv.conf 2>/dev/null || true
  tmp=$(mktemp /etc/resolv.conf.XXXXXX)
  cat /etc/resolv.conf > "$tmp"
  mv -f "$tmp" /etc/resolv.conf
else
  : > /etc/resolv.conf
fi
chattr +i /etc/resolv.conf

journalctl --vacuum-size=16M
journalctl --vacuum-time=3d

# 6. Disable unnecessary services
systemctl disable --now \
  remote-fs.target \
  systemd-resolved.service \
  systemd-networkd.service \
  remote-cryptsetup.target

# 7. Copy application configurations
mkdir -p /etc/zsh /etc/iwd

cp "$SCRIPT_DIR/../ssh/sshd_config" /etc/ssh/sshd_config
cp "$SCRIPT_DIR/../zsh/zshrc" /etc/zshrc
cp -r "$SCRIPT_DIR/../nftables/nftables.d" \
      "$SCRIPT_DIR/../nftables/nftables.conf" /etc/
cp "$SCRIPT_DIR/../iwd/main.conf" /etc/iwd/

# 8. Enable services and configure root shell
systemctl enable cronie nftables sshd
usermod -s /usr/bin/zsh root

echo "Arch Linux base setup completed."

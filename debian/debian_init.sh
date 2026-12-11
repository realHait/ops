#!/usr/bin/env bash
set -Eeuo pipefail
[[ $EUID -eq 0 ]] || { echo "请以 root 运行。" >&2; exit 1; }
export DEBIAN_FRONTEND=noninteractive

# ── 系统、时区、语言、DNS、日志与服务配置 ──
apt-get update
apt-get install -y locales

for p in /bin/sh /usr/bin/sh; do ln -sfn /usr/bin/bash "$p"; done
ln -sfn /usr/share/zoneinfo/Asia/Shanghai /etc/localtime
printf '%s\n' 'en_US.UTF-8 UTF-8' 'zh_CN.UTF-8 UTF-8' 'zh_CN.GB18030 GB18030' > /etc/locale.gen
locale-gen
printf '%s\n' 'LANG=en_US.UTF-8' 'LC_CTYPE=en_US.UTF-8' 'LC_ALL=en_US.UTF-8' > /etc/locale.conf
. /etc/os-release
printf '%s\n' "${VERSION_CODENAME:-${ID:-Linux}}" > /etc/hostname

chattr -i /etc/resolv.conf 2>/dev/null || true
if [[ -e /etc/resolv.conf || -L /etc/resolv.conf ]]; then
  cp -Lpf /etc/resolv.conf /etc/resolv.conf.bak
fi
rm -f /etc/resolv.conf
echo 'nameserver 1.1.1.2' > /etc/resolv.conf
printf '%s\n' persistent ipv4only noalias 'nohook resolv.conf' > /etc/dhcpcd.conf

install -D -m 0644 /usr/lib/systemd/network/99-default.link /etc/systemd/network/99-default.link
sed -i -E 's/^[[:space:]]*(AlternativeNamesPolicy|AlternativeName)=.*/\1=/' \
  /etc/systemd/network/99-default.link || true
journalctl --vacuum-size=16M --vacuum-time=3d

for unit in apt-daily.timer apt-daily-upgrade.timer console-setup.service \
  e2scrub_all.timer e2scrub_reap.service dpkg-db-backup.timer \
  keyboard-setup.service systemd-networkd-wait-online.service; do
  systemctl --no-ask-password disable --now "$unit" ||
    printf '失败，跳过：%s\n' "$unit" >&2
done
systemctl --no-ask-password mask --now remote-fs.target ||
  echo "Mask remote-fs.target failed." >&2

# ── 软件更新、安装、清理与服务配置 ──
apt-get update
apt-get -y dist-upgrade
apt-get install -y ca-certificates cron dhcpcd fastfetch htop openssl openssh-server rsync tree vim starship bash-completion chrony

apt-get purge --auto-remove -y keyboard-configuration apt-utils exim4-base \
  wpasupplicant isc-dhcp-client isc-dhcp-common
apt-get autoremove --purge -y
apt-get clean

line='eval "$(starship init bash)"'
grep -qxF "$line" /root/.bashrc || printf '%s\n' "$line" >> /root/.bashrc

# 自定义 Bash 提示符（追加到 Starship 初始化之后）
if ! grep -qF '# Custom Bash prompt' /root/.bashrc; then
  cat >> /root/.bashrc <<'EOF'

# Custom Bash prompt
PS1='\n\[\e[35m\]\D{%a}\[\e[0m\] \[\e[31m\]\u\[\e[0m\]@\[\e[32m\]\[\e[0m\] \[\e[1;34m\]\w\[\e[0m\] \[\e[33m\]\D{%T}\[\e[0m\] '
EOF
fi

systemctl unmask dhcpcd.service || true
systemctl enable --now dhcpcd.service ssh.service
systemctl disable --now networking.service || echo "failed disable networking.service"

echo '# 可选安装: 无线网络管理 iwd
apt -y install iwd
Debian 配置完成，即将重启！'
systemctl reboot

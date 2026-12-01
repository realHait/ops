#!/usr/bin/env bash
set -Eeuo pipefail

# Arch Linux Auto Cleanup
# Execution order:
# 1. Check root privileges and commands
# 2. Clean expired pacman package cache
# 3. Remove orphan dependencies
# 4. Clean unused package database cache
# 5. Limit system journal logs
# 6. Clean expired temporary files
# 7. Clean root and user application caches
# 8. Clean thumbnails and trash
# 9. Display disk usage

# 1. Environment
[[ $EUID -eq 0 ]] || { echo "Run as root!"; exit 1; }

echo "===== Arch Linux Auto Cleanup ====="

# 2. Clean package cache, keep latest 3 versions
if command -v paccache >/dev/null 2>&1; then
    paccache -rk3
else
    echo "Installing pacman-contrib..."
    pacman -S --needed --noconfirm pacman-contrib
    paccache -rk3
fi

# 3. Remove orphan dependencies
orphans=$(pacman -Qtdq 2>/dev/null || true)
if [[ -n "$orphans" ]]; then
    pacman -Rns --noconfirm $orphans
else
    echo "No orphan packages found."
fi

# 4. Clean unused sync databases
pacman -Sc --noconfirm

# 5. Limit system journal logs
journalctl --vacuum-time=7d
journalctl --vacuum-size=100M

# 6. Clean expired temporary files
find /tmp -mindepth 1 -mtime +3 -exec rm -rf -- {} +
find /var/tmp -mindepth 1 -mtime +7 -exec rm -rf -- {} +

# 7. Clean expired application caches
for home in /root /home/*; do
    [[ -d "$home/.cache" ]] || continue
    find "$home/.cache" -mindepth 1 -mtime +30 \
        -exec rm -rf -- {} +
done

# 8. Clean thumbnails and trash
for home in /root /home/*; do
    [[ -d "$home" ]] || continue
    rm -rf -- "$home/.thumbnails"
    rm -rf -- "$home/.local/share/Trash"/*
done

# 9. Display disk usage
echo
echo "===== Remaining Disk Usage ====="
df -h /
du -sh /var/cache/pacman/pkg /var/log /tmp /var/tmp 2>/dev/null || true

echo
echo "===== Cleanup Completed ====="

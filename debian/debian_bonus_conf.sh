#!/bin/bash
set -Eeuo pipefail
cd "$(dirname "$0")"
[[ $EUID == 0 ]] || exit 1
bash ./debian_new_zram.sh
bash ../sshd/sshd_reinstall_conf.sh
install -m644 ../nftables/nftables.conf /etc/nftables.conf && systemctl enable nftables
cat ../configs/sysctl.d/net.conf >> /etc/sysctl.conf
echo "Done."
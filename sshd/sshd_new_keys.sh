#!/bin/bash
set -euo pipefail
umask 077

dir="$HOME/.ssh"
key="$dir/id_ed25519"
auth="$dir/authorized_keys"

mkdir -p "$dir"
chmod 700 "$dir"

if [[ ! -e "$key" ]]; then
  ssh-keygen -q -t ed25519 -a 100 -N '' -C "$(id -un)@$(hostname)" -f "$key"
fi
[[ -f "$key.pub" ]] || { echo "找不到公钥：$key.pub" >&2; exit 1; }

touch "$auth"
chmod 400 "$key"
chmod 600 "$auth"
grep -qxF "$(cat "$key.pub")" "$auth" || cat "$key.pub" >> "$auth"

printf "私钥\n" && cat $key
echo "公钥已添加到 $auth"
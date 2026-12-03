#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
scripts=(sshd_new_keys.sh sshd_new_config.sh)

for name in "${scripts[@]}"; do
  [[ -f "$SCRIPT_DIR/$name" ]] || {
    printf 'Error: script not found: %s\n' "$SCRIPT_DIR/$name" >&2
    exit 1
  }
done

for name in "${scripts[@]}"; do
  bash "$SCRIPT_DIR/$name"
done

if ! systemctl restart sshd; then
  printf 'Error: failed to restart sshd\n' >&2
  exit 1
fi

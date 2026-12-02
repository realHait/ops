#!/bin/bash

# Configuration
conf="$(cd -P -- "$(dirname -- "$0")" && pwd)/crypt.conf"
[[ -f "$conf" ]] || { echo "Config not found"; exit 1; }
source "$conf"

dev="$(blkid -t UUID="$luks_id" -o device | head -n 1)"
map_dev="/dev/mapper/$map"

# Save configuration atomically
function save_config() {
    local tmp
    tmp="$(mktemp "${conf}.XXXXXX")" || return 1

    {
        printf 'luks_id=%q\npass=%q\nmap=%q\nmnt=%q\n' \
            "$luks_id" "$pass" "$map" "$mnt"
    } > "$tmp" && chmod 600 "$tmp" && mv -f "$tmp" "$conf" || {
        rm -f "$tmp"
        return 1
    }
}

# Read passphrase
function read_pass() {
    read -r -s -p "$1" REPLY
    echo
    [[ -n "$REPLY" ]]
}

# Open mapping
function open_mapping() {
    cryptsetup status "$map" >/dev/null 2>&1 ||
        printf '%s\n' "$pass" | cryptsetup open --type luks2 "$dev" "$map"
}

# Close mapping
function close_mapping() {
    mountpoint -q "$mnt" && umount "$mnt" || {
        [[ $? -eq 1 ]] || return 1
    }
    cryptsetup status "$map" >/dev/null 2>&1 && cryptsetup close "$map"
}

# Cleanup formatting failure
function format_cleanup() {
    echo "Formatting failed. Closing mapping."
    cryptsetup status "$map" >/dev/null 2>&1 && cryptsetup close "$map"
}

# Reformat device
function reformat_device() {
    [[ -b "$dev" ]] || return 1

    if [[ -z "$pass" ]]; then
        read_pass "New passphrase: " || return 1
        pass="$REPLY"
        local confirm
        read_pass "Confirm passphrase: " || { pass=""; return 1; }
        confirm="$REPLY"
        [[ "$pass" == "$confirm" ]] || { pass=""; echo "Mismatch"; return 1; }
    fi

    echo "WARNING: ALL DATA ON $dev WILL BE DESTROYED!"
    read -r -p "Type YES to continue: "
    [[ "$REPLY" == "YES" ]] || return 1

    close_mapping || return 1

    printf '%s\n%s\n' "$pass" "$pass" |
        cryptsetup luksFormat --type luks2 --sector-size=512 "$dev" || return 1

    luks_id="$(cryptsetup luksUUID "$dev")" && save_config || return 1

    open_mapping || return 1

    trap 'format_cleanup' ERR
    set -E

    parted -sa optimal "$map_dev" mklabel gpt &&
        partprobe "$map_dev" &&
        mkfs.xfs -f -i size=512 -l size=512m -d agcount=8 "$map_dev" || {
            format_cleanup
            trap - ERR
            return 1
        }

    trap - ERR
    echo "Reformat completed."
}

# Update passphrase
function update_pass() {
    [[ -n "$pass" ]] || return 1
    read_pass "New passphrase: " || return 1
    local old_pass="$pass" new_pass="$REPLY"

    printf '%s\n%s\n%s\n' "$old_pass" "$new_pass" "$new_pass" |
        cryptsetup luksAddKey --type luks2 "$dev" || return 1

    printf '%s\n' "$new_pass" |
        cryptsetup open --test-passphrase --type luks2 "$dev" || return 1

    pass="$new_pass"
    save_config || { pass="$old_pass"; return 1; }

    printf '%s\n' "$old_pass" |
        cryptsetup luksRemoveKey --type luks2 "$dev" || {
            echo "Warning: Old key still exists."
            return 1
        }

    echo "Passphrase updated."
}

# Mount mapping
function mount_mapping() {
    open_mapping && mkdir -p "$mnt" && mount -t xfs "$map_dev" "$mnt"
}

# Main
[[ -b "$dev" ]] || { echo "Device not found: $luks_id"; exit 1; }

case "${1:-}" in
    reformat) reformat_device ;;
    passwd)   update_pass ;;
    mount)    mount_mapping ;;
    close)    close_mapping ;;
    *)        echo "Usage: $0 [reformat|passwd|mount|close]"; exit 1 ;;
esac
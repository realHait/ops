
#!/usr/bin/env bash
set -Eeuo pipefail

# Step 1: Validate that the specified device is a whole disk.
check_disk() {
    [[ $# -eq 1 && -n $1 ]] || { echo "Error: Missing disk name."; exit 1; }
    lsblk -dn -o NAME,TYPE | awk '$2 == "disk" {print $1}' |
        grep -Fxq -- "$1" || { echo "Error: Invalid disk: $1"; exit 1; }
}

# Step 2: Partition, format and mount the specified disk.
part_linux_disk() {
    local disk=$1 boot swap root
    local boot_end=513MiB swap_end=3073MiB

    # Step 2.1: Confirm disk erasure.
    read -rp "Clear all data on $disk? Type 'y' to continue: " answer
    [[ $answer == y ]] || exit 0

    # Step 2.2: Unmount existing partitions and disable swap.
    while read -r part; do
        swapoff "$part" 2>/dev/null || true
        umount "$part" 2>/dev/null || true
    done < <(lsblk -lnpo NAME "$disk" | tail -n +2)

    # Step 2.3: Create GPT partition table and three partitions.
    parted -s "$disk" mklabel gpt
    parted -s "$disk" mkpart ESP fat32 1MiB "$boot_end"
    parted -s "$disk" set 1 esp on
    parted -s "$disk" mkpart swap linux-swap "$boot_end" "$swap_end"
    parted -s "$disk" mkpart main xfs "$swap_end" 95%

    # Step 2.4: Notify the kernel and wait for partition devices.
    partprobe "$disk"
    udevadm settle

    # Step 2.5: Detect EFI, swap and root partition device paths.
    boot=$(lsblk -lnpo NAME "$disk" | sed -n '2p')
    swap=$(lsblk -lnpo NAME "$disk" | sed -n '3p')
    root=$(lsblk -lnpo NAME "$disk" | sed -n '4p')

    [[ -b $boot && -b $swap && -b $root ]] || {
        echo "Error: Failed to detect partitions."
        exit 1
    }

    # Step 2.6: Format partitions and enable swap.
    mkfs.fat -F 32 "$boot"
    mkswap -L swap "$swap"
    swapon "$swap"
    mkfs.xfs -f "$root"

    # Step 2.7: Mount root partition and EFI partition.
    umount -R /mnt 2>/dev/null || true
    mount "$root" /mnt
    mount --mkdir "$boot" /mnt/boot

    # Step 2.8: Display partition information and completion message.
    echo
    parted "$disk" print
    echo "Info: $disk partitioned and mounted on /mnt."
    echo "Info: Consider using zram instead of disk swap."
}

# Step 3: Main execution entry point.
main() {
    # Step 3.1: Check root privileges.
    (( EUID == 0 )) || { echo "Error: Run as root."; exit 1; }

    # Step 3.2: Enable network time synchronization.
    timedatectl set-ntp true

    # Step 3.3: Read and validate the target disk.
    read -rp 'Choose a disk (e.g. nvme0n1 or sda): ' disk
    check_disk "$disk"

    # Step 3.4: Partition, format and mount the target disk.
    part_linux_disk "/dev/$disk"
}

# Step 4: Start script execution.
main "$@"

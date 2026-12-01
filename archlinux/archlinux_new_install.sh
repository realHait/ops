#!/usr/bin/env bash
set -Eeuo pipefail

# Step 1: Detect CPU vendor and select microcode package.
detect_cpu() {
    local vendor
    vendor=$(awk -F: '/vendor_id/ {gsub(/[[:space:]]/, "", $2); print $2; exit}' /proc/cpuinfo)

    case "$vendor" in
        GenuineIntel) CPU_UCODE=intel-ucode ;;
        AuthenticAMD) CPU_UCODE=amd-ucode ;;
        *) echo "Error: Unsupported CPU vendor: $vendor"; exit 1 ;;
    esac
}

# Step 2: Install base system and required packages.
base_install() {
    # Step 2.1: Refresh Arch Linux keyring.
    pacman -Sy --noconfirm archlinux-keyring

    # Step 2.2: Install base system, kernel, firmware and utilities.
    pacstrap -K /mnt \
        base linux-lts linux-firmware "$CPU_UCODE" \
        iptables-nft dhcpcd iwd refind

    # Step 2.3: Generate filesystem table.
    genfstab -U /mnt > /mnt/etc/fstab

    # Step 2.4: Enable network services.
    arch-chroot /mnt systemctl enable dhcpcd.service iwd.service

    # Step 2.5: Set root password.
    echo "Info: Set root password:"
    arch-chroot /mnt passwd
}

# Step 3: Install rEFInd bootloader (default).
refind_boot_install() {
    echo "Info: Installing rEFInd..."
    arch-chroot /mnt refind-install
}

# Step 4: Install GRUB bootloader (optional alternative).
grub_boot_install() {
    echo "Info: Installing GRUB..."
    arch-chroot /mnt grub-install \
        --target=x86_64-efi \
        --efi-directory=/boot \
        --bootloader-id=GRUB
    arch-chroot /mnt grub-mkconfig -o /boot/grub/grub.cfg
}

# Step 5: Main installation process.
main() {
    # Step 5.1: Check root privileges and mount points.
    (( EUID == 0 )) || { echo "Error: Run as root."; exit 1; }
    mountpoint -q /mnt || { echo "Error: /mnt is not mounted."; exit 1; }
    mountpoint -q /mnt/boot || { echo "Error: EFI partition is not mounted at /mnt/boot."; exit 1; }

    # Step 5.2: Detect CPU vendor.
    detect_cpu

    # Step 5.3: Install base system.
    base_install

    # Step 5.4: Select and install bootloader.
    case "${BOOTLOADER:-refind}" in
        refind) refind_boot_install ;;
        grub)
            arch-chroot /mnt pacman -S --noconfirm grub efibootmgr
            grub_boot_install
            ;;
        *) echo "Error: Unsupported bootloader: $BOOTLOADER"; exit 1 ;;
    esac

    # Step 5.5: Display post-installation instructions.
    cat <<'EOF'

Notice:
1. Important: Check /boot/refind_linux.conf and remove invalid boot entries.
2. Optional: Install additional hardware firmware or drivers as needed.
3. Restart and boot into the new Arch Linux system to continue configuration.

EOF
}

# Step 6: Start installation.
main "$@"

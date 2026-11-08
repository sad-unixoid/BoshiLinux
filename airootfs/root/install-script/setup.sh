#!/usr/bin/env bash

set -euo pipefail

# Title displayed at the top of every dialog window.
BACKTITLE="Arch Linux Installer"

# ---------------------------------------------------------------
# Helper functions
# ---------------------------------------------------------------

# Print a message to the terminal.
log() {
    echo -e "\n[INSTALLER] $*\n"
}

# Show an error message and exit the installer.
die() {
    dialog --backtitle "$BACKTITLE" \
        --msgbox "ERROR:\n\n$1" 12 70
    exit 1
}

# Ask the user for text input.
# Arguments:
#   $1 - Dialog message
#   $2 - Default value
ask() {
    dialog --backtitle "$BACKTITLE" \
        --inputbox "$1" 10 65 "$2" 2>&1 >/dev/tty
}

# Ask the user for a password without displaying it.
ask_password() {
    dialog --backtitle "$BACKTITLE" \
        --passwordbox "$1" 10 65 2>&1 >/dev/tty
}

# Ask the user for yes/no confirmation.
confirm() {
    dialog --backtitle "$BACKTITLE" \
        --yesno "$1" 12 70
}

# Show an informational message.
msg() {
    dialog --backtitle "$BACKTITLE" \
        --msgbox "$1" 12 70
}

# Send progress information to the dialog gauge.
# Arguments:
#   $1 - Progress percentage (0-100)
#   $2 - Progress description
progress() {
    echo "$1"
    echo "XXX"
    echo "$2"
    echo "XXX"
}

# ---------------------------------------------------------------
# Initial checks
# ---------------------------------------------------------------

# The installer must be run as root.
if [[ $EUID -ne 0 ]]; then
    die "This script must be run as root."
fi

# This installer supports UEFI systems only.
if [[ ! -d /sys/firmware/efi ]]; then
    die "The system was not booted in UEFI mode.\nThis installer supports UEFI/GPT only."
fi

# Install dialog if it is not already available in the live environment.
if ! command -v dialog >/dev/null 2>&1; then
    pacman -Sy --noconfirm dialog || die "Failed to install dialog."
fi

# Check that the system has internet access before installing packages.
if ! ping -c 1 -W 2 archlinux.org >/dev/null 2>&1; then
    die "No internet connection detected.\nConnect to the network and run the installer again."
fi

# ---------------------------------------------------------------
# Disk selection
# ---------------------------------------------------------------

# List physical disks, excluding partitions, loop devices, and other devices.
mapfile -t disk_lines < <(
    lsblk -dno NAME,SIZE,TYPE,MODEL |
    awk '$3 == "disk" {print $1, $2, $4}'
)

# Stop if no physical disks were found.
if [[ ${#disk_lines[@]} -eq 0 ]]; then
    die "No physical disks were found."
fi

# Build dialog menu entries from the detected disks.
menu_items=()
for i in "${!disk_lines[@]}"; do
    menu_items+=("$i" "${disk_lines[$i]}")
done

# Show the disk selection menu.
disk_index=$(
    dialog --backtitle "$BACKTITLE" \
        --menu "Select the disk where Arch Linux will be installed:" \
        20 80 10 "${menu_items[@]}" 2>&1 >/dev/tty
) || exit 0

# Extract the selected disk name from the chosen menu entry.
read -r disk_name _ <<< "${disk_lines[$disk_index]}"
DISK="/dev/$disk_name"

# Require explicit confirmation before erasing the selected disk.
confirm "WARNING!\n\nAll data on the following disk will be permanently erased:\n\n$DISK\n\nDo you want to continue?" || exit 0

# ---------------------------------------------------------------
# Installation parameters
# ---------------------------------------------------------------

# Ask for the system hostname.
HOSTNAME=$(ask "Enter the hostname:" "archlinux") || exit 0
[[ -n "$HOSTNAME" ]] || die "Hostname cannot be empty."

# Ask for the name of the regular user account.
USERNAME=$(ask "Enter the regular username:" "user") || exit 0
[[ "$USERNAME" =~ ^[a-z_][a-z0-9_-]*$ ]] || die "Invalid username."

# Ask for the regular user password.
PASSWORD=$(ask_password "Enter the user password:") || exit 0
[[ -n "$PASSWORD" ]] || die "Password cannot be empty."

# Ask the user to repeat the password to avoid typos.
PASSWORD2=$(ask_password "Repeat the user password:") || exit 0
[[ "$PASSWORD" == "$PASSWORD2" ]] || die "Passwords do not match."

# Ask for the root password.
ROOT_PASSWORD=$(ask_password "Enter the root password:") || exit 0
[[ -n "$ROOT_PASSWORD" ]] || die "Root password cannot be empty."

# Ask for the timezone and verify that it exists.
TIMEZONE=$(ask "Enter the timezone:" "Europe/Moscow") || exit 0
[[ -f "/usr/share/zoneinfo/$TIMEZONE" ]] || die "Timezone not found: $TIMEZONE"

# Select the system locale.
LOCALE=$(
    dialog --backtitle "$BACKTITLE" \
        --menu "Select the system locale:" \
        14 65 2 \
        "en_US.UTF-8" "English (US)" \
        "ru_RU.UTF-8" "Russian" \
        2>&1 >/dev/tty
) || exit 0

# Select the console keyboard layout.
KEYMAP=$(
    dialog --backtitle "$BACKTITLE" \
        --menu "Select the console keyboard layout:" \
        14 65 3 \
        "us" "US" \
        "ru" "Russian" \
        "de-latin1" "German" \
        2>&1 >/dev/tty
) || exit 0

# Select the CPU microcode package.
CPU_MICROCODE=$(
    dialog --backtitle "$BACKTITLE" \
        --menu "Select the CPU microcode package:" \
        14 65 3 \
        "intel-ucode" "Intel" \
        "amd-ucode" "AMD" \
        "none" "Do not install" \
        2>&1 >/dev/tty
) || exit 0

# ---------------------------------------------------------------
# Final confirmation
# ---------------------------------------------------------------

# Show all selected installation parameters before making changes.
confirm "Please review the installation settings:

Disk:              $DISK
Hostname:          $HOSTNAME
User:              $USERNAME
Timezone:          $TIMEZONE
Locale:            $LOCALE
Keyboard layout:   $KEYMAP
CPU microcode:     $CPU_MICROCODE

Partitioning:      UEFI + GPT
Root filesystem:   Ext4
Boot loader:       GRUB

Start the installation?" || exit 0

# ---------------------------------------------------------------
# Installation process
# ---------------------------------------------------------------

# Create a named pipe for communication between the installer
# background process and the dialog progress bar.
progress_fifo=$(mktemp -u)
mkfifo "$progress_fifo"

# Run the installation in a background subshell.
# Its output is sent to the dialog progress bar.
(
    # Initial progress update.
    progress "5" "Checking installation environment..."
    sleep 1

    # Remove existing filesystem signatures and partition tables.
    progress "10" "Erasing disk $DISK..."
    wipefs -af "$DISK"
    sgdisk --zap-all "$DISK"

    # Create a GPT partition table:
    # - Partition 1: EFI System Partition, 1 GiB
    # - Partition 2: Linux root partition, remaining disk space
    progress "20" "Creating GPT partitions..."
    sgdisk -n 1:0:+1G -t 1:ef00 "$DISK"
    sgdisk -n 2:0:0 -t 2:8300 "$DISK"

    # Determine partition names, which differ between SATA/USB disks
    # and NVMe/mmcblk devices.
    if [[ "$DISK" == /dev/nvme* || "$DISK" == /dev/mmcblk* ]]; then
        ESP="${DISK}p1"
        ROOT="${DISK}p2"
    else
        ESP="${DISK}1"
        ROOT="${DISK}2"
    fi

    # Format the EFI System Partition as FAT32 and the root partition as Ext4.
    progress "30" "Formatting partitions..."
    mkfs.fat -F32 "$ESP"
    mkfs.ext4 -F "$ROOT"

    # Mount the root filesystem at /mnt and the EFI partition at /mnt/boot.
    progress "40" "Mounting filesystems..."
    mount "$ROOT" /mnt
    mount --mkdir "$ESP" /mnt/boot

    # Build the package list for pacstrap.
    progress "50" "Installing base system packages..."
    packages=(
        base
        linux
        linux-firmware
        base-devel
        networkmanager
        nano
        vim
        sudo
        grub
        efibootmgr
        dialog
    )

    # Add the selected CPU microcode package if requested.
    if [[ "$CPU_MICROCODE" != "none" ]]; then
        packages+=("$CPU_MICROCODE")
    fi

    # Install the base system into /mnt.
    pacstrap -K /mnt "${packages[@]}"

    # Generate /etc/fstab using UUIDs.
    progress "65" "Generating /etc/fstab..."
    genfstab -U /mnt >> /mnt/etc/fstab

    # Configure the newly installed system inside a chroot.
    progress "75" "Configuring the installed system..."
    arch-chroot /mnt /bin/bash <<CHROOT
set -e

# Set the system timezone.
ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime
hwclock --systohc

# Generate and enable the selected locale.
echo "$LOCALE UTF-8" > /etc/locale.gen
locale-gen
echo "LANG=$LOCALE" > /etc/locale.conf
echo "KEYMAP=$KEYMAP" > /etc/vconsole.conf

# Set the hostname.
echo "$HOSTNAME" > /etc/hostname

# Enable NetworkManager so networking works after reboot.
systemctl enable NetworkManager

# Set the root password.
echo "root:$ROOT_PASSWORD" | chpasswd

# Create the regular user and add it to the wheel group.
useradd -m -G wheel -s /bin/bash "$USERNAME"
echo "$USERNAME:$PASSWORD" | chpasswd

# Allow members of the wheel group to use sudo.
sed -i 's/^# %wheel ALL=(ALL:ALL) ALL/%wheel ALL=(ALL:ALL) ALL/' /etc/sudoers

# Install GRUB for UEFI systems.
grub-install --target=x86_64-efi \
    --efi-directory=/boot \
    --bootloader-id=GRUB

# Generate the GRUB configuration file.
grub-mkconfig -o /boot/grub/grub.cfg
CHROOT

    # Unmount all filesystems under /mnt after the chroot configuration.
    progress "90" "Finishing installation..."
    umount -R /mnt

    # Mark installation as complete.
    progress "100" "Installation completed."
    sleep 1
) > "$progress_fifo" &

# Store the PID of the background installation process.
installer_pid=$!

# Show the progress window while installation runs in the background.
dialog --backtitle "$BACKTITLE" \
    --title "Installing Arch Linux" \
    --gauge "Preparing installation..." \
    12 70 0 < "$progress_fifo"

# Wait for the background installation process to finish.
# If it failed, clean up and show an error.
wait "$installer_pid" || {
    rm -f "$progress_fifo"
    die "Installation failed. Check the terminal output for details."
}

# Remove the temporary FIFO used for progress updates.
rm -f "$progress_fifo"

# Show the completion message.
msg "Arch Linux installation completed successfully.

You can now reboot the system:

    reboot

After rebooting, log in as:

    $USERNAME"

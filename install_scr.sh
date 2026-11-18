#!/bin/bash

set -u

BACKTITLE="Boshi Linux Setup"

EFI_PART=""
SWAP_PART=""
ROOT_PART=""
LOCALE=""
TIMEZONE=""
KEYMAP=""
HOSTNAME=""
USERNAME=""
USER_PASSWORD=""
ROOT_PASSWORD=""

msg() {
    dialog --backtitle "$BACKTITLE" --msgbox "$1" 12 60
}

die() {
    dialog --backtitle "$BACKTITLE" --msgbox "$1" 12 60
    exit 1
}

progress() {
    local percent="$1"
    local message="$2"

    echo "$percent"
    echo "XXX"
    echo "$message"
    echo "XXX"
}

select_disk() {
    while true; do
        local choice

        choice=$(dialog --backtitle "$BACKTITLE" \
            --menu "Disk Setup" 16 60 5 \
            "1" "EFI partition [$EFI_PART]" \
            "2" "SWAP partition [$SWAP_PART]" \
            "3" "ROOT partition [$ROOT_PART]" \
            "0" "Done" \
            --stdout) || return

        case "$choice" in
            1)
                EFI_PART=$(dialog --backtitle "$BACKTITLE" \
                    --inputbox "Enter EFI partition, for example /dev/sda1:" \
                    10 60 "$EFI_PART" \
                    --stdout) || return
                ;;
            2)
                SWAP_PART=$(dialog --backtitle "$BACKTITLE" \
                    --inputbox "Enter SWAP partition, for example /dev/sda2:" \
                    10 60 "$SWAP_PART" \
                    --stdout) || return
                ;;
            3)
                ROOT_PART=$(dialog --backtitle "$BACKTITLE" \
                    --inputbox "Enter ROOT partition, for example /dev/sda3:" \
                    10 60 "$ROOT_PART" \
                    --stdout) || return
                ;;
            0) return ;;
        esac
    done
}

set_locale() {
    LOCALE=$(dialog --backtitle "$BACKTITLE" \
        --inputbox "Enter locale, for example en_US.UTF-8:" \
        10 60 "$LOCALE" \
        --stdout) || return
}

set_timezone() {
    TIMEZONE=$(dialog --backtitle "$BACKTITLE" \
        --inputbox "Enter timezone, for example Europe/Moscow:" \
        10 60 "$TIMEZONE" \
        --stdout) || return
}

set_keymap() {
    KEYMAP=$(dialog --backtitle "$BACKTITLE" \
        --menu "Select console keyboard layout:" 14 60 3 \
        "us" "US" \
        "ru" "Russian" \
        "de-latin1" "German" \
        --stdout) || return
}

set_hostname() {
    HOSTNAME=$(dialog --backtitle "$BACKTITLE" \
        --inputbox "Enter hostname:" \
        10 60 "$HOSTNAME" \
        --stdout) || return
}

create_user() {
    local username password1 password2

    username=$(dialog --backtitle "$BACKTITLE" \
        --inputbox "Enter username:" \
        10 60 "" \
        --stdout) || return

    if [[ ! "$username" =~ ^[a-z_][a-z0-9_-]*$ ]]; then
        msg "Invalid username."
        return
    fi

    password1=$(dialog --backtitle "$BACKTITLE" \
        --passwordbox "Enter password:" \
        10 60 "" \
        --stdout) || return

    password2=$(dialog --backtitle "$BACKTITLE" \
        --passwordbox "Repeat password:" \
        10 60 "" \
        --stdout) || return

    if [[ -z "$password1" || "$password1" != "$password2" ]]; then
        msg "Passwords do not match or are empty."
        return
    fi

    USERNAME="$username"
    USER_PASSWORD="$password1"

    unset password1 password2
}

set_root_password() {
    local password1 password2

    password1=$(dialog --backtitle "$BACKTITLE" \
        --passwordbox "Enter root password:" \
        10 60 "" \
        --stdout) || return

    password2=$(dialog --backtitle "$BACKTITLE" \
        --passwordbox "Repeat root password:" \
        10 60 "" \
        --stdout) || return

    if [[ -z "$password1" || "$password1" != "$password2" ]]; then
        msg "Passwords do not match or are empty."
        return
    fi

    ROOT_PASSWORD="$password1"
    unset password1 password2
}

show_settings() {
    dialog --backtitle "$BACKTITLE" \
        --title "Current settings" \
        --msgbox "EFI: $EFI_PART
SWAP: $SWAP_PART
ROOT: $ROOT_PART
LOCALE: $LOCALE
TIMEZONE: $TIMEZONE
KEYMAP: $KEYMAP
HOSTNAME: $HOSTNAME
USERNAME: $USERNAME" \
        18 60
}

validate_settings() {
    if [[ -z "$EFI_PART" || -z "$ROOT_PART" || -z "$LOCALE" ||
          -z "$TIMEZONE" || -z "$KEYMAP" || -z "$HOSTNAME" ||
          -z "$USERNAME" || -z "$USER_PASSWORD" ||
          -z "$ROOT_PASSWORD" ]]; then
        msg "Please complete all required settings first."
        return 1
    fi

    if [[ ! -b "$EFI_PART" || ! -b "$ROOT_PART" ]]; then
        msg "EFI or ROOT partition does not exist."
        return 1
    fi

    if [[ -n "$SWAP_PART" && ! -b "$SWAP_PART" ]]; then
        msg "SWAP partition does not exist."
        return 1
    fi

    if [[ ! -d "/usr/share/zoneinfo/$TIMEZONE" ]]; then
        msg "Timezone not found: $TIMEZONE"
        return 1
    fi

    return 0
}

start_installation() {
    local progress_fifo installer_pid

    if ! validate_settings; then
        return
    fi

    if ! dialog --backtitle "$BACKTITLE" \
        --title "Confirm installation" \
        --defaultno \
        --yesno "This will format and overwrite:
$EFI_PART
$ROOT_PART
${SWAP_PART:+$SWAP_PART}

Continue?" 14 60; then
        return
    fi

    progress_fifo=$(mktemp -u)
    mkfifo "$progress_fifo"

    (
        progress 5 "Preparing partitions..."

        wipefs -af "$EFI_PART"
        wipefs -af "$ROOT_PART"

        if [[ -n "$SWAP_PART" ]]; then
            wipefs -af "$SWAP_PART"
        fi

        progress 15 "Formatting partitions..."

        mkfs.fat -F32 "$EFI_PART"
        mkfs.ext4 -F "$ROOT_PART"

        if [[ -n "$SWAP_PART" ]]; then
            mkswap "$SWAP_PART"
        fi

        progress 25 "Mounting filesystems..."

        mount "$ROOT_PART" /mnt
        mount --mkdir "$EFI_PART" /mnt/boot

        if [[ -n "$SWAP_PART" ]]; then
            swapon "$SWAP_PART"
        fi

        progress 35 "Installing packages..."

        local packages=(
            base
            linux
            linux-firmware
            base-devel
            networkmanager
            dhcpcd
            iwd
            nano
            vim
            sudo
            grub
            efibootmgr
            dialog
        )

        pacstrap -K /mnt "${packages[@]}"

        progress 60 "Generating fstab..."

        genfstab -U /mnt >> /mnt/etc/fstab

        progress 70 "Configuring system..."

        arch-chroot /mnt /bin/bash <<CHROOT
set -e

ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime
hwclock --systohc

echo "$LOCALE UTF-8" > /etc/locale.gen
locale-gen
echo "LANG=$LOCALE" > /etc/locale.conf

echo "KEYMAP=$KEYMAP" > /etc/vconsole.conf

echo "$HOSTNAME" > /etc/hostname

systemctl enable NetworkManager
systemctl enable dhcpcd
systemctl enable iwd

useradd -m -G wheel -s /bin/bash "$USERNAME"
echo "$USERNAME:$USER_PASSWORD" | chpasswd
echo "root:$ROOT_PASSWORD" | chpasswd

grub-install --target=x86_64-efi \
    --efi-directory=/boot \
    --bootloader-id=GRUB

grub-mkconfig -o /boot/grub/grub.cfg
CHROOT

        progress 90 "Unmounting filesystems..."

        if [[ -n "$SWAP_PART" ]]; then
            swapoff "$SWAP_PART"
        fi

        umount -R /mnt

        progress 100 "Installation completed."
        sleep 1
    ) > "$progress_fifo" &

    installer_pid=$!

    dialog --backtitle "$BACKTITLE" \
        --title "Installing Arch Linux" \
        --gauge "Installing..." \
        12 70 0 < "$progress_fifo"

    if ! wait "$installer_pid"; then
        rm -f "$progress_fifo"
        die "Installation failed."
    fi

    rm -f "$progress_fifo"

    msg "Installation completed successfully.

You can now reboot."
}

while true; do
    choice=$(dialog --backtitle "$BACKTITLE" \
        --menu "Boshi Linux Setup" 20 70 10 \
        "1" "DISK" \
        "2" "LOCALE" \
        "3" "TIMEZONE" \
        "4" "KEYMAP" \
        "5" "HOSTNAME" \
        "6" "CREATE_USER" \
        "7" "ROOT_PASSWORD" \
        "8" "SHOW_SETTINGS" \
        "9" "START_INSTALLATION" \
        "0" "EXIT" \
        --stdout) || exit 0

    case "$choice" in
        1) select_disk ;;
        2) set_locale ;;
        3) set_timezone ;;
        4) set_keymap ;;
        5) set_hostname ;;
        6) create_user ;;
        7) set_root_password ;;
        8) show_settings ;;
        9) start_installation ;;
        0) exit 0 ;;
    esac
done

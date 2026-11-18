#!/bin/bash

while true; do

    choice=$(
        dialog --backtitle "$BACKTITLE" \
            --menu "Boshi Linux Setup" \
            20 70 9 \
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
            2>&1 >/dev/tty
        ) || exit 0 

        case "$choice" in
                1)  DISK=$(
                    local disk_choice
                    while true; do
                        disk_choice=$(dialog --backtitle "$BACKTITLE" \
                            --menu "Disk Setup" 15 50 5 \
                            "1" "EFI [$EFI_PART]" \
                            "2" "SWAP [$SWAP_PART]" \
                            "3" "ROOT [$ROOT_PART]" \
                            "0" "Done" \
                            --output-fd 1) || return

                        case "$disk_choice" in
                            1) EFI_PART=$(dialog --inputbox "Enter EFI partition:" 9 45 "$EFI_PART" --output-fd 1) ;;
                            2) SWAP_PART=$(dialog --inputbox "Enter SWAP partition:" 9 45 "$SWAP_PART" --output-fd 1) ;;
                            3) ROOT_PART=$(dialog --inputbox "Enter ROOT partition:" 9 45 "$ROOT_PART" --output-fd 1) ;;
                            0) return ;;
                        esac
                    done
                    ) ;;
                2)  LOCAVLE=$(dialog --title "Set locale" \
                    --inputbox "Enter locale:" 9 45 "$LOCALE" \
                    --output-fd 1) ;;

                3)  TIMEZONE=$(dialog --title "Set timezone" \
                    --inputbox "Set timezone" 9 45 "$TIMEZONE" \
                    --output-fd 1) ;;

                4)  KEYMAP=$(
                    dialog --backtitle "$BACKTITLE" \
                        --menu "Select console keyboard layout:" \
                        14 65 3 \
                        "us" "US" \
                        "ru" "Russian" \
                        "de-latin1" "German" \
                        2>&1 >/dev/tty
                    ) ;;

                5) NEW_HOST=$(
                    dialog --title "Смена имени хоста" \
                        --inputbox "Введите новый hostname:" 9 45 "$HOSTNAME" \
                        --output-fd 1
                    )
                    ;; 

                6)  CREATE_USER=$(
                     local new_username password1 password2

                     new_username=$(
                         dialog --title "Username" \
                             --inputbox "Enter username:" 9 45 "" \
                             --stdout
                         ) || return

                         if [[ ! "$new_username" =~ ^[a-z_][a-z0-9_-]*$ ]]; then
                             msg "Invalid username."
                             return
                         fi

                         password1=$(
                             dialog --title "Password" \
                                 --passwordbox "Enter password:" 9 45 "" \
                                 --stdout
                             ) || return

                             password2=$(
                                 dialog --title "Password" \
                                     --passwordbox "Repeat password:" 9 45 "" \
                                     --stdout
                                 ) || return

                                 if [[ "$password1" != "$password2" || -z "$password1" ]]; then
                                     msg "Passwords do not match or are empty."
                                     return
                                 fi

                                 USERNAME="$new_username") ;;

                7)  ROOT_PASSWORD=$(
                    dialog --title "root password" \
                        --passwordbox "Enter root password:" 9 45 "$passwd_root" \
                        --output-fd 1) ;;

                8)
                    dialog --title "Переменные системы" \
                    --msgbox "DISK:  $EFI_PART\nLOCALE:   $LOCALE\nTIMEZONE:   $TIMEZONE\nHOSTNAME: $HOSTNAME\nUSERNAME: $USERNAME" \
                    30 45
                ;;

                9) ARCH_INSTALL=$(
                    # # Create a FIFO for sending progress updates to dialog.
                    # progress_fifo=$(mktemp -u)
                    # mkfifo "$progress_fifo"

            # (
            #     progress "10" "Erasing disk $DISK..."
            #     wipefs -af "$DISK"
            #     sgdisk --zap-all "$DISK"

            #     progress "20" "Creating partitions..."
            #     sgdisk -n 1:0:+1G -t 1:ef00 "$DISK"
            #     sgdisk -n 2:0:0 -t 2:8300 "$DISK"

        # # Use different partition naming for NVMe and MMC devices.
        # if [[ "$DISK" == /dev/nvme* || "$DISK" == /dev/mmcblk* ]]; then
        # ESP="${DISK}p1"
        # ROOT="${DISK}p2"
        # else
        # ESP="${DISK}1"
        # ROOT="${DISK}2"
        # fi

        progress "30" "Formatting partitions..."
        mkfs.fat -F32 "$ESP"
        mkfs.ext4 -F "$ROOT"

        progress "40" "Mounting filesystems..."
        mount "$ROOT" /mnt
        mount --mkdir "$ESP" /mnt/boot

        progress "50" "Installing packages..."
        packages=(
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

        progress "65" "Generating fstab..."
        genfstab -U /mnt >> /mnt/etc/fstab

        progress "75" "Configuring system..."
        arch-chroot /mnt /bin/bash <<CHROOT
set -e

ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime
hwclock --systohc

echo "$LOCALE UTF-8" > /etc/locale.gen
locale-gen
echo "LANG=$LOCALE" > /etc/locale.conf

echo "$HOSTNAME" > /etc/hostname

systemctl enable NetworkManager
systemctl enable dhcpcd 
systemctl enable iwd 

grub-install --target=x86_64-efi \
--efi-directory=/boot \
--bootloader-id=GRUB

grub-mkconfig -o /boot/grub/grub.cfg
CHROOT

progress "90" "Unmounting filesystems..."
umount -R /mnt

progress "100" "Installation completed."
sleep 1
) > "$progress_fifo" &

installer_pid=$!

    # Show the installation progress.
    dialog --backtitle "$BACKTITLE" \
        --title "Installing Arch Linux" \
        --gauge "Installing..." \
        12 70 0 < "$progress_fifo"

    # Check whether the background installation succeeded.
    wait "$installer_pid" || {
        rm -f "$progress_fifo"
            die "Installation failed."
    }

rm -f "$progress_fifo"
msg "Installation completed successfully.\n\nYou can now reboot."
;;
0)  exit 0 ;;
esac
done

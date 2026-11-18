# ---------------------------------------------------------------
# Installation settings
# ---------------------------------------------------------------

# Default installation settings.
DISK=""
HOSTNAME="BoshiLinux"
USERNAME="user"
PASSWORD=""
ROOT_PASSWORD=""
TIMEZONE=""
LOCALE="en_US.UTF-8"
KEYMAP="us"
CPU_MICROCODE="intel-ucode"

# ---------------------------------------------------------------
# Menu actions
# ---------------------------------------------------------------

# Select the target disk.
select_disk() {
    # List physical disks only.
    mapfile -t disk_lines < <(
        lsblk -dno NAME,SIZE,TYPE,MODEL |
        awk '$3 == "disk" {print $1, $2, $4}'
    )

    if [[ ${#disk_lines[@]} -eq 0 ]]; then
        msg "No physical disks were found."
        return
    fi

    # Build dialog menu entries.
    menu_items=()
    for i in "${!disk_lines[@]}"; do
        menu_items+=("$i" "${disk_lines[$i]}")
    done

    # Show the disk selection menu.
    disk_index=$(
        dialog --backtitle "$BACKTITLE" \
            --menu "Select installation disk:" \
            20 80 10 "${menu_items[@]}" 2>&1 >/dev/tty
    ) || return

    # Convert the selected menu index into a device path.
    read -r disk_name _ <<< "${disk_lines[$disk_index]}"
    DISK="/dev/$disk_name"

    msg "Selected disk:\n\n$DISK"
}

# Select the system locale.
select_locale() {
    LOCALE=$(
        dialog --backtitle "$BACKTITLE" \
            --menu "Select system locale:" \
            14 65 2 \
            "en_US.UTF-8" "English (US)" \
            "ru_RU.UTF-8" "Russian" \
            2>&1 >/dev/tty
    ) || return
}

# Select the console keyboard layout.
select_keymap() {
    KEYMAP=$(
        dialog --backtitle "$BACKTITLE" \
            --menu "Select console keyboard layout:" \
            14 65 3 \
            "us" "US" \
            "ru" "Russian" \
            "de-latin1" "German" \
            2>&1 >/dev/tty
    ) || return
}

# Select the timezone.
# select_timezone() {
#     TIMEZONE=$(ask "Enter timezone:" "$TIMEZONE") || return
#     # Verify that the entered timezone exists.
#     if [[ ! -f "/usr/share/zoneinfo/$TIMEZONE" ]]; then
#         msg "Timezone not found: $TIMEZONE"
#         TIMEZONE="Europe/Moscow"
#     fi }

select_timezone() {
    dialog --backtitle "$BACKTITLE" \
        --inputbox "Enter timezone: " \
        14 65 3> "$TIMEZONE" \
        2>&1 >/dev/tty
}
set_hostname() {
    local new_hostname

    new_hostname=$(ask "Enter hostname:" "$HOSTNAME") || return

    if [[ -n "$new_hostname" ]]; then
        HOSTNAME="$new_hostname"
    else
        msg "Hostname cannot be empty."
    fi
}

# Create the regular user account.
create_user() {
    local new_username
    local password1
    local password2

    new_username=$(ask "Enter username:" "$USERNAME") || return

    if [[ ! "$new_username" =~ ^[a-z_][a-z0-9_-]*$ ]]; then
        msg "Invalid username."
        return
    fi

    USERNAME="$new_username"

    password1=$(ask_password "Enter user password:") || return

    if [[ -z "$password1" ]]; then
        msg "Password cannot be empty."
        return
    fi

    password2=$(ask_password "Repeat user password:") || return

    if [[ "$password1" != "$password2" ]]; then
        msg "Passwords do not match."
        return
    fi

    PASSWORD="$password1"
}

# Set the root password.
set_root_password() {
    ROOT_PASSWORD=$(ask_password "Enter root password:") || return

    if [[ -z "$ROOT_PASSWORD" ]]; then
        msg "Root password cannot be empty."
    fi
}

# Select the CPU microcode package.
select_microcode() {
    CPU_MICROCODE=$(
        dialog --backtitle "$BACKTITLE" \
            --menu "Select CPU microcode:" \
            14 65 3 \
            "intel-ucode" "Intel" \
            "amd-ucode" "AMD" \
            "none" "Do not install" \
            2>&1 >/dev/tty
    ) || return
}

# ---------------------------------------------------------------
# Main menu
# ---------------------------------------------------------------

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
        "8" "CPU_MICROCODE" \
        "9" "SHOW_SETTINGS" \
        "10" "START_INSTALLATION" \
        "0" "EXIT" \
        2>&1 >/dev/tty
    ) || exit 0 

    case "$choice" in
        1)  select_disk ;;
        2)  select_locale ;;
        3)  select_timezone ;;
        4)  select_keymap ;;
        5)  set_hostname ;;
        6)  create_user ;;
        7)  set_root_password ;;
        8)  select_microcode ;;
        9)  show_settings ;;
        10) start_installation ;;
        0)  exit 0 ;;
    esac
done

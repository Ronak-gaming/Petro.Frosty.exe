#!/usr/bin/env bash

# ==========================================================
#   FROSTYY && SHIVAMBROOG
#   Pterodactyl Theme UI Manager
#   Custom Edition v2.0
# ==========================================================

# ROOT PROTECTION
if [[ $EUID -ne 0 ]]; then
    echo "ERROR: Run as root!"
    exit 1
fi

# COLORS
R='\033[0;31m'
G='\033[0;32m'
Y='\033[0;33m'
B='\033[0;34m'
M='\033[0;35m'
C='\033[0;36m'
W='\033[0;97m'
N='\033[0m'
BR='\033[1;31m'
BG='\033[1;32m'
BY='\033[1;33m'
BM='\033[1;35m'
BC='\033[1;36m'
BW='\033[1;97m'

PANEL="/var/www/pterodactyl"
EXTENSIONS="$PANEL/storage/extensions"
URL="https://github.com/ytmcnet-byte/ptero-addons/raw/refs/heads/main/thame/UI"

trap 'echo -e "\n${R}[!] Exiting...${N}"; exit 130' INT

# ==========================================================
# THEME LIST
# ==========================================================

names=(
    "nebula.blueprint"
    "euphoriatheme.blueprint"
    "BetterAdmin.blueprint"
    "abysspurple.blueprint"
    "amberabyss.blueprint"
    "catppuccindactyl.blueprint"
    "crimsonabyss.blueprint"
    "emeraldabyss.blueprint"
    "nightadmin.blueprint"
    "refreshtheme.blueprint"
    "slice.blueprint"
    "darkenate.blueprint"
    "recolor.blueprint"
    "bluetables.blueprint"
    "ultradarkadmin.blueprint"
    "xlpaneltheme.blueprint"
    "lememtheme.blueprint"
    "slate.blueprint"
    "kaelixprime.blueprint"
    "m3dactyl.blueprint"
)

# ==========================================================
# ASCII HEADER
# ==========================================================

header() {
    clear

    echo -e "${BC}"
    cat <<'BANNER'
  ______ ____   ___  ____ _____ __   __
 |  ____|  _ \ / _ \ / ___|_   _|\ \ / /
 | |__  | |_) | | | | /   | | |   \ V /
 |  __| |  _ <| |_| | \___| | |    | |
 | |____| |_) | |_| | |___  | |    | |
 |______|____/ \___/ \____| |_|    |_|

  ____  _   _ _____ _   _    _    __  __
 / ___|| | | |_   _| | | |  / \  |  \/  |
 \___ \| |_| | | | | |_| | / _ \ | |\/| |
  ___) |  _  | | | |  _  |/ ___ \| |  | |
 |____/|_| |_| |_| |_| |_/_/   \_\_|  |_|
BANNER

    echo -e "${BY}"
    echo "          F R O S T Y Y  x  S H I V A M B R O O G"
    echo -e "${BC}"
    echo "============================================================"
    echo -e "${BW}             PTERODACTYL THEME UI MANAGER${N}"
    echo -e "${C}                    CUSTOM EDITION v2.0${N}"
    echo -e "${BC}============================================================${N}"

    echo -e "${W} User: $(whoami)  Host: $(hostname)  Time: $(date +'%H:%M')${N}"
    echo -e "${G} ● Installed${N}     ${R}○ Not Installed${N}"
    echo -e "${BC}------------------------------------------------------------${N}"
}

# ==========================================================
# STATUS DETECTION
# ==========================================================

is_installed() {
    local slug="${1%.blueprint}"
    [[ -d "$EXTENSIONS/$slug" ]]
}

# ==========================================================
# DOWNLOAD BLUEPRINT
# ==========================================================

download_blueprint() {
    local name="$1"
    local destination="$PANEL/$name"

    echo -e "${C}[DOWNLOAD]${N} $name"

    if command -v curl >/dev/null 2>&1; then
        curl -fLsS --connect-timeout 15 --max-time 120 \
            "$URL/$name" -o "$destination" || {
                rm -f "$destination"
                echo -e "${R}Download failed.${N}"
                return 1
            }
    elif command -v wget >/dev/null 2>&1; then
        wget -q --timeout=120 "$URL/$name" -O "$destination" || {
            rm -f "$destination"
            echo -e "${R}Download failed.${N}"
            return 1
        }
    else
        echo -e "${R}Install curl or wget first.${N}"
        return 1
    fi

    if [[ ! -s "$destination" ]] ||
       head -c 512 "$destination" |
           grep -Eiq '<!doctype html|<html|404: Not Found'; then
        rm -f "$destination"
        echo -e "${R}Invalid download or error page received.${N}"
        return 1
    fi

    return 0
}

# ==========================================================
# INSTALL / UNINSTALL
# ==========================================================

run_blueprint() {
    local NAME="$1"
    local ACTION="$2"
    local id="${NAME%.blueprint}"

    if [[ ! -d "$PANEL" ]]; then
        echo -e "${R}Panel directory not found: $PANEL${N}"
        return 1
    fi

    if ! command -v blueprint >/dev/null 2>&1; then
        echo -e "${R}Blueprint CLI not found in PATH.${N}"
        return 1
    fi

    cd "$PANEL" || return 1

    if [[ "$ACTION" == "install" ]]; then
        echo -e "\n${G}[INSTALL]${N} $id"

        if ! download_blueprint "$NAME"; then
            return 1
        fi

        echo -e "${Y}Review the downloaded file before installation.${N}"
        read -r -p "Install $id? [y/N]: " confirm

        if [[ "$confirm" =~ ^[Yy]$ ]]; then
            blueprint -i "$NAME"
            local result=$?
            rm -f "$PANEL/$NAME"

            if (( result == 0 )); then
                echo -e "${BG}[SUCCESS]${N} $id"
            else
                echo -e "${BR}[FAILED]${N} $id"
            fi

            return "$result"
        fi

        rm -f "$PANEL/$NAME"
        echo -e "${Y}[CANCELLED]${N} $id"

    else
        echo -e "\n${R}[UNINSTALL]${N} $id"
        read -r -p "Confirm removal? [y/N]: " confirm

        if [[ "$confirm" =~ ^[Yy]$ ]]; then
            yes | blueprint -r "$id"
        else
            echo -e "${Y}[CANCELLED]${N} $id"
        fi
    fi
}

# ==========================================================
# THEME MENU
# ==========================================================

show_menu() {
    header
    echo -e "${BW} SELECT YOUR PTERODACTYL THEME${N}\n"

    local i count=0 num clean_name status

    for i in "${!names[@]}"; do
        num=$((i + 1))
        clean_name="${names[$i]%.blueprint}"

        if is_installed "$clean_name"; then
            status="${BG}●${N}"
        else
            status="${R}○${N}"
        fi

        printf " ${BG}%2d${N} %-25s %b   " \
            "$num" "$clean_name" "$status"

        ((count += 1))

        if (( count % 2 == 0 )); then
            echo
        fi
    done

    (( count % 2 != 0 )) && echo

    echo -e "\n${BC}------------------------------------------------------------${N}"
    echo -e " ${BY}[1-20]${N} Select Theme"
    echo -e " ${R}[0]${N} Exit"
    echo -e "${BC}------------------------------------------------------------${N}"
}

# ==========================================================
# MAIN LOOP
# ==========================================================

while true; do
    show_menu

    read -r -p "FROSTYY > " opt

    if [[ "$opt" == "0" ]]; then
        echo -e "\n${BM}Thanks for using FROSTYY x SHIVAMBROOG!${N}"
        exit 0
    fi

    if [[ ! "$opt" =~ ^[0-9]+$ ]] ||
       (( opt < 1 || opt > ${#names[@]} )); then
        echo -e "${R}Invalid option!${N}"
        sleep 1
        continue
    fi

    NAME="${names[$((opt - 1))]}"
    clean_name="${NAME%.blueprint}"

    header

    if is_installed "$clean_name"; then
        cur_status="${BG}INSTALLED${N}"
    else
        cur_status="${R}NOT INSTALLED${N}"
    fi

    echo -e "${BW}SELECTED THEME:${N} ${BC}$clean_name${N}"
    echo -e "${BW}STATUS:${N} $cur_status"
    echo -e "${BC}------------------------------------------------------------${N}"
    echo -e " ${BG}[1]${N} Install"
    echo -e " ${BR}[2]${N} Uninstall"
    echo -e " ${BY}[0]${N} Back to Menu"
    echo -e "${BC}------------------------------------------------------------${N}"

    read -r -p "FROSTYY > " action

    case "$action" in
        1) run_blueprint "$NAME" "install" ;;
        2) run_blueprint "$NAME" "remove" ;;
        0) continue ;;
        *) echo -e "${R}Invalid choice.${N}" ;;
    esac

    echo
    read -r -p "Press Enter to return..."
done

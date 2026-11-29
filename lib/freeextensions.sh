#!/usr/bin/env bash

# ============================================================
#   FROSTYY && SHIVAMBROOG
#   Pterodactyl Blueprint Control Hub
#   Custom Edition v2.0 (fixed)
# ============================================================

# Root protection
if [[ $EUID -ne 0 ]]; then
    echo "ERROR: Please run as root!"
    exit 1
fi

set -o pipefail

# Colors
R='\033[0;31m'
G='\033[0;32m'
Y='\033[0;33m'
B='\033[0;34m'
M='\033[0;35m'
C='\033[0;36m'
W='\033[0;97m'
N='\033[0m'
BG='\033[1;32m'
BR='\033[1;31m'
BY='\033[1;33m'
BC='\033[1;36m'
BM='\033[1;35m'
BW='\033[1;97m'

# Panel path: override with PANEL=/path ./frostyy.sh
# Auto-detect: default path first, then Docker path /app
if [[ -z "$PANEL" ]]; then
    if [[ -f "/var/www/pterodactyl/blueprint.sh" ]]; then
        PANEL="/var/www/pterodactyl"
    elif [[ -f "/app/blueprint.sh" ]]; then
        PANEL="/app"
    else
        PANEL="/var/www/pterodactyl"
    fi
fi

EXTENSIONS="$PANEL/storage/extensions"
URL="https://github.com/ytmcnet-byte/ptero-addons/raw/refs/heads/main/thame/Extension"

selected_indices=()

trap 'echo -e "\n${R}Exiting...${N}"; exit 130' INT

# ============================================================
# EXTENSION DATABASE
# ============================================================

names=(
"adminauditlogs.blueprint"
"huxregister.blueprint"
"loader.blueprint"
"lyrdyannounce.blueprint"
"mclogs.blueprint"
"mcplugins.blueprint"
"mctools.blueprint"
"minecraftplayermanager.blueprint"
"playerlisting.blueprint"
"resourcealerts.blueprint"
"resourcemanager.blueprint"
"serverbackgrounds.blueprint"
"serversplitter.blueprint"
"simplefavicons.blueprint"
"snowflakes.blueprint"
"sociallogin.blueprint"
"startupchanger.blueprint"
"subdomains.blueprint"
"tawkto.blueprint"
"versionchanger.blueprint"
"pteromonaco.blueprint"
"urldownloader.blueprint"
"consolelogs.blueprint"
"laravellogs.blueprint"
"vanillatweaks.blueprint"
"modrinthbrowser.blueprint"
"nopagination.blueprint"
"activitypurges.blueprint"
"redirect.blueprint"
"simplefooters.blueprint"
"paneladdressoverride.blueprint"
"shownodeids.blueprint"
"votifiertester.blueprint"
"sidebar.blueprint"
"translations.blueprint"
"monacoeditor.blueprint"
"minecraftpluginmanager.blueprint"
"subdomainmanager.blueprint"
"serverimporter.blueprint"
"pstatistics.blueprint"
"pullfiles.blueprint"
"serverpropsmanager.blueprint"
"motdmaker.blueprint"
"servericonimporter.blueprint"
"sagaautosuspension.blueprint"
"sagaminecraftmodpackinstaller.blueprint"
"blueannoucements.blueprint"
"trashbin.blueprint"
"eggchanger.blueprint"
"mysqlautobackup.blueprint"
"configeditor.blueprint"
"customserversort.blueprint"
"databaseimportexport.blueprint"
"minecraftmodmanager.blueprint"
"serverid.blueprint"
"stats.blueprint"
"vminfo.blueprint"
"customcss.blueprint"
"autobackups.blueprint"
"node.blueprint"
"mcp.blueprint"
"mcplayer.blueprint"
"pterodactylramburst.blueprint"
"pterodactylpanelban.blueprint"
"pterodactylcpuburst.blueprint"
)

# ============================================================
# ASCII BRANDING
# ============================================================

show_header() {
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
    echo -e "${BW}          PTERODACTYL BLUEPRINT CONTROL HUB${N}"
    echo -e "${C}                   CUSTOM EDITION v2.0${N}"
    echo -e "${BC}============================================================${N}"
    echo -e "${W} Panel: ${PANEL}${N}"
    echo -e "${G} ● Installed${N}  ${R}○ Not Installed${N}  ${BY}[+] Selected${N}"
    echo -e "${BC}------------------------------------------------------------${N}"
}

# ============================================================
# SELECTION HELPERS
# ============================================================

is_selected() {
    local index="$1"
    local item

    for item in "${selected_indices[@]}"; do
        [[ "$item" == "$index" ]] && return 0
    done

    return 1
}

is_installed() {
    [[ -d "$EXTENSIONS/${1%.blueprint}" ]]
}

# ============================================================
# BLUEPRINT RUNNER (FIX)
# Wrapper "blueprint" read PTERODACTYL_DIRECTORY env var.
# Var may point to /app (Docker default) = blueprint.sh missing.
# Force var to real panel path, call blueprint.sh direct.
# ============================================================

run_bp() {
    export PTERODACTYL_DIRECTORY="$PANEL"
    export FOLDER="$PANEL"
    export BLUEPRINT__FOLDER="$PANEL"

    # blueprint.sh may hardcode /app (Docker path). Link it to real panel.
    if [[ "$PANEL" != "/app" && ! -e /app ]]; then
        ln -s "$PANEL" /app
    fi

    if [[ -f "$PANEL/blueprint.sh" ]]; then
        bash "$PANEL/blueprint.sh" "$@"
    else
        blueprint "$@"
    fi
}

# ============================================================
# DOWNLOAD
# ============================================================

download_blueprint() {
    local name="$1"
    local destination="$PANEL/$name"

    if command -v curl >/dev/null 2>&1; then
        curl -fLsS --connect-timeout 15 --max-time 120 \
            "$URL/$name" -o "$destination"
    elif command -v wget >/dev/null 2>&1; then
        wget -q --timeout=120 "$URL/$name" -O "$destination"
    else
        echo -e "${R}ERROR: Install curl or wget first.${N}"
        return 1
    fi

    if [[ ! -s "$destination" ]] ||
       head -c 512 "$destination" |
           grep -Eiq '<!doctype html|<html|404: Not Found'; then
        rm -f "$destination"
        echo -e "${R}Download failed or returned an invalid file.${N}"
        return 1
    fi

    return 0
}

# ============================================================
# INSTALL / REMOVE
# ============================================================

run_blueprint() {
    local name="$1"
    local action="$2"
    local id="${name%.blueprint}"

    if [[ ! -d "$PANEL" ]]; then
        echo -e "${R}Panel directory not found: $PANEL${N}"
        return 1
    fi

    if [[ ! -f "$PANEL/blueprint.sh" ]] && ! command -v blueprint >/dev/null 2>&1; then
        echo -e "${R}Blueprint not found in $PANEL and not in PATH.${N}"
        return 1
    fi

    cd "$PANEL" || return 1

    if [[ "$action" == "install" ]]; then
        echo -e "\n${C}[DOWNLOAD]${N} $id"

        if ! download_blueprint "$name"; then
            return 1
        fi

        echo -e "${Y}Review the downloaded file before executing it.${N}"
        read -r -p "Install $id? [y/N]: " confirm

        if [[ "$confirm" =~ ^[Yy]$ ]]; then
            run_bp -i "$name"
            local result=$?
            rm -f "$PANEL/$name"

            if (( result == 0 )); then
                echo -e "${BG}[SUCCESS]${N} $id"
            else
                echo -e "${BR}[FAILED]${N} $id"
            fi

            return "$result"
        fi

        rm -f "$PANEL/$name"
        echo -e "${Y}[SKIPPED]${N} $id"

    else
        echo -e "\n${Y}[REMOVE]${N} $id"
        read -r -p "Confirm removal? [y/N]: " confirm

        if [[ "$confirm" =~ ^[Yy]$ ]]; then
            yes | run_bp -r "$id"
        else
            echo -e "${Y}[SKIPPED]${N} $id"
        fi
    fi
}

# ============================================================
# STATUS VIEW
# ============================================================

show_status() {
    show_header
    echo -e "${BW}EXTENSION STATUS${N}\n"

    local name

    for name in "${names[@]}"; do
        if is_installed "${name%.blueprint}"; then
            echo -e "${BG}[INSTALLED]${N} ${name%.blueprint}"
        else
            echo -e "${R}[NOT INSTALLED]${N} ${name%.blueprint}"
        fi
    done

    echo
    read -r -p "Press Enter to return..."
}

# ============================================================
# MENU
# ============================================================

show_menu() {
    show_header

    local i count=0 num clean_name status mark display_name

    for i in "${!names[@]}"; do
        num=$((i + 1))
        clean_name="${names[$i]%.blueprint}"
        display_name="${clean_name:0:22}"

        if is_installed "$clean_name"; then
            status="${BG}●${N}"
        else
            status="${R}○${N}"
        fi

        if is_selected "$i"; then
            mark="${BY}[+]${N}"
        else
            mark="   "
        fi

        printf " %b ${BG}%2d${N} %-22s %b  " \
            "$mark" "$num" "$display_name" "$status"

        ((count += 1))

        if (( count % 2 == 0 )); then
            echo
        fi
    done

    (( count % 2 != 0 )) && echo

    echo -e "${BC}------------------------------------------------------------${N}"
    echo -e "${BW}SELECTED: ${BY}${#selected_indices[@]}${N}"
    echo
    echo -e " ${BG}[i]${N} Install selected"
    echo -e " ${BR}[r]${N} Remove selected"
    echo -e " ${BY}[a]${N} Select all"
    echo -e " ${BC}[c]${N} Clear selection"
    echo -e " ${BM}[s]${N} Show extension status"
    echo -e " ${R}[0]${N} Exit"
    echo -e "${BC}------------------------------------------------------------${N}"
}

# ============================================================
# MAIN LOOP
# ============================================================

while true; do
    show_menu

    read -r -p "FROSTYY > " choice

    case "$choice" in
        0)
            echo -e "\n${BM}Thanks for using FROSTYY x SHIVAMBROOG!${N}"
            exit 0
            ;;

        c|C)
            selected_indices=()
            ;;

        a|A)
            selected_indices=()

            for i in "${!names[@]}"; do
                selected_indices+=("$i")
            done
            ;;

        s|S)
            show_status
            ;;

        i|I|r|R)
            if (( ${#selected_indices[@]} == 0 )); then
                echo -e "${R}Nothing selected!${N}"
                sleep 1
                continue
            fi

            action="install"
            [[ "$choice" =~ ^[rR]$ ]] && action="remove"

            for idx in "${selected_indices[@]}"; do
                run_blueprint "${names[$idx]}" "$action"
                echo
            done

            selected_indices=()
            read -r -p "Operations finished. Press Enter..."
            ;;

        *)
            for val in $choice; do
                if [[ "$val" =~ ^[0-9]+$ ]] &&
                   (( val >= 1 && val <= ${#names[@]} )); then

                    idx=$((val - 1))

                    if is_selected "$idx"; then
                        new_selection=()

                        for existing in "${selected_indices[@]}"; do
                            [[ "$existing" == "$idx" ]] ||
                                new_selection+=("$existing")
                        done

                        selected_indices=("${new_selection[@]}")
                    else
                        selected_indices+=("$idx")
                    fi
                else
                    echo -e "${R}Invalid option: $val${N}"
                fi
            done
            ;;
    esac
done

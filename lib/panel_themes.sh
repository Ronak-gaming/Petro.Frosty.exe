#!/usr/bin/env bash
set -uo pipefail

FROSTY_BLUEPRINT_BIN="/usr/local/bin/blueprint"

FROSTY_PRIVATE_DIR="${FROSTY_PRIVATE_DIR:-/opt/frosty-private}"

_frosty_blueprint_cmd() {
    if [[ -f "$FROSTY_BLUEPRINT_BIN" ]]; then
        chmod +x "$FROSTY_BLUEPRINT_BIN" 2>/dev/null
        echo "$FROSTY_BLUEPRINT_BIN"
        return 0
    fi
    if command -v blueprint >/dev/null 2>&1; then
        local resolved
        resolved="$(command -v blueprint)"
        chmod +x "$resolved" 2>/dev/null
        echo "$resolved"
        return 0
    fi
    echo ""
    return 1
}

blueprint_installed() {
    local framework="${FROSTY_PANEL_DIR:-/var/www/pterodactyl}"
    [[ -s "$framework/scripts/libraries/parse_yaml.sh" &&
       -s "$framework/.blueprint/assets/Emblem/emblem.jpg" &&
       -f "$framework/.blueprint/extensions/blueprint/private/db/installed_extensions" &&
       -n "$(_frosty_blueprint_cmd)" ]]
}

# Repair the official emblem on an installed framework with a matching release.
_frosty_restore_blueprint_emblem() (
    local panel="$1" version work zip
    version="$(sed -nE 's/^VERSION="([a-zA-Z0-9_.-]+)".*$/\1/p' "$panel/blueprint.sh")"
    if [[ ! "$version" =~ ^(beta|alpha)-[a-zA-Z0-9.-]+$ ]]; then
        _frosty_fail "Could not identify the installed Blueprint release for emblem repair"
        return 1
    fi
    work="$(mktemp -d)" || return 1
    trap 'rm -rf -- "$work"' EXIT
    zip="${FROSTY_BLUEPRINT_ZIP:-$work/release.zip}"
    if [[ -z "${FROSTY_BLUEPRINT_ZIP:-}" ]]; then
        curl -fLSs --max-time 120 -o "$zip" \
            "https://github.com/BlueprintFramework/framework/releases/download/$version/release.zip" || return 1
    fi
    local release_version
    release_version="$(unzip -p "$zip" blueprint.sh |
        sed -nE 's/^VERSION="([a-zA-Z0-9_.-]+)".*$/\1/p')" || return 1
    if [[ "$release_version" != "$version" ]]; then
        _frosty_fail "The Blueprint archive does not match the installed release"
        return 1
    fi
    unzip -p "$zip" blueprint/assets/Emblem/emblem.jpg >"$work/emblem.jpg" &&
        [[ -s "$work/emblem.jpg" ]] || return 1

    local destination
    for destination in .blueprint/assets/Emblem/emblem.jpg .blueprint/extensions/blueprint/assets/logo.jpg; do
        destination="$panel/$destination"
        [[ -s "$destination" ]] && continue
        mkdir -p -- "${destination%/*}" &&
            install -m 0644 -o www-data -g www-data -- "$work/emblem.jpg" "$destination" || return 1
    done
    _frosty_ok "Restored the official Blueprint emblem for $version"
)

install_blueprint() (
    echo ""
    echo -e "${C_CYAN:-}== Installing Blueprint Framework ==${C_RESET:-}"

    if blueprint_installed; then
        _frosty_ok "Blueprint already installed"
        return 0
    fi

    local panel_dir="${FROSTY_PANEL_DIR:-/var/www/pterodactyl}"
    if [[ ! -f "$panel_dir/artisan" ]]; then
        _frosty_fail "Panel directory not found at ${panel_dir} — install the Panel first"
        return 1
    fi

    if [[ -f "$panel_dir/.blueprint/extensions/blueprint/private/db/installed_extensions" &&
          -s "$panel_dir/blueprint.sh" && -s "$panel_dir/scripts/libraries/parse_yaml.sh" &&
          ! -s "$panel_dir/.blueprint/assets/Emblem/emblem.jpg" ]]; then
        _frosty_restore_blueprint_emblem "$panel_dir"
        return $?
    fi

    echo "    Installing Node.js 22 (required by Blueprint)..."
    if ! command -v node >/dev/null 2>&1 || [[ "$(node -v 2>/dev/null | cut -d. -f1 | tr -d v)" -lt 18 ]]; then
        DEBIAN_FRONTEND=noninteractive apt-get install -y ca-certificates curl git gnupg unzip wget zip >/tmp/frosty_blueprint_deps.log 2>&1
        mkdir -p /etc/apt/keyrings
        timeout 60 curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key 2>/dev/null | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg 2>/dev/null
        echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_22.x nodistro main" > /etc/apt/sources.list.d/nodesource.list
        DEBIAN_FRONTEND=noninteractive apt-get update -y >/tmp/frosty_blueprint_node.log 2>&1
        DEBIAN_FRONTEND=noninteractive apt-get install -y nodejs >>/tmp/frosty_blueprint_node.log 2>&1
    fi
    if ! command -v node >/dev/null 2>&1; then
        _frosty_fail "Node.js install failed — see /tmp/frosty_blueprint_node.log"
        return 1
    fi
    _frosty_ok "Node.js: $(node -v)"

    if ! command -v yarn >/dev/null 2>&1; then
        echo "    Installing Yarn..."
        npm i -g yarn >/tmp/frosty_blueprint_yarn.log 2>&1
    fi
    if ! command -v yarn >/dev/null 2>&1; then
        _frosty_fail "Yarn install failed — see /tmp/frosty_blueprint_yarn.log"
        return 1
    fi
    _frosty_ok "Yarn: $(yarn -v)"

    local work release
    work="$(mktemp -d)" || return 1
    trap 'rm -rf -- "$work"' EXIT
    release="$work/release.zip"
    # A local Blueprint release.zip wins over the download: lets you pin the exact version (e.g. the one your
    # purchased theme was tested with) and works offline. Looked up as blueprint-release.zip / release.zip.
    local local_zip="" d
    for d in "${FROSTY_BLUEPRINT_ZIP:-}" "${FROSTY_PRIVATE_DIR:-/opt/frosty-private}/blueprint-release.zip" \
             "${FROSTY_PRIVATE_DIR:-/opt/frosty-private}/release.zip" /root/blueprint-release.zip; do
        [[ -n "$d" && -f "$d" ]] && unzip -Z1 "$d" 2>/dev/null | grep -Fx "blueprint.sh" >/dev/null && { local_zip="$d"; break; }
    done
    if [[ -n "$local_zip" ]]; then
        echo "    Using your local Blueprint release: ${local_zip}"
        cp -f "$local_zip" "$release"
    else
        echo "    Downloading Blueprint (latest official release)..."
        local latest_url="https://github.com/BlueprintFramework/framework/releases/latest/download/release.zip"
        if ! timeout 120 curl -fL -o "$release" "$latest_url" >/tmp/frosty_blueprint_download.log 2>&1; then
            _frosty_fail "Blueprint download failed (HTTP error or timeout) — see /tmp/frosty_blueprint_download.log"
            return 1
        fi
    fi

    if ! unzip -t "$release" >/tmp/frosty_blueprint_verify.log 2>&1; then
        _frosty_fail "Downloaded file isn't a valid zip — see /tmp/frosty_blueprint_verify.log"
        file "$release" 2>/dev/null | sed 's/^/    /'
        return 1
    fi

    local extracted="$work/files" backup rc_file="$panel_dir/.blueprintrc"
    unzip -q "$release" -d "$extracted" > /tmp/frosty_blueprint_extract.log 2>&1 || {
        _frosty_fail "Blueprint extraction failed — see /tmp/frosty_blueprint_extract.log"
        return 1
    }
    if [[ ! -s "$extracted/blueprint.sh" || ! -s "$extracted/scripts/libraries/parse_yaml.sh" ||
          ! -s "$extracted/blueprint/assets/Emblem/emblem.jpg" ]]; then
        _frosty_fail "Blueprint archive is missing framework files or the official emblem"
        return 1
    fi
    if [[ -f /.dockerenv ]] && grep -Fq 'FOLDER="/app"' "$extracted/blueprint.sh" &&
        [[ ! /app -ef "$panel_dir" ]]; then
        if [[ -e /app || -L /app ]] || ! ln -sT -- "$(realpath "$panel_dir")" /app; then
            _frosty_fail "Blueprint requires /app to point to $panel_dir. Existing /app was preserved."
            return 1
        fi
    fi

    backup="$(mktemp /var/tmp/frosty-blueprint-before.XXXXXXXX.tar.gz)" || return 1
    if ! tar -czf "$backup" --exclude=./vendor --exclude=./node_modules --exclude=./storage \
        -C "$panel_dir" .; then
        _frosty_fail "Panel file backup failed. Framework setup stopped."
        return 1
    fi
    _frosty_ok "Panel file backup: $backup"

    echo "    Installing panel JS dependencies (this can take a few minutes)..."
    ( cd "$panel_dir" && timeout 600 yarn install --frozen-lockfile >/tmp/frosty_blueprint_yarndeps.log 2>&1 )
    if [[ $? -ne 0 ]]; then
        _frosty_fail "yarn install failed — see /tmp/frosty_blueprint_yarndeps.log"
        return 1
    fi
    _frosty_ok "Panel JS dependencies installed"

    # Merge the archive's Blueprint tree directly into the hidden directory.
    # A visible blueprint/ directory can get nested by Blueprint's own mv.
    mkdir -p "$panel_dir/.blueprint" &&
        cp -an -- "$extracted/blueprint/." "$panel_dir/.blueprint/" &&
        mv -- "$extracted/blueprint" "$work/framework-assets" &&
        cp -a -- "$extracted/." "$panel_dir/" || return 1
    if [[ ! -f "$rc_file" ]]; then
        printf '%s\n' 'WEBUSER="www-data";' 'OWNERSHIP="www-data:www-data";' 'USERSHELL="/bin/bash";' > "$rc_file" || return 1
    fi

    echo "    Running Blueprint's own installer..."
    if ! (cd "$panel_dir" && bash blueprint.sh >/tmp/frosty_blueprint_setup.log 2>&1) ||
        ! grep -Fq 'Blueprint has completed its installation process.' /tmp/frosty_blueprint_setup.log ||
        grep -Eqi 'cannot stat .*emblem|command not found|compiled with [1-9][0-9]* errors?|Command failed with exit code|(^|[[:space:]])ERROR in[[:space:]]' /tmp/frosty_blueprint_setup.log ||
        ! blueprint_installed; then
        _frosty_fail "Blueprint setup could not be verified — see /tmp/frosty_blueprint_setup.log"
        return 1
    fi
    _frosty_ok "Blueprint framework files and installer completion verified"
)

# Fully removes Blueprint: its CLI, its data directory, its config file,
# and — critically — the hooks it wrote into AppServiceProvider.php,
# which is what actually breaks the panel if left dangling after a
# partial or corrupted Blueprint state (references to files that no
# longer exist cause a hard 500 on every request).
uninstall_blueprint() {
    echo ""
    echo -e "${C_CYAN:-}== Uninstalling Blueprint Framework ==${C_RESET:-}"
    local panel_dir="${FROSTY_PANEL_DIR:-/var/www/pterodactyl}"

    if [[ -f "${panel_dir}/app/Providers/AppServiceProvider.php" ]]; then
        cp "${panel_dir}/app/Providers/AppServiceProvider.php" "/tmp/AppServiceProvider.php.bak"
        sed -i '/Blueprint/d' "${panel_dir}/app/Providers/AppServiceProvider.php"
        _frosty_ok "Removed Blueprint hooks from AppServiceProvider.php (backup: /tmp/AppServiceProvider.php.bak)"
    fi

    rm -rf "${panel_dir}/app/Providers/Blueprint"
    rm -rf "${panel_dir}/.blueprint"
    rm -f "${panel_dir}/.blueprintrc"
    rm -f "$FROSTY_BLUEPRINT_BIN"
    _frosty_ok "Removed Blueprint files and data directory"

    echo "    Rebuilding autoloader and clearing caches..."
    ( cd "$panel_dir" && composer dump-autoload >/tmp/frosty_blueprint_uninstall.log 2>&1 )
    ( cd "$panel_dir" && "php${FROSTY_PHP_VERSION:-8.3}" artisan config:clear >>/tmp/frosty_blueprint_uninstall.log 2>&1 )
    ( cd "$panel_dir" && "php${FROSTY_PHP_VERSION:-8.3}" artisan cache:clear >>/tmp/frosty_blueprint_uninstall.log 2>&1 )

    local version_check
    version_check="$(cd "$panel_dir" && "php${FROSTY_PHP_VERSION:-8.3}" artisan --version 2>&1)"
    if echo "$version_check" | grep -q "^Laravel Framework"; then
        _frosty_ok "Panel boots cleanly: $version_check"
    else
        _frosty_fail "Panel still fails to boot after removal — see /tmp/frosty_blueprint_uninstall.log"
        echo "$version_check" | head -10 | sed 's/^/    /'
    fi
}

declare -F _frosty_menu_row >/dev/null 2>&1 || _frosty_menu_row() {
    local color="$1" label="$2" text="$3" pad
    pad=$(( 45 - ${#label} - ${#text} )); (( pad < 1 )) && pad=1
    printf '%b\n' "${C_FROST}${C_BOLD}║${C_RESET}  ${color}${label}${C_RESET} ${C_WHITE}${text}${C_RESET}$(printf '%*s' "$pad" '')${C_FROST}${C_BOLD}║${C_RESET}"
}

_frosty_panel_dir() { echo "${FROSTY_PANEL_DIR:-/var/www/pterodactyl}"; }

# Panel present + Blueprint present (offers to install it).
# Restores Blueprint's OWN core files (.blueprint/extensions/blueprint/...) when they are missing or emptied
# (symptom: "require(.../.blueprint/extensions/blueprint/private/extensionfs.php): Failed to open stream").
# Never overwrites files that exist; rebuilds the installed-extensions list from the extension folders.
blueprint_core_repair() {
    local panel_dir php_bin work zip="" d src dst
    panel_dir="$(_frosty_panel_dir)"; php_bin="php${FROSTY_PHP_VERSION:-8.3}"
    [[ -f "${panel_dir}/artisan" ]] || { _frosty_fail "Panel not found at ${panel_dir}"; return 1; }
    command -v unzip >/dev/null 2>&1 || DEBIAN_FRONTEND=noninteractive apt-get install -y unzip >/dev/null 2>&1

    work="$(mktemp -d /tmp/frosty_bpfix_XXXXXX)"
    for d in "${FROSTY_BLUEPRINT_ZIP:-}" "${FROSTY_PRIVATE_DIR:-/opt/frosty-private}/blueprint-release.zip" \
             "${FROSTY_PRIVATE_DIR:-/opt/frosty-private}/release.zip" /root/blueprint-release.zip; do
        [[ -n "$d" && -f "$d" ]] && unzip -Z1 "$d" 2>/dev/null | grep -Fx "blueprint.sh" >/dev/null && { zip="$d"; break; }
    done
    if [[ -z "$zip" ]]; then
        zip="${work}/release.zip"
        if ! timeout 120 curl -fL -o "$zip" "https://github.com/BlueprintFramework/framework/releases/latest/download/release.zip" >"${work}/dl.log" 2>&1; then
            _frosty_fail "Could not download the Blueprint release — see ${work}/dl.log"; return 1
        fi
    fi
    if ! unzip -q -o "$zip" 'blueprint/extensions/blueprint/*' -d "$work" 2>/dev/null; then
        _frosty_fail "That release does not contain Blueprint's core folder"; rm -rf "$work"; return 1
    fi

    src="${work}/blueprint/extensions/blueprint"
    dst="${panel_dir}/.blueprint/extensions/blueprint"
    mkdir -p "$dst"
    # a dangling symlink where the private folder should be would swallow the copy
    [[ -L "${dst}/private" && ! -e "${dst}/private" ]] && rm -f "${dst}/private"
    cp -a --update=none "${src}/." "${dst}/" 2>/dev/null || cp -an "${src}/." "${dst}/"
    _frosty_ok "Blueprint core files restored (existing files were not overwritten)"

    # Rebuild the list of installed extensions if the list is empty
    local db="${dst}/private/db/installed_extensions" id n=0
    mkdir -p "${dst}/private/db"
    if [[ ! -s "$db" ]]; then
        : > "$db"
        for d in "${panel_dir}"/.blueprint/extensions/*/; do
            id="$(basename "$d")"
            [[ "$id" == "blueprint" ]] && continue
            printf '|%s,' "$id" >> "$db"; n=$(( n + 1 ))
        done
        [[ $n -gt 0 ]] && _frosty_ok "Rebuilt the installed-extensions list (${n} found)"
    fi

    chown -R www-data:www-data "${panel_dir}/.blueprint" 2>/dev/null
    ( cd "$panel_dir" && "$php_bin" artisan optimize:clear >/dev/null 2>&1 )
    rm -rf "$work"
    return 0
}

_frosty_bp_ready() {
    local panel_dir; panel_dir="$(_frosty_panel_dir)"
    if [[ ! -f "${panel_dir}/artisan" ]]; then
        _frosty_fail "Panel not found at ${panel_dir} — install the Panel first"
        return 1
    fi
    if ! blueprint_installed; then
        _frosty_warn "Blueprint is required for this and is not installed."
        read -rp "  Install Blueprint now? [Y/n]: " bp_ans
        [[ "${bp_ans:-Y}" =~ ^[Yy] ]] || return 1
        install_blueprint || return 1
    fi
    return 0
}

# Installs a local .blueprint file. $1 = path, $2 = identifier (must equal the file's identifier).
_frosty_bp_install_file() (
    local src="$1" id="$2" panel_dir bp_bin log
    panel_dir="$(_frosty_panel_dir)"
    bp_bin="$(_frosty_blueprint_cmd)" || return 1
    [[ "$id" =~ ^[a-zA-Z0-9_-]+$ ]] || return 1
    log="/tmp/frosty_bp_${id}.log"
    load_module "blueprint-installer.sh" || return 1
    : >"$log" || return 1
    if ! install_blueprint_package "$panel_dir" "$bp_bin" "$src" "$id" "$log" >>"$log" 2>&1; then
        _frosty_fail "Blueprint could not verify installation of '$id' — see $log"
        tail -n 8 "$log" | sed 's/^/      /'
        return 1
    fi
    _frosty_ok "'$id' registered and installed (log: $log)"
)

# $1 = display name, $2 = direct .blueprint URL, $3 = identifier
_frosty_bp_install_release() {
    local name="$1" url="$2" id="$3" tmp
    echo ""
    echo -e "${C_CYAN:-}== Installing ${name} ==${C_RESET:-}"
    _frosty_bp_ready || return 1
    tmp="$(mktemp /tmp/frosty_bp_dl_XXXXXX)"
    echo "    Downloading ${name}..."
    if ! timeout 180 curl -fL --retry 2 -o "$tmp" "$url" >"/tmp/frosty_bp_${id}_download.log" 2>&1; then
        rm -f "$tmp"
        _frosty_fail "Download failed — see /tmp/frosty_bp_${id}_download.log"
        return 1
    fi
    _frosty_bp_install_file "$tmp" "$id"
    local rc=$?
    rm -f "$tmp"
    return $rc
}

# ── Paid products: the .blueprint file comes from YOUR purchase and is never bundled in the (public) installer ──
FROSTY_PRIVATE_DIR="${FROSTY_PRIVATE_DIR:-/opt/frosty-private}"

# Password prompt for the purchased items. Only a salted SHA-256 hash is stored (never the password).
# NOTE: this is a convenience gate — a bash script is readable by whoever has it, so it does not protect files
# that are hosted publicly. Keep purchased files private (private repo/host + FROSTY_PRIVATE_TOKEN).
# Change the password:  printf '%s' "frosty-private-v1NEWPASSWORD" | sha256sum   and set FROSTY_PRIVATE_PASS_HASH.
FROSTY_PRIVATE_SALT="frosty-private-v1"
FROSTY_PRIVATE_PASS_HASH="${FROSTY_PRIVATE_PASS_HASH:-95ade4d6f086de930f4c9dcd9de4a527f50aba22117998ca3ba9f261f2c032d1}"

_frosty_private_auth() {
    local pass hash tries=0
    if [[ -n "${FROSTY_PRIVATE_PASSWORD:-}" ]]; then
        hash="$(printf '%s' "${FROSTY_PRIVATE_SALT}${FROSTY_PRIVATE_PASSWORD}" | sha256sum | cut -d' ' -f1)"
        [[ "$hash" == "$FROSTY_PRIVATE_PASS_HASH" ]] && return 0
        _frosty_fail "FROSTY_PRIVATE_PASSWORD is wrong"; return 1
    fi
    while (( tries < 3 )); do
        read -rsp "  Password for purchased addons: " pass; echo ""
        hash="$(printf '%s' "${FROSTY_PRIVATE_SALT}${pass}" | sha256sum | cut -d' ' -f1)"
        if [[ "$hash" == "$FROSTY_PRIVATE_PASS_HASH" ]]; then return 0; fi
        tries=$(( tries + 1 ))
        _frosty_fail "Wrong password (${tries}/3)"
    done
    return 1
}

_frosty_find_purchased() {   # $1 = file name -> prints the first match
    local file="$1" d
    for d in "$FROSTY_PRIVATE_DIR" /root /opt/frosty/private "$PWD" "$(_frosty_panel_dir)/.frosty-private"; do
        [[ -f "${d}/${file}" ]] && { echo "${d}/${file}"; return 0; }
    done
    return 1
}

# $1 = display name, $2 = identifier, $3 = file name
install_purchased_extension() {
    local display="$1" id="$2" file="$3" found tmp=""
    echo ""
    echo -e "${C_CYAN:-}== Installing ${display} (purchased) ==${C_RESET:-}"
    _frosty_private_auth || { echo "Access denied."; return 1; }
    _frosty_bp_ready || return 1

    if found="$(_frosty_find_purchased "$file")"; then
        _frosty_ok "Found your file: ${found}"
    elif [[ -n "${FROSTY_PRIVATE_BASE_URL:-}" ]] && tmp="$(mktemp /tmp/frosty_bp_dl_XXXXXX)" \
         && timeout 180 curl -fL --retry 2 ${FROSTY_PRIVATE_TOKEN:+-H "Authorization: token ${FROSTY_PRIVATE_TOKEN}"} \
              -o "$tmp" "${FROSTY_PRIVATE_BASE_URL%/}/${file}" >"/tmp/frosty_bp_${id}_download.log" 2>&1; then
        found="$tmp"
        _frosty_ok "Downloaded ${file} from your private location"
    else
        [[ -n "$tmp" ]] && { rm -f "$tmp"; tmp=""; }
        _frosty_warn "${display} is a paid product — its .blueprint file is not part of this installer."
        echo "    Put the file you purchased at: ${FROSTY_PRIVATE_DIR}/${file}"
        echo "    (or enter a path / private https link now)."
        local src
        read -rp "  Path or https URL for ${file} [Enter = cancel]: " src
        src="${src//[[:space:]]/}"; src="${src/#\~/$HOME}"
        [[ -z "$src" ]] && { echo "Cancelled."; return 1; }
        if [[ "$src" =~ ^https:// ]]; then
            tmp="$(mktemp /tmp/frosty_bp_dl_XXXXXX)"
            if ! timeout 180 curl -fL --retry 2 -o "$tmp" "$src" >"/tmp/frosty_bp_${id}_download.log" 2>&1; then
                rm -f "$tmp"; _frosty_fail "Download failed — see /tmp/frosty_bp_${id}_download.log"; return 1
            fi
            found="$tmp"
        else
            found="$src"
        fi
    fi
    _frosty_bp_install_file "$found" "$id"
    local rc=$?
    [[ -n "$tmp" ]] && rm -f "$tmp"
    return $rc
}

install_nebula_theme()       { install_purchased_extension "Nebula (theme)" "nebula" "nebula.blueprint"; }
install_modpack_installer()  { install_purchased_extension "Saga Minecraft Modpack Installer" "sagaminecraftmodpackinstaller" "sagaminecraftmodpackinstaller.blueprint"; }
install_subdomain_manager()  { install_purchased_extension "Subdomain Manager" "subdomainmanager" "subdomainmanager.blueprint"; }

show_purchased_menu() {
    clear
    print_banner
    echo -e "${C_FROST}${C_BOLD}╔════════════════════════════════════════════════╗${C_RESET}"
    echo -e "${C_FROST}${C_BOLD}║${C_RESET}$(_frosty_center "${C_ICE}${C_BOLD}P U R C H A S E D   A D D O N S${C_RESET}" 48)${C_FROST}${C_BOLD}║${C_RESET}"
    echo -e "${C_FROST}${C_BOLD}╠════════════════════════════════════════════════╣${C_RESET}"
    _frosty_menu_row "$C_GREEN" "[1]" "Nebula (theme)"
    _frosty_menu_row "$C_GREEN" "[2]" "Modpack Installer (Saga)"
    _frosty_menu_row "$C_GREEN" "[3]" "Subdomain Manager"
    _frosty_menu_row "$C_BLUE"  "[4]" "Back"
    echo -e "${C_FROST}${C_BOLD}╚════════════════════════════════════════════════╝${C_RESET}"
    echo "  (password required — files come from your own purchase)"
    echo ""
    read -rp "  Select an option [1-4]: " pur_choice
    case "$pur_choice" in
        1) install_nebula_theme ;;
        2) install_modpack_installer ;;
        3) install_subdomain_manager ;;
        4) return 0 ;;
        *) echo -e "${C_RED}Invalid option.${C_RESET}"; sleep 1 ;;
    esac
    echo ""
    read -rp "  Press Enter to continue..." _
    show_purchased_menu
}

_frosty_open_blueprint_picker() (
    local PANEL_DIR
    PANEL_DIR="$(_frosty_panel_dir)"
    load_module "blueprint-installer.sh" && run_blueprint_installer "$1"
)

# Hub: Blueprint framework, shared package installer, and purchased addons.
show_themes_submenu() {
    clear
    print_banner
    echo -e "${C_FROST}${C_BOLD}╔════════════════════════════════════════════════╗${C_RESET}"
    echo -e "${C_FROST}${C_BOLD}║${C_RESET}$(_frosty_center "${C_ICE}${C_BOLD}T H E M E S  &  E X T E N S I O N S${C_RESET}" 48)${C_FROST}${C_BOLD}║${C_RESET}"
    echo -e "${C_FROST}${C_BOLD}╠════════════════════════════════════════════════╣${C_RESET}"
    if blueprint_installed; then
        _frosty_menu_row "$C_GREEN" "Blueprint:" "installed"
    else
        _frosty_menu_row "$C_RED" "Blueprint:" "not installed"
    fi
    _frosty_menu_row "$C_CYAN"   "[1]" "Install Blueprint Framework"
    _frosty_menu_row "$C_RED"    "[2]" "Uninstall Blueprint Framework"
    _frosty_menu_row "$C_PURPLE" "[3]" "Themes >"
    _frosty_menu_row "$C_GREEN"  "[4]" "Extensions >"
    _frosty_menu_row "$C_YELLOW" "[5]" "Purchased addons >  (password)"
    _frosty_menu_row "$C_BLUE"   "[6]" "Back"
    echo -e "${C_FROST}${C_BOLD}╚════════════════════════════════════════════════╝${C_RESET}"
    echo ""
    read -rp "  Select an option [1-6]: " hub_choice

    case "$hub_choice" in
        1) install_blueprint ;;
        2) uninstall_blueprint ;;
        3) _frosty_open_blueprint_picker themes; show_themes_submenu; return 0 ;;
        4) _frosty_open_blueprint_picker extensions; show_themes_submenu; return 0 ;;
        5) show_purchased_menu; show_themes_submenu; return 0 ;;
        6) return 0 ;;
        *) echo -e "${C_RED}Invalid option.${C_RESET}"; sleep 1 ;;
    esac

    echo ""
    read -rp "  Press Enter to continue..." _
    show_themes_submenu
}

run_themes_flow() {
    show_themes_submenu
}

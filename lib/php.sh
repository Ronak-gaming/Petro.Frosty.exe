#!/usr/bin/env bash
# ============================================================
# Frosty.exe - Phase 2 Step 3: PHP Installation & Configuration
# ============================================================

set -uo pipefail

# Self-healing apt helpers (lib/selfheal.sh). If that file is missing, plain apt is used so nothing breaks.
declare -F frosty_apt_update >/dev/null 2>&1 || load_module "selfheal.sh" >/dev/null 2>&1 || true
declare -F frosty_apt_update >/dev/null 2>&1 || frosty_apt_update() {
    DEBIAN_FRONTEND=noninteractive apt-get update -y >"${1:-/tmp/frosty_apt_update.log}" 2>&1
}
declare -F frosty_apt_install >/dev/null 2>&1 || frosty_apt_install() {
    local log="$1"; shift
    DEBIAN_FRONTEND=noninteractive apt-get install -y "$@" >"$log" 2>&1
}

FROSTY_PHP_VERSION="8.3"

FROSTY_PHP_PACKAGES=(
    "php${FROSTY_PHP_VERSION}"
    "php${FROSTY_PHP_VERSION}-common"
    "php${FROSTY_PHP_VERSION}-cli"
    "php${FROSTY_PHP_VERSION}-gd"
    "php${FROSTY_PHP_VERSION}-mysql"
    "php${FROSTY_PHP_VERSION}-mbstring"
    "php${FROSTY_PHP_VERSION}-bcmath"
    "php${FROSTY_PHP_VERSION}-xml"
    "php${FROSTY_PHP_VERSION}-fpm"
    "php${FROSTY_PHP_VERSION}-curl"
    "php${FROSTY_PHP_VERSION}-zip"
    "php${FROSTY_PHP_VERSION}-intl"
)

FROSTY_PHP_REQUIRED_EXT=(
    json mbstring pdo pdo_mysql posix zip curl gd xml bcmath tokenizer intl
)

# Remove ondrej PPA sources (a stale one for an unsupported release breaks every `apt-get update`).
_frosty_cleanup_ondrej_ppa() {
    rm -f /etc/apt/sources.list.d/*ondrej*php* 2>/dev/null
    grep -l "ppa.launchpadcontent.net/ondrej/php" /etc/apt/sources.list.d/* 2>/dev/null | xargs -r rm -f
}

# packages.sury.org/php — the canonical PHP source for Ubuntu 26.04+ (deb822 source + binary keyring).
_frosty_add_sury_repo() {
    local codename="$1"
    [[ -z "$codename" ]] && { echo "could not detect the Ubuntu codename" >>/tmp/frosty_php_ppa.log; return 1; }
    mkdir -p /usr/share/keyrings /etc/apt/sources.list.d
    if ! curl -fsSL --retry 2 -m 30 https://packages.sury.org/php/apt.gpg -o /usr/share/keyrings/deb.sury.org-php.gpg >>/tmp/frosty_php_ppa.log 2>&1; then
        return 1
    fi
    chmod 644 /usr/share/keyrings/deb.sury.org-php.gpg
    rm -f /etc/apt/trusted.gpg.d/php.gpg /etc/apt/sources.list.d/php.list
    printf 'Types: deb\nURIs: https://packages.sury.org/php/\nSuites: %s\nComponents: main\nSigned-By: /usr/share/keyrings/deb.sury.org-php.gpg\n' \
        "$codename" > /etc/apt/sources.list.d/sury-php.sources
}

_frosty_add_php_ppa() {
    echo "    Adding PHP repository..."

    if ! dpkg -s software-properties-common >/dev/null 2>&1; then
        frosty_apt_install /tmp/frosty_php_ppa.log software-properties-common ca-certificates lsb-release apt-transport-https curl
    fi

    local os_id="${FROSTY_OS_ID:-}"
    if [[ -z "$os_id" && -f /etc/os-release ]]; then
        os_id="$(. /etc/os-release && echo "${ID:-ubuntu}")"
    fi

    if [[ "$os_id" == "debian" ]]; then
        if grep -rq "packages.sury.org/php" /etc/apt/sources.list.d/ 2>/dev/null; then
            _frosty_ok "Sury PHP repository already added (Debian)"
        else
            mkdir -p /etc/apt/trusted.gpg.d
            if curl -fsSL https://packages.sury.org/php/apt.gpg -o /etc/apt/trusted.gpg.d/php.gpg >>/tmp/frosty_php_ppa.log 2>&1; then
                echo "deb https://packages.sury.org/php/ $(lsb_release -sc) main" > /etc/apt/sources.list.d/php.list
                _frosty_ok "Sury PHP repository added (Debian)"
            else
                _frosty_fail "Failed to add Sury PHP repository — see /tmp/frosty_php_ppa.log"
                return 1
            fi
        fi
    else
        # Ubuntu: the ondrej PPA only serves older releases (jammy/noble). Newer ones (e.g. 26.04 "resolute")
        # have NO Release file there and are served from packages.sury.org instead.
        local codename="${FROSTY_OS_CODENAME:-}"
        [[ -z "$codename" && -f /etc/os-release ]] && codename="$(. /etc/os-release && echo "${VERSION_CODENAME:-}")"
        [[ -z "$codename" ]] && codename="$(lsb_release -sc 2>/dev/null)"

        if curl -fsI -m 15 "https://ppa.launchpadcontent.net/ondrej/php/ubuntu/dists/${codename}/Release" >/dev/null 2>&1; then
            if grep -rq "ondrej/php" /etc/apt/sources.list.d/ 2>/dev/null; then
                _frosty_ok "PHP PPA already added (Ubuntu ${codename})"
                return 0
            fi
            if LC_ALL=C.UTF-8 add-apt-repository -y ppa:ondrej/php >>/tmp/frosty_php_ppa.log 2>&1; then
                _frosty_ok "PHP PPA added (Ubuntu ${codename})"
            else
                _frosty_fail "Failed to add PHP PPA — see /tmp/frosty_php_ppa.log"
                return 1
            fi
        else
            echo "    The ondrej PPA has no packages for Ubuntu ${codename} — using packages.sury.org instead..."
            _frosty_cleanup_ondrej_ppa
            if ! _frosty_add_sury_repo "$codename"; then
                _frosty_fail "Failed to add the Sury PHP repository — see /tmp/frosty_php_ppa.log"
                return 1
            fi
            _frosty_ok "Sury PHP repository added (Ubuntu ${codename})"
        fi
    fi

    if frosty_apt_update /tmp/frosty_php_ppa_update.log; then
        return 0
    else
        _frosty_fail "apt-get update after adding PHP repository failed — see /tmp/frosty_php_ppa_update.log"
        return 1
    fi
}

install_php() {
    echo ""
    echo "== Installing PHP ${FROSTY_PHP_VERSION} =="

    if command -v "php${FROSTY_PHP_VERSION}" >/dev/null 2>&1; then
        local current_ver
        current_ver="$(php${FROSTY_PHP_VERSION} -v 2>/dev/null | head -1)"
        _frosty_ok "PHP ${FROSTY_PHP_VERSION} already present: $current_ver"
    else
        if ! _frosty_add_php_ppa; then
            return 1
        fi

        echo "    Installing PHP ${FROSTY_PHP_VERSION} and extensions..."
        if frosty_apt_install /tmp/frosty_php_install.log "${FROSTY_PHP_PACKAGES[@]}"; then
            _frosty_ok "PHP ${FROSTY_PHP_VERSION} installed"
        else
            _frosty_fail "PHP installation failed — see /tmp/frosty_php_install.log"
            return 1
        fi
    fi

    if [[ -d /run/systemd/system ]]; then
        systemctl enable "php${FROSTY_PHP_VERSION}-fpm" >/dev/null 2>&1
        systemctl restart "php${FROSTY_PHP_VERSION}-fpm" >/dev/null 2>&1

        if systemctl is-active --quiet "php${FROSTY_PHP_VERSION}-fpm"; then
            _frosty_ok "php${FROSTY_PHP_VERSION}-fpm running"
        else
            _frosty_fail "php${FROSTY_PHP_VERSION}-fpm failed to start"
            systemctl status "php${FROSTY_PHP_VERSION}-fpm" --no-pager | tail -20
            return 1
        fi
    else
        local fpm_sock="/run/php/php${FROSTY_PHP_VERSION}-fpm.sock"
        local fpm_pid="/run/php/php${FROSTY_PHP_VERSION}-fpm.pid"
        local fpm_pattern="master process \\(.*php/${FROSTY_PHP_VERSION}/fpm/php-fpm\\.conf\\)"

        if [[ -S "$fpm_sock" ]] && pgrep -f "$fpm_pattern" >/dev/null 2>&1; then
            _frosty_ok "php-fpm${FROSTY_PHP_VERSION} already running (socket active)"
        else
            _frosty_warn "No systemd — starting php-fpm${FROSTY_PHP_VERSION} under pm2 for persistence"
            mkdir -p /run/php

            if pgrep -f "$fpm_pattern" >/dev/null 2>&1; then
                _frosty_warn "Found existing php-fpm${FROSTY_PHP_VERSION} master process(es) — stopping before restart"
                pkill -f "$fpm_pattern" 2>/dev/null
                sleep 1
                pkill -9 -f "$fpm_pattern" 2>/dev/null
            fi
            if command -v pm2 >/dev/null 2>&1; then
                pm2 delete php-fpm >/dev/null 2>&1
            fi
            rm -f "$fpm_sock" "$fpm_pid"

            load_module "pm2.sh"
            if ! _frosty_ensure_pm2; then
                _frosty_fail "pm2 setup failed — cannot start php-fpm persistently"
                return 1
            fi
            if ! _frosty_pm2_start "php-fpm" "/" "php-fpm${FROSTY_PHP_VERSION}" "-F"; then
                echo "    -- config test (php-fpm${FROSTY_PHP_VERSION} -t) --"
                "php-fpm${FROSTY_PHP_VERSION}" -t 2>&1 | sed 's/^/    /'
                echo "    pm2 logs:"
                pm2 logs php-fpm --lines 20 --nostream 2>/dev/null
                return 1
            fi

            sleep 1
            if [[ -S "$fpm_sock" ]]; then
                _frosty_ok "php-fpm${FROSTY_PHP_VERSION} running (socket active, pm2)"
            else
                _frosty_fail "php-fpm${FROSTY_PHP_VERSION} started under pm2 but socket never appeared"
                return 1
            fi
        fi
    fi

    local missing_ext=()
    for ext in "${FROSTY_PHP_REQUIRED_EXT[@]}"; do
        if ! "php${FROSTY_PHP_VERSION}" -m 2>/dev/null | grep -qi "^${ext}$"; then
            missing_ext+=("$ext")
        fi
    done

    if [[ ${#missing_ext[@]} -gt 0 ]]; then
        _frosty_warn "Missing PHP extensions detected: ${missing_ext[*]} — reinstalling explicitly"
        frosty_apt_update /tmp/frosty_php_ext_retry.log
        local ext_pkgs=()
        for ext in "${missing_ext[@]}"; do
            case "$ext" in
                json|pdo|posix|tokenizer) ext_pkgs+=("php${FROSTY_PHP_VERSION}-common") ;;
                pdo_mysql) ext_pkgs+=("php${FROSTY_PHP_VERSION}-mysql") ;;
                *) ext_pkgs+=("php${FROSTY_PHP_VERSION}-${ext}") ;;
            esac
        done
        frosty_apt_install /tmp/frosty_php_ext_install.log "${ext_pkgs[@]}"

        missing_ext=()
        for ext in "${FROSTY_PHP_REQUIRED_EXT[@]}"; do
            if ! "php${FROSTY_PHP_VERSION}" -m 2>/dev/null | grep -qi "^${ext}$"; then
                missing_ext+=("$ext")
            fi
        done
    fi

    if [[ ${#missing_ext[@]} -eq 0 ]]; then
        _frosty_ok "All required PHP extensions loaded"
    else
        _frosty_fail "Missing PHP extensions after retry: ${missing_ext[*]} — see /tmp/frosty_php_ext_retry.log"
        return 1
    fi

    export FROSTY_PHP_VERSION
    return 0
}

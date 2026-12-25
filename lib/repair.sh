#!/usr/bin/env bash
set -uo pipefail

# Blueprint stores the router in the extension directory and links it from
# routes/blueprint/<scope>. Prefer the router from the installed version.
_frosty_repair_blueprint_route() (
    local panel_dir="$1" scope="$2" id="$3" route router archive temp entry
    [[ "$scope" =~ ^(web|client|application)$ && "$id" =~ ^[a-zA-Z0-9_-]+$ ]] || return 1
    route="$panel_dir/routes/blueprint/$scope/$id.php"
    router="$panel_dir/.blueprint/extensions/$id/routers/$scope.php"
    [[ ! -e "$route" ]] || return 1

    if [[ ! -f "$router" ]]; then
        [[ ! -e "$router" && ! -L "$router" ]] || return 1
        archive="${FROSTY_SCRIPT_DIR:-/opt/frosty}/lib/Theme-Blueprint,Extensions/Extensions/$id.blueprint"
        temp="$(mktemp -d)" || return 1
        trap 'rm -rf -- "$temp"' EXIT
        if [[ ! -f "$archive" ]]; then
            archive="$temp/$id.blueprint"
            curl -fsSL --max-time 30 "${FROSTY_RAW_BASE}/lib/Theme-Blueprint,Extensions/Extensions/$id.blueprint" -o "$archive" || return 1
        fi

        # Read requests.routers.<scope> from Blueprint's package manifest.
        entry="$(unzip -p "$archive" conf.yml | tr -d '\r' | awk -v scope="$scope" '
            /^[^[:space:]]/ { requests = ($0 ~ /^requests:[[:space:]]*$/); routers = 0 }
            requests && /^  [^[:space:]]/ { routers = ($0 ~ /^  routers:[[:space:]]*$/) }
            routers && $0 ~ ("^    " scope ":[[:space:]]*") {
                sub(/^[^:]*:[[:space:]]*/, "")
                sub(/[[:space:]]*$/, "")
                gsub(/^["\047]|["\047]$/, "")
                print
            }
        ')" || return 1
        [[ "$entry" =~ ^[a-zA-Z0-9_][a-zA-Z0-9_./-]*\.php$ && "$entry" != *..* ]] || return 1
        # Blueprint expands extension identifiers before copying router templates.
        unzip -p "$archive" "$entry" |
            sed -e 's/!{identifier}/{__BP_ESCAPED__identifier}/g' \
                -e "s/{identifier}/$id/g" \
                -e 's/{__BP_ESCAPED__identifier}/{identifier}/g' >"$temp/router.php" &&
            [[ -s "$temp/router.php" ]] &&
            "php${FROSTY_PHP_VERSION:-8.3}" -l "$temp/router.php" >/dev/null &&
            mkdir -p -- "${router%/*}" &&
            install -m 0644 -T -- "$temp/router.php" "$router" || return 1
    fi

    [[ -f "$route" ]] && return 0  # The restored router can resolve a dangling link.
    mkdir -p -- "${route%/*}" || return 1
    if [[ -L "$route" ]]; then
        ln -srfT -- "$router" "$route"  # Replace a dangling link left by a panel move.
    else
        ln -srT -- "$router" "$route"
    fi
)

_frosty_repair_http_status() {
    curl -s --max-time 10 -o /dev/null -w '%{http_code}' http://localhost/ 2>/dev/null
}

_frosty_report_nginx_response() {
    case "$1" in
        [45][0-9][0-9]) _frosty_warn "nginx is responding, but the site returned HTTP $1" ;;
        *) _frosty_ok "nginx responding (HTTP $1)" ;;
    esac
}

# A newer AssetComposer can survive a downgrade to the standalone 2024-08
# admin library. Both APIs can read this single setting.
_frosty_repair_blueprint_asset_composer() (
    local panel_dir="$1" composer php_bin compatibility work backup
    composer="$panel_dir/app/Http/ViewComposers/AssetComposer.php"
    php_bin="php${FROSTY_PHP_VERSION:-8.3}"
    [[ -f "$composer" && ! -L "$composer" ]] || return 0
    grep -Fq -- '->dbGetMany(' "$composer" 2>/dev/null || return 0

    compatibility="$(cd "$panel_dir" && runuser -u www-data -- "$php_bin" -r '
        require "vendor/autoload.php";
        $library = new ReflectionClass(
            Pterodactyl\BlueprintFramework\Libraries\ExtensionLibrary\Admin\BlueprintAdminLibrary::class
        );
        echo !$library->hasMethod("dbGetMany")
            && $library->hasMethod("dbGet") && $library->getMethod("dbGet")->isPublic()
            ? "legacy" : "skip";
    ')" || return 1
    [[ "$compatibility" == legacy ]] || return 0

    work="$(mktemp -d "${composer%/*}/.frosty-composer.XXXXXXXX")" || return 1
    trap 'rm -rf -- "$work"' EXIT
    cp -p -- "$composer" "$work/original.php" || return 1
    "$php_bin" -- "$work/original.php" "$work/AssetComposer.php" <<'PHP' || return 1
<?php
$source = file_get_contents($argv[1]);
$pattern = <<<'REGEX'
~\$this->blueprint->dbGetMany\('blueprint',\s*\[\s*'flags:disable_attribution',?\s*\]\)~
REGEX;
$replacement = <<<'CODE'
['flags:disable_attribution' => $this->blueprint->dbGet('blueprint', 'flags:disable_attribution')]
CODE;
$updated = preg_replace($pattern, $replacement, $source, -1, $count);
if ($count !== 1 || $updated === null || file_put_contents($argv[2], $updated) === false) {
    fwrite(STDERR, "Expected one Blueprint attribution lookup in AssetComposer.php.\n");
    exit(1);
}
PHP
    "$php_bin" -l "$work/AssetComposer.php" >/dev/null || return 1
    chown --reference="$work/original.php" "$work/AssetComposer.php" &&
        chmod --reference="$work/original.php" "$work/AssetComposer.php" || return 1
    cmp -s -- "$composer" "$work/original.php" || return 1

    backup="$(mktemp "${composer}.bak.XXXXXXXX")" || return 1
    cp -p -- "$work/original.php" "$backup" &&
        mv -fT -- "$work/AssetComposer.php" "$composer" || return 1
    _frosty_ok "Patched Blueprint attribution lookup. Backup: $backup"
)

# Compare log offsets around a real web request. An old CLI exception can
# otherwise look like the cause of the current HTTP failure.
_frosty_check_panel_http() {
    local panel_dir="$1" log identity previous offset detail status
    local -a service_logs=(
        /var/log/nginx/pterodactyl.error.log
        /var/log/nginx/error.log
        "/var/log/php${FROSTY_PHP_VERSION:-8.3}-fpm.log"
    )
    local -A log_before=()
    for log in "$panel_dir"/storage/logs/laravel*.log "${service_logs[@]}"; do
        [[ -f "$log" && ! -L "$log" ]] || continue
        identity="$(stat -c '%d:%i %s' -- "$log")" || continue
        log_before["$log"]="$identity"
    done

    status="$(_frosty_repair_http_status)" || status=000
    case "$status" in
        [23][0-9][0-9])
            _frosty_ok "Panel responding (HTTP $status)"
            return 0
            ;;
    esac

    _frosty_fail "Laravel boots, but the local panel request returned HTTP $status"
    local found=0
    for log in "$panel_dir"/storage/logs/laravel*.log "${service_logs[@]}"; do
        [[ -f "$log" && ! -L "$log" ]] || continue
        identity="$(stat -c '%d:%i %s' -- "$log")" || continue
        previous="${log_before[$log]:-}"
        offset=0
        if [[ -n "$previous" && "${identity% *}" == "${previous% *}" && "${identity##* }" -ge "${previous##* }" ]]; then
            offset="${previous##* }"
        fi
        detail="$(tail -c "+$((offset + 1))" -- "$log" | awk '
            /^\[[^]]+\] [^ ]+\.(ERROR|CRITICAL|ALERT|EMERGENCY):/ || /\[(error|crit|alert|emerg)\]/ || /^\[[^]]+\] (ERROR|WARNING):/ {
                sub(/ \{".*$/, "")
                error = $0
            }
            END { if (error != "") print substr(error, 1, 500) }
        ')"
        if [[ -n "$detail" ]]; then
            printf '    %s\n    %s\n' "$log" "$detail"
            found=1
        fi
    done
    if (( ! found )); then
        _frosty_warn "No new error in the usual panel, nginx, or PHP-FPM log files during the request."
    fi
    return 1
}

_frosty_reload_panel_fpm() {
    local fpm_pattern="$1" pid
    if [[ -d /run/systemd/system ]] &&
        systemctl reload "php${FROSTY_PHP_VERSION:-8.3}-fpm"; then
        return 0
    fi
    # PHP-FPM also supports a graceful reload outside systemd. Require a
    # single root-owned master for the configured PHP version.
    pid="$(pgrep -u 0 -f "^php-fpm: $fpm_pattern$")" || return 1
    [[ "$pid" =~ ^[1-9][0-9]*$ ]] && kill -USR2 "$pid"
}

_frosty_verify_panel_http() {
    local panel_dir="$1" fpm_pattern="$2" result composer
    if result="$(_frosty_check_panel_http "$panel_dir")"; then
        printf '%s\n' "$result"
        return 0
    fi

    composer="$panel_dir/app/Http/ViewComposers/AssetComposer.php"
    if [[ "$result" == *"BlueprintAdminLibrary::dbGetMany()"* ]] &&
        grep -Fq -- "->dbGet('blueprint', 'flags:disable_attribution')" "$composer" 2>/dev/null &&
        ! grep -Fq -- '->dbGetMany(' "$composer" 2>/dev/null; then
        _frosty_warn "The web request still used the old Blueprint call. Reloading PHP-FPM and checking again."
        if _frosty_reload_panel_fpm "$fpm_pattern"; then
            sleep 2
            _frosty_check_panel_http "$panel_dir"
            return $?
        fi
        _frosty_warn "Could not reload the configured PHP-FPM service"
    fi

    printf '%s\n' "$result"
    return 1
}

repair_all_services() (
    # A panel update can remove the directory the installer was launched from.
    if ! pwd -P >/dev/null 2>&1; then
        cd -P / 2>/dev/null || return 1
    fi
    echo ""
    echo -e "${C_CYAN:-}== Frosty Repair: Starting All Services ==${C_RESET:-}"
    echo ""

    load_module "pm2.sh" || return 1
    if [[ ! -d /run/systemd/system ]]; then
        _frosty_pm2_resurrect
    fi

    # MariaDB
    if mysqladmin ping >/dev/null 2>&1; then
        _frosty_ok "MariaDB already running"
    else
        echo "    Starting MariaDB..."
        mkdir -p /run/mysqld
        chown mysql:mysql /run/mysqld 2>/dev/null
        chmod 755 /run/mysqld 2>/dev/null
        if [[ -d /run/systemd/system ]]; then
            systemctl restart mariadb >/dev/null 2>&1
        elif _frosty_ensure_pm2 >/dev/null 2>&1; then
            _frosty_pm2_start "mariadb" "/" "/usr/sbin/mariadbd" "--user=mysql" >/dev/null 2>&1
        else
            service mariadb start >/dev/null 2>&1
        fi
        sleep 3
        mysqladmin ping >/dev/null 2>&1 && _frosty_ok "MariaDB started" || _frosty_fail "MariaDB failed to start"
    fi

    # Redis
    if redis-cli ping 2>/dev/null | grep -q PONG; then
        _frosty_ok "Redis already running"
    else
        echo "    Starting Redis..."
        if [[ -d /run/systemd/system ]]; then
            systemctl restart redis-server >/dev/null 2>&1
        elif _frosty_ensure_pm2 >/dev/null 2>&1; then
            _frosty_pm2_start "redis" "/" "redis-server" "--daemonize" "no" >/dev/null 2>&1
        else
            redis-server --daemonize yes >/dev/null 2>&1
        fi
        sleep 2
        redis-cli ping 2>/dev/null | grep -q PONG && _frosty_ok "Redis started" || _frosty_fail "Redis failed to start"
    fi

    # Docker
    if docker info >/dev/null 2>&1; then
        _frosty_ok "Docker already running"
    else
        echo "    Starting Docker..."
        if [[ -d /run/systemd/system ]]; then
            systemctl restart docker >/dev/null 2>&1
        else
            if [[ -f /var/run/docker.pid ]]; then
                local stale_pid
                stale_pid="$(cat /var/run/docker.pid 2>/dev/null)"
                if [[ -n "$stale_pid" ]]; then
                    kill -9 "$stale_pid" 2>/dev/null
                fi
                rm -f /var/run/docker.pid
            fi
            pkill -x dockerd >/dev/null 2>&1
            sleep 1
            if _frosty_ensure_pm2 >/dev/null 2>&1; then
                _frosty_pm2_start "dockerd" "/" "/usr/bin/dockerd" >/dev/null 2>&1
            else
                dockerd >/tmp/frosty_dockerd.log 2>&1 &
            fi
            sleep 5
        fi
        docker info >/dev/null 2>&1 && _frosty_ok "Docker started" || _frosty_fail "Docker failed to start"
    fi

    # PHP-FPM
    local fpm_sock="/run/php/php${FROSTY_PHP_VERSION:-8.3}-fpm.sock"
    local fpm_pid="/run/php/php${FROSTY_PHP_VERSION:-8.3}-fpm.pid"
    local fpm_pattern="master process \\(.*php/${FROSTY_PHP_VERSION:-8.3}/fpm/php-fpm\\.conf\\)"

    if [[ -S "$fpm_sock" ]] && pgrep -f "$fpm_pattern" >/dev/null 2>&1; then
        _frosty_ok "php-fpm already running"
    else
        if pgrep -f "$fpm_pattern" >/dev/null 2>&1; then
            _frosty_warn "Found existing php-fpm master process(es) with a dead socket — stopping before restart"
            pkill -f "$fpm_pattern" 2>/dev/null
            sleep 1
            pkill -9 -f "$fpm_pattern" 2>/dev/null
        fi
        rm -f "$fpm_sock" "$fpm_pid"
        mkdir -p /run/php
        echo "    Starting php-fpm..."
        if [[ -d /run/systemd/system ]]; then
            systemctl restart "php${FROSTY_PHP_VERSION:-8.3}-fpm" >/dev/null 2>&1
        elif _frosty_ensure_pm2 >/dev/null 2>&1; then
            _frosty_pm2_start "php-fpm" "/" "php-fpm${FROSTY_PHP_VERSION:-8.3}" "-F" >/dev/null 2>&1
        else
            "php-fpm${FROSTY_PHP_VERSION:-8.3}" -D >/tmp/frosty_php_fpm_repair.log 2>&1
        fi
        sleep 2
        if [[ -S "$fpm_sock" ]] && pgrep -f "$fpm_pattern" >/dev/null 2>&1; then
            _frosty_ok "php-fpm started"
        else
            _frosty_fail "php-fpm failed to start"
            "php-fpm${FROSTY_PHP_VERSION:-8.3}" -t 2>&1 | sed 's/^/    /'
        fi
    fi

    # nginx
    if ! command -v nginx >/dev/null 2>&1; then
        echo "    Nginx not found — installing Nginx..."
        DEBIAN_FRONTEND=noninteractive apt-get update -y >/tmp/frosty_nginx_repair.log 2>&1
        DEBIAN_FRONTEND=noninteractive apt-get install -y nginx >>/tmp/frosty_nginx_repair.log 2>&1
    fi

    local nginx_check
    nginx_check="$(_frosty_repair_http_status)" || nginx_check=000
    if [[ "$nginx_check" != "000" ]]; then
        _frosty_report_nginx_response "$nginx_check"
    else
        echo "    Starting nginx..."
        if [[ -d /run/systemd/system ]] && [[ "$(ps -p 1 -o comm= 2>/dev/null)" == "systemd" ]]; then
            systemctl restart nginx >/dev/null 2>&1 || service nginx restart >/dev/null 2>&1
        elif _frosty_ensure_pm2 >/dev/null 2>&1; then
            pkill -f "nginx: master process" >/dev/null 2>&1 || true
            sleep 1
            _frosty_pm2_start "nginx" "/" "nginx" "-g" "daemon off;" >/dev/null 2>&1
        else
            pkill -f nginx >/dev/null 2>&1 || true
            sleep 1
            nginx >/tmp/frosty_nginx_repair.log 2>&1 || true
        fi
        sleep 2
        nginx_check="$(_frosty_repair_http_status)" || nginx_check=000
        if [[ "$nginx_check" != "000" ]]; then
            _frosty_report_nginx_response "$nginx_check"
        else
            _frosty_fail "nginx failed to start — see /tmp/frosty_nginx_repair.log"
            nginx -t 2>&1 | tail -10 || true
        fi
    fi

    # Wings
    if command -v wings >/dev/null 2>&1; then
        local wings_up=0
        if [[ -d /run/systemd/system ]] && systemctl is-active --quiet wings 2>/dev/null; then
            wings_up=1
        elif command -v pm2 >/dev/null 2>&1 && pm2 describe wings 2>/dev/null | grep -q "online"; then
            wings_up=1
        elif pgrep -f "^/usr/local/bin/wings" >/dev/null 2>&1; then
            wings_up=1
        fi

        if [[ "$wings_up" -eq 1 ]]; then
            _frosty_ok "Wings already running"
        else
            echo "    Starting Wings..."
            if [[ -d /run/systemd/system ]]; then
                systemctl restart wings >/dev/null 2>&1
                sleep 3
                systemctl is-active --quiet wings && _frosty_ok "Wings started" || _frosty_warn "Wings did not start (check config)"
            else
                if _frosty_ensure_pm2 >/dev/null 2>&1; then
                    _frosty_pm2_start "wings" "/etc/pterodactyl" "/usr/local/bin/wings" >/dev/null 2>&1
                    sleep 2
                    pm2 describe wings 2>/dev/null | grep -q "online" && _frosty_ok "Wings started (pm2)" || _frosty_warn "Wings did not start (check config): pm2 logs wings"
                else
                    _frosty_warn "pm2 unavailable — cannot persistently restart Wings"
                fi
            fi
        fi
    fi

    # Cloudflare Tunnel
    local cf_marker="${HOME}/.frosty_cloudflare_configured" cf_failed=0
    if [[ -f "$cf_marker" ]]; then
        local cf_up=0
        if [[ -d /run/systemd/system ]] && systemctl is-active --quiet cloudflared 2>/dev/null; then
            cf_up=1
        elif _frosty_pm2_status cloudflared >/dev/null 2>&1; then
            cf_up=1
        elif pgrep -f "cloudflared.*tunnel.*run" >/dev/null 2>&1; then
            cf_up=1
        fi

        if [[ "$cf_up" -eq 1 ]]; then
            _frosty_ok "Cloudflare tunnel already running"
        else
            echo "    Starting Cloudflare tunnel..."
            if [[ -d /run/systemd/system ]]; then
                systemctl restart cloudflared >/dev/null 2>&1
                sleep 3
                if systemctl is-active --quiet cloudflared; then
                    _frosty_ok "Cloudflare tunnel started"
                else
                    _frosty_fail "Cloudflare tunnel failed to start — check journalctl -u cloudflared"
                    cf_failed=1
                fi
            elif _frosty_ensure_pm2; then
                local cf_token
                if ! cf_token="$(cat "$cf_marker")" || [[ -z "$cf_token" ]]; then
                    _frosty_fail "Cloudflare tunnel token is missing from $cf_marker"
                    cf_failed=1
                elif ! _frosty_pm2_start "cloudflared" / "cloudflared" "tunnel" $([[ -f "${HOME:-/root}/.frosty_cloudflare_protocol" ]] && echo "--protocol http2") "run" "--token" "$cf_token"; then
                    cf_failed=1
                fi
            else
                _frosty_fail "PM2 setup failed — Cloudflare tunnel is still down"
                cf_failed=1
            fi
        fi
    fi

    # Panel health check + auto-heal
    local panel_dir="${FROSTY_PANEL_DIR:-/var/www/pterodactyl}"
    if [[ -f "${panel_dir}/artisan" ]]; then
        local artisan_check route_error scope id repaired=0 booted=0
        local route_pattern='require(_once)?[[:space:]]*\([^)]*/routes/blueprint/(web|client|application)/([a-zA-Z0-9_-]+)\.php\)[[:space:]]*:[[:space:]]*Failed[[:space:]]+to[[:space:]]+open[[:space:]]+stream[[:space:]]*:[[:space:]]*No[[:space:]]+such[[:space:]]+file[[:space:]]+or[[:space:]]+directory'
        while true; do
            if artisan_check="$(cd "$panel_dir" && "php${FROSTY_PHP_VERSION:-8.3}" artisan --version --no-ansi 2>&1)"; then
                booted=1
                break
            fi
            # Symfony can decorate and wrap the diagnostic to fit the terminal.
            route_error="$(printf '%s\n' "$artisan_check" | sed $'s/\033\\[[0-9;]*m//g')"
            [[ "$route_error" =~ $route_pattern ]] || break
            scope="${BASH_REMATCH[2]}"
            id="${BASH_REMATCH[3]}"
            _frosty_warn "Blueprint router $scope/$id.php is missing — restoring it"
            if ! _frosty_repair_blueprint_route "$panel_dir" "$scope" "$id"; then
                _frosty_fail "Could not restore Blueprint router $scope/$id.php from the installed files or bundled package"
                return 1
            fi
            repaired=$((repaired + 1))
        done

        if (( repaired > 0 )); then
            if (( ! booted )); then
                _frosty_fail "Restored $repaired Blueprint router(s), but the panel still fails to boot"
                printf '%s\n' "$artisan_check" | sed -n '1,10s/^/    /p'
                return 1
            fi
            _frosty_ok "Restored $repaired Blueprint router(s) and Laravel boots"
        elif (( booted )); then
            _frosty_ok "Panel application boots cleanly ($artisan_check)"
        elif echo "$artisan_check" | grep -qE "extensionfs\.php|\.blueprint/extensions/blueprint"; then
            _frosty_warn "Blueprint's core files are missing (.blueprint/extensions/blueprint) — restoring them"
            load_module "panel_themes.sh"
            ( cd "$panel_dir" && "php${FROSTY_PHP_VERSION:-8.3}" artisan down >/dev/null 2>&1 )
            if blueprint_core_repair; then
                artisan_check="$(cd "$panel_dir" && "php${FROSTY_PHP_VERSION:-8.3}" artisan --version 2>&1)"
                if echo "$artisan_check" | grep -q "^Laravel Framework"; then
                    ( cd "$panel_dir" && "php${FROSTY_PHP_VERSION:-8.3}" artisan up >/dev/null 2>&1 )
                    _frosty_ok "Panel boots cleanly again ($artisan_check)"
                else
                    _frosty_fail "Core files restored, but the panel still fails to boot — panel left in maintenance mode"
                    echo "$artisan_check" | head -10 | sed 's/^/    /'
                    _frosty_warn "Next step: Themes & Extensions -> Install Blueprint Framework (re-runs the Blueprint installer)"
                    return 1
                fi
            else
                _frosty_fail "Could not restore Blueprint's core files — panel left in maintenance mode"
                return 1
            fi
        elif echo "$artisan_check" | grep -qiE "php extension|ext-[a-z]+|composer.json requires|your requirements could not be resolved|vendor/autoload"; then
            _frosty_warn "Panel fails to boot — looks like a missing-PHP-extension/composer mismatch, attempting auto-fix"
            ( cd "$panel_dir" && "php${FROSTY_PHP_VERSION:-8.3}" artisan down >/dev/null 2>&1 )
            ( cd "$panel_dir" && COMPOSER_ALLOW_SUPERUSER=1 COMPOSER_MEMORY_LIMIT=-1 timeout 600 \
                "php${FROSTY_PHP_VERSION:-8.3}" /usr/local/bin/composer install \
                --no-dev --optimize-autoloader --no-interaction \
                >/tmp/frosty_repair_composer.log 2>&1 )

            if [[ $? -eq 0 ]]; then
                ( cd "$panel_dir" && "php${FROSTY_PHP_VERSION:-8.3}" artisan config:clear >/dev/null 2>&1 )
                ( cd "$panel_dir" && "php${FROSTY_PHP_VERSION:-8.3}" artisan cache:clear >/dev/null 2>&1 )
                artisan_check="$(cd "$panel_dir" && "php${FROSTY_PHP_VERSION:-8.3}" artisan --version 2>&1)"
                if echo "$artisan_check" | grep -q "^Laravel Framework"; then
                    ( cd "$panel_dir" && "php${FROSTY_PHP_VERSION:-8.3}" artisan up >/dev/null 2>&1 )
                    _frosty_ok "Auto-fix worked — panel boots cleanly now ($artisan_check)"
                else
                    _frosty_fail "composer install succeeded but panel still fails to boot — see below, panel left in maintenance mode"
                    echo "$artisan_check" | head -10 | sed 's/^/    /'
                    return 1
                fi
            else
                _frosty_fail "Auto-fix composer install failed — see /tmp/frosty_repair_composer.log, panel left in maintenance mode"
                return 1
            fi
        else
            _frosty_fail "Panel application fails to boot"
            printf '%s\n' "$artisan_check" | sed -n '1,10s/^/    /p'
            return 1
        fi
        if ! _frosty_repair_blueprint_asset_composer "$panel_dir"; then
            _frosty_warn "Could not apply the Blueprint AssetComposer compatibility fix"
        fi
        _frosty_verify_panel_http "$panel_dir" "$fpm_pattern" || return 1
    fi
    (( cf_failed == 0 )) || return 1

    echo ""
    echo -e "${C_CYAN:-}Repair complete.${C_RESET:-}"
    return 0
)

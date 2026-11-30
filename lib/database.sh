#!/usr/bin/env bash
set -uo pipefail

# ── MariaDB without systemd (Docker/Codespaces/LXC): runtime dirs, data dir, and readable failures ──
_frosty_mariadb_prepare_runtime() {
    local user="${FROSTY_MYSQL_USER:-mysql}" run="${FROSTY_MYSQL_RUN:-/run/mysqld}" data="${FROSTY_MYSQL_DATA:-/var/lib/mysql}"
    getent passwd "$user" >/dev/null 2>&1 || useradd -r -s /usr/sbin/nologin "$user" >/dev/null 2>&1
    mkdir -p "$run" "$data" /var/log/mysql
    chown "$user":"$user" "$run" /var/log/mysql 2>/dev/null
    # first start in a container: the package's post-install could not initialise the data directory
    if [[ ! -d "${data}/mysql" ]]; then
        echo "    Initialising the MariaDB data directory..."
        if command -v mariadb-install-db >/dev/null 2>&1; then
            mariadb-install-db --user="$user" --datadir="$data" >/tmp/frosty_mariadb_initdb.log 2>&1
        elif command -v mysql_install_db >/dev/null 2>&1; then
            mysql_install_db --user="$user" --datadir="$data" >/tmp/frosty_mariadb_initdb.log 2>&1
        fi
    fi
    chown -R "$user":"$user" "$data" 2>/dev/null
}

# Prints the real reason MariaDB did not stay up (pm2 log files + MariaDB's own error log).
_frosty_mariadb_show_failure() {
    local f text="" shown=0
    for f in "${HOME}/.pm2/logs/mariadb-error.log" "${HOME}/.pm2/logs/mariadb-out.log" \
             /var/log/mysql/error.log /var/lib/mysql/*.err /tmp/frosty_mariadb_initdb.log; do
        [[ -f "$f" && -s "$f" ]] || continue
        echo "    --- ${f} (last lines)"
        tail -n 12 "$f" | sed 's/^/      /'
        text+="$(tail -n 40 "$f")"$'\n'; shown=1
    done
    [[ $shown -eq 0 ]] && echo "    (no MariaDB log output found — run: /usr/sbin/mariadbd --user=mysql   to see the error directly)"
    local t="${text,,}"
    case "$t" in
        *"unable to lock"*|*"already in use"*|*"address already in use"*) echo "    Cause: another MariaDB/MySQL is already running on this data directory/port (stop it: pkill -f mariadbd)." ;;
        *"permission denied"*|*"errcode: 13"*) echo "    Cause: permission problem on /run/mysqld or /var/lib/mysql (run: chown -R mysql:mysql /run/mysqld /var/lib/mysql)." ;;
        *"can't create/write to file"*|*"no such file or directory"*"mysqld"*) echo "    Cause: /run/mysqld is missing (the installer now creates it)." ;;
        *"table 'mysql."*|*"mysql.plugin"*|*"is not a valid"*|*"can't open the mysql"*) echo "    Cause: the data directory is not initialised/corrupt (try: mariadb-install-db --user=mysql --datadir=/var/lib/mysql)." ;;
        *"out of memory"*|*"cannot allocate memory"*) echo "    Cause: not enough free RAM for MariaDB." ;;
    esac
}

install_database() {
    echo ""
    echo "== Installing MariaDB =="

    dpkg --configure -a >/tmp/frosty_dpkg_fix.log 2>&1

    if dpkg -s mariadb-server >/dev/null 2>&1; then
        _frosty_ok "mariadb-server already installed"
    else
        echo "    Installing mariadb-server..."
        if DEBIAN_FRONTEND=noninteractive apt-get install -y mariadb-server mariadb-client >/tmp/frosty_mariadb_install.log 2>&1; then
            _frosty_ok "mariadb-server installed"
        else
            _frosty_warn "First install attempt failed — running dpkg repair and retrying once..."
            dpkg --configure -a >>/tmp/frosty_mariadb_install.log 2>&1
            DEBIAN_FRONTEND=noninteractive apt --fix-broken install -y >>/tmp/frosty_mariadb_install.log 2>&1
            if DEBIAN_FRONTEND=noninteractive apt-get install -y mariadb-server mariadb-client >>/tmp/frosty_mariadb_install.log 2>&1; then
                _frosty_ok "mariadb-server installed (after retry)"
            else
                _frosty_fail "MariaDB installation failed after retry — see /tmp/frosty_mariadb_install.log"
                return 1
            fi
        fi
    fi

    mkdir -p /run/mysqld
    chown mysql:mysql /run/mysqld 2>/dev/null
    chmod 755 /run/mysqld 2>/dev/null

    if [[ -d /run/systemd/system ]]; then
        systemctl enable mariadb >/dev/null 2>&1
        systemctl restart mariadb >/dev/null 2>&1
        if systemctl is-active --quiet mariadb; then
            _frosty_ok "mariadb service running"
        else
            _frosty_fail "mariadb service failed to start"
            systemctl status mariadb --no-pager | tail -20
            return 1
        fi
    else
        _frosty_warn "No systemd — starting MariaDB under pm2 for persistence"

        # Kill any bare background mariadbd from a previous run so pm2
        # owns the only instance bound to the socket.
        service mariadb stop >/dev/null 2>&1
        pkill -f "mariadbd" >/dev/null 2>&1
        sleep 1
        if command -v pm2 >/dev/null 2>&1; then
            pm2 delete mariadb >/dev/null 2>&1
        fi

        load_module "pm2.sh"
        if ! _frosty_ensure_pm2; then
            _frosty_fail "pm2 setup failed — cannot start MariaDB persistently"
            return 1
        fi
        _frosty_mariadb_prepare_runtime
        # mariadbd runs in the foreground by default (no daemon flag),
        # which is exactly what pm2 needs to supervise it.
        if ! _frosty_pm2_start "mariadb" "/" "/usr/sbin/mariadbd" "--user=mysql"; then
            echo "    Why MariaDB did not stay up:"
            _frosty_mariadb_show_failure
            return 1
        fi
        sleep 2
    fi

    # First-time InnoDB initialization can trigger 2-3 automatic pm2
    # restarts before MariaDB actually stabilizes and binds its socket
    # (confirmed from real logs: 3 restarts, each taking a few seconds).
    # 10 seconds total wasn't enough headroom for that and caused false
    # "failed" reports on installs that were actually fine — 40s is.
    local mysql_ready=0
    for i in $(seq 1 20); do
        if mysqladmin ping >/dev/null 2>&1; then
            mysql_ready=1
            break
        fi
        sleep 2
    done

    if [[ "$mysql_ready" -eq 1 ]]; then
        local ver
        ver="$(mysql --version 2>/dev/null)"
        _frosty_ok "MariaDB responding: $ver"
    else
        _frosty_fail "MariaDB not responding to ping after install"
        if [[ ! -d /run/systemd/system ]] && command -v pm2 >/dev/null 2>&1; then
            echo "    pm2 logs:"
            pm2 logs mariadb --lines 20 --nostream 2>/dev/null
        fi
        return 1
    fi

    return 0
}

install_redis() {
    echo ""
    echo "== Installing Redis =="

    dpkg --configure -a >/tmp/frosty_dpkg_fix.log 2>&1

    if dpkg -s redis-server >/dev/null 2>&1; then
        _frosty_ok "redis-server already installed"
    else
        echo "    Installing redis-server..."
        if DEBIAN_FRONTEND=noninteractive apt-get install -y redis-server >/tmp/frosty_redis_install.log 2>&1; then
            _frosty_ok "redis-server installed"
        else
            _frosty_warn "First install attempt failed — running dpkg repair and retrying once..."
            dpkg --configure -a >>/tmp/frosty_redis_install.log 2>&1
            DEBIAN_FRONTEND=noninteractive apt --fix-broken install -y >>/tmp/frosty_redis_install.log 2>&1
            if DEBIAN_FRONTEND=noninteractive apt-get install -y redis-server >>/tmp/frosty_redis_install.log 2>&1; then
                _frosty_ok "redis-server installed (after retry)"
            else
                _frosty_fail "Redis installation failed after retry — see /tmp/frosty_redis_install.log"
                return 1
            fi
        fi
    fi

    if [[ -d /run/systemd/system ]]; then
        systemctl enable redis-server >/dev/null 2>&1
        systemctl restart redis-server >/dev/null 2>&1
        if systemctl is-active --quiet redis-server; then
            _frosty_ok "redis-server service running"
        else
            _frosty_fail "redis-server service failed to start"
            systemctl status redis-server --no-pager | tail -20
            return 1
        fi
    else
        _frosty_warn "No systemd — starting Redis under pm2 for persistence"

        pkill -f "redis-server" >/dev/null 2>&1
        sleep 1
        if command -v pm2 >/dev/null 2>&1; then
            pm2 delete redis >/dev/null 2>&1
        fi

        load_module "pm2.sh"
        if ! _frosty_ensure_pm2; then
            _frosty_fail "pm2 setup failed — cannot start Redis persistently"
            return 1
        fi
        if ! _frosty_pm2_start "redis" "/" "redis-server" "--daemonize" "no"; then
            echo "    pm2 logs:"
            pm2 logs redis --lines 20 --nostream 2>/dev/null
            return 1
        fi
        sleep 1
    fi

    local redis_ready=0
    for i in 1 2 3 4 5 6 7 8; do
        if redis-cli ping 2>/dev/null | grep -q "PONG"; then
            redis_ready=1
            break
        fi
        sleep 2
    done

    if [[ "$redis_ready" -eq 1 ]]; then
        _frosty_ok "Redis responding (PONG)"
    else
        _frosty_fail "Redis not responding to ping after install"
        if [[ ! -d /run/systemd/system ]] && command -v pm2 >/dev/null 2>&1; then
            echo "    pm2 logs:"
            pm2 logs redis --lines 20 --nostream 2>/dev/null
        fi
        return 1
    fi

    return 0
}

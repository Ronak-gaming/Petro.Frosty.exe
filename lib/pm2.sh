#!/usr/bin/env bash
set -uo pipefail

_FROSTY_PM2_BIN_CACHE=""

# A pm2 that is merely *present* is not enough: it must actually run (a pm2 whose node is missing or
# incompatible prints nothing). Returns 0 only if "$1 -v" prints a version number.
_frosty_pm2_works() {
    local v
    v="$("$1" -v 2>/dev/null | tail -n 1)"
    [[ "$v" =~ ^[0-9]+\.[0-9]+ ]]
}

_frosty_pm2_bin() {
    if [[ -n "$_FROSTY_PM2_BIN_CACHE" && -f "$_FROSTY_PM2_BIN_CACHE" ]]; then
        echo "$_FROSTY_PM2_BIN_CACHE"
        return 0
    fi

    hash -r 2>/dev/null
    local on_path
    on_path="$(type -P pm2 2>/dev/null)"
    if [[ -n "$on_path" ]] && _frosty_pm2_works "$on_path"; then
        _FROSTY_PM2_BIN_CACHE="$on_path"
        echo "$_FROSTY_PM2_BIN_CACHE"
        return 0
    fi

    local npm_global
    npm_global="$(npm root -g 2>/dev/null)"
    for candidate in \
        "${npm_global}/pm2/bin/pm2" \
        "/usr/local/lib/node_modules/pm2/bin/pm2" \
        "/usr/lib/node_modules/pm2/bin/pm2" \
        "${HOME}/.npm-global/lib/node_modules/pm2/bin/pm2"; do
        if [[ -n "$candidate" && -f "$candidate" ]] && _frosty_pm2_works "$candidate"; then
            _FROSTY_PM2_BIN_CACHE="$candidate"
            echo "$candidate"
            return 0
        fi
    done

    echo ""
    return 1
}

_frosty_ensure_pm2() {
    if [[ -d /run/systemd/system ]]; then
        return 0
    fi
    _frosty_ensure_pm2_always
}

# Same as above but WITHOUT the systemd skip — for tools like the VPS
# Bot and JTG Panel that have no systemd-unit alternative and always
# need pm2 to run persistently, on any host.
_frosty_ensure_pm2_always() {

    if [[ -n "$(_frosty_pm2_bin)" ]]; then
        _frosty_ok "pm2 already installed: $("$(_frosty_pm2_bin)" -v 2>/dev/null | tail -n 1)"
        return 0
    fi

    # pm2 exists on PATH but does not run — say why, then reinstall it below
    local broken
    broken="$(type -P pm2 2>/dev/null)"
    if [[ -n "$broken" ]]; then
        _frosty_warn "pm2 found at ${broken} but it does not run: $("$broken" -v 2>&1 | head -n 2 | tr '\n' ' ')"
        _frosty_warn "Re-installing pm2 (node: $(command -v node 2>/dev/null || echo 'not found'))"
    fi

    if ! command -v node >/dev/null 2>&1 || ! command -v npm >/dev/null 2>&1; then
        echo "    Installing Node.js LTS..."
        if curl -fsSL https://deb.nodesource.com/setup_lts.x -o /tmp/frosty_nodesource.sh 2>/tmp/frosty_node_install.log; then
            bash /tmp/frosty_nodesource.sh >>/tmp/frosty_node_install.log 2>&1
            DEBIAN_FRONTEND=noninteractive apt-get install -y nodejs >>/tmp/frosty_node_install.log 2>&1
        else
            _frosty_fail "Failed to download NodeSource setup script — see /tmp/frosty_node_install.log"
            return 1
        fi

        if ! command -v node >/dev/null 2>&1; then
            _frosty_fail "Node.js installation failed — see /tmp/frosty_node_install.log"
            return 1
        fi
        _frosty_ok "Node.js installed: $(node -v)"
    else
        _frosty_ok "Node.js already present: $(node -v), npm $(npm -v)"
    fi

    echo "    Installing pm2 globally..."
    npm install -g pm2 >/tmp/frosty_pm2_install.log 2>&1
    local npm_rc=$?
    hash -r 2>/dev/null
    _FROSTY_PM2_BIN_CACHE=""

    local resolved
    resolved="$(_frosty_pm2_bin)"
    if [[ $npm_rc -eq 0 && -n "$resolved" ]]; then
        _frosty_ok "pm2 installed: $("$resolved" -v 2>/dev/null | tail -n 1)"
    else
        _frosty_fail "pm2 install failed or isn't callable after install — see /tmp/frosty_pm2_install.log"
        return 1
    fi

    return 0
}

_frosty_pm2_start() {
    local name="$1"
    local cwd="$2"
    shift 2
    local cmd=("$@")

    local pm2_bin
    pm2_bin="$(_frosty_pm2_bin)"
    if [[ -z "$pm2_bin" ]]; then
        echo "    pm2 missing — installing automatically..."
        _frosty_ensure_pm2_always >/dev/null 2>&1
        pm2_bin="$(_frosty_pm2_bin)"
    fi
    if [[ -z "$pm2_bin" ]]; then
        _frosty_fail "pm2 not available — cannot start '$name'. See /tmp/frosty_pm2_install.log"
        return 1
    fi

    if "$pm2_bin" describe "$name" >/dev/null 2>&1; then
        "$pm2_bin" restart "$name" >/dev/null 2>&1
    else
        if [[ ${#cmd[@]} -gt 1 ]]; then
            "$pm2_bin" start "${cmd[0]}" --name "$name" --cwd "$cwd" -- "${cmd[@]:1}" >/dev/null 2>&1
        else
            "$pm2_bin" start "${cmd[0]}" --name "$name" --cwd "$cwd" >/dev/null 2>&1
        fi
    fi

    local waited=0
    while [[ $waited -lt 10 ]]; do
        if "$pm2_bin" describe "$name" 2>/dev/null | grep -q "online"; then
            break
        fi
        sleep 1
        waited=$((waited + 1))
    done

    "$pm2_bin" save >/dev/null 2>&1

    if "$pm2_bin" describe "$name" 2>/dev/null | grep -q "online"; then
        _frosty_ok "'$name' running under pm2"
        return 0
    else
        _frosty_fail "'$name' failed to reach online state under pm2 — check: $pm2_bin logs $name"
        return 1
    fi
}

_frosty_pm2_status() {
    local name="$1"
    local pm2_bin
    pm2_bin="$(_frosty_pm2_bin)"
    if [[ -z "$pm2_bin" ]]; then
        echo "not running (pm2 not installed)"
        return 1
    fi
    if "$pm2_bin" describe "$name" 2>/dev/null | grep -q "online"; then
        echo "online"
        return 0
    else
        echo "not running"
        return 1
    fi
}

_frosty_pm2_resurrect() {
    if [[ -d /run/systemd/system ]]; then
        return 0
    fi
    local pm2_bin
    pm2_bin="$(_frosty_pm2_bin)"
    if [[ -z "$pm2_bin" ]]; then
        return 0
    fi
    "$pm2_bin" resurrect >/dev/null 2>&1
}

# Wrapper: every bare `pm2 ...` call in any Frosty module resolves the
# real binary by path. Fixes "pm2: command not found" when npm global
# bin dir is not on PATH. Does not install anything by itself.
pm2() {
    local b
    b="$(_frosty_pm2_bin)"
    [[ -z "$b" ]] && return 127
    "$b" "$@"
}

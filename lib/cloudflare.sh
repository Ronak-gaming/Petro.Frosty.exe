#!/usr/bin/env bash
set -uo pipefail

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH:-}"

FROSTY_CF_MARKER="${HOME:-/root}/.frosty_cloudflare_configured"
FROSTY_CF_BIN="/usr/local/bin/cloudflared"

_frosty_cf_bin() {
    if [[ -x "$FROSTY_CF_BIN" ]] && "$FROSTY_CF_BIN" --version >/dev/null 2>&1; then
        echo "$FROSTY_CF_BIN"
        return 0
    fi
    if command -v cloudflared >/dev/null 2>&1 && cloudflared --version >/dev/null 2>&1; then
        command -v cloudflared
        return 0
    fi
    echo ""
    return 1
}

FROSTY_CF_PROTO_MARKER="${HOME:-/root}/.frosty_cloudflare_protocol"

# pm2 "online" only means the process runs. Wait for a real edge connection in the log.
_frosty_cf_wait_connected() {
    local i
    for ((i = 0; i < ${FROSTY_CF_WAIT:-30}; i++)); do
        pm2 logs cloudflared --lines 100 --nostream 2>/dev/null | grep -q "Registered tunnel connection" && return 0
        sleep 1
    done
    return 1
}

# $1 = token, $2 = protocol (empty = cloudflared default)
_frosty_cf_pm2_run() {
    local token="$1" proto="${2:-}" bin args
    bin="$(_frosty_cf_bin)"
    args=(tunnel --no-autoupdate)
    [[ -n "$proto" ]] && args+=(--protocol "$proto")
    args+=(run --token "$token")

    pm2 delete cloudflared >/dev/null 2>&1 || true
    # remove old logs, so an old success line cannot count
    rm -f "${PM2_HOME:-${HOME:-/root}/.pm2}"/logs/cloudflared-{out,error}*.log
    _frosty_pm2_start "cloudflared" "${HOME:-/root}" "$bin" "${args[@]}" && _frosty_cf_wait_connected
}

_frosty_cf_start_with_fallback() {
    local token="$1" answer=""
    rm -f "$FROSTY_CF_PROTO_MARKER"
    _frosty_cf_pm2_run "$token" && return 0

    _frosty_warn "Tunnel did not connect with the normal protocol (QUIC/UDP may be blocked)."
    read -rp "  Try HTTP/2 instead? [y/N]: " answer || answer=""
    if [[ ! "$answer" =~ ^[Yy]([Ee][Ss])?$ ]]; then
        echo "    HTTP/2 not used."
        return 1
    fi

    _frosty_cf_pm2_run "$token" http2 || return 1
    echo "http2" > "$FROSTY_CF_PROTO_MARKER"
    _frosty_ok "Connected using HTTP/2"
}

install_cloudflared() {
    echo ""
    echo "== Installing cloudflared =="

    local existing_bin
    existing_bin="$(_frosty_cf_bin)"
    if [[ -n "$existing_bin" ]]; then
        _frosty_ok "cloudflared already installed: $("$existing_bin" --version 2>/dev/null | head -1)"
        return 0
    fi

    local arch cf_arch
    arch="$(uname -m)"
    case "$arch" in
        x86_64) cf_arch="amd64" ;;
        aarch64) cf_arch="arm64" ;;
        *) _frosty_fail "Unsupported architecture for cloudflared: $arch"; return 1 ;;
    esac

    mkdir -p /usr/local/bin
    rm -f "$FROSTY_CF_BIN" /usr/bin/cloudflared

    echo "    Downloading cloudflared (${cf_arch})..."
    if curl -fL --retry 2 --connect-timeout 15 -o "$FROSTY_CF_BIN" \
        "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-${cf_arch}" \
        >/tmp/frosty_cloudflared_download.log 2>&1; then
        chmod +x "$FROSTY_CF_BIN"
        ln -sf "$FROSTY_CF_BIN" /usr/bin/cloudflared 2>/dev/null || true
        hash -r 2>/dev/null || true
    fi

    if [[ -z "$(_frosty_cf_bin)" ]]; then
        _frosty_warn "Direct binary check failed — trying cloudflared .deb package..."
        if curl -fL --retry 2 --connect-timeout 15 -o /tmp/cloudflared.deb \
            "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-${cf_arch}.deb" \
            >>/tmp/frosty_cloudflared_download.log 2>&1; then
            DEBIAN_FRONTEND=noninteractive dpkg -i /tmp/cloudflared.deb >>/tmp/frosty_cloudflared_download.log 2>&1 || \
                DEBIAN_FRONTEND=noninteractive apt-get install -f -y >>/tmp/frosty_cloudflared_download.log 2>&1
            rm -f /tmp/cloudflared.deb
            hash -r 2>/dev/null || true
        fi
    fi

    local verified_bin
    verified_bin="$(_frosty_cf_bin)"
    if [[ -n "$verified_bin" ]]; then
        _frosty_ok "cloudflared installed: $("$verified_bin" --version 2>/dev/null | head -1)"
        return 0
    else
        _frosty_fail "cloudflared download or execution failed — see /tmp/frosty_cloudflared_download.log"
        return 1
    fi
}

connect_cloudflare_token() {
    echo ""
    echo -e "${C_CYAN:-}== Connect Cloudflare Tunnel (Token) ==${C_RESET:-}"
    echo ""

    local cf_bin
    cf_bin="$(_frosty_cf_bin)"
    if [[ -z "$cf_bin" ]]; then
        if ! install_cloudflared; then
            return 1
        fi
        cf_bin="$(_frosty_cf_bin)"
    fi

    echo "  Steps to get your token:"
    echo "    1. Go to https://one.dash.cloudflare.com/ -> Networks -> Tunnels"
    echo "    2. Click 'Create a tunnel' -> choose 'Cloudflared'"
    echo "    3. Name it (e.g. frosty-panel), click Save"
    echo "    4. On the install step, copy ONLY the long token string"
    echo "       (the part after '--token' in the command shown)"
    echo "    5. Paste it below"
    echo ""
    read -rp "  Paste your Cloudflare Tunnel token: " cf_token

    cf_token="$(echo "$cf_token" | grep -oE 'eyJ[A-Za-z0-9_=+/-]+' | head -1)"

    if [[ -z "$cf_token" ]]; then
        _frosty_fail "No valid Cloudflare token entered (token should start with 'eyJ')"
        return 1
    fi

    if [[ -d /run/systemd/system ]] && command -v systemctl >/dev/null 2>&1; then
        systemctl stop cloudflared >/dev/null 2>&1 || true
        "$cf_bin" service uninstall >/dev/null 2>&1 || true
    fi
    load_module "pm2.sh"
    if command -v pm2 >/dev/null 2>&1; then
        pm2 delete cloudflared >/dev/null 2>&1 || true
    fi
    pkill -f "cloudflared.*tunnel" >/dev/null 2>&1 || true

    echo "    Installing tunnel service..."
    local started_ok=0

    if [[ -d /run/systemd/system ]] && [[ "$(ps -p 1 -o comm= 2>/dev/null)" == "systemd" ]]; then
        if "$cf_bin" service install "$cf_token" >/tmp/frosty_cf_install.log 2>&1; then
            systemctl enable cloudflared >/dev/null 2>&1 || true
            systemctl restart cloudflared >/dev/null 2>&1 || true
            sleep 3
            if systemctl is-active --quiet cloudflared; then
                _frosty_ok "Cloudflare tunnel connected and running (systemd)"
                started_ok=1
            fi
        fi
        if [[ "$started_ok" -eq 0 ]]; then
            _frosty_warn "systemd service failed to start — falling back to pm2..."
            systemctl stop cloudflared >/dev/null 2>&1 || true
            systemctl disable cloudflared >/dev/null 2>&1 || true
            "$cf_bin" service uninstall >/dev/null 2>&1 || true
        fi
    else
        _frosty_warn "Container / non-systemd host detected — starting Cloudflare tunnel under pm2"
    fi

    if [[ "$started_ok" -eq 0 ]]; then
        if ! _frosty_ensure_pm2_always; then
            _frosty_fail "pm2 setup failed — cannot start Cloudflare tunnel persistently"
            return 1
        fi
        if _frosty_cf_start_with_fallback "$cf_token"; then
            _frosty_ok "Cloudflare tunnel connected and running (pm2)"
            started_ok=1
        else
            _frosty_fail "Cloudflare tunnel did not connect under pm2 — logs below:"
            pm2 logs cloudflared --lines 20 --nostream 2>/dev/null || true
            return 1
        fi
    fi

    echo "$cf_token" > "$FROSTY_CF_MARKER"
    chmod 600 "$FROSTY_CF_MARKER"

    echo ""
    echo -e "    ${C_CYAN:-}Tunnel connected. Now go to your Cloudflare Tunnel dashboard,${C_RESET:-}"
    echo -e "    ${C_CYAN:-}open the 'Public Hostname' tab, and add a route:${C_RESET:-}"
    echo -e "    ${C_CYAN:-}  Subdomain/domain -> your choice   Service -> http://localhost:80${C_RESET:-}"
    echo -e "    ${C_YELLOW:-}That step is done entirely on Cloudflare's website, not here.${C_RESET:-}"

    return 0
}

cloudflare_status() {
    echo ""
    echo "== Cloudflare Tunnel Status =="
    if [[ -d /run/systemd/system ]] && command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet cloudflared 2>/dev/null; then
        _frosty_ok "Tunnel is running (systemd)"
    elif command -v pm2 >/dev/null 2>&1 && pm2 describe cloudflared 2>/dev/null | grep -q "online"; then
        _frosty_ok "Tunnel is running (pm2)"
    elif pgrep -f "cloudflared.*tunnel" >/dev/null 2>&1; then
        _frosty_ok "Tunnel is running"
    else
        _frosty_warn "Tunnel does not appear to be running"
    fi
}

cloudflare_remove() {
    echo ""
    echo -e "${C_RED}== Remove Cloudflare Tunnel ==${C_RESET}"
    read -rp "  Type REMOVE to confirm: " confirm
    if [[ "$confirm" != "REMOVE" ]]; then
        echo "Cancelled."
        return 1
    fi

    local cf_bin
    cf_bin="$(_frosty_cf_bin)"

    if [[ -d /run/systemd/system ]] && command -v systemctl >/dev/null 2>&1; then
        systemctl stop cloudflared >/dev/null 2>&1 || true
        systemctl disable cloudflared >/dev/null 2>&1 || true
        [[ -n "$cf_bin" ]] && "$cf_bin" service uninstall >/dev/null 2>&1 || true
    fi
    load_module "pm2.sh"
    if command -v pm2 >/dev/null 2>&1; then
        pm2 delete cloudflared >/dev/null 2>&1 || true
        pm2 save >/dev/null 2>&1 || true
    fi
    pkill -f "cloudflared.*tunnel" >/dev/null 2>&1 || true

    rm -f "$FROSTY_CF_MARKER" "$FROSTY_CF_PROTO_MARKER"
    _frosty_ok "Cloudflare tunnel removed from this server"
    echo -e "    ${C_YELLOW:-}Note: delete the tunnel itself in the Cloudflare dashboard too, if desired.${C_RESET:-}"
    return 0
}

cloudflare_configured() {
    [[ -f "$FROSTY_CF_MARKER" ]]
}

show_cloudflare_submenu() {
    clear
    print_banner
    echo -e "${C_FROST}${C_BOLD}╔══════════════════════════════════════════════╗${C_RESET}"
    echo -e "${C_FROST}${C_BOLD}║${C_RESET}      ${C_ICE}${C_BOLD}❄  C L O U D F L A R E  ❄${C_RESET}               ${C_FROST}${C_BOLD}║${C_RESET}"
    echo -e "${C_FROST}${C_BOLD}╠══════════════════════════════════════════════╣${C_RESET}"
    echo -e "${C_FROST}${C_BOLD}║${C_RESET}  ${C_CYAN}[1]${C_RESET} ${C_WHITE}Status${C_RESET}                                   ${C_FROST}${C_BOLD}║${C_RESET}"
    echo -e "${C_FROST}${C_BOLD}║${C_RESET}  ${C_PURPLE}[2]${C_RESET} ${C_WHITE}Reconnect with New Token${C_RESET}                 ${C_FROST}${C_BOLD}║${C_RESET}"
    echo -e "${C_FROST}${C_BOLD}║${C_RESET}  ${C_RED}[3]${C_RESET} ${C_WHITE}Remove Tunnel${C_RESET}                            ${C_FROST}${C_BOLD}║${C_RESET}"
    echo -e "${C_FROST}${C_BOLD}║${C_RESET}  ${C_BLUE}[4]${C_RESET} ${C_WHITE}Back to Main Menu${C_RESET}                        ${C_FROST}${C_BOLD}║${C_RESET}"
    echo -e "${C_FROST}${C_BOLD}╚══════════════════════════════════════════════╝${C_RESET}"
    echo ""
    read -rp "  Select an option [1-4]: " sub_choice

    case "$sub_choice" in
        1) cloudflare_status ;;
        2) connect_cloudflare_token ;;
        3) cloudflare_remove ;;
        4) return 0 ;;
        *) echo -e "${C_RED}Invalid option.${C_RESET}"; sleep 1 ;;
    esac

    echo ""
    read -rp "  Press Enter to continue..." _
}

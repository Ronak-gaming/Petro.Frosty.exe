#!/usr/bin/env bash
set -uo pipefail

# ════════════════════════════════════════════════════════════════════════
#  Frosty self-heal engine
#  frosty_try <logfile> <max-attempts> -- <command...>
#    Runs the command. If it fails, the output is matched against a table of KNOWN problems; a matching safe
#    fix is applied and the command is retried. Unknown errors are NOT guessed at: they stop immediately with a
#    clear diagnosis. Every fix is limited (each fix at most once per run, except waiting/retrying) and logged.
# ════════════════════════════════════════════════════════════════════════
FROSTY_HEAL_LOG="${FROSTY_HEAL_LOG:-/var/log/frosty/selfheal.log}"
FROSTY_HEAL_SLEEP_UNIT="${FROSTY_HEAL_SLEEP_UNIT:-5}"      # seconds multiplied by the attempt number
FROSTY_HEAL_LOCK_WAIT="${FROSTY_HEAL_LOCK_WAIT:-180}"      # max seconds to wait for another apt/dpkg to finish
FROSTY_APT_SOURCES_DIR="${FROSTY_APT_SOURCES_DIR:-/etc/apt/sources.list.d}"

_frosty_heal_note() {
    mkdir -p "$(dirname "$FROSTY_HEAL_LOG")" 2>/dev/null
    printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$FROSTY_HEAL_LOG" 2>/dev/null
}

_frosty_heal_say() {   # visible one-liner
    echo -e "${C_YELLOW:-}[⚙] Auto-fix: $*${C_RESET:-}"
    _frosty_heal_note "$*"
}

_frosty_apt_busy() { pgrep -x "apt|apt-get|aptitude|dpkg|unattended-upgr" >/dev/null 2>&1; }

# ── fixes (each returns 0 = "something was done, retrying makes sense", 1 = nothing to do) ──
_heal_wait_apt_lock() {
    local waited=0
    _frosty_apt_busy || return 1
    _frosty_heal_say "another package manager is running — waiting for it to finish (max ${FROSTY_HEAL_LOCK_WAIT}s)"
    while _frosty_apt_busy && (( waited < FROSTY_HEAL_LOCK_WAIT )); do
        sleep "${FROSTY_HEAL_POLL:-3}"; waited=$(( waited + ${FROSTY_HEAL_POLL:-3} ))
    done
    _frosty_apt_busy && return 1
    return 0
}
_heal_dpkg_configure()   { _frosty_heal_say "interrupted dpkg — running 'dpkg --configure -a'"; dpkg --configure -a >/dev/null 2>&1; return 0; }
_heal_fix_broken()       { _frosty_heal_say "broken dependencies — running 'apt-get install -f'"; DEBIAN_FRONTEND=noninteractive apt-get install -f -y >/dev/null 2>&1; return 0; }
_heal_stale_ppa() {
    local found=0 f
    for f in "$FROSTY_APT_SOURCES_DIR"/*ondrej*php*; do [[ -e "$f" ]] && found=1; done
    grep -ls "ppa.launchpadcontent.net/ondrej/php" "$FROSTY_APT_SOURCES_DIR"/* >/dev/null 2>&1 && found=1
    [[ $found -eq 1 ]] || return 1
    _frosty_heal_say "stale ondrej PHP PPA (no packages for this Ubuntu release) — removing it"
    rm -f "$FROSTY_APT_SOURCES_DIR"/*ondrej*php* 2>/dev/null
    grep -l "ppa.launchpadcontent.net/ondrej/php" "$FROSTY_APT_SOURCES_DIR"/* 2>/dev/null | xargs -r rm -f
    return 0
}
_heal_apt_lists() {
    _frosty_heal_say "corrupt/out-of-sync package lists — clearing the cache and refreshing"
    apt-get clean >/dev/null 2>&1; rm -rf /var/lib/apt/lists/* 2>/dev/null
    DEBIAN_FRONTEND=noninteractive apt-get update -y >/dev/null 2>&1
    return 0
}
_heal_apt_update_first() { _frosty_heal_say "package not found in the local index — refreshing the package lists"; DEBIAN_FRONTEND=noninteractive apt-get update -y >/dev/null 2>&1; return 0; }
_heal_disk_cleanup() {
    _frosty_heal_say "disk full — clearing apt caches and old logs, then retrying once"
    apt-get clean >/dev/null 2>&1
    command -v journalctl >/dev/null 2>&1 && journalctl --vacuum-size=100M >/dev/null 2>&1
    return 0
}
_heal_network_backoff() {   # $1 = attempt number
    local wait=$(( FROSTY_HEAL_SLEEP_UNIT * $1 ))
    _frosty_heal_say "network hiccup (DNS/timeout) — waiting ${wait}s, then retrying"
    sleep "$wait"; return 0
}

# Rule table:  name | extended-regex (case-insensitive) | fix function | repeatable?(1 = may run again)
FROSTY_HEAL_RULES=(
    "apt_lock|could not get lock|unable to acquire the dpkg frontend lock|is another process using it|_heal_wait_apt_lock|1"
    "dpkg_interrupted|dpkg was interrupted|dpkg --configure -a|sub-process /usr/bin/dpkg returned an error|_heal_dpkg_configure|0"
    "broken_deps|unmet dependencies|held broken packages|apt --fix-broken install|_heal_fix_broken|0"
    "stale_ppa|ppa.launchpadcontent.net/ondrej/php.*(does not have a release file|404)|does not have a release file.*ondrej|_heal_stale_ppa|0"
    "bad_lists|hash sum mismatch|file has unexpected size|mirror sync in progress|release file .* is not valid yet|_heal_apt_lists|0"
    "no_package|unable to locate package|_heal_apt_update_first|0"
    "disk_full|no space left on device|_heal_disk_cleanup|0"
    "network|temporary failure resolving|could not resolve|connection timed out|connection failed|network is unreachable|tls handshake timeout|curl: \\((6|7|28)\\)|failed to fetch.*(temporary|connection)|_heal_network_backoff|1"
)

declare -gA _FROSTY_HEAL_USED=()   # -g: this file is sourced from inside load_module (a function)

# Returns 0 if a fix was applied (caller should retry), 1 if nothing matched / nothing could be done.
_frosty_heal_apply() {
    local out="$1" attempt="$2" rule name fn repeat pattern
    local text; text="$(tail -n 200 "$out" 2>/dev/null)"
    for rule in "${FROSTY_HEAL_RULES[@]}"; do
        name="${rule%%|*}"
        repeat="${rule##*|}"
        local rest="${rule#*|}"; rest="${rest%|*}"          # pattern|fn
        fn="${rest##*|}"
        pattern="${rest%|*}"
        grep -qiE "$pattern" <<< "$text" || continue
        if [[ "$repeat" == "0" && -n "${_FROSTY_HEAL_USED[$name]:-}" ]]; then continue; fi
        _FROSTY_HEAL_USED[$name]=1
        if "$fn" "$attempt"; then return 0; fi
    done
    return 1
}

frosty_heal_diagnose() {   # $1 = log, $2 = exit code
    local log="$1" rc="$2" t
    t="$(tail -n 200 "$log" 2>/dev/null | tr 'A-Z' 'a-z')"
    echo -e "${C_RED:-}[✗] Failed (exit ${rc}) — see ${log}${C_RESET:-}"
    tail -n 6 "$log" 2>/dev/null | sed 's/^/      /'
    case "$t" in
        *"no space left on device"*) echo "    Cause: the disk is full. Free some space (df -h /), then run this step again." ;;
        *"temporary failure resolving"*|*"could not resolve"*) echo "    Cause: this server cannot resolve names (DNS). Check /etc/resolv.conf and the server's internet access." ;;
        *"could not get lock"*|*"another process"*) echo "    Cause: another apt/dpkg is still running. Wait for it (ps aux | grep -E 'apt|dpkg') and retry." ;;
        *"dpkg was interrupted"*|*"dpkg --configure -a"*) echo "    Cause: dpkg could not be repaired automatically. Run 'dpkg --configure -a' by hand and read which package fails." ;;
        *"unmet dependencies"*|*"held broken packages"*) echo "    Cause: conflicting/broken packages that 'apt-get install -f' could not resolve. Run 'apt-get install -f' by hand and read the output." ;;
        *"no_pubkey"*|*"signatures couldn't be verified"*) echo "    Cause: a repository signing key is missing/expired — remove or fix that repository in /etc/apt/sources.list.d/." ;;
        *"does not have a release file"*) echo "    Cause: a repository has no packages for this OS release — remove it from /etc/apt/sources.list.d/." ;;
        *) echo "    Cause unknown — the error above is all the installer knows. Self-heal log: ${FROSTY_HEAL_LOG}" ;;
    esac
}

# frosty_try <logfile> <max-attempts> -- <command...>
frosty_try() {
    local log="$1" max="$2"; shift 2
    [[ "${1:-}" == "--" ]] && shift
    local attempt=1 rc tmp
    _FROSTY_HEAL_USED=()
    : > "$log"
    while :; do
        tmp="$(mktemp /tmp/frosty_try_XXXXXX)"
        "$@" >"$tmp" 2>&1; rc=$?
        { echo "=== attempt ${attempt}: $* (exit ${rc})"; cat "$tmp"; } >> "$log"
        if [[ $rc -eq 0 ]]; then rm -f "$tmp"; (( attempt > 1 )) && _frosty_heal_note "SUCCESS after ${attempt} attempts: $*"; return 0; fi
        if (( attempt >= max )); then rm -f "$tmp"; break; fi
        if ! _frosty_heal_apply "$tmp" "$attempt"; then rm -f "$tmp"; break; fi
        rm -f "$tmp"
        attempt=$(( attempt + 1 ))
        echo -e "${C_YELLOW:-}    retrying (${attempt}/${max})...${C_RESET:-}"
    done
    _frosty_heal_note "GAVE UP after ${attempt} attempt(s): $* (exit ${rc})"
    frosty_heal_diagnose "$log" "$rc"
    return "$rc"
}

frosty_apt_update()  { frosty_try "${1:-/tmp/frosty_apt_update.log}" 4 -- env DEBIAN_FRONTEND=noninteractive apt-get update -y; }
frosty_apt_install() { local log="$1"; shift; frosty_try "$log" 4 -- env DEBIAN_FRONTEND=noninteractive apt-get install -y -o Dpkg::Options::=--force-confold "$@"; }

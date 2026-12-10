#!/usr/bin/env bash
# ❄ Frosty Blueprint Installer — Themes & Extensions
# Source: https://github.com/Ronak-gaming/Petro.Frosty.exe (lib/Theme-Blueprint,Extensions)
# Run:    sudo bash blueprint-installer.sh      (PANEL_DIR=/path to override panel folder)

set -uo pipefail
export LC_ALL=C.UTF-8 2>/dev/null || true

PANEL_DIR="${PANEL_DIR:-/var/www/pterodactyl}"
RAW="${FROSTY_RAW_BASE:-https://raw.githubusercontent.com/Ronak-gaming/Petro.Frosty.exe/main}/lib/Theme-Blueprint%2CExtensions"
W=62

# ── Frosty palette ──────────────────────────────────────────────
C_0=$'\e[0m'; C_B=$'\e[1m'; C_DIM=$'\e[38;5;244m'
C_F=$'\e[38;5;123m'; C_C=$'\e[38;5;51m'; C_BL=$'\e[38;5;33m'; C_W=$'\e[38;5;255m'
C_G=$'\e[38;5;46m';  C_Y=$'\e[38;5;220m'; C_R=$'\e[38;5;196m'
C_SEL=$'\e[48;5;24m'

# ── Package lists: "file-name|Display Name" ─────────────────────
THEMES=(
"BetterAdmin|BetterAdmin" "abysspurple|Abyss Purple" "amberabyss|Amber Abyss"
"bluetables|BlueTables" "catppuccindactyl|Catppuccindactyl" "crimsonabyss|Crimson Abyss"
"darkenate|Darkenate" "emeraldabyss|Emerald Abyss" "euphoriatheme|Euphoria Theme"
"kaelixprime|Kaelix Prime Theme" "lememtheme|lemem theme" "m3dactyl|M3Dactyl|mthreedactyl"
"nebula|Nebula" "nightadmin|Night" "recolor|Recolor" "refreshtheme|Refresh Theme"
"slate|Slate" "slice|Navy Seals Theme - Slice.wtf" "ultradarkadmin|UltraDark Admin"
"xlpaneltheme|Xlpanel theme"
)
EXTENSIONS=(
"activitypurges|ActivityPurges" "adminauditlogs|Admin Audit Logs" "autobackups|AutoBackups"
"blueannoucements|Blue Annoucements" "configeditor|Config Editor" "consolelogs|Console Logs"
"customcss|Custom CSS" "customserversort|Custom Server Sort"
"databaseimportexport|Database Import and Export" "eggchanger|Egg Changer"
"huxregister|HuxPlay.eu - Register" "laravellogs|Laravel Logs" "loader|Loader"
"lyrdyannounce|Announce" "mclogs|MC Logs" "mcp|MC Plugins (mcp)|mcplugins"
"mcplayer|Minecraft Player Manager v2.2" "mcplugins|MC Plugins" "mctools|McTools"
"minecraftmodmanager|Minecraft Mod Manager" "minecraftplayermanager|Minecraft Player Manager"
"minecraftpluginmanager|Minecraft Plugin Manager" "modrinthbrowser|Modrinth Browser"
"monacoeditor|Monaco Editor" "motdmaker|MOTD Maker"
"mysqlautobackup|Pterodactyl MySQL Backup Manager" "node|Node Usage Status"
"nopagination|No Pagination" "paneladdressoverride|PanelAddressOverride"
"playerlisting|Player Listing" "pstatistics|Practicetown Cloud Statistics|practicetown"
"pterodactylcpuburst|CPU Burst" "pterodactylpanelban|PanelBan" "pterodactylramburst|RAM Burst"
"pteromonaco|PteroMonaco" "pullfiles|Pull Files" "redirect|Redirect"
"resourcealerts|Resource Alerts" "resourcemanager|Resource Manager"
"sagaautosuspension|Auto Suspension" "sagaminecraftmodpackinstaller|SAGA Minecraft Modpack Installer"
"serverbackgrounds|Server Backgrounds" "servericonimporter|Server Icon Importer"
"serverid|ServerID" "serverimporter|Server Importer" "serverpropsmanager|Server Props Manager"
"serversplitter|Server Splitter" "shownodeids|Show Node IDs" "sidebar|Sidebar"
"simplefavicons|Simple Favicons" "simplefooters|Simple Footers" "snowflakes|Snowflakes"
"sociallogin|SocialLogin" "startupchanger|StartupChanger" "stats|Admin Overview"
"stellar|Stellar v3.3" "subdomainmanager|SubdomainManager" "subdomains|SubDomains"
"tawkto|TawkTo Live Chat" "translations|Translations" "trashbin|Trash Bin|sagatrashbin"
"urldownloader|URL Downloader" "vanillatweaks|VanillaTweaks" "versionchanger|Minecraft Version Changer"
"vminfo|VMInfo Live Analytics" "votifiertester|Votifier Tester"
)

# ── UI helpers ──────────────────────────────────────────────────
rep() { local s="" i; for ((i=0; i<$2; i++)); do s+="$1"; done; printf '%s' "$s"; }
vlen() { local s; s="$(sed $'s/\e\\[[0-9;]*m//g' <<<"$1")"; echo "${#s}"; }
box_row() { local t="$1" p=$(( W - $(vlen "$1") - 1 )); (( p<0 )) && p=0; printf '%s║%s %s%*s%s║%s\n' "$C_F" "$C_0" "$t" "$p" "" "$C_F" "$C_0"; }
box_top() { printf '%s╔%s╗%s\n' "$C_F" "$(rep ═ $W)" "$C_0"; }
box_mid() { printf '%s╠%s╣%s\n' "$C_F" "$(rep ═ $W)" "$C_0"; }
box_bot() { printf '%s╚%s╝%s\n' "$C_F" "$(rep ═ $W)" "$C_0"; }
rule()    { printf '%s%s%s\n' "$C_C" "$(rep ─ $((W+2)))" "$C_0"; }

header() {
  local panel_status blueprint_status
  [[ -f "$PANEL_DIR/artisan" ]] && panel_status="${C_G}found" || panel_status="${C_R}missing"
  [[ -n "$BP" ]] && blueprint_status="${C_G}found" || blueprint_status="${C_R}missing"

  printf '\e[H\e[J'
  local C_F="$C_C"
  box_top
  box_row " ${C_B}${C_W}❄  Petro.Frosty.exe  ·  Blueprint${C_0}"
  box_row " ${C_BL}Themes & Extensions Installer  v1.8${C_0}"
  box_bot
  printf ' %sUser%s %.14s  %sHost%s %.20s  %sTime%s %(%H:%M)T\n' \
    "$C_C" "$C_0" "${USER:-$EUID}" "$C_C" "$C_0" "${HOSTNAME:-unknown}" "$C_C" "$C_0" -1
  printf ' %sPanel%s %b%s  %sBlueprint%s %b%s\n' \
    "$C_C" "$C_0" "$panel_status" "$C_0" "$C_C" "$C_0" "$blueprint_status" "$C_0"
}

# Entry format: "file-stem|Display Name[|blueprint-id]"  (id defaults to file-stem)
ent_stem() { printf '%s' "${1%%|*}"; }
ent_name() { local r="${1#*|}"; printf '%s' "${r%%|*}"; }
ent_id()   { local r="${1#*|}"; if [[ "$r" == *"|"* ]]; then printf '%s' "${r#*|}"; else printf '%s' "${1%%|*}"; fi; }

# Installed = id present in Blueprint's registry. REG is reloaded on every redraw.
REG=""
load_reg() { REG="$(cat "$PANEL_DIR/.blueprint/extensions/blueprint/private/db/installed_extensions" 2>/dev/null || true)"; }
is_inst()  { [[ "$REG" == *"|$(ent_id "$1"),"* ]]; }

picker_cell() {
  local index="$1" name="$2" selected="$3" focused="$4" width="$5" inst="$6"
  local box="${C_DIM}[ ]" dot="${C_DIM}○" style="" pointer=" "
  (( selected )) && box="${C_Y}[x]"
  (( inst )) && dot="${C_G}●"
  if (( focused )); then
    style="$C_SEL"
    pointer="❯"
  fi
  printf '%s%s%s %s%3d %s %s %s%-*.*s %s' \
    "$style" "$C_W" "$pointer" "$C_G" "$((index + 1))" "$box" "$dot" "$C_W" \
    "$((width - 13))" "$((width - 13))" "$name" "$C_0"
}

KEY=""
readkey() {
  local k s=""
  IFS= read -rsn1 k || { KEY=QUIT; return; }
  case "$k" in
    $'\e')
      read -rsn2 -t 0.05 s || true
      case "$s" in
        '[A') KEY=UP ;;   '[B') KEY=DOWN ;;
        '[H') KEY=HOME ;; '[F') KEY=END ;;
        '[5') read -rsn1 -t 0.05 _ || true; KEY=PGUP ;;
        '[6') read -rsn1 -t 0.05 _ || true; KEY=PGDN ;;
        '')   KEY=ESC ;;  *) KEY=OTHER ;;
      esac ;;
    '') KEY=ENTER ;;
    ' ') KEY=SPACE ;;
    *) KEY="${k^^}" ;;
  esac
}

# Blueprint's Docker shortcut can target /app even when the CLI starts elsewhere.
blueprint_panel_ready() {
  local panel="$1"
  [[ -f "$panel/artisan" && -f "$panel/blueprint.sh" &&
     -s "$panel/scripts/libraries/parse_yaml.sh" &&
     -s "$panel/.blueprint/assets/Emblem/emblem.jpg" &&
     -f "$panel/.blueprint/extensions/blueprint/private/db/installed_extensions" ]] || {
    echo "Blueprint framework files are incomplete in $panel." >&2
    return 1
  }
  if [[ -f /.dockerenv ]] && grep -Fq 'FOLDER="/app"' "$panel/blueprint.sh" &&
      [[ ! /app -ef "$panel" ]]; then
    echo "Blueprint uses /app in Docker, but /app does not point to $panel." >&2
    return 1
  fi
}

# Killed installs leave a lockfile and a staged .blueprint file. Both block the next install.
# Clean them only when no Blueprint process is running.
clean_stale() {
  local panel="$1" id="$2" f
  pgrep -f 'blueprint\.sh|blueprint -(install|remove|rerun)' >/dev/null 2>&1 && return 0
  # Blueprint lock = plain file "$panel/.blueprint/lock" (no extension), per scripts/libraries/lock.sh.
  if [[ -f "$panel/.blueprint/lock" ]]; then
    rm -f -- "$panel/.blueprint/lock" && echo "Removed stale lock: $panel/.blueprint/lock"
  fi
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    echo "Removed stale lock: $f"
    rm -f -- "$f"
  done < <({
    find "$panel/.blueprint" -maxdepth 6 -type f \( -iname '*.lock' -o -iname '.lock' -o -iname '*lockfile*' -o -iname '*.lck' \) 2>/dev/null
    find "$panel" -maxdepth 3 \( -path '*/vendor' -o -path '*/node_modules' -o -path '*/storage' -o -path '*/.git' \) -prune -o -type f \
      \( -iname '*blueprint*lock*' -o -iname '.lock' -o -iname '*lockfile*' -o -iname '*.lck' \) -print 2>/dev/null
    find /tmp /var/tmp /run -maxdepth 2 -type f \( -iname '*blueprint*lock*' -o -iname '*blueprint*.lck' \) 2>/dev/null
  } | sort -u)
  if [[ -e "$panel/$id.blueprint" ]]; then
    mv -f -- "$panel/$id.blueprint" "/var/tmp/frosty-stale-$id.blueprint" &&
      echo "Moved stale $id.blueprint to /var/tmp/frosty-stale-$id.blueprint"
  fi
  return 0
}

# Safety snapshot of the files an extension can touch. Kept: newest 8.
SNAP=""
snapshot_panel() {
  local panel="$1" id="$2" p
  local -a paths=()
  for p in routes app resources/views resources/scripts config database/migrations .blueprint/extensions/blueprint/private/db; do
    [[ -e "$panel/$p" ]] && paths+=("$p")
  done
  SNAP="/var/tmp/frosty-snap-$id-$(date +%Y%m%d-%H%M%S).tar.gz"
  if ! tar -czf "$SNAP" -C "$panel" "${paths[@]}" 2>/dev/null; then
    rm -f -- "$SNAP"; SNAP=""; return 1
  fi
  echo "Safety snapshot: $SNAP"
  ls -t /var/tmp/frosty-snap-*.tar.gz 2>/dev/null | tail -n +9 | xargs -r rm -f
  return 0
}

# A bad route file takes the whole panel down (HTTP 500). Check it, restore routes if broken.
panel_syntax_ok() {
  local panel="$1" snap="$2" f bad=0
  command -v php >/dev/null 2>&1 || return 0
  for f in "$panel"/routes/*.php; do
    [[ -f "$f" ]] || continue
    if ! php -l "$f" >/dev/null 2>&1; then echo "PHP syntax error in $f"; bad=1; fi
  done
  (( bad )) || return 0
  if [[ -n "$snap" && -f "$snap" ]] && tar -xzf "$snap" -C "$panel" routes 2>/dev/null; then
    echo "Routes restored from snapshot. Panel kept alive. Run: blueprint -rerun-install"
  else
    echo "Could not restore routes. Snapshot: ${snap:-none}"
  fi
  ( cd "$panel" && php artisan optimize:clear >/dev/null 2>&1 )
  return 1
}

# Safe remove: lock cleanup, snapshot, timeout, registry verify, syntax check.
remove_blueprint_package() (
  local panel="$1" cli="$2" id="$3" log="$4" registry rc plain
  [[ "$id" =~ ^[a-zA-Z0-9_-]+$ && -n "$cli" ]] || return 1
  blueprint_panel_ready "$panel" || return 1
  registry="$panel/.blueprint/extensions/blueprint/private/db/installed_extensions"
  grep -Fq "|$id," "$registry" || { echo "$id is not installed."; return 1; }
  clean_stale "$panel" "$id"
  snapshot_panel "$panel" "$id" || { echo "Snapshot failed. Remove stopped."; return 1; }

  ( cd "$panel" && set +o pipefail && yes y 2>/dev/null | timeout -k 15 "${FROSTY_TIMEOUT:-300}" "$cli" -remove "$id" ) >>"$log" 2>&1
  rc=$?
  if (( rc == 124 || rc == 137 )); then
    echo "TIMEOUT after ${FROSTY_TIMEOUT:-300}s while removing $id."
    return 1
  fi
  plain="$(sed $'s/\e\\[[0-9;]*[[:alpha:]]//g' "$log")"
  if grep -Fq "|$id," "$registry" ||
      grep -Eqi 'fatal:|command not found|Command failed with exit code|(^|[[:space:]])ERROR in[[:space:]]' <<<"$plain"; then
    echo "Blueprint remove could not be verified for $id (exit $rc)."
    return 1
  fi
  panel_syntax_ok "$panel" "$SNAP" || return 1
  ( cd "$panel" && php artisan view:clear >/dev/null 2>&1; php artisan config:clear >/dev/null 2>&1 )
  return 0
)

remove_one() (
  local stem="$1" id="$2" log="/tmp/bpi_$1.log"
  : >"$log" || return 1
  { remove_blueprint_package "$PANEL_DIR" "$BP" "$id" "$log"; } >>"$log" 2>&1
)

# Use the same checked install for every package downloaded from the repo.
install_blueprint_package() (
  local panel="$1" cli="$2" archive="$3" id="$4" log="$5"
  local manifest archive_id target version staged registry plain
  [[ "$id" =~ ^[a-zA-Z0-9_-]+$ && -n "$cli" ]] || return 1
  blueprint_panel_ready "$panel" || return 1

  unzip -tq "$archive" || return 1
  manifest="$(unzip -p "$archive" conf.yml 2>/dev/null ||
    unzip -p "$archive" ./conf.yml 2>/dev/null)" || return 1
  archive_id="$(tr -d "\042\047" <<<"$manifest" | sed -nE 's/^[[:blank:]]+identifier:[[:blank:]]*([a-zA-Z0-9_.-]+)[[:space:]]*$/\1/p')"
  [[ "$archive_id" == "$id" ]] || { echo "Package identifier does not match $id."; return 1; }

  target="$(tr -d "\042\047" <<<"$manifest" | sed -nE 's/^[[:blank:]]+target:[[:blank:]]*([a-zA-Z0-9_.-]+)[[:space:]]*$/\1/p')"
  version="$(tr -d '\042\047' <"$panel/blueprint.sh" | sed -nE 's/^VERSION=([a-zA-Z0-9_.-]+).*$/\1/p')"
  if [[ -n "$target" && -n "$version" && "$target" != "$version" ]]; then
    echo "Package targets Blueprint $target. Installed script declares $version."
  fi

  if [[ "${6:-}" == theme ]]; then
    local backup
    backup="$(mktemp /var/tmp/frosty-theme-before.XXXXXXXX.tar.gz)" || return 1
    if ! tar -czf "$backup" --exclude=./vendor --exclude=./node_modules --exclude=./storage \
        -C "$panel" .; then
      echo "Theme backup failed. Install stopped."
      return 1
    fi
    echo "Panel file backup: $backup"
  fi

  clean_stale "$panel" "$id"
  snapshot_panel "$panel" "$id" || { echo "Snapshot failed. Install stopped."; return 1; }
  # Exclusive staging preserves archives already present in the panel directory.
  staged="$panel/$id.blueprint"
  if ! (set -o noclobber; : > "$staged"); then
    echo "Package file already exists: $staged."
    return 1
  fi
  trap 'rm -f -- "$staged"' EXIT
  cp -- "$archive" "$staged" || return 1

  # Ignore yes receiving SIGPIPE. Preserve Blueprint's exit status.
  # timeout kills whole process group, so a stuck build cannot hang forever.
  # timeout kills whole process group, so a stuck install cannot hang forever.
  ( cd "$panel" && set +o pipefail && yes y 2>/dev/null | timeout -k 15 "${FROSTY_TIMEOUT:-300}" "$cli" -install "$id" ) >>"$log" 2>&1
  local rc=$?
  if (( rc == 124 || rc == 137 )); then
    echo "TIMEOUT after ${FROSTY_TIMEOUT:-300}s while installing $id. Likely low RAM during frontend build."
    return 1
  fi
  (( rc == 0 )) || return 1
  registry="$panel/.blueprint/extensions/blueprint/private/db/installed_extensions"
  plain="$(sed $'s/\e\\[[0-9;]*[[:alpha:]]//g' "$log")"
  if ! grep -Fq "|$id," "$registry" ||
      ! grep -Fqi "$id has been installed." <<<"$plain" ||
      grep -Eqi 'fatal:|command not found|compiled with [1-9][0-9]* errors?|Command failed with exit code|(^|[[:space:]])ERROR in[[:space:]]' <<<"$plain"; then
    echo "Blueprint install or frontend build could not be verified for $id."
    return 1
  fi
  panel_syntax_ok "$panel" "$SNAP" || return 1
)

# Every package (themes in Blueprint/, extensions in Extensions/) downloads from GitHub.
# Install logs are retained for both Blueprint output and verification failures.
install_one() (
  local folder="$1" stem="$2" archive id kind=extension log="/tmp/bpi_$2.log"
  : >"$log" || return 1
  {
    archive="$(mktemp /tmp/bpi_XXXXXX)" || exit 1
    trap 'rm -f -- "$archive"' EXIT
    echo "Download: $RAW/$folder/$stem.blueprint"
    curl -fsSL --retry 3 --retry-delay 2 -o "$archive" "$RAW/$folder/$stem.blueprint" || {
      echo "Download failed: $RAW/$folder/$stem.blueprint"; exit 1; }
    id="$(unzip -p "$archive" conf.yml 2>/dev/null || unzip -p "$archive" ./conf.yml 2>/dev/null)" || {
      echo "Not a valid .blueprint archive: $stem"; exit 1; }
    id="$(tr -d "\042\047" <<<"$id" | sed -nE 's/^[[:blank:]]+identifier:[[:blank:]]*([a-zA-Z0-9_.-]+)[[:space:]]*$/\1/p')"
    [[ -n "$id" ]] || { echo "No identifier in conf.yml for $stem"; exit 1; }
    [[ "$folder" == Blueprint ]] && kind=theme
    install_blueprint_package "$PANEL_DIR" "$BP" "$archive" "$id" "$log" "$kind"
  } >>"$log" 2>&1
)

bar() { # bar <done> <total>
  local d=$1 t=$2 w=24 f; f=$(( d * w / t ))
  printf '%s%s%s%s' "$C_C" "$(rep █ $f)" "$C_DIM" "$(rep ░ $((w-f)))"; printf '%s' "$C_0"
}

# run_batch <folder> <arrname> <install|remove> <idx...>
run_batch() {
  local folder="$1" arrname="$2" action="$3"; shift 3
  local -n A="$arrname"
  local total=$# count=0 okc=0 failc=0 idx entry stem name pid rc fi=0 start=$SECONDS
  local -a fails=() frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
  header; echo
  local verb="Installing" done_word="installed"
  [[ "$action" == remove ]] && { verb="Removing"; done_word="removed"; }
  printf '  %s%s%s %d item(s)%s\n' "$C_B" "$C_F" "$verb" "$total" "$C_0"
  printf '  %sFull log: tail -f /tmp/bpi_<name>.log%s\n\n' "$C_DIM" "$C_0"
  for idx in "$@"; do
    entry="${A[idx]}"; stem="$(ent_stem "$entry")"; name="$(ent_name "$entry")"
    if [[ "$action" == remove ]]; then
      remove_one "$stem" "$(ent_id "$entry")" >/dev/null 2>&1 &
    else
      install_one "$folder" "$stem" >/dev/null 2>&1 &
    fi
    pid=$!
    local t0=$SECONDS tick=0 live="" cw
    cw="$(tput cols 2>/dev/null || echo 80)"; (( cw < 40 )) && cw=40
    while kill -0 "$pid" 2>/dev/null; do
      if (( tick % 5 == 0 )); then
        live="$(tail -c 600 "/tmp/bpi_$stem.log" 2>/dev/null | tr '\r' '\n' | sed $'s/\e\\[[0-9;?]*[[:alpha:]]//g' | grep -v '^[[:space:]]*$' | tail -n1)"
      fi
      # line 1: spinner + bar. line 2: full live log line (cut only at terminal edge, never wraps).
      printf '\r\e[K  %s%s%s %s %d/%d  %s%.22s %s%ds%s\n\e[K  %s%.*s%s\e[A' \
        "$C_C" "${frames[fi]}" "$C_0" "$(bar $count $total)" "$count" "$total" "$C_W" "$name" "$C_DIM" "$((SECONDS-t0))" "$C_0" \
        "$C_Y" "$((cw-4))" "$live" "$C_0"
      fi=$(( (fi+1) % 10 )); tick=$((tick+1)); sleep 0.1
    done
    printf '\r\e[K\n\e[K\e[A\r'
    wait "$pid"; rc=$?
    count=$((count+1))
    printf '\r\e[K'
    if (( rc == 0 )); then okc=$((okc+1)); printf '  %s✔%s %s\n' "$C_G" "$C_0" "$name"
    else failc=$((failc+1)); fails+=("$name|/tmp/bpi_$stem.log"); printf '  %s✘%s %s  %s(see /tmp/bpi_%s.log)%s\n' "$C_R" "$C_0" "$name" "$C_DIM" "$stem" "$C_0"; fi
  done
  printf '\r\e[K  %s %d/%d\n' "$(bar $total $total)" "$total" "$total"
  echo
  box_top
  box_row "  ${C_B}${C_G}✔ ${okc} ${done_word}${C_0}    ${C_B}${C_R}✘ ${failc} failed${C_0}    ${C_DIM}$((SECONDS-start))s${C_0}"
  local f
  for f in "${fails[@]+"${fails[@]}"}"; do
    box_row "  ${C_R}✘${C_0} ${f%%|*}"
    box_row "    ${C_DIM}$(tail -n 1 "${f#*|}" 2>/dev/null | cut -c1-50)${C_0}"
  done
  box_bot
  printf '\n  %sPress any key to continue...%s' "$C_DIM" "$C_0"
  readkey
}

# ── Multi-select picker ─────────────────────────────────────────
pick_menu() {
  local title="$1" folder="$2" arrname="$3"
  local -n arr="$arrname"
  local n=${#arr[@]} cur=0 top=0 win i s cnt msg="" input tok a b yn
  local cols cell_width columns rows W avail focused_name ic
  local -a sel=() picked=()
  for ((i=0; i<n; i++)); do sel[i]=0; done
  while true; do
    cols="$(tput cols 2>/dev/null || echo 80)"
    rows="$(tput lines 2>/dev/null || echo 24)"
    (( cols < 20 )) && cols=20
    W=$(( cols > 78 ? 76 : cols - 2 ))
    avail=$(( cols - 2 ))
    columns=1
    (( avail >= 66 )) && columns=2
    (( avail >= 100 )) && columns=3
    (( avail >= 140 )) && columns=4
    cell_width=$(( (avail + 2) / columns ))
    win=$(( (rows > 15 ? rows - 14 : 1) * columns ))
    top=$(( top / columns * columns ))
    (( cur < top )) && top=$(( cur / columns * columns ))
    (( cur >= top+win )) && top=$(( (cur / columns + 1) * columns - win ))
    cnt=0; for s in "${sel[@]}"; do cnt=$(( cnt + s )); done

    load_reg
    ic=0; for ((i=0; i<n; i++)); do is_inst "${arr[i]}" && ic=$((ic+1)); done
    printf '\e[?25l'
    header
    rule
    printf ' %s%s%s%s  %s%d/%d selected%s\n' "$C_B" "$C_W" "$title" "$C_0" "$C_DIM" "$cnt" "$n" "$C_0"
    (( top > 0 )) && printf ' %s▲ more%s\n' "$C_DIM" "$C_0" || printf '\n'
    for ((i=top; i<n && i<top+win; i++)); do
      picker_cell "$i" "$(ent_name "${arr[i]}")" "${sel[i]}" "$(( i == cur ))" "$cell_width" "$(is_inst "${arr[i]}" && echo 1 || echo 0)"
      if (( (i - top + 1) % columns == 0 || i == n - 1 )); then
        printf '\n'
      fi
    done
    (( top+win < n )) && printf ' %s▼ more%s\n' "$C_DIM" "$C_0" || printf '\n'
    rule
    focused_name="$(ent_name "${arr[cur]}")"
    if (( ${#focused_name} > cell_width - 13 )); then
      printf '  %s❯ %s%s\n' "$C_W" "$focused_name" "$C_0"
    fi
    printf '  %s↑↓%s move  %sSpace%s select  %sA%s all  %sN%s none  %s0-9%s type numbers (3,7,1 or 2-9)\n' "$C_C" "$C_DIM" "$C_C" "$C_DIM" "$C_C" "$C_DIM" "$C_C" "$C_DIM" "$C_C" "$C_DIM"
    printf '  %sEnter%s install  %sX%s remove (safe)  %sB%s back\n' "$C_C" "$C_DIM" "$C_C" "$C_DIM" "$C_C" "$C_DIM"
    printf '  %s●%s installed (%d)  %s○%s not installed  %s[x]%s selected\n' "$C_G" "$C_DIM" "$ic" "$C_DIM" "$C_DIM" "$C_Y" "$C_DIM"
    printf '%s' "$C_0"
    [[ -n "$msg" ]] && printf '\n  %s%s%s' "$C_Y" "$msg" "$C_0"; msg=""

    readkey
    case "$KEY" in
      UP|K)   if (( cur > 0 )); then cur=$((cur-1)); else cur=$((n-1)); fi ;;
      DOWN|J) if (( cur < n-1 )); then cur=$((cur+1)); else cur=0; fi ;;
      PGUP)   cur=$(( cur-win < 0 ? 0 : cur-win )) ;;
      PGDN)   cur=$(( cur+win > n-1 ? n-1 : cur+win )) ;;
      HOME)   cur=0 ;;
      END)    cur=$((n-1)) ;;
      SPACE)  sel[cur]=$(( 1 - sel[cur] )); (( cur < n-1 )) && cur=$((cur+1)) ;;
      A)      if (( cnt == n )); then for ((i=0; i<n; i++)); do sel[i]=0; done
              else for ((i=0; i<n; i++)); do sel[i]=1; done; fi ;;
      N)      for ((i=0; i<n; i++)); do sel[i]=0; done ;;
      T|[0-9]) printf '\e[?25h\n\n  %sNumbers (e.g. 3,7,1 or 2 3 4 or 5-8, A = all):%s ' "$C_Y" "$C_0"
              if [[ "$KEY" == [0-9] ]]; then read -e -i "$KEY" -r input || input=""
              else read -r input || input=""; fi
              input="${input^^}"
              if [[ "$input" == "A" ]]; then for ((i=0; i<n; i++)); do sel[i]=1; done
              else
                for tok in ${input//,/ }; do
                  if [[ "$tok" =~ ^([0-9]+)-([0-9]+)$ ]]; then
                    a=${BASH_REMATCH[1]}; b=${BASH_REMATCH[2]}
                    for ((i=a; i<=b; i++)); do (( i>=1 && i<=n )) && sel[i-1]=1; done
                  elif [[ "$tok" =~ ^[0-9]+$ ]] && (( tok>=1 && tok<=n )); then sel[tok-1]=1
                  else msg="Ignored: $tok"; fi
                done
              fi ;;
      X)      picked=(); a=0
              for ((i=0; i<n; i++)); do
                (( sel[i] )) || continue
                if is_inst "${arr[i]}"; then picked+=("$i"); else a=$((a+1)); fi
              done
              if (( ${#picked[@]} == 0 )); then msg="Select installed items (green ●) first, then press X."; continue; fi
              if [[ -z "$BP" ]]; then msg="Blueprint is not installed."; continue; fi
              printf '\e[?25h\n\n  %sREMOVE %d item(s)?%s %sSnapshot is taken first. Type yes:%s ' "$C_R" "${#picked[@]}" "$C_0" "$C_DIM" "$C_0"
              read -r yn || yn=""
              if [[ "${yn,,}" == yes ]]; then
                run_batch "$folder" "$arrname" remove "${picked[@]}"
                for ((i=0; i<n; i++)); do sel[i]=0; done
              else msg="Remove cancelled."; fi ;;
      B|Q|ESC|QUIT) return ;;
      ENTER)
        picked=(); for ((i=0; i<n; i++)); do (( sel[i] )) && picked+=("$i"); done
        if (( ${#picked[@]} == 0 )); then msg="Nothing selected — press Space on an item first."; continue; fi
        if [[ -z "$BP" ]]; then msg="Blueprint is not installed. Install Blueprint first."; continue; fi
        if [[ ! -f "$PANEL_DIR/artisan" ]]; then msg="Panel not found at $PANEL_DIR"; continue; fi
        if [[ "$folder" == Blueprint ]] && (( ${#picked[@]} > 1 )); then
          msg="Select one theme per install. Themes can overwrite each other."
          continue
        fi
        printf '\n\n  %sInstall %d item(s)?%s' "$C_W" "${#picked[@]}" "$C_0"
        printf '  %s[Y/n]%s ' "$C_DIM" "$C_0"
        readkey; yn="$KEY"
        if [[ "$yn" == "ENTER" || "$yn" == "Y" ]]; then
          run_batch "$folder" "$arrname" install "${picked[@]}"
          for ((i=0; i<n; i++)); do sel[i]=0; done
        fi ;;
    esac
  done
}

# ── Main menu ───────────────────────────────────────────────────
main_menu() {
  local -a items=("Blueprint Themes|${#THEMES[@]} available" "Extensions|${#EXTENSIONS[@]} available" "Exit|")
  local cur=0 i label hint
  while true; do
    header
    printf '\e[?25l\n'
    for i in "${!items[@]}"; do
      label="${items[i]%%|*}"; hint="${items[i]#*|}"
      if (( i == cur )); then
        printf '%s%s  ❯ %d  %-22s %s\e[K%s\n' "$C_SEL" "$C_W" $((i+1)) "$label" "$hint" "$C_0"
      else
        printf '    %s%d%s  %-22s %s%s%s\n' "$C_C" $((i+1)) "$C_0" "$label" "$C_DIM" "$hint" "$C_0"
      fi
    done
    printf '\n  %s↑↓%s move   %sEnter%s open   %s1-3%s jump   %sQ%s quit%s\n' "$C_C" "$C_DIM" "$C_C" "$C_DIM" "$C_C" "$C_DIM" "$C_C" "$C_DIM" "$C_0"
    readkey
    case "$KEY" in
      UP|K)   if (( cur > 0 )); then cur=$((cur-1)); else cur=2; fi ;;
      DOWN|J) if (( cur < 2 )); then cur=$((cur+1)); else cur=0; fi ;;
      1) cur=0; pick_menu "Blueprint Themes" "Blueprint" THEMES ;;
      2) cur=1; pick_menu "Extensions" "Extensions" EXTENSIONS ;;
      3|Q|QUIT|ESC) break ;;
      ENTER)
        case $cur in
          0) pick_menu "Blueprint Themes" "Blueprint" THEMES ;;
          1) pick_menu "Extensions" "Extensions" EXTENSIONS ;;
          2) break ;;
        esac ;;
    esac
  done
  printf '\e[?25h\e[H\e[J%s❄  Bye.%s\n' "$C_F" "$C_0"
}

run_blueprint_installer() (
  [[ $EUID -eq 0 ]] || { echo "${C_R}✘${C_0} Run as root: sudo bash $0"; exit 1; }
  [[ -t 0 && -t 1 ]] || { echo "${C_R}✘${C_0} Run this in a real terminal."; exit 1; }
  for t in curl unzip; do
    command -v "$t" >/dev/null 2>&1 || { echo "${C_R}✘${C_0} Missing '$t' — apt install -y $t"; exit 1; }
  done
  trap 'printf "\e[?25h"; stty echo 2>/dev/null' EXIT
  trap 'exit 130' INT TERM

  BP="$(command -v blueprint || true)"
  [[ -z "$BP" && -x /usr/local/bin/blueprint ]] && BP=/usr/local/bin/blueprint
  case "${1:-menu}" in
    themes) pick_menu "Blueprint Themes" "Blueprint" THEMES ;;
    extensions) pick_menu "Extensions" "Extensions" EXTENSIONS ;;
    menu) main_menu ;;
    *) printf 'Usage: bash %s [themes|extensions]\n' "${BASH_SOURCE[0]}" >&2; return 2 ;;
  esac
)

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  run_blueprint_installer "$@"
fi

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
"kaelixprime|Kaelix Prime Theme" "lememtheme|lemem theme" "m3dactyl|M3Dactyl"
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
"lyrdyannounce|Announce" "mclogs|MC Logs" "mcp|MC Plugins (mcp)"
"mcplayer|Minecraft Player Manager v2.2" "mcplugins|MC Plugins" "mctools|McTools"
"minecraftmodmanager|Minecraft Mod Manager" "minecraftplayermanager|Minecraft Player Manager"
"minecraftpluginmanager|Minecraft Plugin Manager" "modrinthbrowser|Modrinth Browser"
"monacoeditor|Monaco Editor" "motdmaker|MOTD Maker"
"mysqlautobackup|Pterodactyl MySQL Backup Manager" "node|Node Usage Status"
"nopagination|No Pagination" "paneladdressoverride|PanelAddressOverride"
"playerlisting|Player Listing" "pstatistics|Practicetown Cloud Statistics"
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
"tawkto|TawkTo Live Chat" "translations|Translations" "trashbin|Trash Bin"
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
rule()    { printf '%s%s%s\n' "$C_DIM" "$(rep ─ $((W+2)))" "$C_0"; }

header() {
  printf '\e[H\e[J'
  box_top
  box_row ""
  box_row "  ${C_B}\e[38;5;81m❄  ╔╗ ╦  ╦ ╦╔═╗╔═╗╦═╗╦╔╗╔╔╦╗${C_0}"
  box_row "     ${C_B}${C_C}╠╩╗║  ║ ║║╣ ╠═╝╠╦╝║║║║ ║ ${C_0}"
  box_row "     ${C_B}\e[38;5;45m╚═╝╩═╝╚═╝╚═╝╩  ╩╚═╩╝╚╝ ╩ ${C_0}"
  box_row ""
  box_row "  ${C_W}Themes & Extensions Installer${C_0}  ${C_DIM}· Petro.Frosty.exe${C_0}"
  box_mid
  local ps bs
  [[ -f "$PANEL_DIR/artisan" ]] && ps="${C_G}✔${C_0}" || ps="${C_R}✘ not found${C_0}"
  [[ -n "$BP" ]] && bs="${C_G}✔ found${C_0}" || bs="${C_R}✘ not installed${C_0}"
  box_row "  ${C_DIM}Panel${C_0}      ${C_W}${PANEL_DIR}${C_0} ${ps}"
  box_row "  ${C_DIM}Blueprint${C_0}  ${bs}"
  box_bot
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

# ── Install engine (silent; the UI shows progress) ──────────────
# install_one <folder> <stem>   -> rc 0 ok. Details go to /tmp/bpi_<stem>.log
install_one() {
  local folder="$1" stem="$2" tmp conf id log="/tmp/bpi_$2.log"
  : >"$log"
  tmp="$(mktemp /tmp/bpi_XXXXXX)"
  if ! curl -fsSL --retry 2 -o "$tmp" "$RAW/$folder/$stem.blueprint" 2>>"$log"; then
    echo "Download failed: $stem.blueprint" >>"$log"; rm -f "$tmp"; return 1
  fi
  if ! unzip -tq "$tmp" >/dev/null 2>&1; then
    echo "Bad .blueprint file (not a valid zip)" >>"$log"; rm -f "$tmp"; return 1
  fi
  conf="$(unzip -p "$tmp" conf.yml 2>/dev/null || unzip -p "$tmp" ./conf.yml 2>/dev/null || true)"
  id="$(grep -m1 -E '^[[:space:]]+identifier:' <<<"$conf" | tr -d '\r' | sed "s/.*identifier:[[:space:]]*//; s/[\"']//g")"
  [[ -n "$id" ]] || id="$stem"
  if [[ ! "$id" =~ ^[a-zA-Z0-9_-]+$ ]]; then
    echo "Invalid Blueprint package identifier" >>"$log"; rm -f "$tmp"; return 1
  fi
  cp -f "$tmp" "$PANEL_DIR/$id.blueprint"
  chown www-data:www-data "$PANEL_DIR/$id.blueprint" 2>/dev/null
  ( cd "$PANEL_DIR" && set +o pipefail && yes y 2>/dev/null | "$BP" -install "$id" ) >>"$log" 2>&1
  local rc=$?
  rm -f "$PANEL_DIR/$id.blueprint" "$tmp"
  grep -qiE "SUCCESS:.*installed" "$log" && rc=0
  return $rc
}

# Blueprint can leave the panel in maintenance mode (HTTP 503). Always bring it back.
panel_fix() {
  local v php_bin="php"
  for v in 8.4 8.3 8.2 8.1; do command -v "php$v" >/dev/null 2>&1 && { php_bin="php$v"; break; }; done
  rm -f "$PANEL_DIR/storage/framework/down"
  ( cd "$PANEL_DIR" && "$php_bin" artisan up && "$php_bin" artisan optimize:clear ) >/dev/null 2>&1
  chown -R www-data:www-data "$PANEL_DIR" 2>/dev/null
}

bar() { # bar <done> <total>
  local d=$1 t=$2 w=24 f; f=$(( d * w / t ))
  printf '%s%s%s%s' "$C_C" "$(rep █ $f)" "$C_DIM" "$(rep ░ $((w-f)))"; printf '%s' "$C_0"
}

# run_batch <folder> <arrname> <idx...>
run_batch() {
  local folder="$1" arrname="$2"; shift 2
  local -n A="$arrname"
  local total=$# count=0 okc=0 failc=0 idx entry stem name pid rc fi=0 start=$SECONDS
  local -a fails=() frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
  header; echo
  printf '  %s%sInstalling %d item(s)%s\n\n' "$C_B" "$C_F" "$total" "$C_0"
  for idx in "$@"; do
    entry="${A[idx]}"; stem="${entry%%|*}"; name="${entry#*|}"
    install_one "$folder" "$stem" >/dev/null 2>&1 &
    pid=$!
    while kill -0 "$pid" 2>/dev/null; do
      printf '\r\e[K  %s%s%s %s %d/%d  %s%s%s' "$C_C" "${frames[fi]}" "$C_0" "$(bar $count $total)" "$count" "$total" "$C_W" "$name" "$C_0"
      fi=$(( (fi+1) % 10 )); sleep 0.1
    done
    wait "$pid"; rc=$?
    count=$((count+1))
    printf '\r\e[K'
    if (( rc == 0 )); then okc=$((okc+1)); printf '  %s✔%s %s\n' "$C_G" "$C_0" "$name"
    else failc=$((failc+1)); fails+=("$name|/tmp/bpi_$stem.log"); printf '  %s✘%s %s  %s(see /tmp/bpi_%s.log)%s\n' "$C_R" "$C_0" "$name" "$C_DIM" "$stem" "$C_0"; fi
  done
  printf '\r\e[K  %s %d/%d\n' "$(bar $total $total)" "$total" "$total"
  printf '  %s⚙  Restoring panel (maintenance off, cache clear)...%s' "$C_DIM" "$C_0"
  panel_fix
  printf '\r\e[K'
  echo
  box_top
  box_row "  ${C_B}${C_G}✔ ${okc} installed${C_0}    ${C_B}${C_R}✘ ${failc} failed${C_0}    ${C_DIM}$((SECONDS-start))s${C_0}"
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
  local -a sel=() picked=()
  for ((i=0; i<n; i++)); do sel[i]=0; done
  win=$(( $(tput lines 2>/dev/null || echo 24) - 11 )); (( win<5 )) && win=5; (( win>n )) && win=$n

  while true; do
    (( cur < top )) && top=$cur
    (( cur >= top+win )) && top=$(( cur-win+1 ))
    cnt=0; for s in "${sel[@]}"; do cnt=$(( cnt + s )); done
    printf '\e[?25l\e[H\e[J'
    printf '%s%s ❄  %s%s   %sSelected %s%d%s/%d%s\n' "$C_B" "$C_F" "$title" "$C_0" "$C_DIM" "$C_Y" "$cnt" "$C_DIM" "$n" "$C_0"
    rule
    (( top > 0 )) && printf '  %s▲ more%s\n' "$C_DIM" "$C_0" || echo
    for ((i=top; i<top+win; i++)); do
      local box mark name="${arr[i]#*|}"
      (( sel[i] )) && box="${C_G}[✔]${C_0}" || box="${C_DIM}[ ]${C_0}"
      if (( i == cur )); then
        printf '%s%s  ❯ %s %s%3d)  %s\e[K%s\n' "$C_SEL" "$C_W" "$box" "$C_SEL$C_W" $((i+1)) "$name" "$C_0"
      else
        printf '    %s %s%3d)%s  %s\n' "$box" "$C_DIM" $((i+1)) "$C_0" "$name"
      fi
    done
    (( top+win < n )) && printf '  %s▼ more%s\n' "$C_DIM" "$C_0" || echo
    rule
    printf '  %s↑↓%s move  %sSpace%s select  %sA%s all  %sN%s none  %sT%s type numbers\n' "$C_C" "$C_DIM" "$C_C" "$C_DIM" "$C_C" "$C_DIM" "$C_C" "$C_DIM" "$C_C" "$C_DIM"
    printf '  %sEnter%s install  %sB%s back\n' "$C_C" "$C_DIM" "$C_C" "$C_DIM"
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
      T)      printf '\e[?25h\n\n  %sNumbers (e.g. 1 3 5-8, or A for all):%s ' "$C_Y" "$C_0"
              read -r input || input=""; input="${input^^}"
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
      B|Q|ESC|QUIT) return ;;
      ENTER)
        picked=(); for ((i=0; i<n; i++)); do (( sel[i] )) && picked+=("$i"); done
        if (( ${#picked[@]} == 0 )); then msg="Nothing selected — press Space on an item first."; continue; fi
        if [[ -z "$BP" ]]; then msg="Blueprint is not installed. Install Blueprint first."; continue; fi
        if [[ ! -f "$PANEL_DIR/artisan" ]]; then msg="Panel not found at $PANEL_DIR"; continue; fi
        printf '\n\n  %sInstall %d item(s)?%s' "$C_W" "${#picked[@]}" "$C_0"
        [[ "$folder" == "Blueprint" && ${#picked[@]} -gt 1 ]] && printf '\n  %s! Several themes overwrite each other. Last one stays active.%s' "$C_Y" "$C_0"
        printf '  %s[Y/n]%s ' "$C_DIM" "$C_0"
        readkey; yn="$KEY"
        if [[ "$yn" == "ENTER" || "$yn" == "Y" ]]; then
          run_batch "$folder" "$arrname" "${picked[@]}"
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

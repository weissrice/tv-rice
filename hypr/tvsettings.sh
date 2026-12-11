#!/usr/bin/env bash
# Settings for the TV rice (SUPER+S).
#   Categories open and close (Enter or click on the title).
#   ↑/↓ or the mouse wheel move, ←/→ change a value, Enter edits or opens,
#   a applies, q / Esc closes (and applies anything changed).
. "$(dirname "$(readlink -f "$0")")/lib.sh"
. "$DIR/lib-ui.sh"
export LC_ALL=
RT="${XDG_RUNTIME_DIR:-/tmp}"

# ------------------------------------------------------------------ settings in memory
# Read once; every change is written to settings.conf straight away. Drawing never
# touches the disk, which is what keeps fast scrolling smooth.
declare -A CFG=()
while IFS='=' read -r k v; do [[ $k =~ ^[a-z_]+$ ]] && CFG[$k]=$v; done < "$SETTINGS" 2>/dev/null
cget() { local v=${CFG[$1]-}; [ -n "$v" ] || v=${DEF[$1]-}; printf '%s' "$v"; }
cset() { CFG[$1]=$2; put "$1" "$2"; }

# ------------------------------------------------------------------ items
# type|key|label|extra    (types: cat num tog pick text act info)
ITEMS=(
    "cat|appearance|Appearance|"
    "act|preset|Size preset|"
    "num|panel_cols|Panel width (columns)|20,60"
    "num|panel_font|Panel font size|6,20"
    "num|gaps_out|Window gap|0,40"
    "num|border_size|Border size|0,9"
    "num|rounding|Corner rounding|0,30"
    "act|colors|Color preset|"
    "text|accent|Accent color|^[0-9a-fA-F]{6}$::6 hex digits, e.g. f26b3a"
    "text|frame|Frame color|^[0-9a-fA-F]{6}$::6 hex digits, e.g. 8a5a44"
    "act|wallpick|Choose wallpaper… (SUPER+W)|"
    "text|wallpaper|Wallpaper|.*::path to an image (Tab completes), blank for none"
    "pick|wall_fit|Wallpaper fit|fit,fill,screen"
    "tog|wall_colors|Colors from wallpaper|"
    "tog|app_theme|Theme apps too (GTK, Qt, KDE)|"
    "act|apprestore|Put back app colors now|"
    "act|wpaccent|Accent from wallpaper|"
    "tog|theme_terms|Matching colors in terminals|"
    "cat|screen|Screen|"
    "pick|mode|Display mode|"
    "pick|scale|Display scale|1,1.25,1.5,2,auto"
    "tog|oled|OLED look|"
    "tog|crt|CRT look|"
    "pick|night|Night light (K)|off,5500,4500,3500"
    "cat|effects|TV effects|"
    "tog|static|Channel-change static|"
    "tog|lockanim|TV off / on animation|"
    "pick|nosignal|Empty channel|auto,off,logo,bars"
    "tog|eq|Equalizer (cava)|"
    "cat|osd|On-screen display|"
    "tog|osd|Channel number|"
    "pick|osd_size|Channel number size|small,medium,large"
    "pick|osd_pos|Channel number position|top-right,top-left,bottom-right,bottom-left"
    "tog|vol_osd|Volume / brightness bar|"
    "tog|osd_flip|Flip overlays (if upside down)|"
    "act|names|Channel names|"
    "cat|panel|Panel|"
    "tog|panel_hidden|Hide the side panel (SUPER+P)|"
    "tog|show_net|Network row|"
    "tog|show_pwr|Power profile row|"
    "tog|show_msg|Notifications row|"
    "tog|show_bt|Bluetooth row|"
    "tog|show_upd|System updates row|"
    "tog|show_pinned|Pinned apps|"
    "text|pinned|Pinned apps list|^[A-Za-z0-9._;-]*$::app ids (the .desktop names) separated by ; e.g. firefox;kitty;steam. Blank = default"
    "pick|sleep_action|Sleep timer does|lock,suspend"
    "cat|updates|Updates|"
    "info|u_cur|Installed|"
    "info|u_latest|Latest on GitHub|"
    "act|u_check|Check for updates|"
    "act|u_install|Install update|"
    "act|u_rollback|Roll back to previous version|"
    "text|repo|GitHub repo|^([A-Za-z0-9._-]+/[A-Za-z0-9._-]+)?$::owner/name, blank to clear"
    "tog|auto_check|Check at login|"
    "cat|system|Help|"
    "act|keys|Keybinds|"
    "act|doctor|Doctor (missing packages)|"
)
N=${#ITEMS[@]}
IT_T=(); IT_K=(); IT_L=(); IT_X=(); IT_C=()
cur_cat=""
for ((i = 0; i < N; i++)); do
    IFS='|' read -r t k l x <<<"${ITEMS[$i]}"
    [ "$t" = cat ] && cur_cat=$k
    IT_T+=("$t"); IT_K+=("$k"); IT_L+=("$l"); IT_X+=("$x"); IT_C+=("$cur_cat")
done

# Which categories are open (remembered while you're logged in)
OPENF="$RT/hypr-tv-settings-open"
declare -A OPEN=()
if [ -r "$OPENF" ]; then while read -r c; do OPEN[$c]=1; done < "$OPENF"; else OPEN[appearance]=1; fi
save_open() { printf '%s\n' "${!OPEN[@]}" > "$OPENF"; }

# Display modes for this monitor (highest refresh rate first)
MODES="auto"
_m=$(hyprctl monitors -j 2>/dev/null | jq -r '([.[] | select(.focused)][0] // .[0]).availableModes // [] | map(sub("Hz$"; "")) | unique | sort_by(split("@") | (.[1] | tonumber)) | reverse | join(",")' 2>/dev/null)
[ -n "$_m" ] && MODES="auto,$_m"
# The mode belongs to this monitor only (another monitor may not have it).
MODE_OUT=$(hyprctl monitors -j 2>/dev/null | jq -r '([.[] | select(.focused)][0] // .[0]).name // empty' 2>/dev/null)

# Update status: "<current>|<latest>|<checked epoch>|<backups>"
U_CUR="?"; U_LATEST="-"; U_CHECKED=0; U_BACKUPS=0
refresh_updates() { IFS='|' read -r U_CUR U_LATEST U_CHECKED U_BACKUPS < <("$DIR/tvupdate.sh" status 2>/dev/null); }
refresh_updates
newer() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" = "$2" ]; }
ago() { local s=$((EPOCHSECONDS - $1)); ((s < 90)) && { echo "just now"; return; }; ((s < 5400)) && { echo "$((s / 60)) min ago"; return; }
        ((s < 172800)) && { echo "$((s / 3600)) h ago"; return; }; echo "$((s / 86400)) days ago"; }

# ------------------------------------------------------------------ state
VIS=()          # item indexes currently on screen
sel_item=1      # selected item (index into ITEMS)
top=0
msg=""; dirty=""

build_vis() {
    VIS=()
    local i
    for ((i = 0; i < N; i++)); do
        if [ "${IT_T[$i]}" = cat ] || [ -n "${OPEN[${IT_C[$i]}]-}" ]; then VIS+=("$i"); fi
    done
}
vis_pos() { local p; for p in "${!VIS[@]}"; do [ "${VIS[$p]}" = "$sel_item" ] && { echo "$p"; return; }; done; echo 0; }
selectable() { [ "${IT_T[$1]}" != info ]; }

value_of() { # $1 = item index -> V (text) and VC (color)
    local i=$1 k=${IT_K[$1]} v
    VC=$UT
    case "${IT_T[$i]}" in
        tog) if [ "$(cget "$k")" = yes ]; then V="on"; VC=$UG; else V="off"; VC=$UM; fi ;;
        act)
            V="›"; VC=$UM
            case "$k" in
                names) V=$(cget ws_names | tr ';' ' '); [ -n "$V" ] || V="›" ;;
                u_install)
                    if [ "$U_LATEST" != "-" ] && newer "$U_CUR" "$U_LATEST"; then V="v$U_LATEST ›"; VC=$UO
                    else V="up to date"; fi ;;
                u_rollback) V="$U_BACKUPS backups ›" ;;
            esac ;;
        info)
            VC=$UM
            case "$k" in
                u_cur) V="v$U_CUR" ;;
                u_latest)
                    if [ "$U_LATEST" = "-" ]; then V="not checked yet"
                    else V="v$U_LATEST · $(ago "$U_CHECKED")"; newer "$U_CUR" "$U_LATEST" && VC=$UO; fi ;;
            esac ;;
        *) v=$(cget "$k"); V=${v:-—} ;;
    esac
}

# ------------------------------------------------------------------ drawing (no disk access)
draw() {
    ui_size
    local rows=$((UI_ROWS - 5)) cols=$UI_COLS p n i out t lab cnt
    ((rows < 4)) && rows=4
    build_vis
    n=${#VIS[@]}
    p=$(vis_pos)
    ((p < top)) && top=$p
    ((p >= top + rows)) && top=$((p - rows + 1))
    ((top > n - rows)) && top=$((n - rows)); ((top < 0)) && top=0
    local vw=$((cols - 36)); ((vw < 8)) && vw=8

    out=$'\e[H'" ${UO}▌ ${UB}TV settings${UX}   ${UM}v${U_CUR}${UX}"$'\e[K\n\e[K\n'
    for ((p = top; p < top + rows && p < n; p++)); do
        i=${VIS[$p]}
        t=${IT_T[$i]}; lab=${IT_L[$i]}
        local mark=" " bg="" end=""
        if ((i == sel_item)); then mark="${UO}▸"; bg=$USEL; end=$USEL; fi
        if [ "$t" = cat ]; then
            local arrow="▸" k=${IT_K[$i]}
            [ -n "${OPEN[$k]-}" ] && arrow="▾"
            cnt=0; for ((t = i + 1; t < N; t++)); do [ "${IT_T[$t]}" = cat ] && break; cnt=$((cnt + 1)); done
            out+="${bg} ${mark}${UO}${UB} ${arrow} ${lab}${UX}${bg}  ${UM}${cnt}${UX}${end}"$'\e[K'"${UX}"$'\n'
            continue
        fi
        value_of "$i"
        local v=$V
        if ((i == sel_item)); then
            case "$t" in num|pick|tog) v="‹ $v ›" ;; esac
            out+="${bg} ${mark}   ${UT}$(printf '%-29s' "$lab")${VC}${UB}${v:0:$vw}${UX}${bg}${end}"$'\e[K'"${UX}"$'\n'
        else
            out+="     ${UT}$(printf '%-29s' "$lab")${VC}${v:0:$vw}${UX}"$'\e[K\n'
        fi
    done
    out+=$'\e[J\n'" ${UM}↑↓ move  ←→ change  Enter open / edit  a apply  q close${UX}"$'\e[K\n'
    if [ -n "$msg" ]; then out+=" ${UO}${msg}${UX}"$'\e[K'
    elif [ -n "$dirty" ]; then out+=" ${UM}not applied yet: press a (or q to apply and close)${UX}"$'\e[K'
    fi
    printf '%s' "$out"
}

# ------------------------------------------------------------------ actions
changed() { dirty=1; msg="$1"; }

move() { # move <+1|-1>: next selectable row on screen
    build_vis
    local p n=${#VIS[@]}
    p=$(vis_pos)
    while :; do
        p=$((p + $1))
        ((p < 0 || p >= n)) && return
        selectable "${VIS[$p]}" && { sel_item=${VIS[$p]}; return; }
    done
}

step() { # step <+1|-1>: change the selected value
    local i=$sel_item k=${IT_K[$sel_item]} ex=${IT_X[$sel_item]} c lo hi
    case "${IT_T[$i]}" in
        num)
            lo=${ex%,*}; hi=${ex#*,}
            c=$(cget "$k"); [[ $c =~ ^[0-9]+$ ]] || c=$lo
            c=$((c + $1)); ((c < lo)) && c=$lo; ((c > hi)) && c=$hi
            cset "$k" "$c"; changed "" ;;
        tog)
            if [ "$(cget "$k")" = yes ]; then cset "$k" no; else cset "$k" yes; fi
            changed "" ;;
        pick)
            local -a opts
            [ "$k" = mode ] && ex=$MODES
            IFS=',' read -ra opts <<<"$ex"
            c=$(cget "$k")
            local idx=0 j
            for j in "${!opts[@]}"; do [ "${opts[$j]}" = "$c" ] && idx=$j; done
            idx=$(( (idx + $1 + ${#opts[@]}) % ${#opts[@]} ))
            cset "$k" "${opts[$idx]}"
            [ "$k" = mode ] && cset mode_output "$MODE_OUT"
            changed "" ;;
        cat)
            local kk=${IT_K[$i]}
            if [ -n "${OPEN[$kk]-}" ]; then unset "OPEN[$kk]"; else OPEN[$kk]=1; fi
            save_open ;;
    esac
}

accent_from_wallpaper() {
    local wp c
    wp=$(get wallpaper); CFG[wallpaper]=$wp; wp=${wp/#\~/$HOME}
    [ -f "$wp" ] || { msg="set a wallpaper first"; return; }
    command -v magick >/dev/null 2>&1 || { msg="needs imagemagick (sudo pacman -S imagemagick)"; return; }
    c=$(magick "$wp" -resize 96x96 -colors 12 -depth 8 -format '%c' histogram:info:- 2>/dev/null | awk '
        function hx(h) { h = tolower(h); return (index("0123456789abcdef", substr(h,1,1)) - 1) * 16 + index("0123456789abcdef", substr(h,2,1)) - 1 }
        match($0, /#[0-9A-Fa-f]{6}/) {
            hex = substr($0, RSTART + 1, 6); n = $1 + 0
            r = hx(substr(hex,1,2)) / 255; g = hx(substr(hex,3,2)) / 255; b = hx(substr(hex,5,2)) / 255
            mx = r; if (g > mx) mx = g; if (b > mx) mx = b
            mn = r; if (g < mn) mn = g; if (b < mn) mn = b
            s = (mx > 0) ? (mx - mn) / mx : 0
            if (mx < 0.35) next
            score = sqrt(n) * s * s * mx
            if (score > best) { best = score; pick = hex }
        }
        END { print tolower(pick) }')
    [[ $c =~ ^[0-9a-f]{6}$ ]] || { msg="couldn't find a clear color in the wallpaper"; return; }
    cset accent "$c"
    cset frame "$(printf '%02x%02x%02x' $((0x${c:0:2} * 55 / 100)) $((0x${c:2:2} * 55 / 100)) $((0x${c:4:2} * 55 / 100)))"
    UO=$(rgb "$c")
    cset wall_colors no      # a picked accent stays (otherwise the next wallpaper change replaces it)
    changed "accent #$c from the wallpaper (colors from wallpaper: off)"
}

doctor() {
    local checks=(
        "Hyprland|hyprland|the desktop|yes" "kitty|kitty|panel and terminals|yes" "jq|jq|reading Hyprland info|yes"
        "socat|socat|instant panel updates|yes" "mako|mako|notifications|yes" "hyprlock|hyprlock|lock screen|yes"
        "wofi|wofi|menus|yes" "git|git|updates|yes" "playerctl|playerctl|now playing|yes" "wpctl|wireplumber|volume|yes"
        "grim|grim|screenshots|yes" "slurp|slurp|selecting an area|yes" "wl-copy|wl-clipboard|clipboard|yes"
        "brightnessctl|brightnessctl|brightness keys|yes" "swaybg|swaybg|wallpaper|yes"
        "cava|cava|equalizer|no" "nwg-drawer|nwg-drawer|app launcher|no" "wf-recorder|wf-recorder|screen recording|no"
        "hyprpicker|hyprpicker|color picker|no" "tesseract|tesseract tesseract-data-eng|text recognition|no"
        "pactl|libpulse|recording audio, remote INPUT|no" "notify-send|libnotify|messages|no"
        "magick|imagemagick|wallpaper fit, thumbnails, colors|no" "matugen|matugen|wallpaper colors like Serpantinum (built-in fallback otherwise)|no" "wtype|wtype|emoji keyboard types into apps (otherwise copies)|no" "hyprsunset|hyprsunset|night light|no"
        "nmcli|networkmanager|network row|no" "powerprofilesctl|power-profiles-daemon|power row|no"
        "bluetoothctl|bluez-utils|bluetooth row|no" "checkupdates|pacman-contrib|system updates row|no"
        "qalc|libqalculate|calculator (bc works too)|no" "cliphist|cliphist|clipboard history|no" "btop|btop|system monitor|no"
        "pavucontrol|pavucontrol|volume mixer|no" "swappy|swappy|editing screenshots|no"
    )
    local c cmd pkg what req miss=() body=""
    for c in "${checks[@]}"; do
        IFS='|' read -r cmd pkg what req <<<"$c"
        if command -v "$cmd" >/dev/null 2>&1; then body+="  ${UG}✓${UX} $(printf '%-17s' "$cmd") ${UM}${what}${UX}"$'\n'
        else
            local mk="${UM}·${UX}"; [ "$req" = yes ] && mk="${UR}✗${UX}"
            body+="  ${mk} $(printf '%-17s' "$cmd") ${UM}${what}${UX}"$'\n'
            miss+=("$pkg")
        fi
    done
    {
        printf ' %s▌ %sDoctor%s\n\n' "$UO" "$UB" "$UX"
        if ((${#miss[@]})); then
            printf '  %sTo install what is missing:%s\n  sudo pacman -S %s\n' "$UT" "$UX" "${miss[*]}"
            printf '  %s(✗ = needed, · = optional; anything not in pacman is in the AUR)%s\n\n' "$UM" "$UX"
        else printf '  %sEverything is installed.%s\n\n' "$UG" "$UX"; fi
        printf '%s\n  %sq to go back%s\n' "$body" "$UM" "$UX"
    } > "$RT/hypr-tv-doctor.txt"
    ui_pause_mouse; less -R "$RT/hypr-tv-doctor.txt" </dev/tty; ui_resume_mouse
}

activate() { # Enter / click on the selected row
    local i=$sel_item k=${IT_K[$sel_item]} ex=${IT_X[$sel_item]}
    case "${IT_T[$i]}" in
        cat|num|tog|pick) step 1 ;;
        text)
            local re=${ex%%::*} hint=${ex#*::}
            ui_prompt "${IT_L[$i]}" "$hint" "$(cget "$k")"
            local v=$UI_VAL
            if [[ $v =~ $re ]]; then
                if [ "$k" = wallpaper ] && [ -n "$v" ] && [ ! -f "${v/#\~/$HOME}" ]; then msg="no such file: $v"; return; fi
                cset "$k" "$v"; changed "saved"
                [ "$k" = accent ] && UO=$(rgb "$v")
                case "$k" in accent|frame) cset wall_colors no; changed "saved (colors from wallpaper: off)" ;; esac
            else msg="not saved: invalid value"; fi ;;
        act)
            case "$k" in
                preset)
                    ui_choose "Size preset" "Compact   26 columns, font 8" "Normal    30 columns, font 9" "Large     34 columns, font 11" || return
                    case "$UI_PICK" in
                        0) cset panel_cols 26; cset panel_font 8;  cset gaps_out 4; changed "compact preset" ;;
                        1) cset panel_cols 30; cset panel_font 9;  cset gaps_out 6; changed "normal preset" ;;
                        2) cset panel_cols 34; cset panel_font 11; cset gaps_out 8; changed "large preset" ;;
                    esac ;;
                colors)
                    local P=("Amber      f26b3a 8a5a44" "Phosphor   39d353 2e6b35" "Ice        5fb3f9 3a5f80" "Sakura     f28fb1 8a4f63"
                             "Violet     b48cff 5e4a85" "Gold       e5b647 7d6427" "Mono       d0d0d0 606060")
                    ui_choose "Color preset" "${P[@]}" || return
                    local nm a f
                    read -r nm a f <<<"${P[$UI_PICK]}"
                    cset accent "$a"; cset frame "$f"; UO=$(rgb "$a"); cset wall_colors no
                    changed "$nm colors (colors from wallpaper: off)" ;;
                wpaccent) accent_from_wallpaper ;;
                apprestore)
                    "$DIR/tvapptheme.sh" restore
                    cset app_theme no
                    msg="app colors put back (and \"theme apps\" turned off)" ;;
                wallpick)
                    setsid -f "$DIR/tvfloat.sh" tvwall 1220 780 "$DIR/tvkitty.sh" --class tvwall -o font_size=10 "$DIR/tvwall.sh" </dev/null >/dev/null 2>&1
                    msg="opening the wallpaper picker" ;;
                names)
                    ui_choose "Name which channel?" "Channel 1" "Channel 2" "Channel 3" "Channel 4" "Channel 5" \
                        "Channel 6" "Channel 7" "Channel 8" "Channel 9" "Channel 10" || return
                    local ch=$((UI_PICK + 1)) names cur
                    names=$(cget ws_names)
                    cur=$(tr ';' '\n' <<<"$names" | sed -n "s/^$ch=//p")
                    ui_prompt "Name for channel $ch" "blank to remove" "$cur"
                    local v=${UI_VAL//[;=]/}
                    names=$(tr ';' '\n' <<<"$names" | grep -v "^$ch=" | grep -v '^$' | tr '\n' ';')
                    [ -n "$v" ] && names+="$ch=$v"
                    cset ws_names "${names%;}"; changed "channel $ch named" ;;
                u_check)
                    msg="checking..."; draw
                    local out
                    out=$("$DIR/tvupdate.sh" check 2>&1 | tail -1)
                    refresh_updates
                    msg=$out ;;
                u_install)
                    if [ "$U_LATEST" = "-" ] || ! newer "$U_CUR" "$U_LATEST"; then msg="already up to date (check first if unsure)"; return; fi
                    ui_confirm "Install v$U_LATEST?

Your current version is backed up first, and your settings
and user.lua are kept. Only update from a repo you trust." "Install" "Cancel" || return
                    ui_run "Installing v$U_LATEST" "$DIR/tvupdate.sh" update --yes
                    local rc=$?
                    if ((rc == 3)); then
                        ui_confirm "Hyprland reported config errors after the update.
Roll back to the previous version?" "Roll back" "Keep it" && ui_run "Rolling back" "$DIR/tvupdate.sh" rollback --yes
                    fi
                    # The update replaced this script; open the new version.
                    exec "$DIR/tvsettings.sh" ;;
                u_rollback)
                    ((U_BACKUPS > 0)) || { msg="no backups yet"; return; }
                    ui_confirm "Roll back to the previous version?

Your settings and user.lua are kept." "Roll back" "Cancel" || return
                    ui_run "Rolling back" "$DIR/tvupdate.sh" rollback --yes
                    exec "$DIR/tvsettings.sh" ;;
                keys) ui_pause_mouse; less -R "$DIR/KEYS.txt" </dev/tty; ui_resume_mouse ;;
                doctor) doctor ;;
            esac ;;
    esac
}

apply_now() {
    setsid -f "$DIR/tvapply.sh" apply </dev/null >/dev/null 2>&1
    dirty=""; msg="applied"
}

handle() { # one input event; returns 1 to quit
    case "$EV" in
        up|wheelup) move -1 ;;
        down|wheeldown) move 1 ;;
        pgup) local j; for j in 1 2 3 4 5 6 7 8; do move -1; done ;;
        pgdn) local j; for j in 1 2 3 4 5 6 7 8; do move 1; done ;;
        right) step 1 ;;
        left) step -1 ;;
        enter) activate ;;
        esc|eof) return 1 ;;
        click)
            local p=$((top + EV_Y - 3))
            build_vis
            if ((p >= 0 && p < ${#VIS[@]})); then
                local i=${VIS[$p]}
                selectable "$i" || return 0
                if [ "${IT_T[$i]}" = cat ]; then sel_item=$i; step 1
                elif ((i == sel_item)); then activate
                else sel_item=$i; fi
            fi ;;
        char)
            case "$EV_CH" in
                k) move -1 ;; j) move 1 ;; l) step 1 ;; h) step -1 ;; " ") activate ;;
                a) apply_now ;;
                q|Q) return 1 ;;
            esac ;;
    esac
    return 0
}

# ------------------------------------------------------------------ main
ui_init
sel_item=0
while :; do
    draw
    ui_read_event || break
    msg=""
    handle || break
    # Take everything already waiting (fast scrolling) before drawing again.
    while ui_pending; do ui_read_event 0.001 || break; handle || break 2; done
done
[ -n "$dirty" ] && apply_now
exit 0

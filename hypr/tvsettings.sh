#!/usr/bin/env bash
# Settings for the TV rice (SUPER+S).
#   ↑/↓ move   ←/→ change   Enter edit or open   a apply   q close (applies changes)
#   Mouse: scroll to move, click to select, click a selected row to change it.
. "$(dirname "$(readlink -f "$0")")/lib.sh"
export LC_ALL=

O=$(rgb "$(get accent)")
T=$'\e[38;2;217;205;189m'; M=$'\e[38;2;122;106;92m'; G=$'\e[38;2;106;153;85m'; RD=$'\e[38;2;224;90;90m'
BD=$'\e[1m'; X=$'\e[0m'; SELBG=$'\e[48;2;34;26;22m'

# ------------------------------------------------------------------ items
# type|key|label|extra
#   head  - section title          num   - number (extra = min,max)
#   tog   - yes/no                 pick  - list of values (extra = v1,v2,...)
#   text  - typed value (extra = regex, hint after ::)
#   act   - opens something (key = action name)
ITEMS=(
    "head||Appearance|"
    "act|preset|Size preset|"
    "num|panel_cols|Panel width (columns)|20,60"
    "num|panel_font|Panel font size|6,20"
    "num|gaps_out|Window gap|0,40"
    "num|border_size|Border size|0,9"
    "num|rounding|Corner rounding|0,30"
    "act|colors|Color preset|"
    "text|accent|Accent color|^[0-9a-fA-F]{6}$::6 hex digits, e.g. f26b3a"
    "text|frame|Frame color|^[0-9a-fA-F]{6}$::6 hex digits, e.g. 8a5a44"
    "text|wallpaper|Wallpaper (file)|.*::path to an image, blank for none"
    "act|wpaccent|Accent from wallpaper|"
    "head||Screen|"
    "pick|mode|Display mode|"
    "pick|scale|Display scale|1,1.25,1.5,2,auto"
    "tog|oled|OLED look|"
    "tog|crt|CRT look|"
    "pick|night|Night light (K)|off,5500,4500,3500"
    "head||TV effects|"
    "tog|static|Channel-change static|"
    "tog|lockanim|TV-off lock animation|"
    "tog|eq|Equalizer (cava)|"
    "act|names|Channel names|"
    "head||System|"
    "text|repo|GitHub repo|^([A-Za-z0-9._-]+/[A-Za-z0-9._-]+)?$::owner/name, blank to clear"
    "tog|auto_check|Check for updates at login|"
    "act|updates|Updates|"
    "act|keys|Keybinds|"
    "act|doctor|Doctor (missing packages)|"
)

# Display modes for this monitor, highest refresh rate first.
MODES="auto"
if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    _m=$(hyprctl monitors -j 2>/dev/null | jq -r '([.[] | select(.focused)][0] // .[0]).availableModes // [] | map(sub("Hz$"; "")) | unique | sort_by(split("@") | (.[1] | tonumber)) | reverse | join(",")' 2>/dev/null)
    [ -n "$_m" ] && MODES="auto,$_m"
fi

sel=1; top=0; msg=""; dirty=""

field() { # field <item> <n>  (1 type, 2 key, 3 label, 4 extra)
    local IFS='|' a
    read -ra a <<<"$1|"
    printf '%s' "${a[$(($2 - 1))]}"
}

value_of() { # what to show on the right of a row
    local ty=$1 key=$2 v
    case "$ty" in
        act)
            case "$key" in
                preset) echo "›" ;;
                colors) echo "›" ;;
                names)  echo "$(get ws_names | tr ';' ' ')" ;;
                *)      echo "›" ;;
            esac ;;
        tog) [ "$(get "$key")" = yes ] && echo "on" || echo "off" ;;
        *) v=$(get "$key"); echo "${v:-—}" ;;
    esac
}

# ------------------------------------------------------------------ drawing
ROWS=24
draw() {
    local rows cols n i ty key label v line
    read -r rows cols < <(stty size 2>/dev/null || echo "24 70")
    ROWS=$((rows - 5)); ((ROWS < 5)) && ROWS=5
    n=${#ITEMS[@]}
    ((sel < top)) && top=$sel
    ((sel >= top + ROWS)) && top=$((sel - ROWS + 1))
    ((top > 0)) && [ "$(field "${ITEMS[$((top - 1))]}" 1)" = head ] && ((top--))   # keep a section title in view

    printf '\e[H'
    printf '%s▌ %sTV settings%s   %sv%s%s\e[K\n\e[K\n' "$O" "$BD" "$X" "$M" "$(cat "$DIR/VERSION" 2>/dev/null)" "$X"
    for ((i = top; i < top + ROWS && i < n; i++)); do
        ty=$(field "${ITEMS[$i]}" 1); key=$(field "${ITEMS[$i]}" 2); label=$(field "${ITEMS[$i]}" 3)
        if [ "$ty" = head ]; then
            printf ' %s%s%s\e[K\n' "$O$BD" "$label" "$X"
            continue
        fi
        v=$(value_of "$ty" "$key")
        local vc=$T
        [ "$v" = on ] && vc=$G
        [ "$v" = off ] && vc=$M
        if ((i == sel)); then
            [ "$ty" = num ] || [ "$ty" = pick ] || [ "$ty" = tog ] && v="‹ $v ›"
            printf '%s %s▸ %-28s%s%s%s\e[K%s\n' "$SELBG" "$O" "$label" "$vc$BD" "${v:0:$((cols - 34))}" "$X$SELBG" "$X"
        else
            printf '   %s%-28s%s%s%s\e[K\n' "$T" "$label" "$vc" "${v:0:$((cols - 34))}" "$X"
        fi
    done
    printf '\e[J\n'
    printf ' %s↑↓ move  ←→ change  Enter edit  a apply  q close%s\e[K\n' "$M" "$X"
    if [ -n "$msg" ]; then printf ' %s%s%s\e[K' "$O" "$msg" "$X"
    elif [ -n "$dirty" ]; then printf ' %schanges not applied yet: a (or q to apply and close)%s\e[K' "$M" "$X"
    fi
}

# ------------------------------------------------------------------ editing
prompt() { # prompt <label> <hint> [default] -> $v (readline, so Tab completes paths)
    printf '\e[?25h\e[?1000l\e[?1006l'
    stty sane 2>/dev/null
    printf '\n\n %s%s%s %s(%s)%s\n > ' "$T" "$1" "$X" "$M" "$2" "$X"
    v=""
    read -r -e -i "${3:-}" v
    stty -echo -icanon 2>/dev/null
    printf '\e[?25l\e[?1000h\e[?1006h\e[2J'
}

changed() { dirty=1; msg="$1"; }

step() { # step <item> <+1|-1>
    local ty key ex cur i lo hi
    ty=$(field "$1" 1); key=$(field "$1" 2); ex=$(field "$1" 4)
    case "$ty" in
        num)
            lo=${ex%,*}; hi=${ex#*,}
            cur=$(get "$key"); [[ $cur =~ ^[0-9]+$ ]] || cur=$lo
            cur=$((cur + $2)); ((cur < lo)) && cur=$lo; ((cur > hi)) && cur=$hi
            put "$key" "$cur"; changed "" ;;
        tog)
            if [ "$(get "$key")" = yes ]; then put "$key" no; else put "$key" yes; fi
            changed "" ;;
        pick)
            local -a opts
            [ "$key" = mode ] && ex=$MODES
            IFS=',' read -ra opts <<<"$ex"
            cur=$(get "$key")
            local idx=0
            for i in "${!opts[@]}"; do [ "${opts[$i]}" = "$cur" ] && idx=$i; done
            idx=$(( (idx + $2 + ${#opts[@]}) % ${#opts[@]} ))
            put "$key" "${opts[$idx]}"; changed "" ;;
    esac
}

choose() { # choose <title> <options...> -> $v (picked option) or empty
    local opts=("${@:2}") i=0 k a b
    v=""
    while :; do
        printf '\e[H\e[2J %s▌ %s%s%s\n\n' "$O" "$BD" "$1" "$X"
        for k in "${!opts[@]}"; do
            if ((k == i)); then printf '%s %s▸ %s%s\n' "$SELBG" "$O" "${opts[$k]}" "$X"
            else printf '   %s%s%s\n' "$T" "${opts[$k]}" "$X"; fi
        done
        printf '\n %s↑↓ move  Enter choose  Esc back%s' "$M" "$X"
        IFS= read -rsn1 k || return
        case "$k" in
            $'\e') IFS= read -rsn1 -t 0.02 a || { printf '\e[2J'; return; }
                   IFS= read -rsn1 -t 0.02 b
                   [ "$b" = A ] && ((i > 0)) && ((i--))
                   [ "$b" = B ] && ((i < ${#opts[@]} - 1)) && ((i++)) ;;
            k) ((i > 0)) && ((i--)) ;;
            j) ((i < ${#opts[@]} - 1)) && ((i++)) ;;
            "") v=${opts[$i]}; printf '\e[2J'; return ;;
            q) printf '\e[2J'; return ;;
        esac
    done
}

accent_from_wallpaper() {
    local wp c
    wp=$(get wallpaper); wp=${wp/#\~/$HOME}
    [ -f "$wp" ] || { msg="set a wallpaper first"; return; }
    command -v magick >/dev/null 2>&1 || { msg="needs imagemagick (sudo pacman -S imagemagick)"; return; }
    # Pick the most colorful common color: count x saturation, skipping very dark ones.
    c=$(magick "$wp" -resize 96x96 -colors 12 -depth 8 -format '%c' histogram:info:- 2>/dev/null | awk '
        match($0, /#[0-9A-Fa-f]{6}/) {
            hex = substr($0, RSTART + 1, 6); n = $1 + 0
            r = strtonum("0x" substr(hex,1,2)) / 255; g = strtonum("0x" substr(hex,3,2)) / 255; b = strtonum("0x" substr(hex,5,2)) / 255
            mx = r; if (g > mx) mx = g; if (b > mx) mx = b
            mn = r; if (g < mn) mn = g; if (b < mn) mn = b
            s = (mx > 0) ? (mx - mn) / mx : 0
            if (mx < 0.35) next
            score = sqrt(n) * s * s * mx
            if (score > best) { best = score; pick = hex }
        }
        END { print tolower(pick) }')
    [[ $c =~ ^[0-9a-f]{6}$ ]] || { msg="couldn't find a clear color in the wallpaper"; return; }
    local fr
    fr=$(printf '%02x%02x%02x' $((0x${c:0:2} * 55 / 100)) $((0x${c:2:2} * 55 / 100)) $((0x${c:4:2} * 55 / 100)))
    put accent "$c"; put frame "$fr"
    O=$(rgb "$c")
    changed "accent #$c from the wallpaper"
}

doctor() {
    # command|package|what it's for|required
    local checks=(
        "Hyprland|hyprland|the desktop|yes"   "kitty|kitty|panel and terminals|yes"  "jq|jq|reading Hyprland info|yes"
        "socat|socat|instant panel updates|yes" "mako|mako|notifications|yes"        "hyprlock|hyprlock|lock screen|yes"
        "wofi|wofi|menus|yes"                 "git|git|updates|yes"                  "playerctl|playerctl|now playing|yes"
        "wpctl|wireplumber|volume|yes"        "grim|grim|screenshots|yes"            "slurp|slurp|selecting an area|yes"
        "wl-copy|wl-clipboard|clipboard|yes"  "brightnessctl|brightnessctl|brightness keys|yes"
        "cava|cava|equalizer|no"              "nwg-drawer|nwg-drawer|app launcher|no" "wf-recorder|wf-recorder|screen recording|no"
        "hyprpicker|hyprpicker|color picker|no" "tesseract|tesseract tesseract-data-eng|text recognition|no"
        "pactl|libpulse|recording audio|no"   "notify-send|libnotify|capture messages|no" "swaybg|swaybg|wallpaper|no"
        "magick|imagemagick|accent from wallpaper|no" "hyprsunset|hyprsunset|night light|no"
        "nmcli|networkmanager|network row|no" "powerprofilesctl|power-profiles-daemon|power row|no"
        "cliphist|cliphist|clipboard history|no" "btop|btop|system monitor|no" "pavucontrol|pavucontrol|volume mixer|no"
        "swappy|swappy|editing screenshots|no"
    )
    local c cmd pkg what req miss=() body=""
    for c in "${checks[@]}"; do
        IFS='|' read -r cmd pkg what req <<<"$c"
        if command -v "$cmd" >/dev/null 2>&1; then
            body+=$(printf '  %s✓%s %-17s %s%s%s' "$G" "$X" "$cmd" "$M" "$what" "$X")$'\n'
        else
            local mark="${M}·${X}"; [ "$req" = yes ] && mark="${RD}✗${X}"
            body+=$(printf '  %s %-17s %s%s%s' "$mark" "$cmd" "$M" "$what" "$X")$'\n'
            miss+=("$pkg")
        fi
    done
    {
        printf ' %s▌ %sDoctor%s\n\n' "$O" "$BD" "$X"
        if ((${#miss[@]})); then
            printf '  %sTo install what is missing:%s\n  sudo pacman -S %s\n' "$T" "$X" "${miss[*]}"
            printf '  %s(✗ = needed, · = optional; anything not in pacman is in the AUR)%s\n\n' "$M" "$X"
        else
            printf '  %sEverything is installed.%s\n\n' "$G" "$X"
        fi
        printf '%s' "$body"
        printf '\n  %sq to go back%s\n' "$M" "$X"
    } > "${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-doctor.txt"
    printf '\e[?1000l\e[?1006l'; stty sane 2>/dev/null
    less -R "${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-doctor.txt" </dev/tty
    stty -echo -icanon 2>/dev/null; printf '\e[?1000h\e[?1006h\e[2J'
}

activate() { # Enter on an item
    local ty key ex re hint
    ty=$(field "$1" 1); key=$(field "$1" 2); ex=$(field "$1" 4)
    case "$ty" in
        num|tog|pick) step "$1" 1 ;;
        text)
            re=${ex%%::*}; hint=${ex#*::}
            prompt "$(field "$1" 3)" "$hint" "$(get "$key")"
            if [[ $v =~ $re ]]; then
                if [ "$key" = wallpaper ] && [ -n "$v" ] && [ ! -f "${v/#\~/$HOME}" ]; then msg="no such file: $v"; return; fi
                put "$key" "$v"; changed "saved"
                [ "$key" = accent ] && O=$(rgb "$v")
            else
                msg="not saved: invalid value"
            fi ;;
        act)
            case "$key" in
                preset)
                    choose "Size preset" "compact   (26 columns, font 8)" "normal    (30 columns, font 9)" "large     (34 columns, font 11)"
                    case "$v" in
                        compact*) put panel_cols 26; put panel_font 8;  put gaps_out 4; changed "compact preset" ;;
                        normal*)  put panel_cols 30; put panel_font 9;  put gaps_out 6; changed "normal preset" ;;
                        large*)   put panel_cols 34; put panel_font 11; put gaps_out 8; changed "large preset" ;;
                    esac ;;
                colors)
                    local P=("amber      f26b3a 8a5a44" "phosphor   39d353 2e6b35" "ice        5fb3f9 3a5f80"
                             "sakura     f28fb1 8a4f63" "violet     b48cff 5e4a85" "gold       e5b647 7d6427"
                             "mono       d0d0d0 606060")
                    choose "Color preset" "${P[@]}"
                    if [ -n "$v" ]; then
                        local nm a f
                        read -r nm a f <<<"$v"
                        put accent "$a"; put frame "$f"; O=$(rgb "$a")
                        changed "$nm colors"
                    fi ;;
                wpaccent) accent_from_wallpaper ;;
                names)
                    prompt "Channel number" "1-10, or blank to finish"
                    [[ $v =~ ^([1-9]|10)$ ]] || return
                    local ch=$v names cur
                    names=$(get ws_names)
                    cur=$(tr ';' '\n' <<<"$names" | sed -n "s/^$ch=//p")
                    prompt "Name for channel $ch" "blank to remove" "$cur"
                    v=${v//[;=]/}
                    names=$(tr ';' '\n' <<<"$names" | grep -v "^$ch=" | grep -v '^$' | tr '\n' ';')
                    [ -n "$v" ] && names+="$ch=$v"
                    put ws_names "${names%;}"; changed "channel $ch named" ;;
                updates)
                    printf '\e[?1000l\e[?1006l'; stty sane 2>/dev/null
                    "$DIR/tvupdate.sh" menu
                    stty -echo -icanon 2>/dev/null; printf '\e[?1000h\e[?1006h\e[2J'
                    O=$(rgb "$(get accent)") ;;
                keys)
                    printf '\e[?1000l\e[?1006l'; stty sane 2>/dev/null
                    less -R "$DIR/KEYS.txt" </dev/tty
                    stty -echo -icanon 2>/dev/null; printf '\e[?1000h\e[?1006h\e[2J' ;;
                doctor) doctor ;;
            esac ;;
    esac
}

apply_now() {
    setsid -f "$DIR/tvapply.sh" apply </dev/null >/dev/null 2>&1
    dirty=""; msg="applied"
}

move() { # move <+1|-1>: skip section titles
    local n=${#ITEMS[@]} i=$sel
    while :; do
        i=$((i + $1))
        ((i < 0 || i >= n)) && return
        [ "$(field "${ITEMS[$i]}" 1)" != head ] && { sel=$i; return; }
    done
}

# ------------------------------------------------------------------ main
stty -echo -icanon 2>/dev/null
printf '\e[?25l\e[?7l\e[?1000h\e[?1006h\e[2J'
trap 'printf "\e[?25h\e[?7h\e[?1000l\e[?1006l"; stty sane 2>/dev/null' EXIT

while :; do
    draw
    IFS= read -rsn1 k || exit 0
    msg=""
    case "$k" in
        $'\e')
            IFS= read -rsn1 -t 0.02 a || { [ -n "$dirty" ] && apply_now; exit 0; }   # plain Esc closes
            IFS= read -rsn1 -t 0.02 b
            case "$b" in
                A) move -1 ;; B) move 1 ;;
                C) step "${ITEMS[$sel]}" 1 ;; D) step "${ITEMS[$sel]}" -1 ;;
                "<")
                    s=""
                    while IFS= read -rsn1 -t 0.05 c; do case "$c" in M|m) break ;; esac; s+=$c; done
                    [ "$c" = M ] || continue
                    IFS=';' read -r mb mx my <<<"$s"
                    case "$mb" in
                        64) move -1 ;;
                        65) move 1 ;;
                        0)  idx=$((top + my - 3))
                            if ((idx >= 0 && idx < ${#ITEMS[@]})) && [ "$(field "${ITEMS[$idx]}" 1)" != head ]; then
                                if ((idx == sel)); then activate "${ITEMS[$sel]}"; else sel=$idx; fi
                            fi ;;
                    esac ;;
            esac ;;
        k) move -1 ;; j) move 1 ;;
        l) step "${ITEMS[$sel]}" 1 ;; h) step "${ITEMS[$sel]}" -1 ;;
        "") activate "${ITEMS[$sel]}" ;;
        a) apply_now ;;
        q|Q) [ -n "$dirty" ] && apply_now; exit 0 ;;
    esac
done

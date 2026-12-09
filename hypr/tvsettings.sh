#!/usr/bin/env bash
# Settings screen for the TV rice. Open it with SUPER+S.
. "$(dirname "$(readlink -f "$0")")/lib.sh"

O=$(rgb "$(get accent)")
T=$'\e[38;2;217;205;189m'
M=$'\e[38;2;122;106;92m'
X=$'\e[0m'
msg=""
dirty=""

tput civis
trap 'tput cnorm' EXIT

row() { printf '  %s%s%s  %-26s %s%s%s\n' "$O" "$1" "$X" "$2" "$T" "$3" "$X"; }

draw() {
    clear
    printf '%s▌ TV settings%s   %sv%s%s\n\n' "$O" "$X" "$M" "$(cat "$DIR/VERSION" 2>/dev/null)" "$X"
    row 1 "Panel width (columns)"  "$(get panel_cols)"
    row 2 "Panel font size"        "$(get panel_font)"
    row 3 "Window gap (px)"        "$(get gaps_out)"
    row 4 "Border size (px)"       "$(get border_size)"
    row 5 "Corner rounding (px)"   "$(get rounding)"
    row 6 "Accent color (hex)"     "$(get accent)"
    row 7 "Frame color (hex)"      "$(get frame)"
    row 0 "Display scale"          "$(get scale)"
    row o "OLED look (shader)"     "$(get oled)"
    row e "Equalizer (needs cava)" "$(get eq)"
    echo
    row 8 "GitHub repo (owner/name)" "$(get repo)"
    row 9 "Updates..."             ""
    echo
    printf '  %sk%s  keybinds\n' "$O" "$X"
    printf '  %sp%s  size preset (compact / normal / large)\n' "$O" "$X"
    printf '  %sr%s  reset appearance to defaults\n' "$O" "$X"
    printf '  %sa%s  apply changes now      %sq%s  quit\n\n' "$O" "$X" "$O" "$X"
    [ -n "$dirty" ] && printf '  %schanges not applied yet: press a (or q to apply and quit)%s\n' "$M" "$X"
    [ -n "$msg" ] && printf '  %s%s%s\n' "$M" "$msg" "$X"
}

prompt() { # prompt <label> <hint> -> sets $v
    tput cnorm
    printf '\n  %s (%s): ' "$1" "$2"
    v=""
    read -r v
    tput civis
}

ask_num() { # ask_num <label> <key> <min> <max>
    prompt "$1" "$3-$4"
    if [[ $v =~ ^[0-9]{1,3}$ ]] && ((10#$v >= $3 && 10#$v <= $4)); then
        put "$2" "$((10#$v))"
        dirty=1
        msg="saved"
    else
        msg="not saved: enter a number from $3 to $4"
    fi
}

ask_re() { # ask_re <label> <key> <regex> <hint>
    prompt "$1" "$4"
    if [[ $v =~ $3 ]]; then
        put "$2" "$v"
        dirty=1
        msg="saved"
    else
        msg="not saved: invalid value"
    fi
}

apply_now() {
    command -v hyprctl >/dev/null 2>&1 && hyprctl reload </dev/null >/dev/null 2>&1
    # Fully detach the panel from this terminal (stdin too), or it can change this
    # terminal's mode and freeze the settings screen.
    setsid -f "$DIR/tvpanel-start.sh" </dev/null >/dev/null 2>&1
    dirty=""
    msg="applied"
}

preset() {
    printf '\n  %s1%s compact   %s2%s normal   %s3%s large  ' "$O" "$X" "$O" "$X" "$O" "$X"
    local k=""
    read -rsn1 k || return
    case "$k" in
        1) put panel_cols 26; put panel_font 8;  put gaps_out 4; msg="compact preset" ;;
        2) put panel_cols 30; put panel_font 9;  put gaps_out 6; msg="normal preset" ;;
        3) put panel_cols 34; put panel_font 11; put gaps_out 8; msg="large preset" ;;
        *) return ;;
    esac
    dirty=1
}

while true; do
    draw
    k=""
    read -rsn1 k || exit 0
    msg=""
    case "$k" in
        1) ask_num "Panel width"     panel_cols  20 60 ;;
        2) ask_num "Panel font size" panel_font  6 20 ;;
        3) ask_num "Window gap"      gaps_out    0 40 ;;
        4) ask_num "Border size"     border_size 0 9 ;;
        5) ask_num "Corner rounding" rounding    0 30 ;;
        6) ask_re "Accent color" accent '^[0-9a-fA-F]{6}$' "6 hex digits, e.g. f26b3a" ;;
        7) ask_re "Frame color"  frame  '^[0-9a-fA-F]{6}$' "6 hex digits, e.g. 8a5a44" ;;
        0) ask_re "Display scale" scale '^(auto|[1-2](\.[0-9]{1,2})?|0\.[5-9][0-9]?|3(\.0{1,2})?)$' "0.5-3, e.g. 1 or 1.25, or auto" ;;
        8) ask_re "GitHub repo"  repo   '^([A-Za-z0-9._-]+/[A-Za-z0-9._-]+)?$' "owner/name, blank to clear" ;;
        9) "$DIR/tvupdate.sh" menu
           O=$(rgb "$(get accent)") ;;
        e) if [ "$(get eq)" = yes ]; then put eq no; else put eq yes; fi
           dirty=1; msg="equalizer: $(get eq)" ;;
        o) if [ "$(get oled)" = yes ]; then put oled no; else put oled yes; fi
           dirty=1; msg="OLED look: $(get oled)" ;;
        k) tput cnorm; less -R "$DIR/KEYS.txt" </dev/tty; tput civis ;;
        p) preset ;;
        r) sed -i '/^\(panel_cols\|panel_font\|gaps_out\|border_size\|rounding\|accent\|frame\|scale\)=/d' "$SETTINGS" 2>/dev/null
           dirty=1; msg="appearance reset" ;;
        a) apply_now ;;
        q|Q) [ -n "$dirty" ] && apply_now; exit 0 ;;
    esac
done

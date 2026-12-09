#!/usr/bin/env bash
# Shared helpers for the TV rice scripts. Source this, don't run it.

DIR="${TV_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/hypr-tv}"
SETTINGS="$DIR/settings.conf"

declare -A DEF=(
    [panel_cols]=30
    [panel_font]=9
    [gaps_out]=6
    [border_size]=2
    [rounding]=0
    [accent]=f26b3a
    [frame]=8a5a44
    [repo]=""
    [auto_check]=yes
    [scale]=1
    [oled]=yes
    [eq]=yes
    [crt]=no
    [static]=no
    [lockanim]=yes
    [mode]=auto
    [night]=off
    [wallpaper]=""
    [ws_names]=""
    [osd]=yes
    [osd_size]=small
    [osd_pos]=top-right
    [osd_flip]=no
    [vol_osd]=yes
    [nosignal]=logo
    [show_net]=yes
    [show_pwr]=yes
    [show_msg]=yes
    [show_bt]=yes
    [show_upd]=yes
    [theme_terms]=yes
    [sleep_action]=lock
)

# get <key>  -> value from settings.conf, or the default
get() {
    local v
    v=$(sed -n "s/^$1=//p" "$SETTINGS" 2>/dev/null | tail -1)
    echo "${v:-${DEF[$1]}}"
}

# put <key> <value>  -> write to settings.conf (values are validated by callers)
put() {
    mkdir -p "$DIR"
    touch "$SETTINGS"
    if grep -q "^$1=" "$SETTINGS"; then
        sed -i "s|^$1=.*|$1=$2|" "$SETTINGS"
    else
        echo "$1=$2" >> "$SETTINGS"
    fi
}

# rgb <rrggbb> -> ANSI truecolor foreground escape
rgb() { printf '\e[38;2;%d;%d;%dm' "0x${1:0:2}" "0x${1:2:2}" "0x${1:4:2}"; }

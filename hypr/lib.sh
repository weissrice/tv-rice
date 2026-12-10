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
    [nosignal]=auto
    [wall_fit]=fit
    [wall_colors]=yes
    [app_theme]=yes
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
put() { # plain bash, so any characters in the value (paths with & or |) are kept as they are
    mkdir -p "$DIR"
    touch "$SETTINGS"
    local line out="" done=""
    while IFS= read -r line || [ -n "$line" ]; do
        if [[ $line == "$1="* ]]; then
            [ -z "$done" ] && out+="$1=$2"$'\n'
            done=1
        else
            out+="$line"$'\n'
        fi
    done < "$SETTINGS"
    [ -n "$done" ] || out+="$1=$2"$'\n'
    printf '%s' "$out" > "$SETTINGS.tmp" && mv -f "$SETTINGS.tmp" "$SETTINGS"
}

# pcolor <role> <default rrggbb> -> rrggbb from the wallpaper palette (when "colors from
# wallpaper" is on), otherwise the default. Roles: see tvpalette.sh.
pcolor() {
    local v=""
    if [ "$(get wall_colors)" != no ]; then
        v=$(awk -v r="$1" '$1 == r && $2 ~ /^#[0-9a-fA-F]{6}$/ { print tolower(substr($2, 2)); exit }' \
            "${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv/palette" 2>/dev/null)
    fi
    echo "${v:-$2}"
}
rgbbg() { printf '\e[48;2;%d;%d;%dm' "0x${1:0:2}" "0x${1:2:2}" "0x${1:4:2}"; }

# rgb <rrggbb> -> ANSI truecolor foreground escape
rgb() { printf '\e[38;2;%d;%d;%dm' "0x${1:0:2}" "0x${1:2:2}" "0x${1:4:2}"; }

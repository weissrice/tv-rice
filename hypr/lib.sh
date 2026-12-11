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
    [panel_hidden]=no
    [app_theme]=yes
    [show_net]=yes
    [show_pwr]=yes
    [show_msg]=yes
    [show_bt]=yes
    [show_upd]=yes
    [show_pinned]=yes
    [pinned]="firefox;kitty;org.kde.dolphin;discord;steam"
    [theme_terms]=yes
    [sleep_action]=lock
)

# get <key>  -> value from settings.conf, or the default
get() { # plain bash (no sed/tail): this runs very often; the last line for a key wins
    local v="" line
    if [ -r "$SETTINGS" ]; then
        while IFS= read -r line || [ -n "$line" ]; do
            [[ $line == "$1="* ]] && v=${line#*=}
        done < "$SETTINGS"
    fi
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
    local v="" r c f="${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv/palette"
    if [ "$(get wall_colors)" != no ] && [ -r "$f" ]; then
        while read -r r c; do
            [ "$r" = "$1" ] && [[ $c =~ ^#[0-9a-fA-F]{6}$ ]] && { v=${c:1}; v=${v,,}; break; }
        done < "$f"
    fi
    echo "${v:-$2}"
}
rgbbg() { printf '\e[48;2;%d;%d;%dm' "0x${1:0:2}" "0x${1:2:2}" "0x${1:4:2}"; }

# rgb <rrggbb> -> ANSI truecolor foreground escape
rgb() { printf '\e[38;2;%d;%d;%dm' "0x${1:0:2}" "0x${1:2:2}" "0x${1:4:2}"; }

# ---------------------------------------------------------------- apps (pinned apps in the panel)
# app_info <desktop id>: A_NAME A_EXEC A_ICON A_WMC A_TERM from its .desktop file.
# Returns 1 when the app isn't installed.
app_info() {
    local id=${1%.desktop} d f="" line sect="" dirs
    local -a arr
    A_NAME=""; A_EXEC=""; A_ICON=""; A_WMC=""; A_TERM=""
    dirs="${XDG_DATA_HOME:-$HOME/.local/share}:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    IFS=: read -ra arr <<< "$dirs"
    for d in "${arr[@]}"; do
        [ -r "$d/applications/$id.desktop" ] && { f="$d/applications/$id.desktop"; break; }
    done
    [ -n "$f" ] || return 1
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            "[Desktop Entry]") sect=1; continue ;;
            "["*) [ -n "$sect" ] && break; continue ;;
        esac
        [ -n "$sect" ] || continue
        case "$line" in
            Name=*) [ -z "$A_NAME" ] && A_NAME=${line#Name=} ;;
            Exec=*) [ -z "$A_EXEC" ] && A_EXEC=${line#Exec=} ;;
            Icon=*) A_ICON=${line#Icon=} ;;
            StartupWMClass=*) A_WMC=${line#StartupWMClass=} ;;
            Terminal=*) A_TERM=${line#Terminal=} ;;
        esac
    done < "$f"
    A_EXEC=${A_EXEC//%[a-zA-Z]/}           # drop the %u %F ... placeholders
    A_EXEC=${A_EXEC//%%/%}
    A_EXEC=${A_EXEC%"${A_EXEC##*[![:space:]]}"}
    [ -n "$A_NAME" ] || A_NAME=$id
}

# app_icon <icon name or path>: A_PNG = a PNG file for it, "" (and return 1) when there is none.
# SVG-only icons are turned into a PNG with rsvg-convert, if that's installed (cached).
app_icon() {
    local n=$1 d s f="" dirs out
    local -a arr
    A_PNG=""
    [ -n "$n" ] || return 1
    if [[ $n == /* ]]; then
        [ -r "$n" ] && f=$n
    else
        dirs="${XDG_DATA_HOME:-$HOME/.local/share}:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
        IFS=: read -ra arr <<< "$dirs"
        for d in "${arr[@]}"; do
            for s in 128x128 256x256 96x96 64x64 192x192 48x48 512x512 384x384 32x32; do
                [ -r "$d/icons/hicolor/$s/apps/$n.png" ] && { f="$d/icons/hicolor/$s/apps/$n.png"; break 2; }
            done
        done
        if [ -z "$f" ]; then
            for d in "${arr[@]}"; do
                [ -r "$d/pixmaps/$n.png" ] && { f="$d/pixmaps/$n.png"; break; }
                [ -r "$d/icons/hicolor/scalable/apps/$n.svg" ] && { f="$d/icons/hicolor/scalable/apps/$n.svg"; break; }
            done
        fi
    fi
    [ -n "$f" ] || return 1
    case "$f" in
        *.png) ;;
        *.svg)
            command -v rsvg-convert >/dev/null 2>&1 || return 1
            out="${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv/pin-icons/${f//\//_}.png"
            if [ ! -s "$out" ]; then
                mkdir -p "${out%/*}"
                rsvg-convert -w 128 -h 128 -o "$out" "$f" 2>/dev/null || { rm -f "$out"; return 1; }
            fi
            f=$out ;;
        *) return 1 ;;
    esac
    A_PNG=$f
}

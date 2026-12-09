#!/usr/bin/env bash
# App launcher (SUPER+D): icon grid with category buttons and search (nwg-drawer).
# Press SUPER+D again (or Esc) to close it. Falls back to wofi with icons if
# nwg-drawer isn't installed.
. "$(dirname "$(readlink -f "$0")")/lib.sh"
exec </dev/null

# Second press closes it.
if pkill -x nwg-drawer 2>/dev/null || pkill -x wofi 2>/dev/null; then
    exit 0
fi

if command -v nwg-drawer >/dev/null 2>&1; then
    # Style: write the TV theme (with your accent color) under its own name, so an
    # existing ~/.config/nwg-drawer/drawer.css is never touched.
    cssdir="${XDG_CONFIG_HOME:-$HOME/.config}/nwg-drawer"
    mkdir -p "$cssdir"
    sed "s/@ACCENT@/#$(get accent)/g" "$DIR/drawer.css" > "$cssdir/tv-drawer.css"

    lock="hyprlock -c $DIR/hyprlock.conf"
    exec nwg-drawer \
        -s tv-drawer.css \
        -c 7 -is 56 -spacing 16 \
        -lang en \
        -ovl \
        -term kitty -fm dolphin \
        -pblock "$lock" \
        -pbexit "loginctl terminate-user $USER" \
        -pbsleep "systemctl suspend" \
        -pbreboot "systemctl reboot" \
        -pbpoweroff "systemctl poweroff" \
        -pbuseicontheme
fi

# Fallback: wofi with app icons (no categories).
exec wofi --show drun --allow-images --insensitive --prompt "apps"

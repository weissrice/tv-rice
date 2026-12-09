#!/usr/bin/env bash
# Applies settings that live outside hyprland.lua.
#   tvapply.sh start   at login: wallpaper, night light
#   tvapply.sh apply   after changing settings: reload Hyprland, restart the panel too
. "$(dirname "$(readlink -f "$0")")/lib.sh"
exec </dev/null >/dev/null 2>&1

wallpaper() {
    pkill -x swaybg
    local wp
    wp=$(get wallpaper)
    wp=${wp/#\~/$HOME}
    if [ -n "$wp" ] && [ -f "$wp" ] && command -v swaybg >/dev/null; then
        setsid -f swaybg -i "$wp" -m fill
    fi
}

night_light() {
    pkill -x hyprsunset
    local k
    k=$(get night)
    if [[ $k =~ ^[0-9]{4}$ ]] && command -v hyprsunset >/dev/null; then
        setsid -f hyprsunset -t "$k"
    fi
}

case "${1:-}" in
    start)
        wallpaper
        night_light ;;
    apply)
        "$DIR/tvtheme.sh" all
        makoctl reload
        hyprctl reload
        setsid -f "$DIR/tvpanel-start.sh"
        wallpaper
        night_light ;;
esac

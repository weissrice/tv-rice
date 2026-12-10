#!/usr/bin/env bash
# Applies settings that live outside hyprland.lua.
#   tvapply.sh start   at login: wallpaper, night light
#   tvapply.sh apply   after changing settings: reload Hyprland, restart the panel too
. "$(dirname "$(readlink -f "$0")")/lib.sh"
exec </dev/null >/dev/null 2>&1

wallpaper() { # swaybg if installed, otherwise awww or swww (what many rices already use)
    local wp d i
    wp=$(get wallpaper)
    wp=${wp/#\~/$HOME}
    pkill -x swaybg
    if [ -z "$wp" ]; then
        for d in awww swww; do command -v "$d" >/dev/null && "$d" kill; done
        return
    fi
    if [ ! -f "$wp" ]; then
        notify-send -a "TV" "Wallpaper not found" "$wp"
        return
    fi
    if command -v swaybg >/dev/null; then
        for d in awww swww; do command -v "$d" >/dev/null && "$d" kill; done
        setsid -f swaybg -i "$wp" -m fill
        return
    fi
    for d in awww swww; do
        command -v "$d" >/dev/null && command -v "$d-daemon" >/dev/null || continue
        if ! "$d" query; then
            setsid -f "$d-daemon"
            for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do "$d" query && break; sleep 0.1; done
        fi
        "$d" img "$wp" --transition-type fade --transition-duration 0.6 && return
    done
    notify-send -a "TV" "Can't show the wallpaper" "Install swaybg:  sudo pacman -S swaybg"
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

#!/usr/bin/env bash
# Applies settings that live outside hyprland.lua.
#   tvapply.sh start   at login: wallpaper, night light
#   tvapply.sh wallpaper   just (re)start the wallpaper (the SUPER+W picker uses this)
#   tvapply.sh apply   after changing settings: reload Hyprland, restart the panel too
. "$(dirname "$(readlink -f "$0")")/lib.sh"
exec </dev/null >/dev/null 2>&1

wallpaper() { # swaybg if installed, otherwise awww or swww (what many rices already use)
    local wp d i
    wp=$(get wallpaper)
    wp=${wp/#\~/$HOME}
    if [ -z "$wp" ]; then
        pkill -x swaybg
        for d in awww swww; do command -v "$d" >/dev/null && "$d" kill; done
        return
    fi
    if [ ! -f "$wp" ]; then
        pkill -x swaybg
        notify-send -a "TV" "Wallpaper not found" "$wp"
        return
    fi
    if command -v swaybg >/dev/null; then
        for d in awww swww; do command -v "$d" >/dev/null && pgrep -x "$d-daemon" >/dev/null && "$d" kill; done
        # Start the new one first and close the old one after, so there's no black flash.
        local old
        old=$(pgrep -x swaybg)
        setsid -f swaybg -i "$wp" -m fill
        [ -n "$old" ] && { sleep 0.5; kill $old; }
        return
    fi
    pkill -x swaybg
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
    wallpaper)
        wallpaper ;;
    apply)
        "$DIR/tvtheme.sh" all
        makoctl reload
        hyprctl reload
        setsid -f "$DIR/tvpanel-start.sh"
        wallpaper
        night_light ;;
esac

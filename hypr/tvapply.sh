#!/usr/bin/env bash
# Applies settings that live outside hyprland.lua.
#   tvapply.sh start   at login: wallpaper, night light
#   tvapply.sh wallpaper   (re)start the wallpaper and its colors (the SUPER+W picker uses this)
#   tvapply.sh colors      just redo the colors from the wallpaper
#   tvapply.sh fit         just refit the wallpaper (after hiding / showing the panel)
#   tvapply.sh apply   after changing settings: reload Hyprland, restart the panel too
. "$(dirname "$(readlink -f "$0")")/lib.sh"
. "$DIR/wallcompose.sh"
exec </dev/null >/dev/null 2>&1

# The panel covers the left part of the screen, so the picture is framed in the area beside it:
# one image per monitor, the size of the monitor (framing: see wallcompose.sh).
#   fit     the whole picture (default), with a dimmed blurred copy filling the gaps
#   fill    cover the area beside the panel (trims what doesn't fit)
#   screen  the whole screen, like other wallpaper tools (the panel hides part of it)
# A framing saved in the picker's adjust screen (SUPER+W, e) wins over fit/fill.
# Sets OUTS=(name file name file ...); empty when it can't (then the plain picture is used).
compose() {
    local wp=$1 cache name W H l f sz sw sh fr z cx cy key out
    OUTS=()
    [ "$(get wall_fit)" = screen ] && ! grep -qF "	$wp" "$ADJ_FILE" 2>/dev/null && return
    wall_im || return
    sz=$(wall_size "$wp") || return
    read -r sw sh <<<"$sz"
    cache="${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv/wall"
    mkdir -p "$cache"
    find "$cache" -name '*.png' -mtime +7 -delete 2>/dev/null       # old ones
    while read -r name W H l f; do
        [ -n "$name" ] && ((W - l > 0)) || continue
        read -r z cx cy <<<"$(wall_get "$wp" "$sw" "$sh" $((W - l)) "$H")"
        key=$(printf '%s|%s|%sx%s|%s|%s %s %s' "$wp" "$(stat -c %Y "$wp")" "$W" "$H" "$l" "$z" "$cx" "$cy" | cksum | cut -d' ' -f1)
        out="$cache/$key.png"
        if [ ! -s "$out" ]; then
            wall_bg "$wp" "$W" "$H" "$l" "$out.bg" &&
                wall_place "$out.bg" "$wp" "$sw" "$sh" "$W" "$H" "$l" "$z" "$cx" "$cy" "$out.part" &&
                mv -f "$out.part" "$out"
            rm -f "$out.bg" "$out.part"
        fi
        [ -s "$out" ] && OUTS+=("$name" "$out")
    done < <(wall_monitors)
}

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
        local old args=()
        old=$(pgrep -x swaybg)
        compose "$wp"
        for ((i = 0; i < ${#OUTS[@]}; i += 2)); do args+=(-o "${OUTS[i]}" -i "${OUTS[i + 1]}" -m fill); done
        ((${#args[@]})) || args=(-i "$wp" -m fill)
        setsid -f swaybg "${args[@]}"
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
        compose "$wp"
        if ((${#OUTS[@]})); then
            for ((i = 0; i < ${#OUTS[@]}; i += 2)); do
                "$d" img -o "${OUTS[i]}" "${OUTS[i + 1]}" --transition-type fade --transition-duration 0.6
            done
            return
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

# Colors from the wallpaper (like Serpantinum): the rice's accent, kitty, the panel and popups,
# and (when "theme apps" is on) GTK / Qt / KDE apps. <mode>: "full" = also reload what's running.
wall_colors() {
    local mode=${1:-full} wp src acc old_acc
    [ "$(get wall_colors)" != no ] || return 0
    wp=$(get wallpaper); wp=${wp/#\~/$HOME}
    [ -f "$wp" ] || return 0
    src=$(sed -n 's/^source //p' "${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv/palette" 2>/dev/null)
    if [ "$src" != "$(stat -c %Y "$wp") $wp" ]; then
        "$DIR/tvpalette.sh" "$wp" || return 0
    fi
    acc=$(pcolor primary "")
    old_acc=$(get accent)
    if [[ $acc =~ ^[0-9a-f]{6}$ ]]; then
        put accent "$acc"
        put frame "$(printf '%02x%02x%02x' $((0x${acc:0:2} * 55 / 100)) $((0x${acc:2:2} * 55 / 100)) $((0x${acc:4:2} * 55 / 100)))"
    fi
    if [ "$(get app_theme)" != no ]; then "$DIR/tvapptheme.sh" apply; else "$DIR/tvapptheme.sh" restore; fi
    "$DIR/tvtheme.sh" all
    [ "$mode" = full ] || [ "$acc" != "$old_acc" ] || return 0
    makoctl reload
    pkill -USR1 -x kitty; pkill -USR1 -x .kitty-wrapped   # open kitty windows reload their colors
    hyprctl reload                                       # window borders
    setsid -f "$DIR/tvpanel-start.sh"
}

case "${1:-}" in
    start)
        wallpaper
        wall_colors login       # at login: only reloads things when the colors changed
        night_light
        # Put the shared app settings back when this session ends (they're also used by other setups).
        setsid -f "$DIR/tvapptheme.sh" guard ;;
    wallpaper)
        wallpaper
        wall_colors full ;;
    colors)
        wall_colors full ;;
    fit)
        wallpaper ;;            # just refit (the panel was hidden / shown)
    apply)
        "$DIR/tvtheme.sh" all
        makoctl reload
        pkill -USR1 -x kitty; pkill -USR1 -x .kitty-wrapped    # open terminals take the new colors
        hyprctl reload
        old=$(pgrep -f -- "$DIR/tvpanel\.sh" | tr '\n' ' ')
        setsid -f "$DIR/tvpanel-start.sh"
        # The wallpaper is fitted beside the panel, so wait for the NEW panel (the old one can
        # take up to 2 s to go), then a moment for it to take its space.
        for _ in $(seq 50); do
            new=$(pgrep -f -- "$DIR/tvpanel\.sh" | tr '\n' ' ')
            [ -n "$new" ] && [ "$new" != "$old" ] && break
            sleep 0.1
        done
        sleep 0.6
        wallpaper
        if [ "$(get wall_colors)" = no ]; then "$DIR/tvapptheme.sh" restore; else wall_colors login; fi
        night_light ;;
esac

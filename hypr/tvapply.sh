#!/usr/bin/env bash
# Applies settings that live outside hyprland.lua.
#   tvapply.sh start   at login: wallpaper, night light
#   tvapply.sh wallpaper   just (re)start the wallpaper (the SUPER+W picker uses this)
#   tvapply.sh apply   after changing settings: reload Hyprland, restart the panel too
. "$(dirname "$(readlink -f "$0")")/lib.sh"
exec </dev/null >/dev/null 2>&1

# The panel covers the left part of the screen, so the picture is fitted to the area beside it:
# one image per monitor, the size of the monitor, with the picture placed right of the panel.
#   fill    cover the area beside the panel (keeps the aspect ratio, trims what doesn't fit)
#   fit     the whole picture, with a blurred copy of it filling the gaps
#   screen  the whole screen, like other wallpaper tools (the panel hides part of it)
# Sets OUTS=(name file name file ...); empty when it can't (then the plain picture is used).
compose() {
    local wp=$1 mode im mons i name w h sc tr l out key cache
    OUTS=()
    mode=$(get wall_fit)
    [ "$mode" = screen ] && return
    im=""; command -v magick >/dev/null && im=magick
    [ -z "$im" ] && command -v convert >/dev/null && im=convert
    [ -n "$im" ] && command -v jq >/dev/null && command -v hyprctl >/dev/null || return
    cache="${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv/wall"
    mkdir -p "$cache"
    # At login the panel may not have taken its space yet: wait for it (up to 4 s).
    for i in $(seq 40); do
        mons=$(hyprctl monitors -j 2>/dev/null) || return
        jq -e 'any(.[]; .reserved[0] > 0)' <<<"$mons" >/dev/null && break
        sleep 0.1
    done
    while read -r name w h sc tr l; do
        [ -n "$name" ] || continue
        ((tr % 2)) && { local t=$w; w=$h; h=$t; }               # rotated monitor
        l=$(awk -v l="$l" -v s="$sc" 'BEGIN { printf "%d", l * s + 0.5 }')   # panel width in pixels
        local aw=$((w - l))
        ((aw > 0)) || continue
        key=$(printf '%s|%s|%s|%sx%s|%s' "$wp" "$(stat -c %Y "$wp")" "$mode" "$w" "$h" "$l" | cksum | cut -d' ' -f1)
        out="$cache/$key.png"
        if [ ! -s "$out" ]; then
            find "$cache" -name '*.png' -mtime +7 -delete 2>/dev/null     # old ones
            if [ "$mode" = fit ]; then
                "$im" -size "${w}x${h}" xc:'#0e0b09' \
                    \( "${wp}[0]" -auto-orient -resize "$((aw / 10))x$((h / 10))^" -gravity center -extent "$((aw / 10))x$((h / 10))" -blur 0x3 -resize "${aw}x${h}!" -modulate 70 \) \
                    -gravity east -composite \
                    \( "${wp}[0]" -auto-orient -resize "${aw}x${h}" \) \
                    -gravity center -geometry "+$((l / 2))+0" -composite "png:$out.part" && mv -f "$out.part" "$out"
            else
                "$im" -size "${w}x${h}" xc:'#0e0b09' \
                    \( "${wp}[0]" -auto-orient -resize "${aw}x${h}^" -gravity center -extent "${aw}x${h}" \) \
                    -gravity east -composite "png:$out.part" && mv -f "$out.part" "$out"
            fi
            rm -f "$out.part"
        fi
        [ -s "$out" ] && OUTS+=("$name" "$out")
    done < <(jq -r '.[] | "\(.name) \(.width) \(.height) \(.scale) \(.transform) \(.reserved[0])"' <<<"$mons")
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
        sleep 1.5          # let the new panel take its space (its width decides the wallpaper's)
        wallpaper
        night_light ;;
esac

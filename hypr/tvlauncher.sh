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
    [ -r "${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-drawer.css" ] || "$DIR/tvtheme.sh" all
    cp -f "${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-drawer.css" "$cssdir/tv-drawer.css"

    # Size: a centered box, 60% of the screen wide and 70% tall, instead of fullscreen.
    # Margins are in logical pixels, so divide the monitor size by its scale.
    sw=1920; sh=1080
    if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
        read -r w h < <(hyprctl monitors -j 2>/dev/null | jq -r \
            '[.[] | select(.focused)][0] // .[0] | (if ((.transform // 0) % 2) == 1 then [.height, .width] else [.width, .height] end) as $s
             | "\(($s[0] / .scale) | floor) \(($s[1] / .scale) | floor)"' 2>/dev/null)
        [[ $w =~ ^[0-9]+$ && $h =~ ^[0-9]+$ && $w -gt 400 && $h -gt 300 ]] && { sw=$w; sh=$h; }
    fi
    mx=$(( sw * 20 / 100 ))   # left/right margin -> 60% wide
    my=$(( sh * 15 / 100 ))   # top/bottom margin -> 70% tall

    lock="$DIR/tvfx.sh lock"          # TV-off animation + the themed lock screen
    exec nwg-drawer \
        -s tv-drawer.css \
        -ml "$mx" -mr "$mx" -mt "$my" -mb "$my" \
        -c 6 -is 48 -spacing 12 \
        -lang en \
        -ovl \
        -term kitty -fm dolphin \
        -pblock "$lock" \
        -pbexit "$DIR/tvapptheme.sh restore; hyprctl dispatch 'hl.dsp.exit()'" \
        -pbsleep "systemctl suspend" \
        -pbreboot "systemctl reboot" \
        -pbpoweroff "systemctl poweroff" \
        -pbuseicontheme
fi

# Fallback: wofi with app icons (no categories).
exec wofi --show drun --allow-images --insensitive --prompt "apps" --style "${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-wofi.css"

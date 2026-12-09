#!/usr/bin/env bash
# Open a program as a centered floating window of a given size.
# Usage: tvfloat.sh <class> <width> <height> <command...>
# The command must give its window that class (e.g. kitty --class <class>).
#
# Uses the same hyprctl dispatch calls as the SUPER+ALT+F script, so it works even
# where the window rule in hyprland.lua doesn't. Sizes are logical pixels.
cls=$1 w=$2 h=$3
shift 3
setsid -f "$@" </dev/null >/dev/null 2>&1

command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || exit 0

# Wait up to 3 s for the new window.
addr=""
for _ in $(seq 30); do
    addr=$(hyprctl clients -j 2>/dev/null | jq -r --arg c "$cls" \
        '[.[] | select(.class == $c or .initialClass == $c)] | sort_by(.focusHistoryID) | .[0].address // empty')
    [ -n "$addr" ] && break
    sleep 0.1
done
[ -n "$addr" ] || exit 0

# Center in the usable area of the focused monitor (leaving out the panel).
read -r mx my mw mh rl rt rr rb < <(hyprctl monitors -j 2>/dev/null | jq -r '
    ([.[] | select(.focused)][0] // .[0]) as $m
    | "\($m.x) \($m.y) \(($m.width / $m.scale) | floor) \(($m.height / $m.scale) | floor) \($m.reserved[0] // 0) \($m.reserved[1] // 0) \($m.reserved[2] // 0) \($m.reserved[3] // 0)"')
[[ $mw =~ ^[0-9]+$ ]] || { mx=0; my=0; mw=1920; mh=1080; rl=0; rt=0; rr=0; rb=0; }
uw=$((mw - rl - rr)); uh=$((mh - rt - rb))
((w > uw - 20)) && w=$((uw - 20))
((h > uh - 20)) && h=$((uh - 20))
x=$((mx + rl + (uw - w) / 2))
y=$((my + rt + (uh - h) / 2))

hyprctl dispatch "hl.dsp.window.float({ action = \"set\", window = \"address:$addr\" })" >/dev/null 2>&1
hyprctl dispatch "hl.dsp.window.resize({ window = \"address:$addr\", x = $w, y = $h })" >/dev/null 2>&1
hyprctl dispatch "hl.dsp.window.move({ window = \"address:$addr\", x = $x, y = $y })" >/dev/null 2>&1

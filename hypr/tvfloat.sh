#!/usr/bin/env bash
# Open a program as a centered floating window of a given size.
# Usage: tvfloat.sh [--pin] [--top <percent>] [--special <name>] <class> <width> <height> <command...>
#   --pin           show it on every workspace (the remote)
#   --top N         full width of the TV screen, N% of the height, at the top (drop-down terminal)
#   --special NAME  put it on a special workspace and show that
# The command must give its window that class (e.g. kitty --class <class>).
#
# Uses the same hyprctl dispatch calls as the SUPER+ALT+F script. Sizes are logical
# pixels. Each run is logged to ~/.cache/hypr-tv/tvfloat.log for troubleshooting.
PIN=""; TOP=""; SPECIAL=""
while :; do
    case "${1:-}" in
        --pin) PIN=1; shift ;;
        --top) TOP=$2; shift 2 ;;
        --special) SPECIAL=$2; shift 2 ;;
        *) break ;;
    esac
done
. "$(dirname "$(readlink -f "$0")")/lib.sh"
cls=$1 w=$2 h=$3
shift 3
log="${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv/tvfloat.log"
mkdir -p "$(dirname "$log")"
exec 2>>"$log"
say() { printf '%s %s\n' "$(date +%T.%N | cut -c1-12)" "$*" >>"$log"; }
say "---- open $cls ${w}x$h: $*"

command -v hyprctl >/dev/null 2>&1 || { setsid -f "$@" </dev/null >/dev/null 2>&1; say "no hyprctl"; exit 0; }
command -v jq >/dev/null 2>&1 || { setsid -f "$@" </dev/null >/dev/null 2>&1; say "no jq"; exit 0; }

# Windows of this class that already exist, so only the new one gets picked.
before=$(hyprctl clients -j 2>/dev/null | jq -c --arg c "$cls" '[.[] | select(.class == $c or .initialClass == $c) | .address]')
[ -n "$before" ] || before='[]'

TVFLOAT_PID=$$ setsid -f "$@" </dev/null >/dev/null 2>&1

# Wait up to 4 s for the new window to be mapped (actually on screen). A float
# command sent before that can be ignored.
addr=""
for _ in $(seq 40); do
    addr=$(hyprctl clients -j 2>/dev/null | jq -r --arg c "$cls" --argjson old "$before" \
        '[.[] | select((.class == $c or .initialClass == $c) and (.mapped != false) and ((.address as $a | $old | index($a)) == null))] | .[0].address // empty')
    [ -n "$addr" ] && break
    sleep 0.1
done
[ -n "$addr" ] || { say "window never appeared"; exit 0; }
say "window $addr"
sleep 0.15

# Center in the usable area of the focused monitor (leaving out the panel).
read -r mx my mw mh rl rt rr rb < <(hyprctl monitors -j 2>/dev/null | jq -r '
    ([.[] | select(.focused)][0] // .[0]) as $m
    | (if (($m.transform // 0) % 2) == 1 then [$m.height, $m.width] else [$m.width, $m.height] end) as $s
    | "\($m.x) \($m.y) \(($s[0] / $m.scale) | floor) \(($s[1] / $m.scale) | floor) \($m.reserved[0] // 0) \($m.reserved[1] // 0) \($m.reserved[2] // 0) \($m.reserved[3] // 0)"')
[[ $mw =~ ^[0-9]+$ ]] || { mx=0; my=0; mw=1920; mh=1080; rl=0; rt=0; rr=0; rb=0; }
uw=$((mw - rl - rr)); uh=$((mh - rt - rb))
if [ -n "$TOP" ]; then
    gap=$(( $(get gaps_out 2>/dev/null || echo 6) + 0 ))
    w=$((uw - 2 * gap)); h=$((mh * TOP / 100))
    x=$((mx + rl + gap)); y=$((my + rt + gap))
else
    ((w > uw - 20)) && w=$((uw - 20))
    ((h > uh - 20)) && h=$((uh - 20))
    x=$((mx + rl + (uw - w) / 2))
    y=$((my + rt + (uh - h) / 2))
fi

d() { local r; r=$(hyprctl dispatch "$1" 2>&1); say "dispatch $1 -> $r"; }
is_floating() {
    [ "$(hyprctl clients -j 2>/dev/null | jq -r --arg a "$addr" '.[] | select(.address == $a) | .floating')" = true ]
}

is_fullscreen() {
    local f
    f=$(hyprctl clients -j 2>/dev/null | jq -r --arg a "$addr" '.[] | select(.address == $a) | (.fullscreen // 0)')
    [ -n "$f" ] && [ "$f" != 0 ] && [ "$f" != false ]
}
# With tabs (SUPER+T), a new window joins the focused group, and floating it would float
# the whole group. Take it out of the group first.
in_group() {
    [ "$(hyprctl clients -j 2>/dev/null | jq -r --arg a "$addr" '.[] | select(.address == $a) | ((.grouped // []) | length)')" -gt 1 ] 2>/dev/null
}
if in_group; then
    say "window joined a tab group; moving it out"
    d "hl.dsp.window.move({ window = \"address:$addr\", out_of_group = true })"
    sleep 0.1
    if in_group; then
        d "hl.dsp.focus({ window = \"address:$addr\" })"
        d 'hl.dsp.window.move({ out_of_group = true })'
        sleep 0.1
    fi
    in_group && { say "FAILED: still in a group; not floating it (that would float the whole group)"; exit 0; }
fi

# (Already floating from a window rule? Still go on: it gets sized and placed beside the panel,
# and pinned / sent to its special workspace, below.)

# New windows can open fullscreen/maximized; Hyprland refuses to float, resize or move
# those ("Window is fullscreen"), so take it out of that state first.
if is_fullscreen; then
    say "window opened fullscreen; leaving fullscreen"
    d "hl.dsp.focus({ window = \"address:$addr\" })"
    d 'hl.dsp.window.fullscreen_state({ internal = 0, client = 0 })'
    sleep 0.1
    is_fullscreen && { d 'hl.dsp.window.fullscreen()'; sleep 0.1; }
    is_fullscreen && say "still fullscreen"
fi

for attempt in 1 2 3; do
    # Focus it, then float the focused window (the form that works on every setup).
    d "hl.dsp.focus({ window = \"address:$addr\" })"
    d 'hl.dsp.window.float({ action = "set" })'
    sleep 0.1
    is_floating && break
    say "not floating yet (attempt $attempt)"
    d "hl.dsp.window.float({ action = \"set\", window = \"address:$addr\" })"
    sleep 0.15
    is_floating && break
done

if is_floating; then
    d "hl.dsp.window.resize({ window = \"address:$addr\", x = $w, y = $h })"
    d "hl.dsp.window.move({ window = \"address:$addr\", x = $x, y = $y })"
    [ -n "$PIN" ] && d "hl.dsp.window.pin({ window = \"address:$addr\", action = \"set\" })"
    if [ -n "$SPECIAL" ]; then
        d "hl.dsp.window.move({ window = \"address:$addr\", workspace = \"special:$SPECIAL\" })"
        sleep 0.1
        shown=$(hyprctl monitors -j 2>/dev/null | jq -r '[.[] | select(.focused)][0].specialWorkspace.name // ""')
        [ "$shown" = "special:$SPECIAL" ] || d "hl.dsp.workspace.toggle_special(\"$SPECIAL\")"
    fi
    say "done: floating ${w}x$h at $x,$y"
else
    say "FAILED: window is still tiled"
fi

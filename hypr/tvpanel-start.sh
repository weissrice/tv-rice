#!/usr/bin/env bash
# Starts (or restarts) the left control panel using the saved settings.
. "$(dirname "$(readlink -f "$0")")/lib.sh"

# Never keep a terminal as stdin, however this was started.
exec </dev/null

# clamp <value> <min> <max> <default>
clamp() {
    if [[ $1 =~ ^[0-9]{1,3}$ ]] && ((10#$1 >= $2 && 10#$1 <= $3)); then echo $((10#$1)); else echo "$4"; fi
}
cols=$(clamp "$(get panel_cols)" 20 60 30)
font=$(clamp "$(get panel_font)" 6 20 9)

# Stop any running panel first, so a settings change replaces the panel instead
# of adding a second one. Match both the panel's script and its window class.
pkill -f -- "$DIR/tvpanel\.sh" 2>/dev/null
pkill -f -- "--class[= ]tvpanel" 2>/dev/null
for _ in 1 2 3 4 5 6 7 8 9 10; do
    pgrep -f -- "$DIR/tvpanel\.sh" >/dev/null 2>&1 || break
    sleep 0.2
done
# Anything still alive after 2 seconds gets a hard stop.
pkill -9 -f -- "$DIR/tvpanel\.sh" 2>/dev/null

# Hidden (SUPER+P): no window, just the invisible part that keeps timers, the sleep timer and
# "no signal" working.
if [ "$(get panel_hidden)" = yes ]; then
    exec setsid "$DIR/tvpanel.sh" --headless >/dev/null 2>&1
fi

# Panel colors from the rice theme, on top of your kitty.conf (fonts kept).
theme="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-kitty.conf"
[ -r "$theme" ] || "$DIR/tvtheme.sh" kitty
conf=()
user="${XDG_CONFIG_HOME:-$HOME/.config}/kitty/kitty.conf"
[ -r "$user" ] && conf+=(-c "$user")
[ -r "$theme" ] && conf+=(-c "$theme")

exec kitten panel --edge=left "${conf[@]}" \
    --columns="$cols" \
    --class=tvpanel \
    -o font_size="$font" \
    "$DIR/tvpanel.sh"

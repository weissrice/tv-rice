#!/usr/bin/env bash
# Hide / show the left panel (SUPER+P). Hidden, the TV screen gets the whole monitor; timers,
# the sleep timer and "no signal" keep working in the background. Remembered across logins.
. "$(dirname "$(readlink -f "$0")")/lib.sh"
exec </dev/null >/dev/null 2>&1

# One toggle at a time (a double press would race two panel restarts).
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-panel-toggle.lock"
flock -n 9 || exit 0

if [ "$(get panel_hidden)" = yes ]; then put panel_hidden no; else put panel_hidden yes; fi
# (9>&-: what's started here must not inherit the lock. The hidden panel and the wallpaper keep
# running, so they'd hold it forever and every later SUPER+P would think a toggle is running.)
"$DIR/tvfx.sh" nosignal off 9>&-       # the new panel part decides again in a moment
setsid -f "$DIR/tvpanel-start.sh" 9>&-

# Wait until the screen space matches (panel gone / panel back), then refit the wallpaper.
for _ in $(seq 40); do
    l=$(hyprctl monitors -j 2>/dev/null | jq -r '[.[] | .reserved[0]] | max // 0' 2>/dev/null)
    if [ "$(get panel_hidden)" = yes ]; then [ "${l:-0}" = 0 ] && break
    else [ "${l:-0}" != 0 ] && break; fi
    sleep 0.1
done
"$DIR/tvapply.sh" fit 9>&-

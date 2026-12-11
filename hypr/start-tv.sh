#!/bin/sh
# Starts the TV session. The login screen entry runs this (a plain path: login screens often
# don't handle quotes or $HOME in their Exec= line). From a TTY you can run it too.
# What happens is written to ~/.cache/hypr-tv/session.log.
cfg="$HOME/.config/hypr-tv/hyprland.lua"
log="${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv/session.log"
mkdir -p "$(dirname "$log")"
[ -f "$log" ] && tail -n 400 "$log" > "$log.old" 2>/dev/null && mv -f "$log.old" "$log"   # keep it short
echo "== $(date '+%F %T') starting the TV session" >> "$log"

if [ ! -f "$cfg" ]; then
    echo "missing $cfg (run install.sh)" >> "$log"
    exit 1
fi
if command -v start-hyprland >/dev/null 2>&1; then
    exec start-hyprland -- --config "$cfg" >> "$log" 2>&1
else
    exec Hyprland --config "$cfg" >> "$log" 2>&1
fi

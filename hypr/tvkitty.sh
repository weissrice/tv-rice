#!/usr/bin/env bash
# kitty with the TV rice colors on top of your own kitty.conf (fonts and settings kept).
# Used for the terminal, the drop-down and every popup. "Matching colors" in settings
# turns the colors off for your own terminals (the popups always match).
. "$(dirname "$(readlink -f "$0")")/lib.sh"
RT="${XDG_RUNTIME_DIR:-/tmp}"
theme="$RT/hypr-tv-kitty.conf"
[ -r "$theme" ] || "$DIR/tvtheme.sh" kitty
args=()
if [ "${1:-}" = --mine ]; then           # your own terminal: only if the setting is on
    shift
    [ "$(get theme_terms)" = no ] && exec kitty "$@"
fi
user="${XDG_CONFIG_HOME:-$HOME/.config}/kitty/kitty.conf"
[ -r "$user" ] && args+=(--config "$user")
args+=(--config "$theme")
exec kitty "${args[@]}" "$@"

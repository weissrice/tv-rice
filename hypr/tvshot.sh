#!/usr/bin/env bash
# Screenshot helper. Usage: tvshot.sh [--full] [--edit]
# Saves to ~/Pictures/Screenshots and copies the image to the clipboard.
pics=$(xdg-user-dir PICTURES 2>/dev/null); [ -d "$pics" ] || pics="${XDG_PICTURES_DIR:-$HOME/Pictures}"
dir="$pics/Screenshots"        # (same folder as the capture menu)
mkdir -p "$dir"
f="$dir/$(date +%Y%m%d-%H%M%S).png"
full=""
edit=""
for a in "$@"; do
    case "$a" in
        --full) full=1 ;;
        --edit) edit=1 ;;
    esac
done

if [ -n "$full" ]; then
    # The monitor you're on (like the capture menu), not every monitor glued together.
    out=$(hyprctl monitors -j 2>/dev/null | jq -r '[.[] | select(.focused)][0].name // empty' 2>/dev/null)
    if [ -n "$out" ]; then grim -o "$out" "$f" || exit 1; else grim "$f" || exit 1; fi
else
    g=$(slurp) || exit 0
    grim -g "$g" "$f" || exit 1
fi

if [ -n "$edit" ] && command -v swappy >/dev/null 2>&1; then
    swappy -f "$f" -o "$f"
fi

wl-copy < "$f"
command -v notify-send >/dev/null 2>&1 && notify-send "Screenshot saved" "$f"

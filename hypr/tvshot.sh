#!/usr/bin/env bash
# Screenshot helper. Usage: tvshot.sh [--full] [--edit]
# Saves to ~/Pictures/Screenshots and copies the image to the clipboard.
dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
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
    grim "$f" || exit 1
else
    g=$(slurp) || exit 0
    grim -g "$g" "$f" || exit 1
fi

if [ -n "$edit" ] && command -v swappy >/dev/null 2>&1; then
    swappy -f "$f" -o "$f"
fi

wl-copy < "$f"
command -v notify-send >/dev/null 2>&1 && notify-send "Screenshot saved" "$f"

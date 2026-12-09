#!/usr/bin/env bash
# Logs what media players report, twice a second for 15 seconds.
# Play something, run this, and share the output if the panel's progress looks wrong.
out="${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv/media-debug.txt"
mkdir -p "$(dirname "$out")"
{
    echo "players: $(playerctl -l 2>/dev/null | tr '\n' ' ')"
    for _ in $(seq 30); do
        playerctl -a metadata --format '{{playerInstance}} | {{status}} | len={{mpris:length}} | pos={{position}} | {{title}}' 2>&1
        echo "--- $(date +%T.%N | cut -c1-12)"
        sleep 0.5
    done
} | tee "$out"
echo
echo "Saved to $out"

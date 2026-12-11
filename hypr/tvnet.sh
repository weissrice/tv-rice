#!/usr/bin/env bash
# Network popup (SUPER+N or click NET in the panel).
# Waits for tvfloat.sh to finish floating/resizing before starting nmtui,
# because nmtui (libnewt) reads the terminal size once at startup and clips
# if the window grows afterward.
command -v nmtui >/dev/null 2>&1 || { echo "nmtui isn't installed (networkmanager)."; read -rsn1; exit 0; }

pid_alive() {
    local s
    if [ -r "/proc/$1/stat" ]; then
        read -r s < "/proc/$1/stat" || return 1
        s=${s##*\) }
        [ "${s%% *}" != Z ]
    else
        kill -0 "$1" 2>/dev/null
    fi
}

if [ -n "${TVFLOAT_PID:-}" ]; then
    init=$(stty size 2>/dev/null)
    # Wait for tvfloat.sh to finish floating and resizing the window (up to 5 s).
    for _ in $(seq 100); do
        pid_alive "$TVFLOAT_PID" || break
        sleep 0.05
    done
    # Give kitty a moment to apply Hyprland's resize to the PTY.
    for _ in $(seq 6); do
        cur=$(stty size 2>/dev/null)
        if [ -n "$cur" ] && [ "$cur" != "$init" ]; then
            sleep 0.05
            break
        fi
        sleep 0.05
    done
fi

exec nmtui

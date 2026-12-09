#!/usr/bin/env bash
# TV effects, done by briefly swapping Hyprland's screen shader with `hyprctl eval`.
#   tvfx.sh static    channel-change static (if enabled in settings)
#   tvfx.sh lock      "TV off" animation, then the lock screen (animation if enabled)
#   tvfx.sh restore   put the normal shader back (OLED / CRT / none)
. "$(dirname "$(readlink -f "$0")")/lib.sh"
exec </dev/null
SH="$DIR/shaders"

# The normal shader for the current settings (same rule as hyprland.lua).
base_shader() {
    local o c
    o=$(get oled); c=$(get crt)
    if [ "$c" = yes ] && [ "$o" = yes ]; then echo "$SH/crt-oled.frag"
    elif [ "$c" = yes ]; then echo "$SH/crt.frag"
    elif [ "$o" = yes ]; then echo "$SH/oled.frag"
    else echo ""
    fi
}

set_shader() { # set_shader <path or empty>; returns 0 if Hyprland accepted it
    local r
    r=$(hyprctl eval "hl.config({ decoration = { screen_shader = \"$1\" } })" 2>&1)
    [ "$r" = ok ]
}

restore() {
    local b
    b=$(base_shader)
    # An empty path turns the shader off; if this Hyprland doesn't accept that,
    # use a shader that changes nothing.
    set_shader "$b" || set_shader "$SH/passthrough.frag"
}

# Only one effect at a time; a second request while one is playing is dropped.
lockf="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-fx.lock"
exec 9>"$lockf"

case "${1:-}" in
    static)
        [ "$(get static)" = yes ] || exit 0
        flock -n 9 || exit 0
        trap restore EXIT
        set_shader "$SH/static1.frag" || exit 0
        sleep 0.05
        set_shader "$SH/static2.frag"
        sleep 0.05
        set_shader "$SH/static1.frag"
        sleep 0.04
        ;;
    lock)
        pgrep -x hyprlock >/dev/null 2>&1 && exit 0
        lock=(hyprlock -c "$DIR/hyprlock.conf")
        if [ "$(get lockanim)" = yes ] && flock -n 9; then
            trap restore EXIT
            if set_shader "$SH/tvoff1.frag"; then
                sleep 0.07
                set_shader "$SH/tvoff2.frag"; sleep 0.09
                set_shader "$SH/tvoff3.frag"; sleep 0.12
                set_shader "$SH/black.frag"
            fi
            # Start the lock screen, then bring the normal shader back underneath it.
            "${lock[@]}" &
            sleep 0.35
            restore
            trap - EXIT
            wait
        else
            exec "${lock[@]}"
        fi
        ;;
    restore)
        restore
        ;;
    *)
        echo "Usage: $0 static|lock|restore"
        exit 2
        ;;
esac

#!/usr/bin/env bash
# TV effects, done by briefly swapping Hyprland's screen shader with `hyprctl eval`.
#   tvfx.sh switch N  switch to channel N (or e+1 / e-1) with the channel-change static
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

# Static frames are generated per use: the left panel keeps its normal look and only the
# "TV screen" to the right of it gets static. CUT is where the panel ends (0..1 of the width),
# or 0 (whole screen) when the channel being left or entered has a fullscreen window.
panel_cut() { # where the panel ends, 0..1 of the screen width
    hyprctl monitors -j 2>/dev/null | jq -r '([.[] | select(.focused)][0] // .[0]) as $m
        | (($m.reserved[0] // 0) / ($m.width / $m.scale))' 2>/dev/null \
        | awk '{ v = $1 + 0; if (v < 0 || v > 0.9) v = 0; printf "%.5f", v }'
}

has_fullscreen() { # the focused channel has a fullscreen window (e.g. a video)
    [ "$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.hasfullscreen // false' 2>/dev/null)" = true ]
}

static_frame() { # static_frame <seed> <cut> <out>
    local o=false c=false
    [ "$(get oled)" != no ] && o=true
    [ "$(get crt)" = yes ] && c=true
    {
        printf '%s\n' "#version 300 es" "precision highp float;" "in vec2 v_texcoord;" "uniform sampler2D tex;" "out vec4 fragColor;"
        cat "$SH/fx-common.glsl"
        printf 'const float CUT = %s;\nconst bool USE_OLED = %s;\nconst bool USE_CRT = %s;\n' "$2" "$o" "$c"
        printf 'float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233)) + %s) * 43758.5453); }\n' "$1"
        printf '%s\n' \
            'void main() {' \
            '    vec4 c = texture(tex, v_texcoord);' \
            '    vec3 v = c.rgb;' \
            '    if (USE_OLED) v = oled(v);' \
            '    if (USE_CRT) v = crt(v, v_texcoord);' \
            '    if (v_texcoord.x >= CUT) {' \
            '        float n = h(floor(gl_FragCoord.xy / 2.0));' \
            "        float band = 0.85 + 0.15 * sin(gl_FragCoord.y * 0.05 + $1 * 3.0);" \
            '        v = mix(v * 0.30, vec3(n * band), 0.78);' \
            '    }' \
            '    fragColor = vec4(v, c.a);' \
            '}'
    } > "$3"
}

# Only one effect at a time; a second request while one is playing is dropped.
lockf="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-fx.lock"
exec 9>"$lockf"

case "${1:-}" in
    switch)
        ws=${2:-}
        [[ $ws =~ ^([0-9]+|e[+-][0-9]+)$ ]] || exit 2
        if [[ $ws =~ ^[0-9]+$ ]]; then target=$ws; else target="\"$ws\""; fi
        go() { hyprctl dispatch "hl.dsp.focus({ workspace = $target })" >/dev/null 2>&1; }
        # Static off, or another effect already playing: just switch.
        if [ "$(get static)" != yes ] || ! flock -n 9; then go; exit 0; fi
        # Prepare both versions before switching, so the static shows up at once.
        cut=$(panel_cut); [ -n "$cut" ] || cut=0.00000
        rt="${XDG_RUNTIME_DIR:-/tmp}"
        static_frame 1.37 "$cut" "$rt/hypr-tv-static1.frag"; static_frame 7.91 "$cut" "$rt/hypr-tv-static2.frag"
        static_frame 1.37 0.00000 "$rt/hypr-tv-static1-full.frag"; static_frame 7.91 0.00000 "$rt/hypr-tv-static2-full.frag"
        leaving_fs=""; has_fullscreen && leaving_fs=1
        go
        # The switch is done when hyprctl returns, so this sees the new channel.
        sfx=""
        if [ -n "$leaving_fs" ] || has_fullscreen; then sfx="-full"; fi
        f1="$rt/hypr-tv-static1$sfx.frag"; f2="$rt/hypr-tv-static2$sfx.frag"
        trap restore EXIT
        set_shader "$f1" || exit 0
        sleep 0.05
        set_shader "$f2"
        sleep 0.05
        set_shader "$f1"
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
        echo "Usage: $0 switch <channel>|lock|restore"
        exit 2
        ;;
esac

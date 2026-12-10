#!/usr/bin/env bash
# TV effects. Everything here works by swapping Hyprland's screen shader (hyprctl eval).
#
#   tvfx.sh switch N        switch to channel N (or e+1 / e-1) with static and/or the channel number
#   tvfx.sh osd volume      show the volume bar          tvfx.sh osd brightness   brightness bar
#   tvfx.sh nosignal on|off "no signal" picture on an empty channel (the panel calls this)
#   tvfx.sh lock            "TV off" animation, lock screen, then "TV on" after unlocking
#   tvfx.sh boot            "TV on" animation (at login)
#   tvfx.sh restore         put the normal shader back
#
# Several effects can be visible at once (static + channel number + volume bar), so one
# background runner ("tvfx.sh run") owns the shader. Requests just write a small state file
# and make sure the runner is going; the runner builds one combined shader whenever the
# picture should change, and exits (restoring the normal shader) when nothing is showing.
. "$(dirname "$(readlink -f "$0")")/lib.sh"

ns_mode() { # "auto": the "no signal" picture only when there's no wallpaper to look at
    local m wp
    m=$(get nosignal)
    if [ "$m" = auto ]; then
        wp=$(get wallpaper); wp=${wp/#\~/$HOME}
        if [ -n "$wp" ] && [ -f "$wp" ]; then m=off; else m=logo; fi
    fi
    echo "$m"
}
exec </dev/null
SH="$DIR/shaders"
RT="${XDG_RUNTIME_DIR:-/tmp}"
FXD="$RT/hypr-tv-fx"
mkdir -p "$FXD"
SELF=$(readlink -f "$0")
now_us() { echo $(( ${EPOCHREALTIME//[.,]/} )); }

# ------------------------------------------------------------------ normal shader
base_shader() {
    local o c
    o=$(get oled); c=$(get crt)
    if [ "$c" = yes ] && [ "$o" != no ]; then echo "$SH/crt-oled.frag"
    elif [ "$c" = yes ]; then echo "$SH/crt.frag"
    elif [ "$o" != no ]; then echo "$SH/oled.frag"
    else echo ""
    fi
}
set_shader() { [ "$(hyprctl eval "hl.config({ decoration = { screen_shader = \"$1\" } })" 2>&1)" = ok ]; }
restore() { set_shader "$(base_shader)" || set_shader "$SH/passthrough.frag"; }

# ------------------------------------------------------------------ screen facts
monitor_info() { # -> "<phys width> <phys height> <panel edge 0..1>"
    hyprctl monitors -j 2>/dev/null | jq -r '([.[] | select(.focused)][0] // .[0]) as $m
        | (if (($m.transform // 0) % 2) == 1 then [$m.height, $m.width] else [$m.width, $m.height] end) as $s
        | "\($s[0]) \($s[1]) \(($m.reserved[0] // 0) / ($s[0] / $m.scale))"' 2>/dev/null \
        | awk '{ c = $3 + 0; if (c < 0 || c > 0.9) c = 0; if ($1 + 0 < 100) { print "1920 1080 0.00000"; exit }
                 printf "%d %d %.5f\n", $1, $2, c }'
}
has_fullscreen() { [ "$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.hasfullscreen // false' 2>/dev/null)" = true ]; }

st_set() { printf '%s\n' "$2" > "$FXD/$1"; }
st_get() { local v=""; [ -r "$FXD/$1" ] && read -r v < "$FXD/$1"; printf '%s' "$v"; }

ensure_runner() { setsid -f "$SELF" run </dev/null >/dev/null 2>&1; }

# ------------------------------------------------------------------ shader builder
codes() { # codes <text> -> comma list of glyph codes (A-Z 0-9 space - . : %)
    local t=${1^^} i ch out=""
    for ((i = 0; i < ${#t}; i++)); do
        ch=${t:i:1}
        case "$ch" in
            [0-9]) out+="$ch," ;;
            [A-Z]) out+="$(( $(printf '%d' "'$ch") - 55 ))," ;;
            -) out+="37," ;; .) out+="38," ;; :) out+="39," ;; %) out+="40," ;;
            *) out+="36," ;;
        esac
    done
    printf '%s' "${out%,}"
}

# text_fn <name> <text> <x> <y> <scale>: GLSL function returning 1 where the text has a pixel
text_fn() {
    local c n
    c=$(codes "$2"); [ -n "$c" ] || c=36
    n=$(awk -F, '{print NF}' <<<"$c")
    cat <<EOF
const int T_$1[$n] = int[$n]($c);
float txt_$1(vec2 p) {
    vec2 l = (p - vec2($3, $4)) / $5;
    if (l.x < 0.0 || l.y < 0.0 || l.y >= 7.0) return 0.0;
    int ci = int(floor(l.x / 6.0));
    if (ci >= $n) return 0.0;
    int cx = int(floor(l.x)) - ci * 6;
    if (cx > 4) return 0.0;
    return glyphPix(T_$1[ci], ivec2(cx, int(floor(l.y))));
}
EOF
}

f() { awk "BEGIN { printf \"%.3f\", $1 }"; }   # float literal from a numeric expression (e.g. 242/255)

# build <out file>: one shader for everything that should be on screen right now
build() {
    local out=$1 W H CUT
    read -r W H CUT <<<"$(st_get mon)"
    [ -n "$W" ] || { W=1920; H=1080; CUT=0.0; }
    local accent
    accent=$(get accent)
    local AR AG AB
    AR=$(f "$(( 0x${accent:0:2} ))/255"); AG=$(f "$(( 0x${accent:2:2} ))/255"); AB=$(f "$(( 0x${accent:4:2} ))/255")
    local oled=false crt=false flip=false
    [ "$(get oled)" != no ] && oled=true
    [ "$(get crt)" = yes ] && crt=true
    [ "$(get osd_flip)" = yes ] && flip=true

    local body="" defs=""
    # --- no signal (replaces the empty background of the TV screen)
    if [ "$NS" = 1 ]; then
        local mode bgx nsx nsy
        mode=$(ns_mode)
        nsx=$(st_get ns_x); nsy=$(st_get ns_y); [ -n "$nsx" ] || { nsx=0.5; nsy=0.5; }
        local S=$(( H / 120 )); ((S < 4)) && S=4
        local tw=$(( (9 * 6 - 1) * S )) th=$(( 7 * S ))
        local tvx=$(awk -v c="$CUT" -v w="$W" 'BEGIN{printf "%d", c*w}')
        local px py
        px=$(awk -v a="$nsx" -v x0="$tvx" -v w="$W" -v tw="$tw" 'BEGIN{printf "%.1f", x0 + 40 + a*(w - x0 - tw - 80)}')
        py=$(awk -v a="$nsy" -v h="$H" -v th="$th" 'BEGIN{printf "%.1f", 40 + a*(h - th - 80)}')
        defs+=$(text_fn NS "NO SIGNAL" "$px" "$py" "$S.0")$'\n'
        defs+="const vec3 BG = vec3(14.0, 11.0, 9.0) / 255.0;"$'\n'
        if [ "$mode" = bars ]; then
            defs+='vec3 nosig(vec2 uv, vec2 p) {
    float x = (uv.x - CUT) / (1.0 - CUT);
    vec3 col;
    if (uv.y < 0.72) {
        int i = int(floor(x * 7.0));
        col = i == 0 ? vec3(0.75) : i == 1 ? vec3(0.75, 0.75, 0.0) : i == 2 ? vec3(0.0, 0.75, 0.75) :
              i == 3 ? vec3(0.0, 0.75, 0.0) : i == 4 ? vec3(0.75, 0.0, 0.75) : i == 5 ? vec3(0.75, 0.0, 0.0) : vec3(0.0, 0.0, 0.75);
    } else if (uv.y < 0.80) {
        int i = int(floor(x * 7.0));
        col = (i % 2 == 0) ? vec3(0.0, 0.0, 0.75 * float(i == 0 || i == 2 || i == 4 || i == 6)) : vec3(0.08);
        if (i == 1 || i == 3 || i == 5) col = vec3(0.08);
    } else {
        col = x < 0.18 ? vec3(0.0, 0.13, 0.3) : x < 0.36 ? vec3(1.0) : x < 0.54 ? vec3(0.2, 0.0, 0.42) : vec3(0.06);
    }
    float t = txt_NS(p);
    vec2 bmin = vec2('"$px"' - 24.0, '"$py"' - 18.0), bmax = vec2('"$px"' + '"$tw"'.0 + 24.0, '"$py"' + '"$th"'.0 + 18.0);
    if (all(greaterThan(p, bmin)) && all(lessThan(p, bmax))) col = mix(col, vec3(0.0), 0.85);
    return mix(col, vec3(0.95), t);
}'$'\n'
        else
            defs+='vec3 nosig(vec2 uv, vec2 p) {
    float t = txt_NS(p);
    return mix(vec3(0.015), vec3(0.85), t);
}'$'\n'
        fi
        body+='    if (uv.x >= CUT && all(lessThan(abs(c.rgb - BG), vec3(2.5 / 255.0)))) v = nosig(uv, p);'$'\n'
    fi

    body+='    if (USE_OLED) v = oled(v);'$'\n''    if (USE_CRT) v = crt(v, uv);'$'\n'

    # --- static
    if [ -n "$STATIC_SEED" ]; then
        local scut=$CUT
        [ "$(st_get static_full)" = 1 ] && scut=0.0
        defs+="float h(vec2 q) { return fract(sin(dot(q, vec2(12.9898, 78.233)) + $STATIC_SEED) * 43758.5453); }"$'\n'
        body+="    if (uv.x >= $(f "$scut")) {
        float n = h(floor(gl_FragCoord.xy / 2.0));
        float band = 0.85 + 0.15 * sin(gl_FragCoord.y * 0.05 + $STATIC_SEED * 3.0);
        v = mix(v * 0.30, vec3(n * band), 0.78);
    }"$'\n'
    fi

    # --- volume / brightness bar (bottom middle of the TV screen, old-TV green)
    if [ -n "$BAR" ]; then
        local kind val muted
        IFS='|' read -r kind val muted <<<"$BAR"
        local S=$(( H / 216 )); ((S < 3)) && S=3
        local segs=20 sw=$(( S * 5 )) sg=$(( S * 2 ))
        local bw=$(( segs * sw + (segs - 1) * sg )) bh=$(( S * 7 ))
        local x0 y0 lbl="$kind"
        [ "$muted" = 1 ] && lbl="MUTE"
        x0=$(awk -v c="$CUT" -v w="$W" -v bw="$bw" 'BEGIN{x = c*w; printf "%.1f", x + (w - x - bw) / 2}')
        y0=$(( H - H / 9 ))
        local ly=$(( y0 - 7 * S - 3 * S ))
        local vtxt="$val"
        defs+=$(text_fn BL "$lbl" "$x0" "$ly" "$S.0")$'\n'
        defs+=$(text_fn BV "$vtxt" "$(awk -v x="$x0" -v bw="$bw" -v s="$S" -v n="${#vtxt}" 'BEGIN{printf "%.1f", x + bw - (n*6-1)*s}')" "$ly" "$S.0")$'\n'
        local fill
        fill=$(awk -v v="$val" -v n="$segs" -v m="$muted" 'BEGIN{ if (m == 1) v = 0; printf "%d", int(v / 100 * n + 0.5) }')
        local on="vec3(0.42, 0.85, 0.35)" lc="vec3(0.42, 0.85, 0.35)"
        [ "$muted" = 1 ] && lc="vec3(0.9, 0.32, 0.32)"
        body+="    {
        vec2 q = p - vec2($x0, $y0.0);
        vec2 bmin = vec2($x0 - $(( S * 4 )).0, $ly.0 - $(( S * 3 )).0), bmax = vec2($x0 + $bw.0 + $(( S * 4 )).0, $y0.0 + $bh.0 + $(( S * 3 )).0);
        if (all(greaterThan(p, bmin)) && all(lessThan(p, bmax))) v = mix(v, vec3(0.0), 0.62);
        if (q.y >= 0.0 && q.y < $bh.0 && q.x >= 0.0 && q.x < $bw.0) {
            int i = int(floor(q.x / $(( sw + sg )).0));
            float inSeg = step(mod(q.x, $(( sw + sg )).0), $sw.0 - 0.5);
            vec3 sc = i < $fill ? $on : vec3(0.12, 0.24, 0.12);
            v = mix(v, sc, inSeg);
        }
        float t = max(txt_BL(p), txt_BV(p));
        float sh = max(txt_BL(p - vec2($S.0 * 0.6)), txt_BV(p - vec2($S.0 * 0.6)));
        v = mix(v, vec3(0.0), sh * 0.8);
        v = mix(v, $lc, t);
    }"$'\n'
    fi

    # --- channel number
    if [ -n "$OSD" ]; then
        local num name
        IFS='|' read -r num name <<<"$OSD"
        local size pos
        size=$(get osd_size); pos=$(get osd_pos)
        local S=$(( H / 180 ))
        case "$size" in medium) S=$(( H / 120 )) ;; large) S=$(( H / 80 )) ;; esac
        ((S < 3)) && S=3
        local S2=$(( S * 3 / 5 )); ((S2 < 2)) && S2=2
        local t1="CH $num"
        local w1=$(( (${#t1} * 6 - 1) * S )) w2=0
        [ -n "$name" ] && w2=$(( (${#name} * 6 - 1) * S2 ))
        local bw=$(( (w1 > w2 ? w1 : w2) + 4 * S )) bh=$(( 7 * S + 4 * S ))
        [ -n "$name" ] && bh=$(( bh + 7 * S2 + 2 * S ))
        local ocut=$CUT
        [ "$(st_get static_full)" = 1 ] && ocut=0.0
        local m=$(( H / 30 )) bx by
        local tvx
        tvx=$(awk -v c="$ocut" -v w="$W" 'BEGIN{printf "%d", c*w}')
        case "$pos" in
            top-left)     bx=$(( tvx + m )); by=$m ;;
            bottom-left)  bx=$(( tvx + m )); by=$(( H - m - bh )) ;;
            bottom-right) bx=$(( W - m - bw )); by=$(( H - m - bh )) ;;
            *)            bx=$(( W - m - bw )); by=$m ;;
        esac
        defs+=$(text_fn O1 "$t1" "$(( bx + 2 * S )).0" "$(( by + 2 * S )).0" "$S.0")$'\n'
        local nametest="0.0"
        if [ -n "$name" ]; then
            defs+=$(text_fn O2 "$name" "$(( bx + 2 * S )).0" "$(( by + 2 * S + 7 * S + 2 * S )).0" "$S2.0")$'\n'
            nametest="txt_O2(p)"
        fi
        body+="    {
        vec2 bmin = vec2($bx.0, $by.0), bmax = vec2($(( bx + bw )).0, $(( by + bh )).0);
        if (all(greaterThan(p, bmin)) && all(lessThan(p, bmax))) v = mix(v, vec3(0.0), 0.55);
        float sh = max(txt_O1(p - vec2($S.0 * 0.5)), 0.0);
        v = mix(v, vec3(0.0), sh * 0.8);
        v = mix(v, vec3($AR, $AG, $AB), txt_O1(p));
        v = mix(v, vec3(0.85, 0.80, 0.74), $nametest);
    }"$'\n'
    fi

    {
        printf '%s\n' "#version 300 es" "precision highp float;" "in vec2 v_texcoord;" "uniform sampler2D tex;" "out vec4 fragColor;"
        cat "$SH/fx-common.glsl" "$SH/font.glsl"
        printf 'const vec2 RES = vec2(%s.0, %s.0);\nconst float CUT = %s;\n' "$W" "$H" "$(f "$CUT")"
        printf 'const bool USE_OLED = %s;\nconst bool USE_CRT = %s;\nconst bool FLIP = %s;\n' "$oled" "$crt" "$flip"
        printf '%s\n' "$defs"
        printf '%s\n' 'void main() {' '    vec2 uv = v_texcoord;' '    vec2 p = uv * RES;' '    if (FLIP) p.y = RES.y - p.y;' \
            '    vec4 c = texture(tex, uv);' '    vec3 v = c.rgb;'
        printf '%s' "$body"
        printf '%s\n' '    fragColor = vec4(clamp(v, 0.0, 1.0), c.a);' '}'
    } > "$out"
}

# ------------------------------------------------------------------ runner
run() {
    exec 8>"$RT/hypr-tv-fx.run"
    flock -n 8 || exit 0
    local last="" n=0 t STATIC_SEED OSD BAR NS key out tick ns_cached="" ns_at=0
    trap 'restore; exit 0' TERM INT
    while :; do
        t=$(now_us)
        STATIC_SEED=""; OSD=""; BAR=""; NS=""
        (( t < $(st_get static_until || echo 0) + 0 )) 2>/dev/null && STATIC_SEED=$(( (t / 50000) % 2 == 0 ? 137 : 791 ))
        [ -n "$STATIC_SEED" ] && STATIC_SEED="${STATIC_SEED:0:1}.${STATIC_SEED:1}"
        (( t < $(st_get osd_until || echo 0) + 0 )) 2>/dev/null && OSD=$(st_get osd_text)
        (( t < $(st_get bar_until || echo 0) + 0 )) 2>/dev/null && BAR=$(st_get bar)
        # (the "no signal" setting is read again every 5 s, not on every wake-up)
        if ((t - ns_at > 5000000)); then ns_cached=$(ns_mode); ns_at=$t; fi
        [ "$(st_get nosignal)" = 1 ] && [ "$ns_cached" != off ] && NS=1
        if [ -z "$STATIC_SEED$OSD$BAR$NS" ]; then
            restore
            exit 0
        fi
        # Move the "no signal" plaque every few seconds, like an idle TV.
        if [ -n "$NS" ]; then
            tick=$(( t / 4000000 ))
            if [ "$(st_get ns_tick)" != "$tick" ]; then
                st_set ns_tick "$tick"
                st_set ns_x "$(awk -v s="$tick" 'BEGIN{x = (sin(s * 1.7) + 1) / 2; printf "%.3f", x}')"
                st_set ns_y "$(awk -v s="$tick" 'BEGIN{y = (cos(s * 1.1) + 1) / 2; printf "%.3f", y}')"
            fi
        fi
        key="$STATIC_SEED|$(st_get static_full)|$OSD|$BAR|$NS|$(st_get ns_tick)|$(st_get mon)"
        if [ "$key" != "$last" ]; then
            n=$(( (n + 1) % 4 ))
            out="$FXD/frame-$n.frag"
            build "$out"
            set_shader "$out"
            last=$key
        fi
        if [ -n "$STATIC_SEED$OSD$BAR" ]; then sleep 0.04; else sleep 0.25; fi
    done
}

# ------------------------------------------------------------------ requests
cmd_switch() {
    local ws=$1 target
    [[ $ws =~ ^([0-9]+|e[+-][0-9]+)$ ]] || exit 2
    if [[ $ws =~ ^[0-9]+$ ]]; then target=$ws; else target="\"$ws\""; fi
    local st osd
    st=$(get static); osd=$(get osd)
    if [ "$st" != yes ] && [ "$osd" = no ]; then
        hyprctl dispatch "hl.dsp.focus({ workspace = $target })" >/dev/null 2>&1
        exit 0
    fi
    st_set mon "$(monitor_info)"
    local leaving=0
    has_fullscreen && leaving=1
    local t
    t=$(now_us)
    # Show the static straight away (it covers the switch), then switch underneath it.
    if [ "$st" = yes ]; then
        st_set static_full "$leaving"
        st_set static_until $(( t + 230000 ))   # includes ~70 ms for the runner to start
        ensure_runner
    fi
    hyprctl dispatch "hl.dsp.focus({ workspace = $target })" >/dev/null 2>&1
    local full=$leaving
    has_fullscreen && full=1
    st_set static_full "$full"
    if [ "$osd" != no ]; then
        local id name=""
        id=$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id // empty')
        if [[ $id =~ ^[0-9]+$ ]]; then
            name=$(tr ';' '\n' <<<"$(get ws_names)" | sed -n "s/^$id=//p" | head -1)
            st_set osd_text "$(printf '%02d' "$id")|${name:0:16}"
            st_set osd_until $(( $(now_us) + 1300000 ))
        fi
    fi
    ensure_runner
}

cmd_osd() {
    [ "$(get vol_osd)" != no ] || exit 0
    local kind=$1 val=0 muted=0 r
    case "$kind" in
        volume)
            r=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)
            val=$(awk '{ printf "%d", $2 * 100 + 0.5 }' <<<"$r")
            [[ $r == *MUTED* ]] && muted=1
            st_set bar "VOLUME|$val|$muted" ;;
        brightness)
            val=$(brightnessctl -m 2>/dev/null | awk -F, '{ gsub("%", "", $4); print $4 + 0 }')
            st_set bar "BRIGHTNESS|${val:-0}|0" ;;
        *) exit 2 ;;
    esac
    [ -s "$FXD/mon" ] || st_set mon "$(monitor_info)"
    st_set bar_until $(( $(now_us) + 1400000 ))
    ensure_runner
}

cmd_nosignal() {
    if [ "$1" = on ] && [ "$(ns_mode)" != off ]; then
        st_set mon "$(monitor_info)"
        st_set nosignal 1
        ensure_runner
    else
        st_set nosignal 0
    fi
}

play_on() { # "TV on": dot -> line -> squashed picture -> normal
    set_shader "$SH/black.frag" || return
    sleep 0.08
    set_shader "$SH/tvoff3.frag"; sleep 0.10
    set_shader "$SH/tvoff2.frag"; sleep 0.08
    set_shader "$SH/tvoff1.frag"; sleep 0.07
    restore
}

cmd_lock() {
    pgrep -x hyprlock >/dev/null 2>&1 && exit 0
    # One lock sequence at a time (a held key or a double press would start several).
    exec 8>"$RT/hypr-tv-lock.lock"
    flock -n 8 || exit 0
    local anim i
    anim=$(get lockanim)
    # The lock animation takes over the screen: stop the runner first, and wait until it's
    # gone (its exit handler restores the normal shader, which would cut the animation).
    pkill -f -- "$SELF run" 2>/dev/null
    for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -f -- "$SELF run" >/dev/null 2>&1 || break; sleep 0.05; done
    "$DIR/tvtheme.sh" hyprlock >/dev/null 2>&1
    local lock=(hyprlock -c "$RT/hypr-tv-hyprlock.conf")
    [ -r "$RT/hypr-tv-hyprlock.conf" ] || lock=(hyprlock -c "$DIR/hyprlock.conf")
    if [ "$anim" != no ]; then
        if set_shader "$SH/tvoff1.frag"; then
            sleep 0.07
            set_shader "$SH/tvoff2.frag"; sleep 0.09
            set_shader "$SH/tvoff3.frag"; sleep 0.12
            set_shader "$SH/black.frag"
        fi
        "${lock[@]}" &
        local lp=$!
        sleep 0.35
        restore
        wait "$lp"
        play_on
    else
        "${lock[@]}"
    fi
    [ "$(st_get nosignal)" = 1 ] && ensure_runner
}

case "${1:-}" in
    run)      run ;;
    switch)   cmd_switch "${2:-}" ;;
    osd)      cmd_osd "${2:-}" ;;
    nosignal) cmd_nosignal "${2:-}" ;;
    lock)     cmd_lock ;;
    boot)     [ "$(get lockanim)" != no ] && play_on ;;
    restore)  restore ;;
    build-test)                      # build-test <out> <static seed> <osd> <bar> <ns>: for testing
        STATIC_SEED=$3; OSD=$4; BAR=$5; NS=$6
        build "$2" ;;
    *) echo "Usage: $0 switch <channel>|osd volume|osd brightness|nosignal on|off|lock|boot|restore"; exit 2 ;;
esac

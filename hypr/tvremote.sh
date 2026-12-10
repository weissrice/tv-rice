#!/usr/bin/env bash
# On-screen remote (SUPER+Z). Click the buttons, or use the keys shown in brackets:
#   0-9 channel   ↑/↓ channel up/down   ←/→ volume   m mute   i input (audio output)
#   p power (lock)   g guide   s menu (settings)   t tools   q/Esc close
. "$(dirname "$(readlink -f "$0")")/lib.sh"
. "$DIR/lib-ui.sh"
G=$'\e[38;2;106;153;85m'; K=$'\e[48;2;26;20;17m'

MSG=""
RG=()
R=0
buf=""
L() { buf+="$1"$'\e[K\n'; R=$((R + 1)); }
btn() { # btn <col> <label> <action> -> appends to LINE and registers a region on the current row
    local text="[ $2 ]"
    LINE+="$(printf '%*s' $(( $1 - LINECOL )) '')${UO}${text}${UX}"
    RG+=("$((R + 1)) $1 $(( $1 + ${#text} - 1 )) $3")
    LINECOL=$(( $1 + ${#text} ))
}
row_start() { LINE="  "; LINECOL=3; }
row_end() { L "$LINE"; }

sink_name() {
    command -v pactl >/dev/null 2>&1 || return
    local def
    def=$(pactl get-default-sink 2>/dev/null)
    pactl -f json list sinks 2>/dev/null | jq -r --arg d "$def" '.[] | select(.name == $d) | .description' 2>/dev/null
}

next_sink() {
    command -v pactl >/dev/null 2>&1 || { MSG="input needs pactl (libpulse)"; return; }
    local def names=() i nx
    def=$(pactl get-default-sink 2>/dev/null)
    mapfile -t names < <(pactl list short sinks 2>/dev/null | awk '{print $2}')
    ((${#names[@]} > 1)) || { MSG="only one audio output"; return; }
    for i in "${!names[@]}"; do [ "${names[$i]}" = "$def" ] && nx=${names[$(((i + 1) % ${#names[@]}))]}; done
    pactl set-default-sink "${nx:-${names[0]}}" && MSG="input: $(sink_name)"
}

vol_line() {
    local r v
    r=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)
    v=$(awk '{ printf "%d", $2 * 100 + 0.5 }' <<<"$r")
    if [[ $r == *MUTED* ]]; then printf 'VOL %s mute%s' "$UR" "$UX"; else printf 'VOL %s%s%%%s' "$G" "$v" "$UX"; fi
}

draw() {
    buf=$'\e[H'; R=0; RG=()
    local ch
    ch=$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id // "?"')
    L " ${UO}▌ ${UB}Remote${UX}   ${UM}CH${UX} ${UT}${UB}$(printf '%02d' "$ch" 2>/dev/null || echo "$ch")${UX}   $(vol_line)"
    L ""
    row_start; btn 3 "⏻ POWER" power; btn 24 "INPUT" input; row_end
    L ""
    row_start; btn 5 " 1 " ch1; btn 13 " 2 " ch2; btn 21 " 3 " ch3; row_end
    row_start; btn 5 " 4 " ch4; btn 13 " 5 " ch5; btn 21 " 6 " ch6; row_end
    row_start; btn 5 " 7 " ch7; btn 13 " 8 " ch8; btn 21 " 9 " ch9; row_end
    row_start; btn 13 " 0 " ch10; row_end
    L ""
    row_start; btn 3 "CH ▲" chup; btn 20 "VOL +" volup; row_end
    row_start; btn 3 "CH ▼" chdown; btn 20 "VOL −" voldown; row_end
    row_start; btn 3 "GUIDE" guide; btn 20 "MUTE" mute; row_end
    L ""
    row_start; btn 3 "MENU" menu; btn 13 "TOOLS" tools; btn 24 "✕" close; row_end
    L ""
    local s
    s=$(sink_name)
    L "  ${UM}output: ${s:-default}${UX}"
    [ -n "$MSG" ] && L "  ${UO}${MSG}${UX}"
    L "  ${UM}0-9 ↑↓ channel  ←→ volume  m i p${UX}"
    printf '%s\e[J' "$buf"
}

switch() { "$DIR/tvfx.sh" switch "$1" & }
do_act() {
    MSG=""
    case "$1" in
        ch10) switch 10 ;;
        ch[1-9]) switch "${1#ch}" ;;
        chup) switch e+1 ;;
        chdown) switch e-1 ;;
        volup) wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+; "$DIR/tvfx.sh" osd volume & ;;
        voldown) wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-; "$DIR/tvfx.sh" osd volume & ;;
        mute) wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle; "$DIR/tvfx.sh" osd volume & ;;
        input) next_sink ;;
        power) setsid -f "$DIR/tvfx.sh" lock </dev/null >/dev/null 2>&1 ;;
        menu) setsid -f "$DIR/tvfloat.sh" tvsettings 780 560 "$DIR/tvkitty.sh" --class tvsettings -o font_size=10 "$DIR/tvsettings.sh" </dev/null >/dev/null 2>&1 ;;
        guide) setsid -f "$DIR/tvfloat.sh" tvlistings 1500 820 "$DIR/tvkitty.sh" --class tvlistings -o font_size=11 "$DIR/tvlistings.sh" </dev/null >/dev/null 2>&1 ;;
        tools) setsid -f "$DIR/tvfloat.sh" tvtools 760 480 "$DIR/tvkitty.sh" --class tvtools -o font_size=10 "$DIR/tvtools.sh" </dev/null >/dev/null 2>&1 ;;
        close) exit 0 ;;
    esac
    sleep 0.08
}

ui_init
printf '\e[?1003h'          # mouse motion, for the hand pointer over buttons
trap 'printf "\e[?1003l"; ui_done' EXIT
hover=""
need=1
while :; do
    ((need)) && draw
    need=1
    ui_read_event 1 || continue           # once a second: refresh channel / volume
    case "$EV" in
        click)
            for r in "${RG[@]}"; do
                read -r ry c1 c2 a <<<"$r"
                if ((ry == EV_Y && EV_X >= c1 && EV_X <= c2)); then do_act "$a"; break; fi
            done ;;
        other|drag|release)
            # Mouse motion: hand pointer over buttons
            want=default
            for r in "${RG[@]}"; do
                read -r ry c1 c2 a <<<"$r"
                ((ry == EV_Y && EV_X >= c1 && EV_X <= c2)) && want=pointer
            done
            [ "$want" != "$hover" ] && { hover=$want; printf '\e]22;%s\e\\' "$want"; }
            need=0 ;;
        up) do_act chup ;; down) do_act chdown ;;
        right|wheelup) do_act volup ;; left|wheeldown) do_act voldown ;;
        esc|eof) exit 0 ;;
        char)
            case "$EV_CH" in
                [1-9]) do_act "ch$EV_CH" ;; 0) do_act ch10 ;;
                m) do_act mute ;; i) do_act input ;; p) do_act power ;;
                s) do_act menu ;; t) do_act tools ;; g) do_act guide ;; q) exit 0 ;;
            esac ;;
    esac
done

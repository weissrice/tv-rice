#!/usr/bin/env bash
# TV guide (SUPER+G): every channel and what's on it (its open windows).
#   ↑/↓ channel   ←/→ programme   Enter watch (go to that window, or that channel)
#   Mouse: click a programme or a channel; scroll to move.   g / q / Esc close.
. "$(dirname "$(readlink -f "$0")")/lib.sh"
. "$DIR/lib-ui.sh"
export LC_TIME=C LC_ALL=
_u="é"; ((${#_u} == 1)) || export LC_CTYPE=C.UTF-8

BG=$'\e[48;2;14;11;9m'; CARD=$'\e[48;2;26;20;17m'; SELB=$'\e[48;2;58;40;30m'
AB=$(printf '\e[48;2;%d;%d;%dm' "0x$(get accent | cut -c1-2)" "0x$(get accent | cut -c3-4)" "0x$(get accent | cut -c5-6)")
KD=$'\e[38;2;14;11;9m'
PAL=(4a6fa5 6a9955 b48cff 5fb3b3 d6aa50 e05a5a f28fb1)

# Channel names from settings
declare -A NAME=()
IFS=';' read -ra _p <<<"$(get ws_names)"
for _x in "${_p[@]}"; do [[ $_x =~ ^([0-9]+)=(.+)$ ]] && NAME[${BASH_REMATCH[1]}]=${BASH_REMATCH[2]}; done

class_color() { # stable color per app
    local s=$1 i sum=0
    for ((i = 0; i < ${#s}; i++)); do sum=$(( sum + $(printf '%d' "'${s:i:1}") )); done
    rgb "${PAL[$((sum % ${#PAL[@]}))]}"
}

pretty() { # nicer app names from window classes
    case "$1" in
        firefox|Firefox|org.mozilla.firefox) echo Firefox ;;
        kitty) echo kitty ;;
        com.anthropic.Claude|Claude) echo Claude ;;
        Spotify|spotify) echo Spotify ;;
        discord|vesktop) echo Discord ;;
        org.kde.dolphin) echo Dolphin ;;
        code|Code|code-oss) echo VS Code ;;
        *) local c=${1##*.}; echo "${c^}" ;;
    esac
}

pad() { # pad <text> <width>: pad by characters (printf pads by bytes, which breaks on "—" etc.)
    local t=$1 n=$(( $2 - ${#1} ))
    ((n > 0)) && printf '%s%*s' "$t" "$n" '' || printf '%s' "$t"
}

# ------------------------------------------------------------------ data
load() {
    ACT=$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id // 0')
    # one line per window: workspace|address|class|title|focused(0/1)
    mapfile -t WIN < <(hyprctl clients -j 2>/dev/null | jq -r '
        [.[] | select(.workspace.id > 0 and .mapped != false and .class != "tvlistings")]
        | sort_by(.workspace.id, .at[0], .at[1])
        | .[] | "\(.workspace.id)\u001f\(.address)\u001f\(.class)\u001f\(.title | gsub("[\\n\\t]"; " "))\u001f\(if .focusHistoryID == 0 then 1 else 0 end)"')
    declare -gA ROWN=()
    ROWW=()
    local l ws
    for l in "${WIN[@]}"; do ws=${l%%$'\x1f'*}; ROWN[$ws]=$(( ${ROWN[$ws]:-0} + 1 )); done
    # Channels 1-10, plus any higher channel that has windows
    CH=(1 2 3 4 5 6 7 8 9 10)
    for ws in "${!ROWN[@]}"; do ((ws > 10)) && CH+=("$ws"); done
    mapfile -t CH < <(printf '%s\n' "${CH[@]}" | sort -n -u)
}
progs() { # progs <channel> -> P_ADDR P_CLASS P_TITLE P_FOC arrays
    P_ADDR=(); P_CLASS=(); P_TITLE=(); P_FOC=()
    local l ws ad cl ti fo
    for l in "${WIN[@]}"; do
        IFS=$'\x1f' read -r ws ad cl ti fo <<<"$l"
        [ "$ws" = "$1" ] || continue
        P_ADDR+=("$ad"); P_CLASS+=("$cl"); P_TITLE+=("$ti"); P_FOC+=("$fo")
    done
}

# ------------------------------------------------------------------ drawing
srow=0; sprog=0; top=0; RG=()
draw() {
    ui_size
    local W=$UI_COLS H=$UI_ROWS out r i y=0 now
    printf -v now '%(%a %d %b · %H:%M)T' -1
    local left=" TV GUIDE" right="$now "
    out=$'\e[H'"${AB}${KD}${UB}${left}$(printf '%*s' $((W - ${#left} - ${#right})) '')${right}${UX}"$'\e[K\n'
    out+=$'\e[K\n'"  ${UM}CH   NAME        NOW SHOWING${UX}"$'\e[K\n'
    y=3; RG=()
    local rows=$(( (H - 6) / 2 )); ((rows < 3)) && rows=3
    local n=${#CH[@]}
    ((srow < top)) && top=$srow; ((srow >= top + rows)) && top=$((srow - rows + 1))
    local gw=$((W - 20)); ((gw < 20)) && gw=20
    for ((r = top; r < top + rows && r < n; r++)); do
        local ch=${CH[$r]} nm=${NAME[${CH[$r]}]:-} line chs
        progs "$ch"
        chs=$(printf '%02d' "$ch")
        if [ "$ch" = "$ACT" ]; then line="  ${AB}${KD}${UB} ${chs} ${UX} "
        else line="  ${UM} ${chs} ${UX} "; fi
        local nmt=${nm:-—}; nmt=${nmt:0:10}
        if [ "$ch" = "$ACT" ]; then line+="${UO}$(pad "$nmt" 10)${UX}  "
        else line+="${UT}$(pad "$nmt" 10)${UX}  "; fi
        y=$((y + 1))
        RG+=("$y 1 18 ch $r -1")
        local cnt=${#P_ADDR[@]}
        if ((cnt == 0)); then
            if ((r == srow)); then line+="${SELB}${UM} no signal ${UX}"; else line+="${UM}no signal${UX}"; fi
            RG+=("$y 19 $W ch $r -1")
        else
            local bw=$(( (gw - (cnt - 1)) / cnt )); ((bw < 8)) && bw=8
            local col=19
            for ((i = 0; i < cnt; i++)); do
                local app t text cc bgc
                app=$(pretty "${P_CLASS[$i]}")
                t=${P_TITLE[$i]}
                [ "$t" = "$app" ] && t=""
                text="$app${t:+ · $t}"
                [ "${P_FOC[$i]}" = 1 ] && text="● $text"
                text=${text:0:$((bw - 2))}
                cc=$(class_color "${P_CLASS[$i]}")
                bgc=$CARD; ((r == srow && i == sprog)) && bgc=$SELB
                line+="${cc}${bgc}▌${UT}${bgc}$(pad " $text" $((bw - 1)))${UX}"
                ((i < cnt - 1)) && line+=" "
                RG+=("$y $col $((col + bw - 1)) prog $r $i")
                col=$((col + bw + 1))
            done
        fi
        out+="$line"$'\e[K\n\e[K\n'
        y=$((y + 1))
    done
    out+=$'\e[J\e['"$H"';1H'"  ${UM}↑↓ channel  ←→ programme  Enter watch  click to jump  g / Esc close${UX}"$'\e[K'
    printf '%s' "$out"
}

# ------------------------------------------------------------------ actions
watch() { # watch <row> <programme or -1>: go there and close the guide
    local ch=${CH[$1]} addr=""
    if (( $2 >= 0 )); then progs "$ch"; addr=${P_ADDR[$2]:-}; fi
    # Fully detached: closing this window must not stop the switch.
    setsid -f bash -c '
        [ "$1" != "$2" ] && "$3/tvfx.sh" switch "$1"
        [ -n "$4" ] && hyprctl dispatch "hl.dsp.focus({ window = \"address:$4\" })"
    ' _ "$ch" "$ACT" "$DIR" "$addr" </dev/null >/dev/null 2>&1
    exit 0
}

clamp_prog() { progs "${CH[$srow]}"; local c=${#P_ADDR[@]}; ((sprog >= c)) && sprog=$((c - 1)); ((sprog < 0)) && sprog=0; }

# ------------------------------------------------------------------ main
ui_init
load
# Start on the channel you're on, with its focused window selected
for i in "${!CH[@]}"; do [ "${CH[$i]}" = "$ACT" ] && srow=$i; done
progs "${CH[$srow]}"; for i in "${!P_FOC[@]}"; do [ "${P_FOC[$i]}" = 1 ] && sprog=$i; done
while :; do
    draw
    if ! ui_read_event 2; then load; clamp_prog; continue; fi   # refresh every 2 s
    while :; do
        case "$EV" in
            up|wheelup) ((srow > 0)) && ((srow--)); clamp_prog ;;
            down|wheeldown) ((srow < ${#CH[@]} - 1)) && ((srow++)); clamp_prog ;;
            left) ((sprog > 0)) && ((sprog--)) ;;
            right) progs "${CH[$srow]}"; ((sprog < ${#P_ADDR[@]} - 1)) && ((sprog++)) ;;
            enter) progs "${CH[$srow]}"; if ((${#P_ADDR[@]})); then watch "$srow" "$sprog"; else watch "$srow" -1; fi ;;
            esc|eof) exit 0 ;;
            char) case "$EV_CH" in g|q) exit 0 ;; k) ((srow > 0)) && ((srow--)); clamp_prog ;;
                                     j) ((srow < ${#CH[@]} - 1)) && ((srow++)); clamp_prog ;; esac ;;
            click)
                for r in "${RG[@]}"; do
                    read -r ry c1 c2 kind row p <<<"$r"
                    if ((ry == EV_Y && EV_X >= c1 && EV_X <= c2)); then watch "$row" "$p"; fi
                done ;;
        esac
        ui_pending || break
        ui_read_event 0.001 || break
    done
done

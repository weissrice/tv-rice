#!/usr/bin/env bash
# TV control panel: a live terminal dashboard drawn in the left panel.
# Needs: jq, playerctl, wpctl (pipewire). Missing ones are skipped quietly.

. "$(dirname "$(readlink -f "$0")")/lib.sh"

# Always show the date in English, whatever the system language is.
export LC_TIME=C LC_ALL=

O=$(rgb "$(get accent)")   # accent
T=$'\e[38;2;217;205;189m'  # text
M=$'\e[38;2;122;106;92m'   # muted
G=$'\e[38;2;106;153;85m'   # green
B=$'\e[38;2;74;111;165m'   # blue
X=$'\e[0m'
RV=$'\e[7m'
SP=(▁ ▂ ▃ ▄ ▅ ▆ ▇ █)
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv"
VER=$(cat "$DIR/VERSION" 2>/dev/null || echo "?")
hist=()
prev_t=0
prev_i=0

# Listen to Hyprland's event socket so workspace changes redraw instantly,
# instead of waiting for the next once-a-second refresh.
EV=""
evpid=""
sock="${XDG_RUNTIME_DIR:-/run/user/$UID}/hypr/${HYPRLAND_INSTANCE_SIGNATURE:-}/.socket2.sock"
if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && [ -S "$sock" ] && command -v socat >/dev/null 2>&1; then
    exec 3< <(socat -u "UNIX-CONNECT:$sock" - 2>/dev/null \
        | grep --line-buffered -E '^(workspace|workspacev2|focusedmon|focusedmonv2|createworkspace|createworkspacev2|destroyworkspace|destroyworkspacev2|openwindow|closewindow|movewindow|movewindowv2)>>')
    evpid=$!
    EV=1
fi

cleanup() {
    tput cnorm
    if [ -n "$evpid" ]; then pkill -P "$evpid" 2>/dev/null; kill "$evpid" 2>/dev/null; fi
    exit
}
tput civis
trap cleanup INT TERM EXIT
clear
last_tick=-1
np_tick=-1

cpu_pct() {
    local _ u n s i w q sq st
    read -r _ u n s i w q sq st _ < /proc/stat
    local idle=$((i + w))
    local total=$((u + n + s + i + w + q + sq + st))
    local dt=$((total - prev_t))
    local di=$((idle - prev_i))
    prev_t=$total
    prev_i=$idle
    if [ "$dt" -gt 0 ]; then echo $(((100 * (dt - di)) / dt)); else echo 0; fi
}

bar() { # bar <percent> <width>
    local p=$1 w=$2
    ((p > 100)) && p=100
    local f=$((p * w / 100))
    local out="" k
    for ((k = 0; k < w; k++)); do
        if ((k < f)); then out+="█"; else out+="░"; fi
    done
    printf '%s' "$out"
}

sec() { printf '%s▌ %s%s\e[K\n' "$O" "$1" "$X"; }

while true; do
    W=$(tput cols)
    # Row = "  XXX " (6) + bar + " 100%" (5) + " N" (2): keep 1 column spare
    BW=$((W - 14))
    ((BW < 4)) && BW=4

    if (( EPOCHSECONDS != last_tick )); then
    last_tick=$EPOCHSECONDS
    c=$(cpu_pct)
    hist+=("$c")
    while [ "${#hist[@]}" -gt $((W - 4)) ]; do hist=("${hist[@]:1}"); done
    spark=""
    for v in "${hist[@]}"; do spark+="${SP[$((v * 7 / 100))]}"; done

    read -r mt ma < <(awk '/MemTotal/{t=$2}/MemAvailable/{a=$2}END{print t, a}' /proc/meminfo)
    mp=$(((mt - ma) * 100 / mt))

    vol="" ; mute=""
    if command -v wpctl >/dev/null 2>&1; then
        vraw=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)
        vol=$(awk '{printf "%d", $2*100 + 0.5}' <<<"$vraw")
        [[ "$vraw" == *MUTED* ]] && mute=1
    fi

    batp=""
    for b in /sys/class/power_supply/BAT*; do
        [ -r "$b/capacity" ] && batp=$(<"$b/capacity") && bst=$(<"$b/status") && break
    done

    fi

    ws_line=""
    if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
        act=$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id')
        occ=" $(hyprctl workspaces -j 2>/dev/null | jq -r '[.[] | select(.windows>0) | .id] | join(" ")') "
        for n in 1 2 3 4 5 6 7 8 9 10; do
            lbl=$((n % 10))
            if [ "$n" = "$act" ]; then ws_line+="${O}${RV}${lbl}${X} "
            elif [[ "$occ" == *" $n "* ]]; then ws_line+="${T}${lbl}${X} "
            else ws_line+="${M}·${X} "
            fi
        done
    fi

    if (( EPOCHSECONDS != np_tick )); then
    np_tick=$EPOCHSECONDS
    np=""
    if command -v playerctl >/dev/null 2>&1; then
        np=$(playerctl metadata --format '{{title}}|{{artist}}|{{status}}' 2>/dev/null)
    fi

    latest=""
    [ -r "$CACHE/latest" ] && latest=$(<"$CACHE/latest")
    fi

    buf=$'\e[H'
    buf+="$(printf '%s%s%s\e[K' "$M" "$(date '+%A')" "$X")"$'\n'
    buf+="$(printf '%s%s%s\e[K' "$O" "$(date '+%H:%M')" "$X")"$'\n'
    buf+="$(printf '%s%s%s\e[K' "$T" "$(date '+%d %B %Y')" "$X")"$'\n'
    if [ -n "$latest" ] && [ "$latest" != "$VER" ] && \
       [ "$(printf '%s\n%s\n' "$VER" "$latest" | sort -V | tail -1)" = "$latest" ]; then
        buf+="${O}update ${latest} available${X}  ${M}SUPER+S${X}"$'\e[K\n'
    else
        buf+="${M}v${VER}${X}"$'\e[K\n'
    fi
    buf+=$'\e[K\n'

    buf+="$(sec 'Channels')"$'\n'
    buf+="  $ws_line"$'\e[K\n\e[K\n'

    buf+="$(sec 'Signal')"$'\n'
    buf+="  ${M}CPU${X} ${O}$(bar "$c" "$BW")${X} $(printf '%3d' "$c")%"$'\e[K\n'
    buf+="  ${M}RAM${X} ${B}$(bar "$mp" "$BW")${X} $(printf '%3d' "$mp")%"$'\e[K\n'
    if [ -n "$vol" ]; then
        if [ -n "$mute" ]; then
            buf+="  ${M}VOL ${X}${M}$(bar 0 "$BW") mute${X}"$'\e[K\n'
        else
            buf+="  ${M}VOL${X} ${G}$(bar "$vol" "$BW")${X} $(printf '%3d' "$vol")%"$'\e[K\n'
        fi
    fi
    if [ -n "$batp" ]; then
        buf+="  ${M}BAT${X} ${G}$(bar "$batp" "$BW")${X} $(printf '%3d' "$batp")% ${M}$(case "$bst" in Charging) echo "+";; Full) echo "=";; *) echo " ";; esac)${X}"$'\e[K\n'
    fi
    buf+=$'\e[K\n'
    buf+="  ${O}${spark}${X}"$'\e[K\n\e[K\n'

    buf+="$(sec 'Now playing')"$'\n'
    if [ -n "$np" ]; then
        IFS='|' read -r title artist status <<<"$np"
        buf+="  ${T}${title:0:$((W - 4))}${X}"$'\e[K\n'
        buf+="  ${M}${artist:0:$((W - 4))} · ${status}${X}"$'\e[K\n'
    else
        buf+="  ${M}nothing playing${X}"$'\e[K\n'
    fi
    buf+=$'\e[K\n'

    buf+="$(sec 'Keys')"$'\n'
    buf+="  ${M}SUPER+Return${X} terminal"$'\e[K\n'
    buf+="  ${M}SUPER+D${X}      launcher"$'\e[K\n'
    buf+="  ${M}SUPER+1-0${X}    workspace"$'\e[K\n'
    buf+="  ${M}SUPER+S${X}      settings"$'\e[K\n'
    buf+="  ${M}SUPER+H${X}      all keys"$'\e[K\n'

    printf '%s\e[J' "$buf"

    # Wait for a Hyprland event (redraw at once) or 1 second (refresh stats).
    if [ -n "$EV" ]; then
        read -r -t 1 -u 3 _
        rc=$?
        if (( rc > 0 && rc <= 128 )); then
            # Event stream ended (e.g. Hyprland restarted): fall back to polling.
            EV=""
            exec 3<&-
        fi
        # Several events often arrive together; take them all in one redraw.
        while read -r -t 0.02 -u 3 _; do :; done
    else
        # No event socket: poll workspaces 4 times a second instead.
        sleep 0.25
    fi
done

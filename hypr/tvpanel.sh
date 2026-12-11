#!/usr/bin/env bash
# TV control panel: a live, clickable terminal dashboard drawn in the left panel.
#
# Mouse:
#   Channels      click = go to workspace, scroll = next/previous workspace
#   CPU / RAM     click = open btop
#   VOL           click/drag the bar = set volume, click label = mute, scroll = ±5
#   BRI           click/drag the bar = set brightness, scroll = ±5
#   Player name   click = switch to the next media player
#   Progress bar  click = seek there, scroll = skip 5 s
#   Buttons       previous / play-pause / next, shuffle, repeat
#   Update notice click = open the updater
#   Pinned apps   left click = focus the app (starts it if it isn't open), right click = new window
#
# tvpanel.sh --headless: no window, nothing drawn. Runs while the panel is hidden (SUPER+P),
# so timers, pomodoro, the sleep timer and "no signal" keep working.
#   Date          click = calendar popup
#   ● REC         click = stop recording
#   NET           click = network settings      PWR  click = next power profile
#   MSG           click = notifications         dnd  click = do not disturb
#
# Needs: jq, playerctl, wpctl (PipeWire), socat (instant updates). Missing ones are skipped.

. "$(dirname "$(readlink -f "$0")")/lib.sh"

# English dates whatever the system language; a UTF-8 locale so text slicing is per character.
export LC_TIME=C LC_ALL=
# Check that text is really handled per character (the locale might be named but not installed).
_u="é"
if ((${#_u} != 1)); then
    for _l in C.UTF-8 en_US.UTF-8 C.utf8; do
        export LC_CTYPE=$_l
        _u="é"
        ((${#_u} == 1)) && break
    done
fi
unset _u _l

# ---------------------------------------------------------------- colors and glyphs
O=$(rgb "$(get accent)")   # accent
T=$(rgb "$(pcolor on_surface d9cdbd)")   # text
M=$(rgb "$(pcolor outline 7a6a5c)")      # muted
G=$'\e[38;2;106;153;85m'   # green
B=$'\e[38;2;74;111;165m'   # blue
Y=$'\e[38;2;214;170;80m'   # yellow
RD=$'\e[38;2;224;90;90m'   # red
X=$'\e[0m'
RV=$'\e[7m'
BD=$'\e[1m'
SP=(▁ ▂ ▃ ▄ ▅ ▆ ▇ █)
# Nerd Font icons (kitty ships these symbols built in)
I_PREV="󰒮"; I_NEXT="󰒭"; I_PLAY="󰐊"; I_PAUSE="󰏤"; I_SHUF="󰒝"; I_LOOP="󰑖"; I_LOOP1="󰑘"
SEP=$'\x1f'

CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv"
FX_SWITCH=""
{ [ "$(get static)" = yes ] || [ "$(get osd)" != no ]; } && FX_SWITCH=1
FX_NOSIG=$(get nosignal)
ns_state=""
VER=$(tr -d '[:space:]' < "$DIR/VERSION" 2>/dev/null); VER=${VER:-?}

# ---------------------------------------------------------------- state
hist=(); prev_t=0; prev_i=0
c=0; mp=0; vol=""; mute=""; batp=""; bst=""; bri=""
act=""; occ=" "; win_title=""
players=(); sel_player=""; P=""
m_status=""; m_title=""; m_artist=""; m_album=""; m_len=0; m_pos=0; m_at=0; m_shuf=""; m_loop=""; m_haspos=""; m_key=""; m_seen=0
upd=""
upd_n=0; bt=""; bt_on=""; upd_age=0
SHOW_NET=$(get show_net); SHOW_PWR=$(get show_pwr); SHOW_MSG=$(get show_msg); SHOW_BT=$(get show_bt); SHOW_UPD=$(get show_upd)
SHOW_PIN=$(get show_pinned)
H=24
net=""; net_sig=-1; pwr=""; pwrs=(); msg_new=0; dnd=""; rec_el=-1
slow_tick=0
hover=""
REC="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-rec"
TM_TIMER="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-timer"; TM_POMO="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-pomo"
TM_SW="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-stopwatch"; TM_SLEEP="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-sleep"
TIMERS=()
SEEN="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-msg-seen"
# Channel names from settings: ws_names=1=web;2=code
declare -A WSN=()
_names=$(sed -n 's/^ws_names=//p' "$SETTINGS" 2>/dev/null | tail -1)
IFS=';' read -ra _parts <<<"$_names"
for _p in "${_parts[@]}"; do [[ $_p =~ ^([0-9]+)=(.+)$ ]] && WSN[${BASH_REMATCH[1]}]=${BASH_REMATCH[2]}; done
unset _names _parts _p
W=30
last_tick=-1
need_ws=1
media_due=0
now_us=0

# ---------------------------------------------------------------- input
# Everything the panel reacts to (Hyprland events, mouse clicks) arrives as lines
# on fd 3, so the main loop waits on one place with a timeout.
fifo="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-panel.$$"
rm -f "$fifo"
mkfifo -m 600 "$fifo" || exit 1
exec 3<>"$fifo"
rm -f "$fifo"

EV=""
sock="${XDG_RUNTIME_DIR:-/run/user/$UID}/hypr/${HYPRLAND_INSTANCE_SIGNATURE:-}/.socket2.sock"
if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && [ -S "$sock" ] && command -v socat >/dev/null 2>&1; then
    socat -u "UNIX-CONNECT:$sock" - 2>/dev/null \
        | grep --line-buffered -E '^(workspacev2|focusedmonv2|createworkspacev2|destroyworkspacev2|openwindow|closewindow|movewindowv2|activewindow)>>' >&3 &
    EV=1
fi

# Mouse: SGR reports look like ESC [ < button ; column ; row M  (M = press, m = release)
mouse_reader() {
    local ch s
    while IFS= read -rsn1 ch; do
        [ "$ch" = $'\e' ] || continue
        IFS= read -rsn1 -t 0.05 ch || continue; [ "$ch" = "[" ] || continue
        IFS= read -rsn1 -t 0.05 ch || continue; [ "$ch" = "<" ] || continue
        s=""
        while IFS= read -rsn1 -t 0.05 ch; do
            case "$ch" in M|m) break ;; esac
            s+=$ch
        done
        if [ "$ch" = M ]; then echo "mouse ${s//;/ }"; else echo "mouseup ${s//;/ }"; fi
    done
}
MOUSE=""
exec 4<&0
if [ -t 4 ]; then
    stty -echo -icanon min 1 time 0 <&4 2>/dev/null
    printf '\e[?1000h\e[?1003h\e[?1006h'
    mouse_reader <&4 >&3 &
    MOUSE=1
fi

cleanup() {
    trap - INT TERM EXIT
    printf '\e[?1000l\e[?1003l\e[?1006l\e[?7h\e]22;default\e\\'
    tput cnorm 2>/dev/null
    [ -n "$MOUSE" ] && stty sane <&4 2>/dev/null
    eq_stop
    rm -f "$eqcfg" "$SLOWF" "$SLOWF.tmp"
    pkill -P $$ 2>/dev/null
    exit 0
}
trap cleanup INT TERM EXIT
tput civis 2>/dev/null
printf '\e[?7l\e[2J'   # no line wrapping: anything too long is cut, rows never shift

# ---------------------------------------------------------------- data (once a second)
read_cpu() {
    local _ u n s i w q sq st
    read -r _ u n s i w q sq st _ < /proc/stat
    local idle=$((i + w)) total=$((u + n + s + i + w + q + sq + st))
    local dt=$((total - prev_t)) di=$((idle - prev_i))
    prev_t=$total; prev_i=$idle
    if ((dt > 0)); then c=$(((100 * (dt - di)) / dt)); else c=0; fi
    ((c < 0)) && c=0; ((c > 100)) && c=100
    hist+=("$c")
    while ((${#hist[@]} > W - 4)); do hist=("${hist[@]:1}"); done
}

read_mem() {
    local k v mt=0 ma=0
    while read -r k v _; do
        case "$k" in
            MemTotal:) mt=$v ;;
            MemAvailable:) ma=$v; break ;;
        esac
    done < /proc/meminfo
    ((mt > 0)) && mp=$(((mt - ma) * 100 / mt))
}

read_vol() {
    vol=""; mute=""
    command -v wpctl >/dev/null 2>&1 || return
    local r f ip fp
    r=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null) || return
    f=${r#Volume: }; f=${f%% *}
    [[ $f =~ ^[0-9]+(\.[0-9]+)?$ ]] || return
    ip=${f%%.*}
    if [[ $f == *.* ]]; then fp=${f#*.}00; fp=${fp:0:2}; else fp=00; fi
    vol=$((10#$ip * 100 + 10#$fp))
    [[ $r == *MUTED* ]] && mute=1
}

read_bat() {
    batp=""; bst=""
    local b
    for b in /sys/class/power_supply/BAT*; do
        if [ -r "$b/capacity" ]; then batp=$(<"$b/capacity"); bst=$(<"$b/status"); break; fi
    done
}

read_bri() {
    bri=""
    local d cur max
    for d in /sys/class/backlight/*; do
        [ -r "$d/brightness" ] && [ -r "$d/max_brightness" ] || continue
        cur=$(<"$d/brightness"); max=$(<"$d/max_brightness")
        ((max > 0)) && bri=$((cur * 100 / max))
        break
    done
}

read_ws() {
    command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return
    local out
    out=$({ hyprctl activeworkspace -j; hyprctl workspaces -j; } 2>/dev/null \
        | jq -rs '"\(.[0].id) " + ([.[1][] | select(.windows > 0) | .id | tostring] | join(" "))' 2>/dev/null) || return
    [ -n "$out" ] || return
    act=${out%% *}
    occ=" ${out#* } "
}

read_window() {
    command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return
    win_title=$(hyprctl activewindow -j 2>/dev/null | jq -r '.title // ""' 2>/dev/null)
}

read_rec() { # recording indicator (state file written by tvcapture.sh)
    rec_el=-1
    local p st f
    [ -r "$REC" ] || return
    read -r p st f < "$REC"
    [[ $p =~ ^[0-9]+$ ]] && [ -d "/proc/$p" ] && rec_el=$((EPOCHSECONDS - st))
}

alarm() { # alarm <title> <body>: notification + a sound if one is available
    command -v notify-send >/dev/null 2>&1 && notify-send -a "TV tools" -u critical "$1" "$2"
    local snd
    for snd in /usr/share/sounds/freedesktop/stereo/complete.oga /usr/share/sounds/freedesktop/stereo/bell.oga; do
        [ -r "$snd" ] && command -v pw-play >/dev/null 2>&1 && { pw-play "$snd" >/dev/null 2>&1 & break; }
    done
}

read_timers() { # once a second: what to show, and fire anything that has ended
    TIMERS=()
    local now=$EPOCHSECONDS e l ph r st v a s
    if [ -r "$TM_TIMER" ]; then
        IFS='|' read -r e l < "$TM_TIMER"
        if [[ $e =~ ^[0-9]+$ ]]; then
            if ((now >= e)); then rm -f "$TM_TIMER"; alarm "Time's up" "${l:-Timer finished}"
            else s=$((e - now)); printf -v v '%d:%02d' $((s / 60)) $((s % 60)); TIMERS+=("TMR|$v${l:+ $l}"); fi
        fi
    fi
    if [ -r "$TM_POMO" ]; then
        IFS='|' read -r ph e r < "$TM_POMO"
        if [[ $e =~ ^[0-9]+$ ]]; then
            if ((now >= e)); then
                case "$ph" in
                    work) if ((r >= 4)); then printf 'long|%s|%s\n' $((now + 900)) "$r" > "$TM_POMO"; alarm "Pomodoro" "Round $r done. Long break: 15 minutes."
                          else printf 'break|%s|%s\n' $((now + 300)) "$r" > "$TM_POMO"; alarm "Pomodoro" "Round $r done. Break: 5 minutes."; fi ;;
                    break) printf 'work|%s|%s\n' $((now + 1500)) $((r + 1)) > "$TM_POMO"; alarm "Pomodoro" "Break over. Round $((r + 1)): 25 minutes." ;;
                    *) printf 'work|%s|1\n' $((now + 1500)) > "$TM_POMO"; alarm "Pomodoro" "Long break over. New set: 25 minutes." ;;
                esac
            else
                s=$((e - now)); printf -v v '%d:%02d' $((s / 60)) $((s % 60))
                TIMERS+=("POM|${ph^^} $v $r/4")
            fi
        fi
    fi
    if [ -r "$TM_SW" ]; then
        IFS='|' read -r st v < "$TM_SW"
        if [ "$st" = run ] && [[ $v =~ ^[0-9]+$ ]]; then s=$((now - v)); else s=${v:-0}; fi
        printf -v a '%d:%02d' $((s / 60)) $((s % 60))
        [ "$st" = run ] && TIMERS+=("SW|$a") || TIMERS+=("SW|$a stopped")
    fi
    if [ -r "$TM_SLEEP" ]; then
        IFS='|' read -r e a < "$TM_SLEEP"
        if [[ $e =~ ^[0-9]+$ ]]; then
            if ((now >= e)); then
                rm -f "$TM_SLEEP"
                case "$a" in
                    suspend) systemctl suspend >/dev/null 2>&1 & ;;
                    *) "$DIR/tvfx.sh" lock >/dev/null 2>&1 & ;;
                esac
            else
                TIMERS+=("SLP|$(( (e - now + 59) / 60 ))m $a")
            fi
        fi
    fi
}

read_net() { # every few seconds
    net=""; net_sig=-1
    command -v nmcli >/dev/null 2>&1 || return
    local line ty stt con
    while IFS=: read -r ty stt con; do
        [ "$stt" = connected ] || continue
        case "$ty" in
            wifi) net=$con; break ;;
            ethernet) [ -z "$net" ] && net="wired" ;;
        esac
    done < <(nmcli -t -f TYPE,STATE,CONNECTION device 2>/dev/null)
    [ -n "$net" ] || { net="offline"; return; }
    if [ "$net" != wired ]; then
        local u sg
        while IFS=: read -r u sg; do [ "$u" = "*" ] && net_sig=$sg && break; done \
            < <(nmcli -t -f IN-USE,SIGNAL device wifi list --rescan no 2>/dev/null)
    fi
}

read_upd() { # pending system updates (counted in the background every 30 minutes)
    upd_n=0
    local f="${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv/sysupdates" r a t
    if [ -r "$f" ]; then
        IFS='|' read -r r a t < "$f"
        [[ $r =~ ^[0-9]+$ ]] && [[ $a =~ ^[0-9]+$ ]] && upd_n=$((r + a))
        [[ $t =~ ^[0-9]+$ ]] || t=0
    else
        t=0
    fi
    if ((EPOCHSECONDS - t > 1800)) && ((EPOCHSECONDS - upd_age > 1800)); then
        upd_age=$EPOCHSECONDS
        setsid -f "$DIR/tvsysupdate.sh" count </dev/null >/dev/null 2>&1
    fi
}

read_bt() { # bluetooth: off / on / connected device (+ battery)
    bt=""; bt_on=""
    command -v bluetoothctl >/dev/null 2>&1 || return
    local show
    show=$(timeout 2 bluetoothctl show 2>/dev/null) || return
    [ -n "$show" ] || return
    if ! grep -q "Powered: yes" <<<"$show"; then bt="off"; return; fi
    bt_on=1; bt="on"
    local mac name pct
    read -r _ mac name < <(timeout 2 bluetoothctl devices Connected 2>/dev/null | head -1)
    if [ -n "$mac" ]; then
        bt=$name
        pct=$(timeout 2 bluetoothctl info "$mac" 2>/dev/null | sed -n 's/.*Battery Percentage:.*(\([0-9]*\)).*/\1/p' | head -1)
        [ -n "$pct" ] && bt+=" $pct%"
    fi
}

read_pwr() {
    pwr=""; pwrs=()
    command -v powerprofilesctl >/dev/null 2>&1 || return
    pwr=$(powerprofilesctl get 2>/dev/null)
    # The list of profiles doesn't change while running: ask once.
    if ((${#PWR_LIST[@]} == 0)); then
        local l
        while IFS= read -r l; do
            [[ $l =~ ^[[:space:]*]*([a-z-]+):[[:space:]]*$ ]] && PWR_LIST+=("${BASH_REMATCH[1]}")
        done < <(powerprofilesctl list 2>/dev/null)
    fi
    pwrs=("${PWR_LIST[@]}")
}
PWR_LIST=()

# Network, power, messages and bluetooth are slow to ask (bluetoothctl can hang for seconds),
# so a background worker reads them every 5 s and hands the results over through fd 3;
# the panel itself never waits on them.
SLOWF="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-panel-slow.$$"
slow_worker() {
    local n=0
    while kill -0 $$ 2>/dev/null; do
        [ "$SHOW_NET" != no ] && read_net
        [ "$SHOW_PWR" != no ] && read_pwr
        [ "$SHOW_MSG" != no ] && read_msg
        ((n % 2 == 0)) && [ "$SHOW_BT" != no ] && read_bt
        n=$((n + 1))
        # (-g: the panel loads this inside a function, where plain declare would make locals)
        declare -p net net_sig pwr pwrs msg_new dnd bt bt_on 2>/dev/null | sed 's/^declare /declare -g /' > "$SLOWF.tmp" &&
            mv -f "$SLOWF.tmp" "$SLOWF"
        echo slow >&3 || exit 0
        sleep 5
    done
}

read_msg() {
    msg_new=0; dnd=""
    command -v makoctl >/dev/null 2>&1 || return
    local total seen=0
    total=$({ makoctl list 2>/dev/null; makoctl history 2>/dev/null; } | grep -c '^Notification')
    [ -r "$SEEN" ] && read -r seen < "$SEEN"
    [[ $seen =~ ^[0-9]+$ ]] || seen=0
    ((total < seen)) && { seen=$total; echo "$seen" > "$SEEN"; }
    msg_new=$((total - seen))
    makoctl mode 2>/dev/null | grep -qx do-not-disturb && dnd=1
}

read_latest() {
    upd=""
    local l
    [ -r "$CACHE/latest" ] || return
    l=$(tr -d '[:space:]' < "$CACHE/latest")
    [ -n "$l" ] && [ "$l" != "$VER" ] || return
    [ "$(printf '%s\n%s\n' "$VER" "$l" | sort -V | tail -1)" = "$l" ] && upd=$l
}

read_media() {
    command -v playerctl >/dev/null 2>&1 || { P=""; return; }
    local fmt="{{playerInstance}}$SEP{{status}}$SEP{{title}}$SEP{{artist}}$SEP{{album}}$SEP{{mpris:length}}$SEP{{position}}"
    local lines=() line inst st ti ar al ln po i pick=-1 playing=-1
    mapfile -t lines < <(playerctl -a metadata --format "$fmt" 2>/dev/null)
    local -a PL S TI AR AL LN PO
    for line in "${lines[@]}"; do
        IFS=$SEP read -r inst st ti ar al ln po <<<"$line"
        [ -n "$inst" ] || continue
        PL+=("$inst"); S+=("$st"); TI+=("$ti"); AR+=("$ar"); AL+=("$al"); LN+=("$ln"); PO+=("$po")
    done
    if ((${#PL[@]} == 0)); then
        # Players often vanish for a moment while seeking or changing track: keep
        # showing the last state for 3 seconds instead of flashing "nothing playing".
        ((now_us - m_seen < 3000000)) && [ -n "$P" ] && return
        P=""; players=()
        return
    fi
    players=("${PL[@]}")
    m_seen=$now_us
    for i in "${!PL[@]}"; do
        [ "${PL[$i]}" = "$sel_player" ] && pick=$i
        [ "${S[$i]}" = Playing ] && ((playing < 0)) && playing=$i
    done
    ((pick < 0)) && pick=$playing
    ((pick < 0)) && pick=0

    local key="${PL[$pick]}|${TI[$pick]}"
    local len=0 pos=0 haspos=""
    [[ ${LN[$pick]} =~ ^[0-9]+$ ]] && len=${LN[$pick]}
    [[ ${PO[$pick]} =~ ^[0-9]+$ ]] && { pos=${PO[$pick]}; haspos=1; }

    # A reading without a length and with a near-zero position is a placeholder.
    ((len == 0 && pos < 1000000)) && haspos=""
    if [ "$key" = "$m_key" ]; then
        # Same track. Firefox sends mostly partial readings: no length and a position
        # of a few microseconds. Only a reading that includes the length is trusted for
        # position; otherwise keep counting from the last good one.
        local est=$m_pos
        [ "$m_status" = Playing ] && est=$((m_pos + now_us - m_at))
        if ((len == 0 && m_len > 0)); then
            len=$m_len
            if [ -n "$m_haspos" ]; then pos=$est; haspos=1; fi
        elif [ -z "$haspos" ] && [ -n "$m_haspos" ]; then
            pos=$est; haspos=1
        fi
    fi

    P=${PL[$pick]}
    m_key=$key
    m_status=${S[$pick]}
    m_title=${TI[$pick]:-Unknown title}
    m_artist=${AR[$pick]}
    m_album=${AL[$pick]}
    m_len=$len
    m_pos=$pos
    m_haspos=$haspos
    m_at=$now_us
    m_shuf=$(playerctl -p "$P" shuffle 2>/dev/null)
    m_loop=$(playerctl -p "$P" loop 2>/dev/null)
}

# ---------------------------------------------------------------- equalizer (cava)
# cava runs only while something is playing. A small reader keeps the latest frame in
# a file; the panel reads it with a builtin (no new process per frame).
EQ_ON=""
[ "$(get eq)" != no ] && command -v cava >/dev/null 2>&1 && EQ_ON=1
EQ_BARS=16
eqf="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-eq.$$"
eqcfg="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-cava.$$.conf"
eqpid=""
eq_row=0; eq_col=0; eq_n=0; eq_last=""; eq_idle_since=0
EQ=()

eq_start() {
    [ -n "$EQ_ON" ] && [ -z "$eqpid" ] || return
    cat > "$eqcfg" <<CFG
[general]
framerate = 20
bars = $EQ_BARS
autosens = 1
[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 7
bar_delimiter = 59
frame_delimiter = 10
[smoothing]
noise_reduction = 70
CFG
    (
        cava -p "$eqcfg" 2>/dev/null | while IFS= read -r l; do printf '%s\n' "$l" > "$eqf"; done
    ) &
    eqpid=$!
}

eq_stop() {
    [ -n "$eqpid" ] || return
    pkill -P "$eqpid" 2>/dev/null
    kill "$eqpid" 2>/dev/null
    eqpid=""
    EQ=()
    rm -f "$eqf"
}

# Called once a second: run cava while playing, stop it 3 s after playback stops.
eq_manage() {
    [ -n "$HEADLESS" ] && return
    [ -n "$EQ_ON" ] || return
    if [ -n "$P" ] && [ "$m_status" = Playing ]; then
        eq_idle_since=0
        eq_start
    elif [ -n "$eqpid" ]; then
        ((eq_idle_since == 0)) && eq_idle_since=$EPOCHSECONDS
        ((EPOCHSECONDS - eq_idle_since >= 3)) && eq_stop
    fi
}

eq_read() { # latest frame -> EQ array of levels 0..7
    local l
    [ -n "$eqpid" ] && [ -r "$eqf" ] || { EQ=(); return; }
    IFS= read -r l < "$eqf" 2>/dev/null || return
    l=${l%;}
    local -a v
    IFS=';' read -ra v <<<"$l"
    ((${#v[@]} == EQ_BARS)) && EQ=("${v[@]}")   # ignore a half-written frame
}

eq_str() { # eq_str <var> <width>: bars resampled to the width
    local -n _e=$1
    local n=$2 i k lv
    _e=""
    ((n > 0)) || return
    if ((${#EQ[@]} == 0)); then
        for ((i = 0; i < n; i++)); do _e+="${M}▁"; done
        _e+=$X
        return
    fi
    for ((i = 0; i < n; i++)); do
        k=$((i * EQ_BARS / n))
        lv=${EQ[$k]:-0}
        [[ $lv =~ ^[0-7]$ ]] || lv=0
        if ((lv >= 6)); then _e+="${Y}"; elif ((lv >= 3)); then _e+="${O}"; else _e+="${M}"; fi
        _e+=${SP[$lv]}
    done
    _e+=$X
}

eq_draw() { # redraw just the equalizer cells
    ((eq_n > 0 && eq_row > 0)) || return
    local e
    eq_read
    eq_str e "$eq_n"
    [ "$e" = "$eq_last" ] && return
    eq_last=$e
    printf '\e[%d;%dH%s' "$eq_row" "$eq_col" "$e"
}

# ---------------------------------------------------------------- drawing helpers
R=0
RG=()
L() { buf+="$1"$'\e[K\n'; R=$((R + 1)); }
region() { RG+=("$R $1 $2 $3"); }   # region <col1> <col2> <action> (on the line just drawn)

rep() { # rep <var> <char> <count>
    local -n _r=$1
    local _k
    _r=""
    for ((_k = 0; _k < $3; _k++)); do _r+=$2; done
}

bar() { # bar <var> <percent> <width>
    local -n _b=$1
    local _p=$2 _w=$3 _f _k
    ((_p > 100)) && _p=100; ((_p < 0)) && _p=0
    _f=$((_p * _w / 100))
    _b=""
    for ((_k = 0; _k < _w; _k++)); do
        if ((_k < _f)); then _b+="█"; else _b+="░"; fi
    done
}

marq=""
mq() { # mq <var> <text> <width> <phase>: scroll text that doesn't fit
    local -n _m=$1
    local _txt=$2 _w=$3
    if ((_w < 1)); then _m=""; return; fi
    if ((${#_txt} <= _w)); then _m=$_txt; return; fi
    marq=1
    local _gap="    "
    local _s="$_txt$_gap$_txt" _cyc=$((${#_txt} + ${#_gap})) _pause=8
    local _step=$((now_us / 180000 + $4))
    local _p=$((_step % (_cyc + _pause)))
    if ((_p < _pause)); then _p=0; else _p=$((_p - _pause)); fi
    _m=${_s:_p:_w}
}

fit() { # fit <var> <text> <width>: cut with an ellipsis
    local -n _f=$1
    if ((${#2} <= $3)); then _f=$2; else _f="${2:0:$(($3 - 1))}…"; fi
}

tm() { # tm <var> <microseconds>
    local -n _t=$1
    local _s=$(($2 / 1000000))
    if ((_s >= 3600)); then printf -v _t '%d:%02d:%02d' $((_s / 3600)) $((_s % 3600 / 60)) $((_s % 60))
    else printf -v _t '%d:%02d' $((_s / 60)) $((_s % 60)); fi
}

sec() { L "${O}▌ ${BD}$1${X}${2:+  ${M}$2${X}}"; }

# ---------------------------------------------------------------- pinned apps
# Tiles with each app's real icon (kitty graphics, shown over blank cells of the tile).
# Icon data is sent once at start (by file path, so it's tiny); every redraw only re-places the
# icons (same image + placement id = moved, no flicker). Apps without a PNG icon get a glyph.
PIN_ID0=4200; PIN_N=0; PIN_PREV=" "; PIN_PLACE=()
P_LBL=(); P_EXEC=(); P_TERM=(); P_CLS=(); P_IMG=(); P_RUN=()
ESC=$'\e'; ST=$'\e\\'
pins_init() {
    PIN_N=0
    [ "$SHOW_PIN" != no ] || return
    local -a ids
    local id ex name cus s=""
    IFS=';' read -ra ids <<< "$(get pinned)"
    for id in "${ids[@]}"; do
        id=${id//[[:space:]]/}; id=${id%.desktop}
        [ -n "$id" ] || continue
        app_info "$id" && [ -n "$A_EXEC" ] || continue
        ((PIN_N >= 8)) && break
        ex=${A_EXEC%% *}; ex=${ex##*/}
        name=${A_NAME%% *}
        # window classes this app may have (lowercase): StartupWMClass, desktop id, program name
        P_CLS[PIN_N]="|"
        for s in "$A_WMC" "$id" "$ex"; do [ -n "$s" ] && P_CLS[PIN_N]+="${s,,}|"; done
        P_LBL[PIN_N]=$name; P_EXEC[PIN_N]=$A_EXEC; P_TERM[PIN_N]=$A_TERM; P_RUN[PIN_N]=""
        cus="${XDG_DATA_HOME:-$HOME/.local/share}/hypr-tv/icons/$id.png"     # your own icon wins
        if [ -r "$cus" ]; then A_PNG=$cus; else app_icon "$A_ICON" || A_PNG=""; fi
        P_IMG[PIN_N]=$A_PNG
        if [ -n "$A_PNG" ]; then
            printf '%s_Ga=t,f=100,t=f,i=%d,q=2;%s%s' "$ESC" $((PIN_ID0 + PIN_N)) "$(printf '%s' "$A_PNG" | base64 -w0)" "$ST"
        fi
        PIN_N=$((PIN_N + 1))
    done
}

RUNCLS="|"
read_run() { # which pinned apps have a window open
    ((PIN_N > 0)) || return
    command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return
    local c i t
    local -a tk
    c=$(hyprctl clients -j 2>/dev/null | jq -r '"|" + ([.[] | (.class // "") | ascii_downcase | select(length > 0)] | join("|")) + "|"' 2>/dev/null) || return
    [ -n "$c" ] || return
    RUNCLS=$c
    for ((i = 0; i < PIN_N; i++)); do
        P_RUN[i]=""
        IFS='|' read -ra tk <<< "${P_CLS[i]}"
        for t in "${tk[@]}"; do
            [ -n "$t" ] && [[ $RUNCLS == *"|$t|"* ]] && { P_RUN[i]=1; break; }
        done
    done
}

pins_draw() { # the Pinned section: 4-line tiles, two per row (one in a narrow panel)
    PIN_PLACE=()
    ((PIN_N > 0)) || return
    local ncol=2 gap=1 tw inner lw i j k r tc cs lab pad HB SPC row1 row2
    ((W < 28)) && ncol=1
    tw=$(((W - 1 - (ncol - 1) * gap) / ncol)); inner=$((tw - 2)); lw=$((inner - 5))
    ((lw < 3)) && return
    ((R + 6 >= H)) && return                     # no room for even one row of tiles
    sec "Pinned"
    rep HB "─" "$inner"
    local -a ln
    for ((i = 0; i < PIN_N; i += ncol)); do
        ((R + 5 >= H)) && break                  # keep one line free: a newline on the last line would scroll
        ln=("" "" "" "")
        for ((j = i; j < i + ncol && j < PIN_N; j++)); do
            k=$((j - i)); cs=$((1 + k * (tw + gap)))
            tc=$M; [ -n "${P_RUN[j]}" ] && tc=$O
            fit lab "${P_LBL[j]}" "$lw"
            rep pad " " $((lw - ${#lab}))
            rep SPC " " 4
            if [ -n "${P_IMG[j]}" ]; then
                PIN_PLACE+=("$((R + 2)) $((cs + 1)) $j")
            else
                SPC="󰀻   "                       # no PNG icon: a glyph
            fi
            row1="${tc}│${X}${M}${SPC}${X} ${T}${lab}${X}${pad}${tc}│${X}"
            if [ -n "${P_RUN[j]}" ]; then
                fit lab "● open" "$lw"; rep pad " " $((lw - ${#lab}))
                row2="${tc}│${X}${SPC//?/ } ${O}${lab}${X}${pad}${tc}│${X}"
            else
                rep pad " " "$lw"
                row2="${tc}│${X}${SPC//?/ } ${pad}${tc}│${X}"
            fi
            local sp=""; ((k > 0)) && sp=" "
            ln[0]+="${sp}${tc}╭${HB}╮${X}"
            ln[1]+="${sp}${row1}"
            ln[2]+="${sp}${row2}"
            ln[3]+="${sp}${tc}╰${HB}╯${X}"
        done
        for r in 0 1 2 3; do
            L "${ln[$r]}"
            for ((j = i; j < i + ncol && j < PIN_N; j++)); do
                cs=$((1 + (j - i) * (tw + gap)))
                region "$cs" $((cs + tw - 1)) "pin $j"
            done
        done
    done
}

pins_place() { # after the text is drawn: put each icon over its tile (or hide the ones that left)
    local p row col j s="" now=" "
    for p in "${PIN_PLACE[@]}"; do
        read -r row col j <<< "$p"
        s+="${ESC}[${row};${col}H${ESC}_Ga=p,i=$((PIN_ID0 + j)),p=1,c=4,r=2,C=1,q=2${ST}"
        now+="$j "
    done
    for j in $PIN_PREV; do
        [[ $now == *" $j "* ]] || s+="${ESC}_Ga=d,d=i,i=$((PIN_ID0 + j)),p=1,q=2${ST}"
    done
    PIN_PREV=${now# }
    [ -n "$s" ] && printf '%s' "$s"
}

pin_launch() { # a new instance (also what a click does when the app isn't open)
    local i=$1 e=${P_EXEC[$1]}
    [ -n "$e" ] || return
    if [ "${P_TERM[$i]}" = true ]; then
        setsid -f "$DIR/tvkitty.sh" -e bash -c "exec $e" </dev/null >/dev/null 2>&1 9>&-
    else
        setsid -f bash -c "exec $e" </dev/null >/dev/null 2>&1 9>&-
    fi
}

pin_focus() { # focus the app's window; start it when there is none
    local i=$1 a=""
    if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
        a=$(hyprctl clients -j 2>/dev/null | jq -r --arg l "${P_CLS[$i]}" \
            '($l | split("|") | map(select(length > 0))) as $c
             | [.[] | select(.mapped != false) | select(. as $w | $c | any(. == (($w.class // "") | ascii_downcase)))] | .[0].address // empty' 2>/dev/null)
    fi
    if [ -n "$a" ]; then
        dispatch "hl.dsp.focus({ window = \"address:$a\" })" "focuswindow address:$a"
        need_ws=1
    else
        pin_launch "$i"
    fi
}

# ---------------------------------------------------------------- render
HEADLESS=""; [ "${1:-}" = --headless ] && HEADLESS=1
render() {
    [ -n "$HEADLESS" ] && return
    buf=$'\e[H'; R=0; RG=(); marq=""
    local IW=$((W - 4)) BW=$((W - 14)) t v x n lbl col
    ((BW < 4)) && BW=4

    local day hm dmy
    printf -v day '%(%A)T' -1
    printf -v hm '%(%H:%M)T' -1
    printf -v dmy '%(%d %B %Y)T' -1
    if ((rec_el >= 0)); then
        printf -v x '%d:%02d' $((rec_el / 60)) $((rec_el % 60))
        L "${RD}${BD}● REC${X} ${T}${x}${X}  ${M}■ stop${X}"; region 1 "$W" rec-stop
    fi
    local tmi lbl val
    for tmi in "${TIMERS[@]}"; do
        lbl=${tmi%%|*}; val=${tmi#*|}
        fit val "$val" $((W - 5))
        L "${Y}${BD}${lbl}${X} ${T}${val}${X}"; region 1 "$W" tools
    done
    L "${M}${day}${X}";        region 1 "$W" calendar
    L "${O}${BD}${hm}${X}";    region 1 "$W" calendar
    L "${T}${dmy}${X}";        region 1 "$W" calendar
    if [ -n "$upd" ]; then
        L "${Y}↑ update ${upd}${X} ${M}click${X}"; region 1 "$W" open-updates
    else
        L "${M}v${VER}${X}"
    fi
    L ""

    # Channels
    if [ -n "$act" ] && [ -n "${WSN[$act]:-}" ]; then
        fit t "${WSN[$act]}" $((W - 14))
        sec "Channels" "$t"
    else
        sec "Channels"
    fi
    local ws="" step=2 gapc=" "
    ((W < 23)) && { step=1; gapc=""; }     # narrow panel: no spaces between channels
    for n in 1 2 3 4 5 6 7 8 9 10; do
        lbl=$((n % 10))
        if [ "$n" = "$act" ]; then ws+="${O}${RV}${lbl}${X}${gapc}"
        elif [[ $occ == *" $n "* ]]; then ws+="${T}${lbl}${X}${gapc}"
        else ws+="${M}·${X}${gapc}"
        fi
    done
    L "  $ws"
    for n in 1 2 3 4 5 6 7 8 9 10; do
        col=$((3 + step * (n - 1)))
        region "$col" $((col + step - 1)) "ws $n"
    done
    if [ -n "$win_title" ]; then
        mq t "$win_title" $((W - 6)) 0
        L "  ${M}▸${X} ${T}${t}${X}"
    fi
    L ""

    # Signal
    sec "Signal"
    bar v "$c" "$BW";  printf -v x '%3d' "$c";  L "  ${M}CPU${X} ${O}${v}${X} ${x}%"; region 1 "$W" btop
    bar v "$mp" "$BW"; printf -v x '%3d' "$mp"; L "  ${M}RAM${X} ${B}${v}${X} ${x}%"; region 1 "$W" btop
    if [ -n "$vol" ]; then
        if [ -n "$mute" ]; then
            bar v 0 "$BW"; L "  ${M}VOL ${v} mute${X}"
        else
            bar v "$vol" "$BW"; printf -v x '%3d' "$vol"; L "  ${M}VOL${X} ${G}${v}${X} ${x}%"
        fi
        region 1 6 vol; region 7 $((6 + BW)) "volbar 7 $BW"; region $((7 + BW)) "$W" vol
    fi
    if [ -n "$bri" ]; then
        bar v "$bri" "$BW"; printf -v x '%3d' "$bri"; L "  ${M}BRI${X} ${Y}${v}${X} ${x}%"
        region 1 6 bri; region 7 $((6 + BW)) "bribar 7 $BW"; region $((7 + BW)) "$W" bri
    fi
    if [ -n "$batp" ]; then
        local bs=" "
        case "$bst" in Charging) bs="+" ;; Full) bs="=" ;; esac
        bar v "$batp" "$BW"; printf -v x '%3d' "$batp"; L "  ${M}BAT${X} ${G}${v}${X} ${x}% ${M}${bs}${X}"
    fi
    if [ -n "$net" ]; then
        local nb="" lv k
        if ((net_sig >= 0)); then
            lv=$(( (net_sig + 24) / 25 ))           # 0..4 bars
            for k in 1 2 3 4; do
                if ((k <= lv)); then nb+="${G}${SP[$((k * 2 - 1))]}"; else nb+="${M}${SP[$((k * 2 - 1))]}"; fi
            done
            nb+="$X "
        fi
        fit t "$net" $((W - 6 - (net_sig >= 0 ? 5 : 0)))
        if [ "$net" = offline ]; then L "  ${M}NET${X} ${RD}offline${X}"
        else L "  ${M}NET${X} ${nb}${T}${t}${X}"; fi
        region 1 "$W" net
    fi
    if [ -n "$bt" ]; then
        if [ "$bt" = off ]; then L "  ${M}BT  off${X}"
        elif [ "$bt" = on ]; then L "  ${M}BT${X}  ${T}on${X}"
        else fit t "$bt" $((W - 7)); L "  ${M}BT${X}  ${B}${t}${X}"; fi
        region 1 "$W" bt
    fi
    if ((upd_n > 0)); then
        L "  ${M}UPD${X} ${Y}${BD}${upd_n}${X} ${T}updates${X}"; region 1 "$W" sysupdate
    fi
    if [ -n "$pwr" ]; then
        local pc=$T
        case "$pwr" in performance) pc=$O ;; power-saver) pc=$G ;; esac
        L "  ${M}PWR${X} ${pc}${pwr}${X}"; region 1 "$W" pwr
    fi
    if [ "$SHOW_MSG" != no ] && command -v makoctl >/dev/null 2>&1; then
        local mtxt="${M}none${X}" mlen=4 dtxt="${M}dnd${X}"
        ((msg_new > 0)) && { mtxt="${O}${BD}${msg_new} new${X}"; mlen=$((${#msg_new} + 4)); }
        [ -n "$dnd" ] && dtxt="${RD}${BD}dnd on${X}"
        L "  ${M}MSG${X} ${mtxt}  ${dtxt}"
        region 3 $((6 + mlen)) msg
        region $((8 + mlen)) "$W" dnd
    fi
    local spark=""
    for v in "${hist[@]}"; do spark+="${SP[$((v * 7 / 100))]}"; done
    L "  ${O}${spark}${X}"
    L ""

    # Now playing
    if [ -z "$P" ]; then
        eq_n=0
        sec "Now playing"
        L "  ${M}nothing playing${X}"
    else
        local pname=${P%%.*} state="${M}paused${X}"
        [ "$m_status" = Playing ] && state="${G}playing${X}"
        [ "$m_status" = Stopped ] && state="${M}stopped${X}"
        # "▌ Now playing" is 13 columns; the equalizer fills the rest of the line.
        eq_n=0
        if [ -n "$eqpid" ]; then
            eq_n=$((W - 16)); ((eq_n > 24)) && eq_n=24
        fi
        if ((eq_n >= 3)); then
            local e
            eq_read; eq_str e "$eq_n"; eq_last=$e
            L "${O}▌ ${BD}Now playing${X}  ${e}"
            eq_row=$R; eq_col=16
        else
            eq_n=0
            sec "Now playing"
        fi
        if ((${#players[@]} > 1)); then
            local idx=1 i
            for i in "${!players[@]}"; do [ "${players[$i]}" = "$P" ] && idx=$((i + 1)); done
            L "  ${T}${pname}${X} ${M}${idx}/${#players[@]} ⇄${X} ${state}"
        else
            L "  ${T}${pname}${X} ${state}"
        fi
        region 1 "$W" player-next

        mq t "$m_title" "$IW" 0;   L "  ${T}${BD}${t}${X}"
        if [ -n "$m_artist" ]; then mq t "$m_artist" "$IW" 3; L "  ${O}${t}${X}"; fi
        if [ -n "$m_album" ];  then fit t "$m_album" "$IW";   L "  ${M}${t}${X}"; fi

        local pos=$m_pos tp tl
        [ "$m_status" = Playing ] && [ -n "$m_haspos" ] && pos=$((m_pos + now_us - m_at))
        if ((m_len > 0)); then
            local pw fill rest c1
            ((pos > m_len)) && pos=$m_len; ((pos < 0)) && pos=0
            if [ -n "$m_haspos" ]; then tm tp "$pos"; else tp="-:--"; fi
            tm tl "$m_len"
            pw=$((IW - ${#tp} - ${#tl} - 2))
            if ((pw >= 3)); then
                local done_=$((pos * (pw - 1) / m_len))
                rep fill "━" "$done_"
                rep rest "─" $((pw - 1 - done_))
                L "  ${M}${tp}${X} ${O}${fill}${T}●${M}${rest}${X} ${M}${tl}${X}"
                c1=$((3 + ${#tp} + 1))
                region "$c1" $((c1 + pw - 1)) "seek $c1 $((c1 + pw - 1))"
            else
                L "  ${M}${tp} / ${tl}${X}"
            fi
        elif [ -n "$m_haspos" ] && ((m_pos > 0)); then
            tm tp "$pos"
            L "  ${M}${tp} ${O}●${M} elapsed${X}"
        else
            if ((W < 30)); then t="no progress info"; else t="no progress from ${pname}"; fi
            fit t "$t" "$IW"
            L "  ${M}${t}${X}"
        fi

        local pp=$I_PLAY
        [ "$m_status" = Playing ] && pp=$I_PAUSE
        L "  ${O}[${X} ${T}${I_PREV}${X} ${O}]${X} ${O}[${X} ${T}${BD}${pp}${X} ${O}]${X} ${O}[${X} ${T}${I_NEXT}${X} ${O}]${X}"
        region 3 7 prev; region 9 13 toggle; region 15 19 next

        local narrow=""
        ((W < 26)) && narrow=1
        local sl="shuffle" ll="repeat" li=$I_LOOP sc=$M lc=$M line="  " p1=3 p2
        [ -n "$narrow" ] && { sl="shuf"; ll="rep"; }
        [ "$m_shuf" = On ] && sc=$O
        case "$m_loop" in
            Playlist) lc=$O; [ -n "$narrow" ] && ll="all" || ll="repeat all" ;;
            Track)    lc=$O; li=$I_LOOP1; [ -n "$narrow" ] && ll="one" || ll="repeat one" ;;
        esac
        if [ -z "$m_shuf" ] && [ -z "$m_loop" ]; then
            if [ -n "$narrow" ]; then t="shuf/rep: n/a"; else t="shuffle/repeat: n/a"; fi
            fit t "$t" "$IW"
            L "  ${M}${t}${X}"
        else
            [ -n "$m_shuf" ] && line+="${sc}${I_SHUF} ${sl}${X}  " || line+="${M}${I_SHUF} ${sl}${X}  "
            [ -n "$m_loop" ] && line+="${lc}${li} ${ll}${X}" || line+="${M}${li} ${ll}${X}"
            L "$line"
            p2=$((p1 + 2 + ${#sl} + 2))
            [ -n "$m_shuf" ] && region "$p1" $((p1 + 1 + ${#sl})) shuffle
            [ -n "$m_loop" ] && region "$p2" $((p2 + 1 + ${#ll})) loop
        fi
    fi
    L ""

    pins_draw

    printf '%s\e[J' "$buf"
    pins_place
}

# ---------------------------------------------------------------- actions
dispatch() { # Lua-config Hyprland first, then the classic dispatcher syntax
    hyprctl dispatch "$1" >/dev/null 2>&1 || { [ -n "$2" ] && hyprctl dispatch $2 >/dev/null 2>&1; }
}
pl() { [ -n "$P" ] && playerctl -p "$P" "$@" >/dev/null 2>&1; }
open_term() { # open_term <class> <w> <h> <kitty args...>: floating, centered
    "$DIR/tvfloat.sh" "$1" "$2" "$3" "$DIR/tvkitty.sh" --class "$1" "${@:4}" &
}

act_on() { # act_on <button> <action...>
    local b=$1 a=$2
    shift 2
    case "$a" in
        ws)
            local t=""
            case "$b" in 0) t=$1; act=$1 ;; 64) t=e-1 ;; 65) t=e+1 ;; esac
            [ -n "$t" ] || return
            if [ -n "$FX_SWITCH" ]; then
                "$DIR/tvfx.sh" switch "$t" &
            elif [ "$b" = 0 ]; then
                dispatch "hl.dsp.focus({ workspace = $t })" "workspace $t"
            else
                dispatch "hl.dsp.focus({ workspace = \"$t\" })" "workspace $t"
            fi
            need_ws=1 ;;
        prev)   [ "$b" = 0 ] && { pl previous; media_due=$((now_us + 250000)); } ;;
        next)   [ "$b" = 0 ] && { pl next; media_due=$((now_us + 250000)); } ;;
        toggle)
            [ "$b" = 0 ] || return
            pl play-pause
            # Show the change at once; the real state is read back shortly after.
            if [ "$m_status" = Playing ]; then m_pos=$((m_pos + now_us - m_at)); m_status=Paused
            else m_status=Playing; fi
            m_at=$now_us
            media_due=$((now_us + 300000)) ;;
        seek)
            ((m_len > 0)) || return
            local pos
            case "$b" in
                0)  pos=$(( (mx - $1) * m_len / ($2 - $1 + 1) )) ;;
                64|65)
                    # (strings can't be compared inside $(( )): "Paused" == "Playing" was true there)
                    local el=0
                    [ "$m_status" = Playing ] && el=$((now_us - m_at))
                    if [ "$b" = 64 ]; then pos=$((m_pos + el + 5000000)); else pos=$((m_pos + el - 5000000)); fi ;;
                *)  return ;;
            esac
            ((pos < 0)) && pos=0; ((pos > m_len)) && pos=$m_len
            pl position $((pos / 1000000))
            m_pos=$pos; m_at=$now_us; m_haspos=1
            media_due=$((now_us + 400000)) ;;
        shuffle) [ "$b" = 0 ] && { pl shuffle Toggle; media_due=$((now_us + 200000)); } ;;
        loop)
            [ "$b" = 0 ] || return
            case "$m_loop" in None) pl loop Playlist ;; Playlist) pl loop Track ;; *) pl loop None ;; esac
            media_due=$((now_us + 200000)) ;;
        player-next)
            [ "$b" = 0 ] && ((${#players[@]} > 1)) || return
            local i
            for i in "${!players[@]}"; do
                if [ "${players[$i]}" = "$P" ]; then sel_player=${players[$(((i + 1) % ${#players[@]}))]}; break; fi
            done
            read_media ;;
        vol)
            case "$b" in
                0)  wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle >/dev/null 2>&1 ;;
                64) wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+ >/dev/null 2>&1 ;;
                65) wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- >/dev/null 2>&1 ;;
            esac
            "$DIR/tvfx.sh" osd volume &
            read_vol ;;
        volbar|bribar)
            case "$b" in
                0)  drag=${a%bar}; drag_c1=$1; drag_w=$2; drag_osd=0
                    [ "$drag" = vol ] && [ -n "$mute" ] && wpctl set-mute @DEFAULT_AUDIO_SINK@ 0 >/dev/null 2>&1
                    drag_to "$mx"; drag_apply ;;
                *)  act_on "$b" "${a%bar}" ;;
            esac ;;
        bri)
            case "$b" in
                64) brightnessctl -q set +5% >/dev/null 2>&1 ;;
                65) brightnessctl -q -n 1 set 5%- >/dev/null 2>&1 ;;
            esac
            "$DIR/tvfx.sh" osd brightness &
            read_bri ;;
        btop)         [ "$b" = 0 ] && open_term tvsystem 1000 650 -e btop ;;
        calendar)     [ "$b" = 0 ] && open_term tvcal 300 300 -o font_size=11 "$DIR/tvcal.sh" ;;
        tools)        [ "$b" = 0 ] && open_term tvtools 760 480 -o font_size=10 "$DIR/tvtools.sh" ;;
        sysupdate)    [ "$b" = 0 ] && { open_term tvupdate 900 600 -o font_size=10 "$DIR/tvsysupdate.sh" run; upd_age=0; } ;;
        bt)
            [ "$b" = 0 ] || return
            if command -v bluetui >/dev/null 2>&1; then open_term tvbt 900 600 -e bluetui
            elif command -v blueman-manager >/dev/null 2>&1; then setsid -f blueman-manager </dev/null >/dev/null 2>&1
            else open_term tvbt 900 600 -e bluetoothctl; fi ;;
        net)          [ "$b" = 0 ] && open_term tvnet 900 600 "$DIR/tvnet.sh" ;;
        msg)          [ "$b" = 0 ] && { open_term tvnotif 640 520 -o font_size=10 "$DIR/tvnotif.sh"; msg_new=0; } ;;
        dnd)          [ "$b" = 0 ] && { makoctl mode -t do-not-disturb >/dev/null 2>&1; read_msg; } ;;
        rec-stop)     [ "$b" = 0 ] && { "$DIR/tvcapture.sh" stop & rec_el=-1; } ;;
        pwr)
            [ "$b" = 0 ] && ((${#pwrs[@]})) || return
            local order=(power-saver balanced performance) nx="" i j
            for i in "${!order[@]}"; do
                [ "${order[$i]}" = "$pwr" ] || continue
                for j in 1 2 3; do
                    local cand=${order[$(((i + j) % 3))]}
                    [[ " ${pwrs[*]} " == *" $cand "* ]] && { nx=$cand; break; }
                done
            done
            [ -n "$nx" ] && powerprofilesctl set "$nx" >/dev/null 2>&1
            read_pwr ;;
        pin)
            case "$b" in
                0) pin_focus "$1" ;;
                2) pin_launch "$1" ;;
            esac ;;
        open-updates) [ "$b" = 0 ] && open_term tvsettings 780 560 -o font_size=10 -e "$DIR/tvupdate.sh" menu ;;
    esac
}

# ---------------------------------------------------------------- slider drag
# Press on a VOL/BRI bar starts a drag; moving with the button held sets the value
# under the pointer; releasing ends it. Values are applied once per input batch.
drag=""; drag_c1=0; drag_w=1; drag_val=-1; drag_pending=0; drag_osd=0
drag_to() { # drag_to <col>: value for that column (cell k filled up to and including it)
    local k=$(($1 - drag_c1)) v
    if ((k < 0)); then v=0
    elif ((k >= drag_w)); then v=100
    else v=$((((k + 1) * 100 + drag_w - 1) / drag_w))
    fi
    [ "$drag" = bri ] && ((v < 5)) && v=5          # never black out the screen
    ((v == drag_val)) && return
    drag_val=$v; drag_pending=1; dirty=1
    if [ "$drag" = vol ]; then vol=$v; mute=""; else bri=$v; fi
}
drag_apply() {
    ((drag_pending)) || return
    drag_pending=0
    if [ "$drag" = vol ]; then wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ "${drag_val}%" >/dev/null 2>&1
    else brightnessctl -q set "${drag_val}%" >/dev/null 2>&1; fi
    if ((now_us - drag_osd >= 150000)); then     # the on-screen bar, at most ~7 times a second
        drag_osd=$now_us
        if [ "$drag" = vol ]; then "$DIR/tvfx.sh" osd volume & else "$DIR/tvfx.sh" osd brightness & fi
    fi
}
drag_end() {
    [ -n "$drag" ] || return
    drag_apply
    if [ "$drag" = vol ]; then "$DIR/tvfx.sh" osd volume &
    else "$DIR/tvfx.sh" osd brightness &
    fi
    drag=""; drag_val=-1; dirty=1
}

mx=0
region_at() { # region_at <col> <row> -> sets HIT to "c1 c2 action..." or ""
    local r a c1 c2 rest
    HIT=""
    for r in "${RG[@]}"; do
        read -r a c1 c2 rest <<<"$r"
        if (( a == $2 && $1 >= c1 && $1 <= c2 )); then HIT="$c1 $c2 $rest"; return; fi
    done
}

click() { # click <button> <col> <row>
    local b=$1 c1 c2 rest
    mx=$2
    if [ -n "$drag" ]; then
        if ((b == 32)); then drag_to "$2"; return; fi   # moved with the left button held
        ((b >= 33 && b < 64)) && drag_end                # moved with no button: release was missed
    fi
    region_at "$2" "$3"
    if ((b >= 32 && b < 64)); then
        # Mouse moved: show a hand pointer over clickable things (no redraw needed).
        local want=default
        [ -n "$HIT" ] && want=pointer
        [[ $HIT == *bar\ * ]] && want=ew-resize
        if [ "$want" != "$hover" ]; then hover=$want; printf '\e]22;%s\e\\' "$want"; fi
        return
    fi
    # Only presses of the left button and the wheel
    case "$b" in 0|64|65) ;; 2) [[ $HIT == *" pin "* ]] || return ;; *) return ;; esac
    dirty=1
    [ -n "$HIT" ] || return
    read -r c1 c2 rest <<<"$HIT"
    act_on "$b" $rest
}

handle() {
    case "$1" in
        mouse\ *)
            local _ b x y
            read -r _ b x y <<<"$1"
            [[ $b =~ ^[0-9]+$ && $x =~ ^[0-9]+$ && $y =~ ^[0-9]+$ ]] && click "$b" "$x" "$y" ;;
        mouseup\ *) drag_end ;;
        slow) [ -r "$SLOWF" ] && . "$SLOWF"; dirty=1 ;;
        activewindow\>\>*)
            local rest=${1#activewindow>>}
            win_title=${rest#*,}
            need_ws=1; dirty=1 ;;
        *) need_ws=1; dirty=1 ;;
    esac
}

# ---------------------------------------------------------------- main loop
now_us=${EPOCHREALTIME//[.,]/}
winch=1
trap 'winch=1' WINCH        # panel width: asked again only when it changes
[ -n "$HEADLESS" ] || slow_worker &
[ -n "$HEADLESS" ] || pins_init
read_window
full=1
last_full=0
while :; do
    now_us=${EPOCHREALTIME//[.,]/}
    if ((EPOCHSECONDS != last_tick)); then
        last_tick=$EPOCHSECONDS
        if ((winch)); then
            winch=0; x=$(tput cols 2>/dev/null); [[ $x =~ ^[0-9]+$ ]] && W=$x
            x=$(tput lines 2>/dev/null); [[ $x =~ ^[0-9]+$ ]] && H=$x
        fi
        if [ -n "$HEADLESS" ]; then read_timers    # hidden: only what does something on its own
        else read_cpu; read_mem; [ -z "$drag" ] && { read_vol; read_bri; }; read_bat; read_media; read_rec; read_timers; fi
        if ((EPOCHSECONDS - slow_tick >= 5)); then
            slow_tick=$EPOCHSECONDS
            read_latest
            [ "$SHOW_UPD" != no ] && read_upd
        fi
        eq_manage
        # Channels come from Hyprland's events instant; without them (no socat) poll each
        # second, with them only a safety refresh every 10 s.
        { [ -z "$EV" ] || ((EPOCHSECONDS % 10 == 0)); } && need_ws=1
        full=1
    elif ((media_due && now_us >= media_due)); then
        media_due=0
        read_media
        full=1
    fi
    [ -n "$marq" ] && ((now_us - last_full >= 180000)) && full=1
    if ((need_ws)); then
        need_ws=0; read_ws; read_run; full=1
        # "No signal" on an empty channel (tvfx.sh draws it).
        if [ "$FX_NOSIG" != off ] && [ -n "$act" ]; then
            want=off
            [[ $occ == *" $act "* ]] || want=on
            if [ "$want" != "$ns_state" ]; then ns_state=$want; "$DIR/tvfx.sh" nosignal "$want" & fi
        fi
    fi

    if ((full)); then
        render
        full=0
        last_full=$now_us
    elif ((eq_n)); then
        eq_draw
    fi

    # Wait for input. 15 fps while the equalizer runs, 5 fps while text scrolls,
    # otherwise once a second (events and clicks always redraw at once).
    if ((eq_n)); then to=0.066
    elif [ -n "$marq" ] || ((media_due)); then to=0.18
    elif [ -z "$EV" ]; then to=0.25
    else to=1
    fi
    if read -r -t "$to" -u 3 line; then
        now_us=${EPOCHREALTIME//[.,]/}
        dirty=0
        handle "$line"
        while read -r -t 0.01 -u 3 line; do handle "$line"; done
        drag_apply
        ((dirty)) && full=1
    fi
done

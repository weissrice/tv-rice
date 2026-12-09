#!/usr/bin/env bash
# Tools popup (SUPER+X): timer, pomodoro, stopwatch, sleep timer, calculator, notes, emoji.
# Running timers live in small files; the panel shows them and fires them when they end.
#   tvtools.sh            the popup
#   tvtools.sh emoji      the emoji picker on its own
. "$(dirname "$(readlink -f "$0")")/lib.sh"
. "$DIR/lib-ui.sh"
RT="${XDG_RUNTIME_DIR:-/tmp}"
TIMER="$RT/hypr-tv-timer"          # "<end epoch>|<label>"
POMO="$RT/hypr-tv-pomo"            # "<phase work|break|long>|<end epoch>|<round 1-4>"
SW="$RT/hypr-tv-stopwatch"         # "run|<start>" or "stop|<elapsed seconds>"
SLEEP="$RT/hypr-tv-sleep"          # "<end epoch>|<action>"
NOTES="${XDG_DATA_HOME:-$HOME/.local/share}/hypr-tv/notes.md"

mmss() { local s=$1; ((s < 0)) && s=0
    if ((s >= 3600)); then printf '%d:%02d:%02d' $((s / 3600)) $((s % 3600 / 60)) $((s % 60))
    else printf '%d:%02d' $((s / 60)) $((s % 60)); fi; }

parse_duration() { # "5" = 5 min, "1:30" = 1 min 30 s, "1h20" "90s" "2m" -> seconds in DUR
    local v=${1// /}
    DUR=""
    if [[ $v =~ ^([0-9]+)$ ]]; then DUR=$((v * 60))
    elif [[ $v =~ ^([0-9]+):([0-9]{1,2})$ ]]; then DUR=$((BASH_REMATCH[1] * 60 + 10#${BASH_REMATCH[2]}))
    elif [[ $v =~ ^([0-9]+)h([0-9]*)m?$ ]]; then DUR=$((BASH_REMATCH[1] * 3600 + ${BASH_REMATCH[2]:-0} * 60))
    elif [[ $v =~ ^([0-9]+)m$ ]]; then DUR=$((BASH_REMATCH[1] * 60))
    elif [[ $v =~ ^([0-9]+)s$ ]]; then DUR=${BASH_REMATCH[1]}
    fi
    [ -n "$DUR" ] && ((DUR > 0))
}

note() { command -v notify-send >/dev/null 2>&1 && notify-send -a "TV tools" "$@"; }

# ------------------------------------------------------------------ status lines for the menu
status_lines() {
    local now=$EPOCHSECONDS e l ph r st v a
    STATUS=()
    if [ -r "$TIMER" ]; then IFS='|' read -r e l < "$TIMER"; STATUS+=("Timer ${l:+($l) }$(mmss $((e - now))) left"); fi
    if [ -r "$POMO" ]; then IFS='|' read -r ph e r < "$POMO"; STATUS+=("Pomodoro: $ph $(mmss $((e - now))) (round $r/4)"); fi
    if [ -r "$SW" ]; then IFS='|' read -r st v < "$SW"
        if [ "$st" = run ]; then STATUS+=("Stopwatch $(mmss $((now - v))) running"); else STATUS+=("Stopwatch $(mmss "$v") stopped"); fi
    fi
    if [ -r "$SLEEP" ]; then IFS='|' read -r e a < "$SLEEP"; STATUS+=("Sleep timer: $a in $(mmss $((e - now)))"); fi
}

# ------------------------------------------------------------------ tools
t_timer() {
    if [ -r "$TIMER" ]; then
        ui_confirm "A timer is running. Cancel it?" "Cancel timer" "Keep it" && { rm -f "$TIMER"; MSG="timer cancelled"; }
        return
    fi
    ui_prompt "Timer length" "minutes (5), m:ss (1:30), or 1h20, 90s" ""
    parse_duration "$UI_VAL" || { MSG="not a time: $UI_VAL"; return; }
    local d=$DUR
    ui_prompt "Label (optional)" "e.g. tea, laundry" ""
    printf '%s|%s\n' $((EPOCHSECONDS + d)) "${UI_VAL//|/}" > "$TIMER"
    MSG="timer set for $(mmss "$d")"
}

t_pomo() {
    if [ -r "$POMO" ]; then
        ui_confirm "Pomodoro is running. Stop it?" "Stop" "Keep going" && { rm -f "$POMO"; MSG="pomodoro stopped"; }
        return
    fi
    printf 'work|%s|1\n' $((EPOCHSECONDS + 25 * 60)) > "$POMO"
    MSG="pomodoro: 25 min of work, then a 5 min break"
}

t_stopwatch() {
    local st v
    if [ -r "$SW" ]; then
        IFS='|' read -r st v < "$SW"
        if [ "$st" = run ]; then
            ui_choose "Stopwatch $(mmss $((EPOCHSECONDS - v)))" "Stop" "Reset" "Back" || return
            case "$UI_PICK" in
                0) printf 'stop|%s\n' $((EPOCHSECONDS - v)) > "$SW"; MSG="stopwatch stopped" ;;
                1) rm -f "$SW"; MSG="stopwatch reset" ;;
            esac
        else
            ui_choose "Stopwatch $(mmss "$v") (stopped)" "Continue" "Reset" "Back" || return
            case "$UI_PICK" in
                0) printf 'run|%s\n' $((EPOCHSECONDS - v)) > "$SW"; MSG="stopwatch running" ;;
                1) rm -f "$SW"; MSG="stopwatch reset" ;;
            esac
        fi
    else
        printf 'run|%s\n' "$EPOCHSECONDS" > "$SW"; MSG="stopwatch started"
    fi
}

t_sleep() {
    local act
    act=$(get sleep_action)
    ui_choose "Sleep timer ($act when it ends; change in settings)" \
        "15 minutes" "30 minutes" "45 minutes" "60 minutes" "90 minutes" "Off" || return
    local mins=(15 30 45 60 90)
    if ((UI_PICK == 5)); then rm -f "$SLEEP"; MSG="sleep timer off"; return; fi
    printf '%s|%s\n' $((EPOCHSECONDS + ${mins[$UI_PICK]} * 60)) "$act" > "$SLEEP"
    MSG="sleep timer: $act in ${mins[$UI_PICK]} minutes"
}

t_calc() {
    ui_pause_mouse
    printf '\e[H\e[2J %s▌ %sCalculator%s   %stype a sum, Enter; empty line or Ctrl+D to go back%s\n\n' "$UO" "$UB" "$UX" "$UM" "$UX"
    local expr res
    while IFS= read -r -e -p "  ${UO}>${UX} " expr; do
        [ -n "$expr" ] || break
        history -s "$expr"
        if command -v qalc >/dev/null 2>&1; then res=$(qalc -t -- "$expr" 2>&1)
        elif command -v bc >/dev/null 2>&1; then res=$(echo "scale=10; ${expr//x/*}" | bc -l 2>&1 | sed -e 's/\.0*$//' -e '/\./ s/0*$//')
        else res=$(awk "BEGIN { print ${expr//[^0-9+*\/().%^ -]/} }" 2>&1); fi
        printf '  %s= %s%s\n' "$UG$UB" "$res" "$UX"
        printf '%s' "$res" | wl-copy 2>/dev/null
    done
    ui_resume_mouse
}

t_notes() {
    mkdir -p "$(dirname "$NOTES")"
    [ -e "$NOTES" ] || printf '# Notes\n\n' > "$NOTES"
    ui_pause_mouse
    local ed=${EDITOR:-}
    [ -n "$ed" ] || for e in micro nano nvim vim vi; do command -v "$e" >/dev/null 2>&1 && { ed=$e; break; }; done
    "${ed:-nano}" "$NOTES"
    ui_resume_mouse
}

t_emoji() {
    local pick
    pick=$(wofi --dmenu --prompt emoji --insensitive --cache-file /dev/null --width 420 --height 460 \
        --style "$RT/hypr-tv-wofi.css" < "$DIR/emoji.txt" 2>/dev/null) || return
    pick=${pick%% *}
    [ -n "$pick" ] || return
    printf '%s' "$pick" | wl-copy
    note "Emoji copied" "$pick"
}

# ------------------------------------------------------------------ main
if [ "${1:-}" = emoji ]; then
    sed "s/@ACCENT@/#$(get accent)/g" "$DIR/wofi.css" > "$RT/hypr-tv-wofi.css"
    t_emoji; exit 0
fi

ui_init
MSG=""
while :; do
    status_lines
    local_items=("⏲  Timer" "🍅 Pomodoro (25 / 5)" "⏱  Stopwatch" "☾  Sleep timer" "∑  Calculator" "✎  Notes" "☺  Emoji picker")
    title="Tools"
    ((${#STATUS[@]})) && title="Tools   ${UM}$(IFS='·'; echo "${STATUS[*]}" | sed 's/·/  ·  /g')${UX}"
    [ -n "$MSG" ] && title+="   ${UO}${MSG}${UX}"
    UI_START=${last_pick:-0}
    ui_choose "$title" "${local_items[@]}" || exit 0
    last_pick=$UI_PICK; UI_START=0
    MSG=""
    case "$UI_PICK" in
        0) t_timer ;;
        1) t_pomo ;;
        2) t_stopwatch ;;
        3) t_sleep ;;
        4) t_calc ;;
        5) t_notes ;;
        6) sed "s/@ACCENT@/#$(get accent)/g" "$DIR/wofi.css" > "$RT/hypr-tv-wofi.css"
           ui_done; t_emoji; exit 0 ;;
    esac
done

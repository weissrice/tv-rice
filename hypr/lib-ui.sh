#!/usr/bin/env bash
# Shared terminal UI for the rice's popups (settings, tools, remote). Source after lib.sh.
#   ui_init / ui_done           set up / restore the terminal (mouse on, cursor hidden)
#   ui_read_event [timeout]     -> EV = up down left right enter esc backspace char click
#                                  wheelup wheeldown pgup pgdn home end none other
#                                  drag release (only with mouse mode 1002 on)
#                                  (EV_CH for char, EV_X / EV_Y for mouse)
#   ui_pending                  true if more input is already waiting (to batch fast scrolling)
#   ui_choose <title> <items>   -> UI_PICK index, or -1
#   ui_confirm <text> [yes] [no] -> 0 for yes
#   ui_prompt <label> <hint> [default] -> UI_VAL
#   ui_run <title> <command...> -> runs it in this window, shows its output, waits for OK

UO=$(rgb "$(get accent)")
UT=$(rgb "$(pcolor on_surface d9cdbd)"); UM=$(rgb "$(pcolor outline 7a6a5c)"); UG=$'\e[38;2;106;153;85m'; UR=$'\e[38;2;224;90;90m'
UD=$(rgb "$(pcolor outline_variant 463c34)"); UB=$'\e[1m'; UX=$'\e[0m'; USEL=$(rgbbg "$(pcolor surface_container_high 221a16)")

ui_init() {
    stty -echo -icanon min 1 time 0 2>/dev/null
    # Alternate screen: no scrollback, so nothing can scroll the view into old leftovers.
    printf '\e[?1049h\e[?25l\e[?7l\e[?1000h\e[?1006h\e[2J'
    trap ui_done EXIT
}
ui_done() {
    printf '\e[?25h\e[?7h\e[?1000l\e[?1006l\e]22;default\e\\\e[?1049l'
    stty sane 2>/dev/null
}
ui_pause_mouse()  { printf '\e[?7h\e[?1000l\e[?1006l\e[?25h'; stty sane 2>/dev/null; }
ui_resume_mouse() { stty -echo -icanon min 1 time 0 2>/dev/null; printf '\e[?1049h\e[?7l\e[?25l\e[?1000h\e[?1006h\e[2J'; }

ui_size() { read -r UI_ROWS UI_COLS < <(stty size 2>/dev/null || echo "24 80"); }

ui_pending() { read -t 0 -N 0 2>/dev/null; }

ui_read_event() {
    local k a b c s mb
    EV=""; EV_CH=""
    if [ -n "${1:-}" ]; then
        IFS= read -rsn1 -t "$1" k || { EV=none; return 1; }
    else
        IFS= read -rsn1 k || { EV=eof; return 1; }
    fi
    case "$k" in
        $'\e')
            IFS= read -rsn1 -t 0.02 a || { EV=esc; return 0; }
            if [ "$a" = "[" ] || [ "$a" = O ]; then
                IFS= read -rsn1 -t 0.02 b
                case "$b" in
                    A) EV=up ;; B) EV=down ;; C) EV=right ;; D) EV=left ;; H) EV=home ;; F) EV=end ;; Z) EV=backtab ;;
                    5|6) IFS= read -rsn1 -t 0.02 c; [ "$b" = 5 ] && EV=pgup || EV=pgdn ;;
                    "<")
                        s=""
                        while IFS= read -rsn1 -t 0.05 c; do case "$c" in M|m) break ;; esac; s+=$c; done
                        IFS=';' read -r mb EV_X EV_Y <<<"$s"
                        if [ "$c" = m ]; then EV=release
                        else
                            case "$mb" in 0) EV=click ;; 2) EV=rclick ;; 32) EV=drag ;; 64) EV=wheelup ;; 65) EV=wheeldown ;; *) EV=other ;; esac
                        fi ;;
                    *) EV=other ;;
                esac
            else
                EV=esc
            fi ;;
        "") EV=enter ;;
        $'\x7f'|$'\b') EV=backspace ;;
        *) EV=char; EV_CH=$k ;;
    esac
    return 0
}

ui_choose() { # ui_choose <title> <items...>
    local title=$1 i=${UI_START:-0} n top=0 rows
    shift
    local items=("$@")
    n=${#items[@]}
    UI_PICK=-1
    while :; do
        ui_size; rows=$((UI_ROWS - 5)); ((rows < 3)) && rows=3
        ((i < top)) && top=$i; ((i >= top + rows)) && top=$((i - rows + 1))
        local out=$'\e[H'" ${UO}▌ ${UB}${title}${UX}"$'\e[K\n\e[K\n' k
        for ((k = top; k < top + rows && k < n; k++)); do
            if ((k == i)); then out+="${USEL} ${UO}▸ ${UB}${items[$k]}${UX}${USEL}"$'\e[K'"${UX}"$'\n'
            else out+="   ${UT}${items[$k]}${UX}"$'\e[K\n'; fi
        done
        out+=$'\e[J\n'" ${UM}↑↓ move  Enter choose  Esc back${UX}"
        printf '%s' "$out"
        ui_read_event
        while :; do
            case "$EV" in
                up|wheelup) ((i > 0)) && ((i--)) ;;
                down|wheeldown) ((i < n - 1)) && ((i++)) ;;
                home) i=0 ;; end) i=$((n - 1)) ;;
                enter) UI_PICK=$i; printf '\e[2J'; return 0 ;;
                esc|eof) printf '\e[2J'; return 1 ;;
                char) [ "$EV_CH" = q ] && { printf '\e[2J'; return 1; }
                      [ "$EV_CH" = k ] && ((i > 0)) && ((i--))
                      [ "$EV_CH" = j ] && ((i < n - 1)) && ((i++)) ;;
                click)
                    local idx=$((top + EV_Y - 3))
                    if ((idx >= 0 && idx < n)); then
                        if ((idx == i)); then UI_PICK=$i; printf '\e[2J'; return 0; fi
                        i=$idx
                    fi ;;
            esac
            ui_pending || break
            ui_read_event 0.001 || break
        done
    done
}

ui_confirm() { # ui_confirm <text> [yes label] [no label]
    local text=$1 yes=${2:-Yes} no=${3:-Cancel} s=1
    while :; do
        local b1="  ${yes}  " b2="  ${no}  "
        if ((s == 0)); then b1="${USEL}${UO}${UB}[ ${yes} ]${UX}"; b2="${UT}  ${no}  ${UX}"
        else b1="${UT}  ${yes}  ${UX}"; b2="${USEL}${UO}${UB}[ ${no} ]${UX}"; fi
        printf '\e[H\e[2J\n'
        while IFS= read -r l; do printf '  %s%s%s\n' "$UT" "$l" "$UX"; done <<<"$text"
        printf '\n  %s     %s\n\n  %s←→ choose  Enter confirm  Esc cancel%s' "$b1" "$b2" "$UM" "$UX"
        local brow=$(( $(wc -l <<<"$text") + 3 ))
        ui_read_event
        case "$EV" in
            left|right|char) [ "$EV" = char ] && [ "$EV_CH" = y ] && { printf '\e[2J'; return 0; }
                             [ "$EV" = char ] && [ "$EV_CH" = n ] && { printf '\e[2J'; return 1; }
                             [ "$EV" != char ] && s=$((1 - s)) ;;
            enter) printf '\e[2J'; return $s ;;
            esc|eof) printf '\e[2J'; return 1 ;;
            click)
                if [ "$EV_Y" = "$brow" ]; then
                    if ((EV_X < 3 + ${#yes} + 6)); then printf '\e[2J'; return 0; else printf '\e[2J'; return 1; fi
                fi ;;
        esac
    done
}

ui_prompt() { # ui_prompt <label> <hint> [default]  (readline: Tab completes paths)
    ui_pause_mouse
    printf '\e[H\e[2J\n  %s%s%s\n  %s%s%s\n\n  > ' "$UT$UB" "$1" "$UX" "$UM" "$2" "$UX"
    UI_VAL=""
    read -r -e -i "${3:-}" UI_VAL
    ui_resume_mouse
}

ui_run() { # ui_run <title> <command...>: shows the output, returns the command's exit code
    local title=$1 rc
    shift
    ui_pause_mouse
    printf '\e[H\e[2J %s▌ %s%s%s\n\n' "$UO" "$UB" "$title" "$UX"
    "$@"
    rc=$?
    printf '\n  %s[ OK ]%s  %sEnter to continue%s' "$UO$UB" "$UX" "$UM" "$UX"
    stty -echo -icanon 2>/dev/null
    printf '\e[?1000h\e[?1006h'
    while ui_read_event; do case "$EV" in enter|esc|click|eof) break ;; esac; done
    ui_resume_mouse
    return $rc
}

#!/usr/bin/env bash
# Capture menu (Print): screenshots, text recognition, color picker, screen recording.
#   tvcapture.sh            open the menu (again to close it)
#   tvcapture.sh <action>   run one action directly: area window screen ocr color
#                           rec-area rec-screen rec-system rec-mic stop folder
. "$(dirname "$(readlink -f "$0")")/lib.sh"
exec </dev/null

SHOTS="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")/Screenshots"
VIDS="$(xdg-user-dir VIDEOS 2>/dev/null || echo "$HOME/Videos")/Recordings"
REC="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-rec"     # "<pid> <start epoch> <file>" while recording
stamp() { date +%Y%m%d-%H%M%S; }

note() { # note <title> [body]
    command -v notify-send >/dev/null 2>&1 && notify-send -a "TV capture" "$1" "${2:-}"
}
need() { # need <command> <package>
    command -v "$1" >/dev/null 2>&1 && return 0
    note "Missing $1" "Install it with: sudo pacman -S $2"
    return 1
}

recording() { # true if a recording is running; sets rpid rstart rfile
    [ -r "$REC" ] || return 1
    read -r rpid rstart rfile < "$REC"
    [ -n "$rpid" ] && kill -0 "$rpid" 2>/dev/null
}

save_shot() { # save_shot <file>: copy to clipboard, tell the user
    wl-copy < "$1"
    note "Screenshot saved" "${1/#$HOME/~} (copied)"
}

active_geometry() { # "x,y wxh" of the focused window
    hyprctl activewindow -j 2>/dev/null | jq -r 'if .at then "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])" else empty end'
}

focused_output() {
    hyprctl monitors -j 2>/dev/null | jq -r '[.[] | select(.focused)][0].name // empty'
}

do_action() {
    local f g out
    case "$1" in
        area)
            need grim grim && need slurp slurp || return
            g=$(slurp) || return
            mkdir -p "$SHOTS"; f="$SHOTS/$(stamp).png"
            grim -g "$g" "$f" && save_shot "$f" ;;
        window)
            need grim grim || return
            g=$(active_geometry); [ -n "$g" ] || { note "No window to capture"; return; }
            mkdir -p "$SHOTS"; f="$SHOTS/$(stamp).png"
            grim -g "$g" "$f" && save_shot "$f" ;;
        screen)
            need grim grim || return
            mkdir -p "$SHOTS"; f="$SHOTS/$(stamp).png"
            out=$(focused_output)
            if [ -n "$out" ]; then grim -o "$out" "$f"; else grim "$f"; fi && save_shot "$f" ;;
        ocr)
            # Select an area and read its text; nothing is saved.
            need slurp slurp && need grim grim && need tesseract "tesseract tesseract-data-eng" || return
            g=$(slurp) || return
            local text
            text=$(grim -g "$g" -t png - | tesseract stdin stdout -l eng 2>/dev/null | sed -e 's/[[:space:]]*$//' | sed -e '/./,$!d')
            if [ -z "${text//[[:space:]]/}" ]; then
                note "No text found" "Try selecting a larger or clearer area."
                return
            fi
            printf '%s' "$text" | wl-copy
            note "Text copied" "$(printf '%s' "$text" | head -c 160)" ;;
        color)
            need hyprpicker hyprpicker || return
            local c
            c=$(hyprpicker -a -f hex 2>/dev/null) || return
            [ -n "$c" ] && note "Color copied" "$c" ;;
        rec-area|rec-screen|rec-system|rec-mic)
            recording && { do_action stop; return; }
            need wf-recorder wf-recorder || return
            local args=() dev=""
            if [ "$1" = rec-area ]; then
                need slurp slurp || return
                g=$(slurp) || return
                args+=(-g "$g")
            else
                out=$(focused_output); [ -n "$out" ] && args+=(-o "$out")
            fi
            if [ "$1" = rec-system ] || [ "$1" = rec-mic ]; then
                need pactl libpulse || return
                if [ "$1" = rec-system ]; then dev="$(pactl get-default-sink).monitor"
                else dev=$(pactl get-default-source); fi
                args+=("--audio=$dev")
            fi
            mkdir -p "$VIDS"; f="$VIDS/$(stamp).mp4"
            setsid -f sh -c 'echo $$ > "$1.pid"; shift; exec wf-recorder "$@"' sh "$REC" "${args[@]}" -f "$f" >/dev/null 2>&1
            # Give wf-recorder a moment to start (and to fail, e.g. on a bad audio device).
            local p=""
            for _ in 1 2 3 4 5 6 7 8 9 10; do
                [ -r "$REC.pid" ] && p=$(<"$REC.pid")
                [ -n "$p" ] && break
                sleep 0.05
            done
            rm -f "$REC.pid"
            sleep 0.3
            if [ -n "$p" ] && kill -0 "$p" 2>/dev/null; then
                echo "$p $(date +%s) $f" > "$REC"
                note "Recording" "Press Print or click ● REC in the panel to stop."
            else
                note "Recording didn't start" "wf-recorder exited. Try running it in a terminal to see why."
            fi ;;
        stop)
            recording || { rm -f "$REC"; return; }
            kill -INT "$rpid" 2>/dev/null
            for _ in $(seq 50); do kill -0 "$rpid" 2>/dev/null || break; sleep 0.1; done
            rm -f "$REC"
            note "Recording saved" "${rfile/#$HOME/~}" ;;
        folder)
            mkdir -p "$SHOTS"
            setsid -f xdg-open "$SHOTS" >/dev/null 2>&1 ;;
    esac
}

menu() {
    # Second press closes the menu.
    pkill -f 'wofi.*--prompt capture' 2>/dev/null && exit 0
    local items=() keys=() pick i el
    if recording; then
        el=$(( $(date +%s) - rstart ))
        items+=("■  Stop recording ($((el / 60)):$(printf '%02d' $((el % 60))))"); keys+=(stop)
    fi
    items+=("⬚  Screenshot: area"           "▭  Screenshot: window"        "▣  Screenshot: whole screen"
            "Ⓣ  Text from area (copy)"      "◉  Color picker (copy hex)")
    keys+=(area window screen ocr color)
    if ! recording; then
        items+=("●  Record: area"  "●  Record: screen"  "●  Record: screen + system audio"  "●  Record: screen + microphone")
        keys+=(rec-area rec-screen rec-system rec-mic)
    fi
    items+=("▤  Open screenshots folder"); keys+=(folder)

    local css="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-wofi.css"
    sed "s/@ACCENT@/#$(get accent)/g" "$DIR/wofi.css" > "$css"
    pick=$(printf '%s\n' "${items[@]}" | wofi --dmenu --prompt capture --style "$css" \
        --width 360 --height $(( ${#items[@]} * 34 + 60 )) --cache-file /dev/null --insensitive 2>/dev/null) || exit 0
    for i in "${!items[@]}"; do
        [ "${items[$i]}" = "$pick" ] || continue
        # Let the menu disappear before capturing the screen.
        sleep 0.25
        do_action "${keys[$i]}"
        return
    done
}

if [ -n "${1:-}" ]; then do_action "$1"; else menu; fi

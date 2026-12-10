#!/usr/bin/env bash
# Emoji keyboard (SUPER+.), like the one on an Android phone: category tabs, a recent tab,
# a scrollable grid, search, and skin tones. The emoji is typed into the window you were in.
#   click / Enter         type it there and close
#   right-click / Space   type it and keep the keyboard open (for several in a row)
#   Tab / Shift+Tab       next / previous category (or click a tab)
#   letters               search;  Backspace edits the search
#   arrows / wheel        move / scroll       Ctrl+T  skin tone      Esc  clear search, then close
# Typing needs wtype; without it the emoji is copied to the clipboard instead.
#
#   tvemoji.sh open       remember the window you're in, then open the keyboard (the keybind uses this)
. "$(dirname "$(readlink -f "$0")")/lib.sh"

RT="${XDG_RUNTIME_DIR:-/tmp}"
TARGET_FILE="$RT/hypr-tv-emoji-target"
RECENT="${XDG_DATA_HOME:-$HOME/.local/share}/hypr-tv/emoji-recent"

if [ "${1:-}" = open ]; then
    hyprctl activewindow -j 2>/dev/null | jq -r '.address // empty' > "$TARGET_FILE" 2>/dev/null
    exec "$DIR/tvfloat.sh" tvemoji 560 470 "$DIR/tvkitty.sh" --class tvemoji -o font_size=13 "$DIR/tvemoji.sh"
fi

. "$DIR/lib-ui.sh"

# ---------------------------------------------------------------- data
E=(); CAT=(); TONE=(); NAME=(); KEYS=()
declare -A IDX
while IFS=$'\t' read -r c t e n k; do
    [[ $c == \#* ]] && continue
    IDX[$e]=${#E[@]}
    E+=("$e"); CAT+=("$c"); TONE+=("$t"); NAME+=("$n"); KEYS+=("${n,,} ${k,,}")
done < "$DIR/emoji.tsv"

TABS=("🕘" "😀" "👋" "🐻" "🍔" "🚗" "⚽" "💡" "🔣" "🏁")
TABN=("Recent" "Smileys" "People" "Animals & nature" "Food & drink" "Travel & places" "Activities" "Objects" "Symbols" "Flags")
TONES=("" $'\U1F3FB' $'\U1F3FC' $'\U1F3FD' $'\U1F3FE' $'\U1F3FF')
TONEN=("default" "light" "medium-light" "medium" "medium-dark" "dark")
tone=$(get emoji_tone); [[ $tone =~ ^[0-5]$ ]] || tone=0

tab=1; query=""; sel=0; top=0; msg=""
[ -s "$RECENT" ] && tab=0
LIST=()

build_list() { # LIST = indexes of what's shown (search > tab)
    LIST=()
    local i q
    if [ -n "$query" ]; then
        q=${query,,}
        # words that start with what you typed ("cat" finds cats, not "vacation")
        for i in "${!E[@]}"; do [[ " ${KEYS[$i]}" == *" $q"* ]] && LIST+=("$i"); done
    elif ((tab == 0)); then
        local e
        while IFS= read -r e; do [ -n "${IDX[$e]:-}" ] && LIST+=("${IDX[$e]}"); done < <(cat "$RECENT" 2>/dev/null)
    else
        for i in "${!E[@]}"; do [ "${CAT[$i]}" = "$tab" ] && LIST+=("$i"); done
    fi
    ((sel >= ${#LIST[@]})) && sel=$((${#LIST[@]} - 1))
    ((sel < 0)) && sel=0
}

toned() { # toned <index> -> the emoji with the chosen skin tone (when it takes one)
    local e=${E[$1]}
    if ((tone > 0)) && [ "${TONE[$1]}" = 1 ]; then
        local first=${e:0:1} rest=${e:1}
        rest=${rest#$'️'}
        e="$first${TONES[tone]}$rest"
    fi
    printf '%s' "$e"
}

# ---------------------------------------------------------------- layout & drawing
CELL=4          # columns per emoji (an emoji is 2 wide)
GRID_Y=5
layout() {
    ui_size
    NC=$(( (UI_COLS - 2) / CELL )); ((NC < 1)) && NC=1
    NR=$(( UI_ROWS - GRID_Y - 2 )); ((NR < 1)) && NR=1
}

draw_tabs() {
    local i x
    printf '\e[1;1H\e[K\e[2;1H\e[K'
    for i in "${!TABS[@]}"; do
        x=$((2 + i * CELL))
        ((x + 2 > UI_COLS)) && break
        printf '\e[1;%dH%s' "$x" "${TABS[i]}"
        if [ -z "$query" ] && ((i == tab)); then printf '\e[2;%dH%s▔▔%s' "$x" "$UO" "$UX"; fi
    done
}

draw_search() {
    if [ -n "$query" ]; then
        printf '\e[3;1H\e[K %s⌕%s %s%s%s%s▏%s  %s%d found%s' "$UO" "$UX" "$UT" "$UB" "$query" "$UO" "$UX" "$UM" "${#LIST[@]}" "$UX"
    else
        local label=${TABN[tab]}
        printf '\e[3;1H\e[K %s⌕ type to search%s   %s%s%s' "$UM" "$UX" "$UT" "$label" "$UX"
        ((tab == 0)) && ((${#LIST[@]} == 0)) && printf '  %s(nothing yet)%s' "$UM" "$UX"
    fi
    printf '\e[4;1H\e[K'
}

cell_xy() { # cell_xy <position in LIST> -> CX CY, or 1 when not on screen
    local r=$(( $1 / NC - top )) c=$(( $1 % NC ))
    ((r >= 0 && r < NR)) || return 1
    CX=$((2 + c * CELL)); CY=$((GRID_Y + r))
}

draw_cell() { # draw_cell <position> <on|off>
    cell_xy "$1" || return
    local i=${LIST[$1]}
    if [ "$2" = on ]; then printf '\e[%d;%dH%s %s %s' "$CY" $((CX - 1)) "$USEL" "$(toned "$i")" "$UX"
    else printf '\e[%d;%dH %s ' "$CY" $((CX - 1)) "$(toned "$i")"; fi
}

draw_grid() {
    local p last r
    for ((r = 0; r < NR; r++)); do printf '\e[%d;1H\e[K' $((GRID_Y + r)); done
    last=$(( (top + NR) * NC )); ((last > ${#LIST[@]})) && last=${#LIST[@]}
    for ((p = top * NC; p < last; p++)); do draw_cell "$p" "$([ "$p" = "$sel" ] && echo on || echo off)"; done
}

draw_footer() {
    local y=$((UI_ROWS - 1))
    printf '\e[%d;1H\e[K' "$y"
    if ((${#LIST[@]})); then
        local i=${LIST[$sel]}
        printf ' %s %s%s%s' "$(toned "$i")" "$UT" "${NAME[$i]}" "$UX"
        [ "${TONE[$i]}" = 1 ] && printf '  %sCtrl+T tone: %s%s' "$UM" "${TONEN[tone]}" "$UX"
    fi
    if [ -n "$msg" ]; then printf '\e[%d;1H\e[K %s%s%s' "$UI_ROWS" "$UO" "$msg" "$UX"
    else printf '\e[%d;1H\e[K %sclick: type · right-click: keep open · Tab · Esc%s' "$UI_ROWS" "$UM" "$UX"; fi
}

draw() { printf '\e[?7l'; draw_tabs; draw_search; draw_grid; draw_footer; }

scroll_to_sel() { # returns 0 when the view moved
    local otop=$top
    ((sel / NC < top)) && top=$((sel / NC))
    ((sel / NC >= top + NR)) && top=$((sel / NC - NR + 1))
    ((top < 0)) && top=0
    ((top != otop))
}

move() { # move <new position>
    local n=${#LIST[@]} old=$sel
    ((n)) || return
    sel=$1; ((sel < 0)) && sel=0; ((sel > n - 1)) && sel=$((n - 1))
    if scroll_to_sel; then draw_grid; else draw_cell "$old" off; draw_cell "$sel" on; fi
    draw_footer
}

set_view() { sel=0; top=0; build_list; draw; }

# ---------------------------------------------------------------- typing it
self_addr=""
remember() { # recent list: newest first, 40 at most (stored without skin tone)
    mkdir -p "${RECENT%/*}"
    { printf '%s\n' "$1"; grep -vxF -- "$1" "$RECENT" 2>/dev/null; } | head -40 > "$RECENT.tmp" && mv -f "$RECENT.tmp" "$RECENT"
}

emit() { # emit <position> <close|keep>
    ((${#LIST[@]})) || return
    local i=${LIST[$1]} e target
    e=$(toned "$i")
    remember "${E[$i]}"
    target=$(cat "$TARGET_FILE" 2>/dev/null)
    if ! command -v wtype >/dev/null 2>&1; then
        printf '%s' "$e" | wl-copy
        notify-send -a "TV" -t 2500 "Copied $e" "Paste it with Ctrl+V (install wtype to type it directly)" 2>/dev/null
        [ "$2" = close ] && exit 0
        msg="copied $e (install wtype to type it directly)"; draw_footer; return
    fi
    if [ "$2" = close ]; then
        # After this window closes, focus goes back; make sure it's the right window, then type.
        setsid -f bash -c 'sleep 0.15
            [ -n "$1" ] && hyprctl dispatch "hl.dsp.focus({ window = \"address:$1\" })" >/dev/null 2>&1
            sleep 0.05; wtype -- "$2"' _ "$target" "$e" </dev/null >/dev/null 2>&1
        exit 0
    fi
    # Keep open: hop to the window, type, come back.
    [ -z "$self_addr" ] && self_addr=$(hyprctl clients -j 2>/dev/null | jq -r '[.[] | select(.class == "tvemoji")][0].address // empty')
    if [ -n "$target" ]; then
        hyprctl dispatch "hl.dsp.focus({ window = \"address:$target\" })" >/dev/null 2>&1
        sleep 0.06; wtype -- "$e"; sleep 0.04
        [ -n "$self_addr" ] && hyprctl dispatch "hl.dsp.focus({ window = \"address:$self_addr\" })" >/dev/null 2>&1
        msg="typed $e"
    else
        printf '%s' "$e" | wl-copy; msg="copied $e (no window to type into)"
    fi
    [ "$tab" = 0 ] && [ -z "$query" ] && { build_list; draw_grid; }
    draw_footer
}

# ---------------------------------------------------------------- main
ui_init
layout
build_list
scroll_to_sel
draw
last_cols=$UI_COLS; last_rows=$UI_ROWS
while :; do
    if ! ui_read_event 0.5; then
        [ "$EV" = eof ] && exit 0
        ui_size
        if ((UI_COLS != last_cols || UI_ROWS != last_rows)); then
            last_cols=$UI_COLS; last_rows=$UI_ROWS; layout; scroll_to_sel; draw
        fi
        continue
    fi
    [ -n "$msg" ] && { msg=""; draw_footer; }
    case "$EV" in
        left)  move $((sel - 1)) ;;
        right) move $((sel + 1)) ;;
        up)    move $((sel - NC)) ;;
        down)  move $((sel + NC)) ;;
        pgup)  move $((sel - NC * NR)) ;;
        pgdn)  move $((sel + NC * NR)) ;;
        home)  move 0 ;;
        end)   move $((${#LIST[@]} - 1)) ;;
        wheelup)
            if ((top > 0)); then top=$((top - 1)); ((sel / NC >= top + NR)) && sel=$((sel - NC)); draw_grid; draw_footer; fi ;;
        wheeldown)
            if (( (top + NR) * NC < ${#LIST[@]} )); then
                top=$((top + 1)); ((sel / NC < top)) && sel=$((sel + NC))
                ((sel >= ${#LIST[@]})) && sel=$((${#LIST[@]} - 1))
                draw_grid; draw_footer
            fi ;;
        enter) emit "$sel" close ;;
        backtab) query=""; tab=$(( (tab + 9) % 10 )); set_view ;;
        backspace) if [ -n "$query" ]; then query=${query%?}; set_view; fi ;;
        esc) if [ -n "$query" ]; then query=""; set_view; else exit 0; fi ;;
        click|rclick)
            if ((EV_Y == 1)); then
                t=$(( (EV_X - 2) / CELL ))
                if ((t >= 0 && t < 10)); then query=""; tab=$t; set_view; fi
            elif ((EV_Y >= GRID_Y && EV_Y < GRID_Y + NR && EV_X >= 1)); then
                p=$(( (top + EV_Y - GRID_Y) * NC + (EV_X - 1) / CELL ))
                if ((p < ${#LIST[@]} && (EV_X - 1) / CELL < NC)); then
                    move "$p"
                    if [ "$EV" = click ]; then emit "$p" close; else emit "$p" keep; fi
                fi
            fi ;;
        char)
            case "$EV_CH" in
                $'\t') query=""; tab=$(( (tab + 1) % 10 )); set_view ;;
                $'\x14')    # Ctrl+T: skin tone
                    tone=$(( (tone + 1) % 6 )); put emoji_tone "$tone"; draw_grid; draw_footer ;;
                ' ') if [ -n "$query" ]; then query+=" "; set_view; else emit "$sel" keep; fi ;;
                *)
                    if [[ $EV_CH =~ ^[[:alnum:]:_-]$ ]]; then query+=$EV_CH; set_view; fi ;;
            esac ;;
    esac
done

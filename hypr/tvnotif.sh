#!/usr/bin/env bash
# Notifications popup (click MSG in the panel). Keys: d do-not-disturb, r refresh, q close.
. "$(dirname "$(readlink -f "$0")")/lib.sh"

O=$(rgb "$(get accent)")
T=$(rgb "$(pcolor on_surface d9cdbd)"); M=$(rgb "$(pcolor outline 7a6a5c)"); BD=$'\e[1m'; X=$'\e[0m'
SEEN="${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-msg-seen"

count() { { makoctl list 2>/dev/null; makoctl history 2>/dev/null; } | grep -c '^Notification'; }

draw() {
    local dnd="${M}off${X}"
    makoctl mode 2>/dev/null | grep -qx do-not-disturb && dnd="${O}${BD}on${X}"
    printf '\e[H\e[2J'
    printf '%s▌ %sNotifications%s   %sdo not disturb:%s %s\n\n' "$O" "$BD" "$X" "$M" "$X" "$dnd"
    local out
    out=$( { makoctl list 2>/dev/null; makoctl history 2>/dev/null; } )
    if ! grep -q '^Notification' <<<"$out"; then
        printf '  %sNothing here.%s\n' "$M" "$X"
    else
        # "Notification 12: Summary" -> summary in bold; details muted
        while IFS= read -r l; do
            case "$l" in
                Notification*) printf '\n  %s%s%s%s\n' "$T" "$BD" "${l#*: }" "$X" ;;
                *App\ name:*)  printf '  %s%s%s\n' "$O" "${l#*App name: }" "$X" ;;
                "  "*)         printf '  %s%s%s\n' "$M" "${l#"  "}" "$X" ;;
            esac
        done <<<"$out" | head -n 200
    fi
    printf '\n  %sd do-not-disturb   r refresh   q close%s\n' "$M" "$X"
    count > "$SEEN"
}

command -v makoctl >/dev/null 2>&1 || { echo "mako isn't installed."; read -rsn1; exit 0; }
stty -echo 2>/dev/null
printf '\e[?25l'
printf '\e[?1049h'      # alternate screen: no scrollback
trap 'printf "\e[?25h\e[?1049l"; stty sane 2>/dev/null' EXIT
draw
while IFS= read -rsn1 k; do
    case "$k" in
        d) makoctl mode -t do-not-disturb >/dev/null 2>&1 ;;
        q|$'\e') exit 0 ;;
    esac
    draw
done

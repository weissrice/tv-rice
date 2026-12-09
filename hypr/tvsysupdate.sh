#!/usr/bin/env bash
# System updates (the UPD row in the panel).
#   tvsysupdate.sh count   count pending updates into ~/.cache/hypr-tv/sysupdates ("<repo>|<aur>|<time>")
#   tvsysupdate.sh run     update the system in this terminal, then count again
. "$(dirname "$(readlink -f "$0")")/lib.sh"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv"
OUT="$CACHE/sysupdates"
mkdir -p "$CACHE"

aur_helper() { for h in paru yay; do command -v "$h" >/dev/null 2>&1 && { echo "$h"; return; }; done; }

count() {
    local lock="$CACHE/sysupdates.lock"
    exec 9>"$lock"; flock -n 9 || exit 0
    local repo=0 aur=0 h
    if command -v checkupdates >/dev/null 2>&1; then
        repo=$(timeout 120 checkupdates 2>/dev/null | grep -c .)
    fi
    h=$(aur_helper)
    [ -n "$h" ] && aur=$(timeout 120 "$h" -Qua 2>/dev/null | grep -c .)
    printf '%s|%s|%s\n' "${repo:-0}" "${aur:-0}" "$(date +%s)" > "$OUT.tmp" && mv "$OUT.tmp" "$OUT"
}

run() {
    local O T M X h
    O=$(rgb "$(get accent)"); T=$'\e[38;2;217;205;189m'; M=$'\e[38;2;122;106;92m'; X=$'\e[0m'
    printf '%s▌ System update%s\n\n' "$O" "$X"
    h=$(aur_helper)
    if [ -n "$h" ]; then
        printf '%sUsing %s (official packages and the AUR).%s\n\n' "$M" "$h" "$X"
        "$h" -Syu
    else
        printf '%sUsing pacman.%s\n\n' "$M" "$X"
        sudo pacman -Syu
    fi
    printf '\n%sCounting again...%s\n' "$M" "$X"
    count
    printf '\n%sDone. Press Enter to close.%s' "$T" "$X"
    read -r _
}

case "${1:-}" in
    count) exec </dev/null; count ;;
    run) run ;;
    *) echo "Usage: $0 count|run"; exit 2 ;;
esac

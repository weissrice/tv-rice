#!/usr/bin/env bash
# Calendar popup (click the date in the panel).
# Keys: ←/→ month, ↑/↓ year, t today, q/Esc close. Mouse: scroll or click ‹ › for months.
. "$(dirname "$(readlink -f "$0")")/lib.sh"
export LC_TIME=C LC_ALL=

O=$(rgb "$(get accent)")
OB=$(rgbbg "$(get accent)")
# Colors follow the wallpaper palette when that's on (pcolor), like the rest of the rice.
T=$(rgb "$(pcolor on_surface d9cdbd)"); M=$(rgb "$(pcolor outline 7a6a5c)")
D=$(rgb "$(pcolor outline_variant 463c34)"); K=$(rgb "$(pcolor on_primary 0e0b09)")
BD=$'\e[1m'; X=$'\e[0m'

printf -v today '%(%Y-%m-%d)T' -1
y=${today:0:4}; mo=$((10#${today:5:2}))

cleanup() { printf '\e[?1000l\e[?1006l\e[?25h\e[?1049l'; stty sane 2>/dev/null; }
trap cleanup EXIT
stty -echo -icanon 2>/dev/null
printf '\e[?1049h\e[?25l\e[?1000h\e[?1006h'      # alternate screen: no scrollback

draw() {
    local first dim pdim wd i n line ym py pm
    ym=$(printf '%04d-%02d' "$y" "$mo")
    first=$(date -d "$ym-01" +%u)                            # 1 = Monday
    dim=$(date -d "$ym-01 +1 month -1 day" +%d)
    pdim=$(date -d "$ym-01 -1 day" +%d)
    local title
    title=$(date -d "$ym-01" '+%B %Y')

    printf '\e[H\e[2J'
    printf ' %s‹%s %s%s%-17s%s %s›%s\n' "$O" "$X" "$BD$T" "" "$title" "$X" "$O" "$X"
    printf '\n %sMo Tu We Th Fr Sa Su%s\n' "$M" "$X"
    line=" "
    # Days from the previous month
    for ((i = first - 1; i >= 1; i--)); do line+="${D}$(printf '%2d' $((10#$pdim - i + 1)))${X} "; done
    wd=$first
    for ((n = 1; n <= 10#$dim; n++)); do
        if [ "$(printf '%s-%02d' "$ym" "$n")" = "$today" ]; then
            line+="${OB}${K}${BD}$(printf '%2d' "$n")${X} "
        elif ((wd >= 6)); then
            line+="${O}$(printf '%2d' "$n")${X} "
        else
            line+="${T}$(printf '%2d' "$n")${X} "
        fi
        if ((wd == 7)); then printf '%s\n' "$line"; line=" "; wd=1; else wd=$((wd + 1)); fi
    done
    # Days from the next month
    if ((wd != 1)); then
        n=1
        while ((wd <= 7)); do line+="${D}$(printf '%2d' "$n")${X} "; n=$((n + 1)); wd=$((wd + 1)); done
        printf '%s\n' "$line"
    fi
    printf '\n %s%s%s\n' "$M" "$(date '+Today: %A %d %B')" "$X"
    printf ' %s←→ month  ↑↓ year  t today%s\n' "$D" "$X"
}

move() { # move <months>
    local t=$((y * 12 + mo - 1 + $1))
    y=$((t / 12)); mo=$((t % 12 + 1))
}

draw
while IFS= read -rsn1 k; do
    if [ "$k" = $'\e' ]; then
        IFS= read -rsn1 -t 0.02 a || exit 0          # plain Esc closes
        if [ "$a" = "[" ]; then
            IFS= read -rsn1 -t 0.02 b
            case "$b" in
                D) move -1 ;; C) move 1 ;; A) move -12 ;; B) move 12 ;;
                "<")
                    s=""
                    while IFS= read -rsn1 -t 0.05 c; do case "$c" in M|m) break ;; esac; s+=$c; done
                    [ "$c" = M ] || continue
                    IFS=';' read -r mb mx my <<<"$s"
                    case "$mb" in
                        64) move -1 ;;
                        65) move 1 ;;
                        0)  if [ "$my" = 1 ] && ((mx <= 3)); then move -1
                            elif [ "$my" = 1 ] && ((mx >= 22)); then move 1; fi ;;
                    esac ;;
            esac
        fi
    else
        case "$k" in
            h) move -1 ;; l) move 1 ;; k) move -12 ;; j) move 12 ;;
            t) y=${today:0:4}; mo=$((10#${today:5:2})) ;;
            q) exit 0 ;;
        esac
    fi
    draw
done

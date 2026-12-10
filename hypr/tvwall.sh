#!/usr/bin/env bash
# Wallpaper picker (SUPER+W): a grid of thumbnails in a kitty window.
#   arrows / hjkl / mouse   move          Enter / click again   set as wallpaper (or open folder)
#   Backspace               parent folder r                     random wallpaper from this folder
#   a                       match the rice colors to the selected picture
#   e                       adjust: drag / zoom the picture in a preview of the screen, Enter saves
#   q / Esc                 close
# Thumbnails are made with ImageMagick in the background and cached in ~/.cache/hypr-tv/thumbs.
. "$(dirname "$(readlink -f "$0")")/lib.sh"
. "$DIR/lib-ui.sh"
. "$DIR/wallcompose.sh"
export LC_ALL= LC_COLLATE=C

THUMBS="${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv/thumbs"
mkdir -p "$THUMBS"
find "$THUMBS" -name "*.part" -mmin +2 -delete 2>/dev/null     # left over from a closed picker
MAGICK=""
command -v magick >/dev/null 2>&1 && MAGICK=magick
[ -z "$MAGICK" ] && command -v convert >/dev/null 2>&1 && MAGICK=convert

# ---------------------------------------------------------------- state
CUR=$(get wallpaper); CUR=${CUR/#\~/$HOME}
WD=""
for d in "$(dirname "$CUR" 2>/dev/null)" "$(get wall_dir)" "$HOME/Pictures/Wallpapers" "$HOME/Pictures/wallpapers" \
         "$HOME/Wallpapers" "$HOME/Pictures" "$HOME"; do
    d=${d/#\~/$HOME}
    [ -n "$d" ] && [ -d "$d" ] && { WD=$d; break; }
done

NAMES=(); KINDS=(); THUMB=(); SRC=()   # KINDS: up dir img
JOBS=$(nproc 2>/dev/null || echo 4); ((JOBS > 8)) && JOBS=8; ((JOBS < 2)) && JOBS=2
gen_top=-1
sel=0; top=0; msg=""; gen_pid=""
TW=26; TH=7; NC=1; NR=1

thumb_for() { # thumb_for <path> <mtime> -> sets TF (plain characters only: ImageMagick reads % codes in names)
    local key=${1//[^A-Za-z0-9._-]/_}
    ((${#key} > 150)) && key=${key: -150}
    TF="$THUMBS/${key}_${#1}_$2.png"
}

load_dir() {
    local f base ext
    NAMES=(); KINDS=(); THUMB=(); SRC=()
    [ "$WD" != / ] && { NAMES+=(".."); KINDS+=(up); THUMB+=(""); SRC+=(""); }
    shopt -s nullglob
    for f in "$WD"/*/; do
        base=${f%/}; base=${base##*/}
        NAMES+=("$base"); KINDS+=(dir); THUMB+=(""); SRC+=("")
    done
    local imgs=()
    for f in "$WD"/*; do
        [ -f "$f" ] || continue
        ext=${f##*.}; ext=${ext,,}
        case "$ext" in png|jpg|jpeg|webp|bmp|gif|avif|jxl|tif|tiff) imgs+=("$f") ;; esac
    done
    shopt -u nullglob
    local mt p
    if ((${#imgs[@]})); then
        while IFS=$'\t' read -r mt p; do
            NAMES+=("${p##*/}"); KINDS+=(img); SRC+=("$p")
            if [ -n "$MAGICK" ]; then thumb_for "$p" "$mt"; THUMB+=("$TF")
            elif [[ ${p,,} == *.png ]]; then THUMB+=("$p")       # kitty can show PNGs as they are
            else THUMB+=("")
            fi
        done < <(stat -c '%Y'$'\t''%n' -- "${imgs[@]}" 2>/dev/null)
    fi
    sel=0; top=0
    # Start on the current wallpaper if it's in this folder.
    local i
    for i in "${!NAMES[@]}"; do
        [ "${KINDS[$i]}" = img ] && [ "$WD/${NAMES[$i]}" = "$CUR" ] && { sel=$i; break; }
    done
    top=$((sel / NC - NR / 2)); ((top < 0)) && top=0   # open scrolled to the current wallpaper
    local maxtop=$(( (${#NAMES[@]} + NC - 1) / NC - NR )); ((maxtop < 0)) && maxtop=0
    ((top > maxtop)) && top=$maxtop
    gen_top=-1
    make_thumbs
    printf '\e_Ga=d,d=A,q=2\e\\'      # drop the previous folder's pictures from kitty
    SENT=()
}

make_thumbs() { # make missing thumbnails in the background, what's on screen first
    [ -n "$MAGICK" ] || return
    [ -n "$gen_pid" ] && kill "$gen_pid" 2>/dev/null
    gen_pid=""; gen_top=$top
    local n=${#NAMES[@]} first=$((top * NC)) i order=() todo=()
    # on screen, then further down, then back up
    for ((i = first; i < n; i++)); do order+=("$i"); done
    for ((i = first - 1; i >= 0; i--)); do order+=("$i"); done
    for i in "${order[@]}"; do
        [ "${KINDS[$i]}" = img ] && [ ! -s "${THUMB[$i]}" ] && todo+=("${SRC[$i]}"$'\t'"${THUMB[$i]}")
    done
    ((${#todo[@]})) || return
    (
        export MAGICK_THREAD_LIMIT=1          # one thread each, several pictures at once
        for e in "${todo[@]}"; do
            src=${e%%$'\t'*}; dst=${e#*$'\t'}
            [ -s "$dst" ] && continue
            # an earlier batch is already making it (a .part older than 30 s is left over: redo it)
            [ -e "$dst.part" ] && [ -n "$(find "$dst.part" -newermt '-30 seconds' 2>/dev/null)" ] && continue
            # Own session (setsid) and "sh -c": closing the picker or its window doesn't stop it halfway.
            # jpeg:size lets the JPEG decoder read the picture at a fraction of its size (much faster).
            nice setsid sh -c ': > "$3.part"
                "$1" -define jpeg:size=640x360 "$2[0]" -auto-orient -thumbnail "320x180^" \
                    -gravity center -extent 320x180 -strip "png:$3.part" 2>/dev/null \
                    && mv -f "$3.part" "$3" || rm -f "$3.part"' _ "$MAGICK" "$src" "$dst" &
            while (($(jobs -rp | wc -l) >= JOBS)); do wait -n; done
        done
        wait
    ) </dev/null >/dev/null 2>&1 &
    gen_pid=$!
}

# ---------------------------------------------------------------- layout
cell_px() { # cell width/height in pixels, for the thumbnail shape (asks kitty, never reads the keyboard)
    CW=8; CH=17
    local px w h
    ui_size
    px=$(kitten icat --print-window-size 2>/dev/null </dev/tty) || return
    w=${px%x*}; h=${px#*x}
    [[ $w =~ ^[0-9]+$ && $h =~ ^[0-9]+$ ]] && ((w > 0 && h > 0)) || return
    CW=$((w / UI_COLS)); CH=$((h / UI_ROWS))
    ((CW > 0 && CH > 0)) || { CW=8; CH=17; }
}

layout() {
    ui_size
    TW=26
    ((UI_COLS < 60)) && TW=18
    TH=$(( (TW * CW * 9 * 2 / (16 * CH) + 1) / 2 )); ((TH < 3)) && TH=3
    NC=$(( (UI_COLS - 2) / (TW + 3) )); ((NC < 1)) && NC=1
    NR=$(( (UI_ROWS - 4) / (TH + 3) )); ((NR < 1)) && NR=1
}

slot_xy() { # slot_xy <index> -> SX SY (top-left of the tile frame), or return 1 if not visible
    local i=$1 r c
    r=$((i / NC - top)); c=$((i % NC))
    ((r >= 0 && r < NR)) || return 1
    SX=$((2 + c * (TW + 3))); SY=$((3 + r * (TH + 3)))
}

# ---------------------------------------------------------------- drawing
declare -A SENT                     # image id -> thumbnail already sent to kitty
frame() { # frame <index> <on|off>
    slot_xy "$1" || return
    local col=$UD h k line=""
    [ "$2" = on ] && col=$UO
    for ((k = 0; k < TW; k++)); do line+="─"; done
    printf '\e[%d;%dH%s┌%s┐' "$SY" "$SX" "$col" "$line"
    for ((k = 1; k <= TH; k++)); do
        printf '\e[%d;%dH│\e[%d;%dH│' $((SY + k)) "$SX" $((SY + k)) $((SX + TW + 1))
    done
    printf '\e[%d;%dH└%s┘%s' $((SY + TH + 1)) "$SX" "$line" "$UX"
    # name under the tile
    local n=${NAMES[$1]} mark="" nc=$UT
    case "${KINDS[$1]}" in up) n="‹ parent folder" ;; dir) n="󰉋 $n" ;; esac
    [ "${KINDS[$1]}" = img ] && [ "$WD/${NAMES[$1]}" = "$CUR" ] && { mark="● "; nc=$UO; }
    n="$mark$n"
    ((${#n} > TW + 2)) && n="${n:0:$((TW + 1))}…"
    [ "$2" = on ] && nc="$UO$UB"
    local pad=$((TW + 2 - ${#n})) sp=""
    for ((k = 0; k < pad; k++)); do sp+=" "; done
    printf '\e[%d;%dH%s%s%s%s' $((SY + TH + 2)) "$SX" "$nc" "$n" "$UX" "$sp"
}

tile() { # tile <index>: picture (or placeholder) + frame
    slot_xy "$1" || return
    local i=$1 id=$(( $1 + 1 )) th=${THUMB[$1]} k msgt=""
    case "${KINDS[$i]}" in
        up)  msgt="‹ .." ;;
        dir) msgt="󰉋" ;;
        img)
            if [ -n "$th" ] && [ -s "$th" ]; then
                # Send and place it every time (a=T): kitty may drop image data it isn't showing,
                # and re-sending a small thumbnail is cheap.
                printf '\e[%d;%dH\e_Ga=T,t=f,f=100,i=%d,p=1,c=%d,r=%d,C=1,z=1,q=2;%s\e\\' $((SY + 1)) $((SX + 1)) \
                    "$id" "$TW" "$TH" "$(printf '%s' "$th" | base64 -w0)"
                SENT[$id]=$th
            elif [ -n "$MAGICK" ]; then msgt="…"
            else msgt="no preview"
            fi ;;
    esac
    if [ -n "$msgt" ]; then
        local y=$((SY + 1 + TH / 2)) x=$((SX + 1 + (TW - ${#msgt}) / 2))
        printf '\e[%d;%dH%s%s%s' "$y" "$x" "$UM" "$msgt" "$UX"
    fi
    frame "$i" "$([ "$i" = "$sel" ] && echo on || echo off)"
}

draw() {
    local n=${#NAMES[@]} i last
    # Clear with ESC[J, not ESC[2J: kitty's full clear also throws away the image data.
    printf '\e_Ga=d,d=a,q=2\e\\\e[?7l\e[H\e[J'     # (no line wrap: long names get cut, never wrap)
    local path=${WD/#$HOME/\~}
    ((${#path} > UI_COLS - 20)) && path="…${path: -$((UI_COLS - 21))}"
    printf ' %s▌ %sWALLPAPER%s  %s%s%s\e[K\n' "$UO" "$UB" "$UX" "$UM" "$path" "$UX"
    last=$(( (top + NR) * NC )); ((last > n)) && last=$n
    for ((i = top * NC; i < last; i++)); do tile "$i"; done
    status
}

status() {
    local n=${#NAMES[@]} imgs=0 k
    for k in "${KINDS[@]}"; do [ "$k" = img ] && imgs=$((imgs + 1)); done
    local info="$imgs pictures"
    ((n > NC * NR)) && info+="  ·  row $((sel / NC + 1))/$(( (n + NC - 1) / NC ))"
    [ -z "$MAGICK" ] && info+="  ·  install imagemagick for previews"
    printf '\e[%d;1H\e[K %s%s%s' $((UI_ROWS - 1)) "$UM" "$info" "$UX"
    if [ -n "$msg" ]; then
        printf '\e[%d;1H\e[K %s%s%s' "$UI_ROWS" "$UO" "$msg" "$UX"
    else
        printf '\e[%d;1H\e[K %s↑↓←→ move  Enter set  Backspace up  e adjust  r random  a match colors  q close%s' "$UI_ROWS" "$UM" "$UX"
    fi
}

# ---------------------------------------------------------------- actions
set_wall() { # set_wall <path>
    CUR=$1
    put wallpaper "$1"
    put wall_dir "$WD"
    setsid -f "$DIR/tvapply.sh" wallpaper </dev/null >/dev/null 2>&1
    msg="wallpaper: ${1##*/}"
}

match_colors() { # accent + frame from the selected picture, then apply everything
    local p=$1 c
    [ -n "$MAGICK" ] || { msg="needs imagemagick (sudo pacman -S imagemagick)"; return; }
    c=$("$MAGICK" "${p}[0]" -resize 96x96 -colors 12 -depth 8 -format '%c' histogram:info:- 2>/dev/null | awk '
        function hx(h) { h = tolower(h); return (index("0123456789abcdef", substr(h,1,1)) - 1) * 16 + index("0123456789abcdef", substr(h,2,1)) - 1 }
        match($0, /#[0-9A-Fa-f]{6}/) {
            hex = substr($0, RSTART + 1, 6); n = $1 + 0
            r = hx(substr(hex,1,2)) / 255; g = hx(substr(hex,3,2)) / 255; b = hx(substr(hex,5,2)) / 255
            mx = r; if (g > mx) mx = g; if (b > mx) mx = b
            mn = r; if (g < mn) mn = g; if (b < mn) mn = b
            s = (mx > 0) ? (mx - mn) / mx : 0
            if (mx < 0.35) next
            score = sqrt(n) * s * s * mx
            if (score > best) { best = score; pick = hex }
        }
        END { print tolower(pick) }')
    [[ $c =~ ^[0-9a-f]{6}$ ]] || { msg="couldn't find a clear color in that picture"; return; }
    put accent "$c"
    put frame "$(printf '%02x%02x%02x' $((0x${c:0:2} * 55 / 100)) $((0x${c:2:2} * 55 / 100)) $((0x${c:4:2} * 55 / 100)))"
    UO=$(rgb "$c")
    setsid -f "$DIR/tvapply.sh" apply </dev/null >/dev/null 2>&1
    put wall_colors no       # keep this choice (otherwise the next wallpaper change replaces it)
    msg="colors set to #$c (colors from wallpaper: off)"
}

# ---------------------------------------------------------------- adjust (zoom / drag)
calc() { awk "BEGIN { $1 }"; }

adjust() { # adjust <index>: Android-style framing of one picture, previewed on the real screen shape
    local src="$WD/${NAMES[$1]}" tmp mon name MW MH ML f sz sw sh z cx cy zmin
    wall_im || { msg="adjusting needs imagemagick (sudo pacman -S imagemagick)"; status; return; }
    sz=$(wall_size "$src") || { msg="can't read that picture"; status; return; }
    read -r sw sh <<<"$sz"
    mon=$(wall_monitors 2>/dev/null | awk '$5 == "true" { print; exit }')
    read -r name MW MH ML f <<<"${mon:-x 1920 1080 0 true}"
    [[ $MW =~ ^[0-9]+$ ]] || { MW=1920; MH=1080; ML=0; }
    read -r z cx cy <<<"$(wall_get "$src" "$sw" "$sh" $((MW - ML)) "$MH")"
    zmin=$(wall_zmin "$sw" "$sh" $((MW - ML)) "$MH")
    tmp=$(mktemp -d)

    # Preview: the whole monitor, scaled to fit the window (panel strip included, dark).
    ui_size
    local PW PH PL PC PR X0 Y0=3
    read -r PW PH <<<"$(calc "a = ($UI_COLS - 4) * $CW / $MW; b = ($UI_ROWS - 6) * $CH / $MH; p = (a < b) ? a : b;
        printf \"%d %d\", $MW * p, $MH * p")"
    PL=$((ML * PW / MW)); PC=$(( (PW + CW / 2) / CW )); PR=$(( (PH + CH / 2) / CH ))
    X0=$(( (UI_COLS - PC) / 2 + 1 ))
    printf '\e_Ga=d,d=a,q=2\e\\\e[H\e[J %s▌ %sADJUST%s  %s%s%s\e[K' "$UO" "$UB" "$UX" "$UM" "${NAMES[$1]}" "$UX"
    printf '\e[%d;%dH%spreparing…%s' $((Y0 + PR / 2)) $((X0 + PC / 2 - 5)) "$UM" "$UX"
    # A small copy of the picture keeps every redraw quick.
    "$IM" "${src}[0]" -auto-orient -resize "$((PW * 2))x$((PH * 2))>" "png:$tmp/small.png" 2>/dev/null
    read -r sw sh <<<"$(wall_size "$tmp/small.png")"
    wall_bg "$tmp/small.png" "$PW" "$PH" "$PL" "$tmp/bg.png" 2>/dev/null
    printf '\e[?1002h'                     # report mouse movement while a button is held
    local lx="" ly="" g SWp SHp n=0 dirty=1 key
    while :; do
        if ((dirty)); then
            dirty=0
            g=$(wall_geom "$sw" "$sh" $((PW - PL)) "$PH" "$z" "$cx" "$cy")
            read -r SWp SHp _ _ cx cy <<<"$g"
            n=$((n + 1))
            wall_place "$tmp/bg.png" "$tmp/small.png" "$sw" "$sh" "$PW" "$PH" "$PL" "$z" "$cx" "$cy" "$tmp/p$((n % 2)).png" 2>/dev/null
            printf '\e[%d;%dH\e_Ga=T,t=f,f=100,i=9999,p=1,c=%d,r=%d,C=1,z=1,q=2;%s\e\\' "$Y0" "$X0" "$PC" "$PR" \
                "$(printf '%s' "$tmp/p$((n % 2)).png" | base64 -w0)"
            local pct
            pct=$(calc "printf \"%d\", $z * 100 + 0.5")
            printf '\e[1;%dH\e[K%szoom %s%%%s' $((UI_COLS - 12)) "$UT" "$pct" "$UX"
            printf '\e[%d;1H\e[K %sdrag move  wheel / + - zoom  arrows nudge  w whole picture  f fill  c center%s' \
                $((UI_ROWS - 1)) "$UM" "$UX"
            printf '\e[%d;1H\e[K %sEnter save & set   Esc cancel   r forget this framing%s' "$UI_ROWS" "$UO" "$UX"
        fi
        ui_read_event || break
        while :; do
            case "$EV" in
                click) lx=$EV_X; ly=$EV_Y ;;
                drag)
                    if [ -n "$lx" ]; then
                        read -r cx cy <<<"$(calc "printf \"%.4f %.4f\", $cx - ($EV_X - $lx) * $CW / $SWp, $cy - ($EV_Y - $ly) * $CH / $SHp")"
                        dirty=1
                    fi
                    lx=$EV_X; ly=$EV_Y ;;
                release) lx="" ;;
                wheelup)   z=$(calc "v = $z * 1.1; if (v > 4) v = 4; printf \"%.4f\", v"); dirty=1 ;;
                wheeldown) z=$(calc "v = $z / 1.1; if (v < $zmin) v = $zmin; printf \"%.4f\", v"); dirty=1 ;;
                left|right|up|down)
                    case "$EV" in
                        left)  cx=$(calc "printf \"%.4f\", $cx - 0.02") ;;
                        right) cx=$(calc "printf \"%.4f\", $cx + 0.02") ;;
                        up)    cy=$(calc "printf \"%.4f\", $cy - 0.02") ;;
                        down)  cy=$(calc "printf \"%.4f\", $cy + 0.02") ;;
                    esac
                    dirty=1 ;;
                enter)
                    wall_put "$src" "$z $cx $cy"
                    set_wall "$src"; msg="framing saved · wallpaper: ${src##*/}"
                    break 2 ;;
                esc|eof) break 2 ;;
                char)
                    key=$EV_CH
                    case "$key" in
                        +|=) z=$(calc "v = $z * 1.1; if (v > 4) v = 4; printf \"%.4f\", v"); dirty=1 ;;
                        -|_) z=$(calc "v = $z / 1.1; if (v < $zmin) v = $zmin; printf \"%.4f\", v"); dirty=1 ;;
                        w) z=$zmin; cx=0.5; cy=0.5; dirty=1 ;;
                        f) z=1; dirty=1 ;;
                        c) cx=0.5; cy=0.5; dirty=1 ;;
                        r)
                            wall_put "$src" ""
                            read -r z cx cy <<<"$(wall_get "$src" "$sw" "$sh" $((MW - ML)) "$MH")"
                            [ "$src" = "$CUR" ] && set_wall "$src"
                            dirty=1 ;;
                        q) break 2 ;;
                    esac ;;
            esac
            ui_pending || break               # handle everything that's waiting, then redraw once
            ui_read_event 0.001 || break
        done
    done
    printf '\e[?1002l'
    rm -rf "$tmp"
    draw
}

activate() { # Enter / second click on the selected tile
    case "${KINDS[$sel]}" in
        up)  WD=$(dirname "$WD"); load_dir; draw ;;
        dir) WD="${WD%/}/${NAMES[$sel]}"; load_dir; draw ;;
        img) set_wall "$WD/${NAMES[$sel]}"; draw ;;
    esac
}

move_to() { # move_to <index>
    local n=${#NAMES[@]} old=$sel new=$1 otop=$top
    ((new < 0)) && new=0; ((new > n - 1)) && new=$((n - 1)); ((new < 0)) && return
    sel=$new
    ((sel / NC < top)) && top=$((sel / NC))
    ((sel / NC >= top + NR)) && top=$((sel / NC - NR + 1))
    if ((top != otop)); then draw
    else frame "$old" off; frame "$sel" on; status
    fi
}

tile_at() { # tile_at <x> <y> -> TI index or -1
    TI=-1
    local r c
    (($2 >= 3 && $1 >= 2)) || return
    r=$(( ($2 - 3) / (TH + 3) )); c=$(( ($1 - 2) / (TW + 3) ))
    ((r < NR && c < NC)) || return
    (( ($1 - 2) % (TW + 3) <= TW + 1 )) || return
    TI=$(( (top + r) * NC + c ))
    ((TI < ${#NAMES[@]})) || TI=-1
}

# ---------------------------------------------------------------- main
[ -n "$WD" ] || { echo "No folder to browse."; sleep 2; exit 1; }
cell_px                     # before ui_init: kitten can switch line wrapping back on when it exits
ui_init
trap 'printf "\e_Ga=d,d=A,q=2\e\\\\"; [ -n "$gen_pid" ] && kill "$gen_pid" 2>/dev/null; ui_done' EXIT
layout
load_dir
draw
last_cols=$UI_COLS; last_rows=$UI_ROWS
while :; do
    if ! ui_read_event 0.2; then
        # Idle: pick up a resize, and any thumbnails that finished in the meantime.
        ui_size
        if ((UI_COLS != last_cols || UI_ROWS != last_rows)); then
            last_cols=$UI_COLS; last_rows=$UI_ROWS; layout; move_to "$sel"; draw; continue
        fi
        # Scrolled while thumbnails are still being made: put the new view first.
        [ -n "$gen_pid" ] && ((top != gen_top)) && make_thumbs
        # Draw thumbnails that became ready (from this picker or one opened before).
        last=$(( (top + NR) * NC )); ((last > ${#NAMES[@]})) && last=${#NAMES[@]}
        for ((i = top * NC; i < last; i++)); do
            [ "${KINDS[$i]}" = img ] && [ "${SENT[$((i + 1))]:-}" != "${THUMB[$i]}" ] && [ -s "${THUMB[$i]}" ] && tile "$i"
        done
        [ -n "$gen_pid" ] && ! kill -0 "$gen_pid" 2>/dev/null && gen_pid=""
        continue
    fi
    [ -n "$msg" ] && { msg=""; status; }
    case "$EV" in
        left)  move_to $((sel - 1)) ;;
        right) move_to $((sel + 1)) ;;
        up)    move_to $((sel - NC)) ;;
        down)  move_to $((sel + NC)) ;;
        wheelup)   move_to $((sel - NC)) ;;
        wheeldown) move_to $((sel + NC)) ;;
        pgup)  move_to $((sel - NC * NR)) ;;
        pgdn)  move_to $((sel + NC * NR)) ;;
        home)  move_to 0 ;;
        end)   move_to $((${#NAMES[@]} - 1)) ;;
        enter) activate ;;
        backspace) [ "$WD" != / ] && { WD=$(dirname "$WD"); load_dir; draw; } ;;
        click)
            tile_at "$EV_X" "$EV_Y"
            if ((TI >= 0)); then
                if ((TI == sel)); then activate; else move_to "$TI"; fi
            fi ;;
        esc|eof) exit 0 ;;
        char)
            case "$EV_CH" in
                q) exit 0 ;;
                h) move_to $((sel - 1)) ;;
                l) move_to $((sel + 1)) ;;
                k) move_to $((sel - NC)) ;;
                j) move_to $((sel + NC)) ;;
                r)
                    imgs=()
                    for i in "${!KINDS[@]}"; do [ "${KINDS[$i]}" = img ] && imgs+=("$i"); done
                    if ((${#imgs[@]})); then
                        i=${imgs[$((RANDOM % ${#imgs[@]}))]}
                        move_to "$i"; set_wall "$WD/${NAMES[$i]}"; draw
                    fi ;;
                e)
                    if [ "${KINDS[$sel]}" = img ]; then adjust "$sel"
                    else msg="select a picture first"; status; fi ;;
                a)
                    if [ "${KINDS[$sel]}" = img ]; then
                        src="$WD/${NAMES[$sel]}"
                        [ -s "${THUMB[$sel]}" ] && src=${THUMB[$sel]}     # the small copy is much faster
                        msg="picking colors…"; status
                        match_colors "$src"; draw
                    else msg="select a picture first"; status; fi ;;
            esac ;;
    esac
done

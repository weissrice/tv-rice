#!/usr/bin/env bash
# Wallpaper framing, shared by tvapply.sh (the real wallpaper) and tvwall.sh (the adjust preview).
# Source after lib.sh.
#
# A picture is framed in the area beside the panel by three numbers:
#   z       zoom. 1 = covers the area exactly (fill). Below 1 shows more of the picture, down to
#           the whole picture ("fit"); the leftover space gets a dimmed, blurred copy.
#   cx cy   the point of the picture (0..1) that sits in the middle of the area.
# Per-picture framings (from the adjust screen) live in ADJ_FILE as "z cx cy<TAB>path".

ADJ_FILE="${XDG_DATA_HOME:-$HOME/.local/share}/hypr-tv/wall-adjust.tsv"
WALL_BG='#0e0b09'

wall_im() { # sets IM to magick or convert
    IM=""
    command -v magick >/dev/null 2>&1 && IM=magick
    [ -z "$IM" ] && command -v convert >/dev/null 2>&1 && IM=convert
    [ -n "$IM" ]
}

wall_size() { # wall_size <file> -> "w h" as displayed (EXIF rotation applied)
    local r w h o
    if [ "$IM" = magick ]; then r=$(magick identify -format '%w %h %[orientation]\n' "$1[0]" 2>/dev/null | head -1)
    else r=$(identify -format '%w %h %[orientation]\n' "$1[0]" 2>/dev/null | head -1); fi
    read -r w h o <<<"$r"
    [[ $w =~ ^[0-9]+$ && $h =~ ^[0-9]+$ ]] || return 1
    case "$o" in LeftTop|RightTop|RightBottom|LeftBottom) echo "$h $w" ;; *) echo "$w $h" ;; esac
}

wall_zmin() { # wall_zmin <sw> <sh> <aw> <ah> -> zoom that shows the whole picture
    awk -v sw="$1" -v sh="$2" -v aw="$3" -v ah="$4" 'BEGIN {
        a = aw / sw; b = ah / sh; lo = (a < b) ? a : b; hi = (a > b) ? a : b; printf "%.4f", lo / hi }'
}

wall_get() { # wall_get <path> <sw> <sh> <aw> <ah> -> "z cx cy": saved framing, or the default from settings
    local line
    if [ -f "$ADJ_FILE" ]; then
        line=$(awk -F'\t' -v p="$1" '$2 == p { print $1; exit }' "$ADJ_FILE")
        [ -n "$line" ] && { echo "$line"; return; }
    fi
    if [ "$(get wall_fit)" = fill ]; then echo "1 0.5 0.5"
    else echo "$(wall_zmin "$2" "$3" "$4" "$5") 0.5 0.5"
    fi
}

wall_put() { # wall_put <path> <z cx cy> (empty framing = forget it)
    mkdir -p "${ADJ_FILE%/*}"
    local tmp="$ADJ_FILE.tmp"
    { [ -f "$ADJ_FILE" ] && awk -F'\t' -v p="$1" '$2 != p' "$ADJ_FILE"
      [ -n "$2" ] && printf '%s\t%s\n' "$2" "$1"; } > "$tmp"
    mv -f "$tmp" "$ADJ_FILE"
}

wall_geom() { # wall_geom <sw> <sh> <aw> <ah> <z> <cx> <cy> -> "SW SH ox oy cx cy" (clamped)
    awk -v sw="$1" -v sh="$2" -v aw="$3" -v ah="$4" -v z="$5" -v cx="$6" -v cy="$7" 'BEGIN {
        a = aw / sw; b = ah / sh; base = (a > b) ? a : b
        s = z * base; W = sw * s; H = sh * s
        ox = aw / 2 - cx * W; oy = ah / 2 - cy * H
        if (W >= aw) { if (ox > 0) ox = 0; if (ox < aw - W) ox = aw - W } else ox = (aw - W) / 2
        if (H >= ah) { if (oy > 0) oy = 0; if (oy < ah - H) oy = ah - H } else oy = (ah - H) / 2
        cx = (aw / 2 - ox) / W; cy = (ah / 2 - oy) / H
        printf "%d %d %d %d %.4f %.4f", W + 0.5, H + 0.5, (ox < 0 ? ox - 0.5 : ox + 0.5), (oy < 0 ? oy - 0.5 : oy + 0.5), cx, cy }'
}

wall_bg() { # wall_bg <src> <W> <H> <l> <out>: monitor-sized background (dark panel strip + blurred fill)
    local aw=$(($2 - $4)) bw bh
    bw=$((aw / 10)); bh=$(($3 / 10)); ((bw < 1)) && bw=1; ((bh < 1)) && bh=1
    "$IM" -size "$2x$3" "xc:$WALL_BG" \
        \( "$1[0]" -auto-orient -resize "${bw}x${bh}^" -gravity center -extent "${bw}x${bh}" \
           -blur 0x3 -resize "${aw}x$3!" -modulate 65 \) \
        -gravity northwest -geometry "+$4+0" -composite "png:$5"
}

wall_place() { # wall_place <bg> <src> <sw> <sh> <W> <H> <l> <z> <cx> <cy> <out>
    local g SW SH ox oy
    g=$(wall_geom "$3" "$4" $(($5 - $7)) "$6" "$8" "$9" "${10}")
    read -r SW SH ox oy _ _ <<<"$g"
    local x=$(($7 + ox))
    "$IM" "$1" \( "$2[0]" -auto-orient -resize "${SW}x${SH}!" \) \
        -gravity northwest -geometry "$(printf '%+d%+d' "$x" "$oy")" -composite \
        -fill "$WALL_BG" -draw "rectangle 0,0,$(($7 - 1)),$6" "png:${11}"
}

wall_monitors() { # -> lines "name W H l" in pixels (l = panel width); waits up to 4 s for the panel
    local mons i
    command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return 1
    for i in $(seq 40); do
        mons=$(hyprctl monitors -j 2>/dev/null) || return 1
        # (hidden panel: it takes no space, nothing to wait for)
        [ "$(get panel_hidden)" = yes ] && break
        jq -e 'any(.[]; .reserved[0] > 0)' <<<"$mons" >/dev/null 2>&1 && break
        sleep 0.1
    done
    jq -r '.[] | "\(.name) \(.width) \(.height) \(.scale) \(.transform) \(.reserved[0]) \(.focused)"' <<<"$mons" |
        while read -r name w h sc tr l f; do
            ((tr % 2)) && { t=$w; w=$h; h=$t; }
            l=$(awk -v l="$l" -v s="$sc" 'BEGIN { printf "%d", l * s + 0.5 }')
            echo "$name $w $h $l $f"
        done
}

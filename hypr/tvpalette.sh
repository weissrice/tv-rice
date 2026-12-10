#!/usr/bin/env bash
# Colors from the wallpaper, like Serpantinum (Material You). Writes ~/.cache/hypr-tv/palette:
# one "role #rrggbb" per line (background, surface, surface_container*, on_surface,
# on_surface_variant, outline, outline_variant, primary, on_primary, primary_container,
# on_primary_container, secondary, tertiary, error, on_error).
#   tvpalette.sh <image>    make the palette (matugen if installed, otherwise a built-in one)
#   tvpalette.sh show       print it
# matugen runs with its own empty config and --dry-run, so it never touches anyone's templates.
. "$(dirname "$(readlink -f "$0")")/lib.sh"

CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv"
OUT="$CACHE/palette"
mkdir -p "$CACHE"

[ "${1:-}" = show ] && { cat "$OUT" 2>/dev/null; exit; }
img=${1:-}
[ -f "$img" ] || { echo "usage: tvpalette.sh <image>" >&2; exit 2; }

ROLES="background surface surface_container_lowest surface_container_low surface_container surface_container_high
surface_container_highest on_surface on_surface_variant outline outline_variant primary on_primary
primary_container on_primary_container secondary on_secondary tertiary error on_error"

from_matugen() {
    command -v matugen >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return 1
    local cfg="$CACHE/matugen-empty.toml" json
    printf '[config]\n' > "$cfg"
    # Newer matugen asks which color to use when a picture has several; pick the first.
    json=$(matugen image "$img" -c "$cfg" -m dark --json hex --dry-run --source-color-index 0 2>/dev/null) ||
        json=$(matugen image "$img" -c "$cfg" -m dark --json hex --dry-run 2>/dev/null) || return 1
    # Older versions: colors.dark.<role>; newer: colors.<role>.dark (a string or {color: ...}).
    jq -r '.colors as $c
        | if ($c.dark? | type) == "object" and ($c.dark | has("primary")) then $c.dark | to_entries[] | "\(.key) \(.value)"
          else $c | to_entries[] | "\(.key) \(.value.dark | if type == "object" then .color else . end)" end' \
        <<<"$json" 2>/dev/null | grep -E '^[a-z_]+ #[0-9a-fA-F]{6}$' > "$OUT.tmp" || return 1
    grep -q '^primary ' "$OUT.tmp" && grep -q '^surface ' "$OUT.tmp" || return 1
}

from_builtin() { # the clearest color of the picture as the accent, dark surfaces tinted with its hue
    local im c
    command -v magick >/dev/null 2>&1 && im=magick || im=convert
    command -v "$im" >/dev/null 2>&1 || return 1
    c=$("$im" "${img}[0]" -resize 96x96 -colors 12 -depth 8 -format '%c' histogram:info:- 2>/dev/null | awk '
        function hx(h) { h = tolower(h); return (index("0123456789abcdef", substr(h,1,1)) - 1) * 16 + index("0123456789abcdef", substr(h,2,1)) - 1 }
        match($0, /#[0-9A-Fa-f]{6}/) {
            hex = substr($0, RSTART + 1, 6); n = $1 + 0
            r = hx(substr(hex,1,2)) / 255; g = hx(substr(hex,3,2)) / 255; b = hx(substr(hex,5,2)) / 255
            mx = r; if (g > mx) mx = g; if (b > mx) mx = b
            mn = r; if (g < mn) mn = g; if (b < mn) mn = b
            s = (mx > 0) ? (mx - mn) / mx : 0
            if (mx < 0.2) next
            score = sqrt(n) * (s + 0.05) * mx
            if (score > best) { best = score; pick = hex }
        }
        END { print tolower(pick) }')
    [[ $c =~ ^[0-9a-f]{6}$ ]] || c=f26b3a
    awk -v c="$c" '
        function hx(h) { return (index("0123456789abcdef", substr(h,1,1)) - 1) * 16 + index("0123456789abcdef", substr(h,2,1)) - 1 }
        function hue2(p, q, t) { if (t < 0) t += 1; if (t > 1) t -= 1
            if (t < 1/6) return p + (q - p) * 6 * t; if (t < 1/2) return q; if (t < 2/3) return p + (q - p) * (2/3 - t) * 6; return p }
        function hsl(h, s, l,   q, p, r, g, b) {
            if (s == 0) { r = g = b = l } else {
                q = (l < 0.5) ? l * (1 + s) : l + s - l * s; p = 2 * l - q
                r = hue2(p, q, h + 1/3); g = hue2(p, q, h); b = hue2(p, q, h - 1/3) }
            return sprintf("#%02x%02x%02x", r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5) }
        BEGIN {
            r = hx(substr(c,1,2)) / 255; g = hx(substr(c,3,2)) / 255; b = hx(substr(c,5,2)) / 255
            mx = r; if (g > mx) mx = g; if (b > mx) mx = b; mn = r; if (g < mn) mn = g; if (b < mn) mn = b
            l = (mx + mn) / 2; d = mx - mn; h = 0; s = 0
            if (d > 0) { s = (l > 0.5) ? d / (2 - mx - mn) : d / (mx + mn)
                if (mx == r) h = (g - b) / d + (g < b ? 6 : 0); else if (mx == g) h = (b - r) / d + 2; else h = (r - g) / d + 4
                h /= 6 }
            ps = (s < 0.35) ? s : 0.55; ts = (s < 0.1) ? s : 0.12
            print "primary " hsl(h, ps, 0.74);          print "on_primary " hsl(h, ps, 0.16)
            print "primary_container " hsl(h, ps * 0.6, 0.28); print "on_primary_container " hsl(h, ps, 0.88)
            print "secondary " hsl(h, ts * 2, 0.72);    print "on_secondary " hsl(h, ts * 2, 0.18)
            print "tertiary " hsl(h + 0.16 - int(h + 0.16), ps * 0.7, 0.74)
            print "background " hsl(h, ts, 0.06);       print "surface " hsl(h, ts, 0.06)
            print "surface_container_lowest " hsl(h, ts, 0.04)
            print "surface_container_low " hsl(h, ts, 0.09)
            print "surface_container " hsl(h, ts, 0.11)
            print "surface_container_high " hsl(h, ts, 0.15)
            print "surface_container_highest " hsl(h, ts, 0.19)
            print "on_surface " hsl(h, ts, 0.89);       print "on_surface_variant " hsl(h, ts * 1.5, 0.78)
            print "outline " hsl(h, ts, 0.56);          print "outline_variant " hsl(h, ts, 0.29)
            print "error #ffb4ab";                      print "on_error #690005"
        }' > "$OUT.tmp"
}

if from_matugen || from_builtin; then
    printf 'source %s %s\n' "$(stat -c %Y "$img")" "$img" >> "$OUT.tmp"
    mv -f "$OUT.tmp" "$OUT"
else
    rm -f "$OUT.tmp"; exit 1
fi

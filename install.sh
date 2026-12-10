#!/usr/bin/env bash
# Installs the TV rice into its OWN folder (~/.config/hypr-tv).
# It never touches ~/.config/hypr, so your current setup is safe.
# Re-running it keeps your settings.conf and user.lua.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
DEST="${XDG_CONFIG_HOME:-$HOME/.config}/hypr-tv"

REQUIRED=(hyprland mako hyprlock wofi kitty jq socat git playerctl grim slurp wl-clipboard brightnessctl swaybg wireplumber ttf-jetbrains-mono-nerd)
OPTIONAL=(cava nwg-drawer wf-recorder hyprpicker tesseract tesseract-data-eng libpulse libnotify
          imagemagick hyprsunset swappy cliphist pavucontrol btop pacman-contrib bluez-utils
          libqalculate sound-theme-freedesktop matugen networkmanager power-profiles-daemon wtype)

if command -v pacman >/dev/null 2>&1; then
    echo "Installing packages (adds only; removes nothing)..."
    sudo pacman -S --needed --noconfirm "${REQUIRED[@]}" || \
        echo "Some required packages failed. Install them manually: ${REQUIRED[*]}"
    for p in "${OPTIONAL[@]}"; do
        sudo pacman -S --needed --noconfirm "$p" >/dev/null 2>&1 || echo "Optional package not installed: $p"
    done
else
    echo "pacman not found. Install: ${REQUIRED[*]}"
    echo "Optional: ${OPTIONAL[*]}"
fi

# Back up a previous install next to the updater's backups, so rollback can use it.
BACKUPS="${XDG_DATA_HOME:-$HOME/.local/share}/hypr-tv/backups"
OLD=""
[ -f "$HERE/hypr/hyprland.lua" ] || { echo "Run install.sh from the folder it came in (hypr/ not found next to it)."; exit 1; }
if [ -e "$DEST" ]; then
    mkdir -p "$BACKUPS"
    oldv="$(tr -d '[:space:]' < "$DEST/VERSION" 2>/dev/null || true)"
    OLD="$BACKUPS/$(date +%Y%m%d-%H%M%S)-v${oldv:-0.0.0}"
    mv "$DEST" "$OLD"
    echo "Backed up the previous install to $OLD"
fi

if ! cp -r "$HERE/hypr" "$DEST"; then
    echo "Copying failed."
    rm -rf "$DEST"
    [ -n "$OLD" ] && mv "$OLD" "$DEST" && echo "Put the previous install back."
    exit 1
fi

# Keep your own files from a previous install.
if [ -n "$OLD" ]; then
    for f in settings.conf user.lua; do
        [ -e "$OLD/$f" ] && cp -a "$OLD/$f" "$DEST/$f"
    done
fi

chmod +x "$DEST"/*.sh "$DEST"/scripts/*

echo
echo "Installed to $DEST. Your current setup was not changed."
echo "Try it from a TTY (log out first, or Ctrl+Alt+F3):"
echo "    start-hyprland -- --config $DEST/hyprland.lua"
echo "To go back, just log out and start Hyprland normally."

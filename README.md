# Portable Hyprland "TV" rice

Left side: a live control panel (clock, workspaces, CPU/RAM/volume/battery, CPU sparkline,
now playing, keys). Right side: the desktop, framed like a TV screen.
Keybinds match the Serpantinum setup (press SUPER+H for the full list).

## Install

```sh
./install.sh
```

This installs to `~/.config/hypr-tv` only and never touches your existing Hyprland config.
Try it from a TTY with `start-hyprland -- --config ~/.config/hypr-tv/hyprland.lua`.

## Files

| File | Purpose | Replaced by updates? |
| --- | --- | --- |
| `hyprland.lua` | main config | yes |
| `keybinds.lua` | keybinds (match Serpantinum) | yes |
| `tvpanel.sh`, `tvpanel-start.sh` | the left panel | yes |
| `tvsettings.sh`, `tvupdate.sh` | settings screen and updater | yes |
| `settings.conf` | your settings | **never** |
| `user.lua` | your own binds and tweaks | **never** |

## Settings (SUPER+S)

Arrow keys to move and change, Enter to edit or open, `a` to apply, `q` to close (applies
changes). Covers panel size and presets, gaps, borders, rounding, color presets, wallpaper and
"accent from wallpaper", display mode (refresh rate) and scale, OLED and CRT looks, night light,
TV effects (channel static, TV-off lock, equalizer), channel names, updates, keybinds, and a
Doctor page that lists missing packages. Values live in `settings.conf`.

## Tools, remote and drop-down

- SUPER+X: timer, pomodoro, stopwatch, sleep timer, calculator, notes, emoji picker.
- SUPER+Z: on-screen remote (channels, volume, audio output, power).
- SUPER+`: drop-down terminal.
- SUPER+G: TV guide, every channel and what's on it; click a window to jump to it.

## On-screen display

Channel number, volume/brightness bar, "no signal" on empty channels and the TV off/on
animations are drawn by one overlay engine (`tvfx.sh`) through Hyprland's screen shader.
If the overlays ever appear upside down on your machine, turn on "Flip overlays" in settings.

## Capture (Print)

A menu with screenshots (area, window, screen), text recognition from an area (copied, no file
saved), a color picker, and screen recording (area, screen, with system audio or microphone).
While recording, the panel shows ● REC with a timer; click it or press Print to stop.

## Updates from GitHub

1. Create an empty GitHub repo, then from this folder:

   ```sh
   git init -b main
   git remote add origin https://github.com/OWNER/NAME.git
   ./release.sh
   ```

   `release.sh` commits, pushes, and tags the version in `hypr/VERSION`.
2. In SUPER+S, set the repo as `owner/name`, then open Updates (`9`) and check (`c`).

To ship an update: change the files, bump `hypr/VERSION` (for example to `1.2.0`), add a note
to `CHANGELOG.md`, then run `./release.sh`. It commits, tags `v1.2.0`, and pushes.

How the updater keeps you safe:

- It only touches `~/.config/hypr-tv`, never `~/.config/hypr`.
- It only installs tagged releases (`vX.Y.Z`), never raw branch commits.
- It checks the download (required files present, scripts parse, tag matches `VERSION`) and asks
  before installing.
- It backs up the current version first, keeps the last 5, and can roll back.
- It carries over `settings.conf` and `user.lua`.
- If Hyprland reports config errors after an update, it offers to roll back.
- Updates run scripts from the repo, so only point it at a repo you control.

## Customizing

- Colors: SUPER+S, or the `accent` / `frame` lines in `settings.conf`. The panel's other
  colors are at the top of `tvpanel.sh`.
- Binds: add them to `user.lua`. To change a shipped bind, `hl.unbind("SUPER + X")` first.
- Panel contents: edit `tvpanel.sh`.

## Requirements

Hyprland 0.55+ (Lua config), kitty (recent enough for `kitten panel`), jq, git, playerctl,
wpctl (PipeWire), brightnessctl, grim, slurp, wl-clipboard. Optional: swappy, cliphist,
pavucontrol, btop. Missing pieces are skipped, not fatal.

## Troubleshooting

- No panel: run `kitten panel --help`. If it errors, update kitty.
- Panel overlaps windows: check `kitten panel --help` for the exclusive-zone options on your
  kitty version and adjust `tvpanel-start.sh`.

# TV Rice – Handoff (v1.16.1)

You are taking over a personal project: a **portable Hyprland "TV" rice**. Read this fully before changing anything.

## Hard rules
- **NEVER touch `~/.config/hypr`** (the user's separate Serpantinum rice by ilyamiro). The TV rice lives in `~/.config/hypr-tv` and is installed from the project folder by `./install.sh`.
- Shared app-theme files (`gtk.css`, `qt6ct.conf`, `kdeglobals`, `dolphinrc`) are shared with Serpantinum. `hypr/tvapptheme.sh` saves originals to `~/.local/share/hypr-tv/app-theme` and restores them. Never change that behaviour into a permanent edit.
- Must work on other machines (portable): no hard-coded `/home/weiss`, guard optional dependencies (`matugen`, `wtype`, `swaybg/awww/swww`, etc.).
- Don't push or tag by hand. The user publishes with `./release.sh` (tags `vX.Y.Z`, pushes to `weissrice/tv-rice`).

## Environment
- CachyOS laptop (MSI Bravo C7V), user `weiss`, shell **fish**, terminal **kitty**, tz Asia/Manila.
- **Hyprland 0.57 with Lua config**: `hl.config`, `hl.bind`, `hl.dsp.*`, `hl.window_rule`, `hl.monitor`, `hl.env`, `hl.on`, `hl.exec_cmd`. Dispatch from shell with `hyprctl dispatch '<lua expr>'`. Start with `start-hyprland -- --config <path>`.
- Login-screen session entry runs `~/.config/hypr-tv/start-tv.sh` (logs to `~/.cache/hypr-tv/session.log`). The Exec= line must stay a plain path (greeters don't handle quotes or `$HOME`).

## Concept
Left side = **control panel** (bash TUI inside a `kitten panel` layer-shell window, warm near-black + accent, recolored from wallpaper). Right side = the desktop, treated as the "TV screen". TV effects are screen shaders (CRT, channel-change static, TV off/on, OSDs, "NO SIGNAL").

## Layout (project folder → installed to `~/.config/hypr-tv`)
- `hypr/hyprland.lua`, `hypr/keybinds.lua`: config and Serpantinum-style binds. Loads `~/.config/uwsm/env` so Qt/GTK apps theme properly. `tv-float` window rule floats/centers tvwall|tvlistings|tvtools|tvremote|tvupdate|tvbt|tvdrop|tvemoji.
- `hypr/lib.sh`: `get()/put()` settings, `pcolor()`, defaults (`wall_fit=fit`, `wall_colors=yes`, `app_theme=yes`, `panel_hidden=no`, `nosignal=auto`).
- `hypr/lib-ui.sh`: TUI helpers (alt screen, mouse SGR 1000/1002/1003/1006, events incl. click/drag/release/backtab).
- `hypr/tvpanel.sh` (+ `tvpanel-start.sh`, `tvpanel-toggle.sh`): the panel. Draggable VOL/BRI sliders, calendar popup, NET/PWR/MSG/BT/UPD rows, now-playing + equalizer, channel names. Slow readers run in a background worker writing `declare -g` state to `$XDG_RUNTIME_DIR/hypr-tv-panel-slow.$$`. `--headless` mode = no drawing but timers/no-signal still run (used when `panel_hidden=yes`).
- `hypr/tvapply.sh`: wallpaper (swaybg, awww/swww fallback), `compose()` per-monitor image cached in `~/.cache/hypr-tv/wall`, `wall_colors()`.
- `hypr/wallcompose.sh`, `hypr/tvwall.sh`: SUPER+W picker with kitty-graphics thumbnails; `e` opens an Android-style adjust screen (drag/zoom), framing saved per picture in `~/.local/share/hypr-tv/wall-adjust.tsv`.
- `hypr/tvpalette.sh`, `hypr/tvtheme.sh`, `hypr/tvapptheme.sh`: wallpaper palette (matugen, with built-in fallback) → rice colors (mako, hyprlock, wofi, drawer) and GTK/Qt/KDE apps.
- `hypr/tvemoji.sh` + `emoji.tsv` (1870 emoji from github/gemoji, MIT): SUPER+. emoji keyboard; types via `wtype`, else `wl-copy`.
- `hypr/tvfx.sh`: shader effects, no-signal logic, locks. Others: `tvfloat.sh`, `tvlauncher.sh`, `tvcal.sh`, `tvnotif.sh`, `tvlistings.sh` (TV guide, SUPER+G), `tvshot.sh`, `tvtools.sh`, `tvsettings.sh`, `tvupdate.sh`, `start-tv.sh`.
- `hypr/FILES`: manifest of shipped files. The updater drops files not listed, so **regenerate it when adding/removing files**.
- `install.sh`, `release.sh`, `README.md`, `CHANGELOG.md`, `KEYS.txt`, `VERSION`.

## Key bindings added recently
SUPER+W wallpaper picker, SUPER+P hide/show panel, SUPER+. emoji keyboard, SUPER+S settings (Updates inside), SUPER+Z remote, SUPER+` drop-down terminal, SUPER+G TV guide.

## Gotchas learned (don't reintroduce)
- Use `ESC[J`, not `ESC[2J`, when redrawing kitty image panels: 2J drops image data. Re-send thumbnails (a=T) on each draw.
- `kitten icat` re-enables line wrap; measure first, use the alt screen (`?1049h`), and `?7l` every draw.
- flock fds leak into children: start detached children with `9>&-` and `setsid`, otherwise SUPER+P works only once.
- Don't hold long-running readers (bluetooth/power/net) in the draw loop; they go in the slow worker.
- When the panel is rebuilt, wait for the new panel pid/reserved space before composing the wallpaper.
- Greeter `Exec=` must be a plain path (see `start-tv.sh`).
- Don't restore app-theme files unless they're unchanged since we wrote them.

## Workflow for changes
1. Edit files in the project folder, not in `~/.config/hypr-tv`, then `./install.sh` to deploy.
2. `bash -n` every changed script; Lua changes must parse.
3. Update `CHANGELOG.md`, bump `VERSION`, regenerate `hypr/FILES`, update `README.md`/`KEYS.txt` when keys or features change.
4. Tell the user to run `./release.sh` to publish.

## Known unverified / open ideas
- Emoji typing into real apps via `wtype` (needs `sudo pacman -S wtype`, which the user installed).
- Themed Dolphin appearance and panel-hidden behavior on the real screen.
- Ideas not started: sleep-timer "SLEEP IN 1:00" OSD warning, remote INFO button/channel banner, right-click panel shortcuts, color swatches in settings, `/` filter in the wallpaper picker.
- Rejected earlier (can't test without the hardware): animating the static shader via a `time` uniform; rewriting the equalizer/marquee for partial redraw.

## State
v1.16.1 is installed and running on the user's machine (they can log in from the login screen). Publishing to GitHub is up to the user via `./release.sh`.

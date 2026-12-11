# TV rice for Hyprland

A portable Hyprland setup laid out like an old TV: the left side is a control panel (clock,
channels, system meters, sliders, now playing with an equalizer), the right side is your
desktop, the "screen". Channel-change static, an on-screen channel number, a TV-off lock
animation, a remote, a TV guide, and colors taken from your wallpaper (apps included).

It installs into its own folder (`~/.config/hypr-tv`) and never touches `~/.config/hypr`,
so it can live next to the setup you already have.

---

## Requirements

- **Arch Linux or an Arch-based distro** (CachyOS, EndeavourOS, …). The installer uses
  `pacman`. On other distros, install the packages listed below yourself.
- **Hyprland 0.55 or newer** (the config is written in Lua). Check with `hyprctl version`.
- **kitty**, recent enough for `kitten panel` (the left panel is a kitty panel).
- About 50 MB of packages if you have nothing yet.

The installer adds these for you:

| | Packages |
| --- | --- |
| Required | hyprland, mako, hyprlock, wofi, kitty, jq, socat, git, playerctl, grim, slurp, wl-clipboard, brightnessctl, swaybg, wireplumber, ttf-jetbrains-mono-nerd |
| Optional | cava (equalizer), nwg-drawer (app drawer), wf-recorder (screen recording), hyprpicker (color picker), tesseract + tesseract-data-eng (text recognition), imagemagick (wallpaper fit, thumbnails, colors), matugen (wallpaper colors like Material You), hyprsunset (night light), wtype (emoji keyboard types into apps), cliphist (clipboard history), swappy, pavucontrol, btop, pacman-contrib, bluez-utils, libqalculate, networkmanager, power-profiles-daemon, libpulse, libnotify, sound-theme-freedesktop |

Missing optional packages only switch off the feature that needs them. SUPER+S → Help →
Doctor lists what's missing at any time.

---

## Install

### 1. Get the files

With git (recommended, the same repo the updater uses):

```sh
git clone https://github.com/weissrice/tv-rice.git
cd tv-rice
```

Or download a release zip from the repo's Releases page, unpack it, and `cd` into the folder
(the one with `install.sh` and the `hypr/` folder in it).

### 2. Run the installer

```sh
./install.sh
```

It asks for your password once (for `pacman`), then:

1. installs the required packages, then the optional ones one by one (an optional package
   that isn't available is skipped, not fatal);
2. copies `hypr/` to `~/.config/hypr-tv`;
3. if you had installed it before, moves the old copy to
   `~/.local/share/hypr-tv/backups/` first and carries over your `settings.conf` and
   `user.lua`.

It removes no packages and doesn't change any other config. If copying fails, it puts the
previous install back.

### 3. Start it

Log out of your current session (or switch to a TTY with **Ctrl+Alt+F3** and log in), then run:

```sh
start-hyprland -- --config ~/.config/hypr-tv/hyprland.lua
```

(or `~/.config/hypr-tv/start-tv.sh`, which does the same and logs to
`~/.cache/hypr-tv/session.log`). You should see the panel on the left within a second or two. To go back to your usual setup,
log out (SUPER+SHIFT+E) and start Hyprland the way you normally do.

### 4. Optional: add it to your login screen

So you can pick "Hyprland (TV)" at the login screen instead of using a TTY. This creates one
file system-wide (needs sudo); remove it to undo. Run it as yourself (not as root): the path
to your home folder is filled in now, because login screens don't handle `$HOME` or quotes.

```sh
printf '%s\n' '[Desktop Entry]' 'Name=Hyprland (TV)' 'Comment=Hyprland with the TV rice' "Exec=$HOME/.config/hypr-tv/start-tv.sh" 'Type=Application' 'DesktopNames=Hyprland' | sudo tee /usr/share/wayland-sessions/hyprland-tv.desktop >/dev/null
```

(Works in bash and fish.) Check it with `cat /usr/share/wayland-sessions/hyprland-tv.desktop`:
the `Exec=` line should be a plain path like `/home/you/.config/hypr-tv/start-tv.sh`.

If picking it sends you straight back to the login screen, look at
`~/.cache/hypr-tv/session.log` (from your other session or a TTY): it says why.

### 5. First-time setup

Once you're in:

1. **SUPER+H** shows every keybind (they match the Serpantinum setup).
2. **SUPER+S** opens settings (arrow keys to move and change, Enter to open, `a` to apply,
   `q` to apply and close). Look at **Help → Doctor** for missing packages, and
   **Appearance** for panel size, colors and the wallpaper.
3. **SUPER+W** picks a wallpaper. The rice and your apps take their colors from it.
4. For updates, set your GitHub repo in **SUPER+S → Updates** (see below).

---

## Updating

From the rice itself: **SUPER+S → Updates → Check for updates**, then **Install update**. It only installs tagged
releases (`vX.Y.Z`), checks the download before installing, backs up the current version
(keeps the last 5), keeps your `settings.conf` and `user.lua`, and offers to roll back if
Hyprland reports config errors afterwards.

Manually: `git pull` in your copy of the repo and run `./install.sh` again.

### Publishing your own updates

If you keep your own fork:

1. Once: create an empty GitHub repo, then in this folder:

   ```sh
   git init -b main
   git remote add origin https://github.com/OWNER/NAME.git
   ```

2. Each update: change the files, bump `hypr/VERSION` (for example to `1.16.0`), add a
   `## 1.16.0` section to `CHANGELOG.md`, then run `./release.sh`. It offers to remove
   files the new version no longer has, then commits, tags `v1.16.0` and pushes.
3. Set `owner/name` as the repo in SUPER+S → Updates.

Updates run scripts from that repo, so only point the updater at a repo you control.

---

## Uninstall

```sh
rm -rf ~/.config/hypr-tv ~/.local/share/hypr-tv ~/.cache/hypr-tv
sudo rm -f /usr/share/wayland-sessions/hyprland-tv.desktop   # if you added it
```

Do this from your other session, not from the TV session. Packages stay installed; remove
the ones you don't need with `pacman -Rns`.

---

## What's where

| Key | What |
| --- | --- |
| SUPER+S | settings (sizes, colors, wallpaper fit, TV effects, panel, updates, keybinds, doctor) |
| SUPER+W | wallpaper picker with thumbnails; `e` to zoom/drag a picture, Enter to set it |
| SUPER+P | hide / show the side panel |
| SUPER+. | emoji keyboard: categories, recent, search, skin tones; click types it into your window |
| SUPER+G | TV guide: every channel and what's open on it |
| SUPER+Z | on-screen remote |
| SUPER+X | tools: timer, pomodoro, stopwatch, sleep timer, calculator, notes |
| SUPER+` | drop-down terminal |
| Print | capture menu: screenshots, text recognition, color picker, screen recording |
| SUPER+L | lock (with the TV-off animation) |
| SUPER+H | all keybinds |

The panel is clickable: channels switch workspaces, the VOL / BRI bars are sliders, the date
opens a calendar, and the now-playing buttons and progress bar control your music.

Under "Now playing" the **Pinned** apps show as tiles with each app's icon (the tile glows in the
accent color while the app is open). Left click focuses the app (or starts it when it isn't open),
right click opens a new window. Choose the apps in SUPER+S → Panel → "Pinned apps list" (the
`.desktop` names separated by `;`, e.g. `firefox;kitty;steam`; apps that aren't installed are
skipped). To use your own icon, put a PNG named after the app in `~/.local/share/hypr-tv/icons/`
(e.g. `firefox.png`). Icons that only exist as SVG need `librsvg` (`rsvg-convert`), otherwise a
plain glyph is shown.

### Wallpaper and colors

The wallpaper is fitted beside the panel so nothing is hidden behind it (SUPER+S →
Appearance → Wallpaper fit: fit / fill / screen; SUPER+W → `e` to frame a picture yourself).
"Colors from wallpaper" makes a palette from it (with matugen when installed) for the rice,
kitty, notifications, the lock screen and menus. "Theme apps too" applies it to GTK, Qt
(qt6ct) and KDE apps like Dolphin. Those app settings are shared with your other setups, so
the originals are saved first and put back when the TV session ends.

### Your own changes

- `settings.conf`: everything SUPER+S changes. Kept by updates.
- `user.lua`: your own binds and tweaks. Kept by updates. To change a shipped bind,
  `hl.unbind("SUPER + X")` first.
- Everything else is replaced by updates, so put changes in `user.lua` or fork the repo.

---

## Troubleshooting

- **No panel:** run `kitten panel --help`. If it errors, your kitty is too old: update it.
- **Red config error bar after an update:** SUPER+S → Updates → Roll back to previous version
  (the updater also offers this right after installing).
- **Overlays (channel number, volume bar) upside down:** SUPER+S → TV effects → Flip overlays.
- **Wallpaper doesn't show:** install `swaybg` (or have `awww` / `swww`), then pick it again
  with SUPER+W (or press `a` in SUPER+S to apply).
- **Apps in your other setup show the TV colors** (only if the TV session didn't end
  normally, e.g. a power cut): run `~/.config/hypr-tv/tvapptheme.sh restore` from any
  terminal, or SUPER+S → Appearance → Put back app colors now.
- **Something else:** SUPER+S → Help → Doctor, and `~/.cache/hypr-tv/` has logs
  (`tvfloat.log`, `lua-errors.log`).

# Changelog

## 1.17.2
- Pinned apps: separate 3-line framed tiles with gaps between them and compact 1-line icons
  (no shared borders). Running apps highlight both the frame and the app name in the accent color.

## 1.17.1
- Pinned apps are more compact: each tile is 2 lines (icon + name, "open" under it when the app
  runs) inside a frame, and stacked tiles share their frame line, so the section is about a
  third shorter. Frames and names are accent-colored while the app is open.

## 1.17.0
- Pinned apps in the side panel: tiles with each app's icon under "Now playing". Left click
  focuses the app (starts it if it isn't open), right click opens a new window; a tile lights
  up in the accent color (and says "open") while the app is running.
- Pick the apps in settings → Panel → "Pinned apps list" (`.desktop` names separated by `;`,
  default firefox, kitty, dolphin, discord, steam; missing apps are skipped), and switch the
  section off with "Pinned apps". Your own icon: `~/.local/share/hypr-tv/icons/<app>.png`.
- Icons are real PNGs sent to kitty by file path (nothing to install). SVG-only icons use
  `rsvg-convert` when it exists, otherwise the tile shows a glyph. No ImageMagick needed.
- New helpers `app_info` / `app_icon` in lib.sh.

## 1.16.2
- Network popup fixed: `nmtui` no longer opens clipped / half-black when launched from SUPER+N
  or clicking NET in the panel. A new `hypr/tvnet.sh` wrapper waits for `tvfloat.sh` to finish
  floating and resizing the window before starting `nmtui`, and guards missing `nmtui`.

## 1.16.1
- Login screen entry fixed: picking "Hyprland (TV)" could go black and return to the login
  screen, because login screens don't handle the quotes and $HOME the old entry used. The
  entry now runs hypr/start-tv.sh (a plain path), which also logs to
  ~/.cache/hypr-tv/session.log. Recreate the entry with the command in the README.

## 1.16.0
- Emoji keyboard on SUPER+. (press again to close), like on an Android phone: category tabs
  (recent, smileys, people, animals, food, travel, activities, objects, symbols, flags), a
  scrollable grid of all 1870 emoji, search by typing (matches the start of words), and skin
  tones (Ctrl+T, remembered). Click or Enter types the emoji into the window you were in and
  closes; right-click or Space types it and stays open for more. Needs wtype to type (new
  optional package); without it the emoji is copied to the clipboard.
- The Tools menu's emoji entry opens the new keyboard. Shift+Tab and right-clicks are now
  understood by the popups.

## 1.15.1
- Fixed SUPER+P only working once: the hidden panel and the wallpaper inherited the toggle's
  lock and kept holding it, so the next press thought a toggle was still running.

## 1.15.0
- Hide / show the side panel with SUPER+P (also Settings → Panel). Hidden, the TV screen gets
  the whole monitor and the wallpaper refits to it; it's remembered across logins.
  Timers, pomodoro, the sleep timer and the "no signal" screen keep working while it's hidden
  (an invisible part of the panel keeps running for them).

## 1.14.0
Fixes from a code review (checked one by one before changing anything):
- Panel: scrolling the progress bar of a PAUSED track no longer jumps to the end.
- Panel: network, power, notifications and bluetooth are read by a background worker, so a
  slow bluetoothctl can no longer freeze the panel for seconds. Channels are only re-read
  on Hyprland's events (plus a 10 s safety check); the power profile list is read once;
  the panel width is only checked when it changes.
- Lock: holding SUPER+L no longer starts several lock animations, and the effects that were
  still running can't cut the TV-off animation short anymore.
- "Accent from wallpaper" (settings) and "a" in the wallpaper picker no longer get replaced
  on the next apply: they turn "colors from wallpaper" off, like color presets do.
- App theme: apply / restore can't run over each other; the app drawer's Lock and Exit
  buttons now use the TV lock screen and put your app colors back before logging out.
- Applying settings waits for the new panel before fitting the wallpaper (it could use the
  old panel width), and open terminals take new colors from presets too.
- Notifications, lock screen, menus and the app drawer follow the wallpaper colors (they
  kept the warm brown background before). So do the calendar, notifications list and TV guide.
- Calendar and notifications popups use the terminal's alternate screen like the others.
- A display mode picked in settings now applies only to the monitor it was picked on.
  Rotated monitors are handled for popups, the launcher and the TV effects.
- Popups float right away (no tiled flash) and are always placed beside the panel; the
  remote is pinned again even when a window rule floated it first.
- SUPER+F / SUPER+E fall back to another browser / file manager when Firefox / Dolphin aren't
  installed. Full-screen screenshots take only the monitor you're on.
- Settings reads are faster (no sed/awk for every lookup).
- Install / update: wireplumber is required; matugen, networkmanager and power-profiles-daemon
  are optional extras. install.sh checks where it runs from and puts the old install back if
  copying fails. Updates also check scripts/ and skip files a release no longer has
  (hypr/FILES); release.sh offers to remove such leftovers from your repo.

## 1.13.0
- Colors from the wallpaper, like Serpantinum: every time the wallpaper changes, the rice makes
  a palette from it (with matugen when installed, the same tool Serpantinum uses; otherwise a
  built-in one) and uses it everywhere: accent and window borders, the panel and popups, kitty,
  notifications, lock screen, menus.
- Apps follow too: GTK apps, Qt apps (qt6ct / qt5ct) and KDE apps like Dolphin.
  These settings are shared with your other setups, so the TV rice saves the originals first
  and puts them back when the TV session ends (log out, SUPER+SHIFT+E, or Hyprland exiting).
  It only puts back what nothing else changed in the meantime.
- Settings → Appearance: "Colors from wallpaper", "Theme apps too", "Put back app colors now".
  Picking a color preset or typing an accent turns "colors from wallpaper" off.

## 1.12.2
- Fixed unreadable file names in Dolphin and other KDE/Qt apps (dark text on a dark
  background). The TV session now loads your own ~/.config/uwsm/env (the environment your
  other session uses: Qt theme, cursor theme, ...), only reading it. Without that file it uses
  qt6ct for Qt apps when it's installed. Log out and back in for it to take effect.

## 1.12.1
- Fixed the wallpaper picker turning into a mess of wrapped names and old frames: kitten
  could switch line wrapping back on, and leftovers scrolled into the terminal's history.
  The picker now measures the window first and never wraps lines.
- All the rice's popups (picker, settings, tools, remote, TV guide) now run on the terminal's
  alternate screen, so they have no scrollback to scroll into.

## 1.12.0
- Wallpapers show the whole picture by default ("Wallpaper fit: fit"), beside the panel,
  with a dimmed blurred copy of the picture in any leftover space. Nothing is cut off.
- Adjust a wallpaper like on a phone: in the picker (SUPER+W) press e on a picture. You get a
  preview of your screen (panel included) where you drag the picture around and zoom with the
  wheel or + / -. w = whole picture, f = fill, c = center, r = forget the framing. Enter saves
  it and sets the wallpaper. Each picture remembers its own framing (kept in
  ~/.local/share/hypr-tv, so updates don't touch it).

## 1.11.0
- The wallpaper is fitted to the screen area beside the panel instead of the whole monitor,
  so the panel no longer hides part of the picture. The aspect ratio is kept.
  New setting (Appearance → Wallpaper fit):
    fill    cover the area beside the panel (default; trims only what doesn't fit)
    fit     the whole picture, with a dimmed blurred copy filling any gaps
    screen  the old behavior (whole monitor, the panel covers the left part)
  Each monitor gets its own image. They're cached, so switching back is instant.
  Needs imagemagick (otherwise it falls back to "screen").

## 1.10.2
- Wallpaper picker: fixed thumbnails that never showed up (only the first row, or none, after
  the window was resized or scrolled). Kitty's full screen clear also drops picture data, so
  redraws now clear without it and re-send each thumbnail.
- Closing the picker while it makes thumbnails no longer leaves half-made ones behind, and
  thumbnails finished by an earlier picker show up straight away.

## 1.10.1
- Wallpaper picker is much faster with big folders: the thumbnails on screen are made
  first (and again first after you scroll), JPEGs are decoded at a reduced size, and it
  uses one job per CPU core (up to 8). Opened thumbnails are cached, so the next time
  it's instant.
- The picker opens scrolled to your current wallpaper (it was selected but off-screen).

## 1.10.0
- Wallpaper picker on SUPER+W (press again to close), also in settings: a grid of
  thumbnails of your wallpaper folder. Arrows/mouse to move, Enter or a second click to set
  it, folders open the same way, Backspace goes up. r = random wallpaper, a = match the
  rice's colors to the selected picture. Starts in the current wallpaper's folder (or
  ~/Pictures/Wallpapers). Thumbnails are made in the background (needs imagemagick) and cached.
- Changing wallpaper with swaybg no longer flashes black.
- Settings values with & or | in them (like file names) are saved correctly.
- "Accent from wallpaper" works with any awk.

## 1.9.1
- Wallpaper fix: it used to need swaybg and silently showed nothing without it. Now it uses
  swaybg, or awww / swww if that's what you have, and tells you if none is installed.
  swaybg is now a required package (install.sh and Doctor).
- "Empty channel" has a new default, auto: your wallpaper when one is set, the NO SIGNAL
  picture only when there's none. off / logo / bars still work as before.
- The NO SIGNAL plaque moves every 4 seconds instead of every 1.5.

## 1.9.0
- Panel VOL and BRI bars are sliders: click anywhere on a bar to jump there, or hold and
  drag (the pointer becomes a resize arrow over them). Dragging past the left end gives 0%,
  past the right end 100%. Volume unmutes when you drag it; brightness never goes below 5%.
  The on-screen volume/brightness bar follows along. Clicking the VOL label still mutes,
  and scrolling still steps by 5%.

## 1.8.0
- TV guide (SUPER+G, or GUIDE on the remote): every channel with its name and what's on it
  (its open windows, colored by app, the focused one marked ●). Arrow keys or the mouse;
  Enter / click jumps to that window, with the channel-change static and number. Refreshes
  every 2 seconds. Press SUPER+G again to close.

## 1.7.0
On screen
- Channel number in the corner when you switch (size and position in settings), with the
  channel's name under it.
- Old-TV volume and brightness bar when you use the keys or scroll on VOL / BRI.
- Empty channels show "NO SIGNAL" (a slowly moving logo, or color bars).
- "TV on" animation at login and after unlocking.
- All of these share one overlay engine, so they can show at the same time.

New
- Remote (SUPER+Z): channels, volume, mute, audio output (INPUT), power, menu, tools.
  It stays on screen when you change channels.
- Tools (SUPER+X): timer, pomodoro, stopwatch, sleep timer, calculator, notes, emoji picker.
  Running timers show in the panel and alert you when they end.
- Drop-down terminal (SUPER+`).
- Panel: BT row (connected device and battery) and UPD row (pending system updates; click to
  update). Each panel row can be turned off in settings.
- Matching colors: terminals, popups, the panel, notifications, the lock screen and menus all
  follow your accent / color preset.

Settings
- Collapsible categories; updates are part of settings (check, install, roll back) with buttons
  instead of letter keys.
- No more lag when scrolling fast (40 scroll steps: 1 redraw instead of 40).

## 1.6.4
- Channel-change static now does the switch itself, so it knows both channels: it covers the
  whole screen when the channel you leave or enter has a fullscreen window, otherwise only the
  TV screen. Fixes tiled channels getting full-screen static and the reverse.
- With the static off, switching goes straight to Hyprland (no extra delay).

## 1.6.3
- Channel-change static covers the whole screen when the channel has a fullscreen window
  (e.g. a video), so there's no clean strip where the panel would be.

## 1.6.2
- Channel-change static only covers the TV screen; the left panel keeps its normal look.

## 1.6.1
- Fix: with tabs (SUPER+T) on, popups (settings, calendar, notifications, ...) joined the tab
  group, and floating them floated the whole group. Popups now stay out of groups (window rule),
  and the launcher moves a popup out of a group before floating it, never floating a group.
- Calendar and notifications popups also get their own floating window rules.

## 1.6.0
Capture
- Print opens a capture menu: screenshot area / window / screen, text from an area (copied,
  nothing saved), color picker, and recording (area, screen, + system audio, + microphone).
- ● REC timer in the panel while recording; click it (or press Print) to stop.

TV look
- CRT look: scanlines, phosphor mask, vignette (works together with the OLED look).
- Channel-change static when switching workspaces (off by default).
- "TV off" animation before the lock screen (on by default).

Panel
- Click the date for a calendar popup (arrow keys / scroll / click ‹ › to change month).
- NET row (Wi-Fi name and signal; click for network settings).
- PWR row (click to switch power profile).
- MSG row: new notifications (click to see them) and do-not-disturb (click to toggle).
- Channel names next to the Channels heading.
- The mouse pointer turns into a hand over anything clickable.

Settings and machine
- Settings rebuilt: arrow keys, Enter, mouse; scrolls on small windows.
- Display mode setting (defaults to the highest refresh rate, e.g. 144 Hz), night light,
  wallpaper with "accent from wallpaper", color presets.
- Doctor page lists missing packages and the command to install them.

## 1.5.4
- Removed an outdated option name that Hyprland 0.57 reports as a config error.

## 1.5.3
- New windows no longer open fullscreen: maximize requests from apps are ignored, and a new
  window ends an existing fullscreen instead of taking it over. This also lets the floating
  window rule for settings work at open, with no jumping.
- The float launcher does nothing if the window already floats, and takes fewer steps otherwise.

## 1.5.2
- Settings window: new windows were opening fullscreen, and Hyprland refuses to float or
  resize a fullscreen window. The launcher now leaves fullscreen first.
- The launcher only picks the window it just opened, not an older one of the same kind.
- SUPER+S closes settings again when it's open (the check didn't work with Hyprland's Lua).

## 1.5.1
- Floating tool windows: wait until the window is on screen before floating it, check that
  it worked, and retry another way if not.
- Troubleshooting logs: ~/.cache/hypr-tv/tvfloat.log (each floating window) and
  ~/.cache/hypr-tv/lua-errors.log (config parts Hyprland rejected).

## 1.5.0
- Live equalizer next to "Now playing" (needs cava). Runs only while something is playing,
  updates ~15 times a second by redrawing just its own cells (about 2% of one CPU core).
  Turn it off with e in SUPER+S.

## 1.4.3
- Now playing with Firefox: only readings that include the length are trusted for the
  position (Firefox's other readings report ~0), so the bar no longer jumps to 0:00.
- Settings, key guide, btop and network windows open floating and centered via a launcher
  (tvfloat.sh) that uses the same hyprctl calls as SUPER+ALT+F, so it works even where
  the window rule doesn't.

## 1.4.2
- Now playing: steady progress bar with players (like Firefox) that sometimes leave out the
  length or report position 0. The last good values are kept for the same track.
- No more "nothing playing" flash while seeking or changing track.
- Elapsed-only time is labelled "elapsed", not "live".
- New tvmedia-debug.sh: logs what players report, for troubleshooting.

## 1.4.1
- Panel never wraps lines (a wrapped line shifted rows and broke clicks); narrow panels get
  compact channels and short labels.
- Now playing always shows a progress line and the shuffle/repeat row, and says when the
  player (e.g. Firefox) doesn't provide them, instead of hiding them.

## 1.4.0
Now playing
- Long titles and artists scroll instead of being cut off.
- Clickable previous / play-pause / next buttons.
- Progress bar with times: click to seek, scroll to skip 5 seconds.
- Shuffle and repeat (off / all / one) toggles.
- Album line; prefers the player that's actually playing; click the player name to switch
  between players (e.g. Spotify and a browser).

Panel
- Click a channel to go to it; scroll over channels for next/previous.
- Shows the focused window's title under the channels.
- Click VOL to mute, scroll on it for volume; new BRI row, scroll for brightness.
- Click CPU or RAM to open btop; click the update notice to open the updater.
- Keys section removed from the panel (now in settings: SUPER+S, then k).
- Redraws no longer start extra programs, so smooth scrolling stays light.

Windows
- Settings, key guide, btop and network windows now float in the middle of the screen
  (window rules) instead of filling it.

## 1.3.2
- Panel workspaces update instantly (~50 ms) when you switch, using Hyprland's event socket
  instead of a once-a-second refresh. Needs socat; without it, updates within ~0.25 s.

## 1.3.1
- The app launcher is a centered window (60% x 70% of the screen) with an accent border, not fullscreen.

## 1.3.0
- New app launcher (SUPER+D): app icons in a grid, category buttons, search, and
  lock/log out/sleep/reboot/power off buttons. Press SUPER+D again or Esc to close.
  Uses nwg-drawer; falls back to wofi with icons if it isn't installed.

## 1.2.1
- The panel's day and date are always in English, whatever the system language is.

## 1.2.0
- Serpantinum's OLED screen shader, on by default; toggle with o in SUPER+S.
- Gap around floating windows (float_gaps), as in Serpantinum.
- Clipboard history now keeps images as well as text.

## 1.1.3
- Fix: apps were too big because the display scale was left on auto. It now defaults to 1
  (same as Serpantinum) and can be changed in settings (0 = Display scale).
- Set the usual Wayland session variables, matching Serpantinum.

## 1.1.2
- Fix: the settings screen froze after "apply changes now" (q stopped working).
- Fix: the battery row was too wide for small panels and wrapped onto a new line.
- Fix: rollback could pick the wrong backup, and cleanup could delete the newest one.
- Fix: rollback now skips backups of the version you're already on.
- Fix: out-of-range settings (e.g. font size 0) could stop the panel from starting.
- Fix: release.sh failed on the first push to a new repo.
- Settings and the key guide open as small floating windows; SUPER+S toggles settings.
- Volume rounds correctly; battery shows + when charging, = when full.
- Reinstalling keeps old installs in the updater's backups (usable for rollback).

## 1.1.1
- Fix: applying settings no longer opens a second panel next to the old one.
- Added SUPER+SHIFT+E to log out of Hyprland.

## 1.1.0
- Smaller UI: narrower panel and smaller font by default, with size presets.
- Settings screen (SUPER+S): size, gaps, border, rounding, colors, GitHub repo.
- Keybinds now match Serpantinum (SUPER+H lists them); Serpantinum widget keys map to native tools.
- Carried over Serpantinum's input, snapping, groups (tabs), drag-swap and workspace-float behavior.
- Safe GitHub updater: tagged releases only, checked before install, backups, rollback.
- Your settings.conf and user.lua are never overwritten by updates.

## 1.0.0
- First release: left control panel, framed desktop, Hyprland Lua config.

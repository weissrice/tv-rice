-- Keybinds, matched to the Serpantinum setup so nothing needs re-learning.
-- Binds that called the Serpantinum shell use native equivalents here.
-- This file is shipped with the rice and replaced by updates. To change a bind,
-- put the change in user.lua (use hl.unbind(keys) first, then hl.bind).

local m   = TV.mod
local dir = TV.dir

-- Each bind is built inside pcall: if a dispatcher name is wrong on some
-- Hyprland version, only that bind is skipped instead of all of them.
local function B(keys, make, opts)
    local ok, d = pcall(make)
    if ok and d then pcall(hl.bind, keys, d, opts) end
end
local function exec(cmd) return function() return hl.dsp.exec_cmd(cmd) end end

pcall(hl.gesture, { fingers = 3, direction = "horizontal", action = "workspace" })

-- Mouse
B(m .. " + mouse:272", function() return hl.dsp.window.drag() end,   { mouse = true })
B(m .. " + mouse:273", function() return hl.dsp.window.resize() end, { mouse = true })

-- Resize (SUPER+SHIFT+arrows)
B(m .. " + SHIFT + Left",  function() return hl.dsp.window.resize({ x = -50, y = 0,  relative = true }) end, { repeating = true })
B(m .. " + SHIFT + Right", function() return hl.dsp.window.resize({ x = 50,  y = 0,  relative = true }) end, { repeating = true })
B(m .. " + SHIFT + Up",    function() return hl.dsp.window.resize({ x = 0,   y = -50, relative = true }) end, { repeating = true })
B(m .. " + SHIFT + Down",  function() return hl.dsp.window.resize({ x = 0,   y = 50,  relative = true }) end, { repeating = true })

-- Move window (SUPER+CTRL+arrows); moving into or out of a group adds or removes a tab
for key, d in pairs({ Left = "left", Right = "right", Up = "up", Down = "down" }) do
    B(m .. " + CTRL + " .. key, function() return hl.dsp.window.move({ direction = d, group_aware = true }) end)
end

-- Focus (SUPER+arrows)
for key, d in pairs({ Left = "left", Right = "right", Up = "up", Down = "down" }) do
    B(m .. " + " .. key, function() return hl.dsp.focus({ direction = d }) end)
end

-- Close / float
B("ALT + F4",            function() return hl.dsp.window.close() end)
B(m .. " + SHIFT + F",   function() return hl.dsp.window.float({ action = "toggle" }) end)
B(m .. " + ALT + F",     exec(dir .. "/scripts/toggle-ws-float"))

-- Groups (tabs)
B(m .. " + T", function() return hl.dsp.group.toggle() end)

-- Cycle tabs only inside a group; otherwise let the key through to the app
local function group_cycle(make)
    return function()
        return function()
            local w = hl.get_active_window()
            if w and w.group and w.group.size > 1 then
                hl.dispatch(make())
                return {}
            end
            return { pass_event = true }
        end
    end
end
B("ALT + Tab",         group_cycle(function() return hl.dsp.group.next() end))
B("ALT + SHIFT + Tab", group_cycle(function() return hl.dsp.group.prev() end))

-- Drag-to-swap for floating windows (alongside SUPER+drag)
B(m .. " + mouse:272", exec(dir .. "/scripts/drag-swap start"), { non_consuming = true })
B(m .. " + mouse:272", exec(dir .. "/scripts/drag-swap end"),   { release = true, non_consuming = true })

-- Brightness
B("XF86MonBrightnessDown", exec("brightnessctl -q -n 1 set 5%-"), { locked = true })
B("XF86MonBrightnessUp",   exec("brightnessctl -q set +5%"),      { locked = true })

-- Screenshots
B("Print",                  exec(dir .. "/tvshot.sh"),                { locked = true })
B("SHIFT + Print",          exec(dir .. "/tvshot.sh --edit"),         { locked = true })
B("SUPER + Print",          exec(dir .. "/tvshot.sh --full"),         { locked = true })
B("SUPER + SHIFT + Print",  exec(dir .. "/tvshot.sh --full --edit"),  { locked = true })

-- Lock
local lock = "hyprlock -c " .. dir .. "/hyprlock.conf"
B("XF86PowerOff", exec(lock), { locked = true })
B(m .. " + L",    exec(lock), { repeating = true, locked = true })

-- Media and volume
B(m .. " + SPACE",         exec("playerctl play-pause"), { locked = true })
B("XF86AudioPause",        exec("playerctl play-pause"), { locked = true })
B("XF86AudioPlay",         exec("playerctl play-pause"), { locked = true })
B("XF86AudioNext",         exec("playerctl next"),       { locked = true })
B("XF86AudioPrev",         exec("playerctl previous"),   { locked = true })
B("XF86AudioMicMute",      exec("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })
B("XF86AudioMute",         exec("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),   { locked = true })
B("XF86AudioLowerVolume",  exec("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),    { repeating = true, locked = true })
B("XF86AudioRaiseVolume",  exec("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { repeating = true, locked = true })

-- Apps
B(m .. " + F",      exec("firefox"))
B(m .. " + E",      exec("dolphin"))
B(m .. " + RETURN", exec("kitty"))

-- Serpantinum widget keys, mapped to native equivalents
B(m .. " + SHIFT + E", function() return hl.dsp.exit() end)                                -- log out
B(m .. " + R", exec('hyprctl reload; setsid -f "' .. dir .. '/tvpanel-start.sh"'))        -- reload
B(m .. " + D", exec(dir .. "/tvlauncher.sh"))                                               -- launcher (icons + categories)
B(m .. " + C", exec("pkill wofi || { command -v cliphist >/dev/null && cliphist list | wofi --dmenu | cliphist decode | wl-copy; }")) -- clipboard
B(m .. " + B", exec("kitty --class tvsystem -e btop"))                                       -- system
B(m .. " + N", exec("kitty --class tvnet -e nmtui"))                                         -- network
B(m .. " + V", exec("pavucontrol"))                                                          -- volume
-- Settings (SUPER+S) and key guide (SUPER+H) open as small floating windows.
-- If a Hyprland version rejects the float rule, the window still opens (tiled).
local function open_floating(cmd, w, h)
    local ok = pcall(function()
        hl.dispatch(hl.dsp.exec_cmd(cmd, { float = true, size = { w, h }, center = true }))
    end)
    if not ok then hl.exec_cmd(cmd) end
end
-- pgrep is quick; the [t] stops the pattern from matching its own shell.
local function running(pattern)
    local ok, res = pcall(os.execute, "pgrep -f '" .. pattern .. "' >/dev/null 2>&1")
    return ok and res == true
end
local settings_pat = "hypr-tv/[t]vsettings\\.sh"
B(m .. " + S", function()                                                                    -- settings (toggle)
    return function()
        if running(settings_pat) then
            hl.exec_cmd("pkill -f '" .. settings_pat .. "'")
        else
            open_floating("kitty --class tvsettings -o font_size=10 " .. dir .. "/tvsettings.sh", 760, 520)
        end
    end
end)
B(m .. " + H", function()                                                                    -- guide
    return function() open_floating("kitty --class tvguide -e less " .. dir .. "/KEYS.txt", 760, 640) end
end)

-- Workspaces: SUPER+1..0, SUPER+SHIFT+1..0 (0 = workspace 10)
for i = 1, 10 do
    local key = tostring(i % 10)
    B(m .. " + " .. key,           function() return hl.dsp.focus({ workspace = i }) end)
    B(m .. " + SHIFT + " .. key,   function() return hl.dsp.window.move({ workspace = i }) end)
end

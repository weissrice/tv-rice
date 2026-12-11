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
B("XF86MonBrightnessDown", exec("brightnessctl -q -n 1 set 5%-; " .. dir .. "/tvfx.sh osd brightness"), { locked = true, repeating = true })
B("XF86MonBrightnessUp",   exec("brightnessctl -q set +5%; " .. dir .. "/tvfx.sh osd brightness"),      { locked = true, repeating = true })

-- Screenshots
B("Print",                  exec(dir .. "/tvcapture.sh"))            -- capture menu (again to close)
B("SHIFT + Print",          exec(dir .. "/tvshot.sh --edit"),         { locked = true })
B("SUPER + Print",          exec(dir .. "/tvshot.sh --full"),         { locked = true })
B("SUPER + SHIFT + Print",  exec(dir .. "/tvshot.sh --full --edit"),  { locked = true })

-- Lock
local lock = dir .. "/tvfx.sh lock"     -- "TV off" animation (if enabled), then hyprlock
B("XF86PowerOff", exec(lock), { locked = true })
B(m .. " + L",    exec(lock), { locked = true })

-- Media and volume
B(m .. " + SPACE",         exec("playerctl play-pause"), { locked = true })
B("XF86AudioPause",        exec("playerctl play-pause"), { locked = true })
B("XF86AudioPlay",         exec("playerctl play-pause"), { locked = true })
B("XF86AudioNext",         exec("playerctl next"),       { locked = true })
B("XF86AudioPrev",         exec("playerctl previous"),   { locked = true })
B("XF86AudioMicMute",      exec("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })
B("XF86AudioMute",         exec("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle; " .. dir .. "/tvfx.sh osd volume"),   { locked = true })
B("XF86AudioLowerVolume",  exec("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-; " .. dir .. "/tvfx.sh osd volume"),    { repeating = true, locked = true })
B("XF86AudioRaiseVolume",  exec("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+; " .. dir .. "/tvfx.sh osd volume"), { repeating = true, locked = true })

-- Apps
-- Browser and file manager: yours first, then whatever this machine has.
B(m .. " + F",      exec("if command -v firefox >/dev/null; then firefox; elif [ -n \"$BROWSER\" ]; then $BROWSER; else xdg-open https://; fi"))
B(m .. " + E",      exec("for f in dolphin nautilus thunar nemo pcmanfm; do command -v $f >/dev/null && exec $f; done; xdg-open ~"))
B(m .. " + RETURN", exec(dir .. "/tvkitty.sh --mine"))

-- Serpantinum widget keys, mapped to native equivalents
-- log out (first put back the app colors other setups share; the guard does it too)
B(m .. " + SHIFT + E", function()
    return function()
        os.execute(dir .. "/tvapptheme.sh restore >/dev/null 2>&1")
        hl.dispatch(hl.dsp.exit())
    end
end)
B(m .. " + R", exec('hyprctl reload; setsid -f "' .. dir .. '/tvpanel-start.sh"'))        -- reload
B(m .. " + D", exec(dir .. "/tvlauncher.sh"))                                               -- launcher (icons + categories)
B(m .. " + C", exec("pkill wofi || { command -v cliphist >/dev/null && cliphist list | wofi --dmenu --style \"${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-wofi.css\" | cliphist decode | wl-copy; }")) -- clipboard
B(m .. " + B", exec(dir .. "/tvfloat.sh tvsystem 1000 650 " .. dir .. "/tvkitty.sh --class tvsystem -e btop"))                                       -- system
B(m .. " + N", exec(dir .. "/tvfloat.sh tvnet 900 600 " .. dir .. "/tvkitty.sh --class tvnet " .. dir .. "/tvnet.sh"))                                  -- network
B(m .. " + V", exec("pavucontrol"))                                                          -- volume
-- Settings (SUPER+S, press again to close) and key guide (SUPER+H).
-- They float because of the window rules in hyprland.lua.
local function running(pattern)
    local ok, res = pcall(os.execute, "pgrep -f '" .. pattern .. "' >/dev/null 2>&1")
    -- Lua 5.4 returns true, Lua 5.1 / LuaJIT return 0 on success
    return ok and (res == true or res == 0)
end
local settings_pat = "hypr-tv/[t]vsettings\\.sh"
B(m .. " + S", function()
    return function()
        if running(settings_pat) then
            hl.exec_cmd("pkill -f '" .. settings_pat .. "'")
        else
            hl.exec_cmd(dir .. "/tvfloat.sh tvsettings 780 560 " .. dir .. "/tvkitty.sh --class tvsettings -o font_size=10 " .. dir .. "/tvsettings.sh")
        end
    end
end)
-- TV guide (SUPER+G, press again to close)
local guide_pat = "hypr-tv/[t]vlistings\\.sh"
B(m .. " + G", function()
    return function()
        if running(guide_pat) then
            hl.exec_cmd("pkill -f '" .. guide_pat .. "'")
        else
            hl.exec_cmd(dir .. "/tvfloat.sh tvlistings 1500 820 " .. dir .. "/tvkitty.sh --class tvlistings -o font_size=11 " .. dir .. "/tvlistings.sh")
        end
    end
end)
-- Emoji keyboard (SUPER+., press again to close): types into the window you're in
local emoji_pat = "hypr-tv/[t]vemoji\\.sh"
B(m .. " + period", function()
    return function()
        if running(emoji_pat) then
            hl.exec_cmd("pkill -f '" .. emoji_pat .. "'")
        else
            hl.exec_cmd(dir .. "/tvemoji.sh open")
        end
    end
end)
-- Wallpaper picker (SUPER+W, press again to close)
local wall_pat = "hypr-tv/[t]vwall\\.sh"
B(m .. " + W", function()
    return function()
        if running(wall_pat) then
            hl.exec_cmd("pkill -f '" .. wall_pat .. "'")
        else
            hl.exec_cmd(dir .. "/tvfloat.sh tvwall 1220 780 " .. dir .. "/tvkitty.sh --class tvwall -o font_size=10 " .. dir .. "/tvwall.sh")
        end
    end
end)
B(m .. " + P", exec(dir .. "/tvpanel-toggle.sh"))                                -- hide / show the panel
B(m .. " + Z", exec(dir .. "/tvfloat.sh --pin tvremote 340 500 " .. dir .. "/tvkitty.sh --class tvremote -o font_size=11 " .. dir .. "/tvremote.sh"))  -- remote
B(m .. " + grave", exec(dir .. "/tvdrop.sh"))                                               -- drop-down terminal
B(m .. " + X", exec(dir .. "/tvfloat.sh tvtools 760 480 " .. dir .. "/tvkitty.sh --class tvtools -o font_size=10 " .. dir .. "/tvtools.sh"))  -- tools
B(m .. " + H", exec(dir .. "/tvfloat.sh tvguide 780 560 " .. dir .. "/tvkitty.sh --class tvguide -o font_size=10 -e less " .. dir .. "/KEYS.txt"))

-- Workspaces: SUPER+1..0, SUPER+SHIFT+1..0 (0 = workspace 10).
-- Switching plays the channel-change static and shows the channel number (both in settings).
for i = 1, 10 do
    local key = tostring(i % 10)
    B(m .. " + " .. key, function()
        return function()
            if TV.S.static == "yes" or TV.S.osd ~= "no" then
                hl.exec_cmd(dir .. "/tvfx.sh switch " .. i)   -- switches, plays static / channel number
            else
                hl.dispatch(hl.dsp.focus({ workspace = i }))
            end
        end
    end)
    B(m .. " + SHIFT + " .. key, function() return hl.dsp.window.move({ workspace = i }) end)
end

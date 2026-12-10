-- Portable Hyprland "TV" rice (Lua config, Hyprland 0.55+).
-- Left = control panel (kitty layer-shell panel). Right = the framed desktop.
-- Settings live in settings.conf (edit them with SUPER+S). Your own binds go in user.lua.

local home = os.getenv("HOME")
local dir = (os.getenv("XDG_CONFIG_HOME") or (home .. "/.config")) .. "/hypr-tv"

-- Settings (key=value lines in settings.conf), with safe defaults.
local S = {
    panel_cols = "30", panel_font = "9", gaps_out = "6", border_size = "2",
    rounding = "0", accent = "f26b3a", frame = "8a5a44", repo = "", auto_check = "yes",
    scale = "1", oled = "yes", crt = "no", mode = "auto", static = "no", osd = "yes",
}
local sf = io.open(dir .. "/settings.conf", "r")
if sf then
    for line in sf:lines() do
        local k, v = line:match("^([%w_]+)=(.*)$")
        if k then S[k] = v end
    end
    sf:close()
end
local function num(k, lo, hi, d)
    local n = tonumber(S[k])
    if n and n >= lo and n <= hi then return n end
    return d
end
local function hex(k, d)
    local v = S[k]
    if v and v:match("^%x%x%x%x%x%x$") then return v end
    return d
end

-- Shared with keybinds.lua and user.lua
TV = { dir = dir, mod = "SUPER", S = S }

-- Display scale: 1 by default (same as Serpantinum). "auto" lets Hyprland pick,
-- which on many laptops makes every app bigger.
local scale = "auto"
if S.scale ~= "auto" then scale = num("scale", 0.5, 3, 1) end
-- Display mode: "auto" = highest refresh rate (e.g. 144 Hz) on every monitor. A mode picked
-- in settings applies only to the monitor it was picked on (others keep "auto").
hl.monitor({ output = "", mode = "highrr", position = "auto", scale = scale })
if S.mode and S.mode:match("^%d+x%d+@[%d.]+$") then
    if S.mode_output and S.mode_output ~= "" then
        hl.monitor({ output = S.mode_output, mode = S.mode, position = "auto", scale = scale })
    else -- picked before monitors were remembered: keep the old behavior
        hl.monitor({ output = "", mode = S.mode, position = "auto", scale = scale })
    end
end

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
hl.env("NIXOS_OZONE_WL", "1")

-- The environment your other session uses (uwsm's env file: Qt theme, cursor theme, ...),
-- so apps look the same here. Only read, never changed. Without it, Qt apps get qt6ct when
-- it's installed; otherwise KDE apps like Dolphin mix a light Qt palette with dark KDE
-- colors and file names become unreadable.
local env_set = {}
local function load_env(path)
    local f = io.open(path, "r")
    if not f then return end
    for line in f:lines() do
        local k, v = line:match("^%s*export%s+([%w_]+)=(.*)$")
        if not k then k, v = line:match("^%s*([%w_]+)=(.*)$") end
        if k and v then
            v = v:gsub("%s+#.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
            v = v:match('^"(.*)"$') or v:match("^'(.*)'$") or v
            if not v:find("%$") then          -- skip values that need a shell to expand
                hl.env(k, v)
                env_set[k] = true
            end
        end
    end
    f:close()
end
load_env((os.getenv("XDG_CONFIG_HOME") or (home .. "/.config")) .. "/uwsm/env")
load_env((os.getenv("XDG_CONFIG_HOME") or (home .. "/.config")) .. "/uwsm/env-hyprland")
if not env_set.QT_QPA_PLATFORMTHEME and not os.getenv("QT_QPA_PLATFORMTHEME") then
    local qt6ct = io.open("/usr/bin/qt6ct", "r")
    if qt6ct then qt6ct:close(); hl.env("QT_QPA_PLATFORMTHEME", "qt6ct") end
end

hl.on("hyprland.start", function()
    hl.exec_cmd(dir .. "/tvpanel-start.sh")
    -- Matching colors first (kitty, notifications, lock screen, menus), then notifications.
    hl.exec_cmd(dir .. "/tvtheme.sh all; mako -c \"${XDG_RUNTIME_DIR:-/tmp}/hypr-tv-mako.conf\"")
    hl.exec_cmd(dir .. "/tvapply.sh start")        -- wallpaper, night light, colors
    hl.exec_cmd(dir .. "/tvfx.sh boot")             -- "TV on" animation
    hl.exec_cmd("command -v cliphist >/dev/null && wl-paste --type text --watch cliphist store")
    hl.exec_cmd("command -v cliphist >/dev/null && wl-paste --type image --watch cliphist store")
    if S.auto_check == "yes" and S.repo ~= "" then
        hl.exec_cmd(dir .. "/tvupdate.sh check quiet")
    end
end)

hl.config({
    general = {
        gaps_in = 0,
        gaps_out = num("gaps_out", 0, 40, 6),
        border_size = num("border_size", 0, 9, 2),
        col = {
            active_border   = "rgba(" .. hex("accent", "f26b3a") .. "ff)",
            inactive_border = "rgba(" .. hex("frame", "8a5a44") .. "ff)",
        },
        layout = "dwindle",
    },
    decoration = {
        rounding = num("rounding", 0, 30, 0),
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        shadow = { enabled = false },
        blur   = { enabled = false },
    },
    animations = { enabled = true },
    dwindle = { preserve_split = true },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        background_color = 0xff0e0b09,
    },
    input = {
        kb_layout = "us",
        kb_options = "grp:alt_shift_toggle",
        follow_mouse = 1,
        accel_profile = "flat",
        touchpad = { natural_scroll = true, disable_while_typing = false },
    },
})

-- Behavior carried over from Serpantinum. In separate pcalls so an option that a
-- given Hyprland version doesn't know can't break the rest of the config.
pcall(hl.config, { dwindle = { precise_mouse_move = true, smart_split = true } })
pcall(hl.config, { general = {
    snap = { enabled = true, respect_gaps = true, window_gap = 30, monitor_gap = 30 },
    resize_on_border = true,
    extend_border_grab_area = 30,
} })
pcall(hl.config, { general = { float_gaps = 6 } })
pcall(hl.config, { misc = { focus_on_activate = true, font_family = "JetBrains Mono" } })

-- Screen shader: OLED look and/or CRT look (both toggled in SUPER+S).
-- tvfx.sh uses the same rule when it puts the shader back after an effect.
local shader
if S.crt == "yes" and S.oled ~= "no" then shader = "crt-oled.frag"
elseif S.crt == "yes" then shader = "crt.frag"
elseif S.oled ~= "no" then shader = "oled.frag" end
if shader then
    pcall(hl.config, { decoration = { screen_shader = dir .. "/shaders/" .. shader } })
end

-- The rice's own tool windows float in the middle of the screen instead of tiling.
-- Any error here is written to ~/.cache/hypr-tv/lua-errors.log (pcall hides it otherwise).
local function try(what, f, ...)
    local ok, err = pcall(f, ...)
    if not ok then
        local cache = (os.getenv("XDG_CACHE_HOME") or (home .. "/.cache")) .. "/hypr-tv"
        os.execute("mkdir -p '" .. cache .. "'")
        local lf = io.open(cache .. "/lua-errors.log", "a")
        if lf then lf:write(os.date("%F %T ") .. what .. ": " .. tostring(err) .. "\n"); lf:close() end
    end
    return ok
end
-- Apps asking to be maximized (Hyprland treats that as fullscreen) made every NEW window
-- open fullscreen too. Ignore maximize requests, and when a window opens while another is
-- fullscreen, end that fullscreen instead of taking it over.
try("ignore maximize requests", hl.window_rule, { name = "tv-no-maximize", match = { class = ".*" },
    suppress_event = "maximize" })
try("misc.on_focus_under_fullscreen", hl.config, { misc = { on_focus_under_fullscreen = 2 } })

-- Popups never join a tab group (with SUPER+T groups, new windows normally join the
-- focused group, and floating one would float the whole group).
try("popups stay out of groups", hl.window_rule, { name = "tv-no-group",
    match = { class = "^(tvsettings|tvguide|tvcal|tvnotif|tvsystem|tvnet|tvtools|tvremote|tvupdate|tvbt|tvdrop|tvlistings|tvwall|tvemoji)$" }, group = "barred deny" })
try("window rule tv-small", hl.window_rule, { name = "tv-small", match = { class = "^(tvsettings|tvguide)$" },
    float = true, center = true, size = { 780, 560 } })
try("window rule tv-cal", hl.window_rule, { name = "tv-cal", match = { class = "^tvcal$" },
    float = true, center = true, size = { 300, 300 } })
try("window rule tv-notif", hl.window_rule, { name = "tv-notif", match = { class = "^tvnotif$" },
    float = true, center = true, size = { 640, 520 } })
-- The other popups float from the start too (tvfloat.sh then sizes and places them beside
-- the panel), so they don't open tiled for a moment first.
try("window rule tv-float", hl.window_rule, { name = "tv-float",
    match = { class = "^(tvwall|tvlistings|tvtools|tvremote|tvupdate|tvbt|tvdrop|tvemoji)$" }, float = true, center = true })
try("window rule tv-tools", hl.window_rule, { name = "tv-tools", match = { class = "^(tvsystem|tvnet)$" },
    float = true, center = true, size = { 1000, 650 } })

hl.curve("smooth", { type = "bezier", points = { {0.25, 0.1}, {0.25, 1} } })
hl.animation({ leaf = "global",     enabled = true, speed = 3, bezier = "smooth" })
hl.animation({ leaf = "windows",    enabled = true, speed = 3, bezier = "smooth", style = "popin 95%" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3, bezier = "smooth", style = "fade" })
-- The drop-down terminal lives on a special workspace that slides in from the top.
try("drop-down animation", hl.animation, { leaf = "specialWorkspace", enabled = true, speed = 3, bezier = "smooth", style = "slidevert" })

-- Keybinds (shipped, replaced by updates), then your own (never replaced).
pcall(dofile, dir .. "/keybinds.lua")
local uf = io.open(dir .. "/user.lua", "r")
if uf then
    uf:close()
    pcall(dofile, dir .. "/user.lua")
end

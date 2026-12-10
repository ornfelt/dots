-- See original rc.lua:
-- https://awesomewm.org/doc/api/sample%20files/rc.lua.html
-- or in:
-- /etc/xdg/awesome/rc.lua

-- {{{ Required libraries

-- If LuaRocks is installed, make sure that packages installed through it are
-- found (e.g. lgi). If LuaRocks is not installed, do nothing.
pcall(require, "luarocks.loader")

local gears         = require("gears")
local awful         = require("awful")
                      require("awful.autofocus")
local wibox         = require("wibox")
local beautiful     = require("beautiful")
local naughty       = require("naughty")
local lain          = require("lain")
--local menubar       = require("menubar")
local freedesktop   = require("freedesktop")
local hotkeys_popup = require("awful.hotkeys_popup")
                      require("awful.hotkeys_popup.keys")
local mytable       = awful.util.table or gears.table -- 4.{0,1} compatibility

-- }}}

-- {{{ Error handling

-- Check if awesome encountered an error during startup and fell back to
-- another config (This code will only ever execute for the fallback config)
if awesome.startup_errors then
    naughty.notify {
        preset = naughty.config.presets.critical,
        title = "Oops, there were errors during startup!",
        text = awesome.startup_errors
    }
end

-- Handle runtime errors after startup
do
    local in_error = false

    awesome.connect_signal("debug::error", function (err)
        if in_error then return end

        in_error = true

        naughty.notify {
            preset = naughty.config.presets.critical,
            title = "Oops, an error happened!",
            text = tostring(err)
        }

        in_error = false
    end)
end

-- }}}

-- {{{ Autostart windowless processes

-- This function will run once every time Awesome is started
local function run_once(cmd_arr)
    for _, cmd in ipairs(cmd_arr) do
        awful.spawn.with_shell(string.format("pgrep -u $USER -fx '%s' > /dev/null || (%s)", cmd, cmd))
    end
end

--run_once({ "urxvtd", "unclutter -root" }) -- comma-separated entries
run_once({ "picom" })
run_once({ "xfce4-power-manager" })

-- Keep the screen from blanking. xfce4-power-manager re-applies its own
-- DPMS profile on every AC<->battery change, so re-assert this after it starts.
awful.spawn.with_shell("xset s off; xset s noblank; xset -dpms; xset -b")

-- This function implements the XDG autostart specification
--[[
awful.spawn.with_shell(
    'if (xrdb -query | grep -q "^awesome\\.started:\\s*true$"); then exit; fi;' ..
    'xrdb -merge <<< "awesome.started:true";' ..
    -- list each of your autostart commands, followed by ; inside single quotes, followed by ..
    'dex --environment Awesome --autostart --search-paths ' ..
    '"${XDG_CONFIG_HOME:-$HOME/.config}/autostart:${XDG_CONFIG_DIRS:-/etc/xdg}/autostart";' -- https://github.com/jceb/dex
)
--]]

-- }}}

-- {{{ Variable definitions

local themes = {
    "blackburn",       -- 1
    "copland",         -- 2
    "dremora",         -- 3
    "holo",            -- 4
    "multicolor",      -- 5
    "powerarrow",      -- 6
    "powerarrow-dark", -- 7
    "rainbow",         -- 8
    "steamburn",       -- 9
    "vertex"           -- 10
}

local chosen_theme = themes[5]
local modkey       = "Mod4"
local altkey       = "Mod1"
local ctrlkey      = "Control"
--local terminal     = "urxvtc"

local vi_focus     = false -- vi-like client focus https://github.com/lcpz/awesome-copycats/issues/275
local cycle_prev   = true  -- cycle with only the previously focused client or all https://github.com/lcpz/awesome-copycats/issues/274
local editor       = os.getenv("EDITOR") or "nvim"
local browser      = "firefox"

local terminal    = "wezterm"
local secterminal = "st"
--local filex       = "ranger"
--local filex       = "lf"
local filex       = "yazi"

-- mod-shift-q: true opens the power menu (sysmenu.sh, same as dwm), false
-- quits awesome straight away
local quit_uses_sysmenu = true

-- true: switching layout applies it to every tag (on all screens), false:
-- only the current tag changes (awesome's default per-tag layouts).
-- mod-shift-r toggles it at runtime
local layout_applies_to_all_tags = true

awful.util.terminal = terminal
awful.util.tagnames = { "1", "2", "3", "4", "5", "6", "7", "8", "9" }
-- In dwm's layouts[] order (without deck and centeredfloatingmaster), then
-- awesome's extra tile variants: scrolling on the layoutbox cycles them and
-- the layout menu (mod-r) lists them in this order
awful.layout.layouts = {
    awful.layout.suit.spiral,
    awful.layout.suit.tile,
    awful.layout.suit.tile.bottom,
    awful.layout.suit.spiral.dwindle,
    awful.layout.suit.max,
    lain.layout.centerwork,
    awful.layout.suit.floating,
    awful.layout.suit.tile.left,
    awful.layout.suit.tile.top,
    --awful.layout.suit.fair,
    --awful.layout.suit.fair.horizontal,
    --awful.layout.suit.max.fullscreen,
    --awful.layout.suit.magnifier,
    --awful.layout.suit.corner.nw,
    --awful.layout.suit.corner.ne,
    --awful.layout.suit.corner.sw,
    --awful.layout.suit.corner.se,
    --lain.layout.cascade,
    --lain.layout.cascade.tile,
    --lain.layout.centerwork.horizontal,
    --lain.layout.termfair,
    --lain.layout.termfair.center
}

lain.layout.termfair.nmaster           = 3
lain.layout.termfair.ncol              = 1
lain.layout.termfair.center.nmaster    = 3
lain.layout.termfair.center.ncol       = 1
lain.layout.cascade.tile.offset_x      = 2
lain.layout.cascade.tile.offset_y      = 32
lain.layout.cascade.tile.extra_padding = 5
lain.layout.cascade.tile.nmaster       = 5
lain.layout.cascade.tile.ncol          = 2

-- Pick a layout for the focused screen's tag from layout_menu.sh (rofi, with
-- an ascii preview of each). Run by mod-r and a click on the layoutbox.
awful.util.layout_menu = function()
    local layouts = awful.layout.layouts
    local cur = gears.table.hasitem(layouts, awful.layout.get()) or 1
    local cmd = { "env", "LAYOUT_MENU_CURRENT=" .. (cur - 1),
                  os.getenv("HOME") .. "/.local/bin/my_scripts/layout_menu.sh" }
    for _, l in ipairs(layouts) do
        table.insert(cmd, awful.layout.getname(l))
    end
    awful.spawn.easy_async(cmd, function(out)
        local i = tonumber(out)
        if i and layouts[i + 1] then
            awful.layout.set(layouts[i + 1])
        end
    end)
end

-- Mirror a layout change on one tag to all other tags while
-- layout_applies_to_all_tags is on. Hooks the tag signal rather than the
-- keybindings, so layoutbox clicks and awful.layout.inc are covered too. The
-- guard stops the other tags' own property::layout signals from propagating
-- again.
local syncing_layout = false
local function sync_layout(t)
    if syncing_layout or not layout_applies_to_all_tags then return end
    syncing_layout = true
    for _, other in ipairs(root.tags()) do
        if other ~= t and other.layout ~= t.layout then
            other.layout = t.layout
        end
    end
    syncing_layout = false
end
tag.connect_signal("property::layout", sync_layout)

-- A notification that replaces the last one with the same tag instead of
-- stacking (like the x-dunst-stack-tag hint dwm sends)
local wm_notifications = {}
local function wm_notify(tag, text)
    local last = wm_notifications[tag]
    wm_notifications[tag] = naughty.notify { text = text, timeout = 2, replaces_id = last and last.id }
end

-- Switch between one layout for all tags and a layout per tag; switching
-- back to all tags gives every tag the current one (like dwm's mod-shift-r)
local function toggle_layout_all_tags()
    layout_applies_to_all_tags = not layout_applies_to_all_tags
    local t = awful.screen.focused().selected_tag
    if t then sync_layout(t) end
    wm_notify("layout", layout_applies_to_all_tags and "layout: all tags" or "layout: per tag")
end

-- One more / one less client in the master area, and say how many (like dwm);
-- sensible: awful keeps the count within the number of tiled clients
local function inc_nmaster(add)
    awful.tag.incnmaster(add, nil, true)
    local t = awful.screen.focused().selected_tag
    if t then wm_notify("nmaster", "master: " .. t.master_count) end
end

-- Vertical resize, like dwm's setcfact: the focused window's share of the
-- height of its column (of the width of its row in tile.bottom/top). Only the
-- tile layouts keep these shares; awful.client.incwfact errors on a column
-- they haven't filled in, so the other layouts do nothing
local function wfact_layout(c)
    local name = awful.layout.getname(awful.layout.get(c.screen))
    return name == "tile" or name == "tileleft" or name == "tilebottom" or name == "tiletop"
end
local function inc_wfact(add)
    local c = client.focus
    if c and not c.floating and wfact_layout(c) then awful.client.incwfact(add, c) end
end
-- An even share of the column again
local function reset_wfact()
    local c = client.focus
    local w = c and not c.floating and wfact_layout(c) and awful.client.idx(c)
    if w then awful.client.setwfact(1 / w.num, c) end
end

-- https://awesomewm.org/doc/api/classes/client.html
awful.util.taglist_buttons = mytable.join(
    awful.button({ }, 1, function(t) t:view_only() end),
    awful.button({ modkey }, 1, function(t)
        if client.focus then client.focus:move_to_tag(t) end
    end),
    awful.button({ }, 3, awful.tag.viewtoggle),
    awful.button({ modkey }, 3, function(t)
        if client.focus then client.focus:toggle_tag(t) end
    end),
    awful.button({ }, 4, function(t) awful.tag.viewprev(t.screen) end),
    awful.button({ }, 5, function(t) awful.tag.viewnext(t.screen) end)
)

awful.util.tasklist_buttons = mytable.join(
     awful.button({ }, 1, function(c)
         if c == client.focus then
             c.minimized = true
         else
             c:emit_signal("request::activate", "tasklist", { raise = true })
         end
     end),
     awful.button({ }, 3, function()
         awful.menu.client_list({ theme = { width = 250 } })
     end),
     awful.button({ }, 4, function() awful.client.focus.byidx(1) end),
     awful.button({ }, 5, function() awful.client.focus.byidx(-1) end)
)

beautiful.init(string.format("%s/.config/awesome/themes/%s/theme.lua", os.getenv("HOME"), chosen_theme))

-- }}}

-- {{{ Menu

-- Create a launcher widget and a main menu
local myawesomemenu = {
   { "Hotkeys", function() hotkeys_popup.show_help(nil, awful.screen.focused()) end },
   { "Manual", string.format("%s -e man awesome", terminal) },
   { "Edit config", string.format("%s -e %s %s", terminal, editor, awesome.conffile) },
   { "Restart", awesome.restart },
   { "Quit", function() awesome.quit() end },
}

awful.util.mymainmenu = freedesktop.menu.build {
    before = {
        { "Awesome", myawesomemenu, beautiful.awesome_icon },
        -- other triads can be put here
    },
    after = {
        { "Open terminal", terminal },
        -- other triads can be put here
    }
}

-- Hide the menu when the mouse leaves it
--[[
awful.util.mymainmenu.wibox:connect_signal("mouse::leave", function()
    if not awful.util.mymainmenu.active_child or
       (awful.util.mymainmenu.wibox ~= mouse.current_wibox and
       awful.util.mymainmenu.active_child.wibox ~= mouse.current_wibox) then
        awful.util.mymainmenu:hide()
    else
        awful.util.mymainmenu.active_child.wibox:connect_signal("mouse::leave",
        function()
            if awful.util.mymainmenu.wibox ~= mouse.current_wibox then
                awful.util.mymainmenu:hide()
            end
        end)
    end
end)
--]]

-- Set the Menubar terminal for applications that require it
--menubar.utils.terminal = terminal

-- }}}

-- {{{ Screen

-- Re-set wallpaper when a screen's geometry changes (e.g. different resolution)
screen.connect_signal("property::geometry", function(s)
    -- Wallpaper
    if beautiful.wallpaper then
        local wallpaper = beautiful.wallpaper
        -- If wallpaper is a function, call it with the screen
        if type(wallpaper) == "function" then
            wallpaper = wallpaper(s)
        end
        gears.wallpaper.maximized(wallpaper, s, true)
    end
end)

-- Maximize a lone firefox (like dwm's browser gaps); mod-ctrl-z toggles it.
-- With other tiled clients on the tag, firefox follows the layout (gaps and
-- all) however it got maximized: awesome keeps a maximized state across
-- restarts and firefox restores its own. Only a maximize with
-- mod-shift-ctrl-m is left alone (manual_maximized, kept across restarts).
local firefox_auto_max = true
awful.client.property.persist("manual_maximized", "boolean")

-- No borders when rearranging only 1 non-floating or maximized client
screen.connect_signal("arrange", function (s)
    local only_one = #s.tiled_clients == 1
    for _, c in pairs(s.clients) do
        if only_one and not c.floating or c.maximized or c.fullscreen then
            c.border_width = 0
        else
            c.border_width = beautiful.border_width
        end
    end

  -- Maximize firefox when it's the only client the layout arranges (a
  -- maximized one counts, floating and minimized ones don't), else let the
  -- layout place it
  local ntiled = 0
  for _, c in ipairs(s.clients) do
    if not c.floating and not c.minimized then ntiled = ntiled + 1 end
  end
  for _, c in ipairs(s.clients) do
    if (c.class == "firefox" or c.class == "firefox-esr")
       and not awful.client.property.get(c, "manual_maximized") then
      local lone = ntiled == 1 and not c.floating and firefox_auto_max
      if c.maximized ~= lone then
        c.maximized = lone
        -- Re-tile: un-maximizing only re-arranges as a side effect of
        -- firefox's geometry changing, and after a restart the geometry it
        -- restores is the maximized one
        awful.layout.arrange(s)
      end
    end
  end

end)

-- Create a wibox for each screen and add it
awful.screen.connect_for_each_screen(function(s) beautiful.at_screen_connect(s) end)

check_toggle_widget_visibility()

-- }}}

-- {{{ Mouse bindings

--root.buttons(mytable.join(
--    awful.button({ }, 3, function () awful.util.mymainmenu:toggle() end),
--    awful.button({ }, 4, awful.tag.viewnext),
--    awful.button({ }, 5, awful.tag.viewprev)
--))

-- Show/hide the bar(s) of one screen (dwm togglebar)
local function toggle_bar(s)
    s.mywibox.visible = not s.mywibox.visible
    if s.mybottomwibox then
        s.mybottomwibox.visible = not s.mybottomwibox.visible
    end
end

root.buttons(mytable.join(
    -- bind button2 on the desktop: toggle the bar on that screen (dwm rootwin-button2)
    awful.button({ }, 2, function () toggle_bar(mouse.screen) end)
))

-- }}}

-- {{{ Key bindings

-- Volume control: pactl like dwm. easy_async so awesome doesn't block;
-- the ALSA widget reads the same sink through Master, so just refresh it
local function pactl(args)
    awful.spawn.easy_async("pactl " .. args, function () beautiful.volume.update() end)
end

-- Focus the first (top) or last (bottom) visible client in the stack, in the
-- same order mod-j/k walk (dwm focusstack 0 / -1)
local function focus_stack_end(last)
    local cls = awful.client.visible(awful.screen.focused())
    local c = cls[last and #cls or 1]
    if c then
        client.focus = c
        c:raise()
    end
end

-- Spawn for the keybinds: awful.spawn / awful.spawn.with_shell with a
-- notification when the command can't run or isn't found (exit code 127 from
-- a script or the shell), which otherwise only reaches ~/.xsession-errors
local function spawn_failed(title, text)
    naughty.notify { preset = naughty.config.presets.critical, title = title,
                     text = gears.string.xml_escape(text) }
end
local function spawn_exit(cmd)
    return function (reason, code)
        if reason == "exit" and code == 127 then spawn_failed("command not found", cmd) end
    end
end
local function spawn(cmd)
    -- true: startup notification, like awful.spawn
    local pid = awesome.spawn(cmd, true, false, false, false, spawn_exit(cmd))
    if type(pid) == "string" then spawn_failed("can't run " .. cmd, pid) end
end
local function spawn_shell(cmd)
    local pid = awesome.spawn({ awful.util.shell, "-c", cmd }, false, false, false, false, spawn_exit(cmd))
    if type(pid) == "string" then spawn_failed("can't run " .. cmd, pid) end
end

globalkeys = mytable.join(
    -- {{{ Personal keybindings

    -- Awesome keybindings
    -- bind mod-return: spawn term_wd.sh
    awful.key({ modkey,         }, "Return", function () spawn_shell( "~/.local/bin/my_scripts/term_wd.sh ".. terminal) end,
              {description = "Launch terminal wd", group = "awesome"}),
    -- bind mod-shift-return: spawn terminal
    awful.key({ modkey, "Shift" }, "Return", function () spawn( terminal ) end,
              {description = "Launch terminal", group = "awesome"}),
    -- bind mod-ctrl-return: spawn term_wd.sh st
    awful.key({ modkey, ctrlkey }, "Return", function () spawn_shell( "~/.local/bin/my_scripts/term_wd.sh " .. secterminal ) end,
              {description = "Launch secondary terminal wd", group = "awesome"}),

    -- bind mod-ctrl-r: awesome.restart
    awful.key({ modkey, ctrlkey }, "r", awesome.restart,
              {description = "Reload awesome", group = "awesome"}),

    -- bind mod-shift-q: spawn sysmenu.sh, or awesome.quit (quit_uses_sysmenu)
    awful.key({ modkey, "Shift" }, "q", function ()
            if quit_uses_sysmenu then
                spawn("/home/jonas/.local/bin/my_scripts/sysmenu.sh")
            else
                awesome.quit()
            end
        end,
        {description = quit_uses_sysmenu and "Quit (power menu)" or "Quit awesome", group = "awesome"}),

    -- bind F1: hotkeys_popup.show_help
    awful.key({ }, "F1",      hotkeys_popup.show_help,
        {description = "Show help", group="awesome"}),

    --awful.key({ modkey, "Shift" }, "w", function () awful.spawn( browser ) end,
    --          {description = "Launch firefox", group = "awesome"}),
    -- awful.key({ modkey, ctrlkey }, "w", function () awful.util.mymainmenu:show() end,
    --     {description = "Show main menu", group = "awesome"}),
    -- bind mod-shift-p: toggle wibox visibility
    awful.key({ modkey, "Shift" }, "p", function ()
            for s in screen do
                s.mywibox.visible = not s.mywibox.visible
                if s.mybottomwibox then
                    s.mybottomwibox.visible = not s.mybottomwibox.visible
                end
            end
        end,
        {description = "Show/hide wibox (bar)", group = "awesome"}),

    -- bind mod-ctrl-p: toggle_widget_visibility
    awful.key({ modkey, ctrlkey }, "p", function() toggle_widget_visibility() end,
              { description = "toggle widgets visibility", group = "custom" }),

    -- bind mod-ctrl-shift-p: toggle wibox on the focused screen only
    awful.key({ modkey, ctrlkey, "Shift" }, "p", function () toggle_bar(awful.screen.focused()) end,
        {description = "Show/hide wibox (bar) on this screen", group = "awesome"}),

    -- bind mod-ctrl-w: toggle_title
    awful.key({ modkey, ctrlkey }, "w", function () toggle_title() end,
        {description = "Show/hide window title", group = "awesome"}),

    -- bind mod-ctrl-shift-w: toggle_short_title
    awful.key({ modkey, ctrlkey, "Shift" }, "w", function () toggle_short_title() end,
        {description = "Shorten long window titles on/off", group = "awesome"}),

    -- bind mod-a: spawn tmux_attach.sh
    awful.key({ modkey },            "a",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/tmux_attach.sh "..terminal)  end,
              {description = "run tmux", group = "launcher"}),

    -- bind mod-g: spawn nvim_fzf.sh
    awful.key({ modkey },            "g",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/nvim_fzf.sh "..terminal)   end,
              {description = "nvim_fzf", group = "launcher"}),

    -- bind mod-d: spawn launcher.sh (dmenu, or rofi with LAUNCHER=rofi)
    awful.key({ modkey },            "d",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/launcher.sh")   end,
              {description = "run launcher (dmenu/rofi)", group = "launcher"}),

    -- bind mod-c: spawn term_calc.sh
    awful.key({ modkey },            "c",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/term_calc.sh "..terminal)   end,
              {description = "calculator", group = "launcher"}),

    -- bind mod-shift-c: spawn code_helper.sh new
    awful.key({ modkey, "Shift" },            "c",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/code_helper.sh new "..terminal)   end,
              {description = "code launcher (new)", group = "launcher"}),

    --awful.key({ modkey, "Control" },            "c",     function ()
    --awful.spawn("GTK_THEME=Adwaita:dark gnome-calendar")   end,
    --          {description = "calendar", group = "launcher"}),
    -- bind mod-ctrl-c: spawn yad calendar
    awful.key({ modkey, "Control" },            "c",     function ()
    spawn("yad --calendar --no-buttons")   end,
              {description = "calendar", group = "launcher"}),

    -- bind mod-shift-d: spawn code_helper.sh old
    awful.key({ modkey, "Shift" },            "d",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/code_helper.sh old " .. terminal)   end,
              {description = "code launcher (old)", group = "launcher"}),

    -- bind mod-w: spawn yazi ~/
    awful.key({ modkey },            "w",     function ()
    spawn(terminal.. " -e " .. filex .. " ~/")    end,
              {description = "run file explorer", group = "launcher"}),

    -- bind mod-e: spawn file_explorer_wd.sh
    awful.key({ modkey },            "e",        function ()
    spawn("/home/jonas/.local/bin/my_scripts/file_explorer_wd.sh " .. terminal .. " " .. filex )   end,
              {description = "run file explorer in wd", group = "launcher"}),

    -- bind mod-shift-e: spawn sysmenu.sh
    awful.key({ modkey, "Shift"     },            "e",        function ()
    spawn("/home/jonas/.local/bin/my_scripts/sysmenu.sh")  end,
              {description = "Run sysmenu", group = "launcher"}),

    -- bind mod-shift-s: spawn win_screenshot_awsm.sh
    awful.key({ modkey, "Shift"     },            "s",        function ()
    spawn("/home/jonas/.local/bin/my_scripts/win_screenshot_awsm.sh")    end,
              {description = "Screenshot to cb", group = "launcher"}),

    -- bind mod-ctrl-s: spawn tesseract_ocr.sh
    awful.key({ modkey, "Control"     },            "s",        function ()
    spawn("/home/jonas/.local/bin/my_scripts/tesseract_ocr.sh")    end,
              {description = "Screenshot ocr", group = "launcher"}),

    -- bind mod-shift-x: spawn i3lock
    awful.key({ modkey, "Shift"    },            "x",     function ()
    spawn("i3lock")     end,
              {description = "i3lock", group = "launcher"}),

    -- bind mod-ctrl-x: spawn lock_random.sh (i3lock with a random lockscreen image)
    awful.key({ modkey, "Control"     },            "x",        function ()
    spawn("/home/jonas/.local/bin/my_scripts/lock_random.sh")  end,
              {description = "i3lock pic", group = "launcher"}),

    -- bind mod-shift-comma: spawn suspend_awsm.sh (pause music, lock, suspend)
    awful.key({ modkey, "Shift"    },            "comma",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/suspend_awsm.sh")   end,
              {description = "Pause music, lock and suspend", group = "launcher"}),

    -- bind mod-ctrl-comma: spawn suspend_mute.sh
    awful.key({ modkey, ctrlkey    },            "comma",     function ()
    spawn_shell("~/.local/bin/my_scripts/alert_exit.sh && ~/.local/bin/my_scripts/suspend_mute.sh")   end,
              {description = "Mute and suspend", group = "launcher"}),

    -- bind mod-comma: spawn progrm_helper.sh
    awful.key({ modkey },            "comma",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/progrm_helper.sh " .. terminal)   end,
              {description = "Open a note (progrm_helper)", group = "launcher"}),

    -- bind mod-shift-period: spawn suspend_awsm_lock.sh (pause music, mute, lock, suspend)
    awful.key({ modkey, "Shift"    },            "period",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/suspend_awsm_lock.sh")    end,
              {description = "Pause music, mute, lock and suspend", group = "launcher"}),

    -- bind mod-v: spawn clip_history.sh
    awful.key({modkey},            "v",        function ()
    spawn("/home/jonas/.local/bin/my_scripts/clip_history.sh")   end,
              {description = "clip_history", group = "launcher"}),

    -- bind mod-shift-v: spawn qr_clip.sh
    awful.key({ modkey, "Shift" },            "v",        function ()
    spawn("/home/jonas/.local/bin/my_scripts/qr_clip.sh")   end,
              {description = "QR code of clipboard", group = "launcher"}),

    -- bind mod-period: spawn emojipick
    awful.key({modkey},            "period",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/emojipick/emojipick")   end,
              {description = "Emojipick", group = "launcher"}),

    -- bind mod-b: spawn htop
    awful.key({modkey},            "b",     function ()
    spawn(terminal.. " -e htop")    end,
              {description = "Htop", group = "launcher"}),

    -- bind mod-shift-b: spawn btop
    awful.key({ modkey, "Shift"    },            "b",     function ()
    spawn(terminal.. " -e btop") end,
              {description = "Btop", group = "launcher"}),

    -- bind mod-ctrl-b: spawn sudo btop
    awful.key({ modkey, "Control"    },            "b",     function ()
    spawn(terminal .. " -e sudo btop")    end,
              {description = "Btop (root)", group = "launcher"}),

    -- bind mod-n: spawn files_wd.sh
    awful.key({ modkey },            "n",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/files_wd.sh")     end,
              {description = "run file manager in wd", group = "launcher"}),

    -- bind mod-shift-n: spawn thunar
    awful.key({ modkey, "Shift"    },            "n",     function ()
    spawn("thunar")  end,
              {description = "run thunar", group = "launcher"}),

    -- bind mod-ctrl-n: spawn open_notes.sh 1
    awful.key({ modkey, "Control"    },            "n",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/open_notes.sh 1 "..terminal)    end,
              {description = "Open notes 1", group = "launcher"}),

    -- bind mod-m: spawn nm-connection-editor
    awful.key({modkey},            "m",     function ()
    spawn("nm-connection-editor")  end,
              {description = "Network connections", group = "launcher"}),

    -- bind mod-shift-m: spawn spotify
    awful.key({ modkey, "Shift"    },            "m",     function ()
    spawn("spotify")      end,
              {description = "Spotify", group = "launcher"}),

    -- bind mod-ctrl-m: spawn open_notes.sh 2
    awful.key({ modkey, "Control"    },            "m",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/open_notes.sh 2 "..terminal)   end,
              {description = "Open notes 2", group = "launcher"}),

    -- bind mod-p: spawn xrandr_helper.sh
    awful.key({modkey},            "p",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/xrandr_helper.sh")  end,
              {description = "Xrandr", group = "launcher"}),

    -- bind mod-t: spawn script_copy.sh
    awful.key({modkey},            "t",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/script_copy.sh")  end,
              {description = "Script_copy", group = "launcher"}),

    -- bind mod-shift-t: spawn script_helper.sh
    awful.key({ modkey, "Shift"    },           "t",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/script_helper.sh "..terminal)      end,
              {description = "Script_helper", group = "launcher"}),

    -- bind mod-section: spawn sysfetch.sh (system info notification, like neofetch)
    awful.key({modkey },            "section",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/sysfetch.sh")  end,
              {description = "System info", group = "launcher"}),
    -- bind mod-shift-section: spawn loadEww.sh (#49: shift-section is onehalf on the Swedish layout)
    awful.key({modkey, "Shift" },   "#49",         function ()
    spawn("sh /home/jonas/.local/bin/my_scripts/loadEww.sh")  end,
              {description = "Load Eww", group = "launcher"}),
    -- bind mod-backspace: spawn autoplay_pause.sh (toggle the wow_autoplay pause)
    awful.key({modkey },            "BackSpace",   function ()
    spawn("/home/jonas/.local/bin/my_scripts/autoplay_pause.sh")  end,
              {description = "Toggle the wow_autoplay pause", group = "launcher"}),


    -- bind Print: spawn screenshot_select.sh
    awful.key({ },  "Print",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/screenshot_select.sh")   end,
              {description = "Screenshot selection", group = "launcher"}),

    -- bind shift-Print: spawn screenshot.sh
    awful.key({ "Shift"  },  "Print",     function ()
    spawn("sh /home/jonas/.local/bin/my_scripts/screenshot.sh")  end,
              {description = "Screenshot full screen", group = "launcher"}),

    -- bind ctrl-Print: spawn screenshot_ocr.sh
    awful.key({ "Control" },  "Print",     function ()
    spawn("/home/jonas/.local/bin/my_scripts/screenshot_ocr.sh")  end,
              {description = "Screenshot OCR", group = "launcher"}),

    -- bind mod-left: awful.tag.viewprev
    awful.key({ modkey,         }, "Left",   awful.tag.viewprev,
        {description = "view previous", group = "tag"}),
    -- bind mod-right: awful.tag.viewnext
    awful.key({ modkey,         }, "Right",  awful.tag.viewnext,
        {description = "view next", group = "tag"}),

    -- awful.key({ altkey,         }, "Escape", awful.tag.history.restore,
    --     {description = "go back", group = "tag"}),

     -- Tag browsing ALT+TAB (ALT+SHIFT+TAB)
    --awful.key({ altkey,         }, "Tab", awful.tag.viewnext,
    --    {description = "view next", group = "tag"}),
    --awful.key({ altkey, "Shift" }, "Tab", awful.tag.viewprev,
    --    {description = "view previous", group = "tag"}),

    -- bind alt-tab: lain.util.tag_view_nonempty +1 (next nonempty)
     awful.key({ altkey }, "Tab", function () lain.util.tag_view_nonempty(1) end,
               {description = "view next nonempty", group = "tag"}),

    -- bind alt-shift-tab: lain.util.tag_view_nonempty -1 (previous nonempty)
     awful.key({ altkey, "Shift" }, "Tab", function () lain.util.tag_view_nonempty(-1) end,
               {description = "view previous nonempty", group = "tag"}),

    -- bind mod-j: awful.client.focus.byidx +1 (focus next)
    awful.key({ modkey,         }, "j", function () awful.client.focus.byidx( 1) end,
        {description = "Focus next by index", group = "client"}),
    -- bind mod-k: awful.client.focus.byidx -1 (focus previous)
    awful.key({ modkey,         }, "k", function () awful.client.focus.byidx(-1) end,
        {description = "Focus previous by index", group = "client"}),
    -- bind mod-ctrl-j: focus bottom of stack
    awful.key({ modkey, ctrlkey }, "j", function () focus_stack_end(true) end,
        {description = "Focus bottom of stack", group = "client"}),
    -- bind mod-ctrl-k: focus top of stack
    awful.key({ modkey, ctrlkey }, "k", function () focus_stack_end(false) end,
        {description = "Focus top of stack", group = "client"}),

    -- By direction client focus
    --awful.key({ altkey, "Shift" }, "j", function() awful.client.focus.global_bydirection("down")
    --    if client.focus then client.focus:raise() end end,
    --    {description = "Focus down", group = "client"}),
    --awful.key({ altkey, "Shift" }, "k", function() awful.client.focus.global_bydirection("up")
    --    if client.focus then client.focus:raise() end end,
    --    {description = "Focus up", group = "client"}),
    --awful.key({ altkey, "Shift" }, "h", function() awful.client.focus.global_bydirection("left")
    --    if client.focus then client.focus:raise() end end,
    --    {description = "Focus left", group = "client"}),
    --awful.key({ altkey, "Shift" }, "l", function() awful.client.focus.global_bydirection("right")
    --    if client.focus then client.focus:raise() end end,
    --    {description = "Focus right", group = "client"}),

    -- bind mod-ctrl-down: awful.client.focus.global_bydirection down
    awful.key({ ctrlkey, modkey }, "Down", function() awful.client.focus.global_bydirection("down")
        if client.focus then client.focus:raise() end end,
        {description = "Focus down", group = "client"}),
    -- bind mod-ctrl-up: awful.client.focus.global_bydirection up
    awful.key({ ctrlkey, modkey }, "Up", function() awful.client.focus.global_bydirection("up")
        if client.focus then client.focus:raise() end end,
        {description = "Focus up", group = "client"}),
    -- bind mod-ctrl-left: awful.client.focus.global_bydirection left
    awful.key({ ctrlkey, modkey }, "Left", function() awful.client.focus.global_bydirection("left")
        if client.focus then client.focus:raise() end end,
        {description = "Focus left", group = "client"}),
    -- bind mod-ctrl-right: awful.client.focus.global_bydirection right
    awful.key({ ctrlkey, modkey }, "Right", function() awful.client.focus.global_bydirection("right")
        if client.focus then client.focus:raise() end end,
        {description = "Focus right", group = "client"}),

    -- bind mod-shift-j: awful.client.swap.byidx +1 (swap next)
    awful.key({ modkey, "Shift" }, "j", function () awful.client.swap.byidx(1) end,
        {description = "swap with next client by index", group = "client"}),
    -- bind mod-shift-k: awful.client.swap.byidx -1 (swap previous)
    awful.key({ modkey, "Shift" }, "k", function () awful.client.swap.byidx( -1) end,
        {description = "swap with previous client by index", group = "client"}),
    -- bind mod-shift-ctrl-j: move client to bottom of stack
    awful.key({ modkey, "Shift", ctrlkey }, "j", function ()
            if client.focus then awful.client.setslave(client.focus) end
        end, {description = "move client to bottom of stack", group = "client"}),
    -- bind mod-shift-ctrl-k: move client to top of stack
    awful.key({ modkey, "Shift", ctrlkey }, "k", function ()
            if client.focus then awful.client.setmaster(client.focus) end
        end, {description = "move client to top of stack", group = "client"}),
    -- bind mod-l: awful.screen.focus_relative +1 (focus next screen)
    awful.key({ modkey          }, "l", function () awful.screen.focus_relative(1) end,
        {description = "focus the next screen", group = "screen"}),
    -- bind mod-h: awful.screen.focus_relative -1 (focus previous screen)
    awful.key({ modkey          }, "h", function () awful.screen.focus_relative(-1) end,
        {description = "focus the previous screen", group = "screen"}),
    -- bind mod-u: awful.client.urgent.jumpto, or say there's none
    awful.key({ modkey,         }, "u", function ()
        if awful.client.urgent.get() then awful.client.urgent.jumpto()
        else wm_notify("urgent", "no urgent window") end
    end,
        {description = "jump to urgent client", group = "client"}),
    -- awful.key({ ctrlkey,        }, "Tab", function () awful.client.focus.history.previous()
    --     if client.focus then client.focus:raise() end end,
    --     {description = "go back", group = "client"}),

    -- On the fly useless gaps change. The gap is applied on both sides of
    -- each window, so ±2 here is close to dwm's ±3 between windows
    -- bind mod-+: lain.util.useless_gaps_resize +2 (increment gaps)
    awful.key({ modkey }, "+", function () lain.util.useless_gaps_resize(2) end,
        {description = "increment useless gaps", group = "tag"}),
    -- bind mod--: lain.util.useless_gaps_resize -2 (decrement gaps)
    awful.key({ modkey }, "-", function () lain.util.useless_gaps_resize(-2) end,
        {description = "decrement useless gaps", group = "tag"}),
    -- bind mod-shift-+: lain.util.useless_gaps_resize +1 (increment gaps by 1)
    awful.key({ modkey, "Shift" }, "+", function () lain.util.useless_gaps_resize(1) end,
        {description = "increment useless gaps by 1", group = "tag"}),
    -- bind mod-shift--: lain.util.useless_gaps_resize -1 (decrement gaps by 1)
    awful.key({ modkey, "Shift" }, "-", function () lain.util.useless_gaps_resize(-1) end,
        {description = "decrement useless gaps by 1", group = "tag"}),

    -- bind mod-ctrl-z: toggle maximizing a lone firefox (dwm togglebgaps)
    awful.key({ modkey, ctrlkey }, "z", function ()
      firefox_auto_max = not firefox_auto_max
      for s in screen do awful.layout.arrange(s) end
    end, {description = "Toggle maximizing a lone firefox", group = "tag"}),

    -- bind mod-z: toggle gaps (0 <-> previous gap, like dwm togglegaps)
    awful.key({ modkey }, "z", function ()
      local t = awful.screen.focused().selected_tag
      if t then
        if t.gap == 0 then
          t.gap = t.gap_before_off or beautiful.useless_gap
        else
          t.gap_before_off = t.gap
          t.gap = 0
        end
        awful.layout.arrange(t.screen)
      end
    end, {description = "Toggle gaps", group = "tag"}),

    -- bind mod-x: enable default gaps (theme useless_gap)
    awful.key({ modkey }, "x", function ()
      local t = awful.screen.focused().selected_tag
      if t then
        t.gap = beautiful.useless_gap
        awful.layout.arrange(t.screen)
      end
    end, {description = "Enable default gaps", group = "tag"}),

    -- bind mod-o: awful.tag.incmwfact +0.05 (increase master width)
    awful.key({ modkey }, "o", function () awful.tag.incmwfact( 0.05) end,
        {description = "increase master width factor", group = "layout"}),
    -- bind mod-y: awful.tag.incmwfact -0.05 (decrease master width)
    awful.key({ modkey }, "y", function () awful.tag.incmwfact(-0.05) end,
        {description = "decrease master width factor", group = "layout"}),
    -- bind mod-alt-y: awful.client.incwfact -0.1 (focused window shorter)
    awful.key({ modkey, altkey }, "y", function () inc_wfact(-0.1) end,
        {description = "focused window shorter (tile layouts)", group = "layout"}),
    -- bind mod-alt-o: awful.client.incwfact +0.1 (focused window taller)
    awful.key({ modkey, altkey }, "o", function () inc_wfact(0.1) end,
        {description = "focused window taller (tile layouts)", group = "layout"}),
    -- bind mod-alt-x: focused window back to an even share of its column
    awful.key({ modkey, altkey }, "x", reset_wfact,
        {description = "focused window back to its default size", group = "layout"}),

    -- Layout keys like dwm (per tag). No awesome equivalent for dwm's deck
    -- (mod-ctrl-u)
    -- bind mod-less: layout spiral
    awful.key({ modkey }, "less", function () awful.layout.set(awful.layout.suit.spiral) end,
        {description = "layout: spiral", group = "layout"}),
    -- bind mod-s: layout tile.bottom (dwm bstack)
    awful.key({ modkey }, "s", function () awful.layout.set(awful.layout.suit.tile.bottom) end,
        {description = "layout: bottom stack", group = "layout"}),
    -- bind mod-ctrl-t: layout tile
    awful.key({ modkey, ctrlkey }, "t", function () awful.layout.set(awful.layout.suit.tile) end,
        {description = "layout: tile", group = "layout"}),
    -- bind mod-ctrl-y: layout dwindle
    awful.key({ modkey, ctrlkey }, "y", function () awful.layout.set(awful.layout.suit.spiral.dwindle) end,
        {description = "layout: dwindle", group = "layout"}),
    -- bind mod-ctrl-i: layout max (dwm monocle)
    awful.key({ modkey, ctrlkey }, "i", function () awful.layout.set(awful.layout.suit.max) end,
        {description = "layout: monocle (max)", group = "layout"}),
    -- bind mod-ctrl-o: layout centerwork (dwm centeredmaster)
    awful.key({ modkey, ctrlkey }, "o", function () awful.layout.set(lain.layout.centerwork) end,
        {description = "layout: centered master", group = "layout"}),
    -- bind mod-r: layout menu (layout_menu.sh, like dwm)
    awful.key({ modkey }, "r", function () awful.util.layout_menu() end,
        {description = "layout menu", group = "layout"}),
    -- bind mod-shift-r: toggle layouts for all tags / per tag
    awful.key({ modkey, "Shift" }, "r", toggle_layout_all_tags,
        {description = "toggle layout for all tags / per tag", group = "layout"}),
    -- bind mod-shift-u: one more client in the master area
    awful.key({ modkey, "Shift" }, "u", function () inc_nmaster( 1) end,
        {description = "increase the number of master clients", group = "layout"}),
    -- bind mod-shift-i: one less client in the master area
    awful.key({ modkey, "Shift" }, "i", function () inc_nmaster(-1) end,
        {description = "decrease the number of master clients", group = "layout"}),

    -- bind mod-shift-a: spawn picom_trans.sh -5 (decrease transparency)
    awful.key({ modkey, "Shift" }, "a", function() spawn("/home/jonas/.local/bin/my_scripts/picom_trans.sh -5") end,
        {description = "decrease transparency", group = "custom"}),

    -- bind mod-ctrl-a: spawn picom_trans.sh +5 (increase transparency)
    awful.key({ modkey, "Control" }, "a", function() spawn("/home/jonas/.local/bin/my_scripts/picom_trans.sh +5") end,
        {description = "increase transparency", group = "custom"}),

    -- bind mod-alt-a: spawn picom_trans.sh --reset (all windows back to picom.conf)
    awful.key({ modkey, altkey }, "a", function() spawn("/home/jonas/.local/bin/my_scripts/picom_trans.sh --reset") end,
        {description = "all windows back to picom.conf", group = "custom"}),

    -- bind mod-alt-shift-a: spawn picom_trans.sh --all -5 (all windows more transparent)
    awful.key({ modkey, altkey, "Shift" }, "a", function() spawn("/home/jonas/.local/bin/my_scripts/picom_trans.sh --all -5") end,
        {description = "all windows more transparent", group = "custom"}),

    -- bind mod-alt-ctrl-a: spawn picom_trans.sh --all +5 (all windows more opaque)
    awful.key({ modkey, altkey, "Control" }, "a", function() spawn("/home/jonas/.local/bin/my_scripts/picom_trans.sh --all +5") end,
        {description = "all windows more opaque", group = "custom"}),

    -- Dynamic tagging
    -- awful.key({ modkey, "Shift" }, "n", function () lain.util.add_tag() end,
    --     {description = "add new tag", group = "tag"}),
    -- awful.key({ modkey, "Shift" }, "r", function () lain.util.rename_tag() end,
    --     {description = "rename tag", group = "tag"}),
    -- awful.key({ modkey, "Shift" }, "Left", function () lain.util.move_tag(-1) end,
    --     {description = "move tag to the left", group = "tag"}),
    -- awful.key({ modkey, "Shift" }, "Right", function () lain.util.move_tag(1) end,
    --     {description = "move tag to the right", group = "tag"}),
    -- awful.key({ modkey, "Shift" }, "d", function () lain.util.delete_tag() end,
    --     {description = "delete tag", group = "tag"}),

    -- awful.key({ modkey, "Shift" }, "l", function () awful.tag.incmwfact( 0.05) end,
    --     {description = "increase master width factor", group = "layout"}),
    -- awful.key({ modkey, "Shift" }, "h", function () awful.tag.incmwfact(-0.05) end,
    --     {description = "decrease master width factor", group = "layout"}),
    -- awful.key({ modkey, "Shift" }, "Up", function () awful.tag.incnmaster( 1, nil, true) end,
    --     {description = "increase the number of master clients", group = "layout"}),
    -- awful.key({ modkey, "Shift" }, "Down", function () awful.tag.incnmaster(-1, nil, true) end,
    --     {description = "decrease the number of master clients", group = "layout"}),
    -- awful.key({ modkey, ctrlkey }, "h", function () awful.tag.incncol( 1, nil, true) end,
    --     {description = "increase the number of columns", group = "layout"}),
    -- awful.key({ modkey, ctrlkey }, "l", function () awful.tag.incncol(-1, nil, true) end,
    --     {description = "decrease the number of columns", group = "layout"}),
    -- awful.key({ modkey,         }, "Tab", function () awful.layout.inc( 1) end,
    --     {description = "select next", group = "layout"}),
    -- awful.key({ modkey, "Shift" }, "Tab", function () awful.layout.inc(-1) end,
    --     {description = "select previous", group = "layout"}),

    -- awful.key({ modkey, ctrlkey }, "n",
    --           function ()
    --               local c = awful.client.restore()
    --               -- Focus restored client
    --               if c then
    --                   client.focus = c
    --                   c:raise()
    --               end
    --           end,
    --           {description = "restore minimized", group = "client"}),

    -- bind mod-F12: toggle dropdown application (quake)
    awful.key({ modkey, }, "F12", function () awful.screen.focused().quake:toggle() end,
              {description = "dropdown application", group = "super"}),
    -- bind mod-apostrophe: toggle python3 scratchpad (dwm spterm)
    awful.key({ modkey }, "apostrophe", function () awful.screen.focused().quake_py:toggle() end,
              {description = "python3 scratchpad", group = "super"}),
    -- bind mod-shift-apostrophe: toggle terminal scratchpad (dwm spcalc)
    awful.key({ modkey, "Shift" }, "apostrophe", function () awful.screen.focused().quake_calc:toggle() end,
              {description = "terminal scratchpad", group = "super"}),

    -- Widgets popups
    -- awful.key({ modkey, altkey, }, "c", function () lain.widget.cal.show(7) end,
    --     {description = "show calendar", group = "widgets"}),
    -- awful.key({ altkey, }, "h", function () if beautiful.fs then beautiful.fs.show(7) end end,
    --     {description = "show filesystem", group = "widgets"}),
    -- awful.key({ altkey, }, "w", function () if beautiful.weather then beautiful.weather.show(7) end end,
    --     {description = "show weather", group = "widgets"}),

    -- Brightness
    --awful.key({ }, "XF86MonBrightnessUp", function () os.execute("xbacklight -inc 10") end,
    --    {description = "+10%", group = "hotkeys"}),
    --awful.key({ }, "XF86MonBrightnessDown", function () os.execute("xbacklight -dec 10") end,
    --    {description = "-10%", group = "hotkeys"}),
    -- bind XF86MonBrightnessUp: spawn brightness.sh +10
    awful.key({ },  "XF86MonBrightnessUp", function ()
      spawn("/home/jonas/.local/bin/my_scripts/brightness.sh +10") end,
      {description = "Brightness +10%", group = "hotkeys"}),
    -- bind XF86MonBrightnessDown: spawn brightness.sh -10
    awful.key({ },  "XF86MonBrightnessDown", function ()
      spawn("/home/jonas/.local/bin/my_scripts/brightness.sh -10") end,
      {description = "Brightness -10%", group = "hotkeys"}),

    -- Volume control (pactl helper above)
    --awful.key({ ctrlkey }, "Up",
    -- bind XF86AudioRaiseVolume: pactl volume +5%
    awful.key({ }, "XF86AudioRaiseVolume", function () pactl("set-sink-volume @DEFAULT_SINK@ +5%") end,
        {description = "Volume +5%", group = "hotkeys"}),
    --awful.key({ ctrlkey }, "Down",
    -- bind XF86AudioLowerVolume: pactl volume -5%
    awful.key({ }, "XF86AudioLowerVolume", function () pactl("set-sink-volume @DEFAULT_SINK@ -5%") end,
        {description = "Volume -5%", group = "hotkeys"}),
    -- bind XF86AudioMute: pactl toggle mute
    awful.key({ }, "XF86AudioMute", function () pactl("set-sink-mute @DEFAULT_SINK@ toggle") end,
        {description = "Toggle mute", group = "hotkeys"}),
    -- F10-F12 volume keys, like dwm
    -- bind F10: pactl toggle mute
    awful.key({ }, "F10", function () pactl("set-sink-mute @DEFAULT_SINK@ toggle") end,
        {description = "Toggle mute", group = "hotkeys"}),
    -- bind F11: pactl volume -5%
    awful.key({ }, "F11", function () pactl("set-sink-volume @DEFAULT_SINK@ -5%") end,
        {description = "Volume -5%", group = "hotkeys"}),
    -- bind F12: pactl volume +5%
    awful.key({ }, "F12", function () pactl("set-sink-volume @DEFAULT_SINK@ +5%") end,
        {description = "Volume +5%", group = "hotkeys"})

    -- Copy primary to clipboard (terminals to gtk)
    -- awful.key({ modkey }, "c", function () awful.spawn.with_shell("xsel | xsel -i -b") end,
    --     {description = "copy terminal to gtk", group = "hotkeys"}),
    -- Copy clipboard to primary (gtk to terminals)
    -- awful.key({ modkey }, "v", function () awful.spawn.with_shell("xsel -b | xsel") end,
    --     {description = "copy gtk to terminal", group = "hotkeys"}),
    -- awful.key({ altkey, "Shift" }, "x",
    --           function ()
    --               awful.prompt.run {
    --                 prompt       = "Run Lua code: ",
    --                 textbox      = awful.screen.focused().mypromptbox.widget,
    --                 exe_callback = awful.util.eval,
    --                 history_path = awful.util.get_cache_dir() .. "/history_eval"
    --               }
    --           end,
    --           {description = "lua execute prompt", group = "awesome"})
    --]]
)

-- Move c to the screen dir (+1/-1) away but stay on this one (dwm tagmon).
-- move_to_screen wraps the index and follows the client, so focus the
-- original screen again afterwards
local function send_to_screen(c, dir)
    local s = awful.screen.focused()
    c:move_to_screen(c.screen.index + dir)
    awful.screen.focus(s)
end

clientkeys = mytable.join(
    -- awful.key({ altkey, "Shift" }, "m",      lain.util.magnify_client,
    --           {description = "magnify client", group = "client"}),
    -- bind mod-f: toggle fullscreen
    awful.key({ modkey,           }, "f",
        function (c)
            c.fullscreen = not c.fullscreen
            c:raise()
        end,
        {description = "toggle fullscreen", group = "client"}),

    -- bind mod-q: killclient (close window)
    awful.key({ modkey }, "q", function (c) c:kill() end,
      {description = "close", group = "hotkeys"}),

    --awful.key({ modkey,         }, "space", awful.client.floating.toggle,
    --  {description = "toggle floating", group = "client"}),

    -- bind mod-space: toggle floating and center
    awful.key(
      { modkey }, "space",
      function(c)
        awful.client.floating.toggle(c)

        -- If the client is now floating, center it
        if c.floating then
          awful.placement.centered(c, {honor_workarea = true})
        end
      end,
      {description = "toggle floating and center", group = "client"}
    ),

    -- bind mod-shift-space: zoom (move to master; on master, promote the next one)
    awful.key({ modkey, "Shift" }, "space",
        function (c)
            if c.floating then return end
            local tiled = awful.client.tiled(c.screen)
            local target = c
            if tiled[1] == c then target = tiled[2] end
            if not target then return end
            awful.client.setmaster(target)
            client.focus = target
            target:raise()
        end, {description = "zoom (move to master)", group = "client"}),

    -- bind mod-shift-less: toggle sticky (show on all tags)
    awful.key({ modkey, "Shift" }, "less", function (c)
        c.sticky = not c.sticky
        wm_notify("sticky", c.sticky and "sticky: on" or "sticky: off")
    end,
        {description = "toggle sticky", group = "client"}),

    -- awful.key({ modkey, ctrlkey }, "Return", function (c) c:swap(awful.client.getmaster()) end,
    --   {description = "move to master", group = "client"}),
    -- awful.key({ modkey, "Shift" }, "t", function (c) c.ontop = not c.ontop end,
    --   {description = "toggle keep on top", group = "client"}),

    -- bind mod-shift-l: move client to next screen
    awful.key({ modkey, "Shift"}, "l",
        function ()
            local c = client.focus
            if c then c:move_to_screen() end
        end, {description = "move client to next screen", group = "client"}),

    -- bind mod-shift-h: move client to previous screen
    awful.key({ modkey, "Shift"}, "h",
        function ()
            local c = client.focus
            if c then c:move_to_screen((c.screen.index - 2) % screen.count() + 1) end
        end, {description = "move client to prev screen", group = "client"}),

    -- bind mod-ctrl-l: send client to next screen, don't follow
    awful.key({ modkey, ctrlkey }, "l", function (c) send_to_screen(c, 1) end,
        {description = "send client to next screen (stay)", group = "client"}),
    -- bind mod-ctrl-h: send client to previous screen, don't follow
    awful.key({ modkey, ctrlkey }, "h", function (c) send_to_screen(c, -1) end,
        {description = "send client to prev screen (stay)", group = "client"}),
    -- bind mod-shift-right: send client to next screen, don't follow
    awful.key({ modkey, "Shift" }, "Right", function (c) send_to_screen(c, 1) end,
        {description = "send client to next screen (stay)", group = "client"}),
    -- bind mod-shift-left: send client to previous screen, don't follow
    awful.key({ modkey, "Shift" }, "Left", function (c) send_to_screen(c, -1) end,
        {description = "send client to prev screen (stay)", group = "client"}),

    -- awful.key({ modkey,         }, "n",
    --     function (c)
    --         -- The client currently has the input focus, so it cannot be
    --         -- minimized, since minimized clients can't have the focus.
    --         c.minimized = true
    --     end ,
    -- {description = "minimize", group = "client"}),

    -- bind mod-shift-ctrl-m: toggle maximize
     awful.key({ modkey, "Shift", ctrlkey           }, "m",
         function (c)
             c.maximized = not c.maximized
             -- so the lone firefox rule leaves a manual maximize alone
             awful.client.property.set(c, "manual_maximized", c.maximized)
             c:raise()
         end ,
     {description = "maximize", group = "client"})
)

-- Toggleable Tag Switching
local last_tag = {}

local function toggle_tag(tag)
  local num_screens = screen:count()
  local current_screen = awful.screen.focused()

  if current_screen.selected_tag == tag then
    if num_screens == 1 and last_tag[current_screen] then
      last_tag[current_screen]:view_only()
    end
  else
    last_tag[current_screen] = current_screen.selected_tag
    tag:view_only()
  end
end

local binary_mask = 341

local function is_odd_with_mask(tag_index)
    return (binary_mask & (1 << (tag_index - 1))) ~= 0
end

local EVEN_TAG_MASK = 170

local function is_odd(index)
  --return index % 2 == 1
  return (EVEN_TAG_MASK & (1 << (index - 1))) == 0
end

local function switch_to_tag(tag_index)
  local num_screens = screen:count()
  if not tag_index or tag_index < 1 then return end

  if num_screens == 2 then
    -- Determine monitor based on binary mask and tag index
    for s in screen do
      --if is_odd(tag_index) and s.index == 1 then
      --  awful.screen.focus(s)
      --  local tag = s.tags[tag_index]
      --  if tag then
      --    tag:view_only()
      --  end
      --elseif not is_odd(tag_index) and s.index == 2 then
      --  awful.screen.focus(s)
      --  local tag = s.tags[tag_index]
      --  if tag then
      --    tag:view_only()
      --  end
      --end

      if (is_odd_with_mask(tag_index) and s.index == 1) or
        (not is_odd_with_mask(tag_index) and s.index == 2) then
      --if (is_odd(tag_index) and s.index == 1) or
      --  (not is_odd(tag_index) and s.index == 2) then
        awful.screen.focus(s)
        local tag = s.tags[tag_index]
        if tag then
          tag:view_only()
        end
        return
      end
    end
  elseif num_screens > 2 then
    local target_screen_index = ((tag_index - 1) % num_screens) + 1 -- Determine target screen cyclically
    local target_screen = screen[target_screen_index]

    awful.screen.focus(target_screen)
    local tag = target_screen.tags[((tag_index - 1) % #target_screen.tags) + 1]
    if tag then
      tag:view_only()
    end
  else
    local current_screen = awful.screen.focused()
    local tag = current_screen.tags[tag_index]
    if tag then
      --tag:view_only()
      --awful.tag.viewtoggle(tag)
      toggle_tag(tag)
    end
  end
end

local function switch_to_tag_move(tag_index)
  local num_screens = screen:count()
  if not client.focus then return end

  if num_screens == 2 then
    local primary_screen = screen[1]
    local secondary_screen = screen[2]
    local current_screen = awful.screen.focused()
    local client_is_odd = is_odd_with_mask(tag_index)
    local focused_client = client.focus

    if not focused_client then return end

    if current_screen == primary_screen and not client_is_odd then
      -- Currently on primary screen, but tag is even -> Switch to secondary screen
      awful.screen.focus(secondary_screen)
      focused_client:move_to_screen(secondary_screen)
      local target_tag = secondary_screen.tags[tag_index]
      if target_tag then
        focused_client:move_to_tag(target_tag)
        target_tag:view_only()
      end
      client.focus = focused_client
      focused_client:raise()

    elseif current_screen == secondary_screen and client_is_odd then
      -- Currently on secondary screen, but tag is odd -> Switch to primary screen
      awful.screen.focus(primary_screen)
      focused_client:move_to_screen(primary_screen)
      local target_tag = primary_screen.tags[tag_index]
      if target_tag then
        focused_client:move_to_tag(target_tag)
        target_tag:view_only()
      end
      client.focus = focused_client
      focused_client:raise()

    else
      local target_tag = current_screen.tags[tag_index]
      focused_client:move_to_tag(target_tag)
      target_tag:view_only()
    end

  elseif num_screens > 2 then
    -- Determine target screen cyclically
    local target_screen_index = ((tag_index - 1) % num_screens) + 1
    local target_screen = screen[target_screen_index]

    awful.screen.focus(target_screen)
    local tag = target_screen.tags[((tag_index - 1) % #target_screen.tags) + 1]
    if client.focus.screen ~= target_screen then
      client.focus:move_to_screen(target_screen)
    end
    client.focus:move_to_tag(tag)
    tag:view_only()

  else
    local current_screen = awful.screen.focused()
    local tag = current_screen.tags[tag_index]
    client.focus:move_to_tag(tag)
    toggle_tag(tag)
  end
end

local function switch_to_tag_stay(tag_index)
  local num_screens = screen:count()
  if not client.focus then return end

  if num_screens == 2 then
    local primary_screen = screen[1]
    local secondary_screen = screen[2]
    local current_screen = awful.screen.focused()
    local current_tag = awful.screen.focused().selected_tag
    local client_is_odd = is_odd_with_mask(tag_index)
    local focused_client = client.focus

    if not focused_client then return end

    if current_screen == primary_screen and not client_is_odd then
      -- Currently on primary screen, but tag is even -> Switch to secondary screen
      local target_tag = secondary_screen.tags[tag_index]
      focused_client:move_to_tag(target_tag)
      focused_client:move_to_screen(secondary_screen)
      awful.screen.focus(primary_screen)
      current_tag:view_only()

    elseif current_screen == secondary_screen and client_is_odd then
      -- Currently on secondary screen, but tag is odd -> Switch to primary screen
      local target_tag = primary_screen.tags[tag_index]
      focused_client:move_to_tag(target_tag)
      focused_client:move_to_screen(primary_screen)
      awful.screen.focus(secondary_screen)
      current_tag:view_only()

    else
      local target_tag = current_screen.tags[tag_index]
      focused_client:move_to_tag(target_tag)
    end

  elseif num_screens > 2 then
    -- Determine target screen cyclically
    local target_screen_index = ((tag_index - 1) % num_screens) + 1
    local target_screen = screen[target_screen_index]

    local tag = target_screen.tags[((tag_index - 1) % #target_screen.tags) + 1]
    if client.focus.screen ~= target_screen then
      client.focus:move_to_screen(target_screen)
    end
    client.focus:move_to_tag(tag)

  else
    local current_screen = awful.screen.focused()
    local tag = current_screen.tags[tag_index]
    client.focus:move_to_tag(tag)
  end
end

-- Bind all key numbers to tags
for i = 1, 9 do
  globalkeys = mytable.join(globalkeys,
    -- View tag only.
    -- bind mod-[1-9]: view tag on appropriate monitor
    awful.key({ modkey }, "#" .. i + 9,
      function ()
        switch_to_tag(i)
      end,
      {description = "view tag #"..i.." on appropriate monitor", group = "tag"}),

    -- Move client to tag and view it.
    -- bind mod-shift-[1-9]: move client to tag and view it
    awful.key({ modkey, "Shift" }, "#" .. i + 9,
      function ()
        --if client.focus then
        --  local tag = client.focus.screen.tags[i]
        --  if tag then
        --    client.focus:move_to_tag(tag)
        --    toggle_tag(tag)
        --  end
        --end
        switch_to_tag_move(i)
      end,
      {description = "move focused client to tag #"..i, group = "tag"}),

    -- Move client to tag.
    -- bind mod-ctrl-[1-9]: move client to tag (stay on current)
    awful.key({ modkey, "Control" }, "#" .. i + 9,
      function ()
        --if client.focus then
        --  local tag = client.focus.screen.tags[i]
        --  if tag then
        --    client.focus:move_to_tag(tag)
        --  end
        --end
        switch_to_tag_stay(i)
      end,
      {description = "move focused client to tag #"..i.." (stay)", group = "tag"}),

    -- Show/hide tag alongside the current one (dwm toggleview).
    -- bind mod-ctrl-shift-[1-9]: toggle view of tag
    awful.key({ modkey, "Control", "Shift" }, "#" .. i + 9,
      function ()
        -- Toggle the tag on the screen that owns it, like switch_to_tag
        local num_screens = screen:count()
        local s = awful.screen.focused()
        if num_screens == 2 then
          s = screen[is_odd_with_mask(i) and 1 or 2]
        elseif num_screens > 2 then
          s = screen[((i - 1) % num_screens) + 1]
        end
        local tag = s.tags[i]
        if not tag then return end
        -- Like dwm, never leave the screen with no tag selected
        if tag.selected and #s.selected_tags == 1 then return end
        awful.tag.viewtoggle(tag)
      end,
      {description = "toggle view of tag #" .. i, group = "tag"})
  )
end

globalkeys = mytable.join(globalkeys,
  -- bind mod-0: view all tags on the focused screen
  awful.key({ modkey }, "#19", function ()
      local s = awful.screen.focused()
      awful.tag.viewmore(s.tags, s)
    end,
    {description = "view all tags", group = "tag"}),

  -- bind mod-shift-0: put focused client on all tags
  awful.key({ modkey, "Shift" }, "#19", function ()
      local c = client.focus
      if c then c:tags(c.screen.tags) end
    end,
    {description = "put focused client on all tags", group = "tag"}),

  -- Move the focused client one tag over and stay (dwm shifttag); through
  -- switch_to_tag_stay, so the odd/even split sends it to the right screen
  -- bind mod-shift-y: move focused client to next tag
  awful.key({ modkey, "Shift" }, "y", function ()
      local t = awful.screen.focused().selected_tag
      if t then switch_to_tag_stay(t.index % 9 + 1) end
    end,
    {description = "move focused client to next tag (stay)", group = "tag"}),

  -- bind mod-shift-o: move focused client to previous tag
  awful.key({ modkey, "Shift" }, "o", function ()
      local t = awful.screen.focused().selected_tag
      if t then switch_to_tag_stay((t.index - 2) % 9 + 1) end
    end,
    {description = "move focused client to previous tag (stay)", group = "tag"})
)

clientbuttons = mytable.join(
    -- bind button1: activate client (focus)
    awful.button({ }, 1, function (c)
        c:emit_signal("request::activate", "mouse_click", {raise = true})
    end),
    -- bind mod-button1: move client (drag)
    awful.button({ modkey }, 1, function (c)
        c:emit_signal("request::activate", "mouse_click", {raise = true})
        awful.mouse.client.move(c)
    end),
    -- bind mod-button3: resize client (drag)
    awful.button({ modkey }, 3, function (c)
        c:emit_signal("request::activate", "mouse_click", {raise = true})
        awful.mouse.client.resize(c)
    end),
    -- Gaps with the mouse, like dwm
    -- bind mod-button2: default gaps (like mod-x)
    awful.button({ modkey }, 2, function (c)
        local t = c.screen.selected_tag
        if t then
            t.gap = beautiful.useless_gap
            awful.layout.arrange(c.screen)
        end
    end),
    -- bind mod-button4: increment gaps by 1 (scroll up)
    awful.button({ modkey }, 4, function (c) lain.util.useless_gaps_resize(1, c.screen) end),
    -- bind mod-button5: decrement gaps by 1 (scroll down)
    awful.button({ modkey }, 5, function (c) lain.util.useless_gaps_resize(-1, c.screen) end)
)

-- Set keys
root.keys(globalkeys)

-- }}}

-- {{{ Rules

-- Rules to apply to new clients (through the "manage" signal).
awful.rules.rules = {
    {
        rule_any = { class = { "firefox", "firefox-esr" } },
        properties = {
            --maximized = false, -- Ensure Firefox is not always maximized
            floating = false,  -- Ensure it respects tiled layouts
            tag = "2",
        },
    },
    {
        rule = { class = "thunar" },
        properties = {
            maximized = false,
            floating = false,
        },
    },

    -- All clients will match this rule.
    { rule = { },
      properties = { border_width = beautiful.border_width,
                     border_color = beautiful.border_normal,
                     callback = awful.client.setslave,
                     focus = awful.client.focus.filter,
                     raise = true,
                     keys = clientkeys,
                     buttons = clientbuttons,
                     screen = awful.screen.preferred,
                     placement = awful.placement.no_overlap+awful.placement.no_offscreen,
                     size_hints_honor = false
     }
    },

    -- Floating clients.
  --{
  --  rule_any = {
  --    instance = {
  --      "DTA", -- Firefox addon DownThemAll.
  --      "copyq", -- Includes session name in class.
  --      "pinentry",
  --    },
  --    class = {
  --      "Arandr",
  --      "Blueman-manager",
  --      "Gpick",
  --      "Kruler",
  --      "MessageWin", -- kalarm.
  --      "Sxiv",
  --      "Tor Browser", -- Needs a fixed window size to avoid fingerprinting by screen size.
  --      "Wpa_gui",
  --      "veromix",
  --      "xtightvncviewer"},
  --
  --    -- Note that the name property shown in xprop might be set slightly after creation of the client
  --    -- and the name shown there might not match defined rules here.
  --    name = {
  --      "Event Tester",  -- xev.
  --    },
  --    role = {
  --      "AlarmWindow",  -- Thunderbird's calendar.
  --      "ConfigManager",  -- Thunderbird's about:config.
  --      "pop-up",       -- e.g. Google Chrome's (detached) Developer Tools.
  --    }
  --  }, properties = { floating = true }},

    -- Add titlebars to normal clients and dialogs
    { rule_any = {type = { "normal", "dialog" }
      }, properties = { titlebars_enabled = false }
    },

    -- Set Firefox to always map on the tag named "2" on screen 1.
    -- { rule = { class = "Firefox" },
    --   properties = { screen = 1, tag = "2" } },
}

-- }}}

-- {{{ Signals

-- Signal function to execute when a new client appears.
client.connect_signal("manage", function (c)
    -- Set the windows at the slave,
    -- i.e. put it at the end of others instead of setting it master.
    -- if not awesome.startup then awful.client.setslave(c) end

    if awesome.startup
      and not c.size_hints.user_position
      and not c.size_hints.program_position then
        -- Prevent clients from being unreachable after screen count changes.
        awful.placement.no_offscreen(c)
    end
end)

-- Add a titlebar if titlebars_enabled is set to true in the rules.
client.connect_signal("request::titlebars", function(c)
    -- Custom
    if beautiful.titlebar_fun then
        beautiful.titlebar_fun(c)
        return
    end

    -- Default
    -- buttons for the titlebar
    local buttons = mytable.join(
        awful.button({ }, 1, function()
            c:emit_signal("request::activate", "titlebar", {raise = true})
            awful.mouse.client.move(c)
        end),
        awful.button({ }, 3, function()
            c:emit_signal("request::activate", "titlebar", {raise = true})
            awful.mouse.client.resize(c)
        end)
    )

    awful.titlebar(c, { size = 16 }) : setup {
        { -- Left
            awful.titlebar.widget.iconwidget(c),
            buttons = buttons,
            layout  = wibox.layout.fixed.horizontal
        },
        { -- Middle
            { -- Title
                align  = "center",
                widget = awful.titlebar.widget.titlewidget(c)
            },
            buttons = buttons,
            layout  = wibox.layout.flex.horizontal
        },
        { -- Right
            awful.titlebar.widget.floatingbutton (c),
            awful.titlebar.widget.maximizedbutton(c),
            awful.titlebar.widget.stickybutton   (c),
            awful.titlebar.widget.ontopbutton    (c),
            awful.titlebar.widget.closebutton    (c),
            layout = wibox.layout.fixed.horizontal()
        },
        layout = wibox.layout.align.horizontal
    }
end)

-- Enable sloppy focus, so that focus follows mouse.
--client.connect_signal("mouse::enter", function(c)
--    c:emit_signal("request::activate", "mouse_enter", {raise = vi_focus})
--end)

client.connect_signal("focus", function(c) c.border_color = beautiful.border_focus end)
client.connect_signal("unfocus", function(c) c.border_color = beautiful.border_normal end)

-- switch to parent after closing child window
local function backham()
    local s = awful.screen.focused()
    local c = awful.client.focus.history.get(s, 0)
    if c then
        client.focus = c
        c:raise()
    end
end

-- attach to minimized state
client.connect_signal("property::minimized", backham)
-- attach to closed state
client.connect_signal("unmanage", backham)
-- ensure there is always a selected client during tag switching or logins
tag.connect_signal("property::selected", backham)

-- }}}

-- Multiple monitor taglist setup
-- See: {code_root_dir}/Code2/Lua/my_lua/testing/awsm_tag_testing.lua

local function setup_tags_for_monitors()
  local num_screens = screen.count()

  for s in screen do
    s.tags = {}

    if num_screens == 2 then
      for i = 1, 9 do
        if s.index == 1 and is_odd_with_mask(i) then
          awful.tag.add(i, { screen = s, layout = awful.layout.suit.spiral })
        elseif s.index == 2 and not is_odd_with_mask(i) then
          awful.tag.add(i, { screen = s, layout = awful.layout.suit.spiral })
        end
      end
    else
      -- Cyclical tag distribution for 3 or more monitors
      for i = 1, 9 do
        -- Assign tag `i` to the monitor `((i - 1) % num_screens) + 1`
        local target_screen = ((i - 1) % num_screens) + 1
        if s.index == target_screen then
          awful.tag.add(i, {
            screen = s,
            layout = awful.layout.suit.spiral,
          })
        end
      end
    end
  end
end

local function move_clients_cyclically()
  local screens = screen:count()
  if screens < 3 then return end

  -- Move clients cyclically across all monitors based on tag index
  for _, c in ipairs(client.get()) do
    local tags = c:tags()
    for _, tag in ipairs(tags) do
      local tag_index = tonumber(tag.name)
      if tag_index then
        local target_screen_index = ((tag_index - 1) % screens) + 1
        local target_screen = screen[target_screen_index]

        if target_screen and c.screen ~= target_screen then
          c:move_to_screen(target_screen)
        end
        break
      end
    end
  end
end

local function move_even_tag_clients()
  local screens = screen:count()
  if screens ~= 2 then return end

  local primary_screen = screen[1]
  local secondary_screen = screen[2]
  local current_tag = awful.screen.focused().selected_tag
  local current_tag_index = current_tag and tonumber(current_tag.name)

  for _, c in ipairs(client.get()) do
    local tags = c:tags()
    for _, tag in ipairs(tags) do
      local tag_index = tonumber(tag.name)
      if tag_index and (EVEN_TAG_MASK & (1 << (tag_index - 1))) ~= 0 then
        c:move_to_screen(secondary_screen)
        local new_tag = secondary_screen.tags[tag_index]
        c:move_to_tag(new_tag)
        break
      end
    end
  end

  switch_to_tag(1)
  switch_to_tag(2)
  switch_to_tag(current_tag_index)
end

local function handle_monitor_remove()
  local screens = screen:count()
  if screens ~= 1 then return end
  local primary_screen = screen[1]
  -- This will restore focus to selected tag on first monitor...
  local current_tag = awful.screen.focused().selected_tag
  local current_tag_index = current_tag and tonumber(current_tag.name)

  for _, c in ipairs(client.get()) do
    local tags = c:tags()
    for _, tag in ipairs(tags) do
      local tag_index = tonumber(tag.name)
      if tag_index then
        local new_tag = primary_screen.tags[tag_index]
        if new_tag then
          c:move_to_screen(primary_screen)
          c:move_to_tag(new_tag)
        end
      end
    end
  end

  switch_to_tag(current_tag_index)
end

--awful.screen.connect_for_each_screen(function(s)
--  if screen:count() == 2 then
--    move_even_tag_clients()
--  end
--end)

screen.connect_signal("added", function()
  --setup_tags_for_monitors()
  move_even_tag_clients()
  move_clients_cyclically()
end)

--screen.connect_signal("removed", function()
--  setup_tags_for_monitors()
--end)

tag.connect_signal("request::screen", function(t)
  handle_monitor_remove()
end)

--setup_tags_for_monitors()


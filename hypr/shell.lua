-- Islet's integration for Hyprland (Lua config).
-- Loaded from ~/.config/hypr/hyprland.lua with (scripts/install adds it):
--   dofile("<where you cloned islet>/hypr/shell.lua")

-- This repository, wherever it is: the folder above this file's
local shellDir = debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)/hypr/[^/]*$")
-- scripts/start turns off transparent huge pages for the shell (~40% less memory), then runs qs
local launch = shellDir .. "/scripts/start"

-- The colour theme's Hyprland colours (written by scripts/theme, the Settings app), for
-- ~/.config/hypr/hyprland.lua: ISLET_COLORS.border is the focused window's border.
local okColors, colors = pcall(dofile, os.getenv("HOME") .. "/.config/hypr/islet-colors.lua")
ISLET_COLORS = okColors and type(colors) == "table" and colors or {}

-- The screen's scale, when set in Settings (Display & Power): written by scripts/power,
-- read after hyprland.lua's own monitor rule so it wins.
pcall(dofile, os.getenv("HOME") .. "/.config/hypr/islet-display.lua")
-- Battery saver (Settings, Display & Power): blur and shadows off while unplugged. Written by
-- scripts/power saver, gone when plugged in.
pcall(dofile, os.getenv("HOME") .. "/.config/hypr/islet-saver.lua")

-- Keyboard, touchpad and pointer, when set in Settings (Keyboard & Touchpad): written by
-- scripts/input. Read once the whole config has loaded, so it comes after hyprland.lua's input.
local function inputSettings() pcall(dofile, os.getenv("HOME") .. "/.config/hypr/islet-input.lua") end
hl.on("config.reloaded", inputSettings)
hl.on("hyprland.start", inputSettings)

-- Start once per session (not on every config reload).
hl.on("hyprland.start", function()
	hl.exec_cmd(launch)
	-- Record clipboard history (text and images) for the launcher's ">" mode.
	hl.exec_cmd("wl-paste --type text --watch cliphist store")
	hl.exec_cmd("wl-paste --type image --watch cliphist store")
	-- Bluetooth starts off each session (BlueZ turns it on at boot); turn it on from the
	-- dashboard or Settings when you need it. A moment in, after BlueZ has powered it up.
	hl.exec_cmd("sh -c 'sleep 3; bluetoothctl power off'")
end)

-- The shell's Settings app: tiled like any other window.
local okRule, errRule = pcall(function()
	hl.window_rule({
		name = "islet-settings",
		match = { class = "^org\\.quickshell$", title = "^Settings$" },
		tile = true,
	})
end)
if not okRule then
	print("islet: settings window rule failed: " .. tostring(errRule))
end
-- The Software app, the same way.
local okStore, errStore = pcall(function()
	hl.window_rule({
		name = "islet-software",
		match = { class = "^org\\.quickshell$", title = "^Software$" },
		tile = true,
	})
end)
if not okStore then
	print("islet: software window rule failed: " .. tostring(errStore))
end
-- Settings' wallpaper folder dialog (scripts/pick-folder, from the portal): floating, over
-- Settings, and big enough to see the folders.
local okPick, errPick = pcall(function()
	hl.window_rule({
		name = "islet-pick-folder",
		match = { class = "^xdg-desktop-portal-(gtk|gnome)$", title = "^Wallpaper folder$" },
		float = true,
		size = "monitor_w*0.7 monitor_h*0.8",
		center = true,
	})
end)
if not okPick then
	print("islet: folder dialog window rule failed: " .. tostring(errPick))
end

-- Screenshots (handled by the shell: saved to ~/Pictures/Screenshots and copied).
local shot = "qs ipc -p " .. shellDir .. " call screenshot "
hl.bind("Print", hl.dsp.exec_cmd(shot .. "region"))
hl.bind("SUPER + SHIFT + P", hl.dsp.exec_cmd(shot .. "region"))  -- SUPER+SHIFT+S is your scratchpad bind
hl.bind("SHIFT + Print", hl.dsp.exec_cmd(shot .. "screen"))
hl.bind("ALT + Print", hl.dsp.exec_cmd(shot .. "window"))

-- Screen recording (press again to stop). Saved to ~/Videos/Recordings.
local rec = "qs ipc -p " .. shellDir .. " call recorder "
hl.bind("SUPER + SHIFT + R", hl.dsp.exec_cmd(rec .. "region"))
hl.bind("SUPER + CTRL + R", hl.dsp.exec_cmd(rec .. "screen"))

-- Launcher in the island.
hl.bind("SUPER + space", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call launcher toggle"))
hl.bind("SUPER + SHIFT + V", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call launcher clipboard"))
-- Island dashboard from the keyboard: h/j/k/l to move, Enter to press, Esc to close.
hl.bind("SUPER + D", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call island dashboard"))
hl.bind("SUPER + C", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call mirror toggle"))
-- Desktop gadgets to the front (like Win+G on Windows 7); again, Esc or a click sends them back.
hl.bind("SUPER + G", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call gadgets toggle"))
hl.bind("SUPER + SHIFT + N", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call launcher notes"))
hl.bind("SUPER + period", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call launcher emoji"))

-- Show the desktop: jump to the first empty workspace (Hyprland has no minimize), and give the
-- icons the keyboard: h/j/k/l to move, Enter to open, Esc to let go.
hl.bind("SUPER + H", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call desktop reveal"))

-- Work schedule in the island (press again to close): j/k day, h/l week, a add, x remove.
hl.bind("SUPER + Y", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call shifts toggle"))

-- Shrink the resting island to a dot, or bring it back.
hl.bind("SUPER + I", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call island dot"))
-- Move the island a step left or right (left, centre, right), or to the top or bottom edge.
hl.bind("SUPER + ALT + Left", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call island move left"))
hl.bind("SUPER + ALT + Up", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call island move up"))
hl.bind("SUPER + ALT + Down", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call island move down"))
hl.bind("SUPER + ALT + Right", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call island move right"))

-- Settings: the colour theme and the wallpaper.
hl.bind("SUPER + comma", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call settings toggle"))

-- Software: find, install and remove apps (the repos and the AUR).
hl.bind("SUPER + A", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call store toggle"))

-- Shortcut cheat sheet.
hl.bind("SUPER + slash", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call shortcuts toggle"))

-- Lock the screen with islet's lock screen (lock/, services/Lock.qml); hyprlock if the shell
-- isn't running. If the shell dies while locked, the screen stays locked: restarting it (or
-- running hyprlock from a TTY) takes the lock back, which this allows.
hl.bind("SUPER + L", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call lock lock || pidof hyprlock || hyprlock"))
hl.config({ misc = { allow_session_lock_restore = true } })

-- Caps Lock: the island says whether it's on now. The bind lets the key do its usual work
-- (non_consuming); Caps Lock turned into Escape or Ctrl in Settings never gets here.
hl.bind("Caps_Lock", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call island caps"), { non_consuming = true, ignore_mods = true, release = true })

-- Notifications from the keyboard (B for bell): the one showing, or the history
hl.bind("SUPER + B", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call island notifications"))

-- Alt+Tab: the island's switcher (services/Switcher.qml) for this workspace's windows, in place
-- of hyprland.lua's plain cycling; SUPER+Tab the same for workspaces. Tab and Shift+Tab move
-- along while Alt (or SUPER) is held; when it comes up, the island goes to the picked one.
-- Hyprland watches the key here (a quick timer while switching), since the island may never
-- see it come up.
hl.unbind("ALT + TAB")
local switching, held, watch = false, nil, nil
local function switcher(cmd, keys)
	hl.exec_cmd("qs ipc -p " .. shellDir .. " call switcher " .. cmd)
	if switching then return end
	switching, held = true, keys
	if watch then watch:set_enabled(true) else
		watch = hl.timer(function()
			if not switching or hl.is_key_down(held[1]) or hl.is_key_down(held[2]) then return end
			switching = false
			watch:set_enabled(false)
			hl.exec_cmd("qs ipc -p " .. shellDir .. " call switcher commit")
		end, { timeout = 20, type = "repeat" })
	end
end
local alt, super = { "Alt_L", "Alt_R" }, { "Super_L", "Super_R" }
hl.bind("ALT + TAB", function() switcher("next", alt) end)
hl.bind("ALT + SHIFT + TAB", function() switcher("prev", alt) end)
hl.bind("SUPER + TAB", function() switcher("wsNext", super) end)
hl.bind("SUPER + SHIFT + TAB", function() switcher("wsPrev", super) end)

-- Tiling layout: step through scrolling (columns side by side on a strip that scrolls to the
-- focused one), dwindle (each window splits the last one's space in two, a spiral) and master.
-- The island says which. Lasts until the config reloads, which brings back hyprland.lua's.
local layouts = { "scrolling", "dwindle", "master" }
hl.bind("SUPER + T", function()
	local now, at = hl.get_config("general.layout"), 0
	for i, l in ipairs(layouts) do if l == now then at = i end end
	local next = layouts[at % #layouts + 1]
	hl.config({ general = { layout = next } })
	hl.exec_cmd("qs ipc -p " .. shellDir .. " call island layout " .. next)
end)
-- Scrolling layout: the focused column narrower or wider (through scrolling.explicit_column_widths),
-- and fit the columns on screen.
hl.bind("SUPER + minus", hl.dsp.layout("colresize -conf"))
hl.bind("SUPER + equal", hl.dsp.layout("colresize +conf"))
hl.bind("SUPER + F", hl.dsp.layout("fit visible"))

-- Restart the shell.
hl.bind("SUPER + SHIFT + B", hl.dsp.exec_cmd("pkill -x qs; " .. launch))

-- Quit Hyprland, but ask first: opens "Log out" in the launcher, Enter confirms.
hl.bind("SUPER + M", hl.dsp.exec_cmd("qs ipc -p " .. shellDir .. " call launcher logout"))

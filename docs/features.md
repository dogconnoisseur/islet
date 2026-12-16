# Islet features

Details for each part of the shell. For an overview, see the [README](../README.md).

Most windows can also be opened over IPC: `qs ipc -p <islet folder> call <target> <action>`.

## Island

- **Split island:** with two things going on, the second shows in a bubble beside the island: a timer as a ring with the minutes left, a recording as a red dot, music as its cover. Claude Code always keeps the main island while it works. Click the bubble, or `call island swap`, to swap them. Turn it off in Settings → Island.
- **Clipboard:** copying briefly shows what you copied (text, an image thumbnail or files). Passwords flagged by a password manager show as "hidden".
- **USB drives and SD cards:** mounted as they're plugged in (udisks, under `/run/media/$USER`); the island pops up with the drive's name and size, click it to open. Eject from the desktop or the launcher, and the island says when it's safe to pull out, or warns if one was pulled out without ejecting (`scripts/drives`, `services/Drives.qml`). Settings → Island turns off the pop-ups or the mounting.
- **Downloads:** while Firefox or Chromium downloads into `~/Downloads`, the bubble shows an arrow and how much has come (click it for the folder). When it's done, "Downloaded" pops up: click it to open the file (`scripts/downloads`).
- **Apps asking for attention:** when a window wants you (a terminal bell, a browser or chat asking for focus), the island says so with the app's icon, the window title and its workspace. Click it to go there. Not for a window on the workspace you're already on.
- **From scripts:** `scripts/island "Backup done" "12 GB" --icon storage --color green` shows a pop-up from anything: a script, cron, a git hook, `make && island Built`. `--away` shows it only when you're not in the terminal it ran from. `scripts/island --help` lists the options, or call `island status '<json>'` directly.
- **Finished commands:** `source <islet folder>/scripts/island-hook.sh` in `~/.bashrc` (or `~/.zshrc`) says when a command that ran 10 seconds or more is done, or failed, unless you're looking at its terminal. Ctrl+C and programs you sit in (Neovim, ssh, htop…) don't report. Set `ISLET_ISLAND_AFTER` and `ISLET_ISLAND_IGNORE` to change those, or turn it off in Settings → Island.
- **Switchers (`ALT+Tab`, `SUPER+Tab`):** Alt+Tab shows a card for each window on this workspace, SUPER+Tab one for each workspace (its number, the window you were last in there, its apps). They keep their places: windows left to right as they sit on screen, workspaces in number order, with the one you're in picked. Hold the key and tap Tab to move to the next one (Shift+Tab back, or h/l; it wraps round at the ends), let go to switch; Enter does too, Esc stays put. A quick tap switches to the next one without the island opening.
- **Notifications from the keyboard (`SUPER+B`):** with one showing, the island holds it open: h/l pick a button (its actions, then Dismiss), Enter presses it, x dismisses, j shows the next one waiting, Esc lets go. With none showing, `SUPER+B` (or Enter on the dashboard's "N notifications") goes through the history the same way (j older, k newer, X clears them all).
- **Keys:** Caps Lock, the mic mute key and switching keyboard layouts answer in a small pill: a badge for the key (A or a, the mic, the layout's code), filled when it's on or muted, and what it's set to now. Pressed again while it shows, it flips in place. Caps Lock and layouts can be turned off in Settings → Island.
- **Position:** left, centre or right, at the top or bottom. `SUPER+ALT+Left/Right` moves it a step, `SUPER+ALT+Up/Down` moves it to the top or bottom, or use `call island move left|right|up|down|center`.

## Launcher (`SUPER+Space`)

- **Notes:** type `;` (or press `SUPER+Shift+N`), then a note and Enter to add it. Notes are listed newest first and filter as you type. Enter copies one, Delete removes it. Saved one per line in `~/.local/share/islet/notes.txt`.
- **Work shifts:** `shift fri 2-10:30, sat 6-2:30` adds shifts, and `shift` lists or removes them.
  - The week view ("Schedule" in the launcher, click the shift in the dashboard, or `call shifts open`): `j/k` day, `h/l` week, `a` add, `x` twice to remove, `m` month.
  - The month calendar marks the days you work. Click the dashboard's date, type "calendar", or `call shifts calendar`. Keys: `h/l` day, `j/k` week, Enter opens that week.
  - The island reminds you an hour and 15 minutes before a shift. Saved in `~/.local/share/islet/shifts.json`.
- **Updates:** "updates" upgrades the system in a terminal.

## Dashboard (`SUPER+D`)

- **GitHub:** a row appears when pull requests are waiting for your review or you have unread notifications. Click it to open them. Refreshed every 10 minutes by `scripts/github.py` through `gh`.
- **Bluetooth:** the tile (or "bluetooth" in the launcher) opens a picker in the island. Enter connects, disconnects or pairs, `x` twice forgets, `b` toggles Bluetooth. It starts off each session. Needs `bluez` and `systemctl enable --now bluetooth`. Devices that ask for a PIN still need `bluetoothctl`.
- **Sound:** the tile (or "sound") picks the default speaker, headphones or microphone. Enter selects, `m` mutes.
- **Tray:** background apps (Discord, Steam…) show their icons in a row. Click to open, right-click or Enter for the menu, which opens in the island (`j/k`, Enter, `l` into a submenu, `h` back).

## Desktop and gadgets (`SUPER+G`)

- **Desktop:** icons for files, folders and app shortcuts in `~/Desktop`. Drag, drag-select, open, rename, trash, and right-click for a menu. A plugged-in USB drive or SD card shows beside the Recycle Bin: open it, drop files on it to copy them there, or right-click → Eject.
- **Gadgets** show only on an empty workspace: they fade in after you switch and hide when a window opens. `SUPER+G` brings them in front of dimmed windows anywhere, and Esc or a click outside sends them back.
  - *GitHub contributions:* the last 20 weeks and this year's total. Click for your profile.
  - *Projects:* git repos under `~/Documents` with changes to commit, commits to push or branches never pushed. Click one for a terminal there. Local only (`scripts/projects`), every 5 minutes and on `SUPER+G`.
  - *Daylight:* today's arc from sunrise to sunset and the light left.
  - *What to wear:* based on how cold it will feel over the next 9 hours, plus what to bring (umbrella, boots, sunglasses, a layer for later). Weather from wttr.in.
- **Gallery:** right-click the desktop → Gadgets…, or "gadgets" in the launcher. Click (or `h/l` and Enter) to add or remove a gadget, `r` resets positions. Hover a gadget for × to close it, and "Show gadgets" in the launcher brings them back. Positions are saved in `~/.local/share/islet/gadgets.json`.
- **Refresh:** GitHub every 10 minutes, weather every 30, the sun's position every 5.

## Settings (`SUPER+,`)

Also in the launcher's apps and other launchers (`~/.local/share/applications/islet-settings.desktop`), or `call settings open`. Press `/` to search every setting, `1`–`9` and `0` to switch pages, and `h` from a page's left edge to reach the page list.

| Page | What it does |
|---|---|
| Profile | Your display name (`profile.json`) and picture from `~/Pictures`: picking one opens a crop pop-up (drag or `h/j/k/l` to move, scroll or `+`/`-` to zoom, Enter to use), saved to `~/.face` (`scripts/face`). The terminal logo: fastfetch's (Christmas tree, your distribution's, its small one, or none), or a picture or text file of yours (`c` for the file dialog, or drop one on the live preview; a picture is made ASCII art in the accent), via `scripts/theme logo` / `logofile` |
| Appearance | Colour theme for the shell and apps, wallpaper from `~/Pictures/Wallpapers`, or another folder ("Change folder…" or `c` opens the desktop's folder dialog: Nautilus with `xdg-desktop-portal-gnome`), and the cursor (each installed theme as a card with its arrow, hand, text beam and busy cursors, drawn by `scripts/cursors`; and its size) |
| Island | Position, rest as a dot, hover delay, which pop-ups show and for how long (`island.json`) |
| Wi-Fi & Bluetooth | Turn them on or off, connect to networks and devices, forget them, enter passwords |
| Keyboard & Touchpad | Layouts, Caps Lock, key repeat, tap to click, natural scrolling, palm rejection, pointer speed, TrackPoint (`scripts/input` writes `~/.config/hypr/islet-input.lua`) |
| Date & Time | 12 or 24-hour clock, time zone, time sync |
| Storage | Disk usage, and cleanup of the package cache, orphans, trash, logs, thumbnails and clipboard (`scripts/storage`) |
| Sound | Volume, output and input devices, per-app volume |
| Apps | Default apps (`xdg-mime`), and every installed app with its package and size: open, hide or uninstall it |
| Languages | Installed languages, tools and AI assistants, with version and path (`scripts/langs`) |
| Code & terminal | Neovim's code colours, apart from the theme (Match accent, Islet, AstroDark, Catppuccin Mocha, Tokyo Night, Gruvbox, Kanagawa Dragon), and the terminal's font and size (any monospace font installed, each shown in itself; Nerd Fonts marked, as they have the icons): Alacritty's, so Neovim's too, in `~/.config/alacritty/islet-font.toml`. A preview of code shows them all |
| Display & Power | Brightness, scale, night light (`hyprsunset`), battery, power mode, and idle dim, screen off, lock and suspend timings (`scripts/power` writes `hypridle.conf` and `islet-display.lua`) |
| Shortcuts | Every key binding from `config/Shortcuts.qml` |
| About | Islet version and system info from fastfetch (`call settings about`) |

Settings files without a path above are in `~/.local/share/islet/`.

### Themes

Themes are `themes/*.json`. `themes/templates/` holds each app's colour config, which `scripts/theme` fills in and writes out, so edit the template, not the generated file. Running Neovim instances recolour straight away, and Yazi recolours on its next start. Originals from before the first switch are in `~/.local/share/islet/theme-backup/`.

## Software (`SUPER+A`)

An app store for pacman and the AUR. Also "Software" in the launcher, or `call store open` (`call store search <words>` opens it with a search). The icon is your icon theme's `system-software-install`.

- **Packages:** every package in the repos in one scrolling list, with the search under it, as in fzf: type to narrow the list (it shows how many match, `8/15618`), arrows or `Ctrl+j/k` move while you type, Enter opens the picked one. As you type, the AUR's matches join the list. "Hide installed" above the list (or `Ctrl+H`) leaves out what you have; it's remembered. **Installed** and **Updates** filter the same way; Updates also has "Update everything" (yay or pacman in a terminal) and "Check again" (`r`), which fetches fresh package lists.
- **Ranking:** an exact name first, then names starting with what you typed, names containing it, the rest; the repos' apps before their other packages, the AUR after.
- **The page list** on the left: `h` from the list goes into it, `j/k` pick a page, `l`, Enter or Esc go back. Or Tab, or `1`–`3`.
- **Details** (Enter or a click): version, sizes, licence, who packages it, what it needs (click one to see it), and for the AUR, votes and maintainer.
- **Installing from the repos** runs `pkexec pacman`: the island asks for your password, and the bubble beside it shows the install while it runs, so you can close the window. When it's done (or fails) the island says so.
- **The AUR** installs with yay in a terminal, where you can read the build script first.
- Keys: `j/k` move, Enter details, `h` back (from the list: the page list), `i` install, `x` twice remove, `o` open, `w` website, `/` search, Tab or `1`–`3` pages, `u` update everything.
- **App names, icons and screenshots** come from Arch's app catalog: install `archlinux-appstream-data` (there's a button for it in the window). Its icons are JPEG XL, converted with `djxl` into `~/.cache/islet/store-icons`.

## Lock screen (`SUPER+L`)

Also opens from "Lock" in the launcher, `call lock lock`, and hypridle (after idle time and before sleep). It shows your blurred wallpaper, the time, your picture and name, battery and Wi-Fi. The password is checked by PAM (`/etc/pam.d/hyprlock`): Enter unlocks, Esc clears. Every password the shell asks for (polkit, Wi-Fi, here) is typed the same way: dots that pop in, breathe while it's checked, and a shake when it's wrong.

There is no unlock over IPC. The lock survives the shell's hot reloads (`services/Lock.qml`). When the shell isn't running, hyprlock locks instead.

**If the shell crashes while locked**, the screen stays locked:

1. Switch to a TTY (`Ctrl+Alt+F3`) and log in.
2. Run `hyprctl --instance 0 dispatch 'hl.dsp.exec_cmd("hyprlock")'`.
3. Switch back (`Ctrl+Alt+F1` or `F2`) and unlock with hyprlock.
4. Press `SUPER+Shift+B` to restart the shell. This also brings back your windows, which were hidden while locked.

## Other

- **Terminal:** folders open in `$TERMINAL`, or the first of Alacritty, kitty, foot, Ghostty, WezTerm, Konsole, GNOME Terminal and xterm that's installed.
- **Updates:** checked a minute after login, then hourly (`checkupdates`, plus the AUR with yay). Settings → Apps shows the count, with Update and Check again.
- **Neovim diagnostics on the island:** add the lazy.nvim spec that `scripts/install` prints.
- **Memory:** `scripts/start` runs `qs -p <islet folder>` with transparent huge pages off, so it uses less memory.

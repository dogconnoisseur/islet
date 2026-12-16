# Islet

A [Quickshell](https://quickshell.org) shell for Hyprland, built around an Apple-style Dynamic Island at the top of the screen.

![The island](docs/screenshots/island.webp)

## Features

**The island** shows one thing at a time, by priority:

1. Password prompts (Islet is the polkit agent)
2. Volume and brightness sliders
3. Notifications (Islet is the notification daemon; hover for actions, click to pin)
4. Status events: charger, low battery, network, workspace switch
5. Now playing, with album art
6. At rest: a small pill. Hover it for the time, date and notifications

When two things are going on at once (music, a timer, a recording, Claude Code), the second goes in a small bubble beside the island. Click the bubble to swap them.

**Around the island:**

| Key | What |
|---|---|
| `SUPER+Space` | Launcher: apps, calculator, clipboard `>`, emoji `:`, windows `/`, notes `;`, timers, shifts |
| `SUPER+D` | Dashboard: Wi-Fi, Bluetooth, sound, media, Claude usage, next shift, GitHub reviews, calendar |
| `SUPER+G` | Desktop gadgets: GitHub contributions, unpushed projects, what to wear, daylight |
| `SUPER+L` | Lock screen |
| `SUPER+,` | Settings |
| `SUPER+A` | Software: find, install and remove apps from the repos and the AUR |
| `SUPER+/` | Cheat sheet of every shortcut |

The desktop also has `~/Desktop` icons you can drag, rename and trash, and plugged-in USB drives and SD cards to open or eject.

See [docs/features.md](docs/features.md) for the details of each feature.

## Screenshots

| | |
|---|---|
| ![Dashboard](docs/screenshots/dashboard.webp) Dashboard | ![Launcher](docs/screenshots/launcher.webp) Launcher |
| ![Settings](docs/screenshots/settings.webp) Settings | ![Calendar](docs/screenshots/calendar.webp) Calendar with shifts |
| ![Gadgets](docs/screenshots/gadgets.webp) Desktop gadgets | ![Gadget gallery](docs/screenshots/gallery.webp) Gadget gallery |
| ![About](docs/screenshots/about.webp) Settings: About | |

![Cheat sheet](docs/screenshots/cheatsheet.webp)

## Install

Requires **Arch Linux**, **Hyprland** with a Lua config (`~/.config/hypr/hyprland.lua`), and **Quickshell**.

```sh
git clone https://github.com/dogconnoisseur/islet.git
cd islet
scripts/install    # checks dependencies, then adds islet to hyprland.lua (asks first, keeps a backup)
scripts/start      # or log out and back in
```

`scripts/install` installs nothing itself. It prints one `sudo pacman -S` line for whatever is missing (`--check` only reports). A missing tool turns off only the feature that uses it.

**Notes**

- Stop swaync, dunst or mako: Islet replaces them as the notification daemon.
- Islet's key bindings live in `hypr/shell.lua`. If one of your own binds uses the same keys, remove yours.
- GitHub features need `gh auth login`.
- Claude Code on the island: merge the output of `scripts/install --claude` into `~/.claude/settings.json`.
- Changing the theme in Settings also recolours Alacritty, Neovim, Zellij, Starship, eza, Yazi and fastfetch. Islet only overwrites configs it wrote itself, and backs up the originals to `~/.local/share/islet/theme-backup/`.
- The shell reloads as you save its files. `SUPER+Shift+B` restarts it.

## Layout

| Folder | Contents |
|---|---|
| `shell.qml` | Entry point, one island per screen |
| `island/` | The island window and its views |
| `services/` | Data singletons (audio, media, network, battery…) and `IslandState`, which picks what the island shows |
| `config/` | `Theme`, `Config` and `Shortcuts` |
| `desktop/`, `gadgets/` | Desktop icons and gadgets |
| `lock/`, `cheatsheet/`, `settings/` | The other windows |
| `components/` | Shared widgets |
| `themes/` | Colour themes and the per-app templates `scripts/theme` fills in |
| `scripts/` | Install, start, theme, power and data helpers |

User data (notes, shifts, settings) is kept in `~/.local/share/islet/`, not in this repo.

## Try it

```sh
wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+
brightnessctl set 10%-
notify-send -A ok=OK "Hello" "This is the island"
notify-send -u critical "Critical" "Stays until dismissed"
playerctl play-pause
```

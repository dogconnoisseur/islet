//@ pragma UseQApplication
//@ pragma IconTheme Reversal
// Entry point. Run with:  scripts/start  (or qs -p <this folder>)
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.lock
import qs.island
import qs.desktop
import qs.gadgets
import qs.cheatsheet
import qs.settings
import qs.store
import qs.config

ShellRoot {
    // One island window per monitor.
    Variants {
        model: Quickshell.screens
        IslandWindow {}
    }

    // Click-and-drag selection box on the empty desktop.
    Variants {
        model: Quickshell.screens
        DesktopWindow {}
    }

    // Desktop gadgets (GitHub contributions, what to wear) under your windows; SUPER+G brings them
    // to the front. After the desktop, so they sit above its icons.
    GadgetsWindow {}

    // Shortcut cheat sheet (SUPER + /).
    CheatSheet {}

    // Settings: theme and wallpaper (SUPER+comma, or "settings" in the launcher).
    SettingsWindow {}

    // Software: find, install and remove apps from the repos and the AUR (SUPER+A).
    StoreWindow {}

    // The lock screen (SUPER+L, the launcher's Lock, idle and sleep through hypridle): the
    // compositor's session lock, with LockContent on every screen. Lock.locked survives reloads.
    WlSessionLock {
        locked: Lock.locked
        WlSessionLockSurface {
            color: Theme.island
            LockContent { anchors.fill: parent }
        }
    }
}

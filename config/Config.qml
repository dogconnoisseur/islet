pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Behaviour knobs. The island's are set in Settings (the Island page) and kept in
// ~/.local/share/islet/island.json; display and power ones (the Display & Power page) in
// ~/.local/share/islet/system.json, which services/Power.qml applies; the rest are fixed here.
Singleton {
    id: root

    // ---- set in Settings: the island ----
    property alias dotted: island.dotted                // the resting island as a dot (SUPER+I)
    property alias position: island.position            // "left", "center" or "right" (SUPER+ALT+Left/Right)
    property alias bottom: island.bottom                // at the bottom edge, growing upward (SUPER+ALT+Down/Up)
    property alias hoverDelay: island.hoverDelay        // ms the pointer must rest on the island before it opens; -1 never
    property alias clickThrough: island.clickThrough    // the resting pill takes no hover or clicks
    property alias hotCorner: island.hotCorner          // the top-right corner opens the overview
    property alias split: island.split                  // a second activity in a bubble beside the island
    // Pop-ups: what the island announces
    property alias showNotifications: island.showNotifications
    property alias showFocusEvents: island.showFocusEvents   // window and workspace switches
    property alias showOsd: island.showOsd              // volume and brightness
    property alias showPower: island.showPower          // charging, on battery, low battery
    property alias showNetwork: island.showNetwork      // connected, disconnected
    property alias showPrivacy: island.showPrivacy      // an app starts using the mic or camera
    property alias showMicMute: island.showMicMute      // the mic mute key
    property alias showKeyboard: island.showKeyboard    // Caps Lock on or off, the keyboard layout switching
    property alias showCaptures: island.showCaptures    // screenshot and recording previews
    property alias showClaude: island.showClaude        // Claude Code needs you, is done, usage
    property alias showShifts: island.showShifts        // work shift reminders
    property alias showCommands: island.showCommands    // a long terminal command finished (scripts/island-hook.sh)
    property alias showMedia: island.showMedia          // music or a video playing: cover and title in the pill
    property alias showDownloads: island.showDownloads  // browser downloads: progress in the bubble, finished
    property alias showAttention: island.showAttention  // an app asks for attention (a terminal bell, a browser)
    property alias showDrives: island.showDrives        // a USB drive or SD card plugged in, ejected, pulled out
    property alias mountDrives: island.mountDrives      // mount a drive as it's plugged in (services/Drives.qml)
    // How long things stay up (ms), and when the battery counts as low (percent)
    property alias notifTimeout: island.notifTimeout
    property alias statusTimeout: island.statusTimeout
    property alias shotTimeout: island.shotTimeout      // screenshot preview
    property alias osdTimeout: island.osdTimeout
    property alias lowBattery: island.lowBattery
    // The time as 14:05 rather than 2:05 PM (Settings, the Date & Time page)
    property alias clock24: island.clock24
    readonly property string timeFormat: clock24 ? "HH:mm" : "h:mm AP"
    // The time's digits alone, for clocks that draw AM/PM themselves: "1:05", not "13:05". Qt's
    // "h" is a 12-hour hour only in a format that also has AP, so format with it and drop it.
    function clockDigits(d) {
        return clock24 ? Qt.formatDateTime(d, "HH:mm") : Qt.formatDateTime(d, "h:mm AP").replace(/\s*[AP]M$/i, "")
    }
    // Apps left out of the launcher (desktop entry ids; Settings, the Apps page)
    property alias hiddenApps: island.hiddenApps
    property alias storeHideInstalled: island.storeHideInstalled   // Software: Packages leaves out what you have

    // ---- set in Settings: display and power (services/Power.qml applies them) ----
    property alias scale: system.scale                  // the screen's scale; 0 for Hyprland's own pick
    property alias nightLight: system.nightLight        // warmer colours (needs hyprsunset)
    property alias nightTemp: system.nightTemp          // kelvin
    // Idle (written to ~/.config/hypr/hypridle.conf): seconds, 0 for never
    property alias idleDim: system.idleDim
    property alias idleScreenOff: system.idleScreenOff
    property alias idleLock: system.idleLock
    property alias idleSuspend: system.idleSuspend
    // On battery: power-saver mode, no blur or shadows, no spinner (services/Power.qml)
    property alias batterySaver: system.batterySaver
    // The power mode to go back to on plugging in, kept here so a restart or a reboot on battery
    // doesn't leave power-saver on for good; "" when there's nothing to restore
    property alias saverProfileBefore: system.saverProfileBefore

    // Keyboard, touchpad and pointer (written to ~/.config/hypr/islet-input.lua by scripts/input)
    property alias kbLayout: system.kbLayout            // xkb layout, like "us"
    property alias kbLayout2: system.kbLayout2          // a second one to switch to, or ""
    property alias kbSwitch: system.kbSwitch            // xkb option that switches them
    property alias kbCaps: system.kbCaps                // what Caps Lock does: "", "caps:escape", "ctrl:nocaps"
    property alias repeatDelay: system.repeatDelay      // ms before a held key repeats
    property alias repeatRate: system.repeatRate        // repeats a second
    property alias tapToClick: system.tapToClick
    property alias naturalScroll: system.naturalScroll
    property alias typingDisablesTouchpad: system.typingDisablesTouchpad
    property alias tapAndDrag: system.tapAndDrag
    property alias clickFingers: system.clickFingers    // right click with two fingers (else: the corner)
    property alias touchpadScroll: system.touchpadScroll
    property alias pointerSpeed: system.pointerSpeed    // -1 to 1
    property alias pointerAccel: system.pointerAccel
    property alias trackpointSpeed: system.trackpointSpeed
    property alias cursorTheme: system.cursorTheme      // an XCursor theme's folder name; "" leaves it as it is
    property alias cursorSize: system.cursorSize        // px; 0 leaves it as it is

    function set(key, value) {
        if (key in system) system[key] = value
        else island[key] = value
    }

    FileView {
        path: Quickshell.env("HOME") + "/.local/share/islet/island.json"
        blockLoading: true                              // settled before anything reads them
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()                // a change here: save it

        JsonAdapter {
            id: island
            property bool dotted: false
            property string position: "center"
            property bool bottom: false
            property int hoverDelay: 300
            property bool clickThrough: false
            property bool hotCorner: true
            property bool split: true
            property bool showNotifications: true
            property bool showFocusEvents: true
            property bool showOsd: true
            property bool showPower: true
            property bool showNetwork: true
            property bool showPrivacy: true
            property bool showMicMute: true
            property bool showKeyboard: true
            property bool showCaptures: true
            property bool showClaude: true
            property bool showShifts: true
            property bool showCommands: true
            property bool showMedia: true
            property bool showDownloads: true
            property bool showAttention: true
            property bool showDrives: true
            property bool mountDrives: true
            property int notifTimeout: 5000
            property int statusTimeout: 2500
            property int shotTimeout: 4000
            property int osdTimeout: 1500
            property int lowBattery: 15
            property list<string> hiddenApps: []
            property bool storeHideInstalled: false
            property bool clock24: false
        }
    }

    FileView {
        path: Quickshell.env("HOME") + "/.local/share/islet/system.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: system
            property real scale: 0
            property bool nightLight: false
            property int nightTemp: 4500
            property int idleDim: 0
            property int idleScreenOff: 0
            property int idleLock: 1800
            property int idleSuspend: 3600
            property bool batterySaver: true
            property string saverProfileBefore: ""
            // Hyprland's own defaults, and this computer's natural_scroll = false
            property string kbLayout: "us"
            property string kbLayout2: ""
            property string kbSwitch: "grp:alt_shift_toggle"
            property string kbCaps: ""
            property int repeatDelay: 600
            property int repeatRate: 25
            property bool tapToClick: true
            property bool naturalScroll: false
            property bool typingDisablesTouchpad: true
            property bool tapAndDrag: true
            property bool clickFingers: false
            property real touchpadScroll: 1
            property real pointerSpeed: 0
            property bool pointerAccel: true
            property real trackpointSpeed: 0
            property string cursorTheme: ""
            property int cursorSize: 0
        }
    }

    // ---- the terminal the shell opens (a folder, an upgrade, a command needing root) ----
    // $TERMINAL if set, else the first of these that's installed. Each takes its flags its way.
    property string terminal: "alacritty"
    Process {
        running: true
        command: ["sh", "-c", 'for t in "$TERMINAL" alacritty kitty foot ghostty wezterm konsole gnome-terminal xterm; do '
            + '[ -n "$t" ] && command -v "$t" >/dev/null && { basename "$t"; exit; }; done']
        stdout: StdioCollector { onStreamFinished: { const t = text.trim(); if (t) root.terminal = t } }
    }
    // The command line that opens the terminal: in `dir`, titled `title`, running `cmd` (a list)
    function term(opts) {
        const t = terminal, dir = opts.dir, title = opts.title, cmd = opts.cmd ?? []
        const a = [t]
        if (t === "wezterm") {
            a.push("start")
            if (dir) a.push("--cwd", dir)
            if (cmd.length) a.push("--", ...cmd)
            return a
        }
        if (t === "gnome-terminal") {
            if (dir) a.push("--working-directory=" + dir)
            if (title) a.push("--title=" + title)
            if (cmd.length) a.push("--", ...cmd)
            return a
        }
        if (dir) a.push(...({ kitty: ["--directory", dir], konsole: ["--workdir", dir], xterm: [] })[t]
            ?? (t === "foot" || t === "ghostty" ? ["--working-directory=" + dir] : ["--working-directory", dir]))
        if (title && t !== "konsole") a.push(...(t === "foot" || t === "ghostty" ? ["--title=" + title] : t === "xterm" ? ["-T", title] : ["--title", title]))
        if (cmd.length) a.push(...(t === "kitty" || t === "foot" ? cmd : ["-e", ...cmd]))
        return a
    }

    // ---- fixed ----
    readonly property int focusTimeout: 1200      // window/workspace switch pop-up
    readonly property int mediaLinger: 4000       // keep showing paused media for this long
}

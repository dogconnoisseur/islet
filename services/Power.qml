pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.config

// Display and power, for Settings' Display & Power page: the battery's details, the night light
// (hyprsunset), the power mode (power-profiles-daemon), and applying what's set in Config:
// idle times go to hypridle and the scale to Hyprland, through scripts/power.
Singleton {
    id: root

    readonly property string script: Quickshell.shellDir + "/scripts/power"

    // ---- what's installed ----
    // power-profiles-daemon over D-Bus (busctl, part of systemd): it starts on the first ask even
    // when its service isn't enabled, and powerprofilesctl needs python-gobject, often missing.
    // Asked again each time Settings opens, so installing it shows without a restart.
    readonly property var ppd: ["busctl", "--system", "org.freedesktop.UPower.PowerProfiles",
        "/org/freedesktop/UPower/PowerProfiles", "org.freedesktop.UPower.PowerProfiles", "ActiveProfile"]
    property bool hasSunset: false
    property bool hasProfiles: false
    function detect() { if (!detector.running) detector.running = true }
    Process {
        id: detector
        running: true
        command: ["sh", "-c", 'command -v hyprsunset >/dev/null && echo sunset; busctl --system get-property "$@" >/dev/null 2>&1 && echo profiles',
                  "sh"].concat(root.ppd.slice(2))
        stdout: StdioCollector {
            onStreamFinished: {
                root.hasSunset = text.includes("sunset")
                root.hasProfiles = text.includes("profiles")
            }
        }
    }

    // ---- battery ----
    readonly property var battery: UPower.devices.values.find(d => d.isLaptopBattery) ?? null
    readonly property int health: battery?.healthSupported ? Math.round(battery.healthPercentage) : -1
    readonly property int timeToEmpty: Battery.dev?.timeToEmpty ?? 0       // seconds
    readonly property int timeToFull: Battery.dev?.timeToFull ?? 0
    readonly property real watts: Math.abs(Battery.dev?.changeRate ?? 0)
    property int chargeLimit: -1                                           // percent, from the firmware
    Process {
        running: true
        command: ["sh", "-c", "cat /sys/class/power_supply/BAT*/charge_control_end_threshold 2>/dev/null | head -n1"]
        stdout: StdioCollector { onStreamFinished: root.chargeLimit = parseInt(text) || -1 }
    }
    function duration(s) {
        if (s <= 0) return ""
        const h = Math.floor(s / 3600), m = Math.round(s % 3600 / 60)
        return h ? h + " h " + m + " min" : m + " min"
    }

    // ---- power mode: power-profiles-daemon if it's there, else read the firmware's ----
    property string profile: ""
    property var profiles: []
    FileView {
        id: profileFile
        path: "/sys/firmware/acpi/platform_profile"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.profile = text().trim()
    }
    FileView {
        path: "/sys/firmware/acpi/platform_profile_choices"
        printErrors: false
        onLoaded: root.profiles = text().trim().split(/\s+/).filter(p => p)
    }
    function setProfile(p) {
        if (!hasProfiles) return
        profile = p                       // show it at once; the file confirms it a moment later
        // The firmware says low-power; power-profiles-daemon says power-saver
        setter.command = [ppd[0], ppd[1], "set-property"].concat(ppd.slice(2), ["s", p === "low-power" ? "power-saver" : p])
        setter.running = true
    }
    Process { id: setter; onExited: profileFile.reload() }   // sysfs may not say it changed
    // The next mode along, round to the first (the dashboard's battery tile)
    function cycleProfile() {
        const i = profiles.indexOf(profile)
        if (profiles.length) setProfile(profiles[(i + 1) % profiles.length])
    }
    readonly property var profileNames: ({ "low-power": "Saver", "balanced": "Balanced", "performance": "Performance" })
    function profileName(p) { return profileNames[p] ?? p }

    // ---- battery saver: while unplugged (Config.batterySaver) ----
    // The power-saver mode, then back to the one before on plugging in (unless you changed it
    // meanwhile); Hyprland's blur and shadows off (scripts/power saver); the Claude spinner and
    // shimmer still (Claude.qml, ClaudeView.qml)
    readonly property bool saving: Config.batterySaver && Battery.available && !Battery.pluggedIn
    // In system.json (Config.saverProfileBefore), not in memory: power-profiles-daemon keeps
    // power-saver across a reboot, so a restart on battery must still know what to go back to
    onSavingChanged: saverApply.restart()
    // A moment after a change, and after startup's reads (the profile, power-profiles-daemon)
    Timer {
        id: saverApply
        interval: 1500
        running: true
        onTriggered: {
            Quickshell.execDetached([root.script, "saver", root.saving ? "on" : "off"])
            if (!root.hasProfiles || !root.profile) return
            if (root.saving && root.profile !== "low-power") {
                Config.saverProfileBefore = root.profile
                root.setProfile("low-power")
            } else if (!root.saving && Config.saverProfileBefore) {
                if (root.profile === "low-power") root.setProfile(Config.saverProfileBefore)
                Config.saverProfileBefore = ""
            }
        }
    }

    // ---- night light: hyprsunset runs while it's on ----
    Process {
        id: sunset
        running: Config.nightLight && root.hasSunset
        command: ["hyprsunset", "-t", String(Config.nightTemp)]
    }
    Connections {
        target: Config
        // A new temperature: start it again with it
        function onNightTempChanged() { if (sunset.running) { sunset.running = false; sunset.running = true } }
        function onIdleDimChanged() { idleApply.restart() }
        function onIdleScreenOffChanged() { idleApply.restart() }
        function onIdleLockChanged() { idleApply.restart() }
        function onIdleSuspendChanged() { idleApply.restart() }
        function onScaleChanged() { scaleApply.restart() }
        // Keyboard & Touchpad
        function onKbLayoutChanged() { inputApply.restart() }
        function onKbLayout2Changed() { inputApply.restart() }
        function onKbSwitchChanged() { inputApply.restart() }
        function onKbCapsChanged() { inputApply.restart() }
        function onRepeatDelayChanged() { inputApply.restart() }
        function onRepeatRateChanged() { inputApply.restart() }
        function onTapToClickChanged() { inputApply.restart() }
        function onNaturalScrollChanged() { inputApply.restart() }
        function onTypingDisablesTouchpadChanged() { inputApply.restart() }
        function onTapAndDragChanged() { inputApply.restart() }
        function onClickFingersChanged() { inputApply.restart() }
        function onTouchpadScrollChanged() { inputApply.restart() }
        function onPointerSpeedChanged() { inputApply.restart() }
        function onPointerAccelChanged() { inputApply.restart() }
        function onTrackpointSpeedChanged() { inputApply.restart() }
        function onCursorThemeChanged() { inputApply.restart() }
        function onCursorSizeChanged() { inputApply.restart() }
    }

    // ---- applying: a moment after the last change, so stepping through choices runs it once ----
    Timer {
        id: idleApply
        interval: 600
        onTriggered: Quickshell.execDetached([root.script, "idle"])
    }
    Timer {
        id: inputApply
        interval: 400
        onTriggered: Quickshell.execDetached([Quickshell.shellDir + "/scripts/input"])
    }
    Timer {
        id: scaleApply
        interval: 800
        onTriggered: Quickshell.execDetached([root.script, "scale"])
    }
}

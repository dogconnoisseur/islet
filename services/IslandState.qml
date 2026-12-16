pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import qs.config

// Decides what the island shows. A polkit password prompt comes before everything. Priority: osd > notification > status > media > idle.
Singleton {
    id: root

    // Ignore the burst of "changes" services report while starting up.
    property bool armed: false
    // Services that only report into the island: referenced so they start with the shell
    readonly property var reporters: [Clip, Power, Drives]   // Power: the night light, from the start; Drives: mounts as they're plugged in
    Timer { interval: 2500; running: true; onTriggered: root.armed = true }

    readonly property string mode:
        Auth.open ? "auth"
        : Switcher.shown ? "switcher"
        : Launcher.open ? "launcher"
        : Mirror.open ? "mirror"
        : Wifi.open ? "wifi"
        : Bt.open ? "bluetooth"
        : Sound.open ? "sound"
        : Tray.open ? "traymenu"
        : Shifts.open ? "schedule"
        : Claude.pending ? "approval"
        : osdActive ? "osd"
        : currentNotif ? "notification"
        : currentStatus ? "status"
        : Runner.errorShown ? "runerror"
        : mainActivity !== "" ? mainActivity
        : "idle"

    // ---------- Activities: things that last (recording, a timer, Claude, music) ----------
    // The island shows one; with the split island, the next sits in a bubble beside it.
    // Clicking the bubble swaps them: the one you picked stays in front until it ends (not
    // while Claude works: it always keeps the pill).
    readonly property var activities: [
        Recorder.recording ? "recording" : "",
        Countdown.active ? "timer" : "",
        Claude.state !== "" ? "claude" : "",
        Config.showMedia && Media.active ? "media" : ""
    ].filter(a => a !== "")
    property string preferred: ""
    onActivitiesChanged: if (preferred !== "" && !activities.includes(preferred)) preferred = ""
    // Claude always takes the pill while it works; the others share the bubble
    readonly property bool claudeFirst: activities.includes("claude")
    readonly property string mainActivity: claudeFirst ? "claude"
        : activities.includes(preferred) ? preferred : (activities[0] ?? "")
    // Paused music isn't worth a bubble (its pill is the plain clock). With nothing else for it,
    // the bubble shows a browser download's progress ("download"), or else Neovim's errors and warnings ("code"): the only place they show, so even
    // with the split island turned off. They never take the pill: clicking opens the dashboard.
    readonly property string bubbleActivity: {
        const other = Config.split ? activities.find(a => a !== mainActivity && (a !== "media" || Media.playing)) : undefined
        return other ?? (Store.busy ? "store" : Downloads.running ? "download" : Nvim.hasProblems ? "code" : "")
    }
    readonly property bool canSwap: bubbleActivity !== "" && bubbleActivity !== "code" && bubbleActivity !== "download" && bubbleActivity !== "store" && !claudeFirst
    function swapActivities() { if (canSwap) preferred = bubbleActivity }

    // Hover expands; click pins open (cleared by clicking elsewhere).
    property int hoverCount: 0
    readonly property bool hovered: hoverCount > 0
    property bool pinned: false
    property bool peeking: false
    // SUPER+I: shrink the resting island to a dot (click-through), so it covers nothing.
    // Kept in Config, so it stays that way after a restart (Settings, Island page)
    readonly property bool dotted: Config.dotted
    // SUPER+D: the dashboard opened from the keyboard (h/j/k/l to move, Enter to press, Esc to close)
    property bool dashboard: false
    // SUPER+D while a run error is up: keyboard on the error pop-up instead
    property bool errorFocus: false
    readonly property bool keyboard: dashboard || errorFocus || notifFocus
    signal navKey(string name)
    Connections {
        target: Runner
        function onErrorShownChanged() { if (!Runner.errorShown) root.errorFocus = false }
    }
    readonly property bool expanded: hovered || pinned || peeking || dashboard || notifFocus
    // Close after an action that takes you elsewhere (go to a line, a terminal). Focusing a
    // window moves the pointer there, and the island isn't always told it left: until the
    // pointer really comes back, it doesn't count as hovered.
    signal collapsed()
    function collapse() { pinned = false; dashboard = false; errorFocus = false; endNotifFocus(); collapsed() }
    // The island's pop-ups: one open at a time. Whichever opens (by a key, a click, IPC, or coming
    // back after the launcher) closes the others and the dashboard, so no pop-up keeps its own
    // list of what to close. A new pop-up only needs adding here.
    readonly property var popups: [Switcher, Launcher, Mirror, Wifi, Bt, Sound, Tray, Shifts]
    function opened(p) {
        for (const o of popups) if (o !== p && o.open) o.close()
        dashboard = false
        errorFocus = false
        if (p === Shifts) pinned = false
        collapsed()   // a hover counted before (the dashboard) doesn't outlive the pop-up
    }
    // The last pop-up closed (Esc, Enter, a click elsewhere): the pointer often rests where it
    // was, over the island, and that hover would open the dashboard. Collapse instead, as after
    // jumping somewhere: hover counts again once the pointer leaves and comes back.
    function closed() { if (!popups.some(o => o.open)) collapse() }
    Connections { target: Switcher; function onShownChanged() { if (Switcher.shown) root.opened(Switcher); else root.closed() } }
    Connections { target: Launcher; function onOpenChanged() { if (Launcher.open) root.opened(Launcher); else root.closed() } }
    Connections { target: Mirror; function onOpenChanged() { if (Mirror.open) root.opened(Mirror); else root.closed() } }
    Connections { target: Wifi; function onOpenChanged() { if (Wifi.open) root.opened(Wifi); else root.closed() } }
    Connections { target: Bt; function onOpenChanged() { if (Bt.open) root.opened(Bt); else root.closed() } }
    Connections { target: Sound; function onOpenChanged() { if (Sound.open) root.opened(Sound); else root.closed() } }
    Connections { target: Tray; function onOpenChanged() { if (Tray.open) root.opened(Tray); else root.closed() } }
    Connections { target: Shifts; function onOpenChanged() { if (Shifts.open) root.opened(Shifts); else root.closed() } }
    onModeChanged: {
        if (mode !== "media" && mode !== "idle" && mode !== "notification") pinned = false
        if (mode !== "notification") endNotifFocus()   // nothing left to hold (or something more pressing)
    }

    // ---------- OSD ----------
    property string osdKind: ""       // "volume" | "brightness"
    property bool osdActive: false
    Timer { id: osdTimer; interval: Config.osdTimeout; onTriggered: root.osdActive = false }

    function showOsd(kind) {
        if (!armed || !Config.showOsd) return
        osdKind = kind
        osdActive = true
        osdTimer.restart()
    }
    // Keep the OSD open while the user drags its slider.
    function holdOsd() { if (osdActive) osdTimer.restart() }

    // ---------- Notifications ----------
    property var notifQueue: []
    property Notification currentNotif: null
    property int notifElapsed: 0

    function pushNotif(n) {
        if (!currentNotif) showNotif(n)
        else notifQueue = notifQueue.concat([n])
    }
    function showNotif(n) {
        currentNotif = n
        notifElapsed = 0
    }
    function nextNotif() {
        const q = notifQueue.filter(n => n)
        const next = q.shift() ?? null
        notifQueue = q
        if (next) showNotif(next)
        else currentNotif = null
        if (!next) pinned = false
    }
    function dismissCurrent() {
        const n = currentNotif
        if (browsing) { n?.dismiss(); Qt.callLater(browseTo, browseAt); return }   // on to the next older one
        nextNotif()
        n?.dismiss()
    }
    function invokeAction(action) {
        const n = currentNotif
        endNotifFocus()   // its app takes over
        nextNotif()
        action.invoke()
        if (n && !n.resident) n.dismiss()
    }

    Connections {
        target: root.currentNotif
        function onClosed() { if (!root.browsing) root.nextNotif() }
    }

    // ---- Notifications from the keyboard ----
    // SUPER+B on one that's showing: the island holds it open, with its buttons, and the keys act
    // on it (NotificationView: h/l pick a button, Enter presses it, x dismisses, j the next one
    // waiting, Esc lets go). SUPER+B with none showing, or Enter on the dashboard's
    // "N notifications", goes through the history the same way, newest first (j older, k newer,
    // X clears them all).
    property bool notifFocus: false
    property bool browsing: false
    property int browseAt: 0
    readonly property var history: Notifs.list.slice().reverse()
    function focusNotif() { if (currentNotif) { dashboard = false; notifFocus = true } }
    function browseNotifs() {
        if (!Notifs.count) return
        collapse()
        notifQueue = currentNotif ? [currentNotif].concat(notifQueue) : notifQueue   // back after
        browsing = true
        notifFocus = true
        browseTo(0)
    }
    function browseTo(i) {
        const h = history
        if (!h.length) { endNotifFocus(); return }
        browseAt = Math.max(0, Math.min(h.length - 1, i))
        currentNotif = h[browseAt]
        notifElapsed = 0
    }
    function stepNotif(d) {
        if (browsing) browseTo(browseAt + d)
        else if (d > 0 && notifQueue.length) nextNotif()   // on to the next one waiting
    }
    function endNotifFocus() {
        if (!notifFocus && !browsing) return
        notifFocus = false
        if (browsing) { browsing = false; currentNotif = null; nextNotif() }   // the live ones, if any came
    }

    Timer {
        interval: 100
        repeat: true
        running: root.currentNotif !== null
        onTriggered: {
            if (root.expanded || root.osdActive) return
            if (root.currentNotif.urgency === NotificationUrgency.Critical) return
            root.notifElapsed += interval
            // With more waiting, each gets half as long (2.5 s at the default): a burst clears
            // quickly instead of holding the island for timeout × count
            const limit = root.notifQueue.length > 0 ? Config.notifTimeout / 2 : Config.notifTimeout
            if (root.notifElapsed >= limit) root.nextNotif()
        }
    }

    // ---------- Status events ----------
    // { key, icon, title, subtitle, color }
    property var statusQueue: []
    property var currentStatus: null
    property int statusElapsed: 0
    property bool statusHold: false    // the pointer is on it (the screenshot preview): wait

    function pushStatus(ev) {
        if (!armed) return
        if (currentStatus && currentStatus.key === ev.key) {
            currentStatus = ev               // replace in place (e.g. rapid workspace switching)
            statusElapsed = 0
        } else if (!currentStatus) {
            currentStatus = ev
            statusElapsed = 0
        } else {
            statusQueue = statusQueue.filter(e => e.key !== ev.key).concat([ev])
        }
    }
    function nextStatus() {
        const q = statusQueue.slice()
        currentStatus = q.shift() ?? null
        statusQueue = q
        statusElapsed = 0
    }

    Timer {
        interval: 100
        repeat: true
        running: root.currentStatus !== null
        onTriggered: {
            // Status only counts down while it's actually visible.
            if (root.expanded || root.mode !== "status" || root.statusHold) return
            root.statusElapsed += interval
            const key = root.currentStatus.key
            const limit = root.currentStatus.timeout ? root.currentStatus.timeout
                        : key === "focus" ? Config.focusTimeout
                        : key === "shot" || key === "rec" ? Config.shotTimeout : Config.statusTimeout
            if (root.statusElapsed >= limit) root.nextStatus()
        }
    }

    // Move the island (SUPER+ALT+arrows). Anything open (the dashboard, a pop-up) closes
    // first, and the island sets off once it has shrunk back to rest (islandAtRest, from the
    // island; a second at most).
    function move(where) {
        const open = expanded || popups.some(p => p.open)
        if (open) {
            for (const p of popups) if (p.open) p.close()
            peeking = false
            collapse()
        }
        pendingMove = where
        if (open) { moveWaited = 0; moveDelay.restart() }
        else moveNow()
    }
    property string pendingMove: ""
    property bool islandAtRest: true
    property int moveWaited: 0
    Timer {
        id: moveDelay
        interval: 40
        repeat: true
        onTriggered: {
            root.moveWaited += interval
            // A moment first, so the closing has begun before "at rest" counts
            if (root.moveWaited >= 80 && root.islandAtRest || root.moveWaited >= 1000) { stop(); root.moveNow() }
        }
    }
    function moveNow() {
        const slots = ["left", "center", "right"]
        const i = Math.max(0, slots.indexOf(Config.position))
        const where = pendingMove
        pendingMove = ""
        if (where === "up") Config.bottom = false
        else if (where === "down") Config.bottom = true
        else if (where === "center") Config.position = "center"
        else if (where === "left") Config.position = slots[Math.max(0, i - 1)]
        else if (where === "right") Config.position = slots[Math.min(2, i + 1)]
    }

    // Debug: `qs ipc -p <shell dir> call island focus <appId> <title>`
    IpcHandler {
        target: "island"
        function focus(appId: string, title: string): void { root.showFocus(appId, title, Hypr.focusedId) }
        function workspace(id: int): void { Hypr.emptyWorkspaceFocused(id) }
        // Open/close the hover view without a mouse.
        function peek(open: bool): void { root.peeking = open }
        // Shrink the resting island to a dot, or bring it back (SUPER+I)
        function dot(): void { Config.dotted = !Config.dotted }
        // Move the island a step left or right (SUPER+ALT+Left/Right: from the left, right brings
        // it to the centre), or to the top or bottom edge (SUPER+ALT+Up/Down); center centres it
        function move(where: string): void { root.move(where) }
        // The split island: swap the pill's activity with the bubble's
        function swap(): void { root.swapActivities() }
        // Open/close the dashboard with keyboard focus (SUPER+D).
        // SUPER+B: the keys on the notification showing, else through the history; again: let go
        function notifications(): void {
            if (root.notifFocus) root.endNotifFocus()
            else if (root.mode === "notification") root.focusNotif()
            else root.browseNotifs()
        }
        function dashboard(): void {
            if (root.mode === "runerror" && !root.dashboard) { root.errorFocus = !root.errorFocus; return }
            root.errorFocus = false
            root.dashboard = !root.dashboard && !Launcher.open && !Mirror.open && !Wifi.open && !Bt.open && !Sound.open && !Tray.open
        }
        // Drive the open dashboard as the keys do: h, j, k, l, enter, esc
        function key(name: string): void { root.navKey(name) }
        // List the notification history: "id summary" per line.
        function notifs(): string { return Notifs.list.map(n => `${n.id} ${n.summary}`).join("\n") }
        function clearNotifs(): void { Notifs.clearAll() }
        // Show the charging pop-up without plugging in.
        function charge(): void { root.showCharging() }
        // The Caps Lock key was pressed (hypr/shell.lua: a bind that doesn't take the key)
        function caps(): void { capsCheck.restart() }
        // SUPER+T stepped the tiling layout (hypr/shell.lua): scrolling, dwindle or master
        function layout(name: string): void { root.showLayout(name) }
        // A pop-up from anything outside the shell (scripts/island wraps this). One JSON object:
        //   { title, subtitle, icon, color, timeout, key, away: { pids, zellij } }
        // icon: a name from Theme.icons (check, git, hammer…) or any glyph. color: red, green,
        // orange, yellow, blue, accent, dim or "#rrggbb". timeout in ms. With away, it shows only
        // if none of those pids' windows (the terminal it came from) has focus.
        function status(json: string): void { root.external(json) }
    }

    readonly property var namedColors: ({ red: Theme.red, green: Theme.green, orange: Theme.orange,
        yellow: Theme.yellow, blue: Theme.blue, accent: Theme.accentLight, dim: Theme.fgDim })
    function external(json) {
        let a = {}
        try { a = JSON.parse(json) } catch (e) { return }
        if (!a.title) return
        if (a.key === "command" && !Config.showCommands) return
        const ev = { key: String(a.key || "ext:" + a.title),
                     icon: Theme.icons[a.icon] ?? a.icon ?? Theme.icons.info,
                     color: namedColors[a.color] ?? a.color ?? Theme.fgDim,
                     title: String(a.title), subtitle: String(a.subtitle ?? "") }
        if (a.timeout > 0) ev.timeout = a.timeout
        if (a.away) Hypr.whenAway(a.away.pids, a.away.zellij, () => root.pushStatus(ev))
        else pushStatus(ev)
    }

    function showFocus(appId, title, workspace) {
        const entry = WindowApp.find(appId, title)
        const name = entry.name || appId || title
        pushStatus({ key: "focus", icon: Theme.icons.grid, color: Theme.fg,
                     image: entry.icon ? Quickshell.iconPath(entry.icon, true) : "",
                     title: name, subtitle: title !== name ? title : "", workspace: workspace ?? -1 })
    }

    // The window layout SUPER+T switched to, with a picture of it
    function showLayout(name) {
        const icon = { scrolling: Theme.icons.layoutScrolling, dwindle: Theme.icons.layoutDwindle,
                       master: Theme.icons.layoutMaster }[name] ?? Theme.icons.grid
        pushStatus({ key: "layout", icon: icon, color: Theme.accentLight,
                     title: name.charAt(0).toUpperCase() + name.slice(1), subtitle: "Window layout" })
    }

    function showCharging() {
        pushStatus({ key: "charge", icon: Theme.icons.batCharging, color: Theme.green,
                     title: "Charging", subtitle: Battery.percent + "%" })
    }

    // ---------- Wiring ----------
    // AI agents (Claude Code, Antigravity): say when one needs you, and when a turn is done,
    // unless you're in its terminal already.
    // Time's up (stays up a while, and rings)
    Connections {
        target: Countdown
        function onDone(label, seconds) {
            const next = Countdown.pomodoro ? Countdown.label + " · " + Countdown.describe(Countdown.total) : ""
            root.pushStatus({ key: "timer", icon: Theme.icons.timer, color: Theme.accentLight,
                              title: Countdown.pomodoro ? label + " done" : "Time's up",
                              subtitle: next ? "Next: " + next : label + "  ·  " + Countdown.describe(seconds),
                              timeout: 10000 })
        }
    }
    Connections {
        target: Claude
        // While the island itself asks, a "needs you" pop-up would only repeat it
        function onPendingChanged() {
            if (!Claude.pending) return
            root.statusQueue = root.statusQueue.filter(e => e.key !== "claude")
            if (root.currentStatus?.key === "claude") root.nextStatus()
        }
        function onNeedsYou(project, what) {
            if (Claude.pending || !Config.showClaude) return
            const ev = { key: "claude", icon: Claude.glyph, color: Theme.accentLight,
                         title: Claude.agentShort + " needs you", subtitle: project }
            Hypr.whenAway(Claude.pids, Claude.zellij, () => root.pushStatus(ev))
        }
        function onUsageHigh(what, pct, resets) {
            if (!Config.showClaude) return
            root.pushStatus({ key: "claude", icon: "✻", color: pct >= 95 ? Theme.red : Theme.orange,
                              title: "Claude usage " + pct + "%", subtitle: resets ? "Resets " + resets : "" })
        }
        function onFinished(project, seconds) {
            // Every turn, however short, unless you're in its terminal watching it end
            if (!Config.showClaude) return
            const ev = { key: "claude", icon: Claude.glyph, color: Theme.accentLight,
                         title: Claude.phrase[1] + " for " + Claude.fmt(seconds), subtitle: project }
            Hypr.whenAway(Claude.pids, Claude.zellij, () => root.pushStatus(ev))
        }
    }
    // Work shifts: a reminder an hour before and 15 minutes before (stays up a while)
    Connections {
        target: Shifts
        function onReminder(shift, minutes) {
            if (!Config.showShifts) return
            root.pushStatus({ key: "shift", icon: Theme.icons.work, color: Theme.accentLight,
                              title: "Shift in " + (minutes >= 60 ? Math.round(minutes / 60) + " h" : minutes + " min"),
                              subtitle: Shifts.range(shift), timeout: 15000 })
        }
        function onAdded(count) {
            const n = Shifts.next ?? Shifts.current
            root.pushStatus({ key: "shift", icon: Theme.icons.work, color: Theme.accentLight,
                              title: count === 1 ? "Shift added" : count + " shifts added",
                              subtitle: n ? "Next: " + Shifts.day(n.start) + " " + Shifts.short(n.start) + "–" + Shifts.short(n.end) : "" })
        }
    }
    Connections {
        target: Recorder
        function onSaved(path, seconds) {
            if (!Config.showCaptures) return
            root.pushStatus({ key: "rec", image: "file://" + Recorder.thumbPath + "?" + Date.now(), path: path,
                              title: "Recording saved", subtitle: Recorder.fmt(seconds) + "  ·  click to open" })
        }
    }
    // The mic mute key gives no feedback of its own: say which way it went
    Connections {
        target: Audio
        function onMicMutedChanged() {
            if (!Config.showMicMute) return
            // A key's pill (StatusView): a round badge, red when muted
            const m = Audio.micMuted
            root.pushStatus({ key: "micmute", press: true, round: true, markIcon: true,
                              mark: m ? Theme.icons.micOff : Theme.icons.mic, on: m, fill: Theme.red,
                              title: "Microphone", state: m ? "muted" : "on", stateColor: m ? Theme.red : Theme.fgDim })
        }
    }
    // Announce when an app starts using the mic or camera (the dots beside the pill stay on).
    Connections {
        target: Privacy
        function onMicChanged() {
            if (Privacy.mic && root.armed && Config.showPrivacy)
                root.pushStatus({ key: "mic", icon: Theme.icons.mic, color: Theme.micColor,
                                  title: "Microphone", subtitle: Privacy.micApps.join(", ") })
        }
        function onCameraChanged() {
            // The island's own mirror doesn't need announcing (its dot still shows).
            if (Privacy.camera && root.armed && !Mirror.open && Config.showPrivacy)
                root.pushStatus({ key: "camera", icon: Theme.icons.camera, color: Theme.cameraColor,
                                  title: "Camera", subtitle: Privacy.cameraApps.join(", ") })
        }
    }
    Connections {
        target: Audio
        function onChanged() { root.showOsd("volume") }
    }
    Connections {
        target: Downloads
        function onFinished(path) {
            root.pushStatus({ key: "download", icon: Theme.icons.download, color: Theme.green, path: path,
                              title: "Downloaded", subtitle: path.split("/").pop() })
        }
    }
    // USB drives and SD cards (services/Drives.qml); one pop-up a stick, however many partitions
    Connections {
        target: Drives
        enabled: Config.showDrives
        function onArrived(d) {
            root.pushStatus({ key: "drive:" + d.disk, dev: d.dev, icon: d.card ? Theme.icons.sdCard : Theme.icons.usb,
                              color: Theme.accentLight, title: d.name, subtitle: d.size + " · click to open" })
        }
        function onEjected(d) {
            root.pushStatus({ key: "drive:" + d.disk, icon: Theme.icons.eject, color: Theme.green,
                              title: d.name, subtitle: "Safe to remove" })
        }
        function onFailed(d, why) {
            root.pushStatus({ key: "drive:" + d.disk, icon: Theme.icons.eject, color: Theme.red,
                              title: "Can't eject " + d.name, subtitle: why, timeout: 5000 })
        }
        function onPulled(d) {
            root.pushStatus({ key: "drive:" + d.disk, icon: Theme.icons.usb, color: Theme.orange,
                              title: d.name, subtitle: "Removed without ejecting", timeout: 5000 })
        }
    }
    // Caps Lock and the keyboard layout: the keyboard gives no feedback of its own when they change.
    // Hyprland says nothing about Caps Lock, so the key tells the shell (call island caps) and
    // the state comes from the keyboard Hyprland calls main; a layout switch is an event.
    Timer { id: capsCheck; interval: 40; onTriggered: capsProc.running = true }   // the key has done its work
    Process {
        id: capsProc
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let d = {}
                try { d = JSON.parse(text) } catch (e) { return }
                const kb = (d.keyboards ?? []).find(k => k.main) ?? d.keyboards?.[0]
                if (!kb || !Config.showKeyboard) return
                // A key's pill (StatusView): a key that fills when it's on, A or a
                const on = kb.capsLock
                root.pushStatus({ key: "caps", press: true, mark: on ? "A" : "a", on: on,
                                  title: "Caps Lock", state: on ? "on" : "off", stateColor: on ? Theme.accentLight : Theme.fgDim })
            }
        }
    }
    property string kbLayoutName: ""
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "activelayout") return
            // "keyboard name,layout name": the layout's name may hold commas, the keyboard's doesn't
            const name = event.data.slice(event.data.indexOf(",") + 1)
            const was = root.kbLayoutName
            root.kbLayoutName = name
            if (!was || name === was || !Config.showKeyboard) return
            layoutProc.running = true
        }
    }
    // Which of your layouts it is now, for its short name ("us,fr" and the index)
    Process {
        id: layoutProc
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let d = {}
                try { d = JSON.parse(text) } catch (e) { return }
                const kb = (d.keyboards ?? []).find(k => k.main) ?? d.keyboards?.[0]
                if (!kb) return
                const code = (kb.layout ?? "").split(",")[kb.active_layout_index ?? 0] ?? ""
                // A key's pill (StatusView): a key with the layout's code, and its full name
                root.pushStatus({ key: "kblayout", press: true, mark: code.toUpperCase(), on: true,
                                  title: "Keyboard", state: kb.active_keymap || root.kbLayoutName })
            }
        }
    }
    // An app asks for attention (Hyprland marks its window urgent): a terminal's bell, a browser
    // or chat that wants you. Not one on the workspace you're on. Click the pop-up to go to it.
    Connections {
        target: Hyprland
        enabled: Config.showAttention
        function onRawEvent(event) {
            if (event.name !== "urgent") return
            const addr = event.data.startsWith("0x") ? event.data : "0x" + event.data
            const t = Hyprland.toplevels.values.find(w => ("0x" + String(w.address).replace(/^0x/, "")) === addr)
            // Nor a window on a workspace you're looking at: it's already in front of you
            if (!t || t === Hyprland.activeToplevel || t.workspace?.active) return
            const appId = t.wayland?.appId || t.lastIpcObject?.class || ""
            // The shell's own windows (Settings, Software) ask for focus as they open: not news.
            // Their app id isn't known yet then, so the title tells them apart.
            if (appId === "org.quickshell" || (!appId && ["Settings", "Software"].includes(t.title))) return
            const entry = WindowApp.find(appId, t.title ?? "")
            root.pushStatus({ key: "urgent:" + addr, address: addr, color: Theme.fg,
                              icon: Theme.icons.bell,
                              image: entry.icon ? Quickshell.iconPath(entry.icon, true) : "",
                              title: (entry.name || appId || "A window") + " wants you", subtitle: t.title ?? "",
                              workspace: t.workspace?.id ?? -1, timeout: 6000 })
        }
    }
    Connections {
        target: Brightness
        function onChanged() { root.showOsd("brightness") }
    }
    Connections {
        target: Screenshot
        function onCaptured(path) {
            if (!Config.showCaptures) return
            root.pushStatus({ key: "shot", image: "file://" + path, path: path,
                              title: "Screenshot", subtitle: "Copied · click to open" })
        }
    }
    Connections {
        target: Notifs
        // Off in Settings: still kept in the history, only urgent ones pop up
        function onArrived(n) { if (Config.showNotifications || n.urgency === NotificationUrgency.Critical) root.pushNotif(n) }
    }
    Connections {
        target: Battery
        function onPlugged() { if (Config.showPower) root.showCharging() }
        function onUnplugged() {
            if (!Config.showPower) return
            root.pushStatus({ key: "power", icon: Theme.batteryIcon(Battery.percent, false), color: Theme.fg,
                              title: "On battery", subtitle: Battery.percent + "%" })
        }
        function onLow() {
            if (!Config.showPower) return
            root.pushStatus({ key: "lowbat", icon: Theme.icons.batAlert, color: Theme.red,
                              title: "Low battery", subtitle: Battery.percent + "%" })
        }
    }
    Connections {
        target: Network
        function onConnectedTo(type, name) {
            if (!Config.showNetwork) return
            root.pushStatus({ key: "net", color: Theme.accent,
                              icon: type === "wifi" ? Theme.icons.wifi4 : Theme.icons.ethernet,
                              title: "Connected", subtitle: name })
        }
        function onDisconnected(lastName) {
            if (!Config.showNetwork) return
            root.pushStatus({ key: "net", icon: Theme.icons.wifiOff, color: Theme.fgDim,
                              title: "Disconnected", subtitle: lastName })
        }
    }
    Connections {
        target: Hypr
        enabled: Config.showFocusEvents
        function onFocusedAppChanged(appId, title, workspace) { root.showFocus(appId, title, workspace) }
        function onEmptyWorkspaceFocused(id) {
            root.pushStatus({ key: "focus", badge: String(id), image: "",
                              title: "Empty workspace", subtitle: "" })
        }
    }
}

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import qs.config
import qs.services
import qs.island.views

// The black pill. Morphs its size to whichever view is current.
Item {
    id: root
    required property var window
    // Shrunk to a dot (SUPER+I): only while resting; pop-ups (notifications, volume, …) still
    // show as usual. The dot takes no clicks, so whatever is under it can be clicked.
    readonly property bool resting: !IslandState.expanded && ["idle", "media", "claude", "timer"].includes(mode)
    readonly property bool dot: IslandState.dotted && resting
    // Settings → Island → "Clicks go through the resting pill": the dot's click-through at full
    // size. Pop-ups (a notification, the volume) and the open dashboard still take the pointer.
    readonly property Item hitbox: dot || (Config.clickThrough && resting) ? null : pill
    readonly property Item bubbleHitbox: bubble.shown ? bubble : null

    readonly property string mode: IslandState.mode
    readonly property bool expanded: IslandState.expanded
    // Hovering the resting or playing pill opens the same dashboard
    // (clock, battery/Wi-Fi, media card), so `view` can differ from `mode`.
    readonly property string view: IslandState.dashboard && mode !== "approval" && mode !== "auth" ? "idle"
        : (mode === "media" || mode === "claude" || mode === "timer") && expanded ? "idle" : mode
    // Opened by a click (pinned) or IPC, not SUPER+D: the island takes the keyboard, for Esc
    // only. Never from hover: the keyboard goes to one surface at a time, so holding it would
    // swallow what you type with the pointer resting on the island. Hover closes by leaving.
    readonly property bool escCloses: ["idle", "notification", "status"].includes(view)
        && expanded && !IslandState.keyboard
        && (IslandState.pinned || IslandState.peeking)
    onEscClosesChanged: if (escCloses) escKeys.forceActiveFocus()
    Item {
        id: escKeys
        focus: root.escCloses
        Keys.onEscapePressed: {
            if (root.view === "idle" && idleView.powerConfirm) { idleView.powerConfirm = ""; return }   // a command waiting first
            if (root.view === "idle" && idleView.powerOpen) { idleView.powerOpen = false; return }   // then the buttons
            if (root.view === "notification") IslandState.dismissCurrent()
            else if (root.view === "status") statusView.done()
            // Close once nothing is left, so the dashboard doesn't open under the pointer
            if (!IslandState.currentNotif && !IslandState.currentStatus || root.view === "idle") IslandState.collapse()
        }
    }
    readonly property Item current: ({
        idle: idleView, media: mediaView, osd: osdView,
        notification: notifView, status: statusView, launcher: launcherView.item, mirror: mirrorView.item,
        recording: recordingView.item, timer: timerView.item, runerror: runErrorView.item, claude: claudeView,
        approval: approvalView.item, switcher: switcherView.item, wifi: wifiView.item, bluetooth: btView.item, sound: soundView.item, traymenu: trayMenuView.item, auth: authView.item, schedule: scheduleView.item
    })[view] ?? idleView

    width: pill.width
    height: pill.height
    // At the bottom edge (Config.bottom) the pill grows upward: the resting row (the bubble,
    // the privacy dots) sits at its bottom, and the squash hangs from there
    readonly property bool atBottom: Config.bottom
    readonly property real rowY: atBottom ? height - Theme.restHeight : 0
    // How fast it's travelling to a new place (px/ms, set by IslandWindow), for the stretch
    property real travelVx: 0
    property real travelVy: 0
    // Tell a waiting move (IslandState.move) when the pill has closed back to rest
    Binding { target: IslandState; property: "islandAtRest"; value: !IslandState.expanded && pill.nearRest }
    // Room the bubble and the privacy dots take right of the pill, so the window keeps them on
    // screen when the island sits on the right. Eased, so the island slides over as they appear.
    property real rightReserve: (bubble.shown ? bubble.width + 18 : 0) + (privacy.any ? privacy.width + 6 : 0)
    Behavior on rightReserve { NumberAnimation { duration: Theme.motionSlow; easing.type: Theme.ease } }

    // Clicking anywhere outside closes the launcher or mirror. The grab starts a moment after
    // opening: activating it in the same instant the island takes the keyboard clears it.
    readonly property bool modal: Switcher.shown || Launcher.open || Mirror.open || Wifi.open || Bt.open || Sound.open || Tray.open || Shifts.open || IslandState.keyboard
    property bool modalGrab: false
    onModalChanged: {
        modalGrab = false
        if (modal) grabDelay.restart()
    }
    Timer { id: grabDelay; interval: 150; onTriggered: root.modalGrab = root.modal }
    HyprlandFocusGrab {
        windows: [root.window]
        active: root.modalGrab
        onCleared: { Switcher.close(); Launcher.close(); Mirror.close(); Wifi.close(); Bt.close(); Sound.close(); Tray.close(); Shifts.close(); IslandState.dashboard = false; IslandState.errorFocus = false; IslandState.endNotifFocus() }
    }

    // The split island: a second activity in a bubble just right of the pill, while the pill
    // rests on one of its own (not over pop-ups, the dashboard or the dot)
    Bubble {
        id: bubble
        shown: IslandState.bubbleActivity !== "" && !root.dot && !root.expanded && !Screenshot.capturing
            && ["idle", "media", "claude", "timer", "recording"].includes(root.mode)
        x: pill.visualRight + gap
        y: root.rowY + (Theme.restHeight - height) / 2
    }

    // The colour behind the pill, the bubble and the neck between them. The island is solid,
    // so where they overlap (the neck reaching into the round ends) nothing shows.
    Item {
        id: backdrop
        z: -1    // under the bubble's and the pill's content
        readonly property color solid: Theme.island
        x: -60
        width: pill.width + 420
        height: Math.max(pill.height, Theme.restHeight) * 1.2 + 8
        visible: pill.opacity > 0

        Rectangle {
            x: pill.x + 60; y: pill.y
            width: pill.width; height: pill.height
            radius: pill.radius
            color: backdrop.solid
            transform: Scale { origin.x: pill.width / 2; origin.y: squash.origin.y; xScale: squash.xScale; yScale: squash.yScale }
        }
        Rectangle {
            x: bubble.x + 60; y: bubble.y
            width: bubble.width; height: bubble.height
            radius: bubble.radius
            color: backdrop.solid
            transformOrigin: Item.Left
            scale: bubble.scale
            opacity: bubble.opacity
            visible: bubble.visible
        }
        // The neck between the pill and the bubble while it splits off or merges back: the
        // space between the two round ends, its sides curving in
        Shape {
            id: neck
            x: 60
            opacity: bubble.opacity
            readonly property real l: bubble.link
            // Not as a hairline: thinner than ~1.5 px it reads as a stray line
            visible: bubble.visible && waist > 0.75 && pill.height < Theme.restHeight + 2
            preferredRendererType: Shape.CurveRenderer
            readonly property real cy: root.rowY + Theme.restHeight / 2
            readonly property real rP: pill.height / 2
            readonly property real rB: bubble.height / 2 * bubble.scale
            readonly property real cP: pill.visualRight - rP          // the round ends' centres
            readonly property real cB: bubble.x + rB
            readonly property real th: l * 65 * Math.PI / 180          // where the neck meets each end
            // Half the neck's thickness at its thinnest
            readonly property real waist: Math.min(rP, rB) * Math.sin(th) * (0.35 + 0.3 * l)
            // Where the sides meet each end (above the centre line; the bottom mirrors it)
            readonly property real pX: cP + rP * Math.cos(th)
            readonly property real pY: rP * Math.sin(th)
            readonly property real bX: cB - rB * Math.cos(th)
            readonly property real bY: rB * Math.sin(th)
            // The ends reach into the pill and the bubble (to their centres), so no seam shows
            // where they meet
            ShapePath {
                fillColor: backdrop.solid
                strokeColor: "transparent"
                strokeWidth: -1
                startX: neck.cP; startY: neck.cy - neck.pY
                PathLine { x: neck.pX; y: neck.cy - neck.pY }
                PathQuad { controlX: (neck.pX + neck.bX) / 2; controlY: neck.cy - neck.waist; x: neck.bX; y: neck.cy - neck.bY }
                PathLine { x: neck.cB; y: neck.cy - neck.bY }
                PathLine { x: neck.cB; y: neck.cy + neck.bY }
                PathLine { x: neck.bX; y: neck.cy + neck.bY }
                PathQuad { controlX: (neck.pX + neck.bX) / 2; controlY: neck.cy + neck.waist; x: neck.pX; y: neck.cy + neck.pY }
                PathLine { x: neck.cP; y: neck.cy + neck.pY }
            }
        }
    }

    // Privacy dots in a small capsule just right of the pill (and the bubble): violet = microphone, orchid = camera.
    Rectangle {
        id: privacy
        readonly property bool any: Privacy.mic || Privacy.camera
        // Pinned to the pill's edge with no animation of its own: the pill springs every frame
        // while it resizes (e.g. the app pop-up on a workspace switch), and an eased Behavior on
        // x restarted each frame lagged behind it and drifted. Only the hop past the bubble eases.
        property real past: bubble.shown ? bubble.gap + bubble.width : 0
        Behavior on past { NumberAnimation { duration: Theme.motionSlow; easing.type: Theme.ease } }
        x: pill.visualRight + past + 6
        y: root.rowY + (Theme.restHeight - height) / 2
        width: dots.width + 12
        height: 17
        radius: height / 2
        color: Theme.island
        opacity: any && !Screenshot.capturing ? 1 : 0
        scale: any ? 1 : 0.6
        Behavior on opacity { NumberAnimation { duration: Theme.motionMedium } }
        Behavior on scale { NumberAnimation { duration: Theme.motionMedium; easing.type: Theme.easePop } }
        Behavior on width { NumberAnimation { duration: Theme.motionMedium } }

        Row {
            id: dots
            anchors.centerIn: parent
            spacing: 4
            Repeater {
                model: [
                    { on: Privacy.mic, color: Theme.micColor },
                    { on: Privacy.camera, color: Theme.cameraColor }
                ]
                Rectangle {
                    required property var modelData
                    visible: modelData.on
                    width: 7
                    height: 7
                    radius: 3.5
                    color: modelData.color
                }
            }
        }
    }

    // Clicking anywhere outside the island un-pins it.
    HyprlandFocusGrab {
        windows: [root.window]
        active: IslandState.pinned
        onCleared: IslandState.pinned = false
    }

    Rectangle {
        id: pill
        anchors.horizontalCenter: parent.horizontalCenter
        // The spring animates animW/animH; the pill never shrinks below a minimum while
        // bouncing, so it can't squash into a thin sliver on overshoot.
        // The resting, one-line pills get a little extra width (Theme.restExtraWidth), split
        // evenly either side of their content; the dashboard and pop-ups keep their own sizes
        property real animW: root.dot ? dotW
            : root.current.wantW + (root.current.wantH <= Theme.restHeight ? Theme.restExtraWidth : 0)
        property real animH: root.dot ? dotH : root.current.wantH
        // As a dot (SUPER+I) the pill springs down to a thin glass bar at the top edge
        readonly property real dotW: 72
        readonly property real dotH: 6
        // (72, the dot's width: low enough for the clock-only resting pill, still no sliver)
        property real minW: root.dot ? dotW : 72
        property real minH: root.dot ? dotH : Theme.restHeight * 0.9
        Behavior on minW { NumberAnimation { duration: Theme.motionSlow; easing.type: Theme.ease } }
        Behavior on minH { NumberAnimation { duration: Theme.motionSlow; easing.type: Theme.ease } }
        // Even whole pixels: centred on the screen, its left edge then lands on a whole pixel,
        // and so does content centred inside it (anchors round centred items). An odd or
        // fractional width while the spring runs made the content hop a pixel each frame.
        width: Math.round(Math.max(minW, animW) / 2) * 2
        height: Math.max(minH, animH)
        y: root.dot ? (root.atBottom ? -1 : 1) : 0
        Behavior on y { NumberAnimation { duration: Theme.motionSlow; easing.type: Theme.ease } }
        // Round up to a one-line pop-up's height, then over the next 16 px to the windows' corners
        radius: Math.min(height / 2, root.current.cornerRadius >= 0 ? root.current.cornerRadius
            : Theme.pillMaxHeight / 2 - (Theme.pillMaxHeight / 2 - Theme.windowRadius)
                * Math.max(0, Math.min(1, (height - Theme.pillMaxHeight) / 16)))
        color: "transparent"   // drawn by `backdrop` below
        clip: true

        // ---- Squash and stretch ----
        // While the spring resizes it, the pill's backdrop stretches a little more the way it's moving and
        // thins the other way, like something soft; at rest it's exactly its size. Scaled from
        // the top, where it hangs.
        property real vw: 0                      // px/ms, measured from the spring's frames
        property real vh: 0
        property real lastW: 0
        property real lastH: 0
        property real tW: 0
        property real tH: 0
        onAnimWChanged: {
            const t = Date.now(), dt = t - tW
            vw = dt > 0 && dt < 100 ? (animW - lastW) / dt : 0
            lastW = animW; tW = t; still.restart()
        }
        onAnimHChanged: {
            const t = Date.now(), dt = t - tH
            vh = dt > 0 && dt < 100 ? (animH - lastH) / dt : 0
            lastH = animH; tH = t; still.restart()
        }
        Timer { id: still; interval: 60; onTriggered: { pill.vw = 0; pill.vh = 0 } }
        // Travelling (up to ~8 px/ms on the spring) stretches it in proportion, fullest at its
        // fastest and easing off as it slows to land
        readonly property real sx: Math.max(-0.05, Math.min(0.05, vw * 0.025 + Math.abs(root.travelVx) * 0.007))
        readonly property real sy: Math.max(-0.06, Math.min(0.06, vh * 0.02 + Math.abs(root.travelVy) * 0.007))
        property real stretchX: 1 + sx - sy * 0.5
        property real stretchY: 1 + sy - sx * 0.5
        Behavior on stretchX { NumberAnimation { duration: Theme.motionQuick } }
        Behavior on stretchY { NumberAnimation { duration: Theme.motionQuick } }
        // A bump when something new pops up (a notification, a status event, a Claude approval)
        property real bump: 1
        SequentialAnimation {
            id: bumpAnim
            // Subtle: a slight swell and a soft settle, not a pop
            NumberAnimation { target: pill; property: "bump"; to: 1.025; duration: 110; easing.type: Easing.OutQuad }
            NumberAnimation { target: pill; property: "bump"; to: 1; duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        }
        function poke() { if (!IslandState.expanded && !root.dot) bumpAnim.restart() }
        Connections {
            target: IslandState
            function onCurrentNotifChanged() { if (IslandState.currentNotif) pill.poke() }
            function onCurrentStatusChanged() { if (IslandState.currentStatus) pill.poke() }
        }
        Connections {
            target: Claude
            function onPendingChanged() { if (Claude.pending) pill.poke() }
        }
        // The squash shapes the backdrop only. On the pill it scaled the content too, and the
        // text and tiles wobbled with every frame of the spring; the content keeps just the bump.
        readonly property Scale squashScale: Scale {
            id: squash
            origin.x: pill.width / 2
            origin.y: root.atBottom ? pill.height : 0
            xScale: pill.stretchX * pill.bump
            yScale: pill.stretchY * pill.bump
        }
        transform: Scale {
            origin.x: squash.origin.x
            origin.y: squash.origin.y
            xScale: pill.bump
            yScale: pill.bump
        }
        // Where the right edge appears, stretched: the bubble and privacy dots keep their distance
        readonly property real visualRight: x + width / 2 * (1 + squash.xScale)

        // Hidden (instantly) while a screenshot is taken.
        opacity: Screenshot.capturing ? 0 : 1
        Behavior on animW { id: wSpring; SpringAnimation { spring: Theme.spring; damping: Theme.damping; epsilon: 0.3 } }
        Behavior on animH { id: hSpring; SpringAnimation { spring: Theme.spring; damping: Theme.damping; epsilon: 0.3 } }
        // Close to the size it's springing to (its long, still tail aside): a move waits for this
        // A spring that hasn't run since the shell loaded has no target yet: it's at rest
        readonly property bool nearRest: (wSpring.targetValue === undefined || Math.abs(animW - wSpring.targetValue) < 4)
                                         && (hSpring.targetValue === undefined || Math.abs(animH - hSpring.targetValue) < 3)

        // Only count as hovered after the pointer rests on the pill for a moment,
        // so passing over it on the way to a window's tab bar doesn't open it.
        HoverHandler {
            id: hover
            property bool counted: false
            property bool blocked: false     // after collapse(), until the pointer moves in or out
            onHoveredChanged: {
                blocked = false
                if (hovered) {
                    if (Config.hoverDelay >= 0) hoverDelay.restart()   // -1: hover never opens it
                } else {
                    hoverDelay.stop()
                    if (counted) {
                        counted = false
                        IslandState.hoverCount -= 1
                    }
                }
            }
        }
        Timer {
            id: hoverDelay
            interval: Math.max(0, Config.hoverDelay)
            onTriggered: {
                // Not under a pop-up: resting on the launcher isn't hovering the island, or its
                // closing would show the dashboard for a frame
                if (hover.hovered && !hover.counted && !hover.blocked && !IslandState.popups.some(p => p.open)) {
                    hover.counted = true
                    IslandState.hoverCount += 1
                }
            }
        }
        Connections {
            target: IslandState
            function onCollapsed() {
                hoverDelay.stop()
                hover.blocked = true
                if (hover.counted) { hover.counted = false; IslandState.hoverCount -= 1 }
            }
        }
        // Clicking the closed pill opens it and keeps it open (pinned) until you click again or
        // click elsewhere. Clicks while hover already opened it (play, the Claude card, …)
        // don't pin, so moving away still closes it. Nor while a pop-up or the SUPER+D
        // dashboard holds the keyboard (a click there opening the calendar, say): pinning would
        // start a second focus grab, which clears the modal one and closes everything.
        TapHandler {
            onTapped: {
                if (IslandState.pinned) IslandState.pinned = false
                else if (!IslandState.hovered && !root.modal) IslandState.pinned = true
            }
        }

        // The views fade out while the pill shrinks to a dot
        Item {
            anchors.fill: parent
            opacity: root.dot ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }

            IdleView { id: idleView; shown: root.view === "idle"; expanded: root.expanded }
            MediaView { id: mediaView; shown: root.view === "media"; expanded: root.expanded; restWidth: idleView.restWidth }
            OsdView { id: osdView; shown: root.view === "osd"; expanded: root.expanded }
            NotificationView { id: notifView; shown: root.view === "notification"; expanded: root.expanded }
            StatusView { id: statusView; shown: root.view === "status"; expanded: root.expanded }
            // Rarely up: built only while shown
            LazyView { id: switcherView; shown: root.view === "switcher"; sourceComponent: Component { SwitcherView {} } }
            LazyView { id: launcherView; shown: root.view === "launcher"; sourceComponent: Component { LauncherView {} } }
            LazyView { id: mirrorView; shown: root.view === "mirror"; sourceComponent: Component { MirrorView {} } }
            LazyView { id: recordingView; shown: root.view === "recording"; sourceComponent: Component { RecordingView { restWidth: idleView.restWidth } } }
            LazyView { id: runErrorView; shown: root.view === "runerror"; sourceComponent: Component { RunErrorView {} } }
            LazyView { id: timerView; shown: root.view === "timer"; sourceComponent: Component { TimerView { restWidth: idleView.restWidth } } }
            LazyView { id: wifiView; shown: root.view === "wifi"; sourceComponent: Component { WifiView {} } }
            LazyView { id: btView; shown: root.view === "bluetooth"; sourceComponent: Component { BluetoothView {} } }
            LazyView { id: soundView; shown: root.view === "sound"; sourceComponent: Component { SoundView {} } }
            LazyView { id: trayMenuView; shown: root.view === "traymenu"; sourceComponent: Component { TrayMenuView {} } }
            LazyView { id: scheduleView; shown: root.view === "schedule"; sourceComponent: Component { ScheduleView {} } }
            LazyView { id: authView; shown: root.view === "auth"; sourceComponent: Component { AuthView {} } }
            LazyView { id: approvalView; shown: root.view === "approval"; sourceComponent: Component { ApprovalView {} } }
            ClaudeView { id: claudeView; shown: root.view === "claude"; restWidth: idleView.restWidth }
        }
    }

}

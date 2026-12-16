import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import qs.config
import qs.services
import qs.components
import qs.settings

View {
    id: v
    // Hover: clock, plus media controls whenever a player has a track (even paused).
    readonly property bool hasMedia: Media.player !== null && Media.title !== ""
    // Resting width (date + time). The playing pill is this plus Theme.mediaExtraWidth.
    readonly property real restWidth: Math.max(Theme.idleWidth, restRow.implicitWidth + 32)
    readonly property bool hasClaude: Claude.state !== ""
    readonly property bool showClaude: hasClaude || Claude.hasUsage
    readonly property real expandedWidth: hasMedia || showClaude || Countdown.active || Nvim.hasProblems ? 360 : 300
    wantW: expanded ? expandedWidth : restWidth
    wantH: expanded ? hoverCol.implicitHeight + 26 : Theme.restHeight

    SystemClock { id: clock; precision: SystemClock.Minutes }

    // ---- resting: date and time ----
    Row {
        id: restRow
        anchors.horizontalCenter: parent.horizontalCenter
        y: (Theme.restHeight - height) / 2   // stays in the top strip while the pill grows
        spacing: 0                           // gaps live inside each piece, so hidden ones leave none
        opacity: v.expanded ? 0 : 1
        // Fade out at once when opening; when closing, wait for the big clock to fade first.
        Behavior on opacity {
            SequentialAnimation {
                PauseAnimation { duration: restRow.opacity < 0.5 ? 140 : 0 }
                NumberAnimation { duration: Theme.motionFast }
            }
        }

        // The date dimmer than the time, with room between them, so the pill reads as the time
        UiLabel {
            mono: true          // beside the resting time (RestTime), in the same font
            anchors.verticalCenter: parent.verticalCenter
            rightPadding: 9
            text: Qt.formatDateTime(clock.date, "ddd d MMM")
            color: Theme.fgSoft
        }
        RestTime {
            id: restTime
            anchors.verticalCenter: parent.verticalCenter
            time: clock.date
        }
        // A work day: a briefcase and today's hours ("2–10:30"), until the shift ends
        Reveal {
            shown: Shifts.today !== null
            anchors.verticalCenter: parent.verticalCenter
            Row {
                height: restTime.implicitHeight
                leftPadding: 8
                spacing: 5
                WorkIcon { anchors.verticalCenter: parent.verticalCenter; size: Theme.iconMedium }
                UiLabel {
                    height: parent.height
                    verticalAlignment: Text.AlignVCenter
                    text: Shifts.today ? Shifts.short(Shifts.today.start) + "–" + Shifts.short(Shifts.today.end) : ""
                    color: Theme.fgSoft
                }
            }
        }
        // Neovim's errors and warnings show in the bubble beside the island (Bubble.qml)
    }

    ColumnLayout {
        id: hoverCol
        anchors.top: parent.top
        anchors.topMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter
        width: v.expandedWidth - 32       // fixed: gets clipped while shrinking, never squeezed
        spacing: 2
        // Text and icons a little whiter in the hover view. Only while it shows: hidden, the
        // effect would still redraw it all at every tick of what's inside (the agent spinner)
        layer.enabled: opacity > 0
        layer.effect: MultiEffect { brightness: 0.15 }
        opacity: v.expanded ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }

        UiLabel {
            Layout.alignment: Qt.AlignHCenter
            mono: true          // the big clock keeps the terminal font; the words around it use Geist
            text: Qt.formatDateTime(clock.date, Config.timeFormat)
            font.pixelSize: 30
            font.weight: Font.DemiBold
        }
        // The date, or the power buttons in its place (the ⏻ in the corner swaps them)
        Item {
            id: dateSlot
            Layout.fillWidth: true
            implicitHeight: dateLabel.implicitHeight + (62 - dateLabel.implicitHeight) * v.powerShown
            UiLabel {
                id: dateLabel
                anchors.horizontalCenter: parent.horizontalCenter
                // Room for the keyboard's ring, as the shift line has
                topPadding: 3; bottomPadding: 3; leftPadding: 8; rightPadding: 8
                opacity: 1 - v.powerShown
                visible: opacity > 0
                transform: Translate { y: v.powerShown * 8 }
                color: dateHover.hovered ? Theme.fg : Theme.fgDim
                Behavior on color { ColorAnimation { duration: Theme.motionQuick } }
                text: Qt.formatDateTime(clock.date, "dddd, d MMMM")
                // Click: the month, as a calendar (the schedule's month view)
                HoverHandler { id: dateHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: Shifts.showMonth() }
            }
            // ---- power: lock, sleep, log out, reboot, shut down (the last three ask twice) ----
            // The button under the pointer (or the keyboard) is highlighted and named underneath;
            // one waiting for its second press turns red and asks.
            Rectangle {
                id: powerBar
                width: parent.width
                height: 38
                anchors.top: parent.top
                anchors.topMargin: 3
                opacity: v.powerShown
                visible: opacity > 0
                enabled: v.powerOpen
                // slides down into place as the date slides away
                transform: Translate { y: (1 - v.powerShown) * -8 }
                radius: Theme.radiusLarge
                color: Theme.surface

                // The highlighted button: the one asking, else the one hovered / keyboard-selected
                readonly property string active: {
                    if (v.powerConfirm) return v.powerConfirm
                    if (barMouse.containsMouse) return powerIds[slot]
                    for (let i = 0; i < powerBtns.count; i++) {
                        const b = powerBtns.itemAt(i)
                        if (v.kbd && v.navItem?.item === b) return b.modelData
                    }
                    return ""
                }
                readonly property var powerIds: ["lock", "sleep", "logout", "reboot", "shutdown"]
                // Which button the pointer means: the bar cut into equal slots
                readonly property int slot: Math.max(0, Math.min(powerIds.length - 1,
                    Math.floor(barMouse.mouseX / width * powerIds.length)))
                readonly property real gap: 2
                readonly property real inner: width - 8 - gap * (powerBtns.count - 1)

                readonly property int activeIndex: powerIds.indexOf(active)
                readonly property real segW: inner / powerIds.length
                // Kept on the last button while fading out, so it doesn't jump on the way out.
                property Item hiItem: null
                onActiveIndexChanged: if (activeIndex >= 0) hiItem = powerBtns.itemAt(activeIndex)
                Rectangle {
                    id: powerHi
                    x: 4 + (powerBar.hiItem?.x ?? 0)
                    y: 4
                    width: powerBar.hiItem?.width ?? 0
                    height: parent.height - 8
                    radius: Theme.radiusMedium
                    opacity: powerBar.activeIndex >= 0 ? 1 : 0
                    color: v.powerConfirm ? Theme.dangerFill : Theme.selected
                    Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
                    Behavior on color { ColorAnimation { duration: Theme.motionQuick } }
                }

                Row {
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: powerBar.gap
                    Repeater {
                        id: powerBtns
                        model: powerBar.powerIds
                        Rectangle {
                            id: seg
                            required property string modelData
                            readonly property var cmd: Launcher.commands.find(c => c.id === modelData)
                            readonly property bool asking: v.powerConfirm === modelData
                            readonly property bool open: powerBar.active === modelData
                            width: powerBar.segW
                            height: parent.height
                            radius: Theme.radiusMedium
                            color: "transparent"
                            scale: barMouse.pressed && open ? 0.94 : 1
                            Behavior on scale { NumberAnimation { duration: Theme.motionQuick } }

                            Icon {
                                anchors.centerIn: parent
                                size: Theme.iconMedium
                                text: Theme.icons[seg.cmd?.icon ?? "power"]
                                color: seg.asking ? Theme.red : seg.open ? Theme.icon : Theme.iconMuted
                            }
                        }
                    }
                }
                MouseArea {
                    id: barMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: v.pressPower(powerBar.powerIds[powerBar.slot])
                }
            }
            // The highlighted button's name ("Reboot?" in red while it waits for the second press)
            UiLabel {
                anchors.top: powerBar.bottom
                anchors.topMargin: 4
                anchors.horizontalCenter: parent.horizontalCenter
                opacity: v.powerShown
                visible: opacity > 0
                readonly property var cmd: Launcher.commands.find(c => c.id === powerBar.active)
                text: !cmd ? "" : v.powerConfirm ? cmd.name + "?" : cmd.name
                color: v.powerConfirm ? Theme.red : Theme.fgDim
                font.pixelSize: Theme.fontSmall
            }
        }

        // ---- Work, under the date: on shift now, or the next one this week ----
        // Click it (or Enter on it, from the keyboard): the week's schedule
        Row {
            id: shiftLine
            readonly property var s: Shifts.current ?? Shifts.next
            visible: s !== null && (s === Shifts.current || s.start - Shifts.now < 7 * 86400000)
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 4
            spacing: 6
            padding: 3
            leftPadding: 6
            rightPadding: 6
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: Shifts.show() }
            WorkIcon { anchors.verticalCenter: parent.verticalCenter; size: Theme.iconMedium }
            UiLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: !parent.s ? ""
                    : parent.s === Shifts.current ? "On shift until " + Shifts.time(parent.s.end)
                    : "Shift " + Shifts.day(parent.s.start).replace(/^(Today|Tomorrow)$/, l => l.toLowerCase()) + "  ·  " + Shifts.range(parent.s)
                color: Theme.fgDim
                font.pixelSize: Theme.fontLabel
            }
        }

        // Notification count (Enter or a click: go through them, X there clears them all). The shortcuts are on SUPER+/ (or "shortcuts" in
        // the launcher).
        Row {
            visible: Notifs.count > 0
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 6
            spacing: 6

        Rectangle {
            id: notifChip
            visible: Notifs.count > 0
            implicitWidth: notifRow.implicitWidth + 20
            implicitHeight: 24
            radius: 12
            color: notifMouse.containsMouse ? Theme.surfaceHover : Theme.surface
            Behavior on color { ColorAnimation { duration: Theme.motionQuick } }

            Row {
                id: notifRow
                anchors.centerIn: parent
                spacing: 6
                Icon { size: Theme.iconSmall; text: Theme.icons.bell }
                UiLabel {
                    text: `${Notifs.count} notification${Notifs.count > 1 ? "s" : ""}`
                    font.pixelSize: Theme.fontLabel
                }
            }
            MouseArea {
                id: notifMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: IslandState.browseNotifs()
            }
        }

        }

        // GitHub, only while something needs you: reviews waiting, unread notifications.
        // Click: the review (or all of them), else the inbox
        Rectangle {
            visible: Github.needsYou
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 6
            implicitWidth: ghRow.implicitWidth + 20
            implicitHeight: 24
            radius: 12
            color: ghMouse.containsMouse ? Theme.surfaceHover : Theme.surface
            Behavior on color { ColorAnimation { duration: Theme.motionQuick } }
            Row {
                id: ghRow
                anchors.centerIn: parent
                spacing: 6
                Icon { size: Theme.iconSmall; text: Theme.icons.github; color: Github.reviews > 0 ? Theme.accentLight : Theme.icon }
                UiLabel { text: Github.summary; font.pixelSize: Theme.fontLabel }
            }
            MouseArea {
                id: ghMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Github.openIt()
            }
        }

        // ---- battery + wifi tiles ----
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 12
            spacing: 8

            Tile {
                id: batteryTile
                visible: Battery.available
                icon: Theme.batteryIcon(Battery.percent, Battery.charging)
                iconColor: Battery.charging ? Theme.icon
                         : Battery.percent <= Config.lowBattery ? Theme.red : Theme.icon
                title: Battery.percent + "%"
                // The power mode, when there's one to switch (the icon tells charging), else the state.
                // Plugged in at the charge limit it's neither charging nor on battery.
                readonly property bool switches: Power.hasProfiles && Power.profiles.length > 1
                readonly property string charge: Battery.charging ? "Charging" : Battery.full ? "Full"
                    : Battery.pluggedIn ? "Plugged in" : "On battery"
                subtitle: switches && Power.profile
                    ? Power.profileName(Power.profile) + (Battery.charging ? " · Charging" : "")
                    : charge
                progress: Battery.percent / 100
                progressColor: iconColor
                // Click: the next power mode (Saver, Balanced, Performance)
                MouseArea {
                    anchors.fill: parent
                    enabled: batteryTile.switches
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Power.cycleProfile()
                }
            }
            Tile {
                id: wifiTile
                icon: Network.type === "ethernet" ? Theme.icons.ethernet
                    : Network.type === "wifi" ? Theme.wifiIcon(Network.strength)
                    : Theme.icons.wifiOff
                iconColor: Network.connected ? Theme.icon : Theme.fgDim
                title: Network.connected ? Network.name : "Offline"
                subtitle: Network.type === "wifi" ? `Wi-Fi · ${Network.strength}%`
                        : Network.type === "ethernet" ? "Ethernet" : "No connection"
                progress: Network.type === "wifi" ? Network.strength / 100 : -1
                // Click: pick a Wi-Fi network
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { IslandState.collapse(); Wifi.show() }
                }
                progressColor: Theme.accent
            }
        }

        // ---- bluetooth + sound tiles ----
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 8
            spacing: 8

            Tile {
                id: btTile
                readonly property var dev: Bt.connected[0] ?? null
                icon: !Bt.enabled ? Theme.icons.btOff : dev ? Theme.icons.btConnected : Theme.icons.bt
                // Blue while a device is connected, grey otherwise
                iconColor: dev ? Theme.blue : Theme.fgDim
                title: dev ? Bt.label(dev) : "Bluetooth"
                subtitle: !Bt.available ? "Not available" : !Bt.enabled ? "Off"
                        : dev ? (Bt.connected.length > 1 ? `+${Bt.connected.length - 1} more` : "Connected")
                        : "No device"
                progress: dev?.batteryAvailable ? dev.battery : -1
                progressColor: Theme.accent
                // Click: pick a device
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { IslandState.collapse(); Bt.show() }
                }
            }
            Tile {
                id: soundTile
                icon: Audio.muted ? Theme.icons.volMute : Sound.output ? Sound.icon(Sound.output) : Theme.icons.volMute
                iconColor: Audio.muted ? Theme.fgDim : Theme.icon
                title: Sound.output ? Sound.shortLabel(Sound.output) : "No output"
                subtitle: Audio.muted ? "Muted" : `Volume ${Math.round(Audio.volume * 100)}%`
                progress: Audio.muted ? -1 : Audio.volume
                progressColor: Theme.fg
                // Click: pick the speaker, headphones or microphone
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { IslandState.collapse(); Sound.show() }
                }
            }
        }

        // ---- tray: apps running in the background ----
        // Click an icon to open the app, right-click for its menu; the name shows on the right
        Rectangle {
            id: trayRow
            visible: Tray.items.length > 0
            Layout.fillWidth: true
            Layout.topMargin: 8
            implicitHeight: 40
            radius: Theme.radiusLarge
            color: Theme.surface
            property var hovered: null
            // The app under the pointer, or the keyboard's
            readonly property var named: hovered ?? (v.kbd ? v.navItem?.item?.trayItem : null) ?? null

            Row {
                id: trayIcons
                anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
                spacing: 2
                Repeater {
                    id: trayBtns
                    model: Tray.items
                    Rectangle {
                        id: trayBtn
                        required property var modelData
                        readonly property var trayItem: modelData
                        implicitWidth: 30; implicitHeight: 30; radius: Theme.radiusMedium
                        color: trayMouse.containsMouse ? Theme.hover : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.motionQuick } }
                        scale: trayMouse.pressed ? 0.88 : 1
                        Behavior on scale { NumberAnimation { duration: Theme.motionQuick } }
                        IconImage { anchors.centerIn: parent; implicitSize: 18; source: trayBtn.modelData.icon }
                        // An app asking for attention gets a dot
                        Rectangle {
                            visible: trayBtn.modelData.status === Status.NeedsAttention
                            anchors { right: parent.right; top: parent.top; margins: 3 }
                            width: 6; height: 6; radius: 3
                            color: Theme.accentLight
                        }
                        MouseArea {
                            id: trayMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onEntered: trayRow.hovered = trayBtn.modelData
                            onExited: if (trayRow.hovered === trayBtn.modelData) trayRow.hovered = null
                            onClicked: e => {
                                if (e.button === Qt.RightButton) Tray.showMenu(trayBtn.modelData)
                                else if (e.button === Qt.MiddleButton) trayBtn.modelData.secondaryActivate()
                                else Tray.activate(trayBtn.modelData)
                            }
                            onWheel: w => trayBtn.modelData.scroll(w.angleDelta.y / 120, false)
                        }
                    }
                }
            }
            UiLabel {
                anchors { left: trayIcons.right; right: parent.right; leftMargin: 10; rightMargin: 14; verticalCenter: parent.verticalCenter }
                horizontalAlignment: Text.AlignRight
                text: trayRow.named ? Tray.label(trayRow.named) : ""
                color: Theme.fgDim
                font.pixelSize: Theme.fontSmall
                elide: Text.ElideRight
            }
        }

        // ---- media row ----
        Rectangle {
            visible: v.hasMedia
            Layout.fillWidth: true
            Layout.topMargin: 8
            implicitHeight: mediaCol.implicitHeight + 16
            radius: Theme.radiusLarge
            color: Theme.surface

            ColumnLayout {
                id: mediaCol
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6

            RowLayout {
                id: mediaRow
                Layout.fillWidth: true
                spacing: 10

                // The cover, with the website's icon on its corner when a browser plays
                // (in its place, when there's no cover)
                Item {
                    implicitWidth: 40
                    implicitHeight: 40
                    ClippingRectangle {
                        anchors.fill: parent
                        radius: Theme.radiusMedium
                        color: Theme.surface
                        Image {
                            id: idleArt
                            anchors.fill: parent
                            source: Media.artUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 96
                            sourceSize.height: 96
                        }
                        Icon {
                            anchors.centerIn: parent
                            visible: idleArt.status !== Image.Ready && siteBadge.status !== Image.Ready
                            text: Theme.icons.music
                            color: Theme.icon
                        }
                    }
                    Rectangle {
                        readonly property bool onCover: idleArt.status === Image.Ready
                        visible: siteBadge.status === Image.Ready
                        // On the corner, hanging over the edge a little; or centred, bigger
                        width: onCover ? 18 : 24; height: width
                        x: onCover ? parent.width - width + 5 : (parent.width - width) / 2
                        y: onCover ? parent.height - height + 5 : (parent.height - height) / 2
                        radius: Theme.radiusSmall
                        color: onCover ? Theme.popover : "transparent"
                        Image {
                            id: siteBadge
                            anchors.centerIn: parent
                            width: parent.onCover ? 12 : 22; height: width
                            source: Media.siteIcon
                            sourceSize.width: 48
                            sourceSize.height: 48
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                            asynchronous: true
                        }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    UiLabel { Layout.fillWidth: true; text: Media.title; font.weight: Font.DemiBold }
                    UiLabel {
                        Layout.fillWidth: true
                        text: Media.artist || (Media.player?.identity ?? "")
                        color: Theme.fgDim
                        font.pixelSize: Theme.fontSmall
                    }
                }
                IconButton { id: prevBtn; icon: Theme.icons.prev; iconSize: Theme.iconMedium; onClicked: Media.previous() }
                IconButton { id: playBtn; icon: Media.playing ? Theme.icons.pause : Theme.icons.play; iconSize: Theme.iconXLarge; onClicked: Media.toggle() }
                IconButton { id: nextBtn; icon: Theme.icons.next; iconSize: Theme.iconMedium; onClicked: Media.next() }
            }

            // Seek bar
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                Layout.rightMargin: 4
                visible: Media.length > 0
                spacing: 8
                UiLabel { mono: true; text: v.fmt(Media.position); color: Theme.fgDim; font.pixelSize: Theme.fontSmall }
                Track {
                    Layout.fillWidth: true
                    implicitHeight: 4
                    value: Media.length > 0 ? Media.shownPosition / Media.length : 0
                    interactive: Media.player?.canSeek ?? false
                    onMoved: val => Media.seek(val)
                }
                UiLabel { mono: true; text: v.fmt(Media.length); color: Theme.fgDim; font.pixelSize: Theme.fontSmall }
            }
            }
        }

        // ---- Timer: time left, progress, and controls ----
        Rectangle {
            visible: Countdown.active
            Layout.fillWidth: true
            Layout.topMargin: 8
            implicitHeight: timerCol.implicitHeight + 22
            radius: Theme.radiusLarge
            color: Theme.surface

            ColumnLayout {
                id: timerCol
                anchors { fill: parent; margins: 11; leftMargin: 14; rightMargin: 14 }
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Icon {
                        text: Theme.icons.timer
                        size: Theme.iconLarge
                        color: Theme.icon
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        UiLabel { Layout.fillWidth: true; text: Countdown.label; font.weight: Font.DemiBold; elide: Text.ElideRight }
                        UiLabel {
                            Layout.fillWidth: true
                            text: (Countdown.pomodoro ? "Pomodoro · round " + Countdown.round + "  ·  " : "")
                                  + Countdown.describe(Countdown.total) + (Countdown.paused ? "  ·  paused" : "")
                            color: Theme.fgDim
                            font.pixelSize: Theme.fontSmall
                            elide: Text.ElideRight
                        }
                    }
                    UiLabel {
                        text: Countdown.clock(Countdown.left)
                        font.pixelSize: 24
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                    }
                }
                Track {
                    Layout.fillWidth: true
                    implicitHeight: 4
                    interactive: false
                    value: Countdown.progress
                    fill: Theme.accentLight
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        // Fixed list; the pause button reads the state itself so it updates in place
                        id: timerBtns
                        model: ["add", "toggle", "cancel"]
                        Rectangle {
                            required property string modelData
                            readonly property bool main: modelData === "toggle"
                            Layout.fillWidth: true
                            implicitHeight: 28
                            radius: 14
                            color: main ? (btn.containsMouse ? Qt.lighter(Theme.accent, 1.15) : Theme.accent)
                                                  : (btn.containsMouse ? Theme.surfaceHover : Theme.surface)
                            Row {
                                anchors.centerIn: parent
                                spacing: 5
                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    size: Theme.iconSmall
                                    text: modelData === "add" ? Theme.icons.plus : modelData === "cancel" ? Theme.icons.stop
                                        : Countdown.paused ? Theme.icons.play : Theme.icons.pause
                                }
                                UiLabel {
                                    anchors.verticalCenter: parent.verticalCenter
                                    font.pixelSize: Theme.fontLabel
                                    text: modelData === "add" ? "+1 min" : modelData === "cancel" ? "Cancel"
                                        : Countdown.paused ? "Resume" : "Pause"
                                }
                            }
                            MouseArea {
                                id: btn
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: modelData === "add" ? Countdown.add(60)
                                         : modelData === "cancel" ? Countdown.cancel() : Countdown.toggle()
                            }
                        }
                    }
                }
            }
        }

        // ---- Neovim diagnostics: counts, and the first few; click one to go to it ----
        Rectangle {
            id: diagCard
            visible: Nvim.hasProblems
            Layout.fillWidth: true
            Layout.topMargin: 8
            implicitHeight: diagCol.implicitHeight + 18
            radius: Theme.radiusLarge
            color: Theme.surface

            ColumnLayout {
                id: diagCol
                anchors { fill: parent; margins: 9; leftMargin: 12; rightMargin: 10 }
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 2
                    spacing: 10
                    // The language of the top problem's file
                    IconBox { icon: Theme.lang(Nvim.items[0]?.file)?.icon ?? Theme.icons.code }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        UiLabel {
                            Layout.fillWidth: true
                            text: Nvim.current?.project ?? ""
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        UiLabel {
                            Layout.fillWidth: true
                            text: [Nvim.errors > 0 ? Nvim.errors + (Nvim.errors > 1 ? " errors" : " error") : "",
                                   Nvim.warnings > 0 ? Nvim.warnings + (Nvim.warnings > 1 ? " warnings" : " warning") : ""]
                                  .filter(s => s).join(" · ") + "  ·  Neovim"
                            color: Theme.fgDim
                            font.pixelSize: Theme.fontSmall
                            elide: Text.ElideRight
                        }
                    }
                }
                Repeater {
                    id: diagItems
                    model: Nvim.items.slice(0, 3)
                    Rectangle {
                        id: diagRow
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: diagText.implicitHeight + 8
                        radius: Theme.radiusMedium
                        color: diagMouse.containsMouse ? Theme.surfaceHover : Theme.sunken
                        RowLayout {
                            id: diagText
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 8; rightMargin: 8 }
                            spacing: 6
                            Icon {
                                text: diagRow.modelData.sev === "error" ? Theme.icons.diagError : Theme.icons.diagWarn
                                size: Theme.iconSmall
                                color: diagRow.modelData.sev === "error" ? Theme.red : Theme.warning
                            }
                            Icon {
                                readonly property var lang: Theme.lang(diagRow.modelData.file)
                                visible: !!lang
                                text: lang?.icon ?? ""
                                size: Theme.iconSmall
                                color: Theme.icon
                            }
                            // Where: bright when it's another file than the one you're in, with
                            // its folder when another problem is in a different file of that name
                            Text {
                                readonly property var parts: diagRow.modelData.rel.split("/")
                                readonly property bool clash: Nvim.items.some(o => o.file !== diagRow.modelData.file
                                    && o.rel.split("/").pop() === parts[parts.length - 1])
                                text: parts.slice(clash && parts.length > 1 ? -2 : -1).join("/") + ":" + diagRow.modelData.line
                                color: diagRow.modelData.cur ? Theme.fgDim : Theme.fg
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSmall
                                Layout.maximumWidth: diagText.width / 2
                                elide: Text.ElideMiddle
                            }
                            Text {
                                Layout.fillWidth: true
                                text: diagRow.modelData.msg
                                color: Theme.fgDim
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSmall
                                elide: Text.ElideRight
                            }
                        }
                        MouseArea {
                            id: diagMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { IslandState.collapse(); Nvim.jump(diagRow.modelData) }
                        }
                    }
                }
            }
        }

        // ---- scripts/run: the program, running or not, its last error, and what it printed ----
        Rectangle {
            id: gameCard
            visible: Runner.name !== "" && (Runner.running || Runner.error !== null || Runner.lines.length > 0)
            Layout.fillWidth: true
            Layout.topMargin: 8
            implicitHeight: gameCol.implicitHeight + 20
            radius: Theme.radiusLarge
            color: Theme.surface

            ColumnLayout {
                id: gameCol
                anchors { fill: parent; margins: 10; leftMargin: 12; rightMargin: 10 }
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    // After an error, the language it happened in
                    IconBox {
                        icon: (Runner.error ? Theme.lang(Runner.error.file)?.icon : null)
                              ?? (Runner.isGame ? Theme.icons.game : Theme.icons.console)
                        iconColor: Runner.error ? Theme.red : Runner.running ? Theme.icon : Theme.fgDim
                        color: Runner.error ? Theme.dangerFill : Theme.surface
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        UiLabel { Layout.fillWidth: true; text: Runner.name; font.weight: Font.DemiBold; elide: Text.ElideRight }
                        UiLabel {
                            Layout.fillWidth: true
                            text: Runner.error ? "Failed · " + (Runner.error.rel ? Runner.error.rel + ":" + Runner.error.line : Runner.kind || "error")
                                : (Runner.kind ? Runner.kind + " · " : "") + (Runner.running ? "running" : "finished")
                            color: Runner.error ? Theme.red : Theme.fgDim
                            font.pixelSize: Theme.fontSmall
                            elide: Text.ElideRight
                        }
                    }
                    Repeater {
                        id: gameBtns
                        // Go to the error (when there is one), restart, stop (while running)
                        model: ["jump", "restart", "stop"]
                        IconButton {
                            required property string modelData
                            visible: modelData === "jump" ? !!Runner.error?.file : modelData === "stop" ? Runner.running : true
                            icon: modelData === "jump" ? Theme.icons.code : modelData === "restart" ? Theme.icons.restart : Theme.icons.stop
                            iconSize: Theme.iconMedium
                            onClicked: modelData === "jump" ? (IslandState.collapse(), Runner.jump()) : modelData === "restart" ? Runner.restart() : Runner.stop()
                        }
                    }
                }
                // The last few things it printed
                Rectangle {
                    visible: Runner.lines.length > 0
                    Layout.fillWidth: true
                    implicitHeight: printed.implicitHeight + 10
                    radius: Theme.radiusMedium
                    color: Theme.sunken
                    Text {
                        id: printed
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 8; rightMargin: 8 }
                        text: Runner.lines.slice(-4).join("\n")
                        color: Theme.fgDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontCaption
                        elide: Text.ElideRight
                        maximumLineCount: 4
                    }
                }
            }
        }

        // ---- Claude Code: what it's doing, recent steps; click to jump to its terminal ----
        Rectangle {
            id: claudeCard
            visible: v.showClaude
            Layout.fillWidth: true
            Layout.topMargin: 8
            implicitHeight: claudeCol.implicitHeight + 18
            radius: Theme.radiusLarge
            color: claudeMouse.containsMouse ? Theme.surfaceHover : Theme.surface

            ColumnLayout {
                id: claudeCol
                anchors.fill: parent
                anchors.margins: 9
                anchors.leftMargin: 12
                spacing: 5

                RowLayout {
                    visible: v.hasClaude
                    Layout.fillWidth: true
                    spacing: 10
                    // Fixed box: the spinner's characters come from fonts of different heights,
                    // and must not resize the card as they change.
                    Item {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        Layout.alignment: Qt.AlignVCenter
                        Text {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: 1
                            text: Claude.spark
                            color: Theme.icon
                            font.pixelSize: Theme.iconMedium
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        UiLabel {
                            Layout.fillWidth: true
                            text: Claude.label
                            color: Claude.state === "waiting" ? Theme.accentLight : Theme.fg
                            font.weight: Font.DemiBold
                        }
                        UiLabel {
                            Layout.fillWidth: true
                            text: Claude.agentName + "  ·  " + (Claude.project || "session") + "  ·  " + Claude.fmt(Claude.elapsed)
                            color: Theme.fgDim
                            font.pixelSize: Theme.fontSmall
                        }
                    }
                    Icon {
                        text: Theme.icons.open
                        size: Theme.iconMedium
                        color: claudeMouse.containsMouse ? Theme.icon : Theme.iconMuted
                    }
                }
                Repeater {
                    model: v.hasClaude ? Claude.recent : []
                    UiLabel {
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.leftMargin: 26
                        text: (modelData.startsWith("Failed") ? "✕  " : "✓  ") + modelData
                        color: modelData.startsWith("Failed") ? Theme.red : Theme.fgDim
                        font.pixelSize: Theme.fontSmall
                    }
                }

                // Title when Claude isn't working (the status row above is hidden then)
                UiLabel {
                    visible: !v.hasClaude
                    text: "✻  Claude usage"
                    color: Theme.accentLight
                    font.pixelSize: Theme.fontSmall
                    font.weight: Font.DemiBold
                }
                Repeater {
                    model: [
                        { name: "Session", pct: Claude.sessionPct, reset: Claude.sessionReset },
                        { name: "Week", pct: Claude.weekPct, reset: Claude.weekReset }
                    ]
                    RowLayout {
                        required property var modelData
                        visible: modelData.pct >= 0
                        Layout.fillWidth: true
                        Layout.topMargin: v.hasClaude && index === 0 ? 4 : 0
                        required property int index
                        spacing: 8
                        UiLabel {
                            Layout.preferredWidth: 52
                            text: modelData.name
                            color: Theme.fgDim
                            font.pixelSize: Theme.fontSmall
                        }
                        Track {
                            Layout.fillWidth: true
                            implicitHeight: 4
                            interactive: false
                            value: modelData.pct / 100
                            fill: modelData.pct >= 95 ? Theme.red : modelData.pct >= 80 ? Theme.orange : Theme.accent
                        }
                        UiLabel {
                            text: Math.round(modelData.pct) + "%"
                            font.pixelSize: Theme.fontSmall
                            font.weight: Font.DemiBold
                        }
                        // When the window resets
                        Row {
                            visible: modelData.reset > 0
                            spacing: 3
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Theme.icons.resets
                                size: Theme.iconSmall
                                color: Theme.icon
                            }
                            UiLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Claude.resetText(modelData.reset)
                                color: Theme.fgDim
                                font.pixelSize: Theme.fontSmall
                            }
                        }
                    }
                }
            }
            MouseArea {
                id: claudeMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                enabled: v.hasClaude      // jump to the terminal only while Claude is working
                onClicked: { IslandState.collapse(); Claude.jump() }
            }
        }

    }

    // ⏻ in the top-right corner: shows the power buttons in place of the date
    IconButton {
        id: powerToggle
        x: hoverCol.x + hoverCol.width - width + 4
        y: hoverCol.y + 4
        opacity: hoverCol.opacity
        visible: opacity > 0
        icon: v.powerOpen ? Theme.icons.close : Theme.icons.power
        iconSize: Theme.iconMedium
        iconColor: Theme.icon
        color: v.powerOpen ? Theme.surface : "transparent"
        onClicked: v.togglePower()
    }
    property bool powerOpen: false
    property real powerShown: powerOpen ? 1 : 0     // 0 → 1 as the buttons come in
    Behavior on powerShown { NumberAnimation { duration: Theme.motionMedium; easing.type: Theme.easeBoth } }
    function togglePower() {
        powerOpen = !powerOpen
        powerConfirm = ""
        if (powerOpen && kbd) { navRow = 1; navCol = 0; powerCol = 0; hold() }   // straight onto the buttons
    }

    // Power buttons: lock and sleep at once; log out, reboot and shut down on a second press
    property string powerConfirm: ""
    function pressPower(id) {
        const c = Launcher.commands.find(x => x.id === id)
        if (!c) return
        if (c.confirm && powerConfirm !== id) { powerConfirm = id; powerConfirmReset.restart(); return }
        powerConfirm = ""
        IslandState.collapse()
        Launcher.runCommand(c)
    }
    Timer { id: powerConfirmReset; interval: 4000; onTriggered: v.powerConfirm = "" }
    onExpandedChanged: if (!expanded) { powerConfirm = ""; powerOpen = false }

    function fmt(s) {
        s = Math.max(0, Math.floor(s))
        const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, sec = String(s % 60).padStart(2, "0")
        return h > 0 ? `${h}:${String(m).padStart(2, "0")}:${sec}` : `${m}:${sec}`
    }

    // ---- keyboard: SUPER+D opens this with focus; h/j/k/l (or arrows) move, Enter/Space
    // presses, Esc or SUPER+D closes. Rows are rebuilt from what's showing. ----
    readonly property bool kbd: IslandState.dashboard
    property int navRow: 0
    property int navCol: 0
    readonly property var navRows: {
        const rows = []
        rows.push([{ item: powerToggle, press: () => v.togglePower() }])
        if (v.powerOpen) {
            const power = []
            for (let i = 0; i < powerBtns.count; i++) {
                const b = powerBtns.itemAt(i)
                if (b) power.push({ item: b, press: () => v.pressPower(b.modelData) })
            }
            rows.push(power)
        }
        // The date (Enter: the month); not while the power buttons stand in its place. Focus
        // still starts below it (rows.top)
        if (!v.powerOpen) rows.push([{ item: dateLabel, press: () => { IslandState.collapse(); Shifts.showMonth() } }])
        rows.top = rows.length
        if (shiftLine.visible) rows.push([{ item: shiftLine, press: () => { IslandState.collapse(); Shifts.show() } }])
        // The chip row: notifications (Enter goes through them)
        const chips = []
        if (Notifs.count > 0) chips.push({ item: notifChip, press: () => IslandState.browseNotifs() })
        if (chips.length) rows.push(chips)
        // The battery tile steps the power mode; the Wi-Fi tile opens the network picker
        const r = []
        if (batteryTile.visible && batteryTile.switches) r.push({ item: batteryTile, press: () => Power.cycleProfile() })
        r.push({ item: wifiTile, press: () => { IslandState.collapse(); Wifi.show() } })
        rows.push(r)
        rows.push([{ item: btTile, press: () => { IslandState.collapse(); Bt.show() } },
                   { item: soundTile, press: () => { IslandState.collapse(); Sound.show() } }])
        // Tray icons: Enter opens the app's menu (where "Open" usually is), or the app if it has none
        if (Tray.items.length) {
            const t = []
            for (let i = 0; i < trayBtns.count; i++) {
                const b = trayBtns.itemAt(i)
                if (b) t.push({ item: b, press: () => b.trayItem.hasMenu ? Tray.showMenu(b.trayItem) : Tray.activate(b.trayItem) })
            }
            if (t.length) rows.push(t)
        }
        rows.media = rows.length
        if (v.hasMedia) rows.push([
            { item: prevBtn, press: () => Media.previous() },
            { item: playBtn, press: () => Media.toggle() },
            { item: nextBtn, press: () => Media.next() }])
        rows.timer = rows.length
        if (Countdown.active) rows.push([
            { item: timerBtns.itemAt(0), press: () => Countdown.add(60) },
            { item: timerBtns.itemAt(1), press: () => Countdown.toggle() },
            { item: timerBtns.itemAt(2), press: () => Countdown.cancel() }])
        if (diagCard.visible)
            for (let i = 0; i < diagItems.count; i++) {
                const it = Nvim.items[i]
                rows.push([{ item: diagItems.itemAt(i), press: () => { IslandState.collapse(); Nvim.jump(it) } }])
            }
        if (gameCard.visible) {
            const g = []
            if (Runner.error?.file) g.push({ item: gameBtns.itemAt(0), press: () => { IslandState.collapse(); Runner.jump() } })
            g.push({ item: gameBtns.itemAt(1), press: () => Runner.restart() })
            if (Runner.running) g.push({ item: gameBtns.itemAt(2), press: () => Runner.stop() })
            rows.push(g)
        }
        if (v.hasClaude) rows.push([{ item: claudeCard, press: () => { IslandState.collapse(); Claude.jump() } }])
        return rows
    }
    readonly property var navItem: navRows[navRow]?.[navCol] ?? null
    // The power button you were on, to come back to after going up to ⏻
    property int powerCol: 0
    readonly property bool onPowerRow: powerOpen && navRow === 1

    function navMove(dRow, dCol) {
        if (!navRows.length) return
        if (dRow) {
            if (onPowerRow) powerCol = navCol
            navRow = Math.max(0, Math.min(navRows.length - 1, navRow + dRow))
            navCol = onPowerRow ? powerCol : Math.min(navCol, navRows[navRow].length - 1)
        } else {
            navCol = Math.max(0, Math.min((navRows[navRow]?.length ?? 1) - 1, navCol + dCol))
        }
        hold()
    }
    onKbdChanged: if (kbd) {
        // Start on the row with the most to do: timer, then media, then the top
        const want = Countdown.active ? navRows.timer : v.hasMedia ? navRows.media : navRows.top
        navRow = Math.max(0, Math.min(want, navRows.length - 1))
        navCol = navRows[navRow]?.length === 3 ? 1 : 0    // media/timer: the middle button
        hold()
        keys.forceActiveFocus()
    }
    // The control the ring is on. Rows come and go above it (a notification, the tray filling in,
    // the shift line): stay on the same control, not the same row number.
    property Item heldItem: null
    function hold() { heldItem = navRows[navRow]?.[navCol]?.item ?? null }
    onNavRowsChanged: {
        for (let r = 0; r < navRows.length; r++) {
            const c = navRows[r].findIndex(e => e.item === heldItem)
            if (heldItem && c >= 0) { navRow = r; navCol = c; return }
        }
        navRow = Math.min(navRow, Math.max(0, navRows.length - 1))
        navMove(0, 0)
    }

    function navKey(name) {
        if (!kbd) return false
        if (name === "esc" && powerConfirm) powerConfirm = ""   // a command waiting for its second press first
        else if (name === "esc" && powerOpen) { powerOpen = false; navRow = 0; navCol = 0; hold() }   // then the buttons
        else if (name === "esc") IslandState.collapse()   // closes it under the pointer too
        else if (name === "j") navMove(1, 0)
        else if (name === "k") navMove(-1, 0)
        else if (name === "h") navMove(0, -1)
        else if (name === "l") navMove(0, 1)
        else if (name === "enter") navItem?.press()
        else return false
        return true
    }
    Connections { target: IslandState; function onNavKey(name) { v.navKey(name) } }
    Item {
        id: keys
        focus: v.kbd
        readonly property var names: ({
            [Qt.Key_Escape]: "esc", [Qt.Key_J]: "j", [Qt.Key_Down]: "j", [Qt.Key_K]: "k", [Qt.Key_Up]: "k",
            [Qt.Key_H]: "h", [Qt.Key_Left]: "h", [Qt.Key_L]: "l", [Qt.Key_Right]: "l",
            [Qt.Key_Return]: "enter", [Qt.Key_Enter]: "enter", [Qt.Key_Space]: "enter"
        })
        Keys.onPressed: event => { event.accepted = v.navKey(names[event.key] ?? "") }
    }

    // Focus ring around the selected control
    Rectangle {
        id: ring
        visible: v.kbd && v.expanded && !!v.navItem?.item
        readonly property rect box: {
            const it = v.navItem?.item
            // re-read when the layout moves (the pill grows as it opens, the power bar slides in)
            v.width; v.height; hoverCol.y; it?.x; v.powerShown
            return it ? it.mapToItem(v, 0, 0, it.width, it.height) : Qt.rect(0, 0, 0, 0)
        }
        x: box.x - 3; y: box.y - 3
        width: box.width + 6; height: box.height + 6
        radius: Math.min(height / 2, 17)
        color: "transparent"
        border.width: Theme.focusWidth
        border.color: Theme.focusRing
        // While the power bar slides in or out, stick to the moving controls instead of trailing them
        readonly property bool sliding: v.powerShown > 0 && v.powerShown < 1
        Behavior on x { enabled: !ring.sliding; NumberAnimation { duration: Theme.motionFast; easing.type: Theme.ease } }
        Behavior on y { enabled: !ring.sliding; NumberAnimation { duration: Theme.motionFast; easing.type: Theme.ease } }
        Behavior on width { enabled: !ring.sliding; NumberAnimation { duration: Theme.motionFast; easing.type: Theme.ease } }
        Behavior on height { enabled: !ring.sliding; NumberAnimation { duration: Theme.motionFast; easing.type: Theme.ease } }
    }
}

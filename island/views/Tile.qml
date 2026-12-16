import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.settings

// A small status card in the island's hover view (same style as the media row).
Rectangle {
    id: tile
    property string icon: ""
    property color iconColor: Theme.icon
    property string title: ""
    property string subtitle: ""
    property real progress: -1          // 0..1, or -1 for no bar
    property color progressColor: Theme.fg

    Layout.fillWidth: true
    Layout.preferredWidth: 1            // equal widths when side by side
    implicitHeight: 56
    radius: Theme.radiusLarge
    color: Theme.surface

    RowLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 10

        Rectangle {
            implicitWidth: 34
            implicitHeight: 34
            radius: Theme.radiusMedium
            color: Theme.surface
            Icon {
                anchors.centerIn: parent
                size: Theme.iconLarge
                text: tile.icon
                color: tile.iconColor
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            UiLabel {
                Layout.fillWidth: true
                text: tile.title
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            UiLabel {
                Layout.fillWidth: true
                text: tile.subtitle
                elide: Text.ElideRight
                color: Theme.fgDim
                font.pixelSize: Theme.fontSmall
            }
            Track {
                visible: tile.progress >= 0
                Layout.fillWidth: true
                Layout.topMargin: 2
                implicitHeight: 3
                interactive: false
                value: tile.progress
                fill: tile.progressColor
            }
        }
    }
}

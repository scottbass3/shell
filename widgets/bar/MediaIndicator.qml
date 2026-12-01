import QtQuick
import "../../theme"
import "../../services"

// Media group for the bar: the audio spectrum (any sound, calls included) and,
// when an MPRIS player is there, its track title and a play/pause button.
// Hovering the title opens the dashboard on its media tab.
// Settings → Bar → Widgets: "Audio visualizer" and "Media mini indicator".
Item {
    id: root

    property var barScreen: null

    readonly property bool _mediaOn: SettingsService.get("bar.widgets.media", false)
    readonly property bool _track:   _mediaOn && MprisService.hasPlayer

    // Other items bind to this, not to `visible` (see Updates.qml).
    readonly property bool shown: _viz.visible || _track
    visible: shown

    // Hidden under the cursor, the HoverHandler may never report the exit, which
    // would leave the dashboard open.
    onShownChanged: {
        if (shown || !_hover.hovered) return
        PopoutService.widgetHovered = false
        if (PopoutService.currentName === "dashboard"
            && PopoutService.anchorScreen?.name === root.barScreen?.name) PopoutService.close()
    }

    implicitWidth:  _row.implicitWidth
    implicitHeight: Math.max(_viz.implicitHeight, _title.implicitHeight)

    Row {
        id: _row
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        AudioVisualizer { id: _viz; anchors.verticalCenter: parent.verticalCenter }

        Text {
            id: _title
            visible: root._track
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 180)
            elide: Text.ElideRight
            text: MprisService.title || MprisService.label(MprisService.active)
            color: _hover.hovered ? ThemeManager.primary : ThemeManager.onSurface
            opacity: MprisService.playing ? 1 : 0.6
            font.family: ThemeManager.fontFamily
            font.pixelSize: ThemeManager.fontSizeSm
            font.weight: Font.Medium

            Behavior on color { ColorAnimation { duration: 120 } }

            HoverHandler {
                id: _hover
                onHoveredChanged: {
                    if (hovered) {
                        // Centred like when the clock opens it: PopoutService
                        // remembers the last position per panel, so opening it
                        // here would move the clock's dashboard too.
                        const win = root.Window.window
                        PopoutService.open("dashboard", win ? win.width / 2 : root.mapToItem(null, root.width / 2, 0).x, root.barScreen)
                        // After open(), so the dashboard on this screen picks it up.
                        PopoutService.dashboardTab = "media"
                        PopoutService.widgetHovered = true
                    } else {
                        PopoutService.widgetHovered = false
                    }
                }
            }
        }

        Text {
            visible: root._track
            anchors.verticalCenter: parent.verticalCenter
            text: MprisService.playing ? "󰏤" : "󰐊"
            color: _ppMa.containsMouse ? ThemeManager.primary : ThemeManager.onSurface
            font.family: ThemeManager.fontFamily
            font.pixelSize: 15

            Behavior on color { ColorAnimation { duration: 120 } }

            MouseArea {
                id: _ppMa
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: MprisService.playPause()
            }
        }
    }
}

import QtQuick
import Quickshell.Wayland
import "../../theme"
import "../../services"

// A window as a live thumbnail, with its app icon until a frame is captured (or
// when it can't be). `selected` draws the keyboard selection on top.
Item {
    id: root

    property var    toplevel: null      // Wayland toplevel (HyprlandToplevel.wayland)
    property string appClass: ""
    property bool   live: true
    property bool   selected: false
    property real   radius: 3
    property real   iconSize: Math.max(12, Math.min(width, height) * 0.5)

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: ThemeManager.surfaceContainerHigh
        border.width: 1
        border.color: Qt.rgba(ThemeManager.onSurface.r, ThemeManager.onSurface.g, ThemeManager.onSurface.b, 0.08)
        clip: true

        AppIcon {
            anchors.centerIn: parent
            implicitSize: root.iconSize
            source: AppService.iconForClass(root.appClass)
            visible: !_thumb.hasContent
        }
        ScreencopyView {
            id: _thumb
            anchors.fill: parent
            captureSource: root.toplevel   // qmllint disable unresolved-type
            live: root.live
            paintCursor: false
            opacity: hasContent ? 1 : 0
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: root.selected
        radius: root.radius
        color: "transparent"
        border.width: 2
        border.color: ThemeManager.primary
    }
}

import QtQuick
import "../../theme"
import "../../services"

// Pending package updates: icon and count, hidden when the system is up to date.
// Hover lists the packages, click keeps the list open, right-click checks again.
Item {
    id: root

    property var barScreen: null

    // Other items bind to this, not to `visible`. Don't override `visible` on
    // the instance: it would show the widget with nothing to report.
    readonly property bool shown: UpdateService.enabled && UpdateService.count > 0
    visible: shown

    // Hidden under the cursor, the HoverHandler may never report the exit, which
    // would leave the popout open.
    onShownChanged: {
        if (shown) return
        const mine = PopoutService.currentName === "updates"
            && PopoutService.anchorScreen?.name === root.barScreen?.name
        if (_hover.hovered || mine) PopoutService.widgetHovered = false
        if (mine) PopoutService.close()
    }

    implicitWidth:  _row.implicitWidth
    implicitHeight: _row.implicitHeight

    Row {
        id: _row
        spacing: 4
        opacity: UpdateService.checking ? 0.5 : 1

        Text {
            text: "󰏗"
            color: _hover.hovered ? ThemeManager.primary : ThemeManager.onSurface
            font.family: ThemeManager.fontFamily
            font.pixelSize: 15
            anchors.verticalCenter: parent.verticalCenter

            Behavior on color { ColorAnimation { duration: 120 } }
        }
        Text {
            text: UpdateService.count
            color: _hover.hovered ? ThemeManager.primary : ThemeManager.onSurface
            font.family: ThemeManager.fontFamily
            font.pixelSize: ThemeManager.fontSizeSm
            font.weight: Font.Medium
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    function _anchorX() { return root.mapToItem(null, root.width / 2, 0).x }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (e) => {
            if (e.button === Qt.RightButton) UpdateService.check()
            else PopoutService.togglePin("updates", root._anchorX(), root.barScreen)
        }
    }

    HoverHandler {
        id: _hover
        onHoveredChanged: {
            if (hovered) {
                PopoutService.open("updates", root._anchorX(), root.barScreen)
                PopoutService.widgetHovered = true
            } else {
                PopoutService.widgetHovered = false
            }
        }
    }
}

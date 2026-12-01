import QtQuick
import "../../theme"
import "../../services"

// Active keyboard layout ("FR", "US"), shown when several are configured.
// Click switches to the next one; hover lists them.
Item {
    id: root

    property var barScreen: null

    // Other items bind to this, not to `visible`. Don't override `visible` on
    // the instance: it would show the widget with a single layout.
    readonly property bool shown: SettingsService.get("bar.widgets.keyboardLayout", true)
                                  && KeyboardService.available && KeyboardService.multiple
    visible: shown

    implicitWidth:  _label.implicitWidth
    implicitHeight: _label.implicitHeight

    Text {
        id: _label
        text: KeyboardService.code
        color: _hover.hovered ? ThemeManager.primary : ThemeManager.onSurface
        font.family: ThemeManager.fontFamily
        font.pixelSize: ThemeManager.fontSizeSm
        font.weight: Font.Bold

        Behavior on color { ColorAnimation { duration: 120 } }
    }

    function _anchorX() { return root.mapToItem(null, root.width / 2, 0).x }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: KeyboardService.next()
    }

    // Hidden under the cursor (layouts removed), the HoverHandler may never
    // report the exit, which would leave the popout open.
    onShownChanged: {
        if (shown || !_hover.hovered) return
        PopoutService.widgetHovered = false
        if (PopoutService.currentName === "keyboard"
            && PopoutService.anchorScreen?.name === root.barScreen?.name) PopoutService.close()
    }

    HoverHandler {
        id: _hover
        onHoveredChanged: {
            if (hovered) {
                PopoutService.open("keyboard", root._anchorX(), root.barScreen)
                PopoutService.widgetHovered = true
            } else {
                PopoutService.widgetHovered = false
            }
        }
    }
}

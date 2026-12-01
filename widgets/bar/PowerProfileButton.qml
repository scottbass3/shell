import QtQuick
import Quickshell.Io
import Quickshell.Services.UPower
import "../../theme"
import "../../services"

// Power profile button for machines without a laptop battery. On laptops the
// battery widget opens the same popout, so this one hides there. Also hidden
// when no power profile daemon is running (power-profiles-daemon, tuned-ppd).
Item {
    id: root

    property var barScreen: null

    // Other items bind to this, not to `visible` (see Battery.qml).
    readonly property bool shown: !BatteryService.present && _available
    visible: shown

    property bool _available: false

    // Quickshell doesn't say whether the daemon is there, so ask D-Bus once.
    Process {
        running: true
        command: ["sh", "-c",
            "busctl --system status org.freedesktop.UPower.PowerProfiles >/dev/null 2>&1"
            + " || busctl --system status net.hadess.PowerProfiles >/dev/null 2>&1"]
        onExited: (code) => root._available = code === 0
    }

    implicitWidth:  _icon.implicitWidth
    implicitHeight: _icon.implicitHeight

    Text {
        id: _icon
        // Same glyphs as PowerProfilePanel.
        text: PowerProfiles.profile === PowerProfile.PowerSaver  ? "󰾆"
            : PowerProfiles.profile === PowerProfile.Performance ? "󰓅"
            : "󰾅"
        color: _hover.hovered ? ThemeManager.primary : ThemeManager.onSurface
        font.family: ThemeManager.fontFamily
        font.pixelSize: 15

        Behavior on color { ColorAnimation { duration: 120 } }
    }

    // Hidden under the cursor (a battery appearing), the HoverHandler may never
    // report the exit, which would leave the popout open.
    onShownChanged: {
        if (shown || !_hover.hovered) return
        PopoutService.widgetHovered = false
        if (PopoutService.currentName === "powerprofile"
            && PopoutService.anchorScreen?.name === root.barScreen?.name) PopoutService.close()
    }

    HoverHandler {
        id: _hover
        onHoveredChanged: {
            const pos = root.mapToItem(null, root.width / 2, 0)
            if (hovered) {
                PopoutService.open("powerprofile", pos.x, root.barScreen)
                PopoutService.widgetHovered = true
            } else {
                PopoutService.widgetHovered = false
            }
        }
    }
}

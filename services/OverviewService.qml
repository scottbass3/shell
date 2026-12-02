pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import "."

// Keyboard mode of the workspace overview, opened from a shortcut on the focused
// monitor. Hovering the bar's workspace dots opens the same popout without it.
QtObject {
    id: root

    property bool keyboard: false
    property string _screen: ""

    // The bar's workspace widget on that screen opens the popout under its dots.
    signal openRequested(string screenName)

    function _shownOn(name) {
        return PopoutService.currentName === "workspaces" && PopoutService.anchorScreen?.name === name
    }

    function open() {
        const name = Hyprland.focusedMonitor?.name ?? ""
        openRequested(name)
        if (!_shownOn(name)) {
            // No workspace widget on that screen: centre it.
            const scr = Quickshell.screens.find(s => s.name === name) ?? null
            if (!scr) return
            PopoutService.open("workspaces", scr.width / 2, scr)
        }
        PopoutService.pinned = true   // hover must not close it
        _screen = name
        keyboard = true
    }
    function close() {
        if (PopoutService.currentName === "workspaces") PopoutService.close()
        keyboard = false
    }
    function toggle() {
        if (keyboard && PopoutService.currentName === "workspaces") close()
        else open()
    }

    // Leave keyboard mode however the overview closes.
    property Connections _popout: Connections {
        target: PopoutService
        function onCurrentNameChanged() { if (PopoutService.currentName !== "workspaces") root.keyboard = false }
        function onAnchorScreenChanged() { if (PopoutService.anchorScreen?.name !== root._screen) root.keyboard = false }
    }
}

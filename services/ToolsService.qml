pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import "."
import "../theme"

// State + keyboard navigation for the right-edge tools toolbar.
// The rail is user-defined custom tools (tools.custom = [{name, icon, command}])
// followed by the built-in wallpaper/background picker. Selection 0..N-1 are the
// custom tools; index `wpIndex` (== custom count) is the wallpaper button.
QtObject {
    id: root

    property bool open:       false   // keyboard mode (rail focused via Super+R)
    property bool wpOpen:     false   // wallpaper picker open
    property int  selected:   0       // highlighted rail button (keyboard)
    property int  wpSelected: 0       // highlighted wallpaper (keyboard)
    // Monitor the rail / picker is open on. Each screen has its own MainWindow,
    // and only that one may show them and grab the keyboard: two focus grabs at
    // once cancel each other and close the picker under the mouse.
    property string screenName: ""

    // User tools + the built-in wallpaper button.
    readonly property var  customTools: SettingsService.get("tools.custom", [])
    // Needs matugen (theme generation) and hyprpaper (apply the wallpaper).
    readonly property bool wpEnabled:   SettingsService.get("tools.wallpaper", true)
                                        && DependencyService.available("matugen")
                                        && DependencyService.available("hyprpaper")
    readonly property int  wpIndex: customTools.length
    readonly property int  count:   customTools.length + (wpEnabled ? 1 : 0)

    function _launch(cmd) {
        if (cmd && ("" + cmd).trim() !== "") Quickshell.execDetached(["sh", "-c", "" + cmd])
    }

    // Wallpaper preview/revert bookkeeping
    property string _origWp:    ""
    property string _origTheme: ""
    property bool   _committing: false

    // Keyboard + focus restore handled by MainWindow's HyprlandFocusGrab.
    // Super+R closes the tools on the focused screen; open on another screen,
    // they move to the focused one instead of needing a second press.
    function toggle() {
        if ((open || wpOpen) && screenName === _focusedName()) close(); else openKbd()
    }
    function openKbd() { screenName = _focusedName(); open = true; wpOpen = false; selected = 0 }
    // Mouse mode: the picker opens on the screen whose rail was clicked.
    function openPicker(name) { screenName = name; wpOpen = true; WallpaperService.refresh() }
    function close()   { open = false; wpOpen = false }

    // Focused monitor, else the first screen (no focused monitor yet at startup),
    // so the tools never open on a name no MainWindow matches.
    function _focusedName() {
        return Hyprland.focusedMonitor?.name ?? (Quickshell.screens[0]?.name ?? "")
    }
    // The screen the tools are open on went away: close them rather than leave
    // them open with nothing shown.
    property Connections _screens: Connections {
        target: Quickshell
        function onScreensChanged() {
            if (!(root.open || root.wpOpen)) return
            if (!Quickshell.screens.some(s => s.name === root.screenName)) root.close()
        }
    }

    // ── Wallpaper preview lifecycle ───────────────────────────────────────────
    onWpOpenChanged: {
        if (wpOpen) {
            _origWp     = WallpaperService.current
            _origTheme  = ThemeManager.activeId
            _committing = false
            const i = WallpaperService.railWallpapers.indexOf(WallpaperService.current)
            wpSelected = i >= 0 ? i : 0
            _previewTimer.restart()
        } else if (!_committing) {
            _revert()
        }
    }
    onWpSelectedChanged: if (wpOpen) _previewTimer.restart()

    property Timer _previewTimer: Timer {
        interval: 350   // debounce so fast arrowing doesn't spam matugen
        onTriggered: {
            const w = WallpaperService.railWallpapers[root.wpSelected]
            if (w && w !== WallpaperService.current) WallpaperService.preview(w)
        }
    }

    function _revert() {
        if (_origWp !== "") WallpaperService.preview(_origWp)
        if (_origTheme !== "") ThemeManager.setTheme(_origTheme)
    }

    function commitWallpaper(path) {
        _committing = true
        WallpaperService.commit(path)
        close()
    }

    // Up / Down move the selection (rail, or wallpaper list when picker open)
    function up() {
        if (wpOpen) { const n = WallpaperService.railWallpapers.length; if (n) wpSelected = (wpSelected - 1 + n) % n }
        else if (count > 0) selected = (selected - 1 + count) % count
    }
    function down() {
        if (wpOpen) { const n = WallpaperService.railWallpapers.length; if (n) wpSelected = (wpSelected + 1) % n }
        else if (count > 0) selected = (selected + 1) % count
    }

    // Left / Enter → enter / activate / confirm
    function activate() {
        if (wpOpen) {
            commitWallpaper(WallpaperService.railWallpapers[wpSelected])
            return
        }
        if (selected < customTools.length) {
            _launch(customTools[selected].command)
            close()
        } else if (wpEnabled && selected === wpIndex) {
            wpOpen = true                                   // onWpOpenChanged sets up preview
        }
    }

    // Right / Escape → back out / close (reverts the live preview)
    function back() {
        if (wpOpen) { wpOpen = false; open = true }   // → onWpOpenChanged reverts
        else close()
    }
}

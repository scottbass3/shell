pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "."

// Keyboard layouts and Caps Lock of the main keyboard, from Hyprland. Layouts
// follow Hyprland's events; Caps Lock has none, so it is only polled while the
// lock screen needs it.
QtObject {
    id: root

    property bool   available: false
    property var    layouts: []       // [{ code, variant, name }] in Hyprland's order
    property int    activeIndex: 0
    property string layout: ""        // active keymap, e.g. "French (AZERTY)"
    property bool   capsLock: false
    readonly property bool multiple: layouts.length > 1
    // Short label for the bar, e.g. "FR"; the variant shows in the list.
    readonly property string code: (layouts[activeIndex]?.code ?? "").toUpperCase()

    function next()     { _switchTo("next") }
    function select(i)  { if (i >= 0 && i < layouts.length && i !== activeIndex) _switchTo("" + i) }
    function refresh()  { if (!_probe.running) _probe.running = true }

    function _switchTo(arg) {
        _switch.command = ["hyprctl", "switchxkblayout", "all", arg]
        _switch.running = false
        _switch.running = true
    }

    property Process _probe: Process {
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let d
                try { d = JSON.parse(text) } catch (e) { root.available = false; return }
                const kbs = d.keyboards ?? []
                const kb = kbs.find(k => k.main) ?? kbs[0]
                if (!kb) { root.available = false; return }
                root.available = true
                root.layout = kb.active_keymap ?? ""
                root.activeIndex = kb.active_layout_index ?? 0
                root.capsLock = kb.capsLock === true
                const codes = ("" + (kb.layout ?? "")).split(",")
                const variants = ("" + (kb.variant ?? "")).split(",")
                root.layouts = codes.filter(c => c.trim() !== "").map((c, i) => {
                    const code = c.trim(), variant = (variants[i] ?? "").trim()
                    return { code: code, variant: variant, name: root._describe(code, variant) }
                })
            }
        }
    }
    property Process _switch: Process {
        onExited: root.refresh()
    }

    // activelayout: a layout was switched; configreloaded: layouts may have changed.
    property Connections _events: Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activelayout" || event.name === "configreloaded") root.refresh()
        }
    }

    // Caps Lock for the lock screen's warning.
    property Timer _poll: Timer {
        interval: 1000
        repeat: true
        running: LockService.locked
        onTriggered: root.refresh()
    }

    // Readable names from xkeyboard-config's list: "fr" + "azerty" → "French (AZERTY)".
    property var _layoutNames: ({})
    property var _variantNames: ({})
    function _describe(code, variant) {
        if (variant !== "") {
            const v = _variantNames[code + ":" + variant]
            if (v) return v
        }
        const n = _layoutNames[code] ?? code
        return variant !== "" ? n + " (" + variant + ")" : n
    }
    property FileView _xkbRules: FileView {
        path: (Quickshell.env("XKB_CONFIG_ROOT") || "/usr/share/X11/xkb") + "/rules/evdev.lst"
        printErrors: false
        onLoaded: {
            const layouts = {}, variants = {}
            let section = ""
            for (const line of text().split("\n")) {
                if (line.startsWith("! ")) { section = line.slice(2).trim(); continue }
                const m = line.match(/^\s+(\S+)\s+(.+)$/)
                if (!m) continue
                if (section === "layout") layouts[m[1]] = m[2].trim()
                else if (section === "variant") {
                    const v = m[2].match(/^(\S+):\s*(.+)$/)
                    if (v) variants[v[1] + ":" + m[1]] = v[2].trim()
                }
            }
            root._layoutNames = layouts
            root._variantNames = variants
            root.layouts = root.layouts.map(l => Object.assign({}, l, { name: root._describe(l.code, l.variant) }))
        }
    }

    Component.onCompleted: refresh()
}

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// Counts pending package updates through scripts/updates.sh, which handles the
// distribution's package manager (and Flatpak). Checks run periodically while
// the bar widget is enabled.
QtObject {
    id: root

    readonly property bool enabled: SettingsService.get("bar.widgets.updates", true)
    readonly property int  intervalMinutes: SettingsService.get("updates.intervalMinutes", 60)

    // Optional sources. A disabled one is neither checked, listed nor upgraded.
    readonly property bool showAur:     SettingsService.get("updates.aur", true)
    readonly property bool showFlatpak: SettingsService.get("updates.flatpak", true)
    readonly property var  _skipped: [showAur ? "" : "aur", showFlatpak ? "" : "flatpak"].filter(s => s !== "")
    readonly property var  _skipArgs: _skipped.map(s => "--no-" + s)
    onShowAurChanged:     check()
    onShowFlatpakChanged: check()

    property var _packages: []
    property var _errors:   []
    property string note: ""   // about the system, e.g. on NixOS
    readonly property var packages: _packages.filter(p => !_skipped.includes(p.source))   // [{ source, name }]
    readonly property var errors:   _errors.filter(e => !_skipped.includes(e.source))     // [{ source, reason }]
    readonly property int  count:    packages.length
    readonly property bool checking: _check.running

    readonly property bool canUpgrade: DependencyService.terminal !== ""

    function check() {
        if (!enabled) return
        // A request during a check (e.g. an upgrade just ended) runs after it.
        if (_check.running) _again = true
        else _check.running = true
    }

    function upgrade() {
        if (canUpgrade) DependencyService.runInTerminal(["sh", _script, "upgrade"].concat(_skipArgs))
    }

    readonly property string _script: Paths.configDir + "/scripts/updates.sh"
    property bool _again: false

    property Process _check: Process {
        // Backstop above the script's per-source limits.
        command: ["timeout", "600", "sh", root._script, "check"].concat(root._skipArgs)
        stdout: StdioCollector { id: _out }
        onExited: (code) => {
            if (code === 0) root._parse(_out.text)
            else root._checkFailed(code)
            if (root._again) { root._again = false; Qt.callLater(root.check) }
        }
    }

    // The whole check failed: keep the last results and say why.
    function _checkFailed(code) {
        const reason = code === 124 ? "timed out" : "exited with status " + code
        _errors = [{ source: "check", reason: reason }]
        console.warn("UpdateService: check", reason)
    }

    function _parse(text) {
        const found = [], failed = []
        let info = ""
        for (const line of text.split("\n")) {
            const tab = line.indexOf("\t")
            if (tab < 0) continue
            const source = line.slice(0, tab), value = line.slice(tab + 1)
            if (source === "~system") info = value
            else if (source.startsWith("!")) failed.push({ source: source.slice(1), reason: value })
            else found.push({ source: source, name: value })
        }
        // A source that failed (offline, locked database) keeps its last result.
        const down = failed.map(f => f.source)
        _packages = found.concat(_packages.filter(p => down.includes(p.source)))
        _errors = failed
        note = info
        for (const f of failed) console.warn("UpdateService:", f.source + ":", f.reason)
    }

    // First check shortly after startup, once the network is likely up.
    property Timer _first: Timer {
        interval: 10000
        running: root.enabled
        onTriggered: root.check()
    }
    property Timer _periodic: Timer {
        interval: Math.max(15, root.intervalMinutes) * 60000
        running: root.enabled
        repeat: true
        onTriggered: root.check()
    }
}

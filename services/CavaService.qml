pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// Audio spectrum via cava (raw ascii on stdout). Exposes `levels` (0..1 array).
// cava captures everything the system plays (calls included, not only MPRIS
// players). It only runs while a consumer needs it, to save CPU:
//   mediaActive: set by the dashboard while its media tab shows a playing player
//   barActive: the bar visualizer setting (one value for every screen's bar),
//              paused while the session is locked
// The bar alone runs cava at 30 fps (plenty for 16 bars); the media ring and
// the onset detector below, tuned per frame, get 60 fps.
QtObject {
    id: root

    readonly property int bars: 48
    property var  levels: []
    property bool mediaActive: false
    readonly property bool barActive:
        SettingsService.get("bar.widgets.visualizer", false) && DependencyService.available("cava")
        && !LockService.locked
    readonly property bool active: mediaActive || barActive
    readonly property int  fps: mediaActive ? 60 : 30

    // True while cava delivers frames (it prints one per tick, silence
    // included). False when it can't start or stops (no capture source, bad
    // config), so consumers can hide; a stopped cava is retried every 10 s,
    // and one that hangs without exiting is restarted after 10 s without frames.
    property bool producing: false
    property real _lastFrame: 0

    // Spectral-flux onset detection: a "tap" fires when the overall spectrum
    // rises sharply vs the previous frame. Each tap alternates the paw (frame).
    property int   frame:    0       // 0 / 1 → which paw is down
    property var   _prev:    []
    property real  _fluxAvg: 0
    property int   _since:   0

    readonly property string _cfg:
        Qt.resolvedUrl("../cava.conf").toString().replace(/^file:\/\//, "")

    // cava has no framerate flag: run it on a copy of cava.conf with `fps`.
    property Process _proc: Process {
        command: ["sh", "-c",
            'f="${XDG_RUNTIME_DIR:-/tmp}/scottbass3-shell-cava.conf"; ' +
            'sed "s/^framerate = .*/framerate = $2/" "$1" > "$f" && exec cava -p "$f"',
            "sh", root._cfg, "" + root.fps]
        onStarted: root._lastFrame = Date.now()   // the hang check counts from here
        onExited: {
            if (root._restarting) { root._restarting = false; running = root.active }
            else { root.producing = false; if (root.active) root._retry.restart() }
        }
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: (line) => {
                if (!line) return
                root._lastFrame = Date.now()
                if (!root.producing) root.producing = true
                const parts = line.split(";")
                const out = []
                for (let i = 0; i < parts.length; i++) {
                    if (parts[i] === "") continue
                    const v = parseInt(parts[i])
                    if (!isNaN(v)) out.push(Math.max(0, Math.min(1, v / 100)))
                }
                if (out.length) {
                    root.levels = out
                    // Spectral flux = sum of positive changes vs previous frame
                    let flux = 0
                    const m = Math.min(out.length, root._prev.length)
                    for (let k = 0; k < m; k++) {
                        const d = out[k] - root._prev[k]
                        if (d > 0) flux += d
                    }
                    root._prev = out
                    // Slow baseline so onset spikes don't inflate the threshold
                    root._fluxAvg = root._fluxAvg * 0.93 + flux * 0.07
                    root._since++
                    // Onset → alternate the paw
                    if (flux > root._fluxAvg * 1.28 && flux > 0.3 && root._since > 4) {
                        root.frame = root.frame === 0 ? 1 : 0
                        root._since = 0
                    }
                }
            }
        }
    }

    // Start / stop with the consumers; restart to apply a new framerate.
    property bool _restarting: false
    function _sync() {
        if (_proc.running) { _restarting = true; _proc.running = false }
        else _proc.running = active
    }
    onActiveChanged: {
        if (active) _sync()
        else { _restarting = false; _proc.running = false; _retry.stop(); producing = false }
        // Clear bars + detector state when stopped so the ring rests flat.
        if (!active) { levels = []; _prev = []; _fluxAvg = 0; _since = 0 }
    }
    onFpsChanged: if (active) _sync()

    property Timer _retry: Timer {
        interval: 10000
        onTriggered: if (root.active && !root._proc.running) root._proc.running = true
    }
    // No frame for 3 s: cava is stuck or gone, consumers hide. Still running
    // after 10 s without a frame: it hangs, so restart it.
    property Timer _watch: Timer {
        interval: 1000
        repeat: true
        running: root.active
        onTriggered: {
            const idle = Date.now() - root._lastFrame
            if (root.producing && idle > 3000) root.producing = false
            if (root._proc.running && idle > 10000) {
                root._lastFrame = Date.now()
                root._sync()
            }
        }
    }

    Component.onCompleted: if (active) _proc.running = true
}

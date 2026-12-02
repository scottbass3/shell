pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Per-monitor workspace ranges: monitor k owns workspaces k*10+1 .. k*10+10,
// so every screen has its own "1..10". The bar, the overview and the `ws` IPC
// all number workspaces through these helpers.
QtObject {
    id: root

    function base(mon)         { return mon ? mon.id * 10 : 0 }
    function inRange(id, mon)  { const b = base(mon); return id > b && id <= b + 10 }
    // Local number shown to the user; a workspace outside the range keeps its
    // real id rather than a negative or >10 number.
    function localNum(id, mon) { return inRange(id, mon) ? id - base(mon) : id }

    // ── Fallback: bring monitors back into their range ─────────────────────────
    // HyprlandConfigService emits a default workspace rule per monitor, which
    // covers startup once Hyprland has read it. A monitor it doesn't know yet
    // (first session, new screen plugged in) still starts on a workspace outside
    // its range (shown as -8 before). Shortly after startup and after each
    // monitor is added, switch every such monitor whose workspace is empty to
    // the first workspace of its range, then give focus back.
    // The state comes from hyprctl right before acting (not from Quickshell's
    // models, which may lag behind a plug-in), and every dispatch goes in one
    // ordered `hyprctl --batch`, so monitors can't interleave.
    property Timer _settle: Timer {
        interval: 800
        running: true
        onTriggered: { root._probe.running = false; root._probe.running = true }
    }

    property Connections _events: Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (ev.name === "monitoradded" || ev.name === "monitoraddedv2") root._settle.restart()
        }
    }

    property Process _probe: Process {
        command: ["sh", "-c", "hyprctl -j monitors; printf '\\036'; hyprctl -j workspaces"]
        stdout: StdioCollector { onStreamFinished: root._bringHome(text) }
    }

    property Process _batch: Process {}

    function _bringHome(text) {
        const parts = text.split("\x1e")
        let mons, wss
        try { mons = JSON.parse(parts[0]); wss = JSON.parse(parts[1]) } catch (e) { return }
        if (!Array.isArray(mons) || !Array.isArray(wss)) return

        const windows = {}
        for (const w of wss) windows[w.id] = w.windows ?? 0

        const cmds = []
        let back = ""
        for (const m of mons) {
            if (m.focused) back = m.name
            const id = m.activeWorkspace?.id ?? 0
            const b  = m.id * 10
            if (id <= 0 || (id > b && id <= b + 10)) continue
            if (windows[id] > 0) continue   // never move a monitor away from its windows
            const home = b + 1
            // workspace.move fails when `home` doesn't exist yet; focus creates it.
            cmds.push('hl.dsp.workspace.move({workspace = "' + home + '", monitor = "' + m.name + '"})',
                      'hl.dsp.focus({monitor = "' + m.name + '"})',
                      'hl.dsp.focus({workspace = ' + home + '})')
        }
        if (cmds.length === 0) return
        if (back !== "") cmds.push('hl.dsp.focus({monitor = "' + back + '"})')
        _batch.command = ["hyprctl", "--batch", cmds.map(c => "dispatch " + c).join(" ; ")]
        _batch.running = true
    }
}

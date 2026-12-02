import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import "../theme"
import "../services"
import "../widgets/shared"

// Workspace overview: one cell per workspace on the bar's monitor, each a
// scaled mini-screen showing live thumbnails of its windows (app icon
// fallback). Click a cell to switch. Opens on hover of the bar workspace dots,
// or with the keyboard from a shortcut (OverviewService), see "Keyboard" below.
Item {
    id: root

    // Bar monitor (logical geometry) the popout is anchored to.
    readonly property var scr: PopoutService.anchorScreen
    readonly property var hyprMon: scr ? Hyprland.monitorFor(scr) : null
    readonly property real _aspect: (scr && scr.height > 0) ? scr.width / scr.height : 1.6

    // Drag-and-drop state: dragging a window thumbnail to another cell moves it.
    property string _dragAddr:    ""
    property string _dragClass:   ""
    property var    _dragWayland: null   // toplevel handle → live preview in proxy
    readonly property bool _dragging: _dragAddr !== ""

    readonly property int cellH:   136
    readonly property int cellW:   Math.round(cellH * _aspect)
    readonly property int _cols:   Math.min(_wsList.length + 1, 3)   // +1 for the add cell

    // Per-monitor workspace numbering (WorkspaceService): the overview shows the
    // local number, or the real id for a workspace outside this monitor's range.
    readonly property int _base: WorkspaceService.base(hyprMon)
    function _localNum(id) { return WorkspaceService.localNum(id, hyprMon) }

    // Monitor whose range holds `wsId` when that workspace doesn't exist yet:
    // Hyprland would create it on the window's or the focused monitor instead.
    function _homeFor(wsId) {
        if ((Hyprland.workspaces?.values ?? []).some(w => w.id === wsId)) return ""
        const home = (Hyprland.monitors?.values ?? []).find(mon => WorkspaceService.inRange(wsId, mon))
        return home?.name ?? ""
    }

    // Move a window to a workspace without stealing focus / warping the cursor.
    function _moveWin(addr, wsId) {
        if (addr === "") return
        const a = Hyprland.activeToplevel
        const prev = (a && a.lastIpcObject) ? (a.lastIpcObject.address || "") : ""
        Quickshell.execDetached([Paths.script("movewin.sh"), addr, String(wsId), prev, _homeFor(wsId)])
    }

    // Switch to a workspace of this monitor, creating it here if needed.
    function _goTo(wsId) {
        const cmds = []
        const home = _homeFor(wsId)
        if (home !== "" && home !== Hyprland.focusedMonitor?.name) cmds.push('dispatch hl.dsp.focus({monitor = "' + home + '"})')
        cmds.push('dispatch hl.dsp.focus({workspace = ' + wsId + '})')
        Quickshell.execDetached(["hyprctl", "--batch", cmds.join(" ; ")])
    }

    // Next free workspace in this monitor's range (max existing + 1, capped).
    // Only in-range ids count: a workspace kept from another range (e.g. 11 and
    // 12 after unplugging a screen) must not push the target onto an existing one.
    readonly property int _nextWs: {
        let m = _base
        const l = _wsList
        for (let i = 0; i < l.length; i++)
            if (WorkspaceService.inRange(l[i].id, hyprMon) && l[i].id > m) m = l[i].id
        return Math.min(m + 1, _base + 10)
    }
    readonly property int _gap:    ThemeManager.spacing
    readonly property int _pad:    ThemeManager.spacingLg

    // Normal workspaces on this monitor, sorted by id (skip special: id < 0).
    readonly property var _wsList: {
        const out = []
        const all = Hyprland.workspaces?.values ?? []
        for (let i = 0; i < all.length; i++) {
            const w = all[i]
            if (!w || w.id < 0) continue
            if (root.hyprMon && w.monitor !== root.hyprMon) continue
            out.push(w)
        }
        out.sort((a, b) => a.id - b.id)
        return out
    }

    // Other monitors (for the "Screens" section).
    readonly property var _otherMons: {
        const out = []
        const all = Hyprland.monitors?.values ?? []
        const myId = root.hyprMon ? root.hyprMon.id : -99
        for (let i = 0; i < all.length; i++)
            if (all[i] && all[i].id !== myId) out.push(all[i])
        return out
    }

    // Pull fresh geometry/window data when shown, and keep it current while open
    // (cross-monitor moves don't always emit an event that refreshes lastIpcObject).
    function _refresh() {
        Hyprland.refreshToplevels()
        Hyprland.refreshWorkspaces()
        Hyprland.refreshMonitors()
    }
    onVisibleChanged: if (visible) _refresh()
    Timer {
        running: root.visible
        interval: 700
        repeat: true
        onTriggered: root._refresh()
    }

    // ── Keyboard ──────────────────────────────────────────────────────────────
    // Two levels: workspaces (the cells, screens included), then the windows of
    // the selected cell. Selection is kept by key ("ws:<id>", "add", "mon:<name>")
    // and window address, so it survives the periodic refresh.
    readonly property bool keyboard: OverviewService.keyboard && PopoutService.currentName === "workspaces"
    property string _level:  "ws"
    property string _selKey: ""
    property string _selWin: ""
    focus: true

    readonly property var _cells: {
        const out = _wsList.map(w => ({ key: "ws:" + w.id, ws: w }))
        out.push({ key: "add", ws: null })
        for (const m of _otherMons) out.push({ key: "mon:" + m.name, ws: m.activeWorkspace, mon: m })
        return out
    }
    readonly property int _selIdx: {
        const i = _cells.findIndex(c => c.key === _selKey)
        if (i >= 0) return i
        const f = _cells.findIndex(c => c.ws && c.ws === hyprMon?.activeWorkspace)
        return f >= 0 ? f : 0
    }
    // The selected window was just moved to a workspace that doesn't show yet:
    // until it does, no cell is selected and moves are held back.
    readonly property bool _pending: _level === "win" && _selKey !== "" && !_cells.some(c => c.key === _selKey)
    readonly property string _curKey: _pending ? _selKey : (_cells[_selIdx]?.key ?? "")

    onKeyboardChanged: {
        if (!keyboard) return
        _level = "ws"; _selKey = ""; _selWin = ""
        Qt.callLater(() => root.forceActiveFocus())
    }

    // Grid then screens row; up/down cross between them.
    function _neighbour(i, dir) {
        const n = _cells.length, g = _wsList.length + 1, c = Math.max(1, _cols)
        switch (dir) {
        case "left":  return i > 0 ? i - 1 : -1
        case "right": return i < n - 1 ? i + 1 : -1
        case "up":    return i >= g ? g - 1 : (i - c >= 0 ? i - c : -1)
        case "down":
            if (i >= g) return -1
            if (i + c < g) return i + c
            if (Math.floor(i / c) < Math.floor((g - 1) / c)) return g - 1
            return n > g ? g : -1
        }
        return -1
    }

    // Windows of a cell with their geometry, in reading order.
    function _windowsOf(cell) {
        const tops = cell?.ws?.toplevels?.values ?? []
        const out = []
        for (const t of tops) {
            const ipc = t.lastIpcObject ?? {}
            if (!ipc.address || !ipc.at || !ipc.size) continue
            out.push({ addr: ipc.address, x: ipc.at[0], y: ipc.at[1], w: ipc.size[0], h: ipc.size[1] })
        }
        out.sort((a, b) => a.x - b.x || a.y - b.y)
        return out
    }

    // Nearest window in a direction; overlapping ones are reached with Tab.
    function _stepWindow(dir) {
        const wins = _windowsOf(_cells[_selIdx])
        if (wins.length === 0) return
        const cur = wins.find(w => w.addr === _selWin)
        if (!cur) { _selWin = wins[0].addr; return }
        const cx = cur.x + cur.w / 2, cy = cur.y + cur.h / 2
        let best = null, bestScore = Infinity
        for (const w of wins) {
            if (w === cur) continue
            const dx = w.x + w.w / 2 - cx, dy = w.y + w.h / 2 - cy
            const along  = dir === "left" ? -dx : dir === "right" ? dx : dir === "up" ? -dy : dy
            const across = (dir === "left" || dir === "right") ? Math.abs(dy) : Math.abs(dx)
            if (along <= 0) continue
            const score = along + 2 * across
            if (score < bestScore) { bestScore = score; best = w }
        }
        if (best) _selWin = best.addr
    }
    function _cycleWindow(delta) {
        const wins = _windowsOf(_cells[_selIdx])
        if (wins.length === 0) return
        const i = wins.findIndex(w => w.addr === _selWin)
        _selWin = wins[((i < 0 ? 0 : i + delta) + wins.length) % wins.length].addr
    }
    function _enterWindows() {
        const wins = _windowsOf(_cells[_selIdx])
        if (wins.length === 0) return
        const act = Hyprland.activeToplevel?.lastIpcObject?.address ?? ""
        _selKey = _curKey
        _selWin = wins.some(w => w.addr === act) ? act : wins[0].addr
        _level = "win"
    }

    // Move the selected window to a neighbouring cell (or workspace id); the
    // selection follows it.
    function _moveSelected(cell, wsId) {
        if (_selWin === "" || wsId === undefined || wsId === null) return
        _moveWin(_selWin, wsId)
        _selKey = cell && cell.key !== "add" ? cell.key : "ws:" + wsId
    }
    function _wsIdOf(cell) { return cell.key === "add" ? _nextWs : cell.ws?.id }

    // Close first, then act: in keyboard mode the focus grab hands focus back
    // to the previous window as it ends, which must not undo the switch.
    function _finish(fn) {
        OverviewService.close()
        _after.fn = fn
        _after.restart()
    }
    Timer {
        id: _after
        property var fn: null
        interval: 50
        onTriggered: { if (fn) fn(); fn = null }
    }
    function _activate() {
        const cell = _cells[_selIdx]
        // While pending, the window is on its way to a workspace not listed yet.
        const winOk = _selWin !== "" && (_pending || _windowsOf(cell).some(w => w.addr === _selWin))
        if (_level === "win" && winOk) {
            const addr = _selWin
            _finish(() => Hyprland.dispatch('hl.dsp.focus({window = "address:' + addr + '"})'))
        } else if (cell?.key === "add") {
            const id = _nextWs
            _finish(() => root._goTo(id))
        } else if (cell?.ws) {
            const ws = cell.ws
            _finish(() => ws.activate())
        }
    }

    // Number row by physical key (AZERTY gives symbols there), keypad by key.
    function _digit(e) {
        if (e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return -1
        if (e.nativeScanCode >= 10 && e.nativeScanCode <= 19) return (e.nativeScanCode - 9) % 10
        if ((e.modifiers & Qt.KeypadModifier) && e.key >= Qt.Key_0 && e.key <= Qt.Key_9) return e.key - Qt.Key_0
        return -1
    }

    Keys.onPressed: (e) => {
        if (!root.keyboard) return
        const shift = (e.modifiers & Qt.ShiftModifier) !== 0
        const d = _digit(e)
        const dir = e.key === Qt.Key_Left ? "left" : e.key === Qt.Key_Right ? "right"
                  : e.key === Qt.Key_Up ? "up" : e.key === Qt.Key_Down ? "down" : ""
        const nav = d >= 0 ? shift : (dir !== "" || e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab)
        if (_pending && nav) { e.accepted = true; return }
        if (d >= 0) {
            const id = root._base + (d === 0 ? 10 : d)
            if (!shift) _finish(() => root._goTo(id))
            else if (_level === "win") _moveSelected(_cells.find(c => c.key === "ws:" + id), id)
            e.accepted = true
            return
        }
        if (dir !== "") {
            if (_level === "ws") {
                const n = _neighbour(_selIdx, dir)
                if (n >= 0) _selKey = _cells[n].key
            } else if (shift) {
                const n = _neighbour(_selIdx, dir)
                if (n >= 0) _moveSelected(_cells[n], _wsIdOf(_cells[n]))
            } else {
                _stepWindow(dir)
            }
            e.accepted = true
            return
        }
        switch (e.key) {
        case Qt.Key_Tab:
            if (_level === "ws") _enterWindows(); else _cycleWindow(1)
            break
        case Qt.Key_Backtab:
            if (_level === "win") _cycleWindow(-1)
            break
        case Qt.Key_Return:
        case Qt.Key_Enter:
            _activate()
            break
        case Qt.Key_Escape:
            if (_level === "win") { _level = "ws"; _selWin = "" }
            else OverviewService.close()
            break
        default:
            return
        }
        e.accepted = true
    }

    implicitWidth:  _pad * 2 + Math.max(_col.implicitWidth, cellW)
    implicitHeight: _pad * 2 + _col.implicitHeight

    ColumnLayout {
        id: _col
        anchors.fill: parent
        anchors.margins: root._pad
        spacing: ThemeManager.spacing

        Text {
            id: _title
            text: "Workspaces"
            color: ThemeManager.onSurfaceVariant
            font.family: ThemeManager.fontFamily
            font.pixelSize: ThemeManager.fontSizeSm
            Layout.alignment: Qt.AlignHCenter
        }

        Grid {
            id: _grid
            Layout.alignment: Qt.AlignHCenter
            columns: Math.max(1, root._cols)
            rowSpacing: root._gap
            columnSpacing: root._gap

            Repeater {
                model: root._wsList

                delegate: Rectangle {
                    id: cell
                    required property var modelData          // HyprlandWorkspace
                    readonly property bool focused: modelData.focused
                    readonly property bool active:  modelData.active
                    readonly property bool kbdSel: root.keyboard && root._curKey === "ws:" + modelData.id
                    property bool dropHover: false
                    property bool hovered: false

                    width:  root.cellW
                    height: root.cellH
                    radius: ThemeManager.chipRadius
                    color:  kbdSel ? ThemeManager.secondaryContainer
                          : hovered ? ThemeManager.surfaceContainerHigh : ThemeManager.surfaceContainer
                    border.width: (focused || dropHover || kbdSel) ? 2 : 1
                    border.color: dropHover ? ThemeManager.tertiary
                                  : (focused || kbdSel) ? ThemeManager.primary
                                            : Qt.rgba(ThemeManager.onSurface.r, ThemeManager.onSurface.g, ThemeManager.onSurface.b, 0.10)
                    clip: true

                    // Drop target: a window dropped here moves to this workspace (silent).
                    DropArea {
                        anchors.fill: parent
                        onEntered:  cell.dropHover = true
                        onExited:   cell.dropHover = false
                        onDropped:  (drop) => {
                            cell.dropHover = false
                            if (root._dragAddr !== "")
                                root._moveWin(root._dragAddr, cell.modelData.id)
                        }
                    }

                    // Windows in this workspace, positioned + scaled to the cell.
                    Repeater {
                        model: cell.modelData.toplevels?.values ?? []
                        delegate: Item {
                            id: winItem
                            required property var modelData   // HyprlandToplevel
                            readonly property var ipc: modelData.lastIpcObject ?? ({})
                            readonly property real _sw: root.scr && root.scr.width  > 0 ? root.scr.width  : 1
                            readonly property real _sh: root.scr && root.scr.height > 0 ? root.scr.height : 1
                            readonly property bool _ok: ipc.at !== undefined && ipc.size !== undefined

                            z: 1                              // above the cell's activate MouseArea
                            visible: _ok
                            // Hide from its cell while being dragged ("disappears")
                            opacity: (root._dragging && root._dragAddr === (ipc.address ?? "_")) ? 0 : 1
                            x:      _ok ? cell.width  * Math.max(0, Math.min(1, (ipc.at[0]   - (root.scr?.x ?? 0)) / _sw)) : 0
                            y:      _ok ? cell.height * Math.max(0, Math.min(1, (ipc.at[1]   - (root.scr?.y ?? 0)) / _sh)) : 0
                            width:  _ok ? cell.width  * Math.max(0.04, Math.min(1, ipc.size[0] / _sw)) : 0
                            height: _ok ? cell.height * Math.max(0.04, Math.min(1, ipc.size[1] / _sh)) : 0

                            // Live thumbnail (only the focused workspace renders reliably)
                            WindowTile {
                                anchors.fill: parent
                                anchors.margins: 1
                                toplevel: winItem.modelData.wayland ?? null
                                appClass: winItem.ipc.class ?? ""
                                live: root.visible && cell.focused
                                selected: root.keyboard && root._level === "win" && root._selWin === (winItem.ipc.address ?? "")
                            }

                            // Drag to another cell to move the window; plain click
                            // switches to this workspace.
                            MouseArea {
                                id: _winMa
                                anchors.fill: parent
                                hoverEnabled: true
                                preventStealing: true
                                cursorShape: root._dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                property bool _moved: false
                                onPressed: _moved = false
                                onPositionChanged: (m) => {
                                    if (!pressed) return
                                    const g = mapToItem(root, m.x, m.y)
                                    _dragProxy.x = g.x - _dragProxy.width / 2
                                    _dragProxy.y = g.y - _dragProxy.height / 2
                                    if (!root._dragging) {
                                        root._dragAddr    = winItem.ipc.address ?? ""
                                        root._dragClass   = (winItem.ipc.class ?? "")
                                        root._dragWayland = winItem.modelData.wayland
                                    }
                                    _moved = true
                                }
                                onReleased: {
                                    if (root._dragging) _dragProxy.Drag.drop()
                                    root._dragAddr    = ""
                                    root._dragWayland = null
                                    if (!_moved) { const ws = cell.modelData; root._finish(() => ws.activate()) }
                                }
                            }
                        }
                    }

                    // Workspace id badge
                    Rectangle {
                        anchors { top: parent.top; left: parent.left; margins: 5 }
                        width: 18; height: 18; radius: 9
                        color: cell.focused ? ThemeManager.primary
                                            : Qt.rgba(ThemeManager.surface.r, ThemeManager.surface.g, ThemeManager.surface.b, 0.7)
                        Text {
                            anchors.centerIn: parent
                            text: root._localNum(cell.modelData.id)
                            color: cell.focused ? ThemeManager.onPrimary : ThemeManager.onSurface
                            font.family: ThemeManager.fontFamily
                            font.pixelSize: 11; font.weight: Font.Bold
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: cell.hovered = containsMouse
                        onClicked: { const ws = cell.modelData; root._finish(() => ws.activate()) }
                    }
                }
            }

            // Add-workspace cell
            Rectangle {
                id: _addCell
                property bool dropHover: false
                readonly property bool kbdSel: root.keyboard && root._curKey === "add"
                width:  root.cellW
                height: root.cellH
                radius: ThemeManager.chipRadius
                color:  kbdSel ? ThemeManager.secondaryContainer
                      : (_addMa.containsMouse || dropHover) ? ThemeManager.surfaceContainerHigh : ThemeManager.surfaceContainer
                border.width: (dropHover || kbdSel) ? 2 : 1
                border.color: dropHover ? ThemeManager.tertiary
                            : kbdSel ? ThemeManager.primary
                                     : Qt.rgba(ThemeManager.primary.r, ThemeManager.primary.g, ThemeManager.primary.b, 0.35)

                // Drop a window here → move it to a brand-new workspace
                DropArea {
                    anchors.fill: parent
                    onEntered: _addCell.dropHover = true
                    onExited:  _addCell.dropHover = false
                    onDropped: (drop) => {
                        _addCell.dropHover = false
                        if (root._dragAddr !== "")
                            root._moveWin(root._dragAddr, root._nextWs)
                    }
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 2
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "󰐕"
                        color: ThemeManager.primary
                        font.family: ThemeManager.fontFamily
                        font.pixelSize: 28
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Workspace " + root._localNum(root._nextWs)
                        color: ThemeManager.onSurfaceVariant
                        font.family: ThemeManager.fontFamily
                        font.pixelSize: ThemeManager.fontSizeSm
                    }
                }

                MouseArea {
                    id: _addMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const id = root._nextWs
                        root._finish(() => root._goTo(id))
                    }
                }
            }
        }

        // ── Screens: other monitors (their active workspace only) ─────────────
        Text {
            visible: root._otherMons.length > 0
            text: "Screens"
            color: ThemeManager.onSurfaceVariant
            font.family: ThemeManager.fontFamily
            font.pixelSize: ThemeManager.fontSizeSm
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: ThemeManager.spacing
        }
        Row {
            visible: root._otherMons.length > 0
            Layout.alignment: Qt.AlignHCenter
            spacing: root._gap
            Repeater {
                model: root._otherMons
                delegate: ScreenCell {
                    required property var modelData   // HyprlandMonitor
                    mon: modelData
                }
            }
        }

        Text {
            visible: root.keyboard
            text: root._level === "ws"
                ? "Arrows select · Tab windows · Enter go · 1-0 workspace · Esc close"
                : "Arrows select · Shift+arrow or Shift+1-0 move · Enter focus · Esc back"
            color: ThemeManager.onSurfaceVariant
            font.family: ThemeManager.fontFamily
            font.pixelSize: ThemeManager.fontSizeSm
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            Layout.topMargin: ThemeManager.spacing
        }
    }

    // Cell representing another monitor's active workspace: shows its windows,
    // accepts dropped windows (→ move to that monitor), click focuses it.
    component ScreenCell: Rectangle {
        id: sc
        property var mon                                   // HyprlandMonitor
        readonly property var ipc: mon?.lastIpcObject ?? ({})
        readonly property var aws: mon?.activeWorkspace ?? null
        readonly property real _scale: ipc.scale ? ipc.scale : 1
        readonly property real _lw: ipc.width  ? ipc.width  / _scale : 1
        readonly property real _lh: ipc.height ? ipc.height / _scale : 1
        readonly property real _mx: ipc.x ?? 0
        readonly property real _my: ipc.y ?? 0
        readonly property bool kbdSel: root.keyboard && root._curKey === "mon:" + (mon?.name ?? "")
        property bool dropHover: false
        property bool hovered: false

        height: root.cellH
        width:  Math.round(root.cellH * (_lh > 0 ? _lw / _lh : 1.6))
        radius: ThemeManager.chipRadius
        color:  kbdSel ? ThemeManager.secondaryContainer
              : hovered ? ThemeManager.surfaceContainerHigh : ThemeManager.surfaceContainer
        border.width: (dropHover || kbdSel) ? 2 : 1
        border.color: dropHover ? ThemeManager.tertiary
                    : kbdSel ? ThemeManager.primary
                             : Qt.rgba(ThemeManager.onSurface.r, ThemeManager.onSurface.g, ThemeManager.onSurface.b, 0.10)
        clip: true

        DropArea {
            anchors.fill: parent
            onEntered: sc.dropHover = true
            onExited:  sc.dropHover = false
            onDropped: (drop) => {
                sc.dropHover = false
                if (root._dragAddr !== "" && sc.aws)
                    root._moveWin(root._dragAddr, sc.aws.id)
            }
        }

        // Windows in this monitor's active workspace
        Repeater {
            model: sc.aws ? (sc.aws.toplevels?.values ?? []) : []
            delegate: Item {
                id: scWin
                required property var modelData
                readonly property var wipc: modelData.lastIpcObject ?? ({})
                readonly property bool _ok: wipc.at !== undefined && wipc.size !== undefined
                z: 1
                visible: _ok
                opacity: (root._dragging && root._dragAddr === (wipc.address ?? "_")) ? 0 : 1
                x:      _ok ? sc.width  * Math.max(0, Math.min(1, (wipc.at[0]   - sc._mx) / sc._lw)) : 0
                y:      _ok ? sc.height * Math.max(0, Math.min(1, (wipc.at[1]   - sc._my) / sc._lh)) : 0
                width:  _ok ? sc.width  * Math.max(0.04, Math.min(1, wipc.size[0] / sc._lw)) : 0
                height: _ok ? sc.height * Math.max(0.04, Math.min(1, wipc.size[1] / sc._lh)) : 0

                WindowTile {
                    anchors.fill: parent
                    anchors.margins: 1
                    toplevel: scWin.modelData.wayland ?? null
                    appClass: scWin.wipc.class ?? ""
                    live: root.visible
                    selected: root.keyboard && root._level === "win" && root._selWin === (scWin.wipc.address ?? "")
                }

                // Drag to another cell/screen to move; plain click focuses this screen.
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: root._dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                    property bool _moved: false
                    onPressed: _moved = false
                    onPositionChanged: (m) => {
                        if (!pressed) return
                        const g = mapToItem(root, m.x, m.y)
                        _dragProxy.x = g.x - _dragProxy.width / 2
                        _dragProxy.y = g.y - _dragProxy.height / 2
                        if (!root._dragging) {
                            root._dragAddr    = scWin.wipc.address ?? ""
                            root._dragClass   = (scWin.wipc.class ?? "")
                            root._dragWayland = scWin.modelData.wayland
                        }
                        _moved = true
                    }
                    onReleased: {
                        if (root._dragging) _dragProxy.Drag.drop()
                        root._dragAddr    = ""
                        root._dragWayland = null
                        if (!_moved && sc.aws) { const ws = sc.aws; root._finish(() => ws.activate()) }
                    }
                }
            }
        }

        // Monitor name + active workspace badge
        Rectangle {
            anchors { top: parent.top; left: parent.left; margins: 5 }
            height: 18; radius: 9
            width: _scLabel.implicitWidth + 14
            color: Qt.rgba(ThemeManager.surface.r, ThemeManager.surface.g, ThemeManager.surface.b, 0.75)
            Text {
                id: _scLabel
                anchors.centerIn: parent
                text: (sc.mon?.name ?? "?")
                color: ThemeManager.onSurface
                font.family: ThemeManager.fontFamily
                font.pixelSize: 10; font.weight: Font.Bold
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: sc.hovered = containsMouse
            onClicked: { const ws = sc.aws; root._finish(() => { if (ws) ws.activate() }) }
        }
    }

    // Floating drag proxy: a live preview of the window following the cursor.
    Item {
        id: _dragProxy
        width: 132
        height: Math.round(132 / root._aspect)
        z: 1000
        visible: root._dragging
        Drag.active:    root._dragging
        Drag.hotSpot.x: width / 2
        Drag.hotSpot.y: height / 2

        WindowTile {
            anchors.fill: parent
            radius: 6
            opacity: 0.97
            toplevel: root._dragWayland
            appClass: root._dragClass
            live: root._dragging
            selected: true
            iconSize: 32
        }
    }
}

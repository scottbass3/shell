import QtQuick
import "../../theme"
import "../../services"

// Small audio spectrum for the bar, fed by CavaService. It follows everything
// the system plays (music, video calls…), not only MPRIS players. Turned on in
// Settings → Bar → Widgets; needs cava.
Item {
    id: root

    readonly property int count: 16          // bars drawn (cava's 48 averaged by group)
    readonly property int maxH: 16

    // Hidden while cava isn't delivering frames (missing capture source…).
    // Parents bind to `shown`, not `visible`: `visible` also reads false while
    // an ancestor is hidden, so it could never bring a hidden parent back.
    readonly property bool shown: CavaService.barActive && CavaService.producing
    visible: shown

    // Average cava's bars into `count` groups, then lift quiet levels (sqrt) so
    // speech in a call still shows on a 16 px strip.
    readonly property var _levels: {
        const src = CavaService.levels
        const out = []
        if (!src || !src.length) return out
        const per = src.length / count
        for (let i = 0; i < count; i++) {
            const a = Math.floor(i * per), b = Math.max(a + 1, Math.floor((i + 1) * per))
            let sum = 0
            for (let k = a; k < b; k++) sum += src[k] || 0
            out.push(Math.sqrt(sum / (b - a)))
        }
        return out
    }
    readonly property bool _silent: !_levels.some(v => v > 0.15)

    implicitWidth:  _row.implicitWidth
    implicitHeight: maxH

    Row {
        id: _row
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        opacity: root._silent ? 0.35 : 1
        Behavior on opacity { NumberAnimation { duration: 300 } }

        Repeater {
            model: root.count
            delegate: Rectangle {
                required property int index
                anchors.verticalCenter: parent.verticalCenter
                width: 2; radius: 1
                // Grows from the centre line both ways.
                height: 2 + (root._levels[index] || 0) * (root.maxH - 2)
                color: ThemeManager.primary
                Behavior on height { NumberAnimation { duration: 80; easing.type: Easing.OutQuad } }
            }
        }
    }
}

import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"

// Pending package updates grouped by source, with check and upgrade actions.
Item {
    id: root

    implicitWidth:  300
    implicitHeight: _col.implicitHeight + 24

    readonly property var _labels: ({
        pacman: "Pacman", aur: "AUR", apt: "APT", dnf: "DNF",
        zypper: "Zypper", apk: "APK", xbps: "XBPS", flatpak: "Flatpak", check: "Check"
    })

    // Flat list of headers and packages: ListView only builds the visible rows,
    // which matters with hundreds of pending updates.
    readonly property var _rows: {
        const groups = {}
        for (const p of UpdateService.packages) {
            if (!groups[p.source]) groups[p.source] = []
            groups[p.source].push(p.name)
        }
        const rows = []
        for (const source in groups) {
            rows.push({ header: true, text: (_labels[source] ?? source) + " (" + groups[source].length + ")" })
            for (const name of groups[source].slice().sort()) rows.push({ header: false, text: name })
        }
        return rows
    }

    ColumnLayout {
        id: _col
        anchors { top: parent.top; left: parent.left; right: parent.right; margins: 12 }
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: UpdateService.checking ? "Checking for updates…"
                    : UpdateService.count === 0 ? "No pending updates"
                    : UpdateService.count + (UpdateService.count === 1 ? " update" : " updates")
                color: ThemeManager.onSurfaceVariant
                font.family: ThemeManager.fontFamily
                font.pixelSize: ThemeManager.fontSizeSm; font.weight: Font.Medium
            }
            Rectangle {
                implicitWidth: 24; implicitHeight: 20; radius: ThemeManager.chipRadius
                color: _checkMa.containsMouse
                    ? Qt.rgba(ThemeManager.onSurface.r, ThemeManager.onSurface.g, ThemeManager.onSurface.b, 0.08)
                    : "transparent"
                Text {
                    anchors.centerIn: parent
                    text: "󰜉"
                    color: UpdateService.checking ? ThemeManager.primary : ThemeManager.onSurfaceVariant
                    font.family: ThemeManager.fontFamily; font.pixelSize: 13
                }
                MouseArea {
                    id: _checkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: UpdateService.check()
                }
            }
        }

        Text {
            visible: UpdateService.note !== ""
            Layout.fillWidth: true
            text: UpdateService.note
            wrapMode: Text.WordWrap
            color: ThemeManager.onSurfaceVariant
            font.family: ThemeManager.fontFamily; font.pixelSize: ThemeManager.fontSizeSm
        }

        ListView {
            Layout.fillWidth: true
            implicitHeight: Math.min(contentHeight, 280)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root._rows
            delegate: Text {
                required property var modelData
                width: ListView.view.width
                height: modelData.header ? 24 : 20
                leftPadding: modelData.header ? 0 : 8
                verticalAlignment: Text.AlignVCenter
                text: modelData.text
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: modelData.header ? ThemeManager.primary : ThemeManager.onSurface
                font.family: ThemeManager.fontFamily
                font.pixelSize: ThemeManager.fontSizeSm
                font.weight: modelData.header ? Font.Bold : Font.Normal
            }
        }

        Text {
            visible: UpdateService.errors.length > 0
            Layout.fillWidth: true
            text: UpdateService.errors.map(e => (root._labels[e.source] ?? e.source) + ": " + e.reason).join("\n")
            wrapMode: Text.WordWrap
            color: ThemeManager.error
            font.family: ThemeManager.fontFamily; font.pixelSize: ThemeManager.fontSizeSm
        }

        Rectangle {
            visible: UpdateService.count > 0
            Layout.fillWidth: true
            implicitHeight: 30
            radius: ThemeManager.chipRadius
            color: ThemeManager.primary
            opacity: !UpdateService.canUpgrade ? 0.4 : _upgradeMa.containsMouse ? 0.85 : 1
            Text {
                anchors.centerIn: parent
                text: UpdateService.canUpgrade ? "Update in a terminal" : "No terminal found"
                color: ThemeManager.onPrimary
                font.family: ThemeManager.fontFamily
                font.pixelSize: ThemeManager.fontSizeSm; font.weight: Font.Medium
            }
            MouseArea {
                id: _upgradeMa; anchors.fill: parent; hoverEnabled: true
                enabled: UpdateService.canUpgrade
                cursorShape: Qt.PointingHandCursor
                onClicked: { UpdateService.upgrade(); PopoutService.close() }
            }
        }
    }
}

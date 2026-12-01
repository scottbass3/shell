import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"

// Configured keyboard layouts; click one to switch to it.
Item {
    id: root

    implicitWidth:  230
    implicitHeight: _col.implicitHeight + ThemeManager.spacingLg * 2

    ColumnLayout {
        id: _col
        anchors {
            top: parent.top; left: parent.left; right: parent.right
            margins: ThemeManager.spacingLg
        }
        spacing: 2

        Text {
            text:           "Keyboard layout"
            color:          ThemeManager.onSurfaceVariant
            font.family:    ThemeManager.fontFamily
            font.pixelSize: ThemeManager.fontSizeSm
            font.weight:    Font.Medium
            Layout.bottomMargin: 4
        }

        Repeater {
            model: KeyboardService.layouts
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool active: KeyboardService.activeIndex === index

                Layout.fillWidth: true
                implicitHeight:   34

                Rectangle {
                    anchors.fill: parent; radius: 8
                    color: row.active
                        ? Qt.rgba(ThemeManager.primary.r, ThemeManager.primary.g,
                                  ThemeManager.primary.b, _ma.containsMouse ? 0.20 : 0.13)
                        : (_ma.containsMouse
                           ? Qt.rgba(ThemeManager.onSurface.r, ThemeManager.onSurface.g,
                                     ThemeManager.onSurface.b, 0.08)
                           : "transparent")
                    Behavior on color { ColorAnimation { duration: 100 } }
                }

                RowLayout {
                    anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                    spacing: 10

                    Text {
                        text:             row.modelData.code.toUpperCase()
                        color:            row.active ? ThemeManager.primary : ThemeManager.onSurfaceVariant
                        font.family:      ThemeManager.fontFamily
                        font.pixelSize:   ThemeManager.fontSizeSm
                        font.weight:      Font.Bold
                        Layout.preferredWidth: 26
                    }
                    Text {
                        text:             row.modelData.name
                        color:            row.active ? ThemeManager.primary : ThemeManager.onSurface
                        font.family:      ThemeManager.fontFamily
                        font.pixelSize:   ThemeManager.fontSizeMd
                        elide:            Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                MouseArea {
                    id: _ma
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: KeyboardService.select(row.index)
                }
            }
        }
    }
}

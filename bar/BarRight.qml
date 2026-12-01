import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"
import "../widgets/bar"

RowLayout {
    id: root

    required property var barScreen

    spacing: 6

    // Status row (network/bt/mic/audio/battery) is an opt-in group.
    readonly property bool _showStatus: SettingsService.get("bar.widgets.status", true)

    // ── Media: audio visualizer + track (sets its own visibility) ─────────
    MediaIndicator  { id: _media; barScreen: root.barScreen; Layout.alignment: Qt.AlignVCenter }
    // Dropped when the tray is empty: the status row brings its own.
    BarSeparator    { visible: _media.shown && _tray.shown; Layout.alignment: Qt.AlignVCenter }

    // ── Tray ──────────────────────────────────────────────────────────────
    Tray {
        id: _tray
        barScreen:        root.barScreen   // hide list + special-ws map come from Settings → Tray
        Layout.alignment: Qt.AlignVCenter
    }

    // ── Package updates (sets its own visibility) ─────────────────────────
    // Only when something stands before it (tray icons or the visualizer).
    BarSeparator { visible: _updates.shown && (_tray.shown || _media.shown); Layout.alignment: Qt.AlignVCenter }
    Updates      { id: _updates; barScreen: root.barScreen; Layout.alignment: Qt.AlignVCenter }

    // ── Keyboard layout (sets its own visibility) ─────────────────────────
    BarSeparator   { visible: _kbd.shown && (_tray.shown || _viz.visible || _updates.shown); Layout.alignment: Qt.AlignVCenter }
    KeyboardLayout { id: _kbd; barScreen: root.barScreen; Layout.alignment: Qt.AlignVCenter }

    BarSeparator { visible: root._showStatus; Layout.alignment: Qt.AlignVCenter }

    // ── Status group (opt-in) ─────────────────────────────────────────────
    NetworkStatus   { visible: root._showStatus; barScreen: root.barScreen; Layout.alignment: Qt.AlignVCenter }
    BarSeparator    { visible: root._showStatus; Layout.alignment: Qt.AlignVCenter }
    BluetoothStatus { visible: root._showStatus; barScreen: root.barScreen; Layout.alignment: Qt.AlignVCenter }
    BarSeparator    { visible: root._showStatus; Layout.alignment: Qt.AlignVCenter }
    Microphone      { visible: root._showStatus; barScreen: root.barScreen; Layout.alignment: Qt.AlignVCenter }
    Audio           { visible: root._showStatus; barScreen: root.barScreen; Layout.alignment: Qt.AlignVCenter }
    // Battery on laptops; elsewhere, a power profile button takes its place so
    // the profile popout stays reachable. Both decide when they apply (`shown`).
    BarSeparator    { visible: root._showStatus && (_battery.shown || _profile.shown); Layout.alignment: Qt.AlignVCenter }
    Battery         { id: _battery; visible: root._showStatus && _battery.shown; barScreen: root.barScreen; Layout.alignment: Qt.AlignVCenter }
    PowerProfileButton { id: _profile; visible: root._showStatus && _profile.shown; barScreen: root.barScreen; Layout.alignment: Qt.AlignVCenter }

    BarSeparator { Layout.alignment: Qt.AlignVCenter }

    // ── Notifications ─────────────────────────────────────────────────────
    NotifButton {
        barScreen: root.barScreen
        Layout.alignment: Qt.AlignVCenter
    }

    BarSeparator { Layout.alignment: Qt.AlignVCenter }

    // ── Power ─────────────────────────────────────────────────────────────
    PowerButton {
        barScreen:        root.barScreen
        Layout.alignment: Qt.AlignVCenter
    }
}

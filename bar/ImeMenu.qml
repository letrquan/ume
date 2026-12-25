import QtQuick
import Quickshell
import qs.common
import qs.services

// The menu of unikey-wl's key cap (ImeKey), looking like a tray app's
// (TrayMenu):
//   ◉ Tiếng Việt
//   ○ English
//   ─────
//   ⟳ Restart UniKey
//   ⏻ Turn UniKey off        ← or on
//   ─────
//   ⚙ Open UniKey            ← its window
// Always the same rows (off: the ones that need it on are dimmed), because
// an open popup must not change size (see TrayMenu).
PopupWindow {
    id: root

    signal dismissed()

    readonly property bool off: OsdState.unikeyOff

    color: "transparent"
    grabFocus: true
    implicitWidth: 220
    implicitHeight: 5 * 34 + 2 * 9 + 12
    onVisibleChanged: if (!visible) dismissed()

    component Entry: TrayMenuRow {
        // What the UniKey app is asked to do.
        property string command: ""
        width: rows.width
        onActivated: {
            OsdState.unikey(command);
            root.visible = false;
        }
    }

    Glass {
        anchors.fill: parent
        radius: 18
        color: Style.pane(0.92)
        opacity: 0
        Component.onCompleted: opacity = 1

        Behavior on opacity {
            NumberAnimation { duration: Motion.contentIn; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
        }

        Column {
            id: rows
            x: 6
            y: 6
            width: parent.width - 12

            Entry {
                label: "Tiếng Việt"
                command: "vi"
                enabled: !root.off
                buttonType: QsMenuButtonType.RadioButton
                checkState: !root.off && OsdState.unikeyCode === "VI" ? Qt.Checked : Qt.Unchecked
            }
            Entry {
                label: "English"
                command: "en"
                enabled: !root.off
                buttonType: QsMenuButtonType.RadioButton
                checkState: !root.off && OsdState.unikeyCode === "EN" ? Qt.Checked : Qt.Unchecked
            }
            TrayMenuRow { width: rows.width; separator: true }
            Entry {
                label: "Restart UniKey"
                command: "restart"
                enabled: !root.off
                glyph: "restart_alt"
            }
            Entry {
                label: root.off ? "Turn UniKey on" : "Turn UniKey off"
                command: root.off ? "on" : "off"
                glyph: "power_settings_new"
            }
            TrayMenuRow { width: rows.width; separator: true }
            TrayMenuRow {
                width: rows.width
                label: "Open UniKey"
                glyph: "tune"
                onActivated: {
                    OsdState.runIme([OsdState.unikeyApp]);
                    root.visible = false;
                }
            }
        }
    }
}

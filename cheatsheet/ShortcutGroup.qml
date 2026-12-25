import QtQuick
import qs.common

// A titled group of shortcuts ("Windows", "Workspaces"…) on a soft card.
// `shown` (0-1) slides it up and fades it in when the sheet opens.
// Style.panelCalm: corners concentric with the sheet's (radiusPanel minus
// its 16 px), the title and its symbol in the quiet text color.
Item {
    id: root

    readonly property bool calm: Style.panelCalm

    // { title, rows }
    required property var group
    property real shown: 1

    // Header + rows + padding; CheatSheetView uses the same sum to split the
    // groups into columns.
    implicitHeight: column.implicitHeight + 16
    opacity: shown

    transform: Translate {
        y: (1 - root.shown) * 14
    }

    // A symbol for the usual groups.
    readonly property string symbol: ({
        "Apps": "apps",
        "Windows": "select_window",
        "Focus": "center_focus_strong",
        "Move windows": "open_with",
        "Monitors": "desktop_windows",
        "Layout": "dashboard",
        "Workspaces": "view_week",
        "Mouse": "mouse",
        "Touchpad gestures": "swipe",
        "Shell": "widgets",
        "Screenshots": "screenshot_region",
        "Media & brightness": "music_note"
    })[group.title] ?? "keyboard"

    Rectangle {
        anchors.fill: parent
        radius: root.calm ? Style.inner(Style.radiusPanel, 16) : 20
        color: Style.alpha(Colors.surfaceContainerHigh, 0.6)
    }

    Column {
        id: column
        x: root.calm ? 12 : 14
        y: 8
        width: parent.width - x * 2

        Row {
            height: 28
            spacing: 8

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: root.symbol
                size: root.calm ? Style.iconS : 17
                color: root.calm ? Colors.textOnSurfaceVariant : Colors.primary
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.group.title
                role: "label"
                color: root.calm ? Colors.textOnSurfaceVariant : Colors.primary
            }
        }

        Repeater {
            model: root.group.rows

            ShortcutRow {
                required property var modelData
                width: column.width
                row: modelData
            }
        }
    }
}

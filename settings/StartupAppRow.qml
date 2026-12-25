import QtQuick
import qs.common
import qs.control
import qs.services

// One app of Settings › Startup apps (services/Autostart.qml):
//   (icon) Ghost Downloader                             ✕  [switch]
//          Ghost-Downloader-3.bin --silence
// ✕ (while the pointer is on the row) takes it off the list, its entry to
// the trash; it asks once more. The line under the name says when the app
// isn't installed any more, or why a change didn't work.
// A row of its own (SettingRow kind "custom"): `row` is its Sections data,
// `row.file` the entry's file name.
Item {
    id: root

    readonly property bool calm: Style.panelCalm
    property var row
    readonly property string file: row?.file ?? ""
    readonly property var app: Autostart.entries[file] ?? null
    readonly property bool failed: Autostart.problem !== "" && Autostart.problemFile === file
    readonly property bool missing: app?.missing ?? false
    // ✕ was pressed once.
    property bool armed: false

    implicitHeight: Math.max(58, texts.implicitHeight + 24)

    // The program without its folders, and what it's given.
    function commandText() {
        const m = /^(?:"([^"]*)"|(\S+))(.*)$/.exec(app?.command ?? "");
        return m ? (m[1] ?? m[2]).split("/").pop() + m[3].replace(/\s*%[a-zA-Z]\b/g, "") : "";
    }

    HoverHandler {
        id: hover
    }
    Timer {
        id: disarm
        interval: 3000
        onTriggered: root.armed = false
    }

    AppIcon {
        id: icon
        x: root.calm ? 16 : 18
        anchors.verticalCenter: parent.verticalCenter
        implicitSize: 32
        source: root.app?.icon ?? ""
        name: root.app?.name ?? ""
        opacity: root.app?.state === "on" && !root.missing ? 1 : 0.5
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
    }

    Column {
        id: texts
        anchors.left: icon.right
        anchors.leftMargin: 12
        anchors.right: controls.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        StyledText {
            width: parent.width
            text: root.app?.name ?? root.row?.label ?? ""
            role: "title"
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
        StyledText {
            width: parent.width
            text: root.failed ? Autostart.problem
                : root.missing ? "Not installed any more (" + root.commandText() + ")"
                : root.commandText()
            visible: text !== ""
            role: "caption"
            color: root.failed ? Colors.error : Colors.textOnSurfaceVariant
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
    }

    Row {
        id: controls
        anchors.right: parent.right
        anchors.rightMargin: root.calm ? 16 : 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Clickable {
            objectName: "startupRemove"
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: 30
            padding: root.armed ? 12 : 0
            opacity: hover.hovered || root.armed ? 1 : 0
            enabled: opacity > 0.5
            onClicked: {
                if (root.armed) {
                    root.armed = false;
                    Autostart.remove(root.file);
                } else {
                    root.armed = true;
                    disarm.restart();
                }
            }

            Behavior on opacity { NumberAnimation { duration: Motion.fast } }

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.armed
                name: "close"
                size: 18
                color: Colors.textOnSurfaceVariant
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.armed
                text: "Remove?"
                role: "label"
                color: Colors.error
            }
        }

        Toggle {
            objectName: "startupToggle"
            anchors.verticalCenter: parent.verticalCenter
            checked: root.app?.state === "on"
            onFlipped: Autostart.turn(root.file, !checked)
        }
    }
}

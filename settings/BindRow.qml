import QtQuick
import qs.common
import qs.services
import qs.cheatsheet

// Settings › Keyboard shortcuts: one mango bind (or a few doing the same, as
// the cheat sheet puts them: Super 1–9, Super+Enter / T).
//   Terminal                                  [⌘ Super] [Enter] / [T]  ( Edit )
//   binds.conf, lines 12 and 13
// The keys are the cheat sheet's key chips. Edit opens the file at the first
// bind's line (services/ConfigEdit.qml). Keys bound twice: a quiet ⚠ and,
// under the name, which one mango uses.
// A row of its own (SettingRow kind "custom"): `row` is its Sections data,
// `row.bind` the cheat sheet row (services/binds.js).
Item {
    id: root

    readonly property bool calm: Style.panelCalm
    property var row
    readonly property var bind: row?.bind ?? null
    readonly property var conflicts: bind?.conflicts ?? []
    // Another bind on the same keys comes first: this one never runs.
    readonly property bool shadowed: conflicts.some(c => c.before)

    implicitHeight: Math.max(54, texts.implicitHeight + 20)

    function captionText() {
        if (!bind)
            return "";
        if (conflicts.length > 0) {
            const c = conflicts.find(c => c.before) ?? conflicts[0];
            const at = "“" + c.desc + "” (" + ShortcutsPage.fileName(c.file) + ", line " + c.line + ")";
            return shadowed ? "Never runs: " + at + " has the same keys first"
                : "Same keys as " + at + ", which never runs";
        }
        return ShortcutsPage.where(bind.where);
    }

    Column {
        id: texts
        anchors.left: parent.left
        anchors.leftMargin: root.calm ? 16 : 18
        anchors.right: controls.left
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        StyledText {
            width: parent.width
            text: root.bind?.desc ?? ""
            role: "title"
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
        Row {
            width: parent.width
            spacing: 4

            Icon {
                id: warn
                anchors.verticalCenter: parent.verticalCenter
                visible: root.conflicts.length > 0
                name: "warning"
                size: 14
                color: Colors.textOnSurfaceVariant
            }
            StyledText {
                width: parent.width - (warn.visible ? warn.width + parent.spacing : 0)
                text: root.captionText()
                role: "caption"
                color: Colors.textOnSurfaceVariant
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
            }
        }
    }

    Row {
        id: controls
        anchors.right: parent.right
        anchors.rightMargin: root.calm ? 16 : 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12

        // The keys, as on the cheat sheet (keys doing the same split by "/").
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Repeater {
                model: root.bind?.combos ?? []

                Row {
                    id: combo
                    required property var modelData
                    required property int index

                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: combo.index > 0
                        text: "/"
                        rightPadding: 2
                        color: Colors.textOnSurfaceVariant
                        opacity: 0.6
                    }
                    Repeater {
                        model: combo.modelData.chips

                        KeyChip {
                            required property var modelData
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.text
                            icon: modelData.icon
                        }
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: combo.modelData.note !== ""
                        text: combo.modelData.note
                        role: "caption"
                        color: Colors.textOnSurfaceVariant
                    }
                }
            }
        }

        // Edit: the file at this line.
        MouseArea {
            id: edit
            objectName: "bindEdit"
            anchors.verticalCenter: parent.verticalCenter
            width: label.implicitWidth + 28
            height: 30
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                const w = root.bind?.where?.[0];
                if (w)
                    ConfigEdit.open(w.file, w.line);
            }

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: root.calm ? Style.alpha(Colors.textOnSurface, Style.fill(edit.containsMouse, edit.pressed))
                    : Colors.secondaryContainer
                Behavior on color { ColorAnimation { duration: Motion.fast } }

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: Colors.textOnSurface
                    opacity: root.calm ? 0 : edit.pressed ? Style.pressTint : edit.containsMouse ? Style.hoverTint : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                }
            }

            StyledText {
                id: label
                anchors.centerIn: parent
                text: "Edit"
                role: "label"
                color: root.calm ? Colors.textOnSurface : Colors.textOnSecondaryContainer
            }
        }
    }
}

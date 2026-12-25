import QtQuick
import qs.common
import qs.services

// Settings › Keyboard shortcuts: the filter at the top of the page. Type a
// word from what a key does or the key itself (Super, Print, workspace);
// only those rows stay (ShortcutsPage.query). Esc empties it, then the
// window's Esc goes on as usual.
//   ( 🔍 Filter shortcuts                       12 of 77 )
// A row of its own (SettingRow kind "custom"): `row` is its Sections data.
Item {
    id: root

    readonly property bool calm: Style.panelCalm
    property var row

    implicitHeight: 60

    Rectangle {
        id: field
        x: root.calm ? 12 : 14
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - x * 2
        height: 40
        radius: height / 2
        color: Style.alpha(Colors.textOnSurface, root.calm ? (input.activeFocus ? Style.fillHover : Style.fillRest) : input.activeFocus ? 0.12 : 0.07)
        border.width: input.activeFocus ? 2 : 0
        border.color: Colors.primary

        Icon {
            id: lens
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            name: "search"
            size: root.calm ? Style.iconM : 19
            color: input.activeFocus ? Colors.primary : Colors.textOnSurfaceVariant
        }

        TextInput {
            id: input
            objectName: "bindFilter"
            anchors.left: lens.right
            anchors.leftMargin: 10
            anchors.right: count.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            // Back on the page after a reread (the page is built again). Not
            // a binding: it would commit the word the IME is still composing.
            Component.onCompleted: {
                ShortcutsPage.filterBack();
                text = ShortcutsPage.query;
            }
            Component.onDestruction: ShortcutsPage.filterGone()
            color: Colors.textOnSurface
            selectionColor: Style.alpha(Colors.primary, 0.4)
            selectedTextColor: Colors.textOnSurface
            selectByMouse: true
            font.family: Style.font
            font.pixelSize: Style.textSize("body")
            font.variableAxes: ({ "wght": 500, "ROND": 100 })
            clip: true
            // displayText: with the word the IME is still composing.
            onDisplayTextChanged: ShortcutsPage.query = displayText

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: "Filter shortcuts: a key or what it does"
                font.pixelSize: Style.textSize("body")
                color: Colors.textOnSurfaceVariant
                opacity: 0.7
                visible: input.displayText === ""
            }

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape && input.text !== "") {
                    input.text = "";
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                    event.accepted = true;      // not another section while typing
                }
            }
        }

        StyledText {
            id: count
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            text: ShortcutsPage.query.trim() === "" ? ShortcutsPage.rowCount + " shortcuts"
                : ShortcutsPage.shownCount + " of " + ShortcutsPage.rowCount
            role: "caption"
            font.features: ({ "tnum": 1 })
            color: Colors.textOnSurfaceVariant
        }
    }
}

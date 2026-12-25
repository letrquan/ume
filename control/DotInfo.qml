import QtQuick
import qs.common

// A quiet row of the dots look's control center: a symbol, a name, and a
// number, or how much is used as a row of dots with its percent.
MouseArea {
    id: root

    property string icon: ""
    property string label: ""
    property int number: 0
    property real percent: -1           // 0-100; -1 = not known yet
    property string note: ""            // instead of the percent
    readonly property bool navRow: true
    readonly property real navRadius: Style.radiusS

    implicitHeight: 28
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor

    Rectangle {
        anchors.fill: parent
        anchors.margins: -2
        visible: root.containsMouse
        radius: Style.radiusS
        color: "#161616"
    }
    Icon {
        x: 11
        anchors.verticalCenter: parent.verticalCenter
        name: root.icon
        size: 22
        color: Colors.textOnSurfaceVariant
    }
    StyledText {
        x: 50
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        role: "title"
    }
    DotText {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: root.number > 0
        px: 27
        text: root.number
    }
    DotRow {
        x: 112
        width: 204
        height: parent.height
        visible: root.percent >= 0 && root.note === ""
        value: root.percent / 100
    }
    StyledText {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: root.number === 0
        text: root.note !== "" ? root.note : root.percent >= 0 ? Math.round(root.percent) + "%" : "…"
        role: "title"
        color: root.note !== "" ? Colors.textOnSurfaceVariant : Colors.textOnSurface
    }
}

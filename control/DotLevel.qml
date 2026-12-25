import QtQuick
import qs.common

// A level in the dots look's control center: the symbol (click: mute), a row
// of dots with a round knob, the number, and a small button at the end.
// Behaves as control/LevelSlider.qml does: drag, click anywhere, scroll, the
// keys (control/KeyNav.qml).
Item {
    id: root

    property real value: 0              // 0-1, from the system
    property string icon: ""
    property bool muted: false
    property bool canMute: true
    property string action: ""          // the button's symbol, "" = none
    property bool actionOn: false

    signal moved(real value)
    signal iconClicked()
    signal actionClicked()

    // While dragging, show where the finger is, not the system's echo.
    property bool dragging: false
    property real dragValue: 0
    readonly property real shown: Math.max(0, Math.min(1, dragging ? dragValue : keyValue >= 0 ? keyValue : value))
    readonly property int percent: Math.round(shown * 100)

    property real keyValue: -1
    Timer {
        id: keyRest
        interval: 800
        onTriggered: root.keyValue = -1
    }

    implicitHeight: 34

    MouseArea {
        id: symbol
        readonly property string navKind: root.canMute ? "" : "skip"
        x: 5
        width: 34
        height: 34
        enabled: root.canMute
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.iconClicked()

        Rectangle {
            anchors.fill: parent
            radius: 17
            visible: symbol.containsMouse
            color: Style.dotButton
        }
        Icon {
            anchors.centerIn: parent
            name: root.icon
            size: 23
            fill: root.muted ? 0 : 1
            color: root.muted ? Colors.outline : Colors.textOnSurface
        }
    }

    DotRow {
        id: dots
        x: 46
        width: 240
        height: parent.height
        knob: 8
        value: root.shown
        on: root.muted ? Colors.outline : Colors.textOnSurface
    }
    MouseArea {
        id: slide

        readonly property string navKind: "slider"
        readonly property real navRadius: height / 2
        function navStep(by) {
            root.keyValue = Math.max(0, Math.min(1, (root.keyValue >= 0 ? root.keyValue : root.value) + by));
            keyRest.restart();
            root.moved(root.keyValue);
        }
        function navActivate() {
            if (root.canMute)
                root.iconClicked();
        }
        function at(x) {
            return Math.max(0, Math.min(1, (x - dots.first) / (width - 2 * dots.first)));
        }

        anchors.fill: dots
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => {
            root.dragValue = at(mouse.x);
            root.dragging = true;
            root.moved(root.dragValue);
        }
        onPositionChanged: mouse => {
            if (!pressed)
                return;
            root.dragValue = at(mouse.x);
            root.moved(root.dragValue);
        }
        onReleased: root.dragging = false
        onCanceled: root.dragging = false
        onWheel: wheel => {
            const step = (wheel.angleDelta.y || -wheel.angleDelta.x) / 120 * 0.05;
            root.moved(Math.max(0, Math.min(1, root.value + step)));
        }
    }

    DotText {
        centred: true
        id: number
        x: 290
        width: 50
        horizontalAlignment: Text.AlignHCenter
        anchors.verticalCenter: parent.verticalCenter
        visible: !root.muted
        px: 24
        text: root.percent + "%"
    }
    StyledText {
        anchors.centerIn: number
        visible: root.muted
        text: "Off"
        color: Colors.outline
    }

    Clickable {
        x: parent.width - width
        implicitHeight: 34
        visible: root.action !== ""
        onClicked: root.actionClicked()
        Icon {
            name: root.action
            size: 21
            fill: root.actionOn ? 1 : 0
            color: root.actionOn ? Colors.textOnSurface : Colors.outline
        }
    }
}

import QtQuick

// Something clickable inside an island: a row of icons/text with a round
// hover highlight and a little squish when pressed (on springs with
// Style.pressPhysics). Never narrower than it is tall, so a single icon
// gets a circle.
MouseArea {
    id: root

    default property alias content: row.data
    property alias spacing: row.spacing
    property real padding: 6
    // Its tip on the bar, after a moment (common/Tooltips.qml): `tip` the
    // first line, `tipDetail` quieter lines under it, `tipShortcut` which
    // keys to show next to it ("mine:session", "func:switch_layout", looked
    // up in mango's binds by bar/TooltipView.qml). No tip: nothing happens.
    property string tip: ""
    property string tipDetail: ""
    property string tipShortcut: ""

    anchors.verticalCenter: parent?.verticalCenter
    implicitWidth: Math.max(row.implicitWidth + padding * 2, implicitHeight)
    implicitHeight: Style.itemHeight
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onContainsMouseChanged: {
        if (containsMouse ? Tooltips.hasTip(root) : Tooltips.hovered === root)
            Tooltips.hover(root, containsMouse);
    }
    onPressed: if (Tooltips.hovered === root || Tooltips.source === root) Tooltips.press(root)

    // Press physics (Style.pressPhysics): the light and what's on it sink in
    // together, from the middle, on springs (Motion.press*), as deep as
    // Motion.pressDepth allows for this size. Off: only the row squishes, on
    // a fixed curve.
    // (Its spring is made on the first press: Motion.pressSpring.)
    property SpringValue pressSpring: null
    readonly property real pressValue: pressSpring?.value ?? 1
    onPressedChanged: if (pressed && Style.pressPhysics && !pressSpring)
        pressSpring = Motion.pressSpring(root, () => root.pressed, () => Motion.pressDepth(root.width, root.height))

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Colors.textOnSurface
        opacity: root.pressed ? Style.pressTint : root.containsMouse ? Style.hoverTint : 0
        scale: Style.pressPhysics ? root.pressValue : 1

        Behavior on opacity {
            NumberAnimation { duration: Motion.fast; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.fastEffects }
        }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4
        scale: Style.pressPhysics ? root.pressValue : root.pressed ? Style.pressScale : 1

        Behavior on scale {
            enabled: !Style.pressPhysics
            NumberAnimation { duration: Motion.fast; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.fastSpatial }
        }
    }
}

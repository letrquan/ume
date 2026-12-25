import QtQuick
import QtQuick.Effects
import qs.common

// "Unlocks without a password for 5 s" and a thin line running out under
// it: under the lock's clock while lock.qml's grace lasts (only after the
// idle lock; Settings → Lock screen → Ask for the password after). Quiet:
// the lock's own white, small, no accent.
//
//   GraceNote { seconds: 5; ends: <ms since 1970>; color: "white"; shadow: true }
//
// shownAmount goes 0 → 1 while it's on (and back), for the parts below it to
// make room; with no grace it's 0, takes no space and draws nothing.
Item {
    id: root

    property int seconds: 0             // the whole grace
    property real ends: 0               // when it ends, ms since 1970 (0: none)
    property color color: "white"
    property bool shadow: false         // over a picture (the mac style)
    property real boost: 0              // 0 → 1: the picture behind is bright (a stronger shadow)

    readonly property bool on: seconds > 0 && ends > 0
    property real shownAmount: on ? 1 : 0
    Behavior on shownAmount {
        NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultSpatial }
    }

    // Whole seconds left, and how much of the line is left (0-1).
    property int secondsLeft: seconds
    property real amountLeft: 1
    readonly property int barWidth: 132

    implicitWidth: Math.max(label.implicitWidth, barWidth)
    implicitHeight: label.implicitHeight + 8 + 2
    opacity: shownAmount
    visible: shownAmount > 0.01

    // The seconds, looked at again just after each whole one goes by.
    function count() {
        const ms = Math.max(0, ends - Date.now());
        secondsLeft = Math.max(1, Math.ceil(ms / 1000));
        if (on && ms > 0) {
            tick.interval = ms % 1000 + 20;
            tick.restart();
        }
        return ms;
    }
    onOnChanged: {
        if (!on) {
            tick.stop();
            drain.stop();
            return;
        }
        const ms = count();
        drain.stop();
        amountLeft = seconds > 0 ? Math.min(1, ms / (seconds * 1000)) : 0;
        drain.duration = ms;
        drain.start();
    }
    NumberAnimation {
        id: drain
        target: root
        property: "amountLeft"
        to: 0
    }
    Timer {
        id: tick
        onTriggered: root.count()
    }

    Item {
        id: body
        anchors.fill: parent
        layer.enabled: root.shadow && root.visible
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.4 + 0.35 * root.boost)
            shadowBlur: 0.5 + 0.3 * root.boost
        }

        StyledText {
            id: label
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Unlocks without a password for " + root.secondsLeft + " s"
            color: root.color
            role: "label"
            opacity: 0.92
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: label.bottom
            anchors.topMargin: 8
            width: root.barWidth
            height: 2
            radius: 1
            color: Qt.rgba(root.color.r, root.color.g, root.color.b, 0.28)

            Rectangle {
                width: parent.width * root.amountLeft
                height: parent.height
                radius: 1
                color: root.color
                opacity: 0.9
            }
        }
    }
}

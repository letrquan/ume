import QtQuick
import qs.common

// A Material 3 switch: the thumb grows and shows a check when on.
// Style.pressPhysics: the thumb slides on a spring (Motion.knob*) and
// stretches behind itself with its speed (squash and stretch); the track's
// color, its edge and the check follow where it is on the way, and the
// thumb turns over halfway.
MouseArea {
    id: root

    property bool checked: false

    signal flipped()

    implicitWidth: 52
    implicitHeight: 32
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.flipped()

    // ---- Press physics: the knob on a spring ----
    readonly property bool springy: Style.pressPhysics
    // Where the thumb rests, off and on (its size changes them a little).
    readonly property real offX: 8 - (thumb.size - 16) / 2
    readonly property real onX: root.width - thumb.size - 4
    // (Made on its first flip, from where it was: Motion.knobSpring.)
    property SpringValue knob: null
    onCheckedChanged: if (springy && !knob)
        knob = Motion.knobSpring(root, checked ? offX : onX, () => root.checked ? root.onX : root.offX)
    readonly property bool sliding: springy && knob !== null
    // 0 = off, 1 = on, along the way (springy: where the knob is now).
    readonly property real p: !sliding ? (checked ? 1 : 0)
        : Math.max(0, Math.min(1, (knob.value - offX) / Math.max(1, onX - offX)))
    // Longer while it moves fast, a little flatter too.
    readonly property real stretch: sliding ? Math.min(Motion.knobStretchMax, Math.abs(knob.velocity) * Motion.knobStretch) : 0
    function mix(a: color, b: color, t: real): color {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t);
    }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.springy ? root.mix(Style.alpha(Colors.textOnSurface, 0.12), Colors.primary, root.p)
             : root.checked ? Colors.primary : Style.alpha(Colors.textOnSurface, 0.12)
        border.width: root.springy ? 2 * (1 - root.p) : root.checked ? 0 : 2
        border.color: Style.alpha(Colors.textOnSurface, 0.35)
        Behavior on color {
            enabled: !root.springy
            ColorAnimation { duration: Motion.fast }
        }
    }

    Rectangle {
        id: thumb
        property real size: root.pressed ? 28 : root.checked ? 24 : 16
        anchors.verticalCenter: parent.verticalCenter
        // Springy: it stretches backwards, so its front edge leads.
        x: root.sliding ? root.knob.value - (root.knob.velocity > 0 ? root.stretch : 0)
         : root.checked ? root.width - size - 4 : 8 - (size - 16) / 2
        width: size + root.stretch
        height: size - root.stretch / 6
        radius: height / 2
        // Springy: it changes over halfway, as in the demo (a blend would
        // leave it the track's own color in the middle).
        color: (root.sliding ? root.p > 0.5 : root.checked) ? Colors.textOnPrimary : Style.alpha(Colors.textOnSurface, 0.6)

        Behavior on x {
            enabled: !root.springy
            NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.fastSpatial }
        }
        Behavior on size {
            NumberAnimation { duration: Motion.fast; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.fastSpatial }
        }
        Behavior on color {
            ColorAnimation { duration: root.springy ? 120 : Motion.fast }
        }

        Icon {
            anchors.centerIn: parent
            name: "check"
            size: 15
            color: Colors.primary
            opacity: root.springy ? Math.max(0, root.p * 2 - 1) : root.checked ? 1 : 0
            Behavior on opacity {
                enabled: !root.springy
                NumberAnimation { duration: Motion.fast }
            }
        }
    }
}

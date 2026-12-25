import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// Volume, brightness or mic while it changes, in the dots look: a column of
// dots at the right edge of the screen, its symbol and its number beside it.
// Black behind it, so it reads over a white page too. Made by shell.qml only
// while it shows; the states (Caps Lock, Wi-Fi…) keep the pill (osd/).
PanelWindow {
    id: root

    required property ShellScreen modelData
    readonly property bool open: settle.settled
    Settle { id: settle }

    screen: modelData
    anchors.right: true
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: 112
    implicitHeight: 484
    color: "transparent"

    WlrLayershell.namespace: "mine-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    Rectangle {
        id: view
        readonly property int percent: Math.round(Math.max(0, Math.min(1, OsdState.value)) * 100)

        width: parent.width
        height: parent.height
        topLeftRadius: 30
        bottomLeftRadius: 30
        color: "black"
        opacity: root.open && OsdState.shown ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Motion.fast; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultEffects }
        }

        DotRow {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 12
            height: 442
            vertical: true
            spacing: 14
            dot: 3.6
            dotOff: 3.6
            off: "#3a3a3a"
            on: OsdState.muted ? Colors.outline : Colors.textOnSurface
            value: OsdState.value
        }
        Icon {
            anchors.horizontalCenter: number.horizontalCenter
            anchors.bottom: number.top
            anchors.bottomMargin: 6
            size: 22
            color: OsdState.muted ? Colors.outline : Colors.textOnSurface
            name: OsdState.kind === "brightness" ? "brightness_high"
                : OsdState.kind === "mic" ? (OsdState.muted ? "mic_off" : "mic")
                : OsdState.muted || view.percent === 0 ? "volume_off" : view.percent < 50 ? "volume_down" : "volume_up"
        }
        DotText {
            centred: true
            id: number
            x: 8
            width: 66
            horizontalAlignment: Text.AlignHCenter
            anchors.verticalCenter: parent.verticalCenter
            px: 30
            text: OsdState.muted ? "Off" : view.percent + "%"
            color: OsdState.muted ? Colors.outline : Colors.textOnSurface
        }
    }
}

import QtQuick
import qs.common
import qs.services
import "../services/displays.js" as Dp

// Settings › Displays: the screens drawn to scale as mango places them (its
// layout, after each one's scale and rotation), the built-in one with a
// laptop and "Built-in", the one with the focus a little brighter.
//   ╭──────────────╮╭───────────────────╮
//   │  💻 eDP-1     ││  🖥 HDMI-A-1        │
//   │  1920 × 1200  ││  2560 × 1440 · 1×   │
//   ╰──────────────╯╰───────────────────╯
// A row of its own (SettingRow kind "custom"): `row` is its Sections data.
Item {
    id: root

    readonly property bool calm: Style.panelCalm
    property var row

    readonly property var outs: Displays.outputs
    readonly property real pad: 20
    implicitHeight: 220

    // The box around every screen, in mango's layout.
    readonly property var box: {
        if (outs.length === 0)
            return { x: 0, y: 0, w: 1, h: 1 };
        const x0 = Math.min(...outs.map(o => o.x)), y0 = Math.min(...outs.map(o => o.y));
        const x1 = Math.max(...outs.map(o => o.x + o.width)), y1 = Math.max(...outs.map(o => o.y + o.height));
        return { x: x0, y: y0, w: Math.max(1, x1 - x0), h: Math.max(1, y1 - y0) };
    }
    readonly property real k: Math.min((width - pad * 2) / box.w, (height - pad * 2) / box.h)
    readonly property real ox: (width - box.w * k) / 2
    readonly property real oy: (height - box.h * k) / 2

    StyledText {
        anchors.centerIn: parent
        visible: root.outs.length === 0
        text: Displays.loaded ? "mango lists no screens" : "Asking mango…"
        role: "caption"
        color: Colors.textOnSurfaceVariant
    }

    Repeater {
        model: root.outs

        Rectangle {
            id: screen
            required property var modelData
            readonly property var o: modelData

            // A hair apart, so screens side by side read as two.
            x: root.ox + (o.x - root.box.x) * root.k + 2
            y: root.oy + (o.y - root.box.y) * root.k + 2
            width: Math.max(8, o.width * root.k - 4)
            height: Math.max(8, o.height * root.k - 4)
            radius: root.calm ? Style.radiusS : 10
            color: Style.alpha(Colors.textOnSurface, o.active ? Style.fillHover : Style.fillRest)
            border.width: 1
            border.color: Style.alpha(Colors.textOnSurface, o.active ? 0.28 : 0.14)

            Behavior on x { NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized } }
            Behavior on y { NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized } }
            Behavior on width { NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized } }
            Behavior on height { NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized } }

            Column {
                anchors.centerIn: parent
                width: parent.width - 16
                spacing: 2
                visible: parent.height > 56

                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: screen.o.internal ? "laptop" : "monitor"
                    size: root.calm ? Style.iconL : 24
                    color: Colors.textOnSurfaceVariant
                }
                StyledText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: screen.o.name + (screen.o.internal ? " · Built-in" : "")
                    role: "label"
                    elide: Text.ElideRight
                }
                StyledText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: screen.o.pixelWidth + " × " + screen.o.pixelHeight + " · " + Dp.num(screen.o.scale) + "×"
                    role: "caption"
                    font.features: ({ "tnum": 1 })
                    color: Colors.textOnSurfaceVariant
                    elide: Text.ElideRight
                }
            }
        }
    }
}

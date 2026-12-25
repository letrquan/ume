import QtQuick

// ume's mark: five petals and the middle, as dots.
Item {
    id: root

    property color color: Colors.textOnSurface
    implicitWidth: 20
    implicitHeight: 20

    Repeater {
        model: 6

        Rectangle {
            required property int index
            readonly property real k: root.width / 20
            readonly property real a: -Math.PI / 2 + index * 2 * Math.PI / 5
            width: (index < 5 ? 6 : 3.4) * k
            height: width
            radius: width / 2
            color: root.color
            x: root.width / 2 + (index < 5 ? 6.4 * k * Math.cos(a) : 0) - width / 2
            y: root.height / 2 + 0.4 * k + (index < 5 ? 6.4 * k * Math.sin(a) : 0) - height / 2
        }
    }
}

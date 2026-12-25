import QtQuick
import "shapes"
import "shapes/material-shapes.js" as MaterialShapes

// A Material 3 shape (Circle, Cookie9Sided, Sunny, Clover4Leaf, ...) from end-4's
// rounded-polygon library. Changing `shape` morphs smoothly to the new one.
// With Style.shapeStyle "simple" every one is a plain circle (unless `keep`),
// drawn as a lightweight hardware Rectangle instead of a 2D Canvas + Morph.
Item {
    id: root

    property string shape: "Circle"
    property bool keep: false
    property color color: "#685496"
    property real borderWidth: 0
    property color borderColor: color

    readonly property bool simpleCircle: (Style.shapeStyle === "simple" && !keep) || shape === "Circle"

    Rectangle {
        anchors.fill: parent
        visible: root.simpleCircle
        radius: Math.min(width, height) / 2
        color: root.color
        border.width: root.borderWidth
        border.color: root.borderColor
    }

    Loader {
        anchors.fill: parent
        active: !root.simpleCircle && root.visible
        sourceComponent: ShapeCanvas {
            color: root.color
            borderWidth: root.borderWidth
            borderColor: root.borderColor
            roundedPolygon: MaterialShapes["get" + root.shape]()
        }
    }
}

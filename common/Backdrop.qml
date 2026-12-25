import QtQuick
import QtQuick.Effects

// The blurred wallpaper and the dim behind the power menu, the shortcut
// cheat sheet and the password dialog, drawn by the shell so they fade in
// and out together.
//
// In the dots look (Style.dots) there is no wallpaper to blur: only DotGround
// is loaded, skipping the Image copies and MultiEffect blur nodes completely.
Item {
    id: root

    property bool shown: false
    property real dim: 0.25

    visible: opacity > 0.001
    opacity: shown && dim > 0 ? 1 : 0
    Behavior on opacity {
        NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultEffects }
    }

    Loader {
        anchors.fill: parent
        active: !Style.dots
        sourceComponent: Item {
            Image {
                id: picture
                anchors.fill: parent
                source: SmallWallpaper.source
                sourceSize: SmallWallpaper.size
                fillMode: Image.PreserveAspectCrop
                visible: false
            }
            Image {
                anchors.fill: parent
                source: picture.source
                sourceSize: picture.sourceSize
                fillMode: Image.PreserveAspectCrop
            }
            MultiEffect {
                anchors.fill: parent
                source: picture
                autoPaddingEnabled: false
                blurEnabled: true
                blurMax: Style.backdropBlur
                blur: 1
                saturation: 0.2
                brightness: -0.08
                contrast: -0.08
            }
            Rectangle {
                anchors.fill: parent
                color: "black"
                opacity: root.dim
            }
        }
    }

    // The dots look has no wallpaper: its own ground.
    Loader {
        anchors.fill: parent
        active: Style.dots
        sourceComponent: DotGround {}
    }
}

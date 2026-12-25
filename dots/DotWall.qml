import QtQuick
import QtQuick.Window
import qs.common

// Your wallpaper as a field of dots: bigger and lighter where the picture is
// bright, quiet at the top, behind the time and the cards. The picture is
// decoded to one pixel a dot, so it costs next to nothing, and it's drawn
// again only with the desktop.
Item {
    id: root

    // Whole pixels between dots, or they'd come out uneven.
    readonly property real pitch: Math.max(1, Math.round(6.4 * Screen.devicePixelRatio)) / Screen.devicePixelRatio

    Image {
        id: picture
        visible: false
        source: Colors.wallpaper !== "" ? "file://" + Colors.wallpaper : ""
        sourceSize: Qt.size(Math.round(root.width / root.pitch), Math.round(root.height / root.pitch))
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
    }
    ShaderEffect {
        anchors.fill: parent
        visible: picture.status === Image.Ready

        readonly property var source: picture
        readonly property real pitch: root.pitch
        readonly property real level: 0.62
        readonly property vector2d itemSize: Qt.vector2d(width, height)
        // The middle of a picture of another shape.
        readonly property vector4d uvRect: {
            const w = picture.implicitWidth;
            const h = picture.implicitHeight;
            if (w <= 0 || h <= 0 || width <= 0 || height <= 0)
                return Qt.vector4d(0, 0, 1, 1);
            const a = (w / h) / (width / height);
            return a > 1 ? Qt.vector4d((1 - 1 / a) / 2, 0, 1 / a, 1) : Qt.vector4d(0, (1 - a) / 2, 1, a);
        }
        fragmentShader: Qt.resolvedUrl("../common/shaders/dotwall.frag.qsb")
    }
}

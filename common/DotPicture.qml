import QtQuick

// A picture as dots (the album's cover): it's decoded to one pixel a dot, so
// what the GPU keeps is a couple of kilobytes. Nothing to show: a note.
Item {
    id: root

    property string source: ""
    property int across: 22             // dots to a side
    property string icon: "music_note"  // when there's no picture
    property color color: Colors.textOnSurface

    Image {
        id: picture
        visible: false
        source: root.source
        sourceSize: Qt.size(root.across, root.across)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    Loader {
        anchors.fill: parent
        active: picture.status === Image.Ready
        sourceComponent: ShaderEffect {
            readonly property var source: picture
            readonly property real across: root.across
            readonly property real side: width
            readonly property real rounded: 1
            readonly property real ink: 0
            readonly property color color: root.color
            // The middle square of a wide picture.
            readonly property vector4d uvRect: {
                const w = picture.implicitWidth;
                const h = picture.implicitHeight;
                if (w <= 0 || h <= 0)
                    return Qt.vector4d(0, 0, 1, 1);
                return w > h ? Qt.vector4d((1 - h / w) / 2, 0, h / w, 1) : Qt.vector4d(0, (1 - w / h) / 2, 1, w / h);
            }
            fragmentShader: Qt.resolvedUrl("shaders/dotpic.frag.qsb")
        }
    }
    Rectangle {
        anchors.fill: parent
        visible: picture.status !== Image.Ready
        radius: width / 2
        color: Style.dotButton

        Icon {
            anchors.centerIn: parent
            name: root.icon
            size: Math.round(root.width * 0.5)
            color: Colors.textOnSurfaceVariant
        }
    }
}

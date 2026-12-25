import QtQuick
import Quickshell
import qs.common
import qs.services

// The shelf (Style.islandShelf, services/FileDrop.qml): files you dropped on
// "Add to Shelf", held under the middle island until you drag them out
// into an app. Like Dropover or Yoink on a Mac; only where the files are is
// kept (in memory), nothing is copied.
//
//          ╭──────────────────────────────────────────╮
//          │ [▨][▨][▤][▨][▣] +2   7 files       Clear │
//          ╰──────────────────────────────────────────╯
//
// Drag a picture out to take that file, "N files" to take them all. ✕ on
// one (hover) takes it off; Clear (or Esc, once you've clicked the shelf)
// all of them. Files dropped on it join. It steps aside while the drop
// card or something else grown out of the island is there.
// Plain QtQuick (no window), so it can be previewed outside the shell.
Item {
    id: root

    // How many pictures at most; the rest is "+n".
    property int maxShown: 6
    readonly property var files: FileDrop.shelf
    // The newest ones.
    readonly property var visibleFiles: files.slice(Math.max(0, files.length - maxShown))
    // Not while the drop card is out, nor until it's back in the island.
    readonly property bool wanted: files.length > 0 && !FileDrop.mapped
        && !(IslandState.takenOver && !IslandState.dropCovering)
    readonly property alias pill: pill
    // Faded out with nothing on it: the window can go.
    readonly property bool gone: !wanted && opacity < 0.01

    // The file under the pointer: its name instead of the count.
    property var hoveredFile: null
    readonly property real thumb: 36
    readonly property real pad: 8
    readonly property bool dark: Style.solid || (Style.barJoined && Style.barCenterIsland && Style.barIslandDark)

    implicitWidth: pill.width
    implicitHeight: pill.height

    opacity: wanted ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity {
        NumberAnimation { duration: root.wanted ? Motion.contentIn : Motion.contentOut; easing.type: Easing.BezierSpline; easing.bezierCurve: root.wanted ? Motion.emphasizedDecel : Motion.emphasizedAccel }
    }
    transform: Translate {
        y: root.wanted ? 0 : -8
        Behavior on y {
            NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultSpatial }
        }
    }

    focus: true
    Keys.onEscapePressed: FileDrop.clearShelf()

    // The island's look: dark with the dark island, glass otherwise.
    Glass {
        id: pill

        width: row.implicitWidth + root.pad * 2
        height: root.thumb + root.pad * 2
        // Around the pictures' corners (8) at the padding: the same center.
        radius: 8 + root.pad
        color: root.dark ? Style.alpha(Colors.surfaceContainerLowest, Style.barIslandOpacity)
            : Style.alpha(Colors.surfaceContainer, Style.islandOpacity + 0.25)
        liquid: !root.dark && Style.glassStyle === "liquid"
        sheen: !root.dark
        border.color: root.dark ? "#0affffff" : liquid ? Style.glassBorder : Style.islandBorder

        Behavior on width {
            NumberAnimation { duration: Motion.resize; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized }
        }

        // More files dropped on it join (not its own, dragged out and back).
        DropArea {
            id: more
            anchors.fill: parent
            enabled: !FileDrop.shelfDragging
            keys: ["text/uri-list"]
            onEntered: drag => drag.accept(Qt.CopyAction)
            onDropped: drop => {
                drop.accept(Qt.CopyAction);
                FileDrop.addToShelf(drop.urls.map(u => String(u)));
            }
        }
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Colors.primary
            opacity: more.containsDrag ? 0.18 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        }

        Row {
            id: row
            anchors.verticalCenter: parent.verticalCenter
            x: root.pad
            spacing: 6

            Repeater {
                model: ScriptModel {
                    values: root.visibleFiles
                    objectProp: "path"
                }

                Item {
                    id: tile

                    required property var modelData
                    readonly property bool picture: modelData.kind === "image" && source.status === Image.Ready

                    width: root.thumb
                    height: root.thumb

                    Image {
                        id: source
                        visible: false
                        source: tile.modelData.kind === "image" ? tile.modelData.uri : ""
                        sourceSize: Qt.size(root.thumb * 2, root.thumb * 2)
                        asynchronous: true
                        cache: false
                    }
                    RoundedTexture {
                        anchors.fill: parent
                        visible: tile.picture
                        radius: 8
                        source: source
                    }
                    Rectangle {
                        anchors.fill: parent
                        visible: !tile.picture
                        radius: 8
                        color: Style.alpha(Colors.textOnSurface, Style.fillRest)

                        Image {
                            id: typeIcon
                            anchors.centerIn: parent
                            width: 26
                            height: 26
                            sourceSize: Qt.size(52, 52)
                            source: Quickshell.iconPath(tile.modelData.icon, "text-x-generic")
                            asynchronous: true
                        }
                    }

                    HoverHandler {
                        id: hover
                        cursorShape: Qt.OpenHandCursor
                        onHoveredChanged: {
                            if (hovered)
                                root.hoveredFile = tile.modelData;
                            else if (root.hoveredFile?.path === tile.modelData.path)
                                root.hoveredFile = null;
                        }
                    }

                    // Dragging it out: the file itself, as a copy.
                    Drag.dragType: Drag.Automatic
                    Drag.supportedActions: Qt.CopyAction
                    Drag.mimeData: ({ "text/uri-list": FileDrop.uriList([tile.modelData]) })
                    Drag.imageSource: tile.picture ? tile.modelData.uri : typeIcon.source
                    Drag.imageSourceSize: Qt.size(48, 48)
                    Drag.active: dragOut.active
                    Drag.onDragStarted: FileDrop.shelfDrag(true, 0)
                    Drag.onDragFinished: action => FileDrop.shelfDrag(false, action)
                    DragHandler {
                        id: dragOut
                        target: null
                    }

                    // ✕: off the shelf (the file itself stays where it is).
                    Rectangle {
                        x: parent.width - width + 5
                        y: -5
                        width: 18
                        height: 18
                        radius: 9
                        visible: hover.hovered && !dragOut.active
                        color: root.dark ? Colors.surfaceContainerHighest : Colors.surfaceContainerHigh
                        border.width: 1
                        border.color: Style.alpha(Colors.textOnSurface, 0.2)

                        Icon {
                            anchors.centerIn: parent
                            name: "close"
                            size: 12
                            color: Colors.textOnSurface
                        }
                        TapHandler {
                            onTapped: FileDrop.removeFromShelf(tile.modelData.path)
                        }
                    }
                }
            }

            // "+2": more than fit.
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.files.length > root.maxShown
                role: "label"
                text: "+" + (root.files.length - root.maxShown)
                color: Colors.textOnSurfaceVariant
            }

            // "7 files", or the name of the one under the pointer. Dragging
            // it takes them all. Always as wide: the shelf mustn't change
            // width (and move under the pointer) as you hover the pictures.
            Item {
                id: all
                anchors.verticalCenter: parent.verticalCenter
                width: 132
                height: root.thumb

                StyledText {
                    id: count
                    anchors.verticalCenter: parent.verticalCenter
                    x: 6
                    width: parent.width - 12
                    role: "label"
                    elide: Text.ElideMiddle
                    text: root.hoveredFile ? root.hoveredFile.name
                        : root.files.length === 1 ? "1 file" : root.files.length + " files"
                }

                HoverHandler {
                    cursorShape: Qt.OpenHandCursor
                }
                Drag.dragType: Drag.Automatic
                Drag.supportedActions: Qt.CopyAction
                Drag.mimeData: ({ "text/uri-list": FileDrop.uriList(root.files) })
                Drag.active: dragAll.active
                Drag.onDragStarted: FileDrop.shelfDrag(true, 0)
                Drag.onDragFinished: action => FileDrop.shelfDrag(false, action)
                DragHandler {
                    id: dragAll
                    target: null
                }
            }

            Clickable {
                padding: 10
                onClicked: FileDrop.clearShelf()

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    role: "label"
                    text: "Clear"
                    color: Colors.textOnSurfaceVariant
                }
            }
        }
    }
}

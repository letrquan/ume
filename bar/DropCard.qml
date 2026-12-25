import QtQuick
import Quickshell
import qs.common
import qs.services

// Files dragged over the bar (services/FileDrop.qml): the middle island
// grows a little into this card, one place to drop for each thing that
// takes them. MorphCard, like the other cards out of the island.
//
//      ╭────────────────────────────────────────╮
//      │    ( ▯ )        ( ⌁ )        ( ▦ )     │
//      │   Send to      Copy to      Add to     │
//      │   Pixel 8      KINGSTON     Shelf      │
//      ╰────────────────────────────────────────╯
//
// The place the files are over fills with the accent and grows a little.
// Each place is its own drop area; the card around them only keeps it out
// (a drop there does nothing).
Item {
    id: root

    // Width of the middle island right now: where we start and end.
    property real startWidth: 200
    property bool open: false

    readonly property bool covering: morph.covering
    readonly property bool settled: morph.settled
    readonly property alias cardItem: morph.card
    // Files are over the card (or one of its places).
    readonly property bool dragHere: back.containsDrag || placesHere > 0
    property int placesHere: 0

    // What it shows: the places while open; the last ones while shrinking back.
    property var shown: []
    readonly property var live: FileDrop.targets
    onLiveChanged: if (open) shown = live
    onOpenChanged: if (open) shown = live
    Component.onCompleted: shown = live

    readonly property real tileWidth: 96
    readonly property real pad: 12
    readonly property real cardHeight: 104
    readonly property real wantWidth: Math.max(startWidth, places.implicitWidth + pad * 2)
    // Glides when the places change while open (a phone connects), not while
    // growing (the morph carries it then).
    property real cardWidth: wantWidth
    Behavior on cardWidth {
        enabled: morph.revealed && !Style.motionSprings    // (springs: MorphCard glides it)
        NumberAnimation { duration: Motion.resize; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasized }
    }

    MorphCard {
        id: morph

        anchors.fill: parent
        fromX: (width - root.startWidth) / 2
        fromY: Style.islandTop
        fromWidth: root.startWidth
        toWidth: root.cardWidth
        toHeight: root.cardHeight
        radius: Style.radiusPanel
        glassOpacity: Style.notifOpacity
        open: root.open

        DropArea {
            id: back
            anchors.fill: parent
            keys: ["text/uri-list"]
            onEntered: drag => drag.accept(Qt.CopyAction)
            onDropped: drop => {
                drop.accepted = false;
                FileDrop.ended();
            }
        }

        Row {
            id: places
            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: ScriptModel {
                    values: root.shown
                    objectProp: "key"
                }

                Item {
                    id: place

                    required property var modelData
                    // The live one (its name can change while it's out).
                    readonly property var target: root.shown.find(t => t.key === modelData.key) ?? modelData
                    readonly property bool lit: area.containsDrag

                    width: root.tileWidth
                    height: root.cardHeight - root.pad

                    DropArea {
                        id: area
                        anchors.fill: parent
                        keys: ["text/uri-list"]
                        // Copy, never move: a file manager would delete what
                        // it thinks was moved.
                        onEntered: drag => drag.accept(Qt.CopyAction)
                        onContainsDragChanged: root.placesHere += containsDrag ? 1 : -1
                        onDropped: drop => {
                            drop.accept(Qt.CopyAction);
                            FileDrop.dropOn(place.target, drop.urls.map(u => String(u)));
                        }
                    }
                    Component.onDestruction: if (area.containsDrag) root.placesHere--

                    Column {
                        anchors.centerIn: parent
                        spacing: 6

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 44
                            height: 44
                            radius: height / 2
                            color: place.lit ? Colors.primary : Style.alpha(Colors.textOnSurface, Style.fillHover)
                            scale: place.lit ? 1.1 : 1

                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                            Behavior on scale {
                                NumberAnimation { duration: Motion.fast; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.fastSpatial }
                            }

                            Icon {
                                anchors.centerIn: parent
                                name: place.target.icon
                                size: Style.iconL
                                fill: place.lit ? 1 : 0
                                color: place.lit ? Colors.textOnPrimary : Colors.textOnSurface
                            }
                        }

                        Column {
                            anchors.horizontalCenter: parent.horizontalCenter

                            StyledText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                role: "caption"
                                text: place.target.verb
                                color: Colors.textOnSurfaceVariant
                            }
                            StyledText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(implicitWidth, root.tileWidth - 6)
                                role: "label"
                                text: place.target.name
                                elide: Text.ElideRight
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                    }
                }
            }
        }
    }
}

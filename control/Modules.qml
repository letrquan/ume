import QtQuick
import qs.common
import qs.services

// The control center's tiles placed by what they are (Style.ccLayout
// "modules"; control/ControlTiles.qml kindOf). MainPage puts the parts
// around the sliders and the music:
//   "top"      the connection block (Wi-Fi, Bluetooth, Tailscale…, rows
//              with their arrows) and night light / dark mode beside it
//   "rounds"   the other switches as small circles, four to a row
//              (Style.ccRoundsPerRow)
//   "notices"  Updates (only while some wait), AI usage: quiet rows
//   "actions"  screenshot, record, System: icons for the footer
// Every chosen tile is made (its checks start then, as in the grid); the
// ones that can't show right now are left out of the layout.
Item {
    id: root

    property string part: "top"

    readonly property real gap: 10
    // Tall tiles beside the connection block are this wide.
    readonly property real sideWidth: 120

    function shownOf(kind) {
        return ControlTiles.chosenOf(kind).filter(id => ControlTiles.availableNow(id));
    }

    // A tile made for its place: `form` for Tile.qml.
    component Placed: Loader {
        id: placed
        required property var modelData
        property string form: "tile"
        readonly property bool ready: ControlTiles.availableNow(modelData)
        sourceComponent: ControlTiles.spec(modelData)?.tile ?? null
        visible: ready && item !== null
        onLoaded: item.form = placed.form
    }

    // Sizes come from how many tiles can show, never from what's visible
    // (MainPage shows a part only when it has a height: that would loop).
    readonly property var notices: part === "notices"
        ? shownOf("notice").filter(id => id !== "updates" || Updates.count > 0) : []
    readonly property int actionCount: part === "actions" ? shownOf("action").length : 0

    implicitWidth: part === "actions" ? Math.max(0, actionCount * 34 - 2) : parent?.width ?? 0
    implicitHeight: part === "top" ? topBox.height
        : part === "rounds" ? (rounds.shown > 0 ? roundBox.height : 0)
        : part === "notices" ? Math.max(0, notices.length * 52 - 8)
        : actionCount > 0 ? 32 : 0

    // ---- Connection block and the tall tiles beside it ------------------------------
    Item {
        id: topBox
        visible: root.part === "top"
        width: parent.width
        height: root.part !== "top" ? 0 : conns.length > 0 ? connBox.height : disps.length > 0 ? 100 : 0

        readonly property var conns: root.part === "top" ? root.shownOf("connection") : []
        readonly property var disps: root.part === "top" ? root.shownOf("display") : []
        readonly property bool side: conns.length > 0 && disps.length > 0

        Rectangle {
            id: connBox
            visible: topBox.conns.length > 0
            width: topBox.side ? parent.width - root.sideWidth - root.gap : parent.width
            height: topBox.conns.length * 52 + 12
            radius: Style.radiusM
            color: Style.alpha(Colors.textOnSurface, Style.fillRest)

            Column {
                id: connColumn
                x: 6
                y: 6
                width: parent.width - 12

                Repeater {
                    model: root.part === "top" ? ControlTiles.chosenOf("connection") : []
                    Placed {
                        form: "row"
                        width: connColumn.width
                    }
                }
            }
        }

        // Beside the block, one above the other; without the block, side
        // by side across.
        Repeater {
            model: root.part === "top" ? ControlTiles.chosenOf("display") : []
            Placed {
                readonly property int slot: topBox.disps.indexOf(modelData)
                readonly property int n: Math.max(1, topBox.disps.length)
                form: "tall"
                x: topBox.side ? connBox.width + root.gap : slot * (width + root.gap)
                y: topBox.side ? slot * (height + root.gap) : 0
                width: topBox.side ? root.sideWidth : (topBox.width - root.gap * (n - 1)) / n
                height: topBox.side ? (topBox.height - root.gap * (n - 1)) / n : topBox.height
            }
        }
    }

    // ---- Small round switches ----------------------------------------------------------
    Rectangle {
        id: roundBox
        visible: root.part === "rounds"
        width: parent.width
        height: Math.ceil(rounds.shown / roundGrid.perRow) * 68 + 20
        radius: Style.radiusM
        color: Style.alpha(Colors.textOnSurface, Style.fillRest)

        Grid {
            id: roundGrid
            anchors.horizontalCenter: parent.horizontalCenter
            y: 12
            readonly property int perRow: Math.max(1, Style.ccRoundsPerRow)
            columns: Math.max(1, Math.min(perRow, rounds.shown))

            Repeater {
                id: rounds
                readonly property int shown: root.part === "rounds" ? root.shownOf("round").length : 0
                model: root.part === "rounds" ? ControlTiles.chosenOf("round") : []
                Placed {
                    form: "round"
                    width: (roundBox.width - 8) / roundGrid.perRow
                }
            }
        }
    }

    // ---- Quiet rows --------------------------------------------------------------------
    Column {
        id: noticeColumn
        visible: root.part === "notices"
        width: parent.width
        spacing: 8

        Repeater {
            model: root.part === "notices" ? ControlTiles.chosenOf("notice") : []
            Placed {
                form: "notice"
                width: noticeColumn.width
                // Updates only while some wait.
                visible: ready && item !== null && root.notices.includes(modelData)
            }
        }
    }

    // ---- Icons for the footer ------------------------------------------------------------
    Row {
        id: actions
        visible: root.part === "actions"
        spacing: 2

        Repeater {
            model: root.part === "actions" ? ControlTiles.chosenOf("action") : []
            Placed {
                form: "icon"
            }
        }
    }
}

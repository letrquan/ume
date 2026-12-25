import QtQuick
import qs.common
import qs.services

// Your Tailscale machines on the dots desktop (Style.tailscaleMachines):
// two compact dot-matrix cards side-by-side (or full width for one), showing
// online state, temperature, status, and CPU / RAM / Disk dot bars.
// Polls only while visible and uncovered (`seen`); left-click opens the
// Tailscale page, right-click refreshes now.
Item {
    id: root

    property bool seen: true            // not under a window (dots/CardsWindow.qml)
    property string screenName: ""

    readonly property var shownNames: Tailscale.running ? Machines.here : Machines.names
    readonly property bool shownNow: Tailscale.installed && shownNames.length > 0
        && (Tailscale.running || Tailscale.known)

    implicitWidth: 434
    implicitHeight: shownNow ? grid.implicitHeight : 0

    // Counted while it can be seen: no ssh polling under a window or screen off.
    property bool held: false
    function count(want) {
        if (want === held)
            return;
        held = want;
        Machines.useDesktop(want);
    }
    readonly property bool wantHold: seen && shownNow
    onWantHoldChanged: count(wantHold)
    Component.onCompleted: count(wantHold)
    Component.onDestruction: count(false)

    Grid {
        id: grid
        visible: root.shownNow
        width: root.implicitWidth
        columns: root.shownNames.length === 1 ? 1 : 2
        columnSpacing: 14
        rowSpacing: 14

        Repeater {
            model: root.shownNames

            Card {
                id: tile
                required property string modelData
                readonly property string name: modelData
                readonly property var peer: Machines.peerOf(name)
                readonly property bool online: Tailscale.running && peer?.online === true
                readonly property var s: Machines.stats[name] ?? null
                readonly property bool silent: Machines.silent[name] === true

                readonly property real cpuVal: s?.cpu ?? NaN
                readonly property real memVal: Machines.memoryPercent(s)
                readonly property real diskVal: Machines.diskPercent(s)
                readonly property bool diskLow: Machines.isDiskLow(s)
                readonly property bool hot: Machines.isHot(s)
                readonly property bool unplugged: Machines.isUnplugged(s)
                readonly property bool trouble: online && !silent && (diskLow || hot || unplugged)

                readonly property bool gpuOnly: s?.temp === undefined && s?.gpuTemp !== undefined
                readonly property real tempVal: s?.temp ?? s?.gpuTemp ?? NaN

                readonly property string statusLine: {
                    if (!Tailscale.running)
                        return "Tailscale off";
                    if (!online)
                        return "Offline · " + Tailscale.ago(peer?.lastSeen ?? null);
                    if (silent)
                        return "No ssh" + (s ? " · " + Tailscale.ago(new Date(s.at)) : "");
                    if (!s)
                        return "Checking…";
                    if (unplugged)
                        return "Unplugged · " + Math.round(s.battery) + "%";
                    if (hot)
                        return "Hot" + (s.up !== undefined ? " · up " + Machines.since(s.up) : "");
                    if (diskLow)
                        return SysStats.size(s.diskFree) + " left on " + (s.diskName || "disk");
                    const parts = [];
                    if (s.up !== undefined)
                        parts.push("Up " + Machines.since(s.up));
                    if (s.battery !== undefined)
                        parts.push((s.ac ? "AC " : "") + Math.round(s.battery) + "%");
                    else if (s.gpuUtil !== undefined)
                        parts.push("GPU " + Math.round(s.gpuUtil) + "%");
                    return parts.join(" · ");
                }

                width: grid.columns === 1 ? 434 : 210
                implicitHeight: 156
                border.color: trouble ? Style.alpha(Colors.error, 0.55) : "#1f1f1f"
                opacity: !Tailscale.running || !online ? 0.62 : 1
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }

                // Subtle hover/press tint; click opens Tailscale page, right-click refreshes.
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: Colors.textOnSurface
                    opacity: hit.pressed ? Style.pressTint : hit.containsMouse ? Style.hoverTint : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                }
                MouseArea {
                    id: hit
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            Tailscale.refresh();
                            Machines.refresh();
                        } else {
                            ControlState.toggle("tailscale", root.screenName);
                        }
                    }
                }

                // Header: status dot + machine name on left, temp on right.
                Item {
                    x: 18
                    y: 16
                    width: parent.width - 36
                    height: 20

                    Row {
                        anchors.left: parent.left
                        anchors.right: tempBox.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7
                            height: 7
                            radius: 3.5
                            color: tile.trouble ? Colors.error
                                 : tile.online && !tile.silent ? Colors.textOnSurface
                                 : "transparent"
                            border.width: tile.online && !tile.silent ? 0 : 1.5
                            border.color: Colors.outline
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 15
                            text: tile.name
                            font.pixelSize: 15
                            weight: 600
                            elide: Text.ElideRight
                        }
                    }

                    Row {
                        id: tempBox
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        visible: tile.online && !isNaN(tile.tempVal)

                        StyledText {
                            visible: tile.gpuOnly
                            anchors.baseline: tempNum.baseline
                            text: "GPU"
                            font.pixelSize: 10
                            weight: 500
                            color: Colors.outline
                        }
                        StyledText {
                            id: tempNum
                            text: Math.round(tile.tempVal) + "°"
                            font.pixelSize: 14
                            weight: 600
                            font.features: ({ "tnum": 1 })
                            color: !tile.gpuOnly && tile.hot ? Colors.error : Colors.textOnSurfaceVariant
                        }
                    }
                }

                // Status line (red when there's trouble).
                StyledText {
                    x: 18
                    y: 39
                    width: parent.width - 36
                    text: tile.statusLine
                    font.pixelSize: 12
                    color: tile.trouble ? Colors.error : Colors.textOnSurfaceVariant
                    elide: Text.ElideRight
                }

                // CPU / RAM / Disk dot bars.
                Column {
                    x: 18
                    y: 66
                    width: parent.width - 36
                    spacing: 9
                    opacity: tile.silent ? 0.5 : 1
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }

                    MetricBar {
                        width: parent.width
                        label: "CPU"
                        value: tile.online ? tile.cpuVal : NaN
                        warn: value >= Style.statsWarnCpu
                    }
                    MetricBar {
                        width: parent.width
                        label: "RAM"
                        value: tile.online ? tile.memVal : NaN
                        warn: value >= Style.statsWarnMemory
                    }
                    MetricBar {
                        width: parent.width
                        label: "DSK"
                        value: tile.online ? tile.diskVal : NaN
                        warn: tile.online && tile.diskLow
                    }
                }
            }
        }
    }

    component MetricBar: Item {
        id: bar
        property string label: ""
        property real value: NaN
        property bool warn: false
        readonly property bool valid: !isNaN(value)

        height: 18

        StyledText {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 30
            text: bar.label
            font.pixelSize: 11
            weight: 500
            color: Colors.outline
        }
        DotRow {
            anchors.left: parent.left
            anchors.leftMargin: 34
            anchors.right: parent.right
            anchors.rightMargin: 38
            anchors.verticalCenter: parent.verticalCenter
            height: 8
            spacing: 8.5
            dot: 2.1
            dotOff: 1.7
            value: bar.valid ? bar.value / 100 : 0
            on: bar.warn ? Colors.error : Colors.textOnSurface
        }
        StyledText {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 35
            horizontalAlignment: Text.AlignRight
            text: bar.valid ? Math.round(bar.value) + "%" : "–"
            font.pixelSize: 12
            weight: 600
            font.features: ({ "tnum": 1 })
            color: bar.warn ? Colors.error : bar.valid ? Colors.textOnSurface : Colors.outline
        }
    }
}

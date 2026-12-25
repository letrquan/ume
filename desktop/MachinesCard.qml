import QtQuick
import qs.common
import qs.services

// Your Tailscale machines on the glass desktop (Style.desktopWidgets:
// "machines"). Polls at the desktop interval while visible and screen on;
// click opens the Tailscale page, right-click refreshes.
DesktopCard {
    id: root

    property string screenName: ""
    readonly property var shownNames: Tailscale.running ? Machines.here : Machines.names
    readonly property bool shownNow: Tailscale.installed && shownNames.length > 0
        && (Tailscale.running || Tailscale.known)

    implicitWidth: 320
    implicitHeight: shownNow ? col.implicitHeight + padding * 2 : 0

    property bool held: false
    readonly property bool wantHold: shownNow && !Idle.screenOff
    function count(want) {
        if (want === held)
            return;
        held = want;
        Machines.useDesktop(want);
    }
    onWantHoldChanged: count(wantHold)
    Component.onCompleted: count(wantHold)
    Component.onDestruction: count(false)

    MouseArea {
        anchors.fill: parent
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

    Column {
        id: col
        width: parent.width
        spacing: 10

        Repeater {
            model: root.shownNames

            Column {
                id: row
                required property string modelData
                readonly property string name: modelData
                readonly property var peer: Machines.peerOf(name)
                readonly property bool online: Tailscale.running && peer?.online === true
                readonly property var s: Machines.stats[name] ?? null
                readonly property bool silent: Machines.silent[name] === true
                readonly property real memVal: Machines.memoryPercent(s)
                readonly property real diskVal: Machines.diskPercent(s)
                readonly property bool diskLow: Machines.isDiskLow(s)
                readonly property bool hot: Machines.isHot(s)
                readonly property bool unplugged: Machines.isUnplugged(s)
                readonly property bool trouble: online && !silent && (diskLow || hot || unplugged)
                readonly property real tempVal: s?.temp ?? s?.gpuTemp ?? NaN

                width: col.width
                spacing: 3
                opacity: online ? 1 : 0.6

                Item {
                    width: parent.width
                    height: 18

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7
                            height: 7
                            radius: 3.5
                            color: row.trouble ? Colors.error : row.online ? Colors.primary : Colors.outline
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.name
                            role: "label"
                            weight: 600
                        }
                    }

                    StyledText {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        role: "caption"
                        color: row.trouble ? Colors.error : Colors.textOnSurfaceVariant
                        text: !Tailscale.running ? "Tailscale off"
                            : !row.online ? "Offline"
                            : row.silent ? "No ssh"
                            : !row.s ? "Checking…"
                            : row.unplugged ? "Unplugged · " + Math.round(row.s.battery) + "%"
                            : row.diskLow ? SysStats.size(row.s.diskFree) + " left"
                            : row.s.up !== undefined ? "Up " + Machines.since(row.s.up) : ""
                    }
                }

                Row {
                    visible: row.online && row.s !== null
                    width: parent.width
                    spacing: 10
                    opacity: row.silent ? 0.5 : 1

                    StyledText {
                        role: "caption"
                        font.features: ({ "tnum": 1 })
                        color: (row.s?.cpu ?? 0) >= Style.statsWarnCpu ? Colors.error : Colors.textOnSurfaceVariant
                        text: "CPU " + (row.s?.cpu !== undefined ? Math.round(row.s.cpu) + "%" : "–")
                    }
                    StyledText {
                        role: "caption"
                        font.features: ({ "tnum": 1 })
                        color: row.memVal >= Style.statsWarnMemory ? Colors.error : Colors.textOnSurfaceVariant
                        text: "RAM " + (!isNaN(row.memVal) ? Math.round(row.memVal) + "%" : "–")
                    }
                    StyledText {
                        role: "caption"
                        font.features: ({ "tnum": 1 })
                        color: row.diskLow ? Colors.error : Colors.textOnSurfaceVariant
                        text: "DSK " + (!isNaN(row.diskVal) ? Math.round(row.diskVal) + "%" : "–")
                    }
                    StyledText {
                        visible: !isNaN(row.tempVal)
                        role: "caption"
                        font.features: ({ "tnum": 1 })
                        color: row.hot ? Colors.error : Colors.textOnSurfaceVariant
                        text: (row.s?.temp === undefined ? "GPU " : "") + Math.round(row.tempVal) + "°"
                    }
                }
            }
        }
    }
}

import QtQuick
import qs.common
import qs.services

// One of your machines on the Tailscale page:
//   (▣)  home-server
//        Up 3 h · battery worn out, keep it plugged in
//        32%    18%    72%    78°    0%
//        CPU    RAM    Disk   CPU °  Battery
// Red past the same limits as the bar's stats (Style.statsWarn…), and the
// line under the name says what's wrong. Click: copies its address, like
// the other devices.
ListItem {
    id: root

    property string name: ""

    readonly property var peer: Machines.peerOf(name)
    readonly property bool online: peer?.online === true
    readonly property var s: Machines.stats[name] ?? null
    readonly property bool silent: Machines.silent[name] === true

    readonly property real memory: Machines.memoryPercent(s)
    readonly property real disk: Machines.diskPercent(s)
    readonly property bool wornOut: Machines.isWornOut(s)

    readonly property bool diskLow: Machines.isDiskLow(s)
    readonly property bool hot: Machines.isHot(s)
    readonly property bool unplugged: Machines.isUnplugged(s)
    readonly property bool trouble: online && !silent && (diskLow || hot || unplugged)

    readonly property string story: {
        if (peer && Tailscale.copied.id === peer.id)
            return "Copied " + Tailscale.copied.text;
        if (!online)
            return "Offline · last seen " + Tailscale.ago(peer?.lastSeen ?? null);
        if (silent)
            return "No answer over ssh" + (s ? " · these are from " + Tailscale.ago(new Date(s.at)) : "");
        if (!s)
            return "Asking…";
        const said = [];
        if (unplugged)
            said.push("Running on battery");
        if (diskLow)
            said.push(SysStats.size(s.diskFree) + " left on " + s.diskName);
        if (hot)
            said.push("Running hot");
        if (s.up !== undefined)
            said.push((said.length > 0 ? "up " : "Up ") + Machines.sinceLong(s.up));
        if (wornOut)
            said.push("battery worn out, keep it plugged in");
        return said.join(" · ");
    }

    visible: peer !== null
    icon: Tailscale.glyphFor(peer)
    label: name
    detail: story
    detailColor: trouble ? Colors.error : "transparent"
    opacity: online ? 1 : 0.6
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: mouse => Tailscale.copy(peer, mouse?.button === Qt.RightButton)
    onPressAndHold: Tailscale.copy(peer, true)

    // (No height, not `visible`: a Column whose only child hides keeps its old height.)
    Item {
        id: figures
        readonly property bool shown: root.online && (root.s !== null || !root.silent)
        width: parent.width
        height: shown ? 48 : 0

        Row {
            visible: figures.shown
            x: 52
            y: 2
            width: parent.width - 52 - 8
            opacity: root.silent ? 0.5 : 1
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }

            Figure { value: root.s?.cpu ?? NaN; unit: "%"; label: "CPU"; warn: value >= Style.statsWarnCpu }
            Figure { value: root.memory; unit: "%"; label: "RAM"; warn: value >= Style.statsWarnMemory }
            Figure { value: root.disk; unit: "%"; label: "Disk"; warn: root.diskLow }
            // The CPU's heat; Windows only tells the graphics card's.
            Figure {
                readonly property bool gpu: root.s?.temp === undefined && root.s?.gpuTemp !== undefined
                value: root.s?.temp ?? root.s?.gpuTemp ?? NaN
                unit: "°"
                label: gpu ? "GPU" : "Temp"
                warn: !gpu && root.hot
            }
            Figure {
                visible: root.s?.battery !== undefined
                value: root.s?.battery ?? NaN
                unit: "%"
                label: "Battery"
                warn: root.unplugged && value <= 15
            }
        }
    }

    // A number over its name, a fifth of the row.
    component Figure: Column {
        id: figure
        property real value: NaN
        property string unit: ""
        property string label: ""
        property bool warn: false
        width: parent.width / 5

        StyledText {
            text: isNaN(figure.value) ? "…" : Math.round(figure.value) + figure.unit
            weight: 650
            font.features: ({ "tnum": 1 })
            color: figure.warn ? Colors.error : Colors.textOnSurface
        }
        StyledText {
            text: figure.label
            role: "caption"
            color: Colors.textOnSurfaceVariant
        }
    }
}

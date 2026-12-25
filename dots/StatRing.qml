import QtQuick
import qs.common
import qs.services

// CPU or memory: a ring of 36 dots round the number. SysStats only reads what
// someone holds.
Card {
    id: root

    property string kind: "cpu"
    readonly property bool ready: kind === "cpu" ? SysStats.cpuReady : SysStats.memTotal > 0
    readonly property real value: kind === "cpu" ? SysStats.cpu : SysStats.memory
    readonly property int now: Math.round(value * 100)
    property int percent: -1
    onNowChanged: if (ready) percent = now
    onReadyChanged: if (ready) percent = now

    implicitWidth: 124
    implicitHeight: 124
    radius: 62

    // Counted while it can be seen: no reading under a window. The last
    // number stays until the next one is in.
    property bool seen: true
    property bool held: false
    function count(want) {
        if (want === held)
            return;
        held = want;
        if (want)
            SysStats.hold(kind, true);
        else
            SysStats.release(kind, true);
    }
    onSeenChanged: count(seen)
    Component.onCompleted: count(seen)
    Component.onDestruction: count(false)

    DotRing {
        anchors.fill: parent
        anchors.margins: 9
        value: Math.max(0, root.percent) / 100
    }
    Column {
        anchors.centerIn: parent
        spacing: 0

        DotText {
            centred: true
            anchors.horizontalCenter: parent.horizontalCenter
            px: 34
            text: root.percent >= 0 ? root.percent + "%" : "–"
        }
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.kind === "cpu" ? "CPU" : "Memory"
            role: "caption"
            color: Colors.textOnSurfaceVariant
        }
    }
}

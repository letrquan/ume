import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// The unlock morph's landing on one screen (Style.unlockMorph,
// services/UnlockMorph.qml): above the bar while it comes in, the clock
// where the lock's clock landed, and the island growing around it from the
// digits to its own size. The real island is hidden meanwhile; once the
// spring has settled it shows again under this, which fades off it. Takes
// no clicks and pushes no windows.
PanelWindow {
    id: root

    required property ShellScreen modelData
    readonly property var geo: UnlockMorph.geometry[modelData.name] ?? null
    readonly property var digitsRect: geo?.digits ?? null
    readonly property var islandRect: geo?.island ?? null

    screen: modelData
    anchors {
        top: true
        left: true
        right: true
    }
    implicitHeight: Style.barBottom + 12
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "mine-unlock"
    WlrLayershell.layer: WlrLayer.Overlay
    mask: Region {}

    function lerp(a, b, t) {
        return a + (b - a) * t;
    }

    // The island, from a pill just around the digits to the real one.
    Item {
        id: standIn
        readonly property real g: UnlockMorph.grow
        readonly property var from: root.digitsRect
            ? [root.digitsRect[0] - 10, root.islandRect ? root.islandRect[1] : root.digitsRect[1] - 6,
               root.digitsRect[2] + 20, root.islandRect ? root.islandRect[3] : root.digitsRect[3] + 12]
            : [0, 0, 0, 0]
        readonly property var to: root.islandRect ?? from
        visible: root.digitsRect !== null && opacity > 0
        x: g >= 1 ? to[0] : root.lerp(from[0], to[0], g)
        y: g >= 1 ? to[1] : root.lerp(from[1], to[1], g)
        width: g >= 1 ? to[2] : root.lerp(from[2], to[2], g)
        height: g >= 1 ? to[3] : root.lerp(from[3], to[3], g)
        opacity: Math.min(1, g * 2.5) * UnlockMorph.standInFade

        // The island's own look, as common/Island.qml draws it: its glass,
        // near-black in one bar (Style.barIslandDark), or a soft group pill.
        readonly property bool keepGlass: root.geo?.keepGlass ?? false
        readonly property bool dark: keepGlass && Style.barJoined && Style.barIslandDark
        Glass {
            anchors.fill: parent
            visible: (!Style.barJoined || standIn.keepGlass) && !standIn.dark
        }
        Rectangle {
            anchors.fill: parent
            visible: standIn.dark
            radius: Style.islandRadius
            color: Style.barIslandFill
            border.width: 1
            border.color: Style.barIslandEdge
        }
        Rectangle {
            anchors.fill: parent
            visible: Style.barJoined && Style.barGroups && !standIn.keepGlass
            radius: Style.islandRadius
            color: Style.alpha(Colors.textOnSurface, Style.barGroupTint)
        }
    }

    // The time, exactly where the bar's is (and the lock's landed).
    ClockDigits {
        id: digits
        visible: root.digitsRect !== null
        x: root.digitsRect ? root.digitsRect[0] : 0
        y: root.digitsRect ? root.digitsRect[1] : 0
        opacity: UnlockMorph.standInFade
        SystemClock {
            id: clock
            precision: SystemClock.Minutes
        }
        now: clock.date
    }
}

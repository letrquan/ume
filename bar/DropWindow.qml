import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// The drop card on one screen (DropCard.qml): over the middle island, above
// windows. Only the card takes the drag. shell.qml makes it only while the
// card is about (FileDrop.mapped).
PanelWindow {
    id: root

    required property ShellScreen modelData
    // Once the new window has settled (Settle), so the growing doesn't jump
    // over its slow first frames.
    readonly property bool ready: settle.settled
    Settle { id: settle }
    // The drag was gone before the card could start: nothing to wait for.
    onReadyChanged: if (ready && !FileDrop.cardOpen) FileDrop.settled()

    screen: modelData
    anchors.top: true
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: Math.max(card.wantWidth, IslandState.centerWidth) + 40
    implicitHeight: Style.islandTop + card.cardHeight + 12
    color: "transparent"

    WlrLayershell.namespace: "mine-drop"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {
        item: card.cardItem
    }

    DropCard {
        id: card

        anchors.fill: parent
        startWidth: IslandState.centerWidth
        open: root.ready && FileDrop.cardOpen
        onDragHereChanged: FileDrop.cardDrag(dragHere)
        onCoveringChanged: IslandState.dropCovering = covering
        onSettledChanged: if (settled && root.ready) FileDrop.settled()
    }

    // If this window goes away early, give the bar its island back.
    Component.onDestruction: {
        IslandState.dropCovering = false;
        FileDrop.cardDrag(false);
    }
}

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// The shelf on one screen (ShelfView.qml): just under the bar, in the
// middle. On the top layer like the bar, so a fullscreen window covers it.
// Keys only once you click it (Esc clears it). shell.qml makes it while the
// shelf holds files, and until it has faded out after the last.
PanelWindow {
    id: root

    required property ShellScreen modelData

    screen: modelData
    anchors.top: true
    margins.top: Style.barBottom + 6
    exclusionMode: ExclusionMode.Ignore
    // Room for the ✕ that sticks out of the corner.
    implicitWidth: view.implicitWidth + 16
    implicitHeight: view.implicitHeight + 16
    color: "transparent"

    WlrLayershell.namespace: "mine-shelf"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    mask: Region {
        item: view.wanted ? pillArea : null
    }
    // Where the pill rests (not the pill: it slides in under a Translate, and
    // a mask built meanwhile would stay where it was).
    Item {
        id: pillArea
        x: view.x + view.pill.x
        y: view.y + view.pill.y
        width: view.pill.width
        height: view.pill.height
    }

    ShelfView {
        id: view
        x: 8
        y: 8
        onGoneChanged: if (gone) FileDrop.shelfSettled()
    }
}

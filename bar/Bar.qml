import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services
import qs.corners
import qs.overview

// One bar per screen. The window is a see-through strip across the top of
// the screen (gap + islands) that windows stay out of; the islands float
// inside it, or sit in one bar (Style.barStyle).
PanelWindow {
    id: root

    required property ShellScreen modelData

    screen: modelData
    anchors {
        top: true
        left: true
        right: true
    }
    // "hug" curves into the screen under the bar: drawn here, but windows
    // may go under the curves.
    implicitHeight: Style.barBottom + (Style.barStyle === "hug" ? Style.cornerRadius : 0)
    exclusiveZone: Style.barBottom
    color: "transparent"

    // mango blurs layers by name; "mine-bar" isn't on its no-blur list, so
    // the islands get frosted glass (only pixels that aren't see-through
    // are blurred). Clicks between the islands go through.
    WlrLayershell.namespace: "mine-bar"
    WlrLayershell.layer: WlrLayer.Top
    mask: Region {
        item: Style.barJoined ? backdropArea : leftArea

        Region { item: Style.barJoined ? null : centerArea }
        Region { item: Style.barJoined ? null : rightArea }
        Region { item: hotCorner.active ? hotCorner : null }
        // A live activity's drop beside the middle island (Style.islandGoo).
        Region { item: Style.barJoined ? null : dropArea }
    }
    // Where the bar (or each island) rests, for the mask above. Not the items
    // themselves: they drop in at start under a Translate, and a mask built
    // then stayed 18 px too high (the lower half of the bar took no clicks,
    // nor files dragged onto it). BarContent fills the window, so its
    // coordinates are the window's.
    component Area: Item {
        required property Item of
        x: of.x
        y: of.y
        width: of.width
        height: of.height
    }
    Area { id: backdropArea; of: content.backdrop }
    Area { id: leftArea; of: content.leftIsland }
    Area { id: centerArea; of: content.centerIsland }
    Area { id: rightArea; of: content.rightIsland }
    Area { id: dropArea; of: content.dropRest }

    // "Keep awake" (control center): holds off dimming, screen off and lock.
    IdleInhibitor {
        window: root
        enabled: Idle.keepAwake
    }

    BarContent {
        id: content
        anchors.fill: parent
        screenName: root.modelData.name
        // The unlock morph: the bar coming in from the top (0 at rest).
        transform: Translate { y: UnlockMorph.barShift }
    }

    // A press on the bar closes an open tray or dock menu (the compositor
    // lets clicks on the shell's own windows through the menu's grab).
    MenuCloser {}

    // Files dragged over the bar (Style.islandDrop): the middle island grows
    // a card with places to drop them (services/FileDrop.qml, DropWindow.qml).
    // The bar itself takes nothing: a drop here does nothing.
    DropArea {
        anchors.fill: content
        enabled: Style.islandDrop
        keys: ["text/uri-list"]
        onEntered: drag => drag.accept(Qt.CopyAction)
        onContainsDragChanged: FileDrop.barDrag(root.modelData.name, containsDrag)
        onDropped: drop => {
            drop.accepted = false;
            FileDrop.ended();
        }
    }

    // The screen's two top rounded corners live here (no windows of their
    // own); outside the mask, so they never take a click. Loaded only while
    // enabled so Canvas 2D contexts aren't allocated in the dots look.
    Loader {
        active: Style.cornersEnabled
        sourceComponent: CornerShape { turn: 0 }
    }
    Loader {
        x: root.width - Style.cornerRadius
        active: Style.cornersEnabled
        sourceComponent: CornerShape { turn: 90 }
    }

    // The overview's hot corner, when it's a top one.
    HotCorner {
        id: hotCorner
        edge: "top"
    }

    // The tips under the islands (common/Tooltips.qml), in a window of their
    // own made only while tips are about.
    LazyLoader {
        active: Tooltips.mapped && Tooltips.screenName === root.modelData.name
        TooltipWindow {
            modelData: root.modelData
        }
    }

    // ---- Unlock morph (Style.unlockMorph, services/UnlockMorph.qml) --------------------------
    // While the lock's clock flies here and the bar comes in after it: the
    // bar fades in as it drops, and the clock's island stays hidden while
    // UnlockArrival.qml grows its stand-in around the clock.
    Binding {
        target: content
        property: "opacity"
        value: UnlockMorph.barOpacity
        when: UnlockMorph.active
    }
    Binding {
        target: UnlockMorph.clocks[root.modelData.name]?.island ?? null
        property: "opacity"
        value: 0
        when: UnlockMorph.coverIsland
    }
}

import QtQuick
import qs.common

// Moving to a new place in the list on a spring (Style.notifFling). When a
// card above goes (or one comes in), the list puts this one at its new y at
// once; from() keeps it drawn where it was, and after `delay` ms it springs
// there (Motion.settle*), so the cards below move up one after the other.
// Draw it at `offset` (a Translate on the item). A second move on the way
// keeps the speed it has.
QtObject {
    id: root

    required property Item item
    // Waiting to go, or on its way.
    property bool live: false
    property bool holding: false
    readonly property real offset: live ? spring.value - item.y : 0

    property SpringValue spring: SpringValue {
        k: Motion.settleK
        c: Motion.settleC
        epsilon: 0.05
        onRunningChanged: if (!running && !root.holding) root.live = false
    }
    property Timer wait: Timer {
        onTriggered: {
            root.holding = false;
            if (root.spring.value === root.item.y && root.spring.velocity === 0)
                root.live = false;
            else
                root.spring.to(root.item.y);
        }
    }
    // On its way: keep heading for wherever the list puts it.
    property Connections follow: Connections {
        target: root.live && !root.holding ? root.item : null
        function onYChanged() {
            root.spring.to(root.item.y);
        }
    }

    // Call before the list moves it (it's still at its old y), or with `dy`
    // to start that far from where it is now. Already on its way (or
    // waiting to go): it carries on, heading for the new place.
    function from(delay: int, dy: var) {
        if (live) {
            if (dy)
                spring.value += dy;
            return;
        }
        spring.set(item.y + (dy ?? 0));
        live = true;
        holding = true;
        wait.interval = Math.max(1, delay);
        wait.restart();
    }
}

pragma Singleton
import QtQuick
import Quickshell

// One shell menu open at a time: a tray icon's (bar/TrayItem.qml) or the
// dock's (dock/Dock.qml). The compositor closes a menu on a click in
// another app, but lets clicks on the shell's own windows (bar, dock,
// desktop cards) through, so those close it here (services/MenuCloser.qml).
Singleton {
    id: root

    // Who has a menu open (an object with closeMenu()) and what it is for
    // (a dock icon's app; nothing for a tray icon).
    property QtObject owner: null
    property var key: null

    // What the latest press on the shell's own windows closed, so the click
    // that follows on that same icon doesn't open it again (a toggle).
    property QtObject closedOwner: null
    property var closedKey: null
    property double closedAt: 0

    // `who` opens its menu for `what`: one open elsewhere closes first.
    function take(who, what) {
        if (owner && (owner !== who || key !== what))
            owner.closeMenu();
        owner = who;
        key = what;
    }

    // `who`'s menu has closed.
    function release(who) {
        if (owner === who) {
            owner = null;
            key = null;
        }
    }

    // A press on one of the shell's own windows, outside the menu.
    function pressed() {
        closedOwner = owner;
        closedKey = key;
        closedAt = Date.now();
        owner?.closeMenu();
    }

    // That press has just closed `who`'s menu for `what`.
    function justClosed(who, what) {
        return closedOwner === who && closedKey === what && Date.now() - closedAt < 2000;
    }
}

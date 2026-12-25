pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Whether the focused window is fullscreen (a game, a film), for
// Style.dndFullscreen (notifications go quietly to the list) and for pausing
// desktop widgets while fullscreen (dots/CardsWindow.qml).
//
// When MangoClients is already watching `mmsg watch all-clients` (the usual
// case), we read MangoClients.focusedClient directly instead of spawning a
// second `mmsg watch focusing-client` process. Only falls back to its own
// watcher if MangoClients is inactive or MINE_FULLSCREEN_CMD is set (tests).
Singleton {
    id: root

    readonly property bool watching: Style.dndFullscreen || Style.dots
    readonly property string fakeCommand: Quickshell.env("MINE_FULLSCREEN_CMD") ?? ""
    readonly property bool useMangoClients: fakeCommand === "" && MangoClients.active
    readonly property bool needOwnWatcher: watching && !useMangoClients

    property bool active: false
    property string appId: ""           // the fullscreen window's app
    property string monitor: ""         // and its monitor (the bar there is covered)

    function apply(full, app, mon) {
        if (full !== active)
            console.log("fullscreen:", full ? (app || "a window") + " is fullscreen, notifications go quietly to the list" : "back to normal");
        active = full;
        appId = full ? (app ?? "") : "";
        monitor = full ? (mon ?? "") : "";
    }

    function syncFromClients() {
        if (!watching || !useMangoClients)
            return;
        const c = MangoClients.focusedClient;
        apply(c !== null && c.fullscreen === true, c?.appId ?? "", c?.monitor ?? "");
    }

    function read(line) {
        let c;
        try {
            c = JSON.parse(line);
        } catch (e) {
            return;
        }
        // No window focused: {"id": null, …} or an empty object.
        const full = c?.id !== null && c?.id !== undefined && c.is_fullscreen === true;
        apply(full, c?.appid ?? "", c?.monitor ?? "");
    }

    Connections {
        target: MangoClients
        enabled: root.watching && root.useMangoClients
        function onFocusedClientChanged() {
            root.syncFromClients();
        }
    }

    Process {
        id: watcher
        command: root.fakeCommand !== "" ? ["sh", "-c", root.fakeCommand] : ["mmsg", "watch", "focusing-client"]

        stdout: SplitParser {
            onRead: line => root.read(line)
        }

        // mango restarted or mmsg died: try again in a moment.
        onExited: {
            if (root.needOwnWatcher) {
                root.apply(false, "", "");
                if (root.fakeCommand === "")
                    restart.start();
            }
        }
    }

    Timer {
        id: restart
        interval: 2000
        onTriggered: watcher.running = root.needOwnWatcher
    }

    function syncWatcher() {
        restart.stop();
        watcher.running = needOwnWatcher;
        if (!watching) {
            apply(false, "", "");
        } else if (useMangoClients) {
            syncFromClients();
        }
    }

    onNeedOwnWatcherChanged: syncWatcher()
    onWatchingChanged: syncWatcher()
    Component.onCompleted: syncWatcher()
}

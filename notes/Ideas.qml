import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.services

// A private collection, separate from Notes and its desktop card.
Scope {
    id: root

    property var entries: []
    property bool opened: false
    property string monitor: ""
    property bool readError: false
    property bool writeError: false

    function toggle() {
        if (opened) {
            window.item?.finish();
        } else {
            if (writeError)
                commit(entries);
            else if (!store.ready || readError)
                store.load();
            monitor = Monitors.panelScreen();
            opened = true;
        }
    }

    function commit(next) {
        if (readError)
            return;
        entries = next;
        store.save(JSON.stringify({ version: 1, entries: entries }) + "\n");
        store.flush();
    }

    StateStore {
        id: store
        path: Quickshell.env("MINE_IDEAS_STATE") || Quickshell.env("HOME") + "/.local/state/mine-shell/ideas.json"
        onLoaded: text => {
            try {
                const data = text.trim() ? JSON.parse(text) : { version: 1, entries: [] };
                if (data.version !== 1 || !Array.isArray(data.entries) || !data.entries.every(e =>
                    typeof e.text === "string" && typeof e.kind === "string" && Number.isFinite(e.updated)))
                    throw new Error("Invalid ideas file");
                root.entries = data.entries;
                root.readError = false;
            } catch (e) {
                root.readError = true;
                console.warn("Cannot load ideas", path, e);
            }
        }
        onSaved: ok => {
            root.writeError = !ok;
            if (!ok && !root.opened)
                Quickshell.execDetached(["notify-send", "Ideas", "Couldn’t save to disk. Open Ideas to retry."]);
        }
    }

    LazyLoader {
        id: window
        active: root.opened

        PanelWindow {
            id: panel
            screen: Quickshell.screens.find(s => s.name === root.monitor) ?? Quickshell.screens[0]
            anchors { top: true; right: true }
            margins.top: Style.barBottom + 10
            margins.right: 12
            implicitWidth: Math.min(380, screen.width - 24)
            implicitHeight: Math.min(root.entries.length ? 422 : 236, screen.height - margins.top - room - 12)
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "mine-ideas"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            function finish() {
                view.save();
                root.opened = false;
            }

            readonly property var keyboardScreen: Quickshell.screens.find(s => s.name.startsWith("eDP")) ?? Quickshell.screens[0]
            readonly property real room: OskState.open && screen === keyboardScreen ? Style.oskHeight + Style.marginEdge : 0
            IdeasView {
                id: view
                anchors.fill: parent
                entries: root.entries
                readError: root.readError
                writeError: root.writeError
                onCommit: next => root.commit(next)
                onCloseRequested: panel.finish()
            }
        }
    }
}

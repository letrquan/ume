pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import "../services/binds.js" as Binds

// Settings › Keyboard shortcuts (Style.settingsShortcuts): every mango bind
// from its config and the files it sources, in the cheat sheet's groups
// (services/Shortcuts.qml reads them, services/binds.js groups them), each
// with its keys and Edit (services/ConfigEdit.qml opens the file at that
// line). A filter at the top hides the rows that don't match (the same
// matching as the cheat sheet); the Settings search finds them too.
// Same keys bound twice get a quiet warning (mango uses the first).
// Read-only: change a key in its file; mango reads the file again when it's
// saved (auto_reload_config), and so does this page. When the config turns
// that off (auto_reload_config=0) there's a Reload button instead
// (`mmsg dispatch reload_config`).
//
// Sections.qml shows `section`. MINE_SETTINGS_DRYRUN=1 (tests): the reload
// and Edit are logged, not run.
Singleton {
    id: root

    readonly property bool dryRun: Quickshell.env("MINE_SETTINGS_DRYRUN") === "1"

    // The filter (the field at the top of the page; empty again on another
    // page, or once the window's search shows its matches instead).
    property string query: ""
    readonly property var words: Binds.words(query)

    // The field goes when the page is built again (a file was saved: it's
    // back at once, the filter stays) or when the search's matches take the
    // page (it isn't: the filter goes, so a match shown in its place later
    // isn't hidden by it).
    property bool fieldGone: false
    function filterGone() {
        fieldGone = true;
        Qt.callLater(() => {
            if (root.fieldGone)
                root.query = "";
        });
    }
    function filterBack() {
        fieldGone = false;
    }

    function shows(row, title) {
        return words.length === 0 || Binds.rowMatches(row, title, words);
    }
    // How many rows the filter leaves.
    readonly property int shownCount: {
        let n = 0;
        for (const g of Shortcuts.groups)
            for (const r of g.rows)
                if (shows(r, g.title))
                    n++;
        return n;
    }
    readonly property int rowCount: Shortcuts.groups.reduce((n, g) => n + g.rows.length, 0)

    // "binds.conf"
    function fileName(path) {
        return Binds.fileName(path);
    }
    // "binds.conf, line 12" / "binds.conf, lines 70–78" / "binds.conf, lines 12 and 13"
    function where(list) {
        if (!list || list.length === 0)
            return "";
        const file = list[0].file;
        if (list.some(w => w.file !== file))
            return list.map(w => fileName(w.file) + ":" + w.line).join(", ");
        const lines = list.map(w => w.line);
        const name = fileName(file) + ", ";
        if (lines.length === 1)
            return name + "line " + lines[0];
        const run = lines.every((n, i) => i === 0 || n === lines[i - 1] + 1);
        if (run && lines.length > 2)
            return name + "lines " + lines[0] + "–" + lines[lines.length - 1];
        return name + "lines " + lines.slice(0, -1).join(", ") + " and " + lines[lines.length - 1];
    }

    // The files with binds in them, in the order mango reads them.
    readonly property var bindFiles: {
        const out = [];
        for (const g of Shortcuts.groups)
            for (const r of g.rows)
                for (const w of r.where)
                    if (!out.includes(w.file))
                        out.push(w.file);
        return out;
    }

    function summary() {
        if (!Shortcuts.loaded)
            return "Reading mango's config…";
        const names = bindFiles.map(f => fileName(f));
        const list = names.length <= 1 ? names.join("") : names.slice(0, -1).join(", ") + " and " + names[names.length - 1];
        return Shortcuts.count + " in " + list + (Shortcuts.autoReload ? ". mango reads a file again as soon as you save it, and so does this page" : "");
    }

    function conflictText(c) {
        return "“" + c.first.desc + "” (" + fileName(c.first.file) + ", line " + c.first.line + ") is the one mango uses; “"
            + c.second.desc + "” (" + fileName(c.second.file) + ", line " + c.second.line + ") never runs";
    }

    // mango's config without auto_reload_config: read it again now.
    property var lastReload: []
    function reloadMango() {
        lastReload = ["mmsg", "dispatch", "reload_config"];
        if (dryRun) {
            console.log("settings (dry run): " + JSON.stringify(lastReload));
            return;
        }
        Quickshell.execDetached(lastReload);
        Shortcuts.load();
    }

    // ---- The section --------------------------------------------------------------------
    readonly property var topRows: {
        const rows = [
            { kind: "custom", source: "BindFilter.qml", label: "", search: false, launcher: false },
            { kind: "info", label: "Read from mango's config", text: () => root.summary(), shown: () => root.words.length === 0 },
            { kind: "info", label: "Edit opens the line in", text: () => ConfigEdit.how || "…", shown: () => root.words.length === 0 }
        ];
        if (!Shortcuts.autoReload)
            rows.push({ kind: "action", label: "Reload mango's settings", desc: "Your config has auto_reload_config=0, so a saved change waits for this (or Super+Ctrl+R)",
                        button: "Reload", run: () => root.reloadMango() });
        for (const c of Shortcuts.conflicts)
            rows.push({ kind: "info", label: c.keys + " is bound twice", text: () => root.conflictText(c) });
        return rows;
    }

    readonly property var section: ({
        id: "shortcuts", title: "Keyboard shortcuts", icon: "keyboard_command_key",
        blurb: "Every key mango knows, read from its config: its keys and what it does. Edit opens its file at that line.",
        groups: [{ title: "", rows: root.topRows }].concat(Shortcuts.groups.map(g => ({
            title: g.title,
            rows: g.rows.map(r => ({
                kind: "custom", source: "BindRow.qml", label: r.desc, key: r.id, words: r.keys,
                launcher: false, bind: r, shown: () => root.shows(r, g.title)
            }))
        })))
    })

    // ---- Reading again -------------------------------------------------------------------
    // When the window opens, when this page shows, and when mango's config or
    // a file with binds is saved while the window is open.
    Component.onCompleted: if (SettingsState.open && Style.settingsShortcuts) Shortcuts.load()
    Connections {
        target: SettingsState
        function onOpenChanged() {
            root.query = "";
            if (SettingsState.open && Style.settingsShortcuts)
                Shortcuts.load();
        }
        function onSectionChanged() {
            root.query = "";
            if (SettingsState.section === "shortcuts")
                Shortcuts.load();
        }
    }
    // mango's config.conf (a new source= line) and the files with binds.
    readonly property var watched: [Shortcuts.configPath].concat(bindFiles.filter(f => f !== Shortcuts.configPath))
    Instantiator {
        model: SettingsState.open && Style.settingsShortcuts ? root.watched : []
        delegate: FileView {
            required property string modelData
            path: modelData
            preload: false
            watchChanges: true
            printErrors: false
            onFileChanged: settle.restart()
        }
    }
    // Editors write in steps (a temp file, then the move): once it's quiet.
    Timer {
        id: settle
        interval: 300
        onTriggered: Shortcuts.load()
    }
}

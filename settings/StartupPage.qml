pragma Singleton
import QtQuick
import Quickshell
import qs.common
import qs.services
import "../services/binds.js" as Binds

// Settings › Startup apps (Style.settingsStartup): everything that starts or
// opens when you log in, in three groups:
//  1. the apps in ~/.config/autostart (services/Autostart.qml), each with a
//     switch, and a row to add one;
//  2. the apps open last time (Style.restoreApps; the rows come from
//     Sections.qml, which keeps them under Launcher & windows without this page);
//  3. the lines mango's config starts by itself (exec_once), to look at:
//     the typing, the shell. Edit opens the file at the line.
// Sections.qml shows `section(...)`.
Singleton {
    id: root

    // ---- mango's exec_once lines -----------------------------------------------------------
    // services/Shortcuts.qml has the whole config, every source= file in its
    // place. [{ name, command, file, line, own }]; own: the line that runs
    // the apps above (scripts/autostart.sh run).
    // (As text first: another line changed, the wallpaper's colors, and it's
    // the same text, so the page isn't built again.)
    readonly property var lines: JSON.parse(linesText)
    readonly property string linesText: JSON.stringify(Binds.lines(Shortcuts.text).map(l => {
        const command = l.marker ? "" : /^\s*exec(?:_once)?\s*=\s*(.*?)\s*$/.exec(l.text)?.[1] ?? "";
        return command === "" ? null : { name: programIn(command), command: command, file: l.file, line: l.line,
                                         own: /\/autostart\.sh\s+run\b/.test(command) };
    }).filter(l => l !== null))
    // Without that line the apps in the folder never start.
    readonly property bool hooked: !Shortcuts.loaded || lines.some(l => l.own)

    // "env A=1 /usr/bin/foo --bar >>log 2>&1" -> "foo"; "sh -c x.sh" -> "x"
    function programIn(command) {
        const skip = ["env", "sh", "bash", "exec", "setsid", "nohup", "python3", "node"];
        for (const w of command.split(/\s+/)) {
            const name = w.replace(/['"]/g, "").split("/").pop().replace(/\.(sh|py|js)$/, "");
            if (name !== "" && !/^[A-Za-z_][A-Za-z0-9_]*=/.test(w) && !w.startsWith("-") && !skip.includes(name))
                return name;
        }
        return command;
    }

    // The home folder as ~, a log at the end left out.
    function shortened(command) {
        const home = Quickshell.env("HOME") ?? "";
        const c = command.replace(/\s*(?:[12]?>>?\s*\S+\s*)+$/, "");
        return home === "" ? c : c.split(home + "/").join("~/");
    }

    // ---- The section -------------------------------------------------------------------------
    // `restoreRows`: group 2.
    function section(restoreRows) {
        const apps = Autostart.files.map(f => ({
            kind: "custom", source: "StartupAppRow.qml", key: f.file, file: f.file,
            label: f.name, desc: "Starts when you log in", launcher: false
        }));
        if (!hooked)
            apps.unshift({ kind: "info", label: "mango doesn't start these yet",
                           text: () => "Add this line to ~/.config/mango/config.conf: exec_once=" + Autostart.script + " run" });
        apps.push({ kind: "custom", source: "StartupAddRow.qml", key: "add", label: "Add an app", desc: "Starts when you log in" });
        const own = lines.filter(l => !l.own);
        return {
            id: "startup", title: "Startup apps", icon: "rocket_launch",
            blurb: "What starts when you log in. An app's own “start at login” switch shows up here too. Changes count from the next login.",
            groups: [
                { title: "Start at login", rows: apps },
                { title: "Open again from last time", rows: restoreRows }
            ].concat(own.length === 0 ? [] : [{
                title: "Started by mango's config",
                rows: own.map(l => ({
                    kind: "action", key: l.file + ":" + l.line, label: l.name, launcher: false,
                    desc: Binds.fileName(l.file) + ", line " + l.line + " · " + shortened(l.command),
                    button: "Edit", run: () => ConfigEdit.open(l.file, l.line)
                }))
            }])
        };
    }

    // ---- Reading again -------------------------------------------------------------------------
    // When the window opens (the search finds the apps too) and when this
    // page shows.
    function load() {
        if (!Style.settingsStartup)
            return;
        Autostart.refresh();
        Shortcuts.load();
    }
    Component.onCompleted: if (SettingsState.open) load()
    Connections {
        target: SettingsState
        function onOpenChanged() {
            if (SettingsState.open)
                root.load();
        }
        function onSectionChanged() {
            if (SettingsState.open && SettingsState.section === "startup")
                root.load();
        }
    }
}

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The apps in ~/.config/autostart, for Settings › Startup apps
// (settings/StartupPage.qml): what starts when you log in. An app's own
// "start at login" switch puts its entry there too, so it shows up here.
//
// scripts/autostart.sh does the work: mango runs `autostart.sh run` once at
// login (exec_once in ~/.config/mango/shell-mine.conf; mango doesn't run
// that folder by itself), and this reads and changes the entries through the
// same script. Read when the Settings window opens, when the page shows and
// after each change.
//
// Tests: MINE_AUTOSTART_SCRIPT (another script). The script follows
// XDG_CONFIG_HOME, XDG_DATA_HOME and XDG_DATA_DIRS.
Singleton {
    id: root

    readonly property string script: Quickshell.env("MINE_AUTOSTART_SCRIPT")
        || (Quickshell.shellDir + "/scripts/autostart.sh")

    // Every entry in the folder: "foot.desktop" -> { file, state, missing,
    // name, icon, command }. state: "on", "off", or "other" (for another
    // desktop only: GNOME's; not on the page).
    property var entries: ({})
    // The ones on the page: [{ file, name }], by name. Changes only when one
    // comes or goes, so a switch flipped doesn't build the page again.
    property var files: []
    property bool known: false            // a first read came back
    property string problem: ""           // what the last change said when it failed
    property string problemFile: ""       // ... and the entry it was for

    // ---- Reading ------------------------------------------------------------------------
    property bool again: false
    function refresh(fresh) {
        if (reader.running) {
            if (fresh)
                again = true;
            return;
        }
        reader.running = true;
    }

    Process {
        id: reader
        command: ["sh", root.script, "list"]
        stdout: StdioCollector {
            onStreamFinished: root.take(text)
        }
        onExited: {
            if (root.again) {
                root.again = false;
                Qt.callLater(root.refresh);
            }
        }
    }

    function take(text) {
        const found = {};
        for (const line of text.split("\n")) {
            const f = line.split("\t");
            if (f.length < 6)
                continue;
            // An AppImage that made its own entry: "Notes.AppImage" is Notes.
            const name = (f[3] || f[0].replace(/\.desktop$/, "")).replace(/\.appimage$/i, "");
            found[f[0]] = { file: f[0], state: f[1], missing: f[2] === "1", name: name,
                            icon: iconFor(f[4], name), command: f[5] };
        }
        entries = found;
        const list = Object.keys(found).filter(f => found[f].state !== "other")
            .map(f => ({ file: f, name: found[f].name })).sort((a, b) => a.name.localeCompare(b.name));
        if (JSON.stringify(list) !== JSON.stringify(files))
            files = list;
        known = true;
    }

    // Its own icon, else the one of the installed app of that name.
    function iconFor(icon, name) {
        const i = icon || DesktopEntries.heuristicLookup(name)?.icon || "";
        return i === "" ? "" : i.startsWith("/") ? i : Quickshell.iconPath(i, true);
    }

    // The apps that can still be added.
    readonly property var addable: DesktopEntries.applications.values
        .filter(e => entries[e.id + ".desktop"] === undefined)
        .sort((a, b) => a.name.localeCompare(b.name))

    // ---- Changing -----------------------------------------------------------------------
    function turn(file, on) {
        run(file, [on ? "on" : "off", file]);
    }
    function add(entryId) {
        run("", ["add", entryId + ".desktop"]);
    }
    // To the trash.
    function remove(file) {
        run(file, ["remove", file]);
    }

    // One change at a time; the next waits its turn.
    property var waiting: []
    function run(file, args) {
        waiting = waiting.concat([{ file: file, args: args }]);
        if (!writer.running)
            next();
    }
    function next() {
        const job = waiting[0];
        waiting = waiting.slice(1);
        problem = "";
        problemFile = job.file;
        writer.command = ["sh", script].concat(job.args);
        writer.running = true;
    }

    // Done once it has exited AND what it said was read (either can come first).
    Process {
        id: writer
        property int code: -1
        property int parts: 0
        onRunningChanged: if (running) parts = 0
        stderr: StdioCollector {
            id: said
            onStreamFinished: writer.part()
        }
        onExited: c => {
            code = c;
            part();
        }
        function part() {
            if (++parts < 2)
                return;
            if (code !== 0) {
                root.problem = said.text.trim().split("\n").pop() || ("Didn't work (" + code + ")");
                console.warn("startup apps:", JSON.stringify(command), "->", code, said.text.trim());
            }
            if (root.waiting.length > 0)
                Qt.callLater(root.next);
            root.refresh(true);
        }
    }
}

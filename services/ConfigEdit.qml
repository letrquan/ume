pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Opens a config file at a line in your editor (Settings › Keyboard
// shortcuts' Edit, a line in mango's config the Displays page points at).
// Which editor, by what's set and installed:
//  1. $VISUAL, else $EDITOR. A terminal one (vim, nano, micro, helix...) runs
//     in foot (or xdg-terminal-exec), opened at the line its own way
//     (`vim +12 file`, `micro file +12`, `hx file:12`); a windowed one too
//     (`code -g file:12`, `gnome-text-editor +12:1 file`, `kate --line 12`).
//  2. Neither set: gnome-text-editor at the line, if it's installed.
//  3. Otherwise xdg-open (the file's default app; the line is lost).
// `how` says which, in words, for the page.
//
// MINE_SETTINGS_DRYRUN=1 (tests): the command is logged and kept in
// `lastCommand`, not run.
Singleton {
    id: root

    readonly property bool dryRun: Quickshell.env("MINE_SETTINGS_DRYRUN") === "1"
    // The last command (run or, in a dry run, only built).
    property var lastCommand: []

    readonly property string chosen: (Quickshell.env("VISUAL") ?? "").trim() || (Quickshell.env("EDITOR") ?? "").trim()
    readonly property string chosenFrom: (Quickshell.env("VISUAL") ?? "").trim() !== "" ? "$VISUAL" : "$EDITOR"

    // What's installed, looked up once: { foot: true, ... }.
    property var installed: ({})
    property bool probed: false
    Process {
        running: true
        command: ["sh", "-c", 'for c in foot xdg-terminal-exec gnome-text-editor xdg-open "$1"; do command -v "$c" >/dev/null 2>&1 && echo "$c"; done',
                  "sh", root.chosen.split(/\s+/)[0] || "true"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = {};
                for (const c of text.split("\n"))
                    if (c.trim() !== "")
                        found[c.trim()] = true;
                root.installed = found;
                root.probed = true;
            }
        }
    }

    // How each editor is told the line. "term": runs in a terminal.
    function argsFor(base, file, line) {
        const n = String(Math.max(1, line));
        switch (base) {
        case "micro":
            return { term: true, args: [file, "+" + n] };
        case "hx": case "helix":
            return { term: true, args: [file + ":" + n] };
        case "code": case "codium": case "code-oss": case "vscodium":
            return { term: false, args: ["-g", file + ":" + n] };
        case "zed": case "zeditor": case "subl": case "sublime_text":
            return { term: false, args: [file + ":" + n] };
        case "gnome-text-editor":
            return { term: false, args: ["+" + n + ":1", file] };
        case "gedit": case "pluma": case "xed": case "mousepad": case "geany":
            return { term: false, args: ["+" + n, file] };
        case "kate": case "kwrite":
            return { term: false, args: ["--line", n, file] };
        default:            // vim, vi, nvim, nano, emacs -nw, kak, joe, ne, mcedit...
            return { term: true, args: ["+" + n, file] };
        }
    }

    function terminal(cmd) {
        if (installed["foot"])
            return ["foot"].concat(cmd);
        if (installed["xdg-terminal-exec"])
            return ["xdg-terminal-exec"].concat(cmd);
        return [Quickshell.env("TERMINAL") || "foot", "-e"].concat(cmd);
    }

    // The command for this file and line: [] when there's nothing to open with.
    function command(file, line) {
        if (chosen !== "") {
            const words = chosen.split(/\s+/);
            const base = words[0].split("/").pop();
            const a = argsFor(base, file, line);
            const cmd = words.concat(a.args);
            return a.term ? terminal(cmd) : cmd;
        }
        if (installed["gnome-text-editor"])
            return ["gnome-text-editor"].concat(argsFor("gnome-text-editor", file, line).args);
        if (installed["xdg-open"])
            return ["xdg-open", file];
        return [];
    }

    // In words, for the page ("Edit opens the line in gnome-text-editor").
    readonly property string how: {
        if (chosen !== "") {
            const base = chosen.split(/\s+/)[0].split("/").pop();
            const a = argsFor(base, "", 1);
            return base + " (" + chosenFrom + ")" + (a.term ? (installed["foot"] ? " in foot" : " in a terminal") : "");
        }
        if (!probed)
            return "";
        if (installed["gnome-text-editor"])
            return "gnome-text-editor ($EDITOR isn't set)";
        if (installed["xdg-open"])
            return "the file's default app (no $EDITOR, so not at the line)";
        return "";
    }

    function open(file, line) {
        const cmd = command(file, line);
        lastCommand = cmd;
        if (cmd.length === 0) {
            console.warn("settings: no editor to open", file);
            return;
        }
        if (dryRun) {
            console.log("settings (dry run): " + JSON.stringify(cmd));
            return;
        }
        Quickshell.execDetached(cmd);
    }
}

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import "match.js" as Match
import "terminals.js" as Terminals

// Snippets: text you paste again and again (a prompt you give your agents,
// a path, an address), one file each in Style.snippetsDir
// (~/.local/share/mine-shell/snippets; "<name>.txt" or "<name>.md", made
// the first time you keep one). In the launcher ";" lists them (";rev"
// finds "review", also by what's in it). Enter copies the text and pastes
// it into the window you were in (Ctrl+Shift+V in a terminal; with
// Style.snippetsPaste off it's only copied); Ctrl+Enter opens the file to
// edit. ";name" with no snippet of that name keeps what's on the clipboard
// as a new one. The newlines at the end of a file aren't pasted (a
// terminal would run the line). Only regular files are read, not links,
// up to 64 KiB each (scripts/snippets-list.sh); the text is read again
// from the file when it's pasted, and always goes to sh as an argument.
//
// How often each one was pasted goes with the apps' counts
// (services/Apps.qml, launcher.json, as "snippet:<name>").
//
// MINE_SNIPPETS_DIR (tests): another folder. MINE_LAUNCHER_DRYRUN covers
// pasting and saving too (Apps.detached: printed, not run).
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string dir: (Quickshell.env("MINE_SNIPPETS_DIR") || Style.snippetsDir).replace(/^~(?=\/|$)/, home)

    // [{ name, path, text, lower }], A to Z.
    property var list: []
    property bool loaded: false
    readonly property bool busy: lister.running

    // Read the folder again (the launcher does it each time ";" is typed).
    function refresh() {
        if (lister.running)
            again = true;
        else
            lister.running = true;
    }
    property bool again: false

    Process {
        id: lister
        command: ["sh", Quickshell.shellDir + "/scripts/snippets-list.sh", root.dir]
        stdout: StdioCollector {
            onStreamFinished: root.read(text)
        }
        onExited: (code, status) => {
            if (code !== 0)
                console.warn("snippets: can't read", root.dir, "(exit " + code + ")");
            if (root.again) {
                root.again = false;
                running = true;
            }
        }
    }

    function read(out) {
        const parts = out.split("\u0000");
        const found = [];
        for (let i = 0; i + 2 < parts.length; i += 3) {
            const name = parts[i], path = parts[i + 1], text = parts[i + 2];
            if (validName(name) && path.startsWith(dir + "/"))
                found.push({ name: name, path: path, text: text, lower: (name + "\n" + text).toLowerCase() });
        }
        found.sort((a, b) => a.name.localeCompare(b.name));
        list = found;
        loaded = true;
    }

    // A name you can keep a snippet under: a file name without a folder,
    // not hidden, no control characters, 60 at most.
    function validName(name) {
        return typeof name === "string" && name.length > 0 && name.length <= 60 && !name.startsWith(".")
            && !/[\/\u0000-\u001f\u007f]/.test(name);
    }

    function exists(name) {
        const n = name.toLowerCase();
        return list.some(s => s.name.toLowerCase() === n);
    }

    // The first line or two, on one line, for a result's second line.
    function preview(s) {
        const t = s.text.replace(/\s+/g, " ").trim();
        return t === "" ? "(empty)" : t.length > 140 ? t.slice(0, 140) + "…" : t;
    }

    function uses(s) {
        return Apps.counts["snippet:" + s.name] ?? 0;
    }

    // Snippets for what's typed after ";": by name (as apps are), then by
    // what's in them; the ones pasted most first among equals.
    function search(term) {
        const q = term.toLowerCase();
        const scored = [];
        for (const s of list) {
            let m = q === "" ? 1 : Match.nameScore(s.name.toLowerCase(), q);
            if (m === 0 && q !== "") {
                if (s.lower.includes(q))
                    m = 30;
                else {
                    const f = Match.fuzzy(s.name.toLowerCase(), q);
                    if (f > 0)
                        m = 15 + f;
                }
            }
            if (m > 0)
                scored.push({ m: m, s: s });
        }
        scored.sort((a, b) => b.m - a.m || uses(b.s) - uses(a.s) || a.s.name.localeCompare(b.s.name));
        return scored.map(x => x.s);
    }

    // Copy it, then (`target`: the app id of the window you were in) paste
    // it there once the launcher has let go of the keyboard.
    function paste(s, target) {
        Apps.countUse("snippet:" + s.name);
        Activities.expectCopy();
        const pasteCmd = target !== "" && Style.snippetsPaste ? " && sleep 0.25 && wtype " + Terminals.pasteKeys(target) : "";
        Apps.detached(["sh", "-c", 'text=$(cat -- "$1") || exit 1; printf %s "$text" | wl-copy' + pasteCmd, "snippet", s.path]);
    }

    // Open it in your text editor.
    function edit(s) {
        Apps.detached(["xdg-open", s.path]);
    }

    // What's on the clipboard (text) as a new snippet `name`. Written to a
    // new temporary file first, then linked to its name: `ln` never
    // replaces a file that's there (nor follows a link planted there).
    // Says how it went in a notification.
    function keepClipboard(name) {
        if (!validName(name))
            return false;
        Apps.detached(["sh", "-c", keepScript, "snippet", dir, dir + "/" + name + ".txt", name]);
        return true;
    }
    readonly property string keepScript: 'mkdir -p -m 700 -- "$1" || exit 1
tmp=$(mktemp -- "$1/.new.XXXXXX") || exit 1
if wl-paste --no-newline --type text >"$tmp" 2>/dev/null && [ -s "$tmp" ]; then
    if ln -- "$tmp" "$2" 2>/dev/null; then
        rm -f -- "$tmp"
        notify-send -a Snippets -i edit-paste "Snippet kept" "Type ;$3 in the launcher to paste it"
    else
        rm -f -- "$tmp"
        notify-send -a Snippets -i dialog-warning "No snippet kept" "There is one called $3 already"
    fi
else
    rm -f -- "$tmp"
    notify-send -a Snippets -i dialog-warning "No snippet kept" "There was no text on the clipboard"
fi'

    function openFolder() {
        Apps.detached(["sh", "-c", 'mkdir -p -m 700 -- "$1" && exec xdg-open "$1"', "snippet", dir]);
    }

    // ---- The launcher's rows -----------------------------------------------------
    function results(term, hint) {
        if (!loaded)
            return [hint("Reading your snippets…", dir.startsWith(home) ? "~" + dir.slice(home.length) : dir, "hourglass_empty")];
        const out = search(term).map(s => ({
            kind: "snippet", title: s.name, subtitle: preview(s), icon: "text_snippet", value: { op: "paste", snippet: s }
        }));
        const name = term.trim();
        if (name !== "" && !exists(name)) {
            if (validName(name))
                out.push({ kind: "snippet", title: "Keep the clipboard as “" + name + "”", subtitle: "A new snippet; ;" + name + " pastes it", icon: "note_add", value: { op: "keep", name: name } });
            else if (out.length === 0)
                out.push(hint("A snippet's name can't have / or start with a dot", "60 letters at most", "text_snippet"));
        }
        if (name === "") {
            if (out.length === 0)
                out.push(hint("No snippets yet", "Copy some text, then type ;name and Enter to keep it", "text_snippet"));
            out.push({ kind: "snippet", title: "Open the snippets folder", subtitle: "One text file each; Ctrl+Enter on a snippet opens it", icon: "folder_open", value: { op: "folder" } });
        }
        return out;
    }

    // Enter (`alt`: Ctrl+Enter) on one of those rows.
    function run(value, alt, target) {
        if (value.op === "paste") {
            if (alt)
                edit(value.snippet);
            else
                paste(value.snippet, target);
        } else if (value.op === "keep") {
            keepClipboard(value.name);
        } else if (value.op === "folder") {
            openFolder();
        }
        return true;
    }
}

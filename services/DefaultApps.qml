pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// What opens what, for Settings → Default apps: one role per row (the web
// browser, mail, files, the terminal, ...), each a few MIME types.
//
// Read with `xdg-mime query default <type>` for every type at once (one
// sh, scripts/default-apps.sh query), only when the page is shown (its rows
// call refresh()) and again after each change. Which apps can open a role:
// the apps whose desktop entry lists one of its types (MimeType=; Quickshell
// doesn't read that line, so the same script reads every app's entry), the
// one in use now always among them. Apps hidden from menus (NoDisplay:
// Brave's second entry, DMS's link opener and notepad) aren't offered,
// unless one is what opens the role now (Quickshell doesn't list those, so
// their name and icon come from the script too); Hidden=true ones never.
// The terminal is xdg-terminal-exec's: the first list it reads
// that is there ($XDG_CONFIG_HOME/<desktop>-xdg-terminals.list for each
// desktop in $XDG_CURRENT_DESKTOP, under mango "mango-xdg-terminals.list",
// then xdg-terminals.list); none: no Terminal row. Apps that call
// themselves a terminal (Categories=TerminalEmulator) are offered.
//
// A role is split when its types don't all open in the same app (a PNG in
// one, a JPEG in another): its row says which opens what and offers "Use X
// for all", X the app most of them open in.
//
// Changing one: `xdg-mime default <app>.desktop <its types>` (which edits
// ~/.config/mimeapps.list), the web browser's application/xhtml+xml too when
// the browser says it opens it. The first time, mimeapps.list is copied to
// mimeapps.list.before-mine, and the terminal list to <list>.before-mine;
// never again after that, so they keep what was there before the shell
// changed anything.
//
// Tests: MINE_DEFAULTAPPS_DRYRUN=1 (nothing is written: the commands are
// logged and the page shows the change), MINE_DEFAULTAPPS_SCRIPT (another
// script). The script follows XDG_CONFIG_HOME / XDG_DATA_DIRS, and
// XDG_MIME / XDG_TERMINAL_EXEC name other commands.
Singleton {
    id: root

    readonly property bool dryRun: Quickshell.env("MINE_DEFAULTAPPS_DRYRUN") === "1"
    readonly property string script: Quickshell.env("MINE_DEFAULTAPPS_SCRIPT")
        || (Quickshell.shellDir + "/scripts/default-apps.sh")

    // Each role's types, with the short names its row uses for them.
    // `also`: written with the others when the app says it opens them.
    readonly property var roles: [
        { id: "browser", types: ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"],
          names: ["http links", "https links", "web pages"], also: ["application/xhtml+xml"] },
        { id: "mail", types: ["x-scheme-handler/mailto"], names: ["mail links"] },
        { id: "files", types: ["inode/directory"], names: ["folders"] },
        { id: "terminal", terminal: true, types: [], names: [] },
        { id: "text", types: ["text/plain"], names: ["text files"] },
        { id: "images", types: ["image/png", "image/jpeg", "image/webp", "image/gif"], names: ["PNG", "JPEG", "WebP", "GIF"] },
        { id: "video", types: ["video/mp4", "video/webm", "video/x-matroska"], names: ["MP4", "WebM", "MKV"] },
        { id: "music", types: ["audio/mpeg", "audio/flac", "audio/ogg"], names: ["MP3", "FLAC", "OGG"] },
        { id: "pdf", types: ["application/pdf"], names: ["PDF"] },
        { id: "archives", types: ["application/zip", "application/x-tar", "application/x-compressed-tar", "application/x-7z-compressed", "application/vnd.rar"],
          names: ["ZIP", "TAR", "TAR.GZ", "7Z", "RAR"] }
    ]
    readonly property var allTypes: roles.reduce((all, r) => all.concat(r.types, r.also ?? []), [])

    // ---- What the last read found ---------------------------------------------------
    property var defaults: ({})           // "image/png" -> "org.gnome.Loupe.desktop" ("" = none)
    property var handlers: ({})           // "zen.desktop" -> ["text/html", ...]
    // Every app's entry as the script read it: "zen.desktop" -> { name, icon,
    // categories: [...], hidden (Hidden=true), noDisplay }.
    property var files: ({})
    property string terminalList: ""      // the list file ("" = none: no Terminal row)
    property string terminalCurrent: ""   // "foot.desktop"
    property bool known: false            // a first read came back
    property string problem: ""           // what the last change said when it failed
    property string problemRole: ""       // ... and the role it was for

    // Every role's row: { ready, available, current, name, icon, split,
    // detail, apps: [{ entry, name, icon, current, only }] }.
    readonly property var byRole: {
        const entries = {};
        for (const e of DesktopEntries.applications.values)
            entries[e.id] = e;
        const out = {};
        for (const r of roles)
            out[r.id] = describe(r, entries);
        return out;
    }

    function role(id) {
        return roles.find(r => r.id === id) ?? null;
    }

    function bare(entry) {
        return String(entry ?? "").replace(/\.desktop$/, "");
    }
    // Quickshell's name (in your language) and icon, else the entry's own.
    function nameOf(entry, entries) {
        const e = entries[bare(entry)];
        return e ? e.name : files[entry]?.name || bare(entry);
    }
    function iconOf(entry, entries) {
        const e = entries[bare(entry)];
        const icon = e ? e.icon : files[entry]?.icon ?? "";
        return icon === "" ? "" : icon.startsWith("/") ? icon : Quickshell.iconPath(icon, true);
    }
    // Offered in the list: a real app, not hidden; one hidden from menus
    // only while it's the one in use.
    function offered(entry, inUse) {
        const f = files[entry];
        return f !== undefined && !f.hidden && (!f.noDisplay || inUse.includes(entry));
    }

    // "PNG", "PNG and GIF", "PNG, WebP and GIF"
    function joined(words) {
        return words.length < 2 ? (words[0] ?? "") : words.slice(0, -1).join(", ") + " and " + words[words.length - 1];
    }

    function describe(r, entries) {
        if (r.terminal) {
            const current = terminalCurrent;
            const apps = Object.keys(files).filter(a => files[a].categories.includes("TerminalEmulator") && offered(a, [current]));
            if (current !== "" && !apps.includes(current))
                apps.push(current);
            return finish({ ready: known, available: terminalList !== "", current: current, split: false, detail: "" }, apps, current, r, entries);
        }

        // The app most of its types open in (the first type's on a tie).
        const per = r.types.map(t => defaults[t] ?? "");
        const votes = {};
        for (const a of per)
            if (a !== "")
                votes[a] = (votes[a] ?? 0) + 1;
        let current = "";
        for (const a of per)
            if (a !== "" && (current === "" || votes[a] > votes[current]))
                current = a;
        const split = new Set(per).size > 1;

        // Split: "PNG and GIF: Image Viewer · JPEG: Chrome · WebP: nothing"
        let detail = "";
        if (split) {
            const groups = [];
            per.forEach((a, i) => {
                const g = groups.find(x => x.app === a);
                if (g)
                    g.names.push(r.names[i]);
                else
                    groups.push({ app: a, names: [r.names[i]] });
            });
            detail = groups.map(g => joined(g.names) + ": " + (g.app === "" ? "nothing" : nameOf(g.app, entries))).join(" · ");
        }

        const apps = Object.keys(handlers).filter(a => r.types.some(t => handlers[a].includes(t)) && offered(a, per));
        for (const a of per)
            if (a !== "" && !apps.includes(a))
                apps.push(a);
        return finish({ ready: known, available: true, current: current, split: split, detail: detail }, apps, current, r, entries);
    }

    function finish(info, apps, current, r, entries) {
        info.name = current !== "" ? nameOf(current, entries) : "";
        info.icon = current !== "" ? iconOf(current, entries) : "";
        info.apps = apps.map(a => {
            const can = handlers[a] ?? [];
            const missing = r.types.filter(t => !can.includes(t));
            return {
                entry: a,
                name: nameOf(a, entries),
                icon: iconOf(a, entries),
                current: a === current,
                // Says it opens only some of them: "PNG and JPEG only".
                only: !r.terminal && missing.length > 0 && missing.length < r.types.length
                    ? joined(r.names.filter((n, i) => can.includes(r.types[i]))) + " only" : ""
            };
        }).sort((a, b) => a.name.localeCompare(b.name));
        return info;
    }

    // ---- Reading ------------------------------------------------------------------------
    // The rows ask when they're made: one read for them all. `fresh`
    // (after a change): a read already running may be from before it, so
    // there's another one after it.
    property bool again: false
    function refresh(fresh) {
        if (query.running) {
            if (fresh)
                again = true;
            return;
        }
        query.running = true;
    }

    Process {
        id: query
        command: ["sh", root.script, "query"].concat(root.allTypes)
        stdout: StdioCollector {
            onStreamFinished: root.take(text)
        }
        onExited: {
            if (root.again) {
                root.again = false;
                running = true;
            }
        }
    }

    function take(text) {
        const found = {};
        const can = {};
        const seen = {};
        let list = "";
        let term = "";
        for (const line of text.split("\n")) {
            const f = line.split("\t");
            if (f[0] === "D" && f.length >= 3)
                found[f[1]] = f[2].trim();
            else if (f[0] === "A" && f.length >= 7 && seen[f[1]] === undefined) {
                // The first file of a name counts (a Hidden one too: it hides the others).
                const items = s => s.split(";").map(t => t.trim()).filter(t => t !== "");
                seen[f[1]] = { name: f[3], icon: f[4], categories: items(f[5]), hidden: f[6].includes("h"), noDisplay: f[6].includes("n") };
                if (!seen[f[1]].hidden && f[2] !== "")
                    can[f[1]] = items(f[2]);
            } else if (f[0] === "T" && f.length >= 3) {
                list = f[1];
                term = f[2].trim().replace(/:.*$/, "");    // "foot.desktop:server" -> its app
            }
        }
        defaults = found;
        files = seen;
        handlers = can;
        terminalList = list;
        terminalCurrent = term;
        known = true;
    }

    // ---- Changing -----------------------------------------------------------------------
    // The app (its file name, "zen.desktop") for every type of the role.
    function set(roleId, entry) {
        const r = role(roleId);
        if (!r || !/^[A-Za-z0-9._+-]+\.desktop$/.test(entry))
            return;
        problemRole = roleId;
        if (r.terminal) {
            if (terminalList === "")
                return;
            run(["sh", script, "terminal", terminalList, entry], () => terminalCurrent = entry);
            return;
        }
        const can = handlers[entry] ?? [];
        const types = r.types.concat((r.also ?? []).filter(t => can.includes(t)));
        run(["sh", script, "set", entry].concat(types), () => {
            const next = Object.assign({}, defaults);
            for (const t of types)
                next[t] = entry;
            defaults = next;
        });
    }

    // A split role: the app most of its types already open in, for all of them.
    function useForAll(roleId) {
        const info = byRole[roleId];
        if (info && info.current !== "")
            set(roleId, info.current);
    }

    // One change at a time; the next waits its turn. `pretend` is what a
    // dry run shows instead.
    property var waiting: []
    function run(cmd, pretend) {
        problem = "";
        if (dryRun) {
            console.log("default apps (dry run): would run", JSON.stringify(cmd));
            pretend();
            return;
        }
        if (writer.running) {
            waiting = waiting.concat([cmd]);
            return;
        }
        writer.command = cmd;
        writer.running = true;
    }

    // Done once it has exited AND what it said was read (either can come first).
    Process {
        id: writer
        property int code: -1
        property int parts: 0
        onRunningChanged: if (running) parts = 0
        stderr: StdioCollector {
            id: writerErr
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
                root.problem = writerErr.text.trim().split("\n").pop() || ("Didn't work (" + code + ")");
                console.warn("default apps:", JSON.stringify(command), "->", code, writerErr.text.trim());
            }
            if (root.waiting.length > 0) {
                command = root.waiting[0];
                root.waiting = root.waiting.slice(1);
                running = true;
            } else {
                root.refresh(true);
            }
        }
    }
}

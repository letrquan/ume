pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.common

// The open windows, for the launcher (Style.launcherWindows): typing part
// of a window's title or of its app's name lists it (services/Apps.qml,
// kind "window"; "book" finds the terminal whose title is the Claude Code
// session "book"), and Enter goes there, on its workspace.
//
// The shell sees every window (app id and title) but not its workspace or
// mango's id for it: `mmsg get all-clients` says those, matched by app id
// + title the way Alt+Tab does (services/SwitcherState.qml). All of it only
// while the launcher is open: mango's list is read when it opens, and again
// when a window comes, goes, or really changes its title. Claude Code puts
// its state in front of its title (◐ / ◑ while it works, ✳ once it stops;
// services/Agents.qml), other tools a spinner: those signs are left out of
// the match, so their ticking changes nothing, and Claude Code's state
// shows as a word instead ("Working", "Waiting").
//
// Going to a window: the launcher closes first (it gives the keyboard back,
// and mango hands it to the window you were in, which would undo a switch
// made at the same moment), then mango's list is read once more and
// `mmsg dispatch focusid client,<id>` (it also changes workspace) goes to
// the id it just gave for that app + title. Only a whole number: for a bad
// id mango acts on the FOCUSED window. When mango can't tell which window
// it is, Toplevel.activate().
//
// MINE_WINDOWS_DRYRUN=1 (tests): the switch is only printed; so it is with
// MINE_LAUNCHER_DRYRUN=1, unless MINE_WINDOWS_DRYRUN=0 (a sandbox with its
// own mango that wants the real focusid).
Singleton {
    id: root

    readonly property bool dryRun: Quickshell.env("MINE_WINDOWS_DRYRUN") === "1"
        || (Quickshell.env("MINE_LAUNCHER_DRYRUN") === "1" && Quickshell.env("MINE_WINDOWS_DRYRUN") !== "0")
    readonly property bool watching: Style.launcherWindows && LauncherState.open

    // The shell's own windows (the Settings window) aren't listed; the
    // launcher itself is a layer, never a window.
    readonly property var ownApps: ["org.quickshell"]
    // At most this many in the launcher's list.
    readonly property int maxShown: 6

    // The windows now, in the order they opened: [{ toplevel, appId, app
    // (its name), name (the title without its signs), status ("working" |
    // "idle" | ""), tag (its workspace, 0 = not known), global, icon }].
    // Only replaced when something the launcher shows changed.
    property var list: []
    property string listKey: ""
    // mango's windows, last read ([{ id, appid, title, tags, … }]).
    property var clients: []

    // "working" (◐ ◑), "idle" (✳) or "" (not Claude Code): only the first
    // sign and a space after it, so the title's own text never counts.
    function statusOf(title) {
        if (/^[◐◑](\s|$)/.test(title ?? ""))
            return "working";
        if (/^✳(\s|$)/.test(title ?? ""))
            return "idle";
        return "";
    }
    // The title without the signs in front (symbols, arrows, shapes,
    // dingbats, braille: U+2000-2BFF, like Alt+Tab's match).
    function nameOf(title) {
        return (title ?? "").replace(/^[ -⯿\s]+/, "");
    }
    function same(appId, title, t) {
        return (appId ?? "") === (t?.appId ?? "") && nameOf(title) === nameOf(t?.title);
    }

    // mango's entry for a window: by app id + title; two alike (two new
    // terminals) go by the order they opened, which mango's ids and the
    // shell's window list both keep. null when it can't tell.
    function clientOf(t, list, tops) {
        const found = list.filter(c => same(c.appid, c.title, t)).sort((a, b) => a.id - b.id);
        if (found.length === 1)
            return found[0];
        const ours = tops.filter(x => same(x.appId, x.title, t));
        return found.length > 1 && found.length === ours.length ? found[ours.indexOf(t)] : null;
    }

    function parse(text) {
        try {
            const data = JSON.parse(text);
            return Array.isArray(data) ? data : (data.clients ?? []);
        } catch (e) {
            return [];
        }
    }

    // ---- Keeping the list --------------------------------------------------------------
    // One of these per window while watching; `sig` only changes when what
    // the launcher shows would (not on Claude Code's ◐ ◑ ticks).
    Instantiator {
        id: watcher
        model: root.watching ? ToplevelManager.toplevels : null

        delegate: QtObject {
            required property Toplevel modelData
            readonly property string sig: (modelData?.appId ?? "") + "\n" + root.nameOf(modelData?.title) + "\n" + root.statusOf(modelData?.title)
            onSigChanged: root.changed()
        }

        onObjectAdded: root.changed()
        onObjectRemoved: root.changed()
    }

    onWatchingChanged: {
        if (watching) {
            read.restart();
        } else {
            read.stop();
            clients = [];
            list = [];
            listKey = "";
        }
    }

    // A window came, went or changed: the list now (with the workspaces
    // known so far), mango's list again in a moment.
    function changed() {
        Qt.callLater(rebuild);
        if (watching)
            read.restart();
    }

    Timer {
        id: read
        interval: 150
        onTriggered: {
            if (!root.watching)
                return;
            if (lister.running)
                restart();
            else
                lister.running = true;
        }
    }

    Process {
        id: lister
        command: ["mmsg", "get", "all-clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.watching)
                    return;
                root.clients = root.parse(text);
                root.rebuild();
            }
        }
    }

    function rebuild() {
        if (!watching)
            return;
        const tops = [];
        for (let i = 0; i < watcher.count; i++) {
            const t = watcher.objectAt(i)?.modelData;
            if (t && !ownApps.includes(t.appId ?? ""))
                tops.push(t);
        }
        const out = [];
        for (const t of tops) {
            const c = clientOf(t, clients, tops);
            // Scratchpads (the drop-down terminal) have keys of their own.
            if (c && (c.is_scratchpad || c.is_namedscratchpad))
                continue;
            const appId = t.appId ?? "";
            const entry = DesktopEntries.byId(appId) ?? DesktopEntries.heuristicLookup(appId);
            out.push({
                toplevel: t,
                appId: appId,
                app: entry?.name || appId || "Window",
                name: nameOf(t.title),
                status: statusOf(t.title),
                tag: c?.tags?.[0] ?? 0,
                global: c?.is_global ?? false,
                icon: MangoClients.iconFor(appId)
            });
        }
        // The windows themselves count too (one closing as another just
        // like it opens).
        const key = out.map(w => tops.indexOf(w.toplevel) + "\t" + w.appId + "\t" + w.name + "\t" + w.status + "\t" + w.tag + "\t" + w.global).join("\n")
            + "\n" + tops.length;
        if (key === listKey && out.every((w, i) => w.toplevel === list[i]?.toplevel))
            return;
        listKey = key;
        list = out;
    }

    // ---- Finding -------------------------------------------------------------------------
    // How well a window fits what's typed (lower case), on the launcher's
    // scale for an app's name (Apps.matchOf): 120 its whole title or app
    // name, 100 the start of one, 85 a word's start, 65 inside (3 letters
    // or more); 0 not at all. The app id only as a whole or its start.
    function matchOf(w, q) {
        let best = 0;
        for (const text of [w.name, w.app]) {
            const t = (text ?? "").toLowerCase();
            if (t === "")
                continue;
            if (t === q)
                return 120;
            if (t.startsWith(q))
                best = Math.max(best, 100);
            else if (t.split(/[\s\-_.\/:|·—–]+/).some(x => x.startsWith(q)))
                best = Math.max(best, 85);
            else if (q.length >= 3 && t.includes(q))
                best = Math.max(best, 65);
        }
        const id = w.appId.toLowerCase();
        if (id === q)
            best = Math.max(best, 120);
        else if (id.startsWith(q))
            best = Math.max(best, 100);
        return best;
    }

    // The launcher's rows for `q` (lower case, trimmed; 2 letters or
    // more), best first: [{ s, r }].
    function search(q) {
        if (q.length < 2)
            return [];
        const found = [];
        for (const w of list) {
            const s = matchOf(w, q);
            if (s > 0)
                found.push({ s: s, r: resultOf(w) });
        }
        return found.sort((a, b) => b.s - a.s).slice(0, maxShown);
    }

    function resultOf(w) {
        const where = w.global ? "every workspace" : w.tag > 0 ? "workspace " + w.tag : "";
        const state = w.status === "working" ? "Working" : w.status === "idle" ? "Waiting" : "";
        return {
            kind: "window",
            title: w.name || w.app,
            subtitle: [w.app, where, state].filter(s => s !== "").join(" · "),
            icon: w.icon,
            appName: w.app,
            value: w
        };
    }

    // ---- Going to one ----------------------------------------------------------------------
    property var pending: null
    function focus(w) {
        const t = w?.toplevel;
        if (!t)
            return;
        pending = t;
        focusLater.restart();
    }

    Timer {
        id: focusLater
        interval: 60
        onTriggered: if (root.pending) finder.running = true
    }

    Process {
        id: finder
        command: ["mmsg", "get", "all-clients"]
        stdout: StdioCollector {
            onStreamFinished: root.focusFound(text)
        }
    }

    function focusFound(text) {
        const t = pending;
        pending = null;
        const tops = ToplevelManager.toplevels.values;
        // Closed in the meantime.
        if (!t || !tops.includes(t))
            return;
        const id = clientOf(t, parse(text), tops)?.id ?? -1;
        const known = Number.isInteger(id) && id >= 0;
        console.log("launcher: to window", t.appId, "|", nameOf(t.title), "| mango id", known ? id : "not known");
        if (dryRun)
            console.log("launcher (dry run):", known ? "mmsg dispatch focusid client," + id : "activate()");
        else if (known)
            Quickshell.execDetached(["mmsg", "dispatch", "focusid", "client," + id]);
        else
            t.activate();
    }
}

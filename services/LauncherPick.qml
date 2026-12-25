pragma Singleton
import QtQuick
import Quickshell
import qs.common
import "match.js" as Match

// `mine pick` (scripts/mine-pick): the launcher as a picker, like dmenu. A
// script pipes lines in; they show in the launcher (launcher/PickList.qml),
// found as you type the same way apps are (services/match.js), and the one
// you pick goes back to the script, which prints it:
//
//      cliphist list | mine pick --with-nth 2 | cliphist decode | wl-copy
//
// The script talks to shell.qml's second socket ($XDG_RUNTIME_DIR/
// qs-mine-pick.sock) and stays on the line until it has its answer. It
// sends, a line each:
//      mine-pick 1          (what's asking, and how it talks)
//      prompt Wi-Fi         optional: prompt / placeholder <text>, multi,
//      multi                nosort, onlymatch, nth <column>, icons <column>,
//      lines 3              width <px>, rows <count>; then lines <count>,
//      home                 and that many lines. A line with tabs is split
//      office               into columns: column `nth` (1 unless asked)
//      café                 shows and is searched.
// The answer is one line, then the shell hangs up:
//      pick 0 2     the rows picked, by their place in the list (from 0);
//                   the script prints its own copy of them, byte for byte
//      text café    Enter with nothing matching: what was typed (dmenu's way)
//      cancel       Esc, a click outside, Super, or another pick came
//      error <why>
// A script that goes away (Ctrl+C, killed) hangs up first, and the picker
// closes. The lines are only shown, never run or opened; an icon is a theme
// icon's name or an image file's absolute path, nothing else. Nothing is
// counted as opened (Apps' launch counts stay as they were).
Singleton {
    id: root

    // MINE_PICK_SOCKET: tests (scripts/mine-pick reads it too).
    readonly property string socketPath: Quickshell.env("MINE_PICK_SOCKET")
        || `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/qs-${Quickshell.shellDir.replace(/\/+$/, "").split("/").pop()}-pick.sock`

    // The list the launcher shows; null while it's its usual self. It stays
    // while the launcher shrinks back after a pick, and goes with its window.
    // { id, count, titles, lower, icons (null: no icon column), multi, sort,
    //   onlyMatch, rows, width, prompt, placeholder }
    property var shown: null
    // The script still waiting for an answer (its connection), or null.
    property var caller: null
    property int serial: 0
    // More than this many lines: "error" (they'd only slow the shell down).
    readonly property int maxLines: 200000

    // ---- Reading a request (shell.qml's socket hands over each line) ---------------
    function newRequest() {
        return { started: false, opts: {}, want: -1, lines: [], done: false };
    }

    function read(sock, req, line) {
        if (!req || req.done)
            return;
        if (req.want >= 0) {
            req.lines.push(line);
            if (req.lines.length >= req.want)
                finish(sock, req);
            return;
        }
        if (!req.started) {
            if (line !== "mine-pick 1") {
                req.done = true;
                send(sock, "error this socket is for mine pick");
                return;
            }
            req.started = true;
            return;
        }
        const space = line.indexOf(" ");
        const key = space < 0 ? line : line.slice(0, space);
        const value = space < 0 ? "" : line.slice(space + 1);
        const count = /^[0-9]{1,7}$/.test(value) ? parseInt(value) : -1;
        switch (key) {
        case "prompt":
        case "placeholder":
            req.opts[key] = value.slice(0, 120);
            break;
        case "multi":
        case "nosort":
        case "onlymatch":
            req.opts[key] = true;
            break;
        case "nth":
        case "icons":
        case "width":
        case "rows":
            if (count > 0)
                req.opts[key] = count;
            break;
        case "lines":
            if (count < 0 || count > maxLines) {
                req.done = true;
                send(sock, count < 0 ? "error no line count" : `error too many lines (${maxLines} at most)`);
                return;
            }
            req.want = count;
            if (count === 0)
                finish(sock, req);
            break;
        // Anything else: a newer mine-pick's; left out.
        }
    }

    function finish(sock, req) {
        req.done = true;
        const lines = req.lines;
        // Not kept on the connection: the shell holds on to those (Quickshell
        // keeps every Socket its server made).
        req.lines = [];
        begin(sock, req.opts, lines);
    }

    // ---- The pick ------------------------------------------------------------------
    function begin(sock, opts, lines) {
        if (!Style.launcherPick) {
            send(sock, "error turned off in Settings › Launcher & windows");
            return;
        }
        // A second pick: the first gets nothing (its mine pick exits 1).
        cancel();
        const n = lines.length, nth = opts.nth ?? 1, iconAt = opts.icons ?? 0;
        const titles = new Array(n), lower = new Array(n), icons = iconAt > 0 ? new Array(n) : null;
        for (let i = 0; i < n; i++) {
            const line = lines[i];
            let title = line;
            let icon = "";
            if (line.indexOf("\t") >= 0) {
                const cols = line.split("\t");
                // A line without that column shows whole.
                title = cols[nth - 1] ?? line;
                if (icons)
                    icon = cols[iconAt - 1] ?? "";
            }
            if (title.length > 400)
                title = title.slice(0, 400);
            // Control characters (a terminal's colors, a stray \r) as spaces.
            if (/[\x00-\x08\x0a-\x1f\x7f]/.test(title))
                title = title.replace(/[\x00-\x08\x0a-\x1f\x7f]/g, " ");
            titles[i] = title;
            lower[i] = title.toLowerCase();
            if (icons)
                icons[i] = iconOf(icon);
        }
        serial++;
        shown = {
            id: serial,
            count: n,
            titles: titles,
            lower: lower,
            icons: icons,
            multi: opts.multi === true,
            sort: opts.nosort !== true,
            onlyMatch: opts.onlymatch === true,
            rows: opts.rows ?? 0,
            width: opts.width ?? 0,
            prompt: opts.prompt ?? "",
            placeholder: opts.placeholder ?? ""
        };
        caller = sock;
        LauncherState.showPick();
    }

    // Only a theme icon's name ("firefox", "network-wireless-symbolic") or an
    // image file's absolute path; "" for anything else (no web addresses).
    function iconOf(name) {
        const t = name.trim();
        if (t.length > 300)
            return "";
        if (/^[A-Za-z0-9][A-Za-z0-9_.+@-]*$/.test(t))
            return t;
        if (/^\/[^\x00-\x1f]*\.(png|svg|svgz|jpg|jpeg|webp|xpm|ico|gif|bmp)$/i.test(t))
            return t;
        return "";
    }

    // The rows for `q` (lower case, trimmed): line numbers, best first (the
    // launcher's scale for an app's name, then its letters in order; a tie
    // keeps the list's order), or in the list's own order (--no-sort).
    // `within`: what a shorter query that `q` starts with found (in the
    // list's order); typing on only looks among those.
    // { rows, found (in the list's order) }
    function filter(pick, q, within) {
        const n = pick.count;
        if (q === "") {
            const all = new Array(n);
            for (let i = 0; i < n; i++)
                all[i] = i;
            return { rows: all, found: all };
        }
        const lower = pick.lower;
        const m = within ? within.length : n;
        const found = [];
        const byScore = [];
        for (let k = 0; k < m; k++) {
            const i = within ? within[k] : k;
            const text = lower[i];
            let s = Match.nameScore(text, q);
            if (s === 0) {
                const f = Match.fuzzy(text, q);
                if (f === 0)
                    continue;
                s = 15 + f;
            }
            found.push(i);
            if (pick.sort) {
                if (!byScore[s])
                    byScore[s] = [];
                byScore[s].push(i);
            }
        }
        if (!pick.sort)
            return { rows: found, found: found };
        let rows = [];
        for (let s = byScore.length - 1; s > 0; s--)
            if (byScore[s])
                rows = rows.concat(byScore[s]);
        return { rows: rows, found: found };
    }

    // The picked rows (line numbers): to the script, and the launcher closes.
    function choose(lines) {
        if (!caller)
            return;
        const sock = caller;
        caller = null;
        send(sock, "pick " + lines.join(" "));
        LauncherState.close();
    }

    // Enter with nothing matching: what was typed.
    function chooseText(text) {
        if (!caller)
            return;
        const sock = caller;
        caller = null;
        send(sock, "text " + text.replace(/[\r\n]/g, " "));
        LauncherState.close();
    }

    // Nothing picked (the launcher closed, or another pick came).
    function cancel() {
        if (!caller)
            return;
        const sock = caller;
        caller = null;
        send(sock, "cancel");
    }

    // A connection went (its script was stopped): its picker closes.
    function lost(sock) {
        if (sock !== caller)
            return;
        caller = null;
        LauncherState.close();
    }

    // The launcher's window went, or it opened as itself: the list goes.
    function release() {
        cancel();
        // Only when there was one: LauncherView starts over on a change.
        if (shown !== null)
            shown = null;
    }

    function send(sock, line) {
        try {
            if (sock && sock.connected) {
                sock.write(line + "\n");
                sock.flush();
                sock.connected = false;
            }
        } catch (e) {
            console.warn("mine pick: couldn't answer:", e);
        }
    }
}

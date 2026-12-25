.pragma library

// Dropped files, and opening them with an app (the dock, services/FileDrop.qml).
//
// files(urls): what a drop brings (drop.urls as text) as [{ path, uri }]:
//   a file on this computer has its path ("/home/…/Ảnh chụp màn hình.png")
//   and a clean file:// uri; anything else (a web link from the browser)
//   only its uri, and path "".
//
// An app's desktop entry says how it takes files in its Exec line (the
// Desktop Entry spec's field codes): %f one file, %F several, %u one file
// or link, %U several. %f / %u: the app is started once per file; %F / %U:
// once, with all of them. %f / %F only take files on this computer. The
// other codes (%i %c %k, the old %d %n …) are dropped, as when the app is
// started without files. The line is read the way Quickshell reads it for
// DesktopEntry.command (the same quoting and escapes), so with no files
// it gives the very same command.

// At most this many starts of an app at once (%f / %u: one per file).
const maxLaunches = 20;

function files(urls) {
    const out = [];
    for (const u of urls ?? []) {
        const s = String(u ?? "").trim();
        const m = s.match(/^file:\/\/([^/]*)(\/.*)$/i);
        if (m) {
            if (m[1] !== "" && m[1].toLowerCase() !== "localhost")
                continue;           // a file on another computer: not ours to open
            let path = m[2];
            try {
                path = decodeURIComponent(path);
            } catch (e) {}
            out.push({ path: path, uri: uriOf(path) });
        } else if (/^[a-z][a-z0-9+.-]*:/i.test(s)) {
            out.push({ path: "", uri: s });
        }
    }
    return out;
}

// A file:// uri for a path, every byte that needs it %-escaped.
function uriOf(path) {
    return "file://" + path.split("/").map(encodeURIComponent).join("/");
}

// Exec → arguments, each a list of parts: text, or { code: "f" } for a
// field code. Quickshell's DesktopEntry::parseExecString, with the codes
// kept instead of dropped.
function split(exec) {
    const args = [];
    let parts = [];
    let text = "";
    let quoted = false;
    let escape = 0;
    let percent = false;
    const push = () => {
        if (text !== "")
            parts.push(text);
        text = "";
        if (parts.length > 0)
            args.push(parts);
        parts = [];
    };
    for (const c of String(exec ?? "")) {
        if (escape === 0 && c === "\\") {
            escape = 1;
        } else if (quoted) {
            // Inside quotes the spec escapes twice ("\\\\" is one backslash).
            if (c === "\\") {
                escape++;
                if (escape === 4) {
                    text += "\\";
                    escape = 0;
                }
            } else if (escape !== 0) {
                text += c;
                escape = 0;
            } else if (c === "\"" || c === "'") {
                quoted = false;
            } else {
                text += c;
            }
        } else if (escape !== 0) {
            text += c;
            escape = 0;
        } else if (percent) {
            if (c === "%") {
                text += "%";
            } else {
                if (text !== "")
                    parts.push(text);
                text = "";
                parts.push({ code: c });
            }
            percent = false;
        } else if (c === "%") {
            percent = true;
        } else if (c === "\"" || c === "'") {
            quoted = true;
        } else if (c === " ") {
            push();
        } else {
            text += c;
        }
    }
    push();
    return args;
}

// How the app takes files: "f", "F", "u", "U", or "" (it doesn't). The first
// such code in the line counts.
function fileCode(exec) {
    for (const arg of split(exec))
        for (const p of arg)
            if (typeof p === "object" && "fFuU".includes(p.code))
                return p.code;
    return "";
}

// The commands (argument lists) that open these files with the app: none
// if it can't take any of them.
function commands(exec, list) {
    const code = fileCode(exec);
    if (code === "")
        return [];
    const local = code === "f" || code === "F";
    const usable = (list ?? []).filter(f => local ? f.path !== "" : f.uri !== "");
    if (usable.length === 0)
        return [];
    const values = usable.map(f => local ? f.path : f.uri);
    const args = split(exec);
    // %F / %U standing alone take them all at once; inside other text (or
    // %f / %u) one start per file.
    const together = (code === "F" || code === "U")
        && args.some(a => a.length === 1 && typeof a[0] === "object" && a[0].code === code);
    const fill = vals => {
        const cmd = [];
        for (const arg of args) {
            if (together && arg.length === 1 && typeof arg[0] === "object" && arg[0].code === code) {
                for (const v of vals)
                    cmd.push(v);
                continue;
            }
            let s = "";
            for (const p of arg)
                s += typeof p === "string" ? p : "fFuU".includes(p.code) ? vals[0] : "";
            if (s !== "")
                cmd.push(s);
        }
        return cmd;
    };
    if (together)
        return [fill(values)];
    return values.slice(0, maxLaunches).map(v => fill([v]));
}

// The command with no files (the field codes dropped): what Quickshell's
// DesktopEntry.command holds. For the tests.
function plain(exec) {
    const cmd = [];
    for (const arg of split(exec)) {
        const s = arg.filter(p => typeof p === "string").join("");
        if (s !== "")
            cmd.push(s);
    }
    return cmd;
}

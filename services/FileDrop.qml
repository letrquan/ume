pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import "openwith.js" as OpenWith

// Files dragged over the bar (Style.islandDrop). While a drag is on the bar
// (bar/Bar.qml) or on the card, the middle island grows a small card
// (bar/DropWindow.qml, a MorphCard) with a place to drop for each thing
// that can take them:
//  - "Send to <phone>": KDE Connect (services/Phone.qml), only while a
//    phone is connected. Files, and web links too.
//  - "Copy to <drive>": each USB drive or SD card that's mounted
//    (services/Drives.qml), into the top of it, with `cp -rn` (files there
//    with the same name are left as they were; folders come with what's in
//    them). A notification says how it went.
//  - "Add to Shelf" (Style.islandShelf): like Dropover or Yoink on a Mac.
//    The shelf under the island (bar/ShelfWindow.qml) holds the files
//    (where they are: nothing is copied) until you drag them out into an
//    app, ✕ one, or Clear (Esc) them all. Kept in memory only.
// The card goes when the drag leaves the bar and the card, or ends. It
// doesn't come while something else has grown out of the island (a
// notification, the launcher…).
//
// Tests: MINE_DROP_DRYRUN=1 (the copies and their notifications are
// printed, not run; a copy counts as done), MINE_DROP_CP (instead of cp),
// MINE_DROP_FILE (instead of `file`, which tells the shelf what a file is).
// `qs ipc call filedrop …` (shell.qml) holds the card open and drops
// without a drag.
Singleton {
    id: root

    readonly property bool dryRun: Quickshell.env("MINE_DROP_DRYRUN") === "1"
    readonly property string cpCommand: Quickshell.env("MINE_DROP_CP") || "cp"
    readonly property string fileCommand: Quickshell.env("MINE_DROP_FILE") || "file"

    // ---- The drag ----------------------------------------------------------------------
    // Where it is: on a screen's bar, on the card. Crossing from one to the
    // other leaves one window a moment before the other hears of it: the
    // card waits that long before it goes.
    property string screenName: ""
    property bool overBar: false
    property bool overCard: false
    // Hold the card open without a drag (IPC, previews).
    property bool held: false
    readonly property bool dragHere: overBar || overCard || leaving.running

    function barDrag(screen, on) {
        if (dryRun)
            console.log("filedrop (dry run): files", on ? "over" : "off", "the bar on", screen);
        if (on) {
            screenName = screen;
            overBar = true;
            leaving.stop();
            // The phone isn't polled while nothing shows it: ask now.
            Phone.refresh();
        } else if (screen === screenName && overBar) {
            // The grace first, so the card doesn't go (and come back) between.
            if (!overCard)
                leaving.restart();
            overBar = false;
        }
    }
    function cardDrag(on) {
        if (dryRun && on !== overCard)
            console.log("filedrop (dry run): files", on ? "over" : "off", "the card");
        if (on) {
            overCard = true;
            leaving.stop();
        } else if (overCard) {
            if (!overBar)
                leaving.restart();
            overCard = false;
        }
    }
    // Dropped (here or on a place): no grace, it's over.
    function ended() {
        overBar = false;
        overCard = false;
        leaving.stop();
    }

    Timer {
        id: leaving
        interval: 250
    }

    // ---- Where it can go -----------------------------------------------------------------
    // [{ kind: "phone" | "drive" | "shelf", key, verb, name, icon, mount }]
    readonly property var targets: {
        const out = [];
        if (Phone.connected)
            out.push({ kind: "phone", key: "phone", verb: "Send to", name: Phone.device.name || "phone",
                       icon: Phone.glyphFor(Phone.device), mount: "" });
        for (const d of Drives.drives) {
            const mount = rootOf(d);
            if (mount !== "" && d.busy !== "ejecting")
                out.push({ kind: "drive", key: d.key, verb: "Copy to", name: d.title, icon: d.card ? "sd_card" : "usb", mount: mount });
        }
        if (Style.islandShelf)
            out.push({ kind: "shelf", key: "shelf", verb: "Add to", name: "Shelf", icon: "inventory_2", mount: "" });
        return out;
    }
    // Where a drive's files go: its biggest mounted partition.
    function rootOf(d) {
        const mounted = (d?.parts ?? []).filter(p => p.mount !== "").sort((a, b) => b.size - a.size);
        return mounted[0]?.mount ?? "";
    }

    // ---- The card ----------------------------------------------------------------------------
    // Comes only if nothing else stands in for the middle island right then;
    // once out it stays while the drag is about.
    property bool cardOpen: false
    // The card's window: made when the card opens, gone once it's back in
    // the island (settled()).
    property bool mapped: false
    readonly property bool wanted: Style.islandDrop && (dragHere || held) && targets.length > 0
    readonly property bool islandBusy: (IslandState.takenOver && !IslandState.dropCovering)
        || (IslandState.sysmonCovering && IslandState.sysmonIsland === "center")

    function update() {
        if (wanted && !cardOpen && !islandBusy)
            cardOpen = true;
        else if (!wanted)
            cardOpen = false;
    }
    onWantedChanged: update()
    onIslandBusyChanged: update()
    onCardOpenChanged: {
        if (dryRun)
            console.log("filedrop (dry run): card", cardOpen ? "opens" : "closes");
        if (cardOpen)
            mapped = true;
        phoneWatch(cardOpen);
    }
    function settled() {
        if (!cardOpen) {
            mapped = false;
            sendNotes();
        }
    }

    // While the card is out, the phone is kept up to date (it may connect).
    property bool watchingPhone: false
    function phoneWatch(on) {
        if (on !== watchingPhone) {
            watchingPhone = on;
            Phone.use(on);
        }
    }

    // ---- Dropping ---------------------------------------------------------------------------
    // urls: drop.urls (as text). True if something was done with them.
    function dropOn(target, urls) {
        ended();
        const list = OpenWith.files(urls);
        if (!target || list.length === 0)
            return false;
        if (target.kind === "phone")
            return sendToPhone(list);
        if (target.kind === "drive")
            return copyTo(target, list);
        if (target.kind === "shelf")
            return addToShelf(urls);
        return false;
    }
    function dropOnKey(key, urls) {
        return dropOn(targets.find(t => t.key === key || t.kind === key) ?? null, urls);
    }

    function sendToPhone(list) {
        // Files by their path, links as they are (KDE Connect opens them on the phone).
        const items = list.filter(f => f.path !== "" || /^https?:/i.test(f.uri)).map(f => f.path || f.uri);
        if (items.length === 0 || !Phone.connected)
            return false;
        Phone.share(items);
        return true;
    }

    // ---- Copying to a drive ---------------------------------------------------------------
    function copyTo(target, list) {
        const paths = list.filter(f => f.path !== "").map(f => f.path);
        if (paths.length === 0) {
            tell("Nothing to copy to " + target.name, "Only files on this computer can be copied to a drive.");
            return false;
        }
        const dest = target.mount.endsWith("/") ? target.mount : target.mount + "/";
        // -r: a folder comes with what's in it; -n: never over a file already
        // there; -v: says what it copied (so the skipped ones can be counted).
        const cmd = [cpCommand, "-rnv", "--"].concat(paths, [dest]);
        if (dryRun) {
            console.log("filedrop (dry run):", JSON.stringify(cmd));
            Qt.callLater(() => copied(target, paths, 0, paths.map(p => "'" + p + "' -> '" + dest + "'").join("\n"), ""));
            return true;
        }
        console.log("filedrop: copying", paths.length, "to", dest);
        const job = copyJob.createObject(root, { target: target, paths: paths });
        job.exec(cmd);
        return true;
    }

    // How it went. cp -v prints "'SRC' -> 'DEST'" for each thing copied
    // (also what's inside a folder), quoted like a shell would ("it'\''s");
    // a top one missing was already there.
    function copied(target, paths, code, out, err) {
        let done = 0;
        for (const p of paths) {
            // A name with control characters isn't checked: it counts as copied.
            if (/[\u0000-\u001f\u007f]/.test(p) || out.includes("'" + p.replace(/'/g, "'\\''") + "' -> "))
                done++;
        }
        const n = paths.length;
        const what = k => k === 1 ? "1 file" : k + " files";
        if (code !== 0) {
            const lines = String(err).split("\n").map(l => l.replace(/^cp: /, "").trim()).filter(l => l !== "");
            tell("Couldn't copy to " + target.name, (lines[0] ?? "cp failed (" + code + ")")
                + (done > 0 ? " (" + what(done) + " copied)" : ""));
        } else if (done === n) {
            tell("Copied " + what(n) + " to " + target.name, names(paths));
        } else if (done === 0) {
            tell("Nothing copied to " + target.name, (n === 1 ? "It's" : "They're") + " already there (left as " + (n === 1 ? "it was" : "they were") + ").");
        } else {
            tell("Copied " + done + " of " + what(n) + " to " + target.name,
                 (n - done === 1 ? "1 was" : (n - done) + " were") + " already there (left as it was).");
        }
    }

    function names(paths) {
        const base = paths.map(p => p.replace(/\/+$/, "").split("/").pop());
        return base.slice(0, 3).join(", ") + (base.length > 3 ? " and " + (base.length - 3) + " more" : "");
    }

    Component {
        id: copyJob

        Process {
            id: job
            // Names printed as they are (UTF-8), messages in English.
            environment: ({ LC_ALL: "C.UTF-8" })
            property var target
            property var paths: []
            property int code: -1
            property int parts: 0
            function part() {
                if (++parts === 3) {
                    root.copied(target, paths, code, outText.text, errText.text);
                    destroy();
                }
            }
            stdout: StdioCollector {
                id: outText
                onStreamFinished: job.part()
            }
            stderr: StdioCollector {
                id: errText
                onStreamFinished: job.part()
            }
            onExited: c => {
                code = c;
                part();
            }
        }
    }

    // File names are the files' own words: text, not markup.
    function markupSafe(text) {
        return String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }
    // The notification grows out of the middle island too: it waits until
    // the card is back in it (or a moment at most).
    property var notes: []
    function tell(summary, body) {
        notes = notes.concat([["notify-send", "-a", "Drives", "-i", "drive-removable-media", "--", summary, markupSafe(body)]]);
        if (mapped)
            notesLater.restart();
        else
            sendNotes();
    }
    function sendNotes() {
        notesLater.stop();
        const list = notes;
        notes = [];
        for (const cmd of list) {
            if (dryRun)
                console.log("filedrop (dry run):", JSON.stringify(cmd));
            else
                Quickshell.execDetached(cmd);
        }
    }
    Timer {
        id: notesLater
        interval: 1500
        onTriggered: root.sendNotes()
    }

    // ---- The shelf -----------------------------------------------------------------------------
    // [{ path, uri, name, kind ("image", "folder", "file"), icon }], the
    // newest last. Files on this computer only.
    property var shelf: []
    property string shelfScreen: ""
    // The shelf's window: made with the first file, gone once it has faded
    // out after the last (shelfSettled()).
    property bool shelfMapped: false
    // A file is being dragged out of the shelf (it doesn't take its own).
    property bool shelfDragging: false
    function shelfDrag(on, action) {
        shelfDragging = on;
        if (dryRun)
            console.log("filedrop (dry run): shelf drag", on ? "starts" : "ends (" + action + ")");
    }
    onShelfChanged: if (shelf.length > 0) shelfMapped = true

    function addToShelf(urls) {
        const have = shelf.map(f => f.path);
        const fresh = OpenWith.files(urls).filter(f => f.path !== "" && !have.includes(f.path));
        const unique = fresh.filter((f, i) => fresh.findIndex(g => g.path === f.path) === i);
        if (unique.length === 0)
            return shelf.length > 0;
        if (shelf.length === 0)
            shelfScreen = screenName !== "" ? screenName : (Quickshell.screens[0]?.name ?? "");
        shelf = shelf.concat(unique.map(f => ({
            path: f.path,
            uri: f.uri,
            name: f.path.replace(/\/+$/, "").split("/").pop() || f.path,
            kind: imageExt.test(f.path) ? "image" : "file",
            icon: iconByName(f.path)
        })));
        whatAre(unique.map(f => f.path));
        return true;
    }
    function removeFromShelf(path) {
        shelf = shelf.filter(f => f.path !== path);
    }
    function clearShelf() {
        shelf = [];
    }
    function shelfSettled() {
        if (shelf.length === 0)
            shelfMapped = false;
    }
    // For dragging out: a text/uri-list.
    function uriList(items) {
        return items.map(f => f.uri).join("\r\n") + "\r\n";
    }

    // Pictures Qt can show get a thumbnail; the rest an icon for its type.
    readonly property var imageExt: /\.(png|jpe?g|gif|webp|bmp|svg|avif|heic|tiff?|ico)$/i
    function iconByName(path) {
        const ext = (path.match(/\.([^./]+)$/)?.[1] ?? "").toLowerCase();
        const byExt = {
            pdf: "application-pdf", txt: "text-x-generic", md: "text-x-generic", zip: "package-x-generic",
            tar: "package-x-generic", gz: "package-x-generic", xz: "package-x-generic", zst: "package-x-generic",
            "7z": "package-x-generic", rar: "package-x-generic", mp3: "audio-x-generic", flac: "audio-x-generic",
            ogg: "audio-x-generic", wav: "audio-x-generic", m4a: "audio-x-generic", opus: "audio-x-generic",
            mp4: "video-x-generic", mkv: "video-x-generic", webm: "video-x-generic", mov: "video-x-generic",
            avi: "video-x-generic", doc: "x-office-document", docx: "x-office-document", odt: "x-office-document",
            xls: "x-office-spreadsheet", xlsx: "x-office-spreadsheet", ods: "x-office-spreadsheet", csv: "x-office-spreadsheet",
            ppt: "x-office-presentation", pptx: "x-office-presentation", odp: "x-office-presentation"
        };
        return byExt[ext] ?? (imageExt.test(path) ? "image-x-generic" : "text-x-generic");
    }

    // `file` knows better (folders, files with no extension): one run per
    // drop, read-only; its answer replaces the guess. One it can't open
    // (gone already) comes off the shelf.
    property var asking: []
    function whatAre(paths) {
        asking = asking.concat(paths);
        if (!typer.running)
            nextType();
    }
    function nextType() {
        if (asking.length === 0)
            return;
        typer.paths = asking;
        asking = [];
        typer.command = [fileCommand, "-b", "--mime-type", "--"].concat(typer.paths);
        typer.running = true;
    }
    function iconForMime(mime) {
        if (mime === "inode/directory")
            return "folder";
        const top = mime.split("/")[0];
        const generic = { image: "image-x-generic", audio: "audio-x-generic", video: "video-x-generic",
                          text: "text-x-generic", font: "font-x-generic" }[top] ?? "application-x-generic";
        return Quickshell.iconPath(mime.replace("/", "-"), true) !== "" ? mime.replace("/", "-") : generic;
    }
    Process {
        id: typer
        property var paths: []
        stdout: StdioCollector {
            onStreamFinished: {
                const mimes = text.split("\n");
                const byPath = {};
                typer.paths.forEach((p, i) => byPath[p] = (mimes[i] ?? "").trim());
                root.shelf = root.shelf.filter(f => !/^cannot open/.test(byPath[f.path] ?? "")).map(f => {
                    const m = byPath[f.path];
                    if (!m || !/^[a-z-]+\/[a-z0-9.+-]+$/i.test(m))
                        return f;
                    return Object.assign({}, f, {
                        kind: m === "inode/directory" ? "folder" : f.kind === "image" && m.startsWith("image/") ? "image" : "file",
                        icon: root.iconForMime(m)
                    });
                });
            }
        }
        onExited: root.nextType()
    }

    // ---- For IPC and tests ------------------------------------------------------------------------
    function status() {
        return JSON.stringify({
            cardOpen: cardOpen, mapped: mapped, overBar: overBar, overCard: overCard, screen: screenName,
            targets: targets.map(t => t.kind + ":" + t.name + (t.mount !== "" ? "@" + t.mount : "")),
            shelf: shelf.map(f => f.name + " [" + f.kind + ", " + f.icon + "]")
        });
    }
}

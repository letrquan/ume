pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Where the wallpaper rests on each screen with workspace depth
// (Style.workspaceDepth, wallpaper/WallpaperWindow.qml), for the lock
// screen: another process that draws the same picture, centred. Reading
// this once as it comes up, it can put the picture in the very same place,
// so locking and unlocking don't shift it sideways.
//
// $XDG_RUNTIME_DIR/mine-wallpaper-pan.json, written whole and atomically (a
// new file renamed over the old one) 50 ms after a workspace switch starts,
// with the place it's sliding to (the slide is over long before you
// unlock), and when the picture or the screen size changes:
//   { "version": 1, "depth": true, "screens": { "<screen name>": {
//       "pan": -1..1, "travel": 0.1, "picture": "<path>", "width": W, "height": H,
//       "pictureWidth": pw, "pictureHeight": ph,
//       "room": r, "x": x, "plateWidth": w } } }
// (width/height: the screen in logical px; pictureWidth/Height: the decoded
// picture, only its shape matters; room, x and plateWidth: what came out.)
// The lock (common/depth.js): only if "depth" is true, the screen has an
// entry, its "picture" is the lock's own (Colors.wallpaper) and its
// width/height are the lock window's, room = Depth.room(width, height,
// its Image's implicitWidth, implicitHeight, travel) and
// Depth.plate(width, room, pan) gives its Image's x and width (y 0, height
// the window's, PreserveAspectCrop as now). No file, a bad one or any
// mismatch: centred, as before.
//
// With the knob off (WallpaperWindow calls off()) nothing is written,
// except "depth": false over a file that says on (left from when it was
// on: turned off, or found at start).
// MINE_WALLPAPER_PAN (tests): another file.
Singleton {
    id: root

    readonly property string path: Quickshell.env("MINE_WALLPAPER_PAN")
        || ((Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/mine-wallpaper-pan.json")
    // { "<screen>": entry }
    property var screens: ({})
    // What the file says as far as we know: "on", "off", "none" (no file)
    // or "" (not read yet).
    property string onDisk: ""
    property bool wantOff: false

    function note(name, entry) {
        const m = Object.assign({}, screens);
        if (entry)
            m[name] = entry;
        else
            delete m[name];
        screens = m;
        if (!wantOff)
            save.restart();
    }
    // Depth is off (each screen says so; the first one does it).
    function off() {
        wantOff = true;
        screens = {};
        save.stop();
        if (onDisk === "on")
            markOff();
    }
    function on() {
        wantOff = false;
    }

    function markOff() {
        onDisk = "off";
        file.setText(JSON.stringify({ version: 1, depth: false, screens: {} }) + "\n");
    }

    // (A burst of switches: one write.)
    Timer {
        id: save
        interval: 50
        onTriggered: {
            root.onDisk = "on";
            file.setText(JSON.stringify({ version: 1, depth: true, screens: root.screens }) + "\n");
        }
    }

    FileView {
        id: file
        path: root.path
        atomicWrites: true
        printErrors: false
        onLoaded: {
            let on = false;
            try {
                on = JSON.parse(text() || "{}").depth === true;
            } catch (e) {}
            root.onDisk = on ? "on" : "off";
            if (on && root.wantOff)
                root.markOff();
        }
        onLoadFailed: if (root.onDisk === "") root.onDisk = "none"
    }
}

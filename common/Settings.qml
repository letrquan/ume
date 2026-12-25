pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// What you changed in the Settings window: only those knobs, kept in
// ~/.local/state/mine-shell/settings.json (MINE_SETTINGS for tests), e.g.
//   { "islandOpacity": 0.7, "dockIconSize": 44 }
// Style.qml reads every knob as `Settings.values.<name> ?? <default>`, so the
// defaults stay in Style.qml, a change applies at once (no reload), and
// "reset" just removes the key. Editing the file by hand works too.
//
// The dots look (skin "dots", Settings → Appearance → Look) is a set of
// knobs laid over yours while it's on: `values` is what the shell uses,
// `stored` what the file holds. The look is never written there, so turning
// it off gives you back exactly what you had.
Singleton {
    id: root

    readonly property string path: Quickshell.env("MINE_SETTINGS")
        || (Quickshell.env("HOME") + "/.local/state/mine-shell/settings.json")
    readonly property string stateDir: path.substring(0, path.lastIndexOf("/"))
    property var stored: ({})
    // MINE_SKIN=off: always the glass (tests; the lock and the login screen
    // follow the look like everything else).
    readonly property bool plain: Quickshell.env("MINE_SKIN") === "off"
    readonly property bool dots: stored.skin === "dots" && !plain
    readonly property var values: dots ? Object.assign({}, stored, dotsLook)
        : stored.skin === "dots" ? Object.assign({}, stored, { unlockMorph: false }) : stored

    // One near-black opaque material (nothing behind it to blur or blend),
    // a full-width bar, no wallpaper to follow or take colors from.
    readonly property var dotsLook: ({
        surfaceStyle: "solid", solidOpacity: 1, glassStyle: "flat", islandSheen: 0,
        barStyle: "plain", barHeight: 34, barPad: 3, barCenterIsland: true, barIslandDark: true, barIslandCards: true, barGroups: false,
        barIslandColor: "#0e0e0e", barIslandEdge: "#000e0e0e", barIslandOpacity: 1, barIslandCardOpacity: 1,
        cornersEnabled: false, clockAccent: false, workspaceStyle: "dots", shapeStyle: "simple", tileStyle: "calm",
        launcherStyle: "calm", panelStyle: "calm", ccLayout: "modules", ccWidth: 400, ccPadding: 16, ccRadius: 30, dockDark: true,
        artColors: false, nowPlayingTint: 0, desktopMusicTint: 0, workspaceDepth: false, unlockMorph: false,
        visualizerBars: 5, clockSize: 17, settingsSectionColors: false, settingsOpacity: 1,
        dockIconSize: 30, dockMagnify: 1.25, dockRadius: 28, dockSpacing: 26, dockPaddingMain: 22, dockPaddingCross: 12, dockMarginEdge: 0, appIconStyle: "tile", appIconInner: 0.6
    })

    // Knobs of the glass that show nothing in the dots look.
    readonly property var glassOnly: ["font", "islandOpacity", "islandBorderWidth", "islandBorder", "glassRim", "glassRimBack",
        "glassGlow", "glassShade", "glassLightAngle", "launcherOpacity", "ccOpacity", "notifOpacity", "calendarOpacity",
        "switcherOpacity", "sessionOpacity", "polkitOpacity", "tooltipOpacity"]
    // The look decides this one: its row in Settings rests meanwhile.
    function fixed(name) {
        return dots && (dotsLook[name] !== undefined || glassOnly.includes(name));
    }

    function set(name, value) {
        if (stored[name] === value)
            return;
        const next = Object.assign({}, stored);
        next[name] = value;
        stored = next;
        saveTimer.restart();
    }

    function reset(name) {
        if (stored[name] === undefined)
            return;
        const next = Object.assign({}, stored);
        delete next[name];
        stored = next;
        saveTimer.restart();
    }

    function resetAll() {
        stored = {};
        saveTimer.restart();
    }

    function changed(name) {
        return stored[name] !== undefined;
    }

    function read(text) {
        let parsed = {};
        try {
            parsed = text.trim() === "" ? {} : JSON.parse(text);
        } catch (e) {
            console.warn("settings: can't read", path, "- keeping the current values");
            return;
        }
        // Only take it when it really differs (our own saves come back here).
        if (JSON.stringify(parsed) !== JSON.stringify(stored))
            stored = parsed;
    }

    // Writes shortly after the last change (a slider sends many).
    Timer {
        id: saveTimer
        interval: 300
        onTriggered: file.setText(JSON.stringify(root.stored, null, 1) + "\n")
    }

    // Read at once (before anything is drawn, so nothing jumps at start),
    // and again whenever the file changes.
    FileView {
        id: file
        path: root.path
        blockLoading: true
        watchChanges: true
        atomicWrites: true
        printErrors: false

        onLoaded: root.read(text())
        onFileChanged: reload()
    }

    Component.onCompleted: {
        // Right away, so the first frame already uses your values.
        read(file.text());
        const dir = path.substring(0, path.lastIndexOf("/"));
        Quickshell.execDetached(["mkdir", "-p", dir]);
    }
}

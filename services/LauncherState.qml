pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common

// Whether the launcher is open. It never comes back open after a reload or
// restart, and its window only exists while open (plus the shrink-back).
// `grid`: it shows every app as a grid (launcher/AppGrid.qml) until you
// type; it opens that way from `mine launcher grid`, and in tablet mode
// with Style.launcherGridInTablet. `mine pick` (services/LauncherPick.qml)
// opens it with a script's lines instead of the apps (showPick); closing
// it any way (Esc, a click outside, Super) answers that script "nothing".
Singleton {
    id: root

    property bool open: false
    property bool mapped: false
    property bool grid: false
    // The screen it's on (Monitors.panelScreen), from opening until it's gone.
    property string screen: ""
    // The app of the window that had the keyboard when it opened ("": none):
    // where a snippet is pasted (services/Snippets.qml).
    property string pasteInto: ""

    function toggle(want) {
        if (open)
            close();
        else
            show(undefined, want);
    }

    // `mine launcher grid`: open with the grid (again: close).
    function toggleGrid() {
        if (open && (grid || LauncherPick.shown !== null))
            close();
        else if (open)
            setGrid(true);
        else
            show(true);
    }

    function setGrid(on) {
        if (on)
            Apps.gridWanted = true;
        grid = on;
    }

    // `withGrid`: true / false, or left out: as the tablet knob says.
    function show(withGrid, want) {
        // A script's list (mine pick) gives way to the launcher's own.
        LauncherPick.release();
        reveal(withGrid ?? (Style.launcherGridInTablet && TabletMode.tablet), want);
    }

    // `mine pick`: LauncherPick has a list to show (never as the grid).
    function showPick() {
        reveal(false);
    }

    function reveal(withGrid, want) {
        // (Style.motionFromSource: an open card turns into this one, MorphSwap.)
        MorphSwap.begin();
        ClipboardState.close();         // they share the middle island
        CalendarState.close();
        NowPlayingState.close();
        unmap.stop();
        if (!open) {
            const t = ToplevelManager.activeToplevel;
            pasteInto = t && t.activated ? (t.appId ?? "") : "";
        }
        setGrid(withGrid);
        // open first: the window is created the moment `mapped` turns on,
        // and must see the panel open already.
        open = true;
        screen = Monitors.panelScreen(want, mapped ? screen : "");
        mapped = true;
        MorphSwap.end();
    }

    function close() {
        if (!open)
            return;
        open = false;
        // A script still waiting (mine pick) gets "nothing picked".
        LauncherPick.cancel();
        unmap.restart();
    }

    // Its window is gone: so is a script's list it showed.
    onMappedChanged: if (!mapped) LauncherPick.release()

    // The window goes once the launcher reports it's back in the island
    // (settled). This is only a safety net in case it never does.
    Timer {
        id: unmap
        interval: Motion.morphOut + 1500
        onTriggered: root.mapped = false
    }

    function settled() {
        if (open || !mapped)
            return;
        unmap.stop();
        // The window goes a moment later, not in the very frame the island
        // starts fading back in: letting go of a window stalls the shell
        // for ~50 ms, which made that fade stutter.
        release.restart();
    }

    Timer {
        id: release
        interval: Motion.contentIn + 80
        onTriggered: if (!root.open) root.mapped = false
    }
}

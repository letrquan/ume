import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services
import "../common/depth.js" as Depth

// The wallpaper on one screen: the background layer under everything.
// mango must not blur behind it (nothing is there): see
// `layer_rule=no_blur:1,layer_name:^mine-wallpaper$` in shell-noctalia.conf.
PanelWindow {
    id: root

    required property ShellScreen modelData

    screen: modelData
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    // Until the picture is there (a moment at login): the theme's dark
    // surface, the same as mango's root_color and the login screen's last
    // color, so the picture fades in out of it (common/Intro.qml).
    color: Colors.surface

    WlrLayershell.namespace: "mine-wallpaper"
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    WallpaperView {
        id: view
        anchors.fill: parent
        source: Wallpaper.current
        origin: Wallpaper.origin
        // Decode at the real pixel size of the screen, no bigger (the
        // window's own ratio, 1.25 here: Screen's is the whole-number
        // output scale, 2, which decoded 2.56× the pixels).
        decodeSize: Qt.size(Math.ceil(root.width * root.devicePixelRatio), Math.ceil(root.height * root.devicePixelRatio))
        depth: Style.workspaceDepth ? Style.workspaceDepthTravel : 0
        pan: depthPan.value
    }

    // ---- Workspace depth (Style.workspaceDepth) ----------------------------------------
    // The picture follows this screen's workspace (the bar's MangoMonitor,
    // services/Monitors.qml: no watcher of its own) on a spring, so a quick
    // second switch carries on from where it is. It goes there at once,
    // without a frame of motion: on the first word from mango (a shell
    // start or reload), while the overview is up (it covers the screen and
    // shows each workspace's picture where it rests), and while a
    // fullscreen window covers it. mango's own overview (every workspace at
    // once: activeTag 0) leaves it where it is.
    readonly property var mango: Monitors.byScreen[modelData.name] ?? null
    readonly property int tag: mango?.activeTag ?? 0
    readonly property bool covered: {
        const t = Style.workspaceDepth ? ToplevelManager.activeToplevel : null;
        // (It stays the last window while none is focused: an empty workspace.)
        if (!t || !t.activated || !t.fullscreen)
            return false;
        for (const s of t.screens)
            if (s === root.modelData)
                return true;
        return t.screens.length === 0;
    }

    function follow(animated) {
        if (!Style.workspaceDepth) {
            depthPan.set(0);
            WallpaperPan.off();
            return;
        }
        WallpaperPan.on();
        if (tag < 1)
            return;
        const where = Depth.pan(tag, Style.workspacesShown);
        if (animated && mango?.started && !OverviewState.mapped && !covered)
            depthPan.to(where);
        else
            depthPan.set(where);
        savePan();
    }
    // Where it rests (or is on its way to: the lock reads it once as it
    // comes up, long after the slide is over), for the lock screen
    // (services/WallpaperPan.qml).
    function savePan() {
        if (!Style.workspaceDepth || tag < 1)
            return;
        const p = depthPan.target;
        WallpaperPan.note(modelData.name, {
            pan: p,
            travel: Style.workspaceDepthTravel,
            picture: view.shown,
            width: root.width,
            height: root.height,
            pictureWidth: view.pictureSize.width,
            pictureHeight: view.pictureSize.height,
            room: view.room,
            x: -view.room + view.room * p,
            plateWidth: root.width + 2 * view.room
        });
    }
    // A new picture (another shape: another room) or a new screen size.
    Connections {
        target: view
        function onRoomChanged() { root.savePan(); }
        function onShownChanged() { root.savePan(); }
    }
    Component.onDestruction: WallpaperPan.note(modelData.name, null)
    onTagChanged: follow(true)
    onMangoChanged: follow(false)
    Connections {
        target: Style
        function onWorkspaceDepthChanged() { root.follow(false); }
        function onWorkspacesShownChanged() { root.follow(true); }
    }
    Component.onCompleted: follow(false)

    SpringValue {
        id: depthPan
        k: Motion.wsDepthK
        c: Motion.wsDepthC
        // A quarter of a pixel or so on a screen-wide picture.
        epsilon: 0.003
    }
}

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.corners
import qs.overview
import qs.services

// The dock window on one screen: a see-through strip along the bottom
// (tall enough for grown icons and the name label, or the window preview
// card over them). Windows stay above
// the dock bar (Style.dockReserve, "always" only); only the dock itself
// takes clicks. With Style.dockBehavior "autohide" / "smart" it slides
// away (DockReveal.qml) and a thin strip at the bottom edge under it
// brings it back; so do files dragged to that edge (Style.dockDrop), and it
// stays out while they're over it.
PanelWindow {
    id: root

    required property ShellScreen modelData

    screen: modelData
    // Out of the way while the on-screen keyboard is up (mango would stack
    // it above the keyboard, its bottom screen corners with it).
    visible: !OskState.open
    anchors {
        bottom: true
        left: true
        right: true
    }
    // Short permanent strip: tall enough for grown icons and the name label;
    // the window preview card lives in its own lazy PanelWindow below.
    implicitHeight: Style.dockMarginEdge + view.barHeight + view.rowHeight + 48
    exclusiveZone: !reveal.hides && Style.dockReserve ? Style.dockMarginEdge + view.barHeight : 0
    color: "transparent"

    // Badges (services/Badges.qml) listen to apps only while a dock is there.
    Component.onCompleted: Badges.docks++
    Component.onDestruction: Badges.docks--

    WlrLayershell.namespace: "mine-dock"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // The bar while it's out (or sliding), plus the edge strip when it hides.
    mask: Region {
        item: reveal.slide < 0.999 ? view.hitArea : null

        Region {
            item: reveal.hides ? edge : null
        }
        Region {
            item: hotCorner.active ? hotCorner : null
        }
    }

    DockReveal {
        id: reveal
        pointerHere: view.hovered || edgeHover.hovered || view.dragHere || edgeDrop.containsDrag
        busy: menu.visible
        windowsHere: {
            const m = root.mangoMonitor;
            return m ? (m.tags.find(t => t.index === m.activeTag)?.clients ?? 0) : 0;
        }
    }

    // How many windows the workspace has ("smart" only): the bar's
    // MangoMonitor of this screen, so there's no second `mmsg watch`.
    readonly property var mangoMonitor: reveal.behavior === "smart" ? (Monitors.byScreen[modelData.name] ?? null) : null

    // Touching the bottom edge under the dock brings it back; while it's
    // out, the strip also covers the gap under the bar, so the pointer
    // resting on the edge keeps it out.
    Item {
        id: edge
        width: view.hitArea.width + 40
        height: reveal.shown ? Math.max(Style.dockRevealZone, Style.dockMarginEdge) : Style.dockRevealZone
        x: Math.round((root.width - width) / 2)
        y: root.height - height

        HoverHandler {
            id: edgeHover
        }
        // A drag gives no hover: this brings the dock out for files (a drop
        // right here does nothing).
        DropArea {
            id: edgeDrop
            anchors.fill: parent
            enabled: Style.dockDrop
            keys: ["text/uri-list"]
            onEntered: drag => drag.accept(Qt.CopyAction)
            onDropped: drop => drop.accepted = false
        }
    }

    DockView {
        id: view
        anchors.fill: parent
        externalPreview: true
        slide: reveal.slide
        menuOpen: menu.visible
        // The unlock morph (Style.unlockMorph, services/UnlockMorph.qml):
        // after the lock's clock has landed in the bar, the dock rises from
        // the bottom (0 / 1 when there's none).
        morphY: UnlockMorph.dockShift
        morphOpacity: UnlockMorph.dockOpacity
        onMenuRequested: slot => {
            // This icon's menu is open (or the press just closed it): only
            // close it. Any other shell menu closes first (services/MenuState).
            const key = slot.item?.key ?? slot.item;
            if ((MenuState.owner === root && MenuState.key === key) || MenuState.justClosed(root, key)) {
                root.closeMenu();
                return;
            }
            MenuState.take(root, key);
            menuView.item = slot.item;
            const r = root.itemRect(slot);
            // Size the window before it is shown, never while open: the
            // compositor centers it over the icon and slides it back onto
            // the screen near the edges; the card follows the icon inside.
            const center = r.x + r.width / 2;
            const left = Math.max(0, Math.min(center - menu.frameWidth / 2, root.width - menu.frameWidth));
            menu.cardCenter = center - left;
            // Just above the icon's top.
            menu.anchor.rect.y = r.y + r.height - slot.size - 10;
            menu.frameHeight = Math.min(640, (root.screen?.height ?? 900) - root.height + menu.anchor.rect.y - 16);
            menu.anchor.rect.x = r.x;
            menu.anchor.rect.width = r.width;
            menu.anchor.rect.height = 1;
            menu.visible = true;
        }
    }

    // ---- Lazy window preview card ---------------------------------------------------------
    // Hosted in its own PanelWindow only while hovering a running app (and
    // briefly after fade-out), cutting the permanent dock surface height by ~2.5x.
    property bool previewMapped: false
    Connections {
        target: view
        function onPreviewingChanged() {
            if (view.previewing) {
                previewUnload.stop();
                root.previewMapped = true;
            } else if (root.previewMapped) {
                previewUnload.restart();
            }
        }
    }
    Timer {
        id: previewUnload
        interval: Motion.fast + 350
        onTriggered: if (!view.previewing) root.previewMapped = false
    }
    LazyLoader {
        id: previewLoader
        active: Style.dockPreviews && root.previewMapped && !OskState.open

        PanelWindow {
            id: previewWin

            screen: root.modelData
            anchors {
                bottom: true
                left: true
                right: true
            }
            implicitHeight: Math.round(Style.dockMarginEdge + view.barHeight + view.rowHeight + Style.dockPreviewSize + 80)
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            WlrLayershell.namespace: "mine-dock"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {
                item: previewCard.visible ? previewCard : null
            }

            DockPreview {
                id: previewCard
                animateIn: true
                item: view.previewSlot?.item ?? null
                capture: view.previewCapture
                x: Math.round(Math.max(8, Math.min(previewWin.width - width - 8, view.previewAnchorX - width / 2)))
                y: Math.round(previewWin.height - view.previewAnchorBottom - height - 12)

                Behavior on x {
                    enabled: previewCard.visible && previewCard.entered
                    NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultSpatial }
                }

                onHoveredChanged: view.externalPreviewHovered = hovered
                Component.onDestruction: view.externalPreviewHovered = false
                onPicked: view.dismissPreview()
            }
        }
    }

    // The screen's two bottom rounded corners live here (no windows of their
    // own); outside the mask, so they never take a click. Loaded only while
    // enabled so Canvas 2D contexts aren't allocated in the dots look.
    Loader {
        x: root.width - Style.cornerRadius
        y: root.height - Style.cornerRadius
        active: Style.cornersEnabled
        sourceComponent: CornerShape { turn: 180 }
    }
    Loader {
        y: root.height - Style.cornerRadius
        active: Style.cornersEnabled
        sourceComponent: CornerShape { turn: 270 }
    }

    // The overview's hot corner, when it's a bottom one (the dock's window
    // spans the screen's bottom edge, sliding or not).
    HotCorner {
        id: hotCorner
        edge: "bottom"
    }

    function closeMenu() {
        menu.visible = false;
        MenuState.release(root);
    }

    // A press on the dock closes an open tray or dock menu (the compositor
    // lets clicks on the shell's own windows through the menu's grab).
    MenuCloser {}

    // Right-click menu: closes on a click anywhere else. The window keeps
    // one size while open and the card sits at its bottom: an open popup
    // that resizes (an app's window opening or closing changes the rows) can
    // be left undrawn, because Qt and Quickshell both ask the compositor to
    // move it and only the last ask is answered (bar/TrayMenu.qml). The
    // empty part lets clicks through (mask).
    PopupWindow {
        id: menu

        readonly property int frameWidth: 420
        property int frameHeight: 640
        // Where the card's middle goes, in window coordinates (set on open).
        property real cardCenter: frameWidth / 2

        anchor.window: root
        anchor.edges: Edges.Top
        anchor.gravity: Edges.Top
        grabFocus: true
        implicitWidth: frameWidth
        implicitHeight: frameHeight
        color: "transparent"
        mask: Region { item: menuView }
        onVisibleChanged: if (!visible) MenuState.release(root)

        DockMenuView {
            id: menuView
            width: Math.min(menu.frameWidth, implicitWidth)
            height: Math.min(menu.frameHeight, implicitHeight)
            x: Math.max(0, Math.min(menu.frameWidth - width, menu.cardCenter - width / 2))
            y: menu.frameHeight - height
            clip: true
            onDone: root.closeMenu()
        }
    }
}

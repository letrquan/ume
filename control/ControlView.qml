import QtQuick
import qs.common
import qs.services

// The control center. It grows down out of the right island (MorphCard:
// it starts with the island's exact size and glass, its right edge stays
// put), shows the main page or a detail page (Wi-Fi, Bluetooth, Sound, Phone, Tailscale, Hotspot), and
// shrinks back into the island when closed. Pages slide sideways while the
// card glides to the new page's height (Style.motionFromSource: the tile
// that opens a page grows into it, and back into the tile).
Item {
    id: root

    // Width of the right island right now: where we start and end.
    property real startWidth: 300
    property bool open: false

    // While true the bar hides the real right island.
    // (The dots look: the panel hangs under the bar and covers none of it.)
    readonly property bool covering: morph.covering && !Style.dots
    // Fully back in the island: the window can go.
    readonly property bool settled: morph.settled
    // Closed while still growing: the window keeps the keyboard until it
    // turns; opened again while shrinking: takes it once it turns (MorphCard).
    readonly property bool keepKeys: morph.keepKeys
    readonly property bool deferKeys: morph.deferKeys
    readonly property alias cardItem: morph.card
    readonly property string page: ControlState.page

    signal closeRequested()

    // The keys (Style.ccKeyboard): every key comes here, from the ring's
    // holder or from a text field that didn't want it (control/KeyNav.qml).
    Keys.enabled: Style.ccKeyboard
    Keys.onPressed: event => event.accepted = nav.key(event)
    function takeKeys() {
        nav.forceActiveFocus();
    }

    // The detail page keeps showing while it slides away.
    property string detail: "wifi"
    onPageChanged: {
        if (page !== "main")
            detail = page;
        pageMoved(shownPage, page);
        shownPage = page;
    }

    // ---- A page out of its tile (Style.motionFromSource) ---------------------------
    // What opened a page (a tile, a row, the sound's arrow) grows into it:
    // a box from its rect to the whole card, the page fading in inside it
    // on the way; back, the box shrinks into it again while the main page
    // comes back. p (a spring): 0 = the main page, 1 = the page. Nothing to
    // grow from (a key bind opening a page): the pages fade. The setting
    // off: they slide, as they always did.
    property string shownPage: "main"
    property bool growing: false
    property Item source: null
    property rect sourceRect: Qt.rect(0, 0, 0, 0)     // in the card
    property real sourceRadius: 0
    readonly property real p: pageSpring.value
    // The last press on the panel (to tell what opened a page) and when.
    property point pressAt: Qt.point(-1, -1)
    property double pressTime: 0

    SpringValue {
        id: pageSpring
        k: Motion.springPageK
        c: Motion.springPageC
        // Back into the tile it lands there, never past it.
        overshoot: target > 0.5
        onArrived: if (target === 0) {
            root.growing = false;
            root.source = null;
        }
    }
    Component.onCompleted: {
        shownPage = page;
        pageSpring.set(page === "main" ? 0 : 1);
    }

    function pageMoved(was, now) {
        if (!Style.motionFromSource || !morph.revealed) {
            growing = false;
            source = null;
            pageSpring.set(now === "main" ? 0 : 1);
            return;
        }
        if (was === "main" && now !== "main") {
            const box = sourceOf();
            if (!box) {
                growing = false;
                pageSpring.set(1);
                return;
            }
            source = box;
            sourceRect = rectInCard(box);
            sourceRadius = nav.radiusOf(box, box);
            growing = true;
            pageSpring.to(1);
        } else if (now === "main") {
            if (!growing) {
                pageSpring.set(0);
                return;
            }
            // Into the tile where it is now (the main page may have scrolled).
            if (source) {
                const r = rectInCard(source);
                if (r.width > 0 && r.height > 0)
                    sourceRect = r;
            }
            pageSpring.to(0);
        }
    }
    // What opened it: with the keys, the ring's stop; with a click or a tap,
    // the smallest stop on the main page under that press.
    function sourceOf() {
        const keyed = nav.acting ? (nav.target ?? nav.opener) : null;
        if (keyed)
            return nav.boxOf(keyed);
        if (Date.now() - pressTime > 1500)
            return null;
        const list = [];
        nav.walk(mainPage, list);
        let best = null;
        let area = Infinity;
        for (const s of list) {
            const b = nav.boxOf(s);
            const at = b.mapToItem(root, 0, 0);
            if (pressAt.x >= at.x && pressAt.y >= at.y && pressAt.x <= at.x + b.width && pressAt.y <= at.y + b.height
                    && b.width * b.height < area) {
                best = b;
                area = b.width * b.height;
            }
        }
        return best;
    }
    function rectInCard(item) {
        const at = item.mapToItem(morph.card, 0, 0);
        return Qt.rect(at.x, at.y, item.width, item.height);
    }

    readonly property real pad: Style.ccPadding
    // The main page never makes the card taller than the screen (many
    // tiles, or editing them): past that it scrolls.
    readonly property real mainRoom: Math.max(200, height - Style.marginEdge - pad * 2 - 16 - (Style.dots ? Style.barBottom : 0))
    readonly property real contentHeight: page === "main" ? Math.min(mainPage.implicitHeight, mainRoom) : (details.item?.implicitHeight ?? 0)

    MorphCard {
        id: morph

        anchors.fill: parent
        grow: "right"
        hangs: Style.dots
        fromX: hangs ? width - Style.islandSide - Style.ccWidth : width - Style.islandSide - root.startWidth
        fromY: hangs ? Style.barBottom : Style.islandTop
        fromWidth: hangs ? Style.ccWidth : root.startWidth
        fromHeight: hangs ? 0 : Style.islandHeight
        toWidth: Style.ccWidth
        toHeight: root.contentHeight + root.pad * 2
        radius: Style.ccRadius
        glassOpacity: Style.ccOpacity
        open: root.open
        // Style.motionFromSource: turns into the next panel opened over it, and back.
        swaps: true

        // Clicks on the card stay on the card.
        MouseArea {
            anchors.fill: parent
        }

        // The main page, in a Flickable that only scrolls (and clips) when
        // the page is taller than mainRoom; 8 px more on each side so the
        // tiles' − badges (edit mode) aren't cut off.
        Flickable {
            id: mainScroll
            // (Style.motionFromSource: no slide; a page grows from its tile, or fades.)
            x: root.pad - 8 + (root.page === "main" || Style.motionFromSource ? 0 : -60)
            y: root.pad - 8
            width: Style.ccWidth - root.pad * 2 + 16
            height: Math.min(mainPage.implicitHeight, root.mainRoom) + 16
            contentWidth: width
            contentHeight: mainPage.implicitHeight + 16
            interactive: mainPage.implicitHeight > root.mainRoom
            clip: interactive
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            // (Growing from a tile: gone early, back late, with the box.)
            opacity: root.growing ? Math.max(0, Math.min(1, 1 - root.p * 1.6)) : root.page === "main" ? 1 : 0
            visible: opacity > 0.01
            onInteractiveChanged: if (!interactive) contentY = 0

            Behavior on x {
                NumberAnimation { duration: Motion.resize; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
            }
            Behavior on opacity {
                enabled: !root.growing
                NumberAnimation { duration: Motion.contentIn; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
            }

            Loader {
                id: mainPage
                x: 8
                y: 8
                width: Style.ccWidth - root.pad * 2
                // (The dots look has its own; editing the tiles is the same.)
                sourceComponent: Style.dots && !ControlState.editing ? dotPage : tilesPage
            }
        }

        // The detail page, in a box that's the whole card (growing from a
        // tile: from the tile's rect to the whole card, clipped, with the
        // tile's light fading as it becomes the page).
        Item {
            id: pageBox
            readonly property real u: Math.max(0, Math.min(1, root.p))
            x: root.growing ? root.sourceRect.x * (1 - root.p) : 0
            y: root.growing ? root.sourceRect.y * (1 - root.p) : 0
            width: root.growing ? root.sourceRect.width + (morph.card.width - root.sourceRect.width) * root.p : morph.card.width
            height: root.growing ? root.sourceRect.height + (morph.card.height - root.sourceRect.height) * root.p : morph.card.height
            clip: root.growing

            Rectangle {
                anchors.fill: parent
                visible: root.growing && color.a > 0.002
                radius: root.sourceRadius + (Style.ccRadius - root.sourceRadius) * pageBox.u
                color: Style.alpha(Colors.textOnSurface, Style.fillHover * Math.max(0, 1 - pageBox.u * 1.25))
            }

            Loader {
                id: details
                x: root.pad + (root.page === "main" && !Style.motionFromSource ? 60 : 0)
                y: root.pad
                width: Style.ccWidth - root.pad * 2
                active: root.page !== "main" || opacity > 0.01
                opacity: root.growing ? Math.max(0, Math.min(1, (root.p - 0.45) / 0.55)) : root.page === "main" ? 0 : 1
                sourceComponent: root.detail === "timers" ? timersPage
                    : root.detail === "hotspot" ? hotspotPage
                    : root.detail === "wifi" ? wifiPage : root.detail === "bluetooth" ? bluetoothPage
                    : root.detail === "phone" ? phonePage : root.detail === "tailscale" ? tailscalePage : audioPage

                Behavior on x {
                    NumberAnimation { duration: Motion.resize; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
                }
                Behavior on opacity {
                    enabled: !root.growing
                    NumberAnimation { duration: Motion.contentIn; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
                }
            }
        }
    }

    // Above the card: the ring lives inside what it marks, this only keys and watches clicks.
    KeyNav {
        id: nav
        anchors.fill: parent
        z: 10
        scope: root.page === "main" ? mainPage : details.item
    }

    // Where presses land (only watches: they still reach what's under them),
    // so a page knows which tile opened it (Style.motionFromSource).
    Item {
        anchors.fill: parent
        z: 11
        PointHandler {
            acceptedButtons: Qt.AllButtons
            onActiveChanged: if (active) {
                root.pressAt = point.position;
                root.pressTime = Date.now();
            }
        }
    }

    Component { id: tilesPage; MainPage {} }
    Component { id: dotPage; DotPage {} }
    Component { id: wifiPage; WifiPage {} }
    Component { id: bluetoothPage; BluetoothPage {} }
    Component { id: audioPage; AudioPage {} }
    Component { id: phonePage; PhonePage {} }
    Component { id: tailscalePage; TailscalePage {} }
    Component { id: hotspotPage; HotspotPage {} }
    Component { id: timersPage; TimersPage {} }
}

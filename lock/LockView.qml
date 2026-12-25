import QtQuick
import qs.common

// The lock screen, in one of two styles (Settings → Lock screen → Style):
//   "mac"    the time big at the top, you and a small password field at
//            the bottom, nothing else (MacView.qml)
//   "panel"  the frosted panel with the cards (PanelView.qml)
// lock.qml and lock-preview.qml talk to this item only; it hands
// everything to the style that's showing and back.
Item {
    id: root

    property string userName: "user"
    property string avatar: ""              // a picture, e.g. ~/.face
    property string authState: "idle"       // idle | busy | failed | success
    property string authMessage: ""
    property string password: ""
    property bool powerOpen: false
    property date lockedAt: new Date()
    property string faceState: "off"        // off | idle | looking | failed (lock.qml)

    signal submit()
    signal power(string name)
    signal faceTry()                        // look for the face again
    signal woke()                           // a key or a mouse move: you're there

    // No password for a moment (lock.qml's grace, only after the idle lock):
    // while it lasts, a key, click, touch, scroll or a mouse move of more
    // than a few px is graceInput instead of reaching the lock (the style
    // underneath takes no input meanwhile), and the style shows how long
    // it lasts. 0 / 0: no grace (the lock exactly as without it).
    property int graceSeconds: 0
    property real graceEnds: 0              // ms since 1970
    readonly property bool graceOn: graceSeconds > 0 && graceEnds > 0
    signal graceInput(string what)

    // The unlock morph (Style.unlockMorph; lock.qml): `morphing` set just
    // before authState turns "success"; with the bar clock's place on this
    // screen (`barClock`, [x, y, w, h]) the time flies there (UnlockFlight)
    // and `landed` tells lock.qml to let go. Without one: the usual way out.
    property bool morphing: false
    property var barClock: null
    readonly property bool flies: morphing && barClock !== null
    signal landed()
    // Coming in (lock.qml: the lock is up, `barClock` known): the mac style's
    // time flies down from the bar's clock, the way back of the morph.
    property bool comeIn: false
    // Where the desktop has the picture on this screen (lock.qml, workspace
    // depth): each style puts its own there. null: centred.
    property var wallpaperPan: null
    readonly property bool fliesIn: comeIn && barClock !== null && style === "mac"

    // In either style. A HoverHandler takes nothing from the items under it.
    // Only a real move counts: while something animates, Qt sends hover
    // events at the same spot every frame.
    HoverHandler {
        property point last: Qt.point(-1, -1)
        onPointChanged: {
            const p = point.position;
            if (last.x >= 0 && Math.abs(p.x - last.x) + Math.abs(p.y - last.y) > 3)
                root.woke();
            last = p;
        }
    }

    readonly property string style: Style.lockStyle === "panel" ? "panel" : "mac"

    // The password and the power menu go both ways (the field types into
    // it, lock.qml clears it after a wrong try), so they're copied by hand
    // instead of bound: a binding would be cut by the first assignment.
    onPasswordChanged: {
        if (view.item && view.item.password !== password)
            view.item.password = password;
        if (password !== "")
            root.woke();
        if (password !== "" && graceOn)
            root.graceInput("typed");
    }
    onPowerOpenChanged: if (view.item && view.item.powerOpen !== powerOpen) view.item.powerOpen = powerOpen

    Loader {
        id: view
        anchors.fill: parent
        focus: true
        enabled: !root.graceOn
        sourceComponent: root.style === "panel" ? panelStyle : macStyle
        onLoaded: {
            item.password = root.password;
            item.powerOpen = root.powerOpen;
            // Created inside the Loader: take the keyboard once it's in place.
            Qt.callLater(() => item.focusField());
        }
    }

    // ---- No password for a moment: everything goes to graceInput ---------------------
    Loader {
        id: graceCatcher
        anchors.fill: parent
        active: root.graceOn
        sourceComponent: Item {
            focus: true
            Component.onCompleted: forceActiveFocus()
            Keys.onPressed: event => {
                event.accepted = true;
                root.graceInput("key");
            }
            MouseArea {
                // Where the pointer was first seen: a move further than this
                // counts (a bump of the table or a still pointer doesn't).
                property point origin: Qt.point(-1, -1)
                readonly property real threshold: 12
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.AllButtons
                onPositionChanged: mouse => {
                    if (origin.x < 0)
                        origin = Qt.point(mouse.x, mouse.y);
                    else if (Math.hypot(mouse.x - origin.x, mouse.y - origin.y) > threshold)
                        root.graceInput("move");
                }
                onPressed: root.graceInput("click")
                onWheel: root.graceInput("scroll")
            }
        }
    }
    // Over: the password field takes the keyboard again.
    onGraceOnChanged: if (!graceOn && view.item) Qt.callLater(() => view.item.focusField())

    // ---- The unlock morph: the time flies to the bar -------------------------------------
    UnlockFlight {
        id: flight
        anchors.fill: parent
        source: view.item?.timeItem ?? null
        target: root.barClock
        now: view.item?.now ?? new Date()
        onLanded: root.landed()
    }
    onAuthStateChanged: if (authState === "success" && flies) flight.start()
    onFliesInChanged: if (fliesIn) Qt.callLater(() => flight.startIn())
    Component.onCompleted: if (fliesIn) Qt.callLater(() => flight.startIn())

    Component {
        id: macStyle
        MacView {
            userName: root.userName
            avatar: root.avatar
            authState: root.authState
            authMessage: root.authMessage
            lockedAt: root.lockedAt
            faceState: root.faceState
            graceSeconds: root.graceSeconds
            graceEnds: root.graceEnds
            morphing: root.flies
            flyIn: Style.unlockMorph && root.barClock !== null
            wallpaperPan: root.wallpaperPan
            onPasswordChanged: if (password !== root.password) root.password = password
            onPowerOpenChanged: if (powerOpen !== root.powerOpen) root.powerOpen = powerOpen
            onSubmit: root.submit()
            onPower: name => root.power(name)
            onFaceTry: root.faceTry()
        }
    }

    Component {
        id: panelStyle
        PanelView {
            userName: root.userName
            avatar: root.avatar
            authState: root.authState
            authMessage: root.authMessage
            lockedAt: root.lockedAt
            graceSeconds: root.graceSeconds
            graceEnds: root.graceEnds
            morphing: root.flies
            wallpaperPan: root.wallpaperPan
            onPasswordChanged: if (password !== root.password) root.password = password
            onPowerOpenChanged: if (powerOpen !== root.powerOpen) root.powerOpen = powerOpen
            onSubmit: root.submit()
            onPower: name => root.power(name)
        }
    }
}

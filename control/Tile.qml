import QtQuick
import qs.common

// A big toggle tile:  [shape+icon]  Wi-Fi          ›
//                                    Home 5G
// Click the tile to switch it, the arrow for its page. When on, it fills
// with the accent color and its shape turns into a cookie (Style.tileStyle
// "calm": the tile stays neutral and only the icon's circle turns accent).
// With `hasSecondary`, a right click or a long press does `secondary` instead.
//
// `form` (set by control/ModuleLayout.qml, Style.ccLayout "modules"): the
// same tile drawn for its place there:
//   "row"     a row inside the connection block (no box of its own)
//   "tall"    a tall box beside it: circle on top, name under
//   "round"   a small circle with its name under (a right click or long
//             press opens its page when it has one)
//   "icon"    just the symbol, by lock / settings / power
//   "notice"  a quiet row: name, then its line as a small pill, an arrow
//   "pair"    the dots look's (control/DotPage.qml): a round button, the
//             name and its line beside it, an arrow
// The accent only marks what's on; everything else is the text color.
Item {
    id: root

    property string icon: ""
    property string label: ""
    // A shorter name for a "round" too narrow for the whole one.
    property string shortLabel: ""
    property string detail: ""
    property bool active: false
    property bool hasPage: false
    property bool hasSecondary: false
    property string form: "tile"
    readonly property bool classic: form === "tile" || form === "row"
    // A right click / long press: `secondary`, or a round's page.
    readonly property bool hasAlt: hasSecondary || (form === "round" && hasPage)

    signal toggled()
    signal openPage()
    signal secondary()

    implicitHeight: form === "row" ? 52 : form === "pair" ? 46 : form === "round" ? (Style.dots ? 72 : 68) : form === "icon" ? 32
        : form === "notice" ? 44 : Style.ccTileHeight
    implicitWidth: form === "icon" ? 32 : 0

    // The tile itself in the accent (on, "filled"), or only its circle.
    readonly property bool filled: active && Style.tileStyle !== "calm" && form === "tile"

    function alt() {
        if (hasSecondary)
            secondary();
        else
            openPage();
    }

    // The keys (control/KeyNav.qml): one stop, the ring round what's drawn.
    // Enter / Space is the click, Shift+Enter the right click, → the page.
    readonly property string navKind: "tile"
    readonly property bool arrowed: hasPage && (classic || form === "pair")
    readonly property Item navBox: form === "round" ? roundDot : form === "pair" ? pairDot : form === "tall" ? tall
        : form === "icon" ? iconBox : form === "notice" ? noticeBox : root
    readonly property real navRadius: form === "round" || form === "icon" || form === "pair" ? navBox.width / 2
        : form === "tile" ? body.radius : form === "row" ? Style.radiusS : Style.radiusM
    readonly property bool navInset: form === "row"
    readonly property bool navHasPage: hasPage
    readonly property bool navRow: form === "row" || form === "pair" || form === "notice"
    function navActivate() {
        if (form === "notice" && hasPage)
            openPage();
        else
            toggled();
    }
    function navAlt() {
        if (hasAlt)
            alt();
    }
    function navOpen() {
        openPage();
    }

    // Press physics (Style.pressPhysics): what's drawn for this form sinks in
    // on springs (Motion.press*), as deep as its size allows
    // (Motion.pressDepth: the round's circle and the icon most, a tile a
    // little, a row not at all). Off: a fixed curve, as before.
    // (Made on the first press: Motion.pressSpring.)
    property SpringValue pressSpring: null
    readonly property real pressValue: pressSpring?.value ?? 1
    Connections {
        target: main
        function onPressedChanged() {
            if (main.pressed && Style.pressPhysics && !root.pressSpring)
                root.pressSpring = Motion.pressSpring(root, () => main.pressed, () => Motion.pressDepth(root.navBox.width, root.navBox.height));
        }
    }

    Rectangle {
        id: body
        anchors.fill: parent
        visible: root.classic
        radius: root.form === "row" ? Style.radiusS : Style.inner(Style.ccRadius, Style.ccPadding)
        color: root.form === "row" ? "transparent"
            : root.filled ? Colors.primary : Style.alpha(Colors.textOnSurface, root.active ? 0.12 : 0.07)
        scale: Style.pressPhysics ? root.pressValue : main.pressed ? 0.96 : 1

        Behavior on color { ColorAnimation { duration: Motion.normal } }
        Behavior on scale {
            enabled: !Style.pressPhysics
            NumberAnimation { duration: Motion.fast; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.fastSpatial }
        }

        // Hover tint.
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: root.filled ? Colors.textOnPrimary : Colors.textOnSurface
            opacity: main.containsMouse || arrow.containsMouse ? Style.hoverTint : 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        }
    }

    MouseArea {
        id: main
        anchors.fill: parent
        anchors.rightMargin: root.hasPage ? arrow.width : 0
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: root.hasAlt ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.alt();
            else if (root.form === "notice" && root.hasPage)
                root.openPage();
            else
                root.toggled();
        }
        // (No click follows a long press.)
        onPressAndHold: if (root.hasAlt) root.alt()
    }

    Row {
        visible: root.classic
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.rightMargin: root.hasPage ? arrow.width : 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 36
            height: 36

            Shape {
                anchors.fill: parent
                shape: root.active && root.form === "tile" ? "Cookie9Sided" : "Circle"
                color: root.filled ? Colors.primaryContainer : root.active ? Colors.primary : Style.alpha(Colors.textOnSurface, 0.1)
                rotation: root.active ? 0 : -40
                Behavior on rotation {
                    NumberAnimation { duration: Motion.slow; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.defaultSpatial }
                }
                Behavior on color { ColorAnimation { duration: Motion.normal } }
            }
            Icon {
                anchors.centerIn: parent
                name: root.icon
                size: 19
                fill: root.active ? 1 : 0
                color: root.filled ? Colors.textOnPrimaryContainer : root.active ? Colors.textOnPrimary : Colors.textOnSurface
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 36 - parent.spacing

            StyledText {
                width: parent.width
                text: root.label
                weight: 650
                color: root.filled ? Colors.textOnPrimary : Colors.textOnSurface
                elide: Text.ElideRight
            }
            StyledText {
                width: parent.width
                text: root.detail
                visible: text !== ""
                role: "caption"
                color: root.filled ? Style.alpha(Colors.textOnPrimary, 0.75) : Colors.textOnSurfaceVariant
                elide: Text.ElideRight
            }
        }
    }

    // The arrow to the tile's page.
    MouseArea {
        id: arrow
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.arrowed ? 34 : 0
        visible: root.arrowed
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.openPage()

        Icon {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: -4
            name: "chevron_right"
            size: 20
            color: root.filled ? Colors.textOnPrimary : Colors.textOnSurfaceVariant
        }
    }

    // ---- The forms of the modules layout --------------------------------------------
    // The symbol's circle: the accent while on, a light fill while off.
    // (An inline component can't see this file's ids: it's told.)
    component Dot: Rectangle {
        id: dot
        property real size: 36
        property bool on: false
        property string glyph: ""
        property bool hovered: false
        property bool pressed: false
        width: size
        height: size
        radius: size / 2
        color: on ? Colors.primary : Style.dots ? Style.dotButton : Style.alpha(Colors.textOnSurface, Style.fillHover)
        Behavior on color { ColorAnimation { duration: Motion.normal } }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: dot.on ? Colors.textOnPrimary : Colors.textOnSurface
            opacity: dot.pressed ? Style.pressTint : dot.hovered ? Style.hoverTint : 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        }
        Icon {
            anchors.centerIn: parent
            name: dot.glyph
            size: Style.dots ? 23 : Style.iconM
            fill: dot.on || Style.dots ? 1 : 0
            color: dot.on ? Colors.textOnPrimary : Style.dots ? Colors.textOnSurfaceVariant : Colors.textOnSurface
        }
    }

    // "tall": a box with the circle on top, the name and its line under
    // (too low for that: the circle beside the name).
    Rectangle {
        id: tall
        readonly property bool compact: height < 84
        anchors.fill: parent
        visible: root.form === "tall"
        radius: Style.radiusM
        color: Style.alpha(Colors.textOnSurface, main.containsMouse ? Style.fillHover : Style.fillRest)
        scale: Style.pressPhysics ? root.pressValue : main.pressed ? 0.96 : 1
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        Behavior on scale {
            enabled: !Style.pressPhysics
            NumberAnimation { duration: Motion.fast; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.fastSpatial }
        }

        Dot {
            id: tallDot
            x: 12
            y: tall.compact ? (parent.height - height) / 2 : 12
            on: root.active
            glyph: root.icon
        }
        Column {
            x: tall.compact ? tallDot.x + tallDot.width + 10 : 12
            y: tall.compact ? (parent.height - height) / 2 : parent.height - height - 12
            width: parent.width - x - 12

            StyledText {
                width: parent.width
                text: root.label
                weight: 650
                elide: Text.ElideRight
            }
            StyledText {
                width: parent.width
                text: root.detail
                visible: text !== "" && (tall.compact || tall.height >= 96)
                role: "caption"
                color: Colors.textOnSurfaceVariant
                elide: Text.ElideRight
            }
        }
    }

    // "round": a small circle, its name under.
    Item {
        anchors.fill: parent
        visible: root.form === "round"

        Dot {
            id: roundDot
            anchors.horizontalCenter: parent.horizontalCenter
            size: Style.dots ? 46 : 44
            on: root.active
            glyph: root.icon
            hovered: main.containsMouse
            pressed: main.pressed
            scale: Style.pressPhysics ? root.pressValue : main.pressed ? 0.92 : 1
            Behavior on scale {
                enabled: !Style.pressPhysics
                NumberAnimation { duration: Motion.fast; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.fastSpatial }
            }
        }
        // The whole name, only measured: where it doesn't fit (five or six
        // to a row, Style.ccRoundsPerRow) the short one shows, if it has one.
        StyledText {
            id: roundFull
            visible: false
            text: root.label
            role: "caption"
        }
        StyledText {
            anchors.top: roundDot.bottom
            anchors.topMargin: 6
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.shortLabel !== "" && (Style.dots || roundFull.implicitWidth > width) ? root.shortLabel : root.label
            role: "caption"
            color: Style.dots && root.active ? Colors.textOnSurface : Colors.textOnSurfaceVariant
            elide: Text.ElideRight
        }
    }

    // "pair": a round button, its name and line beside it.
    Loader {
        id: pair
        anchors.fill: parent
        active: root.form === "pair"
        sourceComponent: Item {
            readonly property alias dot: pairButton
            Dot {
                id: pairButton
                size: 46
                on: root.active
                glyph: root.icon
                hovered: main.containsMouse
                pressed: main.pressed
                scale: Style.pressPhysics ? root.pressValue : main.pressed ? 0.94 : 1
            }
            Column {
                x: 57
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - (root.arrowed ? 26 : 0)
                spacing: 1

                StyledText {
                    width: parent.width
                    text: root.label
                    role: "title"
                    elide: Text.ElideRight
                }
                StyledText {
                    width: parent.width
                    text: root.detail
                    visible: text !== ""
                    role: "caption"
                    color: Colors.textOnSurfaceVariant
                    elide: Text.ElideRight
                }
            }
        }
    }
    readonly property Item pairDot: pair.item?.dot ?? root

    // "icon": only the symbol (the accent while on: recording).
    Rectangle {
        id: iconBox
        anchors.fill: parent
        visible: root.form === "icon"
        radius: width / 2
        color: Style.alpha(Colors.textOnSurface, main.pressed ? Style.pressTint : main.containsMouse ? Style.hoverTint : 0)
        scale: Style.pressPhysics ? root.pressValue : 1
        Behavior on color { ColorAnimation { duration: Motion.fast } }

        Icon {
            anchors.centerIn: parent
            name: root.icon
            size: Style.iconM - 1
            fill: root.active ? 1 : 0
            color: root.active ? Colors.primary : Colors.textOnSurface
        }
    }

    // "notice": name, its line as a small pill, an arrow.
    Rectangle {
        id: noticeBox
        anchors.fill: parent
        visible: root.form === "notice"
        radius: Style.radiusM
        color: Style.alpha(Colors.textOnSurface, main.containsMouse ? Style.fillHover : Style.fillRest)
        Behavior on color { ColorAnimation { duration: Motion.fast } }

        Icon {
            id: noticeIcon
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            size: Style.iconM - 2
            color: Colors.textOnSurfaceVariant
        }
        StyledText {
            anchors.left: noticeIcon.right
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            weight: 600
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.detail !== ""
                width: pillText.implicitWidth + 16
                height: 22
                radius: 11
                color: Style.alpha(Colors.textOnSurface, Style.fillHover)

                StyledText {
                    id: pillText
                    anchors.centerIn: parent
                    text: root.detail
                    role: "caption"
                    weight: 600
                    font.features: ({ "tnum": 1 })
                }
            }
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: "chevron_right"
                size: Style.iconM
                color: Colors.textOnSurfaceVariant
            }
        }
    }
}

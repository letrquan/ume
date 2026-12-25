import QtQuick
import Quickshell.Widgets
import qs.common
import qs.control
import qs.services

// One row of the Settings window:
//   Label                                   [↺] [control]
//   short description
// The control changes the knob through Settings (it applies at once); ↺
// appears when you changed it and puts the Style.qml default back.
// Kind "baritems" is the whole width instead: the bar items editor; so is
// "cctiles", the control center tiles editor (`shown`: true or false),
// "custom", a row that draws itself: `source`, a QML file in settings/ with
// a `row` property (it gets this row's data: Keyboard shortcuts, Displays),
// and "defaultapp", one role of Default apps (DefaultAppRow: `role`).
// A row that isn't a knob can bring its own value: `get()`, and `set(v)`
// for a number or a choice (`flip()` for a switch).
// Style.panelCalm: 16 px in on both sides, grey buttons, the wallpaper's
// corners radiusS.
Item {
    id: row

    readonly property bool calm: Style.panelCalm

    required property var modelData
    readonly property var r: modelData
    readonly property bool knob: r.name !== undefined
    // The knobs ↺ puts back (`resets` when a row sets several together).
    readonly property var resets: r.resets ?? (knob ? [r.name] : [])
    // The dots look decides this one (Settings.fixed): it can't be changed
    // meanwhile, and what you had stays saved.
    readonly property bool fixed: knob && Settings.fixed(r.name)
    readonly property bool overridden: !fixed && resets.some(name => Settings.changed(name))
    // The value the shell uses right now (your change or the default).
    readonly property var current: r.get ? r.get() : knob ? Style[r.name] : undefined
    readonly property bool wide: r.kind === "baritems" || r.kind === "cctiles" || r.kind === "custom" || r.kind === "defaultapp"

    function change(v) {
        if (r.set)
            r.set(v);
        else
            Settings.set(r.name, v);
    }

    implicitHeight: r.kind === "custom" ? custom.implicitHeight : wide ? editor.implicitHeight : Math.max(r.kind === "wallpaper" ? 112 : 58, texts.implicitHeight + 24)

    Loader {
        id: editor
        active: row.wide && row.r.kind !== "custom"
        width: parent.width
        sourceComponent: row.r.kind === "cctiles" ? tilesEditor : row.r.kind === "defaultapp" ? appPicker : barEditor
    }
    // A row of its own (kind "custom").
    Loader {
        id: custom
        active: row.r.kind === "custom"
        width: parent.width
        source: active ? row.r.source : ""
        onLoaded: item.row = Qt.binding(() => row.r)
    }

    Component {
        id: barEditor
        BarItemsEditor {
            width: row.width
            key: row.r.key ?? ""
        }
    }
    Component {
        id: tilesEditor
        ControlTilesEditor {
            width: row.width
            shown: row.r.shown !== false
        }
    }
    // Default apps: one role, its app and the list to pick another.
    Component {
        id: appPicker
        DefaultAppRow {
            width: row.width
            r: row.r
        }
    }

    Column {
        id: texts
        visible: !row.wide
        anchors.left: parent.left
        anchors.leftMargin: row.calm ? 16 : 18
        anchors.right: controls.left
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        StyledText {
            width: parent.width
            text: row.r.label
            role: "title"
            elide: Text.ElideRight
        }
        StyledText {
            width: parent.width
            // `status` (e.g. "Not found") replaces the description while it has something to say.
            text: row.fixed ? "Set by the Dots look" : row.r.kind === "info" ? (row.r.text() || "…") : (row.r.status?.() || (row.r.desc ?? ""))
            visible: text !== ""
            role: "caption"
            color: Colors.textOnSurfaceVariant
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }

    Row {
        id: controls
        visible: !row.wide
        enabled: !row.fixed
        opacity: row.fixed ? 0.35 : 1
        anchors.right: parent.right
        anchors.rightMargin: row.calm ? 16 : 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        // Back to the default.
        Clickable {
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: 30
            padding: 0
            visible: opacity > 0.01
            opacity: row.overridden ? 1 : 0
            onClicked: {
                for (const name of row.resets)
                    Settings.reset(name);
            }

            Behavior on opacity { NumberAnimation { duration: Motion.fast } }

            Icon {
                name: "restart_alt"
                size: 18
                color: Colors.textOnSurfaceVariant
            }
        }

        Loader {
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: row.r.kind === "number" ? number
                           : row.r.kind === "bool" ? toggle
                           : row.r.kind === "choice" ? choice
                           : row.r.kind === "action" ? action
                           : row.r.kind === "dnd" ? dnd
                           : row.r.kind === "wallpaper" ? wallpaper
                           : row.r.kind === "text" ? textField
                           : null
        }
    }

    Component {
        id: number
        NumberSlider {
            value: row.current
            from: row.r.from
            to: row.r.to
            step: row.r.step
            format: row.r.format
            onMoved: v => row.change(v)
        }
    }

    Component {
        id: toggle
        Toggle {
            checked: row.r.get ? row.r.get() : row.current
            onFlipped: row.r.flip ? row.r.flip() : row.change(!row.current)
        }
    }

    // `get()` and `set(v)` (a choice that isn't one knob: a screen's scale).
    Component {
        id: choice
        Choice {
            choices: row.r.choices
            value: row.r.get ? row.r.get() : row.current
            onPicked: v => row.r.set ? row.r.set(v) : row.change(v)
        }
    }

    // `commit` (optional) handles the typed text instead of storing it as is.
    Component {
        id: textField
        TextSetting {
            // Lists (launcher favorites) show as "foot, zen, …".
            value: Array.isArray(row.current) ? row.current.join(", ") : String(row.current ?? "")
            placeholder: row.r.placeholder ?? ""
            secret: row.r.secret ?? false
            onCommitted: text => {
                if (row.r.commit)
                    row.r.commit(text);
                else if (text.trim() === "")
                    Settings.reset(row.r.name);
                else
                    row.change(text.trim());
            }
        }
    }

    Component {
        id: dnd
        Toggle {
            checked: Notifs.dnd
            onFlipped: Notifs.toggleDnd()
        }
    }

    // A button; `confirm` rows want a second press within 3 s.
    Component {
        id: action
        MouseArea {
            id: button
            property bool armed: false

            width: label.implicitWidth + 32
            height: 32
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (row.r.confirm && !armed) {
                    armed = true;
                    disarm.restart();
                    return;
                }
                armed = false;
                row.r.run();
            }

            Timer {
                id: disarm
                interval: 3000
                onTriggered: button.armed = false
            }

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: button.armed ? Colors.error
                    : row.calm ? Style.alpha(Colors.textOnSurface, Style.fill(button.containsMouse, button.pressed))
                    : Colors.secondaryContainer
                Behavior on color { ColorAnimation { duration: Motion.fast } }

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: Colors.textOnSurface
                    opacity: row.calm ? 0 : button.pressed ? Style.pressTint : button.containsMouse ? Style.hoverTint : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                }
            }

            StyledText {
                id: label
                anchors.centerIn: parent
                text: button.armed ? "Press again" : row.r.button
                role: "label"
                color: button.armed ? Colors.textOnError : row.calm ? Colors.textOnSurface : Colors.textOnSecondaryContainer
            }
        }
    }

    // The current wallpaper, with Choose (the picker) and Shuffle.
    Component {
        id: wallpaper
        Row {
            spacing: 12

            ClippingRectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 144
                height: 90
                radius: row.calm ? Style.radiusS : 14
                color: Colors.surfaceContainerHigh

                Image {
                    anchors.fill: parent
                    source: Wallpaper.current !== "" ? "file://" + Wallpaper.current : ""
                    sourceSize: Qt.size(288, 180)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                StyledText {
                    width: 150
                    text: Wallpaper.current !== "" ? Wallpaper.label(Wallpaper.current) : ""
                    role: "caption"
                    color: Colors.textOnSurfaceVariant
                    elide: Text.ElideRight
                }
                Row {
                    spacing: 6
                    Clickable {
                        implicitHeight: 30
                        padding: 12
                        onClicked: Wallpaper.setPicker(true, Monitors.screenOf(row))
                        StyledText { anchors.verticalCenter: parent.verticalCenter; text: "Choose…"; role: "label" }
                    }
                    Clickable {
                        implicitHeight: 30
                        padding: 12
                        onClicked: Wallpaper.random()
                        Icon { anchors.verticalCenter: parent.verticalCenter; name: "shuffle"; size: 16 }
                    }
                }
            }
        }
    }
}

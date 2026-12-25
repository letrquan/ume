import QtQuick
import qs.common
import qs.services

// Settings › Startup apps, the last row of the apps: adds one.
//   Add an app                                          ( Choose  ⌄ )
//   Starts with the others when you log in
// The button opens a field and the installed apps under the row (the card
// grows; the ones on the page already aren't offered). Type to narrow them;
// a click, or Enter for the first, adds that one. Esc closes it.
// A row of its own (SettingRow kind "custom"): `row` is its Sections data.
Item {
    id: root

    readonly property bool calm: Style.panelCalm
    property var row
    property bool open: false
    readonly property int most: 7       // rows without scrolling
    readonly property bool failed: Autostart.problem !== "" && Autostart.problemFile === ""

    readonly property string query: norm(input.displayText).trim()
    readonly property var found: !open ? []
        : query === "" ? Autostart.addable
        : Autostart.addable.map(e => ({ e: e, at: norm(e.name).indexOf(query) })).filter(m => m.at >= 0)
            .sort((a, b) => (a.at > 0) - (b.at > 0)).map(m => m.e)

    readonly property real headHeight: Math.max(58, texts.implicitHeight + 24)
    implicitHeight: headHeight + (open ? 44 + list.height + 12 : 0)
    clip: true

    Behavior on implicitHeight {
        NumberAnimation { duration: Motion.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
    }

    // Opening near the bottom of the window: the page scrolls along, so the
    // list ends up on screen.
    onImplicitHeightChanged: if (open) follow()
    function follow() {
        let page = parent;
        while (page && page.contentY === undefined)
            page = page.parent;
        if (!page)
            return;
        const top = mapToItem(page.contentItem, 0, 0).y;
        const end = top + implicitHeight + 16;
        if (end > page.contentY + page.height)
            page.contentY = Math.min(top, end - page.height);
    }

    function norm(s) {
        return String(s ?? "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    }
    function show(on) {
        open = on;
        input.text = "";
        if (on)
            input.forceActiveFocus();
        else
            input.focus = false;
    }
    function pick(entry) {
        if (!entry)
            return;
        show(false);
        Autostart.add(entry.id);
    }

    Column {
        id: texts
        x: root.calm ? 16 : 18
        y: (root.headHeight - height) / 2
        width: button.x - x - 16
        spacing: 2

        StyledText {
            width: parent.width
            text: "Add an app"
            role: "title"
            elide: Text.ElideRight
        }
        StyledText {
            width: parent.width
            text: root.failed ? Autostart.problem : "Starts with the others when you log in"
            role: "caption"
            color: root.failed ? Colors.error : Colors.textOnSurfaceVariant
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }

    MouseArea {
        id: button
        objectName: "startupAdd"
        x: root.width - width - (root.calm ? 16 : 14)
        y: (root.headHeight - height) / 2
        width: buttonRow.implicitWidth + 28
        height: 32
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.show(!root.open)

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: root.calm ? Style.alpha(Colors.textOnSurface, Style.fill(button.containsMouse || root.open, button.pressed))
                : Colors.secondaryContainer
            Behavior on color { ColorAnimation { duration: Motion.fast } }

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Colors.textOnSurface
                opacity: root.calm ? 0 : button.pressed ? Style.pressTint : button.containsMouse ? Style.hoverTint : 0
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            }
        }

        Row {
            id: buttonRow
            anchors.centerIn: parent
            spacing: 6

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: "Choose"
                role: "label"
                color: root.calm ? Colors.textOnSurface : Colors.textOnSecondaryContainer
            }
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: root.open ? "expand_less" : "expand_more"
                size: root.calm ? Style.iconS : 18
                color: root.calm ? Colors.textOnSurfaceVariant : Colors.textOnSecondaryContainer
            }
        }
    }

    // ---- The field and the apps ---------------------------------------------------------
    Rectangle {
        id: field
        visible: root.open
        x: root.calm ? 12 : 14
        y: root.headHeight
        width: root.width - x * 2
        height: 36
        radius: height / 2
        color: Style.alpha(Colors.textOnSurface, root.calm ? (input.activeFocus ? Style.fillHover : Style.fillRest) : input.activeFocus ? 0.12 : 0.07)
        border.width: input.activeFocus ? 2 : 0
        border.color: Colors.primary

        Icon {
            id: lens
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            name: "search"
            size: root.calm ? Style.iconS : 18
            color: input.activeFocus ? Colors.primary : Colors.textOnSurfaceVariant
        }
        TextInput {
            id: input
            objectName: "startupFilter"
            anchors.left: lens.right
            anchors.leftMargin: 8
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            color: Colors.textOnSurface
            selectionColor: Style.alpha(Colors.primary, 0.4)
            selectedTextColor: Colors.textOnSurface
            selectByMouse: true
            font.family: Style.font
            font.pixelSize: Style.textSize("body")
            font.variableAxes: ({ "wght": 500, "ROND": 100 })
            clip: true

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: "Type an app's name"
                font.pixelSize: Style.textSize("body")
                color: Colors.textOnSurfaceVariant
                opacity: 0.7
                visible: input.displayText === ""
            }

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape)
                    root.show(false);
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    root.pick(root.query === "" ? null : root.found[0]);
                else if (event.key !== Qt.Key_Up && event.key !== Qt.Key_Down)
                    return;
                event.accepted = true;      // not another section, not closing the window
            }
        }
    }

    ListView {
        id: list
        visible: root.open
        x: root.calm ? 8 : 10
        y: root.headHeight + 44
        width: root.width - x * 2
        height: Math.max(1, Math.min(root.most, count)) * 40
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.found

        delegate: MouseArea {
            id: app
            required property var modelData
            required property int index
            objectName: "startupApp:" + modelData.id
            width: list.width
            height: 40
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.pick(modelData)

            Rectangle {
                anchors.fill: parent
                radius: root.calm ? Style.radiusS : 12
                color: Colors.textOnSurface
                // Enter takes the first match: it's lit like the pointer's.
                opacity: root.calm ? Style.hoverFill(app.containsMouse || (app.index === 0 && root.query !== ""), app.pressed)
                    : app.pressed ? Style.pressTint : app.containsMouse || (app.index === 0 && root.query !== "") ? Style.hoverTint : 0
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            }
            AppIcon {
                id: appIcon
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: 26
                source: Autostart.iconFor(app.modelData.icon, app.modelData.name)
                name: app.modelData.name
            }
            StyledText {
                anchors.left: appIcon.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: app.modelData.name
                weight: 500
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }
        }

        StyledText {
            visible: root.open && list.count === 0
            x: 8
            height: 40
            verticalAlignment: Text.AlignVCenter
            text: "No app by that name"
            role: "caption"
            color: Colors.textOnSurfaceVariant
        }
    }
}

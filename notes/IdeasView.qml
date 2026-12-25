import QtQuick
import qs.common
import qs.services

Rectangle {
    id: root
    required property var entries
    required property bool readError
    required property bool writeError
    signal commit(var next)
    signal closeRequested()

    property string kind: "Other"
    property var editing: null
    property bool armed: false
    readonly property string query: searchWord.value.trim().toLowerCase()
    readonly property var matches: entries.filter(e => (e.kind + " " + e.text).toLowerCase().includes(query))

    radius: Style.radiusPanel
    // Keep the screen visible through the panel until the user interacts.
    readonly property bool engaged: hover.hovered || typing.running || readError || writeError
    HoverHandler { id: hover }
    Timer { id: typing; interval: 1800; running: true }
    color: Style.alpha(Colors.surfaceContainerLowest, engaged ? (Style.dots ? 1 : 0.88) : 0.16)
    border.color: Style.alpha(Colors.textOnSurface, 0.14)
    opacity: engaged ? 1 : 0.55
    layer.enabled: opacity < 1
    Behavior on color { ColorAnimation { duration: Motion.fast } }
    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
    focus: true
    Keys.onEscapePressed: closeRequested()
    Keys.onPressed: event => {
        if (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_F) {
            search.forceActiveFocus();
            search.selectAll();
            event.accepted = true;
        }
    }
    Component.onCompleted: body.forceActiveFocus()

    function reset() {
        editing = null;
        armed = false;
        body.clear();
        kind = "Other";
        body.forceActiveFocus();
    }

    function save() {
        const text = word.value.trim();
        if (readError || !text)
            return;
        if (!editing || editing.text !== text || editing.kind !== kind) {
            const idea = { text, kind: kind, updated: Date.now() };
            commit([idea].concat(entries.filter(e => e !== editing)));
            search.clear();
            list.positionViewAtBeginning();
        }
        reset();
    }

    function edit(idea) {
        if (idea === editing)
            return;
        save();
        editing = idea;
        armed = false;
        kind = idea.kind;
        body.text = idea.text;
        body.cursorPosition = body.length;
        body.forceActiveFocus();
    }

    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

    Row {
        x: 20; y: 15; height: 34
        spacing: 9
        Icon { name: "lightbulb"; size: 24; color: Colors.primary; anchors.verticalCenter: parent.verticalCenter }
        StyledText { text: "Ideas"; role: "headline"; anchors.verticalCenter: parent.verticalCenter }
    }
    Row {
        y: 15; height: 34
        anchors.right: parent.right
        anchors.rightMargin: 14
        spacing: 4
        Clickable {
            visible: root.editing !== null
            implicitHeight: 34
            onClicked: {
                if (root.armed) {
                    root.commit(root.entries.filter(e => e !== root.editing));
                    root.reset();
                } else {
                    root.armed = true;
                    disarm.restart();
                }
            }
            Icon { name: "delete"; size: 19; color: root.armed ? Colors.error : Colors.textOnSurfaceVariant }
            StyledText { visible: root.armed; text: "Delete idea?"; role: "label"; color: Colors.error }
        }
        Clickable {
            implicitHeight: 34
            onClicked: OskState.toggle()
            Icon { name: "keyboard"; size: 20; color: OskState.open ? Colors.primary : Colors.textOnSurfaceVariant }
        }
        Clickable {
            implicitHeight: 34
            onClicked: root.closeRequested()
            Icon { name: "close"; size: 20 }
        }
    }
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = false }

    Rectangle {
        id: composer
        x: 16; y: 62
        width: parent.width - 32
        height: Math.min(158, Math.max(108, root.height * 0.28))
        radius: 18
        color: Style.alpha(Colors.primary, 0.07)
        border.color: Style.alpha(Colors.primary, body.activeFocus ? 0.52 : 0.18)
        Flickable {
            id: scroll
            x: 16; y: 14
            width: parent.width - 32
            height: parent.height - 68
            clip: true
            contentHeight: Math.max(height, body.implicitHeight)
            boundsBehavior: Flickable.StopAtBounds
            TextEdit {
                id: body
                width: scroll.width
                height: Math.max(scroll.height, implicitHeight)
                onTextChanged: typing.restart()
                readOnly: root.readError
                color: Colors.textOnSurface
                selectionColor: Style.alpha(Colors.primary, 0.4)
                font.family: Style.font
                font.pixelSize: Style.textSize("body") + 2
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.Wrap
                selectByMouse: true
                onCursorRectangleChanged: {
                    const r = cursorRectangle;
                    if (r.y < scroll.contentY)
                        scroll.contentY = r.y;
                    else if (r.y + r.height > scroll.contentY + scroll.height)
                        scroll.contentY = r.y + r.height - scroll.height;
                }
                Keys.onPressed: event => {
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                        event.accepted = true;
                        root.save();
                    }
                }
                StyledText {
                    visible: word.value === ""
                    text: "What’s your idea?"
                    font.pixelSize: body.font.pixelSize
                    color: Colors.textOnSurfaceVariant
                }
            }
        }
        Composing { id: word; field: body }
        Row {
            x: 10; y: parent.height - 46; height: 36
            spacing: 3
            Repeater {
                model: ["Video", "Project", "Other"]
                delegate: Rectangle {
                    id: chip
                    required property string modelData
                    readonly property bool chosen: root.kind === modelData
                    width: caption.implicitWidth + 20
                    height: 32; radius: 16
                    anchors.verticalCenter: parent.verticalCenter
                    color: Style.alpha(Colors.primary, chosen ? 0.2 : area.containsMouse ? 0.10 : 0)
                    StyledText {
                        id: caption
                        anchors.centerIn: parent
                        text: chip.modelData
                        role: "label"
                        color: chip.chosen ? Colors.primary : Colors.textOnSurfaceVariant
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { root.kind = chip.modelData; body.forceActiveFocus(); }
                    }
                }
            }
        }
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 10
            y: parent.height - 46
            height: 36; radius: 18
            width: action.implicitWidth + 26
            color: Colors.primary
            enabled: word.value.trim() !== "" && !root.readError
            opacity: !enabled ? 0.5 : submit.pressed ? 0.7 : 1
            Row {
                id: action
                anchors.centerIn: parent
                spacing: 6
                StyledText { text: root.editing ? "Save" : "Add"; role: "title"; color: Colors.textOnPrimary }
                Icon { name: "keyboard_return"; size: 17; color: Colors.textOnPrimary; anchors.verticalCenter: parent.verticalCenter }
            }
            MouseArea { id: submit; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.save() }
        }
    }
    Item {
        id: tools
        visible: root.entries.length > 0
        x: 22; y: composer.y + composer.height + 8
        width: parent.width - 44; height: 40
        Icon { name: "search"; size: 19; color: Colors.textOnSurfaceVariant; anchors.verticalCenter: parent.verticalCenter }
        TextInput {
            id: search
            x: 26; width: parent.width - 72; height: parent.height
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            color: Colors.textOnSurface
            font.family: Style.font
            font.pixelSize: Style.textSize("body")
            onTextChanged: typing.restart()
            onAccepted: if (root.matches.length) root.edit(root.matches[0])
            StyledText {
                visible: searchWord.value === ""
                anchors.verticalCenter: parent.verticalCenter
                text: "Search ideas"
                color: Colors.textOnSurfaceVariant
            }
        }
        Composing { id: searchWord; field: search }
        Clickable {
            anchors.right: parent.right
            visible: searchWord.value !== ""
            onClicked: { search.clear(); body.forceActiveFocus(); }
            Icon { name: "close"; size: 16 }
        }
        StyledText {
            visible: searchWord.value === ""
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.entries.length
            color: Colors.textOnSurfaceVariant
            role: "label"
        }
    }
    ListView {
        id: list
        visible: root.entries.length > 0
        x: 16; y: tools.y + tools.height + 3
        width: parent.width - 32
        height: Math.max(0, root.height - y - 44)
        clip: true
        spacing: 6
        boundsBehavior: Flickable.StopAtBounds
        model: root.matches
        delegate: Rectangle {
            id: row
            required property int index
            readonly property var idea: root.matches[index] ?? null
            width: list.width
            height: details.height + 24
            radius: 14
            color: Style.alpha(Colors.primary, idea === root.editing ? 0.16 : hit.containsMouse ? 0.11 : 0.055)
            Column {
                id: details
                x: 14; y: 12
                width: parent.width - 48
                spacing: 5
                Row {
                    spacing: 7
                    Icon {
                        name: row.idea?.kind === "Video" ? "movie" : row.idea?.kind === "Project" ? "folder" : "lightbulb"
                        size: 16
                        color: Colors.primary
                    }
                    StyledText { text: row.idea?.kind ?? ""; role: "label"; color: Colors.primary }
                    StyledText { text: row.idea ? Notes.ago(row.idea.updated) : ""; role: "caption"; color: Colors.textOnSurfaceVariant }
                }
                StyledText {
                    width: parent.width
                    text: row.idea?.text ?? ""
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                }
            }
            Icon {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                name: "edit"; size: 16; color: Colors.textOnSurfaceVariant
                visible: hit.containsMouse
            }
            MouseArea {
                id: hit
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.edit(row.idea)
            }
        }
        Column {
            visible: list.count === 0
            anchors.centerIn: parent
            spacing: 7
            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "search_off"
                size: 34; fill: 0; color: Colors.primary
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "No matching ideas"
                color: Colors.textOnSurfaceVariant
            }
        }
    }
    StyledText {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 14
        role: "caption"
        color: root.readError || root.writeError ? Colors.error : Colors.textOnSurfaceVariant
        text: root.readError ? "Couldn’t read ideas.json. Editing is disabled."
            : root.writeError ? "Couldn’t save. Reopen Ideas to retry."
            : "Enter to save   ·   Shift+Enter for a new line"
    }
}

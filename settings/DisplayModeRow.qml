import QtQuick
import qs.common
import qs.services
import "../services/displays.js" as Dp

// Settings › Displays: a screen's resolution (‹ 1920 × 1200 ›: ‹ a smaller
// size, › a bigger one, through every size it has) or its refresh rate (the
// rates its size has),
// from wlr-randr's list of modes. A change applies at once, like the scale
// (Displays.apply: the bar at the bottom asks to keep it).
// A row of its own (SettingRow kind "custom"): `row` is its Sections data
// (`output`, `what`: "size" or "refresh").
Item {
    id: root

    readonly property bool calm: Style.panelCalm
    property var row
    readonly property string name: row?.output ?? ""
    readonly property bool sizes: (row?.what ?? "") === "size"
    readonly property var o: Displays.byName(name)

    // Smallest first: ‹ smaller, › bigger.
    readonly property var sizeList: (o?.sizes ?? []).slice().sort((a, b) => a.width * a.height - b.width * b.height || a.width - b.width)
    readonly property int sizeAt: sizeList.findIndex(s => s.width === o?.pixelWidth && s.height === o?.pixelHeight)
    readonly property var rates: {
        const list = [];
        for (const m of o?.modes ?? [])
            if (m.width === o.pixelWidth && m.height === o.pixelHeight && !list.some(r => Math.abs(r - m.refresh) < 0.01))
                list.push(m.refresh);
        return list.sort((a, b) => b - a);
    }

    // The refresh for a size: the one in use if it has it, its own, else the highest.
    function refreshFor(s) {
        const modes = (o?.modes ?? []).filter(m => m.width === s.width && m.height === s.height);
        const now = modes.find(m => Math.abs(m.refresh - (o?.refresh ?? 0)) < 0.5);
        const own = modes.find(m => m.preferred);
        return (now ?? own ?? modes.sort((a, b) => b.refresh - a.refresh)[0])?.refresh ?? 60;
    }
    function step(by) {
        const at = Math.max(0, Math.min(sizeList.length - 1, sizeAt + by));
        if (at === sizeAt || sizeList.length === 0)
            return;
        const s = sizeList[at];
        Displays.apply(name, { width: s.width, height: s.height, refresh: refreshFor(s) });
    }

    implicitHeight: Math.max(58, texts.implicitHeight + 24)

    Column {
        id: texts
        anchors.left: parent.left
        anchors.leftMargin: root.calm ? 16 : 18
        anchors.right: controls.left
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        StyledText {
            width: parent.width
            text: root.row?.label ?? ""
            role: "title"
            elide: Text.ElideRight
        }
        StyledText {
            width: parent.width
            text: {
                if (!root.sizes)
                    return "What its size can do";
                const own = root.sizeList.find(s => s.preferred);
                if (root.sizeAt >= 0 && root.sizeList[root.sizeAt].preferred)
                    return "The screen's own (" + root.sizeList.length + " sizes)";
                return own ? "Its own is " + own.width + " × " + own.height : root.sizeList.length + " sizes";
            }
            role: "caption"
            color: Colors.textOnSurfaceVariant
            wrapMode: Text.Wrap
        }
    }

    Item {
        id: controls
        anchors.right: parent.right
        anchors.rightMargin: root.calm ? 16 : 14
        anchors.verticalCenter: parent.verticalCenter
        width: root.sizes ? stepper.width : rateChoice.width
        height: 32

        // ‹ 1920 × 1200 ›
        Row {
            id: stepper
            visible: root.sizes
            spacing: 4

            Repeater {
                model: [-1, 0, 1]

                Item {
                    id: part
                    required property int modelData
                    readonly property bool arrow: modelData !== 0
                    readonly property bool can: !arrow || (modelData < 0 ? root.sizeAt > 0 : root.sizeAt >= 0 && root.sizeAt < root.sizeList.length - 1)
                    width: arrow ? 32 : Math.max(120, value.implicitWidth + 24)
                    height: 32

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        visible: part.arrow
                        color: Style.alpha(Colors.textOnSurface, root.calm ? Style.fill(press.containsMouse && part.can, press.pressed) : (press.containsMouse && part.can ? 0.12 : 0.08))
                        opacity: part.can ? 1 : 0.4
                    }
                    Icon {
                        anchors.centerIn: parent
                        visible: part.arrow
                        name: part.modelData < 0 ? "chevron_left" : "chevron_right"
                        size: root.calm ? Style.iconM : 20
                        color: Colors.textOnSurface
                        opacity: part.can ? 1 : 0.4
                    }
                    StyledText {
                        id: value
                        anchors.centerIn: parent
                        visible: !part.arrow
                        text: root.sizeAt >= 0 ? root.sizeList[root.sizeAt].width + " × " + root.sizeList[root.sizeAt].height
                            : (root.o ? root.o.pixelWidth + " × " + root.o.pixelHeight : "")
                        role: "label"
                        font.features: ({ "tnum": 1 })
                    }
                    MouseArea {
                        id: press
                        anchors.fill: parent
                        enabled: part.arrow && part.can
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.step(part.modelData)
                    }
                }
            }
        }

        Choice {
            id: rateChoice
            visible: !root.sizes
            choices: root.rates.map(r => ({ value: r, label: Dp.hz(r) }))
            value: root.rates.find(r => Math.abs(r - (root.o?.refresh ?? 0)) < 0.5)
            onPicked: v => Displays.apply(root.name, { width: root.o.pixelWidth, height: root.o.pixelHeight, refresh: v })
        }
    }
}

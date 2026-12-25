import QtQuick
import qs.common
import qs.services

// `mine pick`'s list in the launcher (services/LauncherPick.qml has the
// story): LauncherView shows it in place of its results while a script's
// list is up. The lines that match what's typed, best first, in rows like
// the launcher's, with the same sliding selection.
//
//      ├──────────────────────────────────────────────────┤
//      │ ▌ home-5G                                        │ ← selected
//      │  ◉ office                                        │ ← marked (--multi)
//      │  ○ café                                          │
//      ├──────────────────────────────────────────────────┤
//      │ 3 of 120                  Space marks · Enter picks │
//
// The rows are made once (as many as fit): typing or scrolling only
// changes which line each one shows, so a list of 10 000 stays quick.
// ↑↓ / Tab move, Page Up / Page Down, Enter picks (--multi: the marked rows,
// or the selected one), Shift+Enter what's typed. --multi: Space marks the
// row and moves on (Shift+Space types a space), so does Ctrl+click or a tap
// on its ring. A click picks (with --multi: that row and the marked ones).
Item {
    id: root

    // LauncherPick.shown, and what's typed (displayText: an input method's
    // word counts while it's composed).
    property var pick: null
    property string typed: ""
    property bool calm: false

    readonly property int total: pick?.count ?? 0
    readonly property bool multi: pick?.multi ?? false
    readonly property bool icons: (pick?.icons ?? null) !== null
    readonly property int rows: Math.max(3, Math.min(20, pick?.rows || Style.launcherRows))
    readonly property real rowHeight: Style.launcherRowHeight

    // What's found: line numbers, best first.
    property var matches: []
    readonly property int count: matches.length
    // The first row shown, and the selected one (both places in `matches`).
    property int first: 0
    property int selected: 0
    // Marked lines (--multi): line number -> true.
    property var marks: ({})
    property int markCount: 0
    property int markVersion: 0

    // Nothing to show: one quiet row instead.
    readonly property string query: typed.trim()
    readonly property bool hint: count === 0
    readonly property string hintText: total === 0 && query === ""
        ? (pick?.onlyMatch ? "Nothing to pick" : "Type, then press Enter")
        : pick?.onlyMatch ? `Nothing matches “${query}”` : `Enter uses “${query}”`
    readonly property int shownRows: hint ? 1 : Math.min(rows, count)
    readonly property real listTop: 9
    readonly property real listHeight: shownRows * rowHeight
    readonly property bool footer: multi || total > rows
    readonly property real footerHeight: footer ? 36 : 0
    implicitHeight: listTop + listHeight + 8 + footerHeight

    // ---- Finding --------------------------------------------------------------------
    // What was searched last: for which list (its id) and what text.
    property int lastId: -1
    property string lastQuery: ""
    property var lastFound: null

    function refilter() {
        if (!pick) {
            matches = [];
            lastId = -1;
            lastFound = null;
            return;
        }
        // From `typed` itself: `query` may not have caught up yet in here.
        const q = typed.trim().toLowerCase();
        const same = pick.id === lastId;
        if (same && q === lastQuery)
            return;
        // Typing on: only among what the shorter text found.
        const within = same && lastQuery !== "" && q.startsWith(lastQuery) ? lastFound : null;
        const r = LauncherPick.filter(pick, q, within);
        lastId = pick.id;
        lastQuery = q;
        lastFound = r.found;
        matches = r.rows;
        first = 0;
        selected = 0;
    }

    onTypedChanged: refilter()
    onPickChanged: {
        marks = {};
        markCount = 0;
        markVersion++;
        refilter();
    }
    Component.onCompleted: refilter()

    // ---- Moving -----------------------------------------------------------------------
    function move(by) {
        if (count === 0)
            return;
        selected = Math.max(0, Math.min(count - 1, selected + by));
        if (selected < first)
            first = selected;
        else if (selected >= first + rows)
            first = selected - rows + 1;
    }

    // The wheel, a finger: the rows scroll, the selection stays in sight.
    function scrollTo(at) {
        first = Math.max(0, Math.min(count - rows, at));
        selected = Math.max(first, Math.min(first + rows - 1, selected));
    }

    // ---- Marking and picking ----------------------------------------------------------
    function mark(at) {
        const line = matches[at];
        if (line === undefined)
            return;
        if (marks[line]) {
            delete marks[line];
            markCount--;
        } else {
            marks[line] = true;
            markCount++;
        }
        markVersion++;
    }

    function marked() {
        return Object.keys(marks).map(Number).sort((a, b) => a - b);
    }

    // Enter. `useText` (Shift+Enter): what's typed, even with rows found.
    function accept(useText) {
        if (!pick)
            return;
        if (!useText && multi && markCount > 0)
            LauncherPick.choose(marked());
        else if (!useText && count > 0)
            LauncherPick.choose([matches[selected]]);
        else if (!pick.onlyMatch && query !== "")
            LauncherPick.chooseText(typed);
    }

    function clicked(at, ctrl) {
        if (multi && ctrl) {
            mark(at);
            return;
        }
        selected = at;
        if (multi && markCount > 0) {
            if (!marks[matches[at]])
                mark(at);
            LauncherPick.choose(marked());
        } else {
            LauncherPick.choose([matches[at]]);
        }
    }

    // The search field's keys: true when taken.
    function key(event) {
        const ctrl = event.modifiers & Qt.ControlModifier;
        const shift = event.modifiers & Qt.ShiftModifier;
        switch (event.key) {
        case Qt.Key_Down:
        case Qt.Key_Tab:
            move(1);
            return true;
        case Qt.Key_Up:
        case Qt.Key_Backtab:
            move(-1);
            return true;
        case Qt.Key_PageDown:
            move(rows);
            return true;
        case Qt.Key_PageUp:
            move(-rows);
            return true;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            accept(shift);
            return true;
        case Qt.Key_Space:
            if (!multi || shift || ctrl || count === 0)
                return false;
            mark(selected);
            move(1);
            return true;
        case Qt.Key_J:
        case Qt.Key_N:
            if (!ctrl)
                return false;
            move(1);
            return true;
        case Qt.Key_K:
        case Qt.Key_P:
            if (!ctrl)
                return false;
            move(-1);
            return true;
        }
        return false;
    }

    // ---- Drawing --------------------------------------------------------------------------
    Rectangle {
        x: 8
        width: root.width - 16
        height: 1
        color: Style.alpha(Colors.textOnSurface, 0.1)
    }

    Item {
        id: list
        y: root.listTop
        width: root.width
        height: root.listHeight
        clip: true

        // The selection pill slides from row to row.
        Rectangle {
            width: list.width
            height: root.rowHeight
            y: (root.selected - root.first) * root.rowHeight
            visible: !root.hint && root.selected >= root.first && root.selected < root.first + root.rows
            radius: Style.inner(Style.launcherRadius, 8)
            color: root.calm ? Style.alpha(Colors.textOnSurface, Style.fillHover) : Style.alpha(Colors.primary, 0.16)

            Behavior on y {
                NumberAnimation { duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel }
            }
        }

        Repeater {
            model: root.rows

            PickRow {
                required property int index
                readonly property int at: root.first + index
                readonly property int line: at < root.count ? root.matches[at] : -1

                y: index * root.rowHeight
                width: list.width
                visible: line >= 0
                title: line >= 0 ? root.pick?.titles[line] ?? "" : ""
                showIcon: root.icons
                icon: line >= 0 && root.icons ? root.pick?.icons?.[line] ?? "" : ""
                multi: root.multi
                marked: root.markVersion >= 0 && line >= 0 && root.marks[line] === true
                selected: at === root.selected
                calm: root.calm
                onHoveredRow: root.selected = at
                onClicked: ctrl => root.clicked(at, ctrl)
                onMarkClicked: root.mark(at)
            }
        }

        PickRow {
            width: list.width
            visible: root.hint
            hint: true
            hintIcon: root.total === 0 && root.query === "" ? "edit" : root.pick?.onlyMatch ? "search_off" : "keyboard_return"
            title: root.hintText
            calm: root.calm
        }

        // Where you are in a long list.
        Rectangle {
            x: list.width - 5
            width: 3
            radius: 1.5
            visible: root.count > root.rows
            height: Math.max(16, list.height * root.rows / Math.max(1, root.count))
            y: (list.height - height) * root.first / Math.max(1, root.count - root.rows)
            color: Style.alpha(Colors.textOnSurface, 0.22)
        }

        // A wheel or a touchpad: three rows a notch.
        WheelHandler {
            property real rest: 0
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                rest += event.angleDelta.y;
                const by = Math.trunc(rest / 40);
                if (by !== 0) {
                    rest -= by * 40;
                    root.scrollTo(root.first - by);
                }
            }
        }
        // A finger drags the rows.
        DragHandler {
            property int from: 0
            target: null
            xAxis.enabled: false
            acceptedDevices: PointerDevice.TouchScreen
            onActiveChanged: if (active) from = root.first
            onTranslationChanged: if (active) root.scrollTo(from - Math.round(translation.y / root.rowHeight))
        }
    }

    // ---- Under the list: how many, and the keys ---------------------------------------
    Rectangle {
        x: 8
        y: root.listTop + root.listHeight + 8
        width: root.width - 16
        height: 1
        color: Style.alpha(Colors.textOnSurface, 0.1)
        visible: root.footer
    }

    Item {
        y: root.listTop + root.listHeight + 9
        width: root.width
        height: root.footerHeight - 1
        visible: root.footer

        StyledText {
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            text: root.query === "" ? `${root.number(root.total)} to pick from` : `${root.number(root.count)} of ${root.number(root.total)}`
            role: "caption"
            color: Colors.textOnSurfaceVariant
        }
        StyledText {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            visible: root.multi
            text: root.markCount > 0 ? `${root.number(root.markCount)} marked  ·  Enter picks ${root.markCount === 1 ? "it" : "them"}` : "Space marks  ·  Enter picks"
            role: "caption"
            color: Colors.textOnSurfaceVariant
        }
    }

    function number(n) {
        return Number(n).toLocaleString(Qt.locale("en_US"), "f", 0);
    }
}

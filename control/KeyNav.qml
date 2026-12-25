import QtQuick
import qs.common
import qs.services

// The control center with the keys (Style.ccKeyboard): a ring you move
// around. ControlView puts one over its card and hands it every key; the
// window gives it the keyboard when the panel opens.
//   ← → ↑ ↓ or h j k l   the ring goes to the nearest thing that way
//   Tab / Shift+Tab      the next / previous one, in the page's order
//   Enter or Space       what a click does (Wi-Fi flips, a network
//                        joins, Updates opens)
//   Shift+Enter          what a right click does (a round one's other
//                        action or its page, night light's modes…)
//   → or l               on a row with a page (Wi-Fi ›): opens it; in a
//                        row of tiles, on the last one that has a page
//   ← h or Backspace     on a page: back (← first walks left along its row)
//   ← → on a slider      5% (with Shift 1%)
//   Esc                  out of a text field, out of Edit, back, then close
// The ring shows only after a key (the first one just shows it); a click or
// a tap hides it again, like a browser's :focus-visible, so the panel looks
// as it always did to the mouse. A text field keeps every key it uses, and
// an input method's unfinished word all of them: only Esc, Tab and ↑ ↓
// leave it. Ctrl, Alt and Super keys are never ours.
//
// The stops are found by walking the page, so a new button needs nothing:
//  - a MouseArea with the pointing-hand cursor (Clickable, ListItem,
//    Toggle…): Enter emits its clicked(null), so its handler must not need
//    the mouse event (`mouse?.button`);
//  - a TextInput: moving onto it gives it the keyboard;
//  - anything with `navKind`: "tile" (control/Tile.qml), "slider" (the
//    sliders, an app's volume, the song's time) or "skip" (not it, nor
//    anything inside). Those can have navBox (what the ring goes round),
//    navRadius, navInset (the ring on the box's edge, for rows in a list),
//    navActivate(), navAlt(), navHasPage + navOpen(), navRow (→ opens even
//    with something beside it), navStep(by). Children placed by hand give
//    their reading order with navOrder (the tile grid's cells).
// The ring is made a child of the stop's box, so it moves, scrolls and
// slides with it. It sits a little gap outside the box, its corners the
// box's radius plus that gap (concentric); in a list that clips (the
// Wi-Fi networks) it moves in until it fits, onto the box's edge at most.
Item {
    id: root

    // The page shown now: what the keys walk (ControlView).
    property Item scope: null
    // What has the ring (null: nothing yet).
    property Item target: null
    // Since a key was pressed; a click or a tap hides it.
    property bool shown: false
    // What opened the page shown: back on the main page, the ring is there again.
    property Item opener: null
    // A key is doing something right now (so a page that opens was opened by it).
    property bool acting: false

    readonly property real gap: 3
    readonly property real stroke: 2
    // How far out the ring's outer edge is from the box, and the box's radius.
    property real out: gap + stroke
    property real boxRadius: 0

    readonly property Item focusItem: Window.activeFocusItem
    readonly property Item box: target ? boxOf(target) : null
    // A text field that has the keyboard shows it itself (its accent edge).
    readonly property bool ringOn: shown && box !== null && Style.ccKeyboard
        && !(isField(target) && target.activeFocus)

    // ---- Stops ------------------------------------------------------------------------------
    function isField(n) {
        return !!n && typeof n.inputMethodComposing === "boolean" && typeof n.cursorPosition === "number";
    }
    function isButton(n) {
        return n.cursorShape === Qt.PointingHandCursor && typeof n.clicked === "function";
    }
    function kindOf(s) {
        if (typeof s.navKind === "string" && s.navKind !== "")
            return s.navKind;
        return isField(s) ? "field" : "button";
    }
    // What the ring goes round: the field's rounded box around a text field.
    function boxOf(s) {
        if (s.navBox)
            return s.navBox;
        if (isField(s) && s.parent && typeof s.parent.radius === "number" && s.parent.height < s.height + 24)
            return s.parent;
        return s;
    }
    // Its corners: its own, or the hover fill's that covers it, or round
    // for something square.
    function radiusOf(s, b) {
        if (typeof s.navRadius === "number")
            return s.navRadius;
        if (typeof b.radius === "number")
            return b.radius;
        const kids = b.children;
        for (let i = 0; i < kids.length; i++) {
            const k = kids[i];
            if (k !== ring && typeof k.radius === "number" && k.width >= b.width - 1 && k.height >= b.height - 1)
                return k.radius;
        }
        return Math.abs(b.width - b.height) < 2 ? b.width / 2 : Style.radiusS;
    }

    // Every stop on the page, in its order (what Tab follows).
    function collect() {
        const list = [];
        if (scope)
            walk(scope, list);
        return list;
    }
    function walk(n, list) {
        if (!n || n === ring || !n.visible || n.opacity < 0.02 || n.enabled === false)
            return;
        const kind = n.navKind;
        if (kind === "skip")
            return;
        if (typeof kind === "string" && kind !== "") {
            if (n.width > 0 && n.height > 0)
                list.push(n);
            return;
        }
        if (isField(n)) {
            if (!n.readOnly)
                list.push(n);
            return;
        }
        if (isButton(n) && n.width > 1 && n.height > 1)
            list.push(n);
        // Children placed by hand (the tile grid's cells) say their place: navOrder.
        const kids = [];
        let placed = false;
        for (let i = 0; i < n.children.length; i++) {
            kids.push(n.children[i]);
            placed = placed || typeof n.children[i].navOrder === "number";
        }
        if (placed)
            kids.sort((a, b) => (a.navOrder ?? 1e9) - (b.navOrder ?? 1e9));
        for (const k of kids)
            walk(k, list);
    }
    // A stop that went (hidden, or its page changed): the one around it.
    function around(t, list) {
        for (let p = t ? t.parent : null; p; p = p.parent)
            if (list.includes(p))
                return p;
        return null;
    }

    function rectOf(s) {
        const b = boxOf(s);
        const p = b.mapToItem(root, 0, 0);
        return { x: p.x, y: p.y, w: b.width, h: b.height };
    }
    function overlap(a0, a1, b0, b1) {
        return Math.min(a1, b1) - Math.max(a0, b0);
    }
    // The nearest stop that way: the ones straight that way first (those
    // overlapping it across), then by distance (Android's way of weighing
    // it). `beamOnly`: only those straight that way.
    function toward(from, dir, list, beamOnly) {
        const a = rectOf(from);
        const acx = a.x + a.w / 2;
        const acy = a.y + a.h / 2;
        let best = null;
        let bestBeam = false;
        let bestScore = Infinity;
        for (const s of list) {
            if (s === from)
                continue;
            const b = rectOf(s);
            const bcx = b.x + b.w / 2;
            const bcy = b.y + b.h / 2;
            let ok, major, minor, beam;
            if (dir === "down" || dir === "up") {
                ok = dir === "down" ? bcy > acy + 1 && b.y > a.y + 1 : bcy < acy - 1 && b.y < a.y - 1;
                major = dir === "down" ? b.y - (a.y + a.h) : a.y - (b.y + b.h);
                minor = Math.abs(bcx - acx);
                beam = overlap(a.x, a.x + a.w, b.x, b.x + b.w) > 0;
            } else {
                ok = dir === "right" ? bcx > acx + 1 && b.x > a.x + 1 : bcx < acx - 1 && b.x < a.x - 1;
                major = dir === "right" ? b.x - (a.x + a.w) : a.x - (b.x + b.w);
                minor = Math.abs(bcy - acy);
                beam = overlap(a.y, a.y + a.h, b.y, b.y + b.h) > 0;
            }
            if (!ok || (beamOnly && !beam))
                continue;
            major = Math.max(0, major);
            const score = 13 * major * major + minor * minor;
            if ((beam && !bestBeam) || (beam === bestBeam && score < bestScore)) {
                best = s;
                bestBeam = beam;
                bestScore = score;
            }
        }
        return best;
    }
    // Where a page starts: under its header (back, title, switch), else
    // the header's last one (the switch: "Wi-Fi is off").
    function firstOnPage(list) {
        const head = rectOf(list[0]);
        for (const s of list)
            if (rectOf(s).y >= head.y + head.h - 1)
                return s;
        return list[list.length - 1];
    }

    // ---- Moving and doing -----------------------------------------------------------------
    function focusOn(s) {
        if (!s)
            return;
        target = s;
        if (isField(s))
            s.forceActiveFocus();
        else if (!root.activeFocus)
            root.forceActiveFocus();
        place();
    }
    // Into view in the lists that scroll, then the ring's size.
    function place() {
        const s = target;
        if (!s)
            return;
        const b = boxOf(s);
        for (let p = b.parent; p && p !== root.parent; p = p.parent) {
            if (typeof p.contentY !== "number" || !p.contentItem || typeof p.flick !== "function")
                continue;
            const y = b.mapToItem(p.contentItem, 0, 0).y;
            let to = p.contentY;
            if (y < to)
                to = y - 4;
            else if (y + b.height > to + p.height)
                to = y + b.height - p.height + 4;
            p.contentY = Math.max(0, Math.min(Math.max(0, p.contentHeight - p.height), to));
        }
        boxRadius = radiusOf(s, b);
        let room = s.navInset === true ? 0 : gap + stroke;
        for (let p = b.parent; p && p !== root.parent; p = p.parent) {
            if (!p.clip)
                continue;
            const q = b.mapToItem(p, 0, 0);
            room = Math.min(room, q.x, q.y, p.width - q.x - b.width, p.height - q.y - b.height);
            break;
        }
        out = Math.max(0, room);
    }
    function press(s, alt) {
        acting = true;
        if (isField(s))
            s.forceActiveFocus();
        else if (alt)
            typeof s.navAlt === "function" && s.navAlt();
        else if (typeof s.navActivate === "function")
            s.navActivate();
        else if (typeof s.clicked === "function")
            s.clicked(null);
        acting = false;
    }
    function open(s) {
        acting = true;
        s.navOpen();
        acting = false;
    }
    function goBack() {
        acting = true;
        ControlState.page = "main";
        acting = false;
    }
    function leave() {
        if (ControlState.editing)
            ControlState.editing = false;
        else if (ControlState.page !== "main")
            goBack();
        else
            ControlState.close();
    }

    // A key from ControlView; true when it was ours.
    function key(e) {
        if (!Style.ccKeyboard || !ControlState.open)
            return false;
        if (e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            return false;
        const k = e.key;
        const shift = (e.modifiers & Qt.ShiftModifier) !== 0;
        const letter = k === Qt.Key_H || k === Qt.Key_J || k === Qt.Key_K || k === Qt.Key_L;
        const dir = k === Qt.Key_Left || k === Qt.Key_H ? "left" : k === Qt.Key_Right || k === Qt.Key_L ? "right"
            : k === Qt.Key_Up || k === Qt.Key_K ? "up" : k === Qt.Key_Down || k === Qt.Key_J ? "down" : "";
        const tab = k === Qt.Key_Tab || k === Qt.Key_Backtab;
        const backward = k === Qt.Key_Backtab || (k === Qt.Key_Tab && shift);
        const enter = k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space;

        // A text field keeps what it uses.
        const field = isField(focusItem) ? focusItem : null;
        if (field) {
            if (field.inputMethodComposing)
                return false;
            if (k === Qt.Key_Escape) {
                target = field;
                shown = true;
                root.forceActiveFocus();
                place();
                return true;
            }
            if (!tab && k !== Qt.Key_Up && k !== Qt.Key_Down)
                return false;
            target = field;
            shown = true;
        }
        if (letter && shift)
            return false;
        if (k === Qt.Key_Escape) {
            leave();
            return true;
        }
        if (k === Qt.Key_Backspace) {
            if (ControlState.page === "main")
                return false;
            goBack();
            return true;
        }
        if (!dir && !tab && !enter)
            return false;

        const list = collect();
        if (list.length === 0)
            return true;
        if (target && !list.includes(target)) {
            // A text field passes Enter on once it has used it (TextInput
            // does): if that closed it (the Wi-Fi password's Join), this
            // Enter was the field's, not a click on the row around it.
            const used = enter && isField(target);
            target = around(target, list);
            place();
            if (used)
                return true;
        }
        // The first key only shows where the ring is.
        if (!shown || !target) {
            shown = true;
            if (target)
                place();
            else
                focusOn(backward ? list[list.length - 1] : ControlState.page !== "main" ? firstOnPage(list) : list[0]);
            return true;
        }
        if (tab) {
            const i = list.indexOf(target);
            focusOn(list[(i + (backward ? list.length - 1 : 1)) % list.length]);
            return true;
        }
        if (enter) {
            press(target, shift && k !== Qt.Key_Space);
            return true;
        }
        if (kindOf(target) === "slider" && (dir === "left" || dir === "right")) {
            if (typeof target.navStep === "function")
                target.navStep((dir === "left" ? -1 : 1) * (shift ? 0.01 : 0.05));
            return true;
        }
        if (dir === "right" && target.navHasPage === true && typeof target.navOpen === "function"
                && (target.navRow === true || !toward(target, "right", list, true))) {
            open(target);
            return true;
        }
        const onPage = ControlState.page !== "main";
        const next = toward(target, dir, list, dir === "left" && onPage);
        if (next)
            focusOn(next);
        else if (dir === "left" && onPage)
            goBack();
        return true;
    }

    // A new page (or Edit, or out of it): the ring onto it once it's made,
    // if it was showing. Back on the main page: on what opened the page.
    Connections {
        target: ControlState
        function onPageChanged() {
            if (ControlState.page !== "main")
                root.opener = root.acting ? root.target : null;
            root.target = null;
            if (root.shown)
                land.restart();
        }
        function onEditingChanged() {
            root.target = null;
            if (root.shown)
                land.restart();
        }
    }
    Timer {
        id: land
        interval: 60
        property int tries: 0
        onTriggered: {
            const list = root.collect();
            if (list.length === 0) {
                if (++tries < 8)
                    restart();
                return;
            }
            tries = 0;
            if (ControlState.page === "main") {
                root.focusOn(list.includes(root.opener) ? root.opener : list[0]);
                root.opener = null;
            } else {
                root.focusOn(root.firstOnPage(list));
            }
        }
    }

    // A text field that takes the keyboard by itself (the Wi-Fi password)
    // has the ring's place; one that lets it go (it closed: the keyboard
    // falls to nothing, or to the page's Loader) gives it back.
    onFocusItemChanged: {
        if (!Style.ccKeyboard || !ControlState.open)
            return;
        if (isField(focusItem)) {
            for (let p = focusItem.parent; p; p = p.parent)
                if (p === scope) {
                    target = focusItem;
                    break;
                }
            return;
        }
        if (focusItem !== root)
            Qt.callLater(reclaim);
    }
    function reclaim() {
        if (ControlState.open && Style.ccKeyboard && focusItem !== root && !isField(focusItem))
            root.forceActiveFocus();
    }

    // A click or a tap anywhere: the ring goes until the next key. (Only
    // watches: the press still goes to what's under it.)
    PointHandler {
        acceptedButtons: Qt.AllButtons
        onActiveChanged: if (active) root.shown = false
    }

    Rectangle {
        id: ring
        parent: root.box ?? root
        x: -root.out
        y: -root.out
        width: (parent?.width ?? 0) + root.out * 2
        height: (parent?.height ?? 0) + root.out * 2
        radius: root.boxRadius + root.out
        color: "transparent"
        border.width: root.stroke
        border.color: Colors.primary
        visible: root.ringOn
        z: 1000
    }
}

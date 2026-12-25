import QtQuick
import Quickshell
import qs.common
import qs.services

// unikey-wl's typing language as the EN / VI key cap (ImeItem), at the
// start of the tray; OFF while it's turned off. Click: switch English <->
// Vietnamese, like Super+Space (or turn it on again). Right click: its menu
// (ImeMenu).
MouseArea {
    id: root

    readonly property bool off: OsdState.unikeyCap === "OFF"

    // Its tip on the bar (common/Tooltips.qml).
    readonly property string tip: off ? "Typing: off" : OsdState.imeName
    readonly property string tipDetail: (off ? "Click: turn on" : "Click or Super+Space: switch")
        + (OsdState.unikeyApp !== "" ? " · right-click: menu" : "")
    readonly property string tipShortcut: ""
    onContainsMouseChanged: {
        if (containsMouse ? Tooltips.hasTip(root) : Tooltips.hovered === root)
            Tooltips.hover(root, containsMouse);
    }
    onPressed: if (Tooltips.hovered === root || Tooltips.source === root) Tooltips.press(root)

    anchors.verticalCenter: parent?.verticalCenter
    implicitWidth: cap.implicitWidth
    implicitHeight: Style.iconSize
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: mouse => {
        if (mouse.button === Qt.LeftButton)
            OsdState.switchIme();
        else if (OsdState.unikeyApp !== "")
            openMenu();
    }

    // Under the cap, like a tray icon's menu (TrayItem).
    function openMenu() {
        // Its menu is open (or this press just closed it): this click only
        // closes it. Any other shell menu closes first (services/MenuState).
        if (MenuState.owner === root || MenuState.justClosed(root, null)) {
            closeMenu();
            return;
        }
        MenuState.take(root, null);
        OsdState.checkUnikey();
        menu.active = true;
        const win = root.QsWindow.window;
        const r = win.itemRect(root);
        const popup = menu.item;
        popup.anchor.rect.x = r.x;
        popup.anchor.rect.y = 0;
        popup.anchor.rect.width = r.width;
        popup.anchor.rect.height = win.height + 4;
        popup.visible = true;
    }
    function closeMenu() {
        if (menu.item)
            menu.item.visible = false;
        menu.active = false;
        MenuState.release(root);
    }

    ImeItem {
        id: cap
        anchors.centerIn: parent
        code: OsdState.unikeyCap
        scale: root.pressed ? 0.85 : root.containsMouse ? 1.08 : 1

        Behavior on scale {
            NumberAnimation {
                duration: Motion.fast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Motion.fastSpatial
            }
        }
    }

    LazyLoader {
        id: menu

        ImeMenu {
            anchor.window: root.QsWindow.window
            anchor.edges: Edges.Bottom
            anchor.gravity: Edges.Bottom
            onDismissed: root.closeMenu()
        }
    }
}

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// The control center window on one screen. It covers the whole screen
// (see-through) so a click outside closes it, and takes the keyboard while
// open (Esc: out of editing the tiles, back, then close; the Wi-Fi
// password field; with Style.ccKeyboard every key goes to the ring,
// control/KeyNav.qml). shell.qml creates it only while open (ControlState.mapped).
PanelWindow {
    id: root

    required property ShellScreen modelData
    // Once the new window has settled (Settle), so the opening animation
    // doesn't jump over its slow first frames.
    readonly property bool ready: settle.settled
    Settle { id: settle }

    Component.onCompleted: {
        // Style.ccKeyboard: to the control center's ring (control/KeyNav.qml).
        if (Style.ccKeyboard)
            view.takeKeys();
        else
            keys.forceActiveFocus();
    }

    screen: modelData
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    WlrLayershell.namespace: "mine-control-center"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (ControlState.open && !view.deferKeys) || view.keepKeys ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // While open the whole screen takes clicks (outside = close); while
    // shrinking back, clicks already go to your windows.
    mask: ControlState.open ? everything : nothing
    Region { id: everything; item: catcher }
    Region { id: nothing }

    MouseArea {
        id: catcher
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: mouse => {
            // Style.motionFromSource: on the bar's bell, the control center
            // turns into the notification center (MorphSwap).
            if (Style.motionFromSource && mouse.button === Qt.LeftButton
                    && IslandState.spotAt(root.modelData.name, mouse.x, mouse.y) === "notifications") {
                MorphSwap.begin();
                ControlState.close();
                Notifs.setCenter(true);
                MorphSwap.end();
                return;
            }
            ControlState.close();
        }
    }

    Item {
        id: keys
        focus: true
        Keys.onEscapePressed: {
            if (ControlState.editing)
                ControlState.editing = false;
            else if (ControlState.page !== "main")
                ControlState.page = "main";
            else
                ControlState.close();
        }
    }

    ControlView {
        id: view
        anchors.fill: parent
        startWidth: IslandState.rightWidth
        open: root.ready && ControlState.open
        onCoveringChanged: IslandState.controlCovering = covering
        // Back in the island: the window can go.
        onSettledChanged: if (settled && root.ready) ControlState.settled()
    }

    // If this window goes away early, give the bar its island back.
    Component.onDestruction: IslandState.controlCovering = false
}

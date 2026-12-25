import QtQuick
import Quickshell.Services.SystemTray
import qs.common
import qs.services

// The typing language (unikey-wl's EN / VI cap, ImeKey), tray icons
// (Discord, Steam, ...), then a divider. Slides away when there are none.
Reveal {
    anchors.verticalCenter: parent?.verticalCenter
    shown: SystemTray.items.values.length > 0 || OsdState.unikeyCap !== ""

    Row {
        spacing: 10
        leftPadding: 8

        ImeKey { visible: OsdState.unikeyCap !== "" }

        Repeater {
            model: SystemTray.items
            TrayItem {}
        }

        // (In one bar, only the room.)
        Divider { opacity: Style.barJoined ? 0 : 1 }
    }
}

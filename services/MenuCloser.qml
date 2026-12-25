import QtQuick

// Laid over a shell window that takes clicks (the bar, the dock, the desktop
// cards): a press anywhere on it closes the open shell menu
// (services/MenuState.qml), then goes on to whatever is under it.
MouseArea {
    anchors.fill: parent
    z: 1000000
    acceptedButtons: Qt.AllButtons
    onPressed: mouse => {
        MenuState.pressed();
        mouse.accepted = false;
    }
}

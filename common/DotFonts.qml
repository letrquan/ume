pragma Singleton
import QtQuick
import Quickshell

// The dots look's two fonts (Style.skin "dots"), bundled in fonts/ (SIL Open
// Font License, fonts/OFL.txt): Doto for numbers, Space Grotesk for text.
// Only read once that look asks for them.
Singleton {
    readonly property string numbers: doto.name
    readonly property string text: grotesk.name

    FontLoader { id: doto; source: Qt.resolvedUrl("fonts/Doto.ttf") }
    FontLoader { id: grotesk; source: Qt.resolvedUrl("fonts/SpaceGrotesk-Medium.otf") }
}

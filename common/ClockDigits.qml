import QtQuick

// The bar clock's time, HH:MM, exactly as bar/Clock.qml draws it (the same
// font, size, weight, digits and colon colors), for the unlock morph: the
// lock's clock lands as this at the bar clock's spot, and the shell shows it
// there until the bar has come in around it (Style.unlockMorph), so the
// time never jumps between the two.
Row {
    id: root

    property date now: new Date()
    readonly property var dateLocale: Style.clockLocale !== "" ? Qt.locale(Style.clockLocale) : Qt.locale()
    readonly property string time12: dateLocale.toString(now, "hh AP")
    readonly property string hh: Style.clock24h ? Qt.formatTime(now, "HH") : time12.substring(0, 2)
    readonly property string mm: Qt.formatTime(now, "mm")

    property font digitFont
    digitFont.family: Style.font
    digitFont.pixelSize: Style.clockSize
    digitFont.variableAxes: ({ "wght": 700, "ROND": 100 })
    digitFont.features: ({ "tnum": 1 })

    RollingDigit { digit: root.hh[0]; font: root.digitFont }
    RollingDigit { digit: root.hh[1]; font: root.digitFont }
    Text {
        text: ":"
        font: root.digitFont
        color: Style.clockAccent ? Colors.primary : Colors.textOnSurface
        renderType: Text.NativeRendering
    }
    RollingDigit { digit: root.mm[0]; font: root.digitFont }
    RollingDigit { digit: root.mm[1]; font: root.digitFont }
}

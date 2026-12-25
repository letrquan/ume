import QtQuick

// A row of dots, the first part of them lit: a level, how far along a song
// is, a slider (with `knob`, a round one that sits on the dots). Upright with
// `vertical`, from the bottom. One small shader on one rectangle, so a new
// value is a couple of numbers to the GPU; and since a value is rounded to
// whole dots, nothing is drawn again until a dot really changes.
ShaderEffect {
    id: root

    property real value: 0              // 0-1
    property bool vertical: false
    property real spacing: 8            // wished-for distance between dots
    property real dot: 2.5              // radius, lit
    property real dotOff: dot * 0.8
    property real knob: 0               // radius, 0 = none
    property color on: Colors.textOnSurface
    property color off: Style.dotOff

    readonly property real level: Math.max(0, Math.min(1, isNaN(value) ? 0 : value))
    readonly property real length: vertical ? height : width
    // The knob needs its own radius of room at both ends.
    readonly property real inset: Math.max(knob, dot + 0.5)
    readonly property int steps: Math.max(1, Math.round((length - 2 * inset) / spacing))
    readonly property int step: Math.round(level * steps)

    // What the shader reads (a bool or an int wouldn't get there).
    readonly property real upright: vertical ? 1 : 0
    readonly property real count: steps + 1
    readonly property real pitch: (length - 2 * inset) / steps
    readonly property real first: inset
    // (A level of nothing lights nothing; the smallest one lights a dot.)
    readonly property real lit: level <= 0 ? 0 : level >= 1 ? count : Math.max(1, knob > 0 ? step : Math.round(level * count))
    readonly property vector2d itemSize: Qt.vector2d(width, height)
    readonly property real onRadius: dot
    readonly property real offRadius: dotOff
    readonly property real knobAt: first + step * pitch
    readonly property real knobRadius: knob
    readonly property color onColor: on
    readonly property color offColor: off

    implicitWidth: vertical ? Math.max(knob, dot) * 2 + 2 : 200
    implicitHeight: vertical ? 200 : Math.max(knob, dot) * 2 + 2
    supportsAtlasTextures: false
    fragmentShader: Qt.resolvedUrl("shaders/dotrow.frag.qsb")
}

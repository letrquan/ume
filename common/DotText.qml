import QtQuick

// A number (or a short word) of the dots look. Big ones, there to be looked
// at (the clocks, the day of the month), are in dots: Doto, round dots, drawn
// as curves (the glyph cache runs neighbouring dots together at that size).
// Small ones, there to be read (levels, percents, counts), are plain text:
// at that size the dots run into each other. `px` is the size in dots; the
// text is scaled so its digits are about as tall.
Text {
    property real px: 26
    property bool dotted: px >= Style.dotMinSize
    // Doto keeps a dot's room on the right of every letter: with `centred`
    // there's as much on the left, so the middle of the item is the middle
    // of what you see.
    property bool centred: false
    leftPadding: centred && dotted ? px * 0.1 : 0

    textFormat: Text.PlainText
    color: Colors.textOnSurface
    font.family: dotted ? Style.dotFont : Style.font
    font.pixelSize: dotted ? px : Math.max(13, Math.round(px * 0.66))
    font.weight: dotted ? Font.Normal : Font.Medium
    font.variableAxes: dotted ? ({ "ROND": 100, "wght": px > 60 ? 800 : 900 }) : ({})
    font.features: ({ "tnum": 1 })
    verticalAlignment: Text.AlignVCenter
    renderType: dotted && px > 60 ? Text.CurveRendering : Text.NativeRendering
}

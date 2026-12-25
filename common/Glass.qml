import QtQuick

// Frosted glass: a see-through tint, a thin light edge and soft light on the
// top half, like light on curved glass. mango blurs what is behind it.
// Used by the islands, the OSD and every panel, so they always match.
//
// "liquid" glass (Style.glassStyle) adds the light on the edge itself
// (shaders/glassrim.frag): a rim that is bright where the edge faces the
// light and glints on the far side, a glow just inside the lit edge and a
// little shade inside the bottom one. It stays inside the pane: a shadow
// outside would get blurred by mango into a smudge around it.
Rectangle {
    id: glass

    radius: Style.islandRadius
    color: solid ? Style.pane(Style.islandOpacity) : Style.alpha(Colors.surfaceContainer, Style.islandOpacity)
    // Style.surfaceStyle "solid": the near-black pane, no light on it and a
    // fainter edge (the lock's frosted panes stay glass: lock/Frosted.qml).
    property bool solid: Style.solid
    // The edge light (Style.glassStyle "liquid"); a test can set it per pane.
    property bool liquid: Style.glassStyle === "liquid"
    // How much of it shows, 0-1 (a card growing out of a group in one bar
    // gets it on the way, MorphCard).
    property real rimScale: 1
    // The soft light on the top half (off on a near-black island).
    property bool sheen: true

    border.color: solid ? Style.paneBorder : liquid ? Style.glassBorder : Style.islandBorder
    border.width: Style.islandBorderWidth

    Rectangle {
        anchors.fill: parent
        anchors.margins: glass.border.width
        radius: Math.max(0, glass.radius - glass.border.width)
        visible: glass.sheen && !glass.solid && Style.islandSheen > 0
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, Style.islandSheen) }
            GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0) }
        }
    }

    Loader {
        anchors.fill: parent
        active: glass.liquid && !glass.solid && glass.rimScale > 0
        sourceComponent: ShaderEffect {
            visible: width > 0 && height > 0

            readonly property vector2d itemSize: Qt.vector2d(width, height)
            readonly property real radius: glass.radius
            readonly property vector2d light: Qt.vector2d(-Math.sin(Style.glassLightAngle * Math.PI / 180), -Math.cos(Style.glassLightAngle * Math.PI / 180))
            readonly property real rimWidth: Style.glassRimWidth
            readonly property real rim: Style.glassRim * glass.rimScale
            readonly property real rimBack: Style.glassRimBack * glass.rimScale
            readonly property real glow: Style.glassGlow * glass.rimScale
            readonly property real glowDepth: Style.glassGlowDepth
            readonly property real shade: Style.glassShade * glass.rimScale
            readonly property real shadeDepth: Style.glassShadeDepth
            readonly property real edge: Style.glassEdge * glass.rimScale
            readonly property real edgeDepth: Style.glassEdgeDepth

            fragmentShader: Qt.resolvedUrl("shaders/glassrim.frag.qsb")
        }
    }
}

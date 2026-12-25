import QtQuick
import qs.common

// The middle island and a live activity's drop as one shape of "water"
// (common/shaders/goo.frag): two rounded boxes melted together by a
// smooth minimum, so a bridge runs between them while the drop pulls out
// or merges back, and snaps. Also the island stretched down while it's
// pulled (bar/IslandGestures.qml). It's only on screen while one of those
// moves; the rest of the time the islands draw their own plain glass,
// which this copies: the near-black island (Style.barIslandDark) with its
// edge line, flat Glass with its soft light on top, or a group's pill.
// Liquid glass's edge light isn't drawn while it moves.
//
// Give it the boxes in its own coordinates (it covers both, plus a little
// room for the bridge): boxA the island, boxB the drop (zero size: none).
ShaderEffect {
    id: root

    // The island whose look it copies.
    required property Item island

    property rect a: Qt.rect(0, 0, 0, 0)
    property real radiusA: Style.islandRadius
    property rect b: Qt.rect(0, 0, 0, 0)
    property real radiusB: Style.islandRadius
    // How far the two melt into each other, px (0: plain union).
    property real blend: 0

    // ---- The look: the same as the island's ----------------------------------------------------
    readonly property bool dark: island?.dark ?? false
    readonly property bool glass: !dark && (!Style.barJoined || (island?.keepGlass ?? false))
    readonly property bool group: !dark && !glass && Style.barJoined && Style.barGroups
    readonly property color fill: dark ? Style.barIslandFill
        : glass ? Style.pane(Style.islandOpacity)
        : group ? Style.alpha(Colors.textOnSurface, Style.barGroupTint) : "transparent"
    readonly property color edge: dark ? Style.barIslandEdge
        : glass ? (Style.glassStyle === "liquid" ? Style.glassBorder : Style.islandBorder) : "transparent"
    // In a window of its own over the bar (bar/IslandPeek.qml): the colors
    // laid over the bar's glass already, as they show on the bar (mango
    // blurs only the wallpaper behind that window). Same as a card growing
    // out of the island (MorphCard).
    property bool overBar: false
    function over(c) {
        if (!overBar || !Style.barJoined || c.a <= 0)
            return c;
        const base = Colors.surfaceContainer;
        const under = Style.barOpacity;
        const k = c.a;
        const fa = Math.max(0.001, k + under * (1 - k));
        return Qt.rgba((k * c.r + under * (1 - k) * base.r) / fa, (k * c.g + under * (1 - k) * base.g) / fa,
                       (k * c.b + under * (1 - k) * base.b) / fa, fa);
    }

    function premultiplied(c) {
        return Qt.vector4d(c.r * c.a, c.g * c.a, c.b * c.a, c.a);
    }

    // What the shader reads.
    readonly property vector2d itemSize: Qt.vector2d(width, height)
    readonly property rect boxA: a
    readonly property rect boxB: b
    readonly property vector4d fillPm: premultiplied(over(fill))
    readonly property real borderWidth: dark ? 1 : glass ? Style.islandBorderWidth : 0
    readonly property vector4d borderPm: premultiplied(over(edge))
    readonly property real sheen: glass && Style.islandSheen > 0 ? Style.islandSheen : 0
    readonly property real sheenTop: a.y + borderWidth
    readonly property real sheenHeight: a.height - 2 * borderWidth

    fragmentShader: Qt.resolvedUrl("../common/shaders/goo.frag.qsb")
}

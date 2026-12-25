import QtQuick
import qs.common

// A card of the dots look: one flat near-black shape with a hairline edge.
// No shadow, no gradient, nothing behind it to blend with.
Rectangle {
    radius: 28
    color: Colors.surfaceContainerLowest
    border.width: 1
    border.color: "#1f1f1f"
}

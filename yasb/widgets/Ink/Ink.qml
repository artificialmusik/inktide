import QtQuick
import QtQuick.Shapes

// One black shape hanging from the edge above it: inward curves where it joins, round at the foot.
// `width` includes the two inward curves.
Shape {
    id: ink

    property real fillet: 18
    property real foot: 28
    property color tint: "#CC0A0A0B"

    readonly property real f: Math.min(fillet, height / 2, width / 4)
    readonly property real r: Math.max(0, Math.min(foot, height - f, (width - 2 * f) / 2))

    // Mirrored for a bar along the bottom: it joins the edge below it
    property bool flipped: false
    transform: Scale { origin.y: ink.height / 2; yScale: ink.flipped ? -1 : 1 }

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: ink.tint
        strokeWidth: -1
        startX: 0
        startY: 0
        PathQuad { x: ink.f; y: ink.f; controlX: ink.f; controlY: 0 }
        PathLine { x: ink.f; y: ink.height - ink.r }
        PathQuad { x: ink.f + ink.r; y: ink.height; controlX: ink.f; controlY: ink.height }
        PathLine { x: ink.width - ink.f - ink.r; y: ink.height }
        PathQuad { x: ink.width - ink.f; y: ink.height - ink.r; controlX: ink.width - ink.f; controlY: ink.height }
        PathLine { x: ink.width - ink.f; y: ink.f }
        PathQuad { x: ink.width; y: 0; controlX: ink.width - ink.f; controlY: 0 }
        PathLine { x: 0; y: 0 }
    }
}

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

    // The faster it grows, the further the foot hangs; it stays inside the shape's own box
    property bool liquid: true
    property real sag: 0
    property real grownFrom: 0
    readonly property real base: height - Math.max(0, Math.min(sag, r))
    onHeightChanged: {
        const grew = height - grownFrom
        grownFrom = height
        if (liquid && grew > 0) {
            settle.stop()
            sag = Math.min(22, sag * 0.6 + grew * 0.4)
            settle.start()
        }
    }
    SpringAnimation { id: settle; target: ink; property: "sag"; to: 0; spring: 2.4; damping: 0.14; epsilon: 0.2 }

    ShapePath {
        fillColor: ink.tint
        strokeWidth: -1
        startX: 0
        startY: 0
        PathQuad { x: ink.f; y: ink.f; controlX: ink.f; controlY: 0 }
        PathLine { x: ink.f; y: ink.base - ink.r }
        PathQuad { x: ink.f + ink.r; y: ink.base; controlX: ink.f; controlY: ink.base }
        PathCubic {
            x: ink.width - ink.f - ink.r; y: ink.base
            control1X: ink.width * 0.36; control1Y: ink.base + ink.sag * 0.8
            control2X: ink.width * 0.70; control2Y: ink.base + ink.sag * 1.8
        }
        PathQuad { x: ink.width - ink.f; y: ink.base - ink.r; controlX: ink.width - ink.f; controlY: ink.base }
        PathLine { x: ink.width - ink.f; y: ink.f }
        PathQuad { x: ink.width; y: 0; controlX: ink.width - ink.f; controlY: 0 }
        PathLine { x: 0; y: 0 }
    }
}

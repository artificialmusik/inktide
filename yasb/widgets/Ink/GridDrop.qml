import QtQuick

// A highlight that flows around a grid to whatever is chosen: its front edges run ahead.
Rectangle {
    id: drop

    property Item target: null      // shares this one's parent coordinates
    property Item was: null
    property real t: 1
    property real fromLeft: 0
    property real fromRight: 0
    property real fromTop: 0
    property real fromBottom: 0
    property bool rightward: true
    property bool downward: true

    function ease(v) { const k = 1 - Math.max(0, Math.min(1, v)); return 1 - k * k * k }
    // The edge in front arrives in under half the time
    function reach(from, to, leads) { return from + (to - from) * ease(leads ? t / 0.45 : t) }

    readonly property real x0: target ? reach(fromLeft, target.x, !rightward) : 0
    readonly property real x1: target ? reach(fromRight, target.x + target.width, rightward) : 0
    readonly property real y0: target ? reach(fromTop, target.y, !downward) : 0
    readonly property real y1: target ? reach(fromBottom, target.y + target.height, downward) : 0

    onTargetChanged: {
        flow.stop()
        if (target && was && was !== target) {
            fromLeft = was.x
            fromRight = was.x + was.width
            fromTop = was.y
            fromBottom = was.y + was.height
            rightward = target.x > fromLeft
            downward = target.y > fromTop
            flow.start()
        } else {
            t = 1
        }
        was = target
    }
    NumberAnimation { id: flow; target: drop; property: "t"; from: 0; to: 1; duration: 340 }

    visible: target !== null
    x: x0
    y: y0
    width: x1 - x0
    height: y1 - y0
}

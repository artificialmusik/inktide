import QtQuick

// A highlight that flows to whatever is chosen: its front edge runs ahead and the back catches up.
Rectangle {
    id: drop

    property Item target: null      // a sibling's child, or anything sharing this one's coordinates
    property bool vertical: false

    property Item was: null
    property real t: 1
    property real from0: 0
    property real from1: 0
    property bool forward: true

    readonly property real to0: target ? (vertical ? target.y : target.x) : 0
    readonly property real to1: to0 + (target ? (vertical ? target.height : target.width) : 0)
    function ease(v) { const k = 1 - Math.max(0, Math.min(1, v)); return 1 - k * k * k }
    readonly property real edge0: from0 + (to0 - from0) * ease(forward ? t : t / 0.45)
    readonly property real edge1: from1 + (to1 - from1) * ease(forward ? t / 0.45 : t)

    onTargetChanged: {
        flow.stop()
        if (target && was && was !== target) {
            from0 = vertical ? was.y : was.x
            from1 = from0 + (vertical ? was.height : was.width)
            forward = (vertical ? target.y : target.x) > from0
            flow.start()
        } else {
            t = 1
        }
        was = target
    }
    NumberAnimation { id: flow; target: drop; property: "t"; from: 0; to: 1; duration: 340 }

    visible: target !== null
    x: vertical ? 0 : edge0
    y: vertical ? edge0 : 0
    width: vertical ? (parent?.width ?? 0) : edge1 - edge0
    height: vertical ? edge1 - edge0 : (parent?.height ?? 0)
    radius: Math.min(width, height) / 2
}

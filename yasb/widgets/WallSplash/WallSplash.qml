pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

// A new wallpaper thrown onto the desktop: it bursts out from where it was picked, with
// droplets and ripples, then bounces into place. It sits above the wallpaper and below every
// other window, takes no clicks, and is gone once the real wallpaper has been set under it.
Window {
    id: splash

    property string path: ""
    property rect area
    property point origin: Qt.point(area.width / 2, area.height / 2)
    property bool melts: false      // fade away at the end, into something that moves
    signal covered      // the screen is full: set the real wallpaper now
    signal finished

    x: area.x
    y: area.y
    width: area.width
    height: area.height
    color: "transparent"
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnBottomHint | Qt.WindowTransparentForInput
        | Qt.WindowDoesNotAcceptFocus | Qt.NoDropShadowWindowHint

    property real t: 0
    readonly property real dpr: Screen.devicePixelRatio
    // Far enough to pass the furthest corner even where the edge dips in
    readonly property real far: 1.25 * Math.max(
        Math.hypot(origin.x, origin.y), Math.hypot(width - origin.x, origin.y),
        Math.hypot(origin.x, height - origin.y), Math.hypot(width - origin.x, height - origin.y))
    readonly property var phase: [Math.random() * 6.3, Math.random() * 6.3, Math.random() * 6.3]
    readonly property var drops: Array.from({ length: 24 }, () => ({
        angle: Math.random() * 6.283, reach: 1.12 + Math.random() * 0.45, size: 7 + Math.random() * 26
    }))
    readonly property real spread: 1 - Math.pow(1 - t, 2.6)

    function blob(grow) {
        const r = far * spread * grow, loose = 1 - t * 0.75
        let d = ""
        for (let i = 0; i <= 140; ++i) {
            const a = i / 140 * Math.PI * 2
            const wob = 0.11 * Math.sin(5 * a + phase[0] + t * 3) + 0.07 * Math.sin(11 * a + phase[1] - t * 5)
                + 0.035 * Math.sin(23 * a + phase[2])
            const e = r * (1 + wob * loose)
            d += (i ? " L " : "M ") + (origin.x + Math.cos(a) * e).toFixed(1) + " " + (origin.y + Math.sin(a) * e).toFixed(1)
        }
        return d + " Z"
    }
    function thrown() {
        let d = ""
        for (const p of drops) {
            const size = p.size * Math.max(0, 1 - t) * 1.5
            if (size < 2)
                continue
            const out = far * Math.min(1, spread * p.reach)
            const cx = origin.x + Math.cos(p.angle) * out, cy = origin.y + Math.sin(p.angle) * out + 220 * t * t
            // two arcs make a circle, turning the same way as the blob so they never cut holes in it
            d += " M " + (cx + size) + " " + cy
                + " A " + size + " " + size + " 0 1 1 " + (cx - size) + " " + cy
                + " A " + size + " " + size + " 0 1 1 " + (cx + size) + " " + cy + " Z"
        }
        return d
    }

    Image {
        id: picture
        width: splash.width
        height: splash.height
        visible: false
        layer.enabled: true
        layer.textureSize: Qt.size(Math.round(splash.width * splash.dpr), Math.round(splash.height * splash.dpr))
        source: "file:///" + splash.path.replace(/\\/g, "/")
        fillMode: Image.PreserveAspectCrop
        clip: true
        asynchronous: true
        onStatusChanged: {
            if (status === Image.Ready)
                run.start()
            else if (status === Image.Error) {
                splash.covered()
                splash.finished()
            }
        }
    }

    Item {
        id: stage
        anchors.fill: parent

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            // ripple running ahead of the edge
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(1, 1, 1, 0.3 * (1 - splash.t))
                strokeWidth: 5
                PathSvg { path: splash.blob(1.09) }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(0, 0, 0, 0.35 * (1 - splash.t))
                strokeWidth: 34 * (1 - splash.t) + 1
                PathSvg { path: splash.blob(1.015) }
            }
            ShapePath {
                fillRule: ShapePath.WindingFill
                fillItem: picture
                fillColor: "black"
                strokeColor: Qt.rgba(1, 1, 1, 0.9 * (1 - splash.t * splash.t))
                strokeWidth: 9 * (1 - splash.t) + 1
                PathSvg { path: splash.blob(1) + splash.thrown() }
            }
        }
    }

    SequentialAnimation {
        id: run
        ScriptAction { script: splash.visible = true }
        PauseAnimation { duration: 30 }
        NumberAnimation { target: splash; property: "t"; from: 0; to: 1; duration: 850 }
        ScriptAction { script: splash.covered() }
        NumberAnimation { target: stage; property: "scale"; to: 1.045; duration: 90; easing.type: Easing.OutQuad }
        NumberAnimation { target: stage; property: "scale"; to: 1; duration: 700; easing.type: Easing.OutElastic; easing.amplitude: 1.2; easing.period: 0.4 }
        // time for the wallpaper underneath to be in place
        PauseAnimation { duration: splash.melts ? 1500 : 700 }
        NumberAnimation { target: stage; property: "opacity"; to: splash.melts ? 0 : 1; duration: splash.melts ? 600 : 0 }
        ScriptAction { script: splash.finished() }
    }
}

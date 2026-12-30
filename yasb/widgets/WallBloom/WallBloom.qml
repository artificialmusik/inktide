pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Yasb
import Yasb.Bar
import Yasb.Common

// A full-screen fan of wallpapers that rides with the cursor: move and it follows, scroll (or
// arrows) to turn to the next picture, click to use the wide one. Right-click or Esc closes.
// Layout after skwd-wall / Elegante.
PopupWindow {
    id: fan

    required property var theme
    property var images: []
    signal picked(string path)
    signal studio        // open Frame, to manage live wallpapers

    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.NoDropShadowWindowHint

    property real hubX: width * 0.7
    property real hubY: height * 0.55
    // Which way the wide wedge points: toward the roomier side. The middle band keeps the last one.
    property real facing: 180
    Behavior on facing { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
    Behavior on hubX { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    Behavior on hubY { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    function follow(px, py) {
        hubX = px
        hubY = py
        if (px > width * 0.6)
            facing = 180
        else if (px < width * 0.4)
            facing = 0
    }
    property int want: 0               // the wallpaper asked for; keeps counting round
    property real at: want             // where the fan is now, easing toward it
    Behavior on at { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
    property real reveal: 0
    Behavior on reveal { NumberAnimation { duration: 520; easing.type: Easing.OutCubic } }

    readonly property int count: images.length
    readonly property int chosen: count ? ((want % count) + count) % count : 0
    readonly property real wide: 160   // degrees the chosen wedge takes
    readonly property real thin: count > 1 ? (360 - wide) / count : 0

    // Degrees each wedge starts and spans, for the fan's present position
    readonly property var wedges: {
        const n = count
        if (!n)
            return []
        const low = Math.floor(at), t = at - low
        const spans = []
        for (let i = 0; i < n; ++i) {
            let d = ((i - at) % n + n) % n
            d = Math.min(d, n - d)
            spans.push(thin + (wide - thin) * Math.max(0, 1 - d))
        }
        // Keep the chosen wedge's middle pointing left as the fan turns
        const a = ((low % n) + n) % n, b = (a + 1) % n
        const starts = new Array(n)
        let turn = 0
        for (let k = 0; k < n; ++k) {
            const i = (a + k) % n
            starts[i] = turn
            turn += spans[i]
        }
        const middle = (1 - t) * (starts[a] + spans[a] / 2) + t * (n > 1 ? starts[b] + spans[b] / 2 : starts[a] + spans[a] / 2)
        const shift = facing - middle - (1 - reveal) * 90
        return spans.map((span, i) => ({ from: starts[i] + shift, span: span }))
    }

    function outline(w) {
        const reach = (width + height) * 1.5
        let path = "M " + hubX + " " + hubY
        const steps = Math.max(1, Math.ceil(w.span / 30))
        for (let s = 0; s <= steps; ++s) {
            const a = (w.from + w.span * s / steps) * Math.PI / 180
            path += " L " + (hubX + Math.cos(a) * reach) + " " + (hubY + Math.sin(a) * reach)
        }
        return path + " Z"
    }
    function under(x, y) {
        let a = Math.atan2(y - hubY, x - hubX) * 180 / Math.PI
        return wedges.findIndex(w => (((a - w.from) % 360) + 360) % 360 < w.span)
    }
    function turnTo(i) {
        let d = ((i - chosen) % count + count) % count
        if (d > count / 2)
            d -= count
        want += d
    }
    function choose() {
        if (count)
            picked(images[chosen].path)
        shut()
    }
    function open(list, current, screenX, screenY, w, h) {
        images = list
        x = screenX
        y = screenY
        width = w
        height = h
        follow(w * 0.7, h * 0.55)
        const i = list.findIndex(image => String(image.path) === String(current))
        want = Math.max(0, i)
        reveal = 0
        show()
        requestActivate()
        reveal = 1
    }
    function shut() {
        hide()
        images = []        // let the pictures go
    }

    Rectangle { anchors.fill: parent; color: fan.theme.colors.background }

    // One picture per wallpaper, cut to the screen's shape, at half size
    Repeater {
        id: pictures
        model: fan.images
        Item {
            id: cut
            required property var modelData
            width: Math.ceil(fan.width / 2)
            height: Math.ceil(fan.height / 2)
            visible: false
            layer.enabled: true
            layer.textureSize: Qt.size(width, height)
            Image {
                anchors.fill: parent
                source: "file:///" + String(cut.modelData.path).replace(/\\/g, "/")
                sourceSize: Qt.size(width * 2, height * 2)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                clip: true
            }
        }
    }

    Item {
        anchors.fill: parent
        opacity: fan.reveal

        Repeater {
            model: pictures.count
            Shape {
                id: wedge
                required property int index
                readonly property var w: fan.wedges[index] ?? ({ from: 0, span: 0 })
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: fan.chosen === wedge.index ? 3 : 1.5
                    strokeColor: fan.chosen === wedge.index ? fan.theme.colors.accent : Qt.alpha("#FFFFFF", 0.35)
                    fillColor: fan.theme.colors.card
                    fillItem: pictures.itemAt(wedge.index)
                    // Half-size pictures, and the fill is measured in screen pixels
                    fillTransform: PlanarTransform.fromScale(2 * wedge.Screen.devicePixelRatio, 2 * wedge.Screen.devicePixelRatio)
                    PathSvg { path: fan.outline(wedge.w) }
                }
            }
        }

        Item {
            id: keys
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: fan.shut()
            Keys.onPressed: event => { if (event.key === Qt.Key_F) { fan.shut(); fan.studio() } }
            Keys.onReturnPressed: fan.choose()
            Keys.onSpacePressed: fan.choose()
            Keys.onUpPressed: fan.want--
            Keys.onLeftPressed: fan.want--
            Keys.onDownPressed: fan.want++
            Keys.onRightPressed: fan.want++

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                hoverEnabled: true
                cursorShape: Qt.BlankCursor
                onPositionChanged: mouse => fan.follow(mouse.x, mouse.y)
                onClicked: mouse => mouse.button === Qt.RightButton ? fan.shut() : fan.choose()
                onWheel: wheel => fan.want += wheel.angleDelta.y > 0 ? -1 : 1
            }
        }

        // The hub
        Rectangle {
            x: fan.hubX - width / 2
            y: fan.hubY - height / 2
            width: 92
            height: 92
            radius: 46
            color: Qt.alpha(fan.theme.colors.background, 0.9)
            border.width: 2
            border.color: fan.theme.colors.accent
            Column {
                anchors.centerIn: parent
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: String(fan.chosen + 1).padStart(2, "0"); color: fan.theme.colors.text; font.family: fan.theme.popup.font.family; font.pixelSize: 26; font.weight: 700 }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: fan.images[fan.chosen]?.live ? "\u25cf LIVE" : "of " + fan.count; color: fan.theme.colors.textSecondary; font.family: fan.theme.popup.font.family; font.pixelSize: 11 }
            }
        }

        // Sits above the fan's own pointer area, so the pointer shows while it is over this
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 100
            width: 160
            height: 38
            radius: 19
            color: go.containsMouse ? fan.theme.colors.accent : Qt.alpha(fan.theme.colors.background, 0.9)
            border.width: 2
            border.color: fan.theme.colors.accent
            Text {
                anchors.centerIn: parent
                text: "Open Frame  (F)"
                color: go.containsMouse ? fan.theme.colors.textOnAccent : fan.theme.colors.text
                font.family: fan.theme.popup.font.family
                font.pixelSize: 13
            }
            MouseArea {
                id: go
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { fan.shut(); fan.studio() }
            }
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 56
            width: hint.implicitWidth + 36
            height: 34
            radius: 17
            color: Qt.alpha(fan.theme.colors.background, 0.8)
            Text {
                id: hint
                anchors.centerIn: parent
                text: "Move the cursor, scroll to change  \u00b7  click to use it  \u00b7  Esc or right-click to close"
                color: fan.theme.colors.text
                font.family: fan.theme.popup.font.family
                font.pixelSize: 12
            }
        }
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Yasb
import Yasb.Bar

// Volume sliders that flow out of the right edge of the screen. Rest the pointer on the
// middle of that edge to open them; they also show for a moment when the volume changes.
// Takes no room on the bar.
Item {
    id: root

    required property BarBase bar
    readonly property var theme: bar.theme
    readonly property string exe: "{{HOME_FWD}}/.config/yasb/yasb-panel.exe"
    readonly property string query: "{{HOME_FWD}}/.config/yasb/yasb-query.exe"

    readonly property real panelWidth: 184
    readonly property real panelHeight: 320
    readonly property real fillet: 22

    property var mix: ({ outputs: [] })
    readonly property var chat: (mix.outputs ?? []).find(device => device.chat) ?? null
    property bool wanted: false
    property real reveal: wanted ? 1 : 0
    property bool ready: false
    property bool dragging: false

    implicitWidth: 0
    implicitHeight: 28

    Behavior on reveal { NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }

    AudioOutput {
        id: out
        onVolumeChanged: root.flash()
    }
    AudioInput { id: mic }

    // The first readings arrive as changes; they are not news
    Timer { interval: 4000; running: true; onTriggered: root.ready = true }

    Process {
        id: reader
        command: [root.query, "audio"]
        format: "json"
        interval: root.wanted ? 1500 : 0
        onFinished: if (data?.outputs && !root.dragging) root.mix = data
    }

    Process {
        id: check
        command: [root.query, "fullscreen"]
        format: "json"
        onFinished: if (!data?.fullscreen) root.open()
    }

    Process { id: sender }

    function open() {
        wanted = true
        reader.run()
    }

    // Shown briefly after a volume key or wheel, but never over a full-screen game
    function flash() {
        if (!ready || dragging)
            return
        if (!wanted)
            check.run()
        hide.restart()
    }

    Timer { id: dwell; interval: 250; onTriggered: check.run() }
    Timer {
        id: hide
        interval: 1400
        onTriggered: {
            if (!over.hovered && !root.dragging)
                root.wanted = false
        }
    }

    component Slider: Item {
        id: slider

        property string glyph
        property string label
        property int level: 0
        property bool muted: false
        property int held: -1
        readonly property int shownLevel: held >= 0 ? held : level
        signal moved(int to)
        signal mute

        width: 40
        height: 270

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: `${slider.shownLevel}`
            color: root.theme.colors.textSecondary
            font.family: root.theme.popup.font.family
            font.pixelSize: 11
        }
        Rectangle {
            id: track
            y: 22
            anchors.horizontalCenter: parent.horizontalCenter
            width: 30
            height: 190
            radius: 15
            color: root.theme.colors.control
            clip: true

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: Math.max(slider.muted || slider.shownLevel === 0 ? 0 : width, parent.height * slider.shownLevel / 100)
                radius: 15
                gradient: Gradient {
                    GradientStop { position: 0; color: root.theme.colors.warning }
                    GradientStop { position: 0.45; color: root.theme.colors.accent }
                    GradientStop { position: 1; color: Qt.darker(root.theme.colors.accent, 1.8) }
                }
                Behavior on height { enabled: slider.held < 0; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            }

            MouseArea {
                anchors.fill: parent
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                function set(y) {
                    slider.held = Math.round(100 * Math.max(0, Math.min(1, 1 - y / height)))
                }
                onPressed: mouse => { root.dragging = true; set(mouse.y) }
                onPositionChanged: mouse => set(mouse.y)
                onReleased: {
                    slider.moved(slider.held)
                    slider.held = -1
                    root.dragging = false
                }
                onCanceled: { slider.held = -1; root.dragging = false }
                onWheel: wheel => slider.moved(Math.max(0, Math.min(100, slider.level + (wheel.angleDelta.y > 0 ? 2 : -2))))
            }
        }
        Text {
            y: 220
            anchors.horizontalCenter: parent.horizontalCenter
            text: slider.glyph
            color: slider.muted ? root.theme.colors.critical : root.theme.colors.text
            font.family: "JetBrainsMono NFP"
            font.pixelSize: 18
            MouseArea {
                anchors.fill: parent
                anchors.margins: -8
                cursorShape: Qt.PointingHandCursor
                onClicked: slider.mute()
            }
        }
        Text {
            y: 250
            anchors.horizontalCenter: parent.horizontalCenter
            text: slider.label
            color: root.theme.colors.textTertiary
            font.family: root.theme.popup.font.family
            font.pixelSize: 11
        }
    }

    Window {
        id: drawer

        // Only a sliver at the edge until it is wanted, so it covers nothing
        readonly property bool shut: !root.wanted && root.reveal === 0

        flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
        transientParent: null
        color: "transparent"
        width: shut ? 2 : root.panelWidth
        height: root.panelHeight
        x: root.Screen.virtualX + root.Screen.width - width
        y: root.Screen.virtualY + Math.round((root.Screen.height - height) / 2)
        visible: true

        // Windows passes the pointer through fully clear pixels, so the sliver is all but clear
        Rectangle {
            anchors.fill: parent
            visible: drawer.shut
            color: "#02000000"
        }

        HoverHandler {
            id: over
            onHoveredChanged: {
                if (hovered) {
                    hide.stop()
                    if (!root.wanted)
                        dwell.restart()
                } else {
                    dwell.stop()
                    hide.restart()
                }
            }
        }

        Item {
            width: root.panelWidth
            height: root.panelHeight
            x: root.panelWidth * (1 - root.reveal)
            visible: !drawer.shut

            // Inward curves above and below, so it reads as part of the screen edge
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    id: ink

                    readonly property real w: root.panelWidth
                    readonly property real h: root.panelHeight
                    readonly property real f: root.fillet

                    fillColor: root.theme.popup.background
                    strokeColor: "transparent"
                    startX: ink.w
                    startY: 0
                    PathQuad { x: ink.w - ink.f; y: ink.f; controlX: ink.w; controlY: ink.f }
                    PathLine { x: ink.f; y: ink.f }
                    PathQuad { x: 0; y: 2 * ink.f; controlX: 0; controlY: ink.f }
                    PathLine { x: 0; y: ink.h - 2 * ink.f }
                    PathQuad { x: ink.f; y: ink.h - ink.f; controlX: 0; controlY: ink.h - ink.f }
                    PathLine { x: ink.w - ink.f; y: ink.h - ink.f }
                    PathQuad { x: ink.w; y: ink.h; controlX: ink.w; controlY: ink.h - ink.f }
                    PathLine { x: ink.w; y: 0 }
                }
            }

            Row {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 3
                spacing: 14
                opacity: Math.max(0, root.reveal * 2 - 1)

                Slider {
                    glyph: out.muted ? "\udb81\udd81" : "\udb81\udd7e"
                    label: "Main"
                    level: out.volume
                    muted: out.muted
                    onMoved: to => out.setVolume(to)
                    onMute: out.toggleMute()
                }
                Slider {
                    glyph: root.chat?.muted ? "\udb80\udecf" : "\udb80\udece"
                    label: "Chat"
                    level: root.chat?.volume ?? 0
                    muted: root.chat?.muted ?? false
                    enabled: root.chat !== null
                    onMoved: to => {
                        const id = root.chat.id
                        root.mix = Object.assign({}, root.mix, { outputs: root.mix.outputs.map(d => d.id === id ? Object.assign({}, d, { volume: to }) : d) })
                        sender.command = [root.exe, "audio", "volume", id, String(to)]
                        sender.start()
                    }
                    onMute: {
                        sender.command = [root.exe, "audio", "mute", root.chat.id]
                        sender.start()
                    }
                }
                Slider {
                    glyph: mic.muted ? "\udb80\udf6d" : "\udb80\udf6c"
                    label: "Mic"
                    level: mic.volume
                    muted: mic.muted
                    onMoved: to => mic.setVolume(to)
                    onMute: mic.toggleMute()
                }
            }
        }
    }

    Component.onDestruction: drawer.visible = false
}

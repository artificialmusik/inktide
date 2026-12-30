pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Yasb
import Yasb.Bar
import "../Ink"
import Yasb.Common
import Yasb.Themes

// Speaker and microphone as one bar item, with a mixer behind it. Levels on the
// bar come from YASB; devices, default roles and app volumes come from
// yasb-panel's audio command.
Item {
    id: root

    required property BarBase bar
    readonly property Theme theme: bar.theme
    readonly property string edge: bar.edge
    readonly property string family: theme.popup.font.family
    readonly property string icons: theme.popup.iconFont.family
    readonly property string exe: "{{HOME_FWD}}/.config/yasb/yasb-panel.exe"

    property var mix: ({ outputs: [], inputs: [] })
    // Which icon the drop-down belongs to: "main", "chat" or "mic"
    property string kind: "main"
    readonly property var list: (kind === "mic" ? mix.inputs : mix.outputs) ?? []
    readonly property var current: list.find(device => kind === "chat" ? device.chat : device.main) ?? null
    property int held: 0    // sliders under the pointer; the list waits for them
    property string seen: ""

    implicitWidth: row.implicitWidth
    implicitHeight: 30

    AudioOutput { id: out }
    AudioInput { id: mic }

    Process {
        id: reader
        command: ["{{HOME_FWD}}/.config/yasb/yasb-query.exe", "audio"]
        format: "json"
        interval: popup.visible ? 1500 : 10000
        onFinished: {
            // The same answer twice leaves the rows alone, so nothing flickers
            const text = JSON.stringify(data ?? {})
            if (root.held === 0 && data?.outputs && text !== root.seen) {
                root.seen = text
                root.mix = data
            }
        }
    }

    Process { id: sender }
    Timer { id: after; interval: 250; onTriggered: reader.run() }

    function send(args) {
        sender.command = [exe, "audio", ...args]
        sender.start()
        after.restart()
    }

    function togglePopup(which, from) {
        if (popup.visible && kind === which) {
            popup.close()
            return
        }
        kind = which
        seen = ""
        reader.run()
        popup.anchor = from
        popup.place(from, edge, root.bar.height - from.mapToItem(null, 0, 0).y - from.height, "center")
        popup.open()
    }

    // Picking a microphone makes it the one for sound and for calls
    function choose(id) {
        if (kind === "mic") {
            send(["main", id])
            second.command = [exe, "audio", "chat", id]
            second.start()
        } else {
            send([kind, id])
        }
    }

    Process { id: second }

    Component.onDestruction: popup.hide()

    Connections {
        target: root.Window.window
        function onVisibleChanged() {
            if (!root.Window.window?.visible)
                popup.hide()
        }
    }

    // One icon of the bar item, filled from the bottom as far as its level. Click opens
    // the mixer, right click mutes, the wheel changes the level.
    component Gauge: Item {
        id: gauge

        property string glyph
        property string kind
        property int level: 0
        property bool muted: false
        signal mute
        signal step(int by)

        width: 24
        height: 30
        scale: over.containsMouse ? 1.12 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        Text {
            id: ghost
            anchors.centerIn: parent
            text: gauge.glyph
            font.family: "JetBrainsMono NFP"
            font.pixelSize: 16
            color: gauge.muted ? root.theme.colors.critical : Qt.alpha(root.theme.colors.text, 0.25)
        }
        Item {
            x: ghost.x
            width: ghost.width
            height: ghost.height * (gauge.muted ? 0 : gauge.level / 100)
            y: ghost.y + ghost.height - height
            clip: true
            Behavior on height { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

            Text {
                y: parent.height - ghost.height
                text: gauge.glyph
                font: ghost.font
                color: root.theme.colors.accent
            }
        }

        MouseArea {
            id: over
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => mouse.button === Qt.RightButton ? gauge.mute() : root.togglePopup(gauge.kind, gauge)
            onWheel: wheel => gauge.step(wheel.angleDelta.y > 0 ? 5 : -5)
        }
    }

    // Said for a moment after a scroll, since the icons carry no numbers
    property string flash: ""
    Timer { id: flashed; interval: 1500; onTriggered: root.flash = "" }

    function say(name, level) {
        flash = `${name} ${level}%`
        flashed.restart()
    }

    // The device calls go to
    readonly property var chat: mix.outputs.find(device => device.chat) ?? null

    function stepChat(by) {
        if (!chat)
            return
        const to = Math.max(0, Math.min(100, chat.volume + by))
        // Shown at once; the next reading confirms it
        mix = Object.assign({}, mix, { outputs: mix.outputs.map(d => d.id === chat.id ? Object.assign({}, d, { volume: to }) : d) })
        seen = ""
        send(["volume", chat.id, String(to)])
        say("Chat", to)
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4

        Gauge {
            kind: "main"
            glyph: out.muted ? "\udb81\udd81" : "\udb81\udd7e"
            level: out.volume
            muted: out.muted
            onMute: out.toggleMute()
            onStep: by => {
                const to = Math.max(0, Math.min(100, out.volume + by))
                out.setVolume(to)
                root.say("Main", to)
            }
        }
        Gauge {
            kind: "chat"
            glyph: root.chat?.muted ? "\udb80\udecf" : "\udb80\udece"
            level: root.chat?.volume ?? 0
            muted: root.chat?.muted ?? false
            onMute: if (root.chat) root.send(["mute", root.chat.id])
            onStep: by => root.stepChat(by)
        }
        Gauge {
            kind: "mic"
            glyph: mic.muted ? "\udb80\udf6d" : "\udb80\udf6c"
            level: mic.volume
            muted: mic.muted
            onMute: mic.toggleMute()
            onStep: by => {
                const to = Math.max(0, Math.min(100, mic.volume + by))
                mic.setVolume(to)
                root.say("Mic", to)
            }
        }
    }

    HoverHandler { id: hover }

    ToolTip {
        popupType: Popup.Window
        y: parent.height + 12
        visible: (hover.hovered || root.flash !== "") && !popup.visible
        delay: root.flash !== "" ? 0 : 300
        text: root.flash || `Main ${out.volume}%: ${out.deviceName}\nChat ${root.chat?.volume ?? 0}%: ${root.chat?.name ?? "none"}\nMic ${mic.volume}%: ${mic.deviceName}`
    }

    component Words: Text {
        color: root.theme.colors.text
        font.family: root.family
        font.pixelSize: 12
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    component Heading: Words {
        font.pixelSize: 11
        font.weight: 600
        color: root.theme.colors.textTertiary
        topPadding: 6
    }

    // Mute button, level bar and number; the value is sent while dragging and once on release
    component Level: Item {
        id: slider

        property int value: 0
        property bool muted: false
        property bool microphone: false
        property int shown: value
        property real sentAt: 0
        signal mute
        signal moved(int to)

        onValueChanged: if (!drag.pressed) shown = value

        height: 22

        Text {
            id: speaker
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            text: slider.microphone ? (slider.muted ? "\uec54" : "\ue720") : slider.muted ? "\ue74f" : "\ue767"
            font.family: root.icons
            font.pixelSize: 14
            color: slider.muted ? root.theme.colors.critical : root.theme.colors.textSecondary

            MouseArea {
                anchors.fill: parent
                anchors.margins: -3
                cursorShape: Qt.PointingHandCursor
                onClicked: slider.mute()
            }
        }

        Item {
            anchors.left: speaker.right
            anchors.leftMargin: 4
            anchors.right: number.left
            anchors.rightMargin: 8
            height: parent.height

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 5
                radius: 3
                color: root.theme.colors.control

                Rectangle {
                    width: parent.width * slider.shown / 100
                    height: parent.height
                    radius: 3
                    color: slider.muted ? root.theme.colors.textTertiary : root.theme.colors.accent
                }
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: (parent.width - width) * slider.shown / 100
                width: 11
                height: 11
                radius: 6
                color: root.theme.colors.text
            }
            MouseArea {
                id: drag
                anchors.fill: parent
                preventStealing: true
                cursorShape: Qt.PointingHandCursor

                function follow(x) {
                    slider.shown = Math.round(Math.max(0, Math.min(1, x / width)) * 100)
                }
                onPressed: mouse => {
                    root.held += 1
                    follow(mouse.x)
                }
                onPositionChanged: mouse => {
                    follow(mouse.x)
                    if (Date.now() - slider.sentAt > 90) {
                        slider.sentAt = Date.now()
                        slider.moved(slider.shown)
                    }
                }
                onReleased: {
                    root.held -= 1
                    slider.moved(slider.shown)
                }
                onCanceled: root.held -= 1
                onWheel: wheel => {
                    slider.shown = Math.max(0, Math.min(100, slider.shown + (wheel.angleDelta.y > 0 ? 2 : -2)))
                    slider.moved(slider.shown)
                }
            }
        }

        Words {
            id: number
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 34
            horizontalAlignment: Text.AlignRight
            text: `${slider.shown}%`
        }
    }

    component Card: Rectangle {
        width: parent ? parent.width : 0
        radius: 10
        color: root.theme.colors.card
    }

    BackdropPopup {
        id: popup

        property real reveal: 0

        objectName: "menu"
        title: "Sound"
        width: 340
        height: Math.min(content.implicitHeight + 24, 640)
        anchor: root
        theme: root.theme
        backdropItem: surface
        enter: NumberAnimation { target: popup; property: "reveal"; to: 1; duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        exit: NumberAnimation { target: popup; property: "reveal"; to: 0; duration: root.theme.popup.closeDuration; easing.type: Easing.InCubic }
        onVisibleChanged: {
            if (!visible) {
                reveal = 0
                root.held = 0
            }
        }

        // The drop-down hangs from the bar as one piece with it
        Ink {
                flipped: root.bar.edge === "bottom"
                tint: root.theme.popup.background
            x: surface.x - fillet
            y: surface.y
            width: surface.width + 2 * fillet
            height: surface.height
            opacity: surface.opacity
        }

        Rectangle {
            id: surface

            width: parent.width
            // Grows out from the bar; the contents fade in once there is room for them
            height: parent.height * (0.25 + 0.75 * popup.reveal)
            y: root.edge === "bottom" ? parent.height - height : 0
            clip: true
            color: "transparent"
            opacity: Math.min(1, popup.reveal * 2.5)

            Flickable {
                opacity: Math.max(0, popup.reveal * 2 - 1)
                anchors.fill: parent
                anchors.margins: 12
                contentHeight: content.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: content

                    width: parent.width
                    spacing: 6

                    Words {
                        visible: !root.current
                        text: "Reading your audio devices\u2026"
                        color: root.theme.colors.textTertiary
                    }

                    Heading {
                        topPadding: 0
                        text: root.kind === "mic" ? "Microphone" : root.kind === "chat" ? "Chat device" : "Main device"
                        visible: root.current !== null
                    }
                    Card {
                        visible: root.current !== null
                        height: 58

                        Words {
                            x: 10
                            y: 8
                            width: parent.width - 20
                            text: root.current?.name ?? ""
                            font.weight: 600
                        }
                        Level {
                            x: 10
                            y: 30
                            width: parent.width - 20
                            microphone: root.kind === "mic"
                            value: root.current?.volume ?? 0
                            muted: root.current?.muted ?? false
                            onMute: root.send(["mute", root.current.id])
                            onMoved: to => root.send(["volume", root.current.id, String(to)])
                        }
                    }

                    Heading {
                        text: root.kind === "mic" ? "Apps using it" : "Apps on this device"
                        visible: root.current !== null
                    }
                    Words {
                        visible: root.current !== null && (root.current.apps?.length ?? 0) === 0
                        text: "None right now"
                        color: root.theme.colors.textTertiary
                    }
                    Repeater {
                        model: root.current?.apps ?? []

                        Card {
                            id: app

                            required property var modelData

                            height: 50

                            Words { x: 10; y: 6; width: parent.width - 36; text: app.modelData.name }
                            // Lit while the app is actually using the device
                            Rectangle {
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                y: 11
                                width: 6
                                height: 6
                                radius: 3
                                visible: app.modelData.playing
                                color: root.theme.colors.accent
                            }
                            Level {
                                x: 10
                                y: 24
                                width: parent.width - 20
                                microphone: root.kind === "mic"
                                value: app.modelData.volume
                                muted: app.modelData.muted
                                onMute: root.send(["app-mute", app.modelData.key, root.current.id])
                                onMoved: to => root.send(["app-volume", app.modelData.key, String(to), root.current.id])
                            }
                        }
                    }

                    Heading { text: "Switch to"; visible: root.current !== null && root.list.length > 1 }
                    Repeater {
                        model: root.list.filter(device => device.id !== root.current?.id)

                        Card {
                            id: other

                            required property var modelData

                            height: 30
                            color: pick.containsMouse ? root.theme.colors.hover : "transparent"

                            Words {
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 20
                                text: other.modelData.name
                                color: root.theme.colors.textSecondary
                            }
                            MouseArea {
                                id: pick
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.choose(other.modelData.id)
                            }
                        }
                    }
                }
            }
        }
    }
}

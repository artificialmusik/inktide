pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Yasb
import "../Shortcuts"

// The island's media page: the player, a mixer for the headset, chat and
// microphone, and the media apps installed on this PC.
Item {
    id: page

    required property var theme
    required property var player
    required property var icons
    property bool shown: false

    readonly property string yasb: "{{HOME_FWD}}/.config/yasb/"
    property var mix: ({ outputs: [], inputs: [] })
    property var store: null
    signal editRequested
    property int held: 0
    readonly property var main: mix.outputs.find(d => d.main) ?? null
    readonly property var chat: mix.outputs.find(d => d.chat) ?? null
    readonly property var mic: mix.inputs.find(d => d.main) ?? null

    function clock(seconds) {
        const s = Math.max(0, Math.floor(seconds || 0))
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
    }

    // The sound of whatever the player is showing: that app's own level, not the device's
    readonly property var source: {
        const plain = text => String(text ?? "").toLowerCase().replace(/\.exe$/, "").replace(/[^a-z0-9]/g, "")
        const names = [player.process, player.appName, player.appId].map(plain).filter(n => n.length > 2)
        const found = []
        for (const device of mix.outputs) {
            for (const app of device.apps ?? []) {
                const key = plain(app.key)
                if (app.key !== "system" && names.some(n => n === key || (key.length > 3 && n.includes(key)) || (n.length > 3 && key.includes(n))))
                    found.push(Object.assign({ on: device.id, main: device.main }, app))
            }
        }
        // The one making sound now, then the one on the main output
        return found.find(a => a.playing) ?? found.find(a => a.main) ?? found[0] ?? null
    }

    function send(args) {
        sender.command = [page.yasb + "yasb-panel.exe", "audio", ...args]
        sender.start()
        after.restart()
    }

    Process {
        id: reader
        command: [page.yasb + "yasb-query.exe", "audio"]
        format: "json"
        interval: page.shown ? 2000 : 3600000
        onFinished: if (page.held === 0 && data?.outputs) page.mix = data
    }
    Process { id: sender }
    Timer { id: after; interval: 300; onTriggered: reader.run() }

    Process { id: launcher }

    onShownChanged: if (shown) reader.run()

    AudioLevels {
        id: halo
        bands: 24
        framerate: 30
        running: page.shown
    }

    component Words: Text {
        color: page.theme.colors.text
        font.family: page.theme.popup.font.family
        font.pixelSize: 13
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    component Glyph: Text {
        color: page.theme.colors.text
        font.family: page.theme.popup.iconFont.family
        font.pixelSize: 16
    }

    component Card: Rectangle {
        radius: 18
        color: page.theme.colors.card
    }

    component Round: Rectangle {
        id: round

        property string glyph
        property bool primary: false
        property bool lit: false
        signal pressed

        width: primary ? 52 : 36
        height: width
        radius: width / 2
        color: primary ? page.theme.colors.accent : over.containsMouse ? page.theme.colors.hover : "transparent"
        opacity: enabled ? 1 : 0.3
        scale: over.pressed ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }

        Glyph {
            anchors.centerIn: parent
            text: round.glyph
            font.pixelSize: round.primary ? 20 : 16
            color: round.primary ? page.theme.colors.textOnAccent : round.lit ? page.theme.colors.accent : page.theme.colors.text
        }
        MouseArea {
            id: over
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: round.pressed()
        }
    }

    // A level that follows the pointer while dragged, and sends at most every 80 ms
    component Level: Item {
        id: level

        property int value: 0
        property bool muted: false
        property int dragged: -1
        readonly property int shownValue: dragged >= 0 ? dragged : value
        signal moved(int to)

        height: 22

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 42
            height: 8
            radius: 4
            color: page.theme.colors.control
            Rectangle {
                width: parent.width * level.shownValue / 100
                height: parent.height
                radius: 4
                color: level.muted ? page.theme.colors.textTertiary : page.theme.colors.accent
                Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            }
        }
        Words {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: level.shownValue + "%"
            font.pixelSize: 11
            color: page.theme.colors.textSecondary
        }
        Timer {
            id: throttle
            interval: 80
            onTriggered: if (level.dragged >= 0) level.moved(level.dragged)
        }
        MouseArea {
            width: parent.width - 42
            height: parent.height
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            function at(x) { return Math.round(100 * Math.max(0, Math.min(1, x / width))) }
            onPressed: mouse => { page.held++; level.dragged = at(mouse.x); throttle.start() }
            onPositionChanged: mouse => { level.dragged = at(mouse.x); if (!throttle.running) throttle.start() }
            onReleased: { page.held--; level.moved(level.dragged); level.dragged = -1 }
            onCanceled: { page.held--; level.dragged = -1 }
            onWheel: wheel => level.moved(Math.max(0, Math.min(100, level.value + (wheel.angleDelta.y > 0 ? 5 : -5))))
        }
    }

    // One of the three devices: mute, level, and the list to switch it
    component Device: Card {
        id: card

        property string title
        property string glyph
        property var device
        property var choices: []
        property bool open: false
        signal chosen(string id)

        width: parent.width
        height: open ? 74 + picks.height : 68
        clip: true
        Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        Round {
            x: 8
            y: 16
            glyph: card.glyph
            lit: !(card.device?.muted ?? false)
            onPressed: if (card.device) page.send(["mute", card.device.id])
        }
        Words { x: 52; y: 10; text: card.title; font.pixelSize: 11; color: page.theme.colors.textTertiary }
        Words {
            x: 110
            y: 9
            width: parent.width - 144
            text: card.device?.name ?? "None"
            font.pixelSize: 12
        }
        Glyph {
            anchors.right: parent.right
            anchors.rightMargin: 14
            y: 11
            text: card.open ? "\ue70e" : "\ue70d"
            font.pixelSize: 10
        }
        MouseArea {
            x: 52
            width: parent.width - 52
            height: 30
            cursorShape: Qt.PointingHandCursor
            onClicked: card.open = !card.open
        }
        Level {
            x: 52
            y: 36
            width: parent.width - 66
            value: card.device?.volume ?? 0
            muted: card.device?.muted ?? false
            onMoved: to => { if (card.device) page.send(["volume", card.device.id, String(to)]) }
        }
        Column {
            id: picks
            x: 8
            y: 68
            width: parent.width - 16

            Repeater {
                model: card.open ? card.choices : []
                Rectangle {
                    id: pick
                    required property var modelData
                    width: picks.width
                    height: 26
                    radius: 8
                    color: touch.containsMouse ? page.theme.colors.hover : "transparent"
                    Words {
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 20
                        text: pick.modelData.name
                        font.pixelSize: 12
                        color: pick.modelData.id === card.device?.id ? page.theme.colors.accent : page.theme.colors.text
                    }
                    MouseArea {
                        id: touch
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { card.chosen(pick.modelData.id); card.open = false }
                    }
                }
            }
        }
    }

    // ---- The player ----
    Card {
        id: deck
        width: 360
        height: parent.height

        Item {
            id: disc
            width: 260
            height: 260
            anchors.horizontalCenter: parent.horizontalCenter
            y: 16

            Repeater {
                model: 72
                Item {
                    id: ray
                    required property int index
                    anchors.centerIn: parent
                    rotation: index * 5
                    Rectangle {
                        readonly property real level: halo.levels[ray.index % 48 < 24 ? ray.index % 48 : 47 - ray.index % 48] ?? 0
                        x: -1.5
                        width: 3
                        radius: 1.5
                        height: 3 + 24 * level
                        y: -102 - height
                        color: level > 0.55 ? page.theme.colors.warning : page.theme.colors.accent
                        opacity: 0.45 + 0.55 * level
                    }
                }
            }
            Rectangle {
                anchors.centerIn: parent
                width: 192
                height: 192
                radius: 96
                color: page.theme.colors.control
                Glyph { anchors.centerIn: parent; text: page.icons.music; font.pixelSize: 64; color: page.theme.colors.textTertiary }
            }
            Image {
                id: art
                anchors.centerIn: parent
                width: 192
                height: 192
                source: page.player.thumbnail
                sourceSize: Qt.size(384, 384)
                fillMode: Image.PreserveAspectCrop
                visible: false
            }
            Rectangle { id: cut; anchors.fill: art; radius: width / 2; visible: false; layer.enabled: true }
            MultiEffect {
                anchors.fill: art
                source: art
                maskEnabled: true
                maskSource: cut
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
                visible: art.status === Image.Ready
                // The cover turns like a record while it plays
                RotationAnimator on rotation {
                    from: 0
                    to: 360
                    duration: 24000
                    loops: Animation.Infinite
                    running: page.shown && page.player.playing
                }
            }
        }

        Column {
            x: 22
            y: 292
            width: parent.width - 44
            spacing: 8

            Words {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: page.player.available ? page.player.title || "Unknown title" : "Nothing playing"
                font.pixelSize: 19
                font.weight: 600
            }
            Words {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: page.player.artist
                color: page.theme.colors.textSecondary
            }
            Item {
                width: parent.width
                height: 20
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 6
                    radius: 3
                    color: page.theme.colors.control
                    Rectangle {
                        width: page.player.duration > 0 ? parent.width * Math.min(1, page.player.position / page.player.duration) : 0
                        height: parent.height
                        radius: 3
                        color: page.theme.colors.accent
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: page.player.canSeek
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: mouse => page.player.seek(mouse.x / width * page.player.duration)
                }
            }
            Item {
                width: parent.width
                height: 14
                Words { text: page.clock(page.player.position); font.pixelSize: 11; color: page.theme.colors.textTertiary }
                Words { anchors.right: parent.right; text: page.clock(page.player.duration); font.pixelSize: 11; color: page.theme.colors.textTertiary }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10
                Round { anchors.verticalCenter: parent.verticalCenter; glyph: page.icons.shuffle; lit: page.player.shuffle; enabled: page.player.canShuffle; onPressed: page.player.toggleShuffle() }
                Round { anchors.verticalCenter: parent.verticalCenter; glyph: page.icons.previous; enabled: page.player.canPrevious; onPressed: page.player.previous() }
                Round { primary: true; glyph: page.player.playing ? page.icons.pause : page.icons.play; enabled: page.player.canPlayPause; onPressed: page.player.playPause() }
                Round { anchors.verticalCenter: parent.verticalCenter; glyph: page.icons.next; enabled: page.player.canNext; onPressed: page.player.next() }
                Round { anchors.verticalCenter: parent.verticalCenter; glyph: page.player.repeat === "track" ? page.icons.repeatOne : page.icons.repeat; lit: page.player.repeat !== "none"; enabled: page.player.canRepeat; onPressed: page.player.cycleRepeat() }
            }
            // Volume of the playing app only
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 300
                height: 28
                visible: page.player.available

                Round {
                    width: 28
                    anchors.verticalCenter: parent.verticalCenter
                    visible: page.source !== null
                    glyph: page.source?.muted ? "\ue74f" : "\ue767"
                    onPressed: page.send(["app-mute", page.source.key, page.source.on])
                }
                Level {
                    x: 36
                    width: parent.width - x
                    anchors.verticalCenter: parent.verticalCenter
                    visible: page.source !== null
                    value: page.source?.volume ?? 0
                    muted: page.source?.muted ?? false
                    onMoved: to => page.send(["app-volume", page.source.key, String(to), page.source.on])
                }
                Words {
                    anchors.centerIn: parent
                    visible: page.source === null
                    text: "Press play to adjust " + page.player.appName + "'s volume"
                    font.pixelSize: 11
                    color: page.theme.colors.textTertiary
                }
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: source.implicitWidth + 44
                height: 28
                radius: 14
                visible: page.player.available
                color: page.theme.colors.control
                Words { id: source; anchors.centerIn: parent; text: page.player.appName + "  \u21c5"; font.pixelSize: 12; elide: Text.ElideNone }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.player.switchSession(1)
                }
            }
        }
    }

    // ---- The mixer ----
    Flickable {
        x: deck.width + 12
        width: 390
        height: parent.height
        contentHeight: mixer.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: mixer
            width: parent.width
            spacing: 8

            Device {
                title: "Sound"
                glyph: "\ue767"
                device: page.main
                choices: page.mix.outputs
                onChosen: id => page.send(["main", id])
            }
            Device {
                title: "Chat"
                glyph: "\ue95b"
                device: page.chat
                choices: page.mix.outputs
                onChosen: id => page.send(["chat", id])
            }
            Device {
                title: "Mic"
                glyph: "\ue720"
                device: page.mic
                choices: page.mix.inputs
                onChosen: id => { page.send(["main", id]); second.command = [page.yasb + "yasb-panel.exe", "audio", "chat", id]; second.start() }
            }
            Process { id: second }

            Words { x: 6; topPadding: 6; text: "Apps with sound"; font.pixelSize: 11; color: page.theme.colors.textTertiary }

            Repeater {
                // Apps on the main and chat devices, each with the device it plays on
                model: [page.main, page.chat !== page.main && page.chat?.id !== page.main?.id ? page.chat : null]
                    .filter(Boolean).reduce((all, d) => all.concat(Array.from(d.apps ?? []).map(a => Object.assign({ on: d.id, where: d === page.main ? "Sound" : "Chat" }, a))), [])

                Card {
                    id: row
                    required property var modelData
                    width: mixer.width
                    height: 50
                    Words {
                        x: 14
                        y: 7
                        width: parent.width - 28
                        text: row.modelData.name + "  \u00b7  " + row.modelData.where
                        font.pixelSize: 12
                        color: row.modelData.playing ? page.theme.colors.accent : page.theme.colors.text
                    }
                    Level {
                        x: 14
                        y: 24
                        width: parent.width - 28
                        value: row.modelData.volume
                        muted: row.modelData.muted
                        onMoved: to => page.send(["app-volume", row.modelData.key, String(to), row.modelData.on])
                    }
                }
            }
        }
    }

    // ---- Media apps ----
    Card {
        x: deck.width + 414
        width: parent.width - x
        height: parent.height

        Words { x: 16; y: 12; text: "Media apps"; font.pixelSize: 14; font.weight: 600 }
        Glyph {
            anchors.right: parent.right
            anchors.rightMargin: 16
            y: 12
            text: "\ue70f"
            font.pixelSize: 14
            color: pencil.containsMouse ? page.theme.colors.accent : page.theme.colors.textTertiary
            MouseArea {
                id: pencil
                anchors.fill: parent
                anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: page.editRequested()
            }
        }

        GridView {
            x: 10
            y: 40
            width: parent.width - 20
            height: parent.height - 48
            clip: true
            cellWidth: width / 3
            cellHeight: 88
            boundsBehavior: Flickable.StopAtBounds
            model: page.store ? page.store.items("media") : []

            delegate: Item {
                id: tile
                required property var modelData
                width: GridView.view.cellWidth
                height: GridView.view.cellHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: 14
                    color: hit.containsMouse ? page.theme.colors.hover : "transparent"
                    scale: hit.pressed ? 0.93 : 1
                    Behavior on scale { NumberAnimation { duration: 120 } }

                    ShortcutIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 10
                        size: 40
                        theme: page.theme
                        picture: tile.modelData.icon ?? ""
                        symbol: tile.modelData.glyph ?? ""
                        letters: tile.modelData.text ?? ""
                        name: tile.modelData.name
                        nerd: !!tile.modelData.nerd
                        tone: tile.modelData.tone ?? ""
                        matched: page.store?.matched ?? true
                    }
                    Words {
                        x: 4
                        y: 58
                        width: parent.width - 8
                        horizontalAlignment: Text.AlignHCenter
                        text: tile.modelData.name
                        font.pixelSize: 11
                    }
                }
                MouseArea {
                    id: hit
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        launcher.command = Array.from(tile.modelData.run)
                        launcher.start()
                    }
                }
            }
        }
    }
}

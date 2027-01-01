pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Yasb
import Yasb.Bar

// What is playing: the art, with the title and controls sliding out on hover or
// when the track changes. A click opens the island's Media tab; the wheel
// switches between players.
Item {
    id: root

    required property BarBase bar
    readonly property var theme: bar.theme
    readonly property bool titleOpen: player.available && (mediaHover.hovered || hold.running)
    readonly property var icons: ({ previous: "\uf8ac", play: "\uf5b0", pause: "\uf8ae", next: "\uf8ad",
        shuffle: "\ue8b1", repeat: "\ue8ee", repeatOne: "\ue8ed", music: "\ue8d6", close: "\ue711" })

    property string announced: ""

    implicitWidth: player.available ? media.implicitWidth : 0
    implicitHeight: 30
    visible: player.available

    function flame(level) {
        const mix = (a, b, t) => Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1)
        const x = Math.max(0, Math.min(1, level))
        return x < 0.5 ? mix(Qt.darker(root.theme.colors.accent, 1.4), root.theme.colors.accent, x * 2)
            : mix(root.theme.colors.accent, root.theme.colors.warning, x * 2 - 1)
    }

    function island() {
        for (const slot of bar.slots)
            for (const child of slot.content.children)
                if (child.modelData?.name === "Island")
                    return child.item
        return null
    }

    NowPlaying {
        id: player
        // The player repeats itself every few seconds; only a new title is news
        onTitleChanged: {
            if (title === "" || title === root.announced)
                return
            root.announced = title
            hold.restart()
        }
    }

    Timer { id: hold; interval: 4000 }

    AudioLevels {
        id: levels
        bands: 6
        framerate: 30
        running: player.playing
    }

    component Glyph: Text {
        color: root.theme.colors.text
        font.family: root.theme.popup.iconFont.family
        font.pixelSize: 16
    }

    component Words: Text {
        color: root.theme.colors.text
        font.family: root.theme.popup.font.family
        font.pixelSize: 13
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    component Round: Item {
        id: round

        property string source: ""
        property real size: 20

        width: size
        height: size

        Image {
            id: picture
            anchors.fill: parent
            source: round.source
            sourceSize: Qt.size(round.size * 2, round.size * 2)
            fillMode: Image.PreserveAspectCrop
            visible: false
        }
        Rectangle { id: mask; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true }
        MultiEffect {
            anchors.fill: parent
            source: picture
            maskEnabled: true
            maskSource: mask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            visible: picture.status === Image.Ready
        }
        Glyph {
            anchors.centerIn: parent
            visible: picture.status !== Image.Ready
            text: root.icons.music
            font.pixelSize: round.size * 0.6
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.island()?.openTab("media", root)
        onWheel: wheel => {
            if (wheel.angleDelta.y !== 0)
                player.switchSession(wheel.angleDelta.y > 0 ? -1 : 1)
        }
    }

    Row {
        id: media

        anchors.verticalCenter: parent.verticalCenter

        height: parent.height
        spacing: 10
        visible: player.available

        HoverHandler {
            id: mediaHover
        }

        Round {
            anchors.verticalCenter: parent.verticalCenter
            visible: player.available
            source: player.thumbnail
            size: 22
        }

        Item {
            height: parent.height
            width: root.titleOpen ? Math.min(songName.implicitWidth, 200) : 0
            visible: width > 0
            clip: true
            Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

            Words {
                id: songName
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 200)
                text: player.title
            }
        }

        // Quick controls, out whenever the title is
        Item {
            height: parent.height
            width: root.titleOpen ? quick.implicitWidth : 0
            visible: width > 0
            clip: true
            Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

            Row {
                id: quick
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: ["previous", "play", "next"]

                    Rectangle {
                        id: key

                        required property string modelData

                        width: 24
                        height: 24
                        radius: 12
                        color: press.containsMouse ? root.theme.colors.hover : "transparent"
                        opacity: (modelData === "previous" ? player.canPrevious : modelData === "next" ? player.canNext : player.canPlayPause) ? 1 : 0.35

                        Glyph {
                            anchors.centerIn: parent
                            text: key.modelData === "play" && player.playing ? root.icons.pause : root.icons[key.modelData]
                            color: root.theme.colors.accent
                            font.pixelSize: 13
                        }
                        MouseArea {
                            id: press
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: key.modelData === "previous" ? player.previous()
                                : key.modelData === "next" ? player.next() : player.playPause()
                        }
                    }
                }
            }
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            // Kept while the pill is open, so pausing doesn't shift the buttons from under the pointer
            visible: player.available && (levels.playing || root.titleOpen)
            height: 14
            spacing: 2

            Repeater {
                model: 6
                Rectangle {
                    required property int index
                    anchors.verticalCenter: parent.verticalCenter
                    width: 2
                    radius: 1
                    height: 2 + 12 * (levels.levels[index] ?? 0)
                    color: root.flame(0.2 + 0.8 * (levels.levels[index] ?? 0))
                }
            }
        }
    }
}

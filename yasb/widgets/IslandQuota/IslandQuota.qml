pragma ComponentBehavior: Bound

import QtQuick
import Yasb

// The island's AI page: how much of each plan is used, how fast, and ways in.
Item {
    id: page

    required property var theme
    required property var usage      // what ai_usage.ps1 reported, or null
    required property real now
    signal closeRequested

    readonly property var services: [
        { key: "claude", name: "Claude", tint: theme.colors.accent, open: ["explorer.exe", "shell:AppsFolder\\Claude_pzs8sxrjxfjjc!Claude"], site: "https://claude.ai/settings/usage" },
        { key: "chatgpt", name: "ChatGPT", tint: theme.colors.warning, open: ["explorer.exe", "shell:AppsFolder\\OpenAI.Codex_2p2nqsd0c76g0!App"], site: "https://chatgpt.com/codex/settings/usage" }
    ]

    function open(command) {
        launcher.command = command
        launcher.start()
        closeRequested()
    }
    function until(ms) {
        const m = Math.max(0, Math.round(ms / 60000))
        return m >= 1440 ? Math.floor(m / 1440) + "d " + Math.floor(m % 1440 / 60) + "h" : m >= 60 ? Math.floor(m / 60) + "h " + m % 60 + "m" : m + "m"
    }

    Process { id: launcher }

    component Words: Text {
        color: page.theme.colors.text
        font.family: page.theme.popup.font.family
        font.pixelSize: 13
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    component Card: Rectangle {
        radius: 18
        color: page.theme.colors.card
    }

    component Pill: Rectangle {
        id: pill
        property string text
        property bool lit: false
        signal pressed
        width: word.implicitWidth + 24
        height: 30
        radius: 15
        color: lit ? page.theme.colors.accent : hit.containsMouse ? page.theme.colors.hover : page.theme.colors.control
        Words { id: word; anchors.centerIn: parent; text: pill.text; font.pixelSize: 12; elide: Text.ElideNone; color: pill.lit ? page.theme.colors.textOnAccent : page.theme.colors.text }
        MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pill.pressed() }
    }

    Row {
        width: parent.width
        height: parent.height - 74
        spacing: 12

        Repeater {
            model: page.services

            Card {
                id: service
                required property var modelData
                width: (page.width - 12) / 2
                height: parent.height

                Words { x: 20; y: 16; text: service.modelData.name; font.pixelSize: 22; font.weight: 700 }
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    y: 16
                    spacing: 6
                    Pill { text: "Usage page"; onPressed: page.open(["explorer.exe", service.modelData.site]) }
                    Pill { text: "Open"; lit: true; onPressed: page.open(service.modelData.open) }
                }

                Column {
                    x: 20
                    y: 66
                    width: parent.width - 40
                    spacing: 14

                    Repeater {
                        model: [{ part: "five", name: "5 hours", length: 18000000 }, { part: "week", name: "This week", length: 604800000 }]

                        Rectangle {
                            id: window_
                            required property var modelData
                            readonly property string key: service.modelData.key
                            readonly property real used: page.usage?.[modelData.part === "five" ? key + "_five" : key + "_week"] ?? 0
                            readonly property real reset: page.usage?.[key + "_" + modelData.part + "_reset"] ?? 0
                            readonly property bool running: reset > page.now
                            // How much of the window has gone by, to compare with how much is used
                            readonly property real passed: running ? Math.max(0, Math.min(100, 100 * (1 - (reset - page.now) / modelData.length))) : 0

                            width: parent.width
                            height: 236
                            radius: 14
                            color: page.theme.colors.control

                            Words { x: 16; y: 12; text: window_.modelData.name; font.pixelSize: 14; font.weight: 600 }

                            Item {
                                x: 16
                                y: 42
                                width: 176
                                height: 176
                                Canvas {
                                    id: ring
                                    anchors.fill: parent
                                    readonly property real share: Math.max(0, Math.min(window_.used, 100)) / 100
                                    readonly property color tint: window_.used >= 95 ? page.theme.colors.critical : service.modelData.tint
                                    onShareChanged: requestPaint()
                                    onTintChanged: requestPaint()
                                    onPaint: {
                                        const g = getContext("2d")
                                        g.reset()
                                        g.lineWidth = 16
                                        g.lineCap = "round"
                                        g.strokeStyle = page.theme.colors.card
                                        g.beginPath(); g.arc(88, 88, 76, 0, 2 * Math.PI); g.stroke()
                                        if (share > 0) {
                                            g.strokeStyle = tint
                                            g.beginPath(); g.arc(88, 88, 76, -Math.PI / 2, -Math.PI / 2 + share * 2 * Math.PI); g.stroke()
                                        }
                                    }
                                }
                                Words { anchors.centerIn: parent; text: page.usage ? Math.round(window_.used) + "%" : "\u2026"; font.pixelSize: 38; font.weight: 700; elide: Text.ElideNone }
                            }

                            Column {
                                x: 214
                                y: 50
                                width: parent.width - x - 12
                                spacing: 4
                                Words { text: "Resets in"; font.pixelSize: 11; color: page.theme.colors.textTertiary }
                                Words { text: window_.running ? page.until(window_.reset - page.now) : "\u2014"; font.pixelSize: 24; font.weight: 600; elide: Text.ElideNone }
                                Words { width: parent.width; text: window_.running ? Qt.formatDateTime(new Date(window_.reset), "ddd h:mm AP") : ""; font.pixelSize: 12; color: page.theme.colors.textSecondary }
                                Item { width: 1; height: 10 }
                                Words { text: "Pace"; font.pixelSize: 11; color: page.theme.colors.textTertiary }
                                Words {
                                    width: parent.width
                                    wrapMode: Text.WordWrap
                                    elide: Text.ElideNone
                                    text: !window_.running ? (window_.used > 0 ? "Waiting for a new reading" : "Nothing running") : window_.used >= 100 ? "Used up until the reset"
                                        : window_.used > window_.passed + 10 ? "Ahead of time: may run out early" : window_.used < window_.passed - 10 ? "Plenty to spare" : "On track"
                                    color: window_.running && window_.used > window_.passed + 10 ? page.theme.colors.warning : page.theme.colors.text
                                }
                                Words { visible: window_.running; text: Math.round(window_.passed) + "% of the time gone"; font.pixelSize: 11; color: page.theme.colors.textTertiary }
                            }
                        }
                    }
                }
            }
        }
    }

    Card {
        anchors.bottom: parent.bottom
        width: parent.width
        height: 62
        Row {
            anchors.centerIn: parent
            spacing: 8
            Pill { text: "OpenCode"; onPressed: page.open(["explorer.exe", "shell:AppsFolder\\ai.opencode.desktop"]) }
            Pill { text: "T3 Code"; onPressed: page.open(["explorer.exe", "shell:AppsFolder\\com.t3tools.t3code"]) }
            Pill { text: "Terminal"; onPressed: page.open(["cmd.exe", "/c", "start", "", "wt.exe"]) }
        }
    }
}

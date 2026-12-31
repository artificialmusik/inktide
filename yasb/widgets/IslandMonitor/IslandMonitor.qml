pragma ComponentBehavior: Bound

import QtQuick
import Yasb
import "../Shortcuts"

// The island's system page: live gauges with their last minute, drives, the
// busiest programs and shortcuts to the tools that manage them.
Item {
    id: page

    required property var theme
    signal closeRequested
    property var store: null
    signal editRequested

    readonly property string yasb: "{{HOME_FWD}}/.config/yasb/"
    property var sensors: ({})
    property var busiest: ({})
    property string by: "cpu"
    property var past: [[], [], [], []]
    readonly property var vram: gpu.data.mem_total ? 100 * gpu.data.mem_used / gpu.data.mem_total : 0
    readonly property var readings: [
        { name: "CPU", value: cpu.data.percent.total, detail: typeof sensors.temp === "number" ? `${sensors.temp.toFixed(0)}\u00B0C  ${sensors.watts || ""}` : "" },
        { name: "GPU", value: gpu.data.utilization, detail: `${gpu.data.temp}\u00B0C  ${gpu.data.power_draw.toFixed(0)} W` },
        { name: "Memory", value: memory.data.virtual.percent, detail: gigabytes(memory.data.virtual.used) + " used" },
        { name: "VRAM", value: vram, detail: gigabytes(gpu.data.mem_used) + " used" }
    ]

    function gigabytes(bytes) {
        const g = bytes / 1073741824
        return g >= 1000 ? `${(g / 1024).toFixed(1)} TB` : `${g.toFixed(g >= 100 ? 0 : 1)} GB`
    }

    function speed(bytes) {
        return typeof bytes !== "number" ? "--" : bytes >= 1048576 ? `${(bytes / 1048576).toFixed(1)} MB/s` : `${(bytes / 1024).toFixed(0)} KB/s`
    }

    function open(command) {
        launcher.command = command
        launcher.start()
        closeRequested()
    }

    CpuMonitor { id: cpu }
    GpuMonitor { id: gpu }
    MemoryMonitor { id: memory }
    DiskMonitor { id: disks }
    NetworkTrafficMonitor { id: net }
    Process { id: launcher }

    Process {
        command: [page.yasb + "yasb-query.exe", "cpu-sensors"]
        format: "json"
        interval: 2000
        onFinished: page.sensors = data ?? ({})
    }
    Process {
        command: [page.yasb + "yasb-query.exe", "top"]
        format: "json"
        interval: 3000
        onFinished: page.busiest = data ?? ({})
    }
    Timer {
        running: true
        repeat: true
        triggeredOnStart: true
        interval: 1000
        onTriggered: page.past = page.readings.map((r, i) => [...page.past[i], r.value].slice(-60))
    }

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

    Grid {
        id: graphs
        columns: 2
        spacing: 12

        Repeater {
            model: 4
            Card {
                id: chart
                required property int index
                readonly property var reading: page.readings[index]
                readonly property var history: page.past[index]
                readonly property color tint: reading.value >= 95 ? page.theme.colors.critical
                    : index % 2 ? page.theme.colors.warning : page.theme.colors.accent
                width: 352
                height: 176

                Words { x: 16; y: 12; text: chart.reading.name; color: page.theme.colors.textTertiary; font.pixelSize: 12 }
                Words { x: 16; y: 28; text: `${chart.reading.value.toFixed(0)}%`; font.pixelSize: 30; font.weight: 700; elide: Text.ElideNone }
                Words { anchors.right: parent.right; anchors.rightMargin: 16; y: 14; text: chart.reading.detail; color: page.theme.colors.textSecondary; font.pixelSize: 12; elide: Text.ElideNone }

                Canvas {
                    id: plot
                    x: 14
                    y: 76
                    width: parent.width - 28
                    height: 88
                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        const points = chart.history
                        if (points.length < 2)
                            return
                        const step = width / 59
                        const from = width - step * (points.length - 1)
                        const at = v => height - 2 - (height - 6) * Math.min(100, v) / 100
                        ctx.beginPath()
                        points.forEach((v, i) => i ? ctx.lineTo(from + i * step, at(v)) : ctx.moveTo(from, at(v)))
                        ctx.strokeStyle = chart.tint
                        ctx.lineWidth = 2
                        ctx.lineJoin = "round"
                        ctx.stroke()
                        ctx.lineTo(width, height)
                        ctx.lineTo(from, height)
                        ctx.closePath()
                        ctx.fillStyle = Qt.alpha(chart.tint, 0.16)
                        ctx.fill()
                    }
                    Connections {
                        target: chart
                        function onHistoryChanged() { plot.requestPaint() }
                    }
                }
            }
        }
    }

    // ---- Drives and network ----
    Card {
        anchors.top: graphs.bottom
        anchors.topMargin: 12
        width: graphs.width
        anchors.bottom: parent.bottom

        Words { x: 16; y: 12; text: "Drives"; font.pixelSize: 14; font.weight: 600 }
        Words {
            anchors.right: parent.right
            anchors.rightMargin: 16
            y: 13
            text: `\u2193 ${page.speed(net.data.downloadRate)}    \u2191 ${page.speed(net.data.uploadRate)}`
            color: page.theme.colors.textSecondary
            elide: Text.ElideNone
        }
        Grid {
            x: 16
            y: 40
            columns: 2
            columnSpacing: 24
            rowSpacing: 6
            Repeater {
                model: disks.drives
                Item {
                    id: drive
                    required property var modelData
                    width: (graphs.width - 56) / 2
                    height: 22
                    Words { text: `${drive.modelData.letter}:`; elide: Text.ElideNone }
                    Rectangle {
                        x: 28
                        y: 6
                        width: parent.width - 124
                        height: 7
                        radius: 4
                        color: page.theme.colors.control
                        Rectangle {
                            width: parent.width * drive.modelData.percent / 100
                            height: parent.height
                            radius: 4
                            color: drive.modelData.percent >= 95 ? page.theme.colors.critical
                                : drive.modelData.percent >= 85 ? page.theme.colors.warning : page.theme.colors.accent
                        }
                    }
                    Words { anchors.right: parent.right; text: `${page.gigabytes(drive.modelData.free)} free`; font.pixelSize: 11; color: page.theme.colors.textSecondary; elide: Text.ElideNone }
                }
            }
        }
    }

    // ---- Busiest programs ----
    Card {
        id: busy
        x: graphs.width + 12
        width: parent.width - x
        height: 352

        Row {
            x: 12
            y: 10
            spacing: 4
            Repeater {
                model: [["cpu", "CPU"], ["gpu", "GPU"], ["memory", "Memory"], ["vram", "VRAM"]]
                Rectangle {
                    id: chip
                    required property var modelData
                    width: 68
                    height: 26
                    radius: 13
                    color: page.by === modelData[0] ? page.theme.colors.accent : page.theme.colors.control
                    Words { anchors.centerIn: parent; text: chip.modelData[1]; font.pixelSize: 12; color: page.by === chip.modelData[0] ? page.theme.colors.textOnAccent : page.theme.colors.text }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.by = chip.modelData[0] }
                }
            }
        }
        Column {
            x: 16
            y: 48
            width: parent.width - 32
            Repeater {
                model: (page.busiest[page.by] ?? []).slice(0, 8)
                Item {
                    id: program
                    required property var modelData
                    width: parent.width
                    height: 37
                    Words { y: 8; width: parent.width - 90; text: program.modelData.count > 1 ? `${program.modelData.name} (${program.modelData.count})` : program.modelData.name }
                    Words {
                        anchors.right: parent.right
                        y: 8
                        text: page.by === "cpu" || page.by === "gpu" ? `${program.modelData.value.toFixed(1)}%` : page.gigabytes(program.modelData.value)
                        color: page.theme.colors.textSecondary
                        elide: Text.ElideNone
                    }
                }
            }
        }
    }

    // ---- Shortcuts ----
    Card {
        id: tools
        x: busy.x
        anchors.top: busy.bottom
        anchors.topMargin: 12
        width: busy.width
        anchors.bottom: parent.bottom

        Words { x: 16; y: 10; text: "Shortcuts"; font.pixelSize: 14; font.weight: 600 }
        Text {
            anchors.right: parent.right
            anchors.rightMargin: 16
            y: 10
            text: "\ue70f"
            font.family: page.theme.popup.iconFont.family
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

        Flickable {
            y: 36
            anchors.horizontalCenter: parent.horizontalCenter
            width: deck.width
            height: parent.height - y - 8
            contentHeight: deck.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Grid {
                id: deck
                columns: 3
                spacing: 6
                Repeater {
                    model: page.store ? page.store.items("system") : []
                    Rectangle {
                        id: shortcut
                        required property var modelData
                        width: 94
                        height: 58
                        radius: 12
                        color: hit.containsMouse ? page.theme.colors.hover : page.theme.colors.control
                        scale: hit.pressed ? 0.94 : 1
                        Behavior on scale { NumberAnimation { duration: 120 } }
                        ShortcutIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 8
                            size: 24
                            theme: page.theme
                            picture: shortcut.modelData.icon ?? ""
                            symbol: shortcut.modelData.glyph ?? ""
                            letters: shortcut.modelData.text ?? ""
                            name: shortcut.modelData.name
                            nerd: !!shortcut.modelData.nerd
                            tone: shortcut.modelData.tone ?? ""
                            matched: page.store?.matched ?? true
                        }
                        Words { x: 4; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; y: 36; text: shortcut.modelData.name; font.pixelSize: 11 }
                        MouseArea {
                            id: hit
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.open(Array.from(shortcut.modelData.run))
                        }
                    }
                }
            }
        }
    }
}

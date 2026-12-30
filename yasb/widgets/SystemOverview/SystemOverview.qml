pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import Yasb
import Yasb.Bar
import "../Ink"
import Yasb.Common
import Yasb.Themes

// One item for the whole PC. Usage comes from YASB's own monitors; temperatures,
// fans and warnings come from Nexus through yasb-panel (read tools only).
Item {
    id: root

    required property BarBase bar
    readonly property Theme theme: bar.theme
    readonly property string edge: bar.edge
    readonly property string family: theme.popup.font.family

    property var nexus: ({})
    property var cpuHistory: []
    property var gpuHistory: []
    property var netHistory: []
    property bool showing: false    // traces only animate while the pop-up is up
    // The card whose programs are listed: "cpu", "gpu", "memory", "vram" or none
    property string picked: ""
    property var programs: ({})
    readonly property var rows: picked ? programs[picked] ?? [] : []

    // A row's share of the whole, in percent
    function share(value) {
        if (picked === "memory")
            return programs.ramTotal ? 100 * value / programs.ramTotal : 0
        if (picked === "vram")
            return gpu.data.mem_total ? 100 * value / gpu.data.mem_total : 0
        return value
    }

    readonly property real cpuLoad: cpu.data.percent.total
    readonly property real gpuLoad: gpu.data.utilization
    readonly property real ramLoad: memory.data.virtual.percent
    readonly property int hotGpu: gpu.data.temp >= 90 ? 2 : gpu.data.temp >= 83 ? 1 : 0
    readonly property int level: Math.max(nexus.level ?? 0, hotGpu)
    readonly property color alertColor: level >= 2 ? theme.colors.critical : level === 1 ? theme.colors.warning : theme.colors.text

    function keep(list, value) { return [...list, value].slice(-41) }
    function gigabytes(bytes) {
        return bytes >= 1099511627776 ? `${(bytes / 1099511627776).toFixed(1)} TB` : `${(bytes / 1073741824).toFixed(bytes < 107374182400 ? 1 : 0)} GB`
    }
    function rate(bytes) {
        return bytes >= 1048576 ? `${(bytes / 1048576).toFixed(1)} MB/s` : `${(bytes / 1024).toFixed(0)} KB/s`
    }
    function degrees(value) { return typeof value === "number" && value > 0 ? `${value.toFixed(0)}\u00B0` : "--" }
    function heat(load, hot) {
        return hot >= 2 || load >= 95 ? theme.colors.critical : hot === 1 || load >= 80 ? theme.colors.warning : theme.colors.accent
    }

    CpuMonitor { id: cpu; updateInterval: 2000; onDataChanged: root.cpuHistory = root.keep(root.cpuHistory, cpu.data.percent.total) }
    GpuMonitor { id: gpu; onDataChanged: root.gpuHistory = root.keep(root.gpuHistory, gpu.data.utilization) }
    MemoryMonitor { id: memory }
    DiskMonitor { id: disks }
    NetworkTrafficMonitor { id: net; onDataChanged: root.netHistory = root.keep(root.netHistory, net.data.downloadRate) }

    Process {
        command: ["{{HOME_FWD}}/.config/yasb/yasb-query.exe", "overview"]
        format: "json"
        interval: popup.visible ? 2000 : 5000
        onFinished: root.nexus = data ?? ({})
        onFailed: root.nexus = ({})
    }

    Process {
        id: lister
        readonly property bool wanted: popup.visible && root.picked !== ""
        command: ["{{HOME_FWD}}/.config/yasb/yasb-query.exe", "top"]
        format: "json"
        interval: wanted ? 2500 : 0
        onWantedChanged: if (wanted) run()
        onFinished: root.programs = data ?? ({})
    }

    implicitWidth: 30
    implicitHeight: 30

    function togglePopup() {
        if (popup.visible) {
            popup.close()
        } else {
            popup.place(root, root.edge, root.bar.height - root.mapToItem(null, 0, 0).y - root.height, "center")
            popup.open()
        }
    }

    Component.onDestruction: popup.hide()

    Connections {
        target: root.Window.window
        function onVisibleChanged() {
            if (!root.Window.window?.visible)
                popup.hide()
        }
    }

    component Words: Text {
        font.family: root.family
        font.pixelSize: 12
        color: root.theme.colors.text
        elide: Text.ElideRight
    }

    // A level that glides to each new reading
    component Pillar: Rectangle {
        property real level: 0
        property color tint: root.theme.colors.accent

        width: 4
        height: 16
        radius: 2
        color: root.theme.colors.control

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            radius: 2
            height: Math.max(3, parent.height * Math.max(0, Math.min(100, parent.level)) / 100)
            color: parent.tint
            Behavior on height { SmoothedAnimation { velocity: -1; duration: 700; easing.type: Easing.InOutSine } }
            Behavior on color { ColorAnimation { duration: 500 } }
        }
    }

    // Scrolls left without stopping: each new point slides in over one update
    component Trace: Item {
        id: trace

        property var values: []
        property real ceiling: 100
        property color tint: root.theme.colors.accent
        property int step: 2000
        property real slide: 0
        readonly property real gap: width / 39

        clip: true
        onValuesChanged: if (root.showing) scroll.restart()

        NumberAnimation { id: scroll; target: trace; property: "slide"; from: 1; to: 0; duration: trace.step }

        Shape {
            x: trace.slide * trace.gap - trace.gap
            width: trace.width + trace.gap
            height: trace.height
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: "transparent"
                strokeColor: trace.tint
                strokeWidth: 1.5
                joinStyle: ShapePath.RoundJoin

                PathPolyline {
                    path: trace.values.map((value, index) => Qt.point(
                        trace.width + trace.gap - (trace.values.length - 1 - index) * trace.gap,
                        2 + (trace.height - 4) * (1 - Math.max(0, Math.min(1, value / trace.ceiling)))))
                }
            }
        }
    }

    component Card: Rectangle {
        id: card

        property string title
        property string value
        property string detail
        property var history: []
        property real ceiling: 100
        property real level: -1
        property color tint: root.theme.colors.accent
        // Set on the cards that can list their programs
        property string key

        width: 172
        height: 108
        radius: 12
        color: key && over.containsMouse ? root.theme.colors.hover : root.theme.colors.card
        border.width: key && root.picked === key ? 1.5 : 0
        border.color: root.theme.colors.accent

        MouseArea {
            id: over
            anchors.fill: parent
            enabled: card.key !== ""
            hoverEnabled: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.picked = root.picked === card.key ? "" : card.key
        }

        Words { x: 12; y: 9; text: card.title; color: root.theme.colors.textTertiary; font.pixelSize: 11 }
        Words { x: 12; y: 23; text: card.value; font.pixelSize: 24; font.weight: 600 }
        Words { x: 12; y: 55; width: parent.width - 24; text: card.detail; color: root.theme.colors.textSecondary; font.pixelSize: 11 }

        Trace {
            x: 12
            y: 76
            width: parent.width - 24
            height: 24
            visible: card.level < 0
            values: card.history
            ceiling: card.ceiling
            tint: card.tint
        }

        Rectangle {
            x: 12
            y: 86
            width: parent.width - 24
            height: 5
            radius: 3
            visible: card.level >= 0
            color: root.theme.colors.control

            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, card.level / 100))
                height: parent.height
                radius: 3
                color: card.tint
                Behavior on width { NumberAnimation { duration: 700; easing.type: Easing.InOutSine } }
            }
        }
    }

    HoverHandler { id: hover }

    // A ring that fills and heats up with the hotter of the two chips
    Item {
        id: dial

        readonly property real hottest: Math.max(root.nexus.temp ?? 0, gpu.data.temp ?? 0)
        // 30 degrees is an empty ring, 95 a full one
        property real fill: Math.max(0, Math.min(1, (hottest - 30) / 65))
        readonly property int pressure: Math.max(root.level, hottest >= 85 ? 2 : hottest >= 75 ? 1 : 0)
        property color tint: pressure >= 2 ? root.theme.colors.critical : pressure === 1 ? root.theme.colors.accent : root.theme.colors.warning
        Behavior on fill { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
        Behavior on tint { ColorAnimation { duration: 600 } }

        anchors.centerIn: parent
        width: 28
        height: 28
        scale: hover.hovered ? 1.12 : 1
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        // Under pressure it pulses, faster the hotter it gets
        Rectangle {
            id: glow

            anchors.fill: parent
            radius: width / 2
            color: dial.tint
            opacity: 0

            SequentialAnimation on opacity {
                running: dial.pressure > 0 && dial.visible
                loops: Animation.Infinite
                onRunningChanged: if (!running) glow.opacity = 0
                NumberAnimation { to: 0.35; duration: dial.pressure >= 2 ? 350 : 900; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0.05; duration: dial.pressure >= 2 ? 350 : 900; easing.type: Easing.InOutSine }
            }
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: Qt.alpha(dial.tint, 0.22)
                strokeWidth: 2.5
                fillColor: "transparent"
                PathAngleArc { centerX: 14; centerY: 14; radiusX: 12.5; radiusY: 12.5; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: dial.tint
                strokeWidth: 2.5
                capStyle: ShapePath.RoundCap
                fillColor: "transparent"
                PathAngleArc { centerX: 14; centerY: 14; radiusX: 12.5; radiusY: 12.5; startAngle: -90; sweepAngle: 360 * dial.fill }
            }
        }

        Words {
            anchors.centerIn: parent
            text: dial.hottest > 0 ? dial.hottest.toFixed(0) : "--"
            color: root.alertColor
            font.pixelSize: 11
            font.weight: 600
            elide: Text.ElideNone
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => mouse.button === Qt.LeftButton ? root.togglePopup() : manager.start()
    }

    Process { id: manager; command: ["taskmgr.exe"] }

    ToolTip {
        popupType: Popup.Window
        y: parent.height + 12
        visible: hover.hovered && !popup.visible
        delay: 300
        text: `System: CPU ${root.cpuLoad.toFixed(0)}%, GPU ${root.gpuLoad.toFixed(0)}%, memory ${root.ramLoad.toFixed(0)}%`
    }

    BackdropPopup {
        id: popup

        property real reveal: 0

        objectName: "menu"
        title: "System"
        width: 556
        height: content.implicitHeight + 28
        anchor: root
        theme: root.theme
        backdropItem: surface
        enter: NumberAnimation { target: popup; property: "reveal"; to: 1; duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        exit: NumberAnimation { target: popup; property: "reveal"; to: 0; duration: root.theme.popup.closeDuration; easing.type: Easing.InCubic }
        onVisibleChanged: {
            root.showing = visible
            if (!visible) {
                reveal = 0
                root.picked = ""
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

            Column {
                opacity: Math.max(0, popup.reveal * 2 - 1)
                id: content

                x: 14
                y: 14
                width: parent.width - 28
                spacing: 6

                Words {
                    visible: (root.nexus.alerts?.length ?? 0) > 0 || root.hotGpu > 0 || !!root.nexus.note
                    width: parent.width
                    wrapMode: Text.WordWrap
                    bottomPadding: 4
                    text: [...(root.nexus.alerts ?? []), ...(root.hotGpu ? [`GPU is ${gpu.data.temp}\u00B0C`] : []), ...(root.nexus.note ? [root.nexus.note] : [])].join("  \u00B7  ")
                    color: root.level >= 2 ? root.theme.colors.critical : root.theme.colors.warning
                }

                Grid {
                    columns: 3
                    spacing: 6

                    Card {
                        title: "CPU"
                        key: "cpu"
                        value: `${root.cpuLoad.toFixed(0)}%`
                        detail: [root.degrees(root.nexus.temp) + "C", root.nexus.watts, root.nexus.mhz ? `${(root.nexus.mhz / 1000).toFixed(2)} GHz` : ""].filter(Boolean).join("  \u00B7  ")
                        history: root.cpuHistory
                        tint: root.heat(root.cpuLoad, root.nexus.temp >= 92 ? 2 : root.nexus.temp >= 85 ? 1 : 0)
                    }
                    Card {
                        title: "GPU"
                        key: "gpu"
                        value: `${root.gpuLoad.toFixed(0)}%`
                        detail: `${gpu.data.temp}\u00B0C  \u00B7  ${gpu.data.power_draw.toFixed(0)} W`
                        history: root.gpuHistory
                        tint: root.heat(root.gpuLoad, root.hotGpu)
                    }
                    Card {
                        title: "Network"
                        value: `\u2193 ${root.rate(net.data.downloadRate)}`
                        detail: `\u2191 ${root.rate(net.data.uploadRate)}`
                        history: root.netHistory
                        ceiling: Math.max(1048576, ...root.netHistory)
                        tint: root.theme.colors.warning
                    }
                    Card {
                        title: "Memory"
                        key: "memory"
                        value: `${root.ramLoad.toFixed(0)}%`
                        detail: `${root.gigabytes(memory.data.virtual.used)} of ${root.gigabytes(memory.data.virtual.total)}`
                        level: root.ramLoad
                        tint: root.heat(root.ramLoad, 0)
                    }
                    Card {
                        title: "Video memory"
                        key: "vram"
                        value: gpu.data.mem_total ? `${(100 * gpu.data.mem_used / gpu.data.mem_total).toFixed(0)}%` : "--"
                        detail: `${root.gigabytes(gpu.data.mem_used)} of ${root.gigabytes(gpu.data.mem_total)}`
                        level: gpu.data.mem_total ? 100 * gpu.data.mem_used / gpu.data.mem_total : 0
                        tint: root.heat(level, 0)
                    }
                    Card {
                        title: "Liquid"
                        value: typeof root.nexus.liquid === "number" ? `${root.nexus.liquid.toFixed(0)}\u00B0C` : "--"
                        detail: root.nexus.board || ""
                        level: typeof root.nexus.liquid === "number" ? (root.nexus.liquid - 20) * 100 / 35 : 0
                        tint: root.heat(0, root.nexus.liquid >= 55 ? 2 : root.nexus.liquid >= 45 ? 1 : 0)
                    }
                }

                // The picked card's programs, in place of cooling and drives
                Item {
                    visible: root.picked !== ""
                    width: parent.width
                    height: 24

                    Words {
                        anchors.bottom: parent.bottom
                        text: `Using the most ${({ cpu: "CPU", gpu: "GPU", memory: "memory", vram: "video memory" })[root.picked] ?? ""}`
                        color: root.theme.colors.textTertiary
                        font.pixelSize: 11
                    }
                }
                Words {
                    visible: root.picked !== "" && root.rows.length === 0
                    text: root.programs.cpu ? "Nothing is using it right now" : "Reading\u2026"
                    color: root.theme.colors.textTertiary
                }
                Repeater {
                    model: root.rows

                    Item {
                        id: program

                        required property var modelData
                        readonly property real part: root.share(modelData.value)

                        width: content.width
                        height: 20

                        Words {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 180
                            text: program.modelData.count > 1 ? `${program.modelData.name}  \u00D7${program.modelData.count}` : program.modelData.name
                        }
                        Rectangle {
                            x: 188
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 188 - 126
                            height: 5
                            radius: 3
                            color: root.theme.colors.control
                            Rectangle {
                                width: parent.width * Math.max(0, Math.min(1, program.part / 100))
                                height: parent.height
                                radius: 3
                                color: root.theme.colors.accent
                                Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
                            }
                        }
                        Words {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.picked === "memory" || root.picked === "vram"
                                ? `${root.gigabytes(program.modelData.value)}  \u00B7  ${program.part.toFixed(0)}%`
                                : `${program.part.toFixed(1)}%`
                            color: root.theme.colors.textSecondary
                        }
                    }
                }

                Words { topPadding: 6; text: "Cooling"; color: root.theme.colors.textTertiary; font.pixelSize: 11; visible: root.picked === "" && (root.nexus.cooling?.length ?? 0) > 0 }

                Repeater {
                    model: root.picked === "" ? (root.nexus.cooling ?? []).filter(row => row[0] !== "Liquid") : []

                    Item {
                        id: fan

                        required property var modelData

                        width: content.width
                        height: 17

                        Words { width: parent.width - 150; text: fan.modelData[0] }
                        Words { anchors.right: parent.right; text: fan.modelData[1]; color: root.theme.colors.textSecondary }
                    }
                }

                Words { topPadding: 6; text: "Drives"; color: root.theme.colors.textTertiary; font.pixelSize: 11; visible: root.picked === "" }

                Grid {
                    visible: root.picked === ""
                    columns: 2
                    columnSpacing: 16
                    rowSpacing: 4

                    Repeater {
                        model: disks.drives

                        Item {
                            id: drive

                            required property var modelData

                            width: (content.width - 16) / 2
                            height: 17

                            Words { text: `${drive.modelData.letter}:` }
                            Rectangle {
                                x: 26
                                y: 6
                                width: parent.width - 112
                                height: 5
                                radius: 3
                                color: root.theme.colors.control
                                Rectangle {
                                    width: parent.width * drive.modelData.percent / 100
                                    height: parent.height
                                    radius: 3
                                    color: root.heat(drive.modelData.percent >= 95 ? 95 : drive.modelData.percent >= 88 ? 80 : 0, 0)
                                    Behavior on width { NumberAnimation { duration: 700; easing.type: Easing.InOutSine } }
                                }
                            }
                            Words { anchors.right: parent.right; text: `${root.gigabytes(drive.modelData.free)} free`; color: root.theme.colors.textSecondary; font.pixelSize: 11 }
                        }
                    }
                }
            }
        }
    }
}

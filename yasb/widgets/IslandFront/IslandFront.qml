pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Shapes
import Yasb

// The big view of the island: clock, weather, AI usage, calendar, media and this PC at once.
// Island.qml owns the window; this only draws what goes in it.
Item {
    id: dash

    required property var theme
    required property var player
    required property var weather
    required property real now
    required property var glyphFor
    property bool shown: false
    // NotificationCenter and the calendar privacy switch live in Island.qml
    required property var alerts
    required property var bluetooth
    required property bool hideMoney
    required property var money

    signal closeRequested
    signal privacyToggled

    readonly property date today: new Date(now)

    component Words: Text {
        color: dash.theme.colors.text
        font.family: dash.theme.popup.font.family
        font.pixelSize: 13
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    component Faint: Words {
        color: dash.theme.colors.textTertiary
        font.pixelSize: 11
    }

    // A card that arrives a moment after the one before it
    component Tile: Rectangle {
        id: tile

        property int order: 0
        property real arrived: 0

        radius: 18
        color: dash.theme.colors.card
        opacity: arrived
        scale: 0.9 + 0.1 * arrived

        SequentialAnimation {
            id: enter
            PauseAnimation { duration: 120 + tile.order * 55 }
            NumberAnimation { target: tile; property: "arrived"; to: 1; duration: 320; easing.type: Easing.OutCubic }
        }

        Connections {
            target: dash
            function onShownChanged() {
                enter.stop()
                if (dash.shown) {
                    tile.arrived = 0
                    enter.start()
                }
            }
        }
        Component.onCompleted: if (dash.shown) enter.start()
    }

    component Dial: Item {
        id: dial

        property string title
        property string detail
        property real level: 0
        property real drawn: level

        width: 130
        height: 116

        Behavior on drawn { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }

        Shape {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 84
            height: 84
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 7
                strokeColor: dash.theme.colors.control
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 42; centerY: 42; radiusX: 37; radiusY: 37; startAngle: 135; sweepAngle: 270 }
            }
            ShapePath {
                strokeWidth: 7
                strokeColor: dial.level >= 0.95 ? dash.theme.colors.critical : dial.level >= 0.7 ? dash.theme.colors.warning : dash.theme.colors.accent
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 42; centerY: 42; radiusX: 37; radiusY: 37; startAngle: 135; sweepAngle: 270 * Math.max(0.01, Math.min(1, dial.drawn)) }
            }
        }
        Words {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 30
            text: `${Math.round(100 * dial.level)}%`
            font.pixelSize: 18
            font.weight: 600
        }
        Words { anchors.horizontalCenter: parent.horizontalCenter; y: 80; text: dial.title; font.pixelSize: 11; font.weight: 600 }
        Faint { anchors.horizontalCenter: parent.horizontalCenter; y: 97; text: dial.detail }
    }

    component Switch_: Rectangle {
        id: flick

        property string label
        property bool on: false
        signal pressed

        width: 65
        height: 34
        radius: 17
        color: on ? dash.theme.colors.accent : dash.theme.colors.control
        opacity: enabled ? 1 : 0.4
        Behavior on color { ColorAnimation { duration: 200 } }

        Words {
            anchors.centerIn: parent
            text: flick.label
            font.pixelSize: 12
            color: flick.on ? dash.theme.colors.textOnAccent : dash.theme.colors.text
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: flick.pressed()
        }
    }

    component Button: Rectangle {
        id: button

        property string glyph
        property bool primary: false
        signal pressed

        width: primary ? 44 : 34
        height: width
        radius: width / 2
        color: primary ? dash.theme.colors.accent : over.containsMouse ? dash.theme.colors.hover : "transparent"
        opacity: enabled ? 1 : 0.3

        Text {
            anchors.centerIn: parent
            text: button.glyph
            color: button.primary ? dash.theme.colors.textOnAccent : dash.theme.colors.text
            font.family: dash.theme.popup.iconFont.family
            font.pixelSize: 16
        }
        MouseArea {
            id: over
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.pressed()
        }
    }

    Process {
        id: agenda
        command: ["pwsh", "-NoProfile", "-File", "{{HOME_FWD}}/.config/yasb/calendar.ps1"]
        format: "json"
        interval: 300000
        active: dash.shown
    }

    Process {
        id: usage
        readonly property bool wanted: dash.shown
        command: ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "{{HOME_FWD}}/.config/yasb/ai_usage.ps1"]
        format: "json"
        interval: 120000
        onWantedChanged: if (wanted) run()
    }

    // ---- Left: time, weather, AI ----
    Column {
        width: 300
        height: parent.height
        spacing: 10

        Tile {
            order: 0
            width: parent.width
            height: 120

            Column {
                anchors.centerIn: parent
                Words {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(dash.today, "h:mm AP")
                    font.pixelSize: 44
                    font.weight: 600
                    color: dash.theme.colors.accent
                    elide: Text.ElideNone
                }
                Words {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(dash.today, "dddd, MMMM d")
                    color: dash.theme.colors.textSecondary
                }
            }
        }

        Tile {
            order: 1
            width: parent.width
            height: 214

            Row {
                x: 16
                y: 14
                spacing: 12
                Words { text: dash.glyphFor(dash.weather.condition); font.pixelSize: 34 }
                Words { text: dash.weather.values.temp; font.pixelSize: 30; font.weight: 600; elide: Text.ElideNone }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Words { width: 130; text: dash.weather.values.condition_text }
                    Faint { width: 130; text: dash.weather.values.location }
                }
            }
            Column {
                x: 16
                y: 76
                width: parent.width - 32
                Repeater {
                    model: dash.weather.days.slice(0, 5)
                    Item {
                        id: forecast
                        required property var modelData
                        required property int index
                        width: parent.width
                        height: 26
                        Words { anchors.verticalCenter: parent.verticalCenter; text: forecast.index === 0 ? "Today" : Qt.locale().dayName(forecast.modelData.weekday, Locale.ShortFormat); font.pixelSize: 12; color: dash.theme.colors.textSecondary }
                        Words { x: 110; anchors.verticalCenter: parent.verticalCenter; text: dash.glyphFor(forecast.modelData.condition); font.pixelSize: 14 }
                        Words { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: `${forecast.modelData.highText} / ${forecast.modelData.lowText}`; font.pixelSize: 12; elide: Text.ElideNone }
                    }
                }
            }
        }

        Tile {
            order: 2
            width: parent.width
            height: 128

            Column {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                Words { text: "AI usage, 5 hour window"; font.weight: 600 }

                Repeater {
                    model: [{ key: "claude", name: "Claude", tint: dash.theme.colors.accent }, { key: "chatgpt", name: "ChatGPT", tint: dash.theme.colors.warning }]

                    Column {
                        id: service
                        required property var modelData
                        readonly property real used: usage.data?.[modelData.key + "_five"] ?? 0
                        readonly property real week: usage.data?.[modelData.key + "_week"] ?? 0
                        width: parent.width
                        spacing: 5

                        Item {
                            width: parent.width
                            height: 16
                            Words { text: service.modelData.name; font.pixelSize: 12 }
                            Faint { anchors.right: parent.right; text: usage.data ? `${Math.round(service.used)}%  \u00B7  week ${Math.round(service.week)}%` : "\u2026" }
                        }
                        Rectangle {
                            width: parent.width
                            height: 6
                            radius: 3
                            color: dash.theme.colors.control
                            Rectangle {
                                width: parent.width * Math.max(0, Math.min(100, service.used)) / 100
                                height: parent.height
                                radius: 3
                                color: service.modelData.tint
                                Behavior on width { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- Left, below: quick switches and the newest alerts ----
    Tile {
        order: 4
        y: 482
        width: 300
        height: dash.height - y

        // Read only while the dashboard is open
        Loader {
            anchors.fill: parent
            anchors.margins: 10
            active: dash.shown
            sourceComponent: Column {
                spacing: 6

                WifiNetworks { id: wifi; watching: true }
                Process {
                    id: pin
                    property bool pinned: false
                    function flip() {
                        command = [...base, "-Toggle"]
                        run()
                    }
                    readonly property var base: ["pwsh", "-NoProfile", "-File", "{{HOME_FWD}}/.config/yasb/dock_pin.ps1"]
                    command: base
                    format: "json"
                    onFinished: pinned = data?.pinned ?? false
                    Component.onCompleted: run()
                }

                Row {
                    spacing: 6
                    Switch_ {
                        label: "Wi-Fi"
                        on: wifi.available && wifi.enabled
                        onPressed: wifi.setEnabled(!wifi.enabled)
                    }
                    Switch_ {
                        label: "Bluetooth"
                        on: bluetooth.radioOn
                        onPressed: bluetooth.setRadio(!bluetooth.radioOn)
                    }
                    Switch_ {
                        label: "Quiet"
                        on: dash.alerts.doNotDisturb
                        enabled: dash.alerts.doNotDisturbAvailable
                        onPressed: dash.alerts.setDoNotDisturb(!dash.alerts.doNotDisturb)
                    }
                    Switch_ {
                        label: "Pin dock"
                        on: pin.pinned
                        onPressed: pin.flip()
                    }
                }

                Process {
                    id: flipper
                    command: ["conhost.exe", "--headless", "pwsh", "-NoProfile", "-File", "{{HOME_FWD}}/.config/yasb/flip_bars.ps1"]
                }
                Process {
                    id: second
                    property bool shown: true
                    function flip() {
                        command = [...base, "-Toggle"]
                        run()
                    }
                    readonly property var base: ["pwsh", "-NoProfile", "-File", "{{HOME_FWD}}/.config/yasb/second_bar.ps1"]
                    command: base
                    format: "json"
                    onFinished: shown = data?.on ?? true
                    Component.onCompleted: run()
                }

                Row {
                    spacing: 6
                    Switch_ {
                        width: 136
                        height: 28
                        label: "Flip bars"
                        onPressed: flipper.start()
                    }
                    Switch_ {
                        width: 136
                        height: 28
                        label: "Second bar"
                        on: second.shown
                        onPressed: second.flip()
                    }
                }

                Faint {
                    visible: dash.alerts.count === 0
                    topPadding: 8
                    text: "No new alerts"
                }
                Repeater {
                    model: Array.from(dash.alerts.notifications).slice(0, 1)
                    Rectangle {
                        id: alert
                        required property var modelData
                        width: parent.width
                        height: 40
                        radius: 10
                        color: dash.theme.colors.control
                        Column {
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 20
                            Words { width: parent.width; text: alert.modelData.title || alert.modelData.appName; font.pixelSize: 12; font.weight: 600 }
                            Faint { width: parent.width; text: alert.modelData.body.replace(/\n/g, " ") }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                dash.alerts.activate(alert.modelData.id)
                                dash.closeRequested()
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- Middle: the month and what is coming ----
    Column {
        x: 310
        width: 360
        height: parent.height
        spacing: 10

        Tile {
            order: 1
            width: parent.width
            height: 258

            Words { x: 16; y: 12; text: Qt.formatDateTime(dash.today, "MMMM yyyy"); font.weight: 600 }
            DayOfWeekRow {
                id: weekdays
                x: 10
                y: 40
                width: parent.width - 20
                delegate: Faint {
                    required property string shortName
                    text: shortName.slice(0, 2)
                    horizontalAlignment: Text.AlignHCenter
                }
            }
            MonthGrid {
                x: 10
                anchors.top: weekdays.bottom
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                width: parent.width - 20
                month: dash.today.getMonth()
                year: dash.today.getFullYear()

                delegate: Item {
                    id: day
                    required property var model

                    Rectangle {
                        anchors.centerIn: parent
                        width: 26
                        height: 26
                        radius: 13
                        visible: day.model.today
                        color: dash.theme.colors.accent
                    }
                    Words {
                        anchors.centerIn: parent
                        text: day.model.day
                        font.pixelSize: 12
                        color: day.model.today ? dash.theme.colors.textOnAccent
                            : day.model.month === dash.today.getMonth() ? dash.theme.colors.text : dash.theme.colors.textTertiary
                    }
                }
            }
        }

        Tile {
            id: coming
            order: 3
            width: parent.width
            height: parent.height - 268

            readonly property var events: (agenda.data?.events ?? []).filter(e => e.end > dash.now)

            Words { x: 16; y: 12; text: "Coming up"; font.weight: 600 }
            Faint {
                anchors.right: parent.right
                anchors.rightMargin: 16
                y: 14
                text: dash.hideMoney ? "Show amounts" : "Hide amounts"
                color: dash.hideMoney ? dash.theme.colors.accent : dash.theme.colors.textTertiary
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -8
                    cursorShape: Qt.PointingHandCursor
                    onClicked: dash.privacyToggled()
                }
            }
            Faint {
                anchors.centerIn: parent
                visible: coming.events.length === 0
                text: !agenda.data ? "Reading your calendar\u2026" : agenda.data.state === "none" ? "No calendar linked yet" : "Nothing in the next two weeks"
            }
            ListView {
                x: 10
                y: 38
                width: parent.width - 20
                height: parent.height - 48
                clip: true
                spacing: 6
                model: coming.events
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: event
                    required property var modelData
                    width: ListView.view.width
                    height: 44
                    radius: 12
                    color: dash.theme.colors.control

                    Rectangle { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 3; height: 26; radius: 2; color: dash.theme.colors.accent }
                    Column {
                        x: 22
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 32
                        Words { width: parent.width; text: dash.hideMoney ? dash.money(event.modelData.title) : event.modelData.title; font.weight: 600; font.pixelSize: 12 }
                        Faint {
                            width: parent.width
                            text: [event.modelData.calendar, Qt.formatDateTime(new Date(event.modelData.start), event.modelData.allDay ? "ddd d MMM" : "ddd d MMM  h:mm AP"), event.modelData.location].filter(Boolean).join("  \u00B7  ")
                        }
                    }
                }
            }
        }
    }

    // ---- Right: media and this PC ----
    Column {
        x: 680
        width: parent.width - 680
        height: parent.height
        spacing: 10

        Tile {
            order: 2
            width: parent.width
            height: 300

            AudioLevels {
                id: levels
                bands: 32
                framerate: 30
                running: dash.shown
            }

            Item {
                id: art
                anchors.horizontalCenter: parent.horizontalCenter
                y: 18
                width: 140
                height: 140

                Image {
                    id: cover
                    anchors.fill: parent
                    source: dash.player.thumbnail
                    sourceSize: Qt.size(280, 280)
                    fillMode: Image.PreserveAspectCrop
                    visible: false
                }
                Rectangle { id: round; anchors.fill: parent; radius: 20; visible: false; layer.enabled: true }
                Rectangle { anchors.fill: parent; radius: 20; color: dash.theme.colors.control }
                Text {
                    anchors.centerIn: parent
                    visible: cover.status !== Image.Ready
                    text: "\ue8d6"
                    color: dash.theme.colors.textTertiary
                    font.family: dash.theme.popup.iconFont.family
                    font.pixelSize: 48
                }
                MultiEffect {
                    anchors.fill: parent
                    source: cover
                    maskEnabled: true
                    maskSource: round
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1
                    visible: cover.status === Image.Ready
                }
            }

            // Sound bars that move with what is playing
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 166
                height: 22
                spacing: 3
                Repeater {
                    model: 32
                    Rectangle {
                        required property int index
                        anchors.bottom: parent.bottom
                        width: 4
                        radius: 2
                        height: 3 + 19 * (levels.levels[index] ?? 0)
                        color: dash.theme.colors.accent
                    }
                }
            }

            Words {
                x: 16
                y: 194
                width: parent.width - 32
                horizontalAlignment: Text.AlignHCenter
                text: dash.player.available ? dash.player.title || "Unknown title" : "Nothing playing"
                font.weight: 600
                font.pixelSize: 15
            }
            Faint {
                x: 16
                y: 216
                width: parent.width - 32
                horizontalAlignment: Text.AlignHCenter
                text: dash.player.artist
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 244
                spacing: 10
                Button { anchors.verticalCenter: parent.verticalCenter; glyph: "\uf8ac"; enabled: dash.player.canPrevious; onPressed: dash.player.previous() }
                Button { primary: true; glyph: dash.player.playing ? "\uf8ae" : "\uf5b0"; enabled: dash.player.canPlayPause; onPressed: dash.player.playPause() }
                Button { anchors.verticalCenter: parent.verticalCenter; glyph: "\uf8ad"; enabled: dash.player.canNext; onPressed: dash.player.next() }
            }
        }

        Tile {
            order: 4
            width: parent.width
            height: parent.height - 310

            // The readers only run while the dashboard is open
            Loader {
                anchors.fill: parent
                active: dash.shown
                sourceComponent: Item {
                    id: machine

                    property var sensors: ({})

                    CpuMonitor { id: cpu }
                    GpuMonitor { id: gpu }
                    MemoryMonitor { id: memory }

                    Process {
                        command: ["{{HOME_FWD}}/.config/yasb/yasb-query.exe", "cpu-sensors"]
                        format: "json"
                        interval: 2000
                        onFinished: machine.sensors = data ?? ({})
                        onFailed: machine.sensors = ({})
                    }

                    Grid {
                        anchors.centerIn: parent
                        columns: 2
                        columnSpacing: 28
                        rowSpacing: 8

                        Dial {
                            title: "CPU"
                            level: cpu.data.percent.total / 100
                            detail: typeof machine.sensors.temp === "number" ? `${machine.sensors.temp.toFixed(0)}\u00B0C` : ""
                        }
                        Dial { title: "GPU"; level: gpu.data.utilization / 100; detail: `${gpu.data.temp}\u00B0C` }
                        Dial { title: "Memory"; level: memory.data.virtual.percent / 100; detail: `${(memory.data.virtual.used / 1073741824).toFixed(0)} GB` }
                        Dial { title: "VRAM"; level: gpu.data.mem_total ? gpu.data.mem_used / gpu.data.mem_total : 0; detail: `${(gpu.data.mem_used / 1073741824).toFixed(1)} GB` }
                    }
                }
            }
        }
    }
}

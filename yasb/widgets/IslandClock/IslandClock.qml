pragma ComponentBehavior: Bound

import QtQuick
import Yasb

// The island's clock page: the time here and elsewhere, a stopwatch, timers and alarms.
Item {
    id: page

    required property var theme
    required property var alarms
    required property var icons
    required property real now
    property bool shown: false

    readonly property date time: new Date(now)
    property var zones: []
    property int minutes: 20       // the custom timer
    property int hour: 7
    property int minute: 0
    property bool daily: false

    // Stopwatch
    property real startedAt: 0
    property real banked: 0
    property real tick: 0
    property var laps: []
    readonly property real elapsed: banked + (startedAt ? tick - startedAt : 0)

    function span(seconds) {
        const s = Math.max(0, Math.round(seconds))
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60)
        return (h ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(s % 60).padStart(2, "0")
    }
    function watch(ms) {
        const t = Math.floor(ms / 100)
        return Math.floor(t / 600) + ":" + String(Math.floor(t / 10) % 60).padStart(2, "0") + "." + t % 10
    }
    function time12(h, m) { return (h % 12 || 12) + ":" + String(m).padStart(2, "0") + (h < 12 ? " AM" : " PM") }

    Timer { interval: 100; repeat: true; running: page.startedAt > 0 && page.shown; triggeredOnStart: true; onTriggered: page.tick = Date.now() }

    Process {
        command: ["pwsh", "-NoProfile", "-File", "{{HOME_FWD}}/.config/yasb/clock_zones.ps1"]
        format: "json"
        interval: 3600000
        onFinished: page.zones = data?.length ? Array.from(data) : []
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

    component Pill: Rectangle {
        id: pill
        property string text
        property bool lit: false
        signal pressed
        width: Math.max(36, word.implicitWidth + 22)
        height: 30
        radius: 15
        color: lit ? page.theme.colors.accent : hit.containsMouse ? page.theme.colors.hover : page.theme.colors.control
        Words { id: word; anchors.centerIn: parent; text: pill.text; font.pixelSize: 12; elide: Text.ElideNone; color: pill.lit ? page.theme.colors.textOnAccent : page.theme.colors.text }
        MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pill.pressed() }
    }

    // A number that steps with a click above or below its middle, or the wheel
    component Stepper: Rectangle {
        id: stepper
        property string text
        signal stepped(int by)
        width: 52
        height: 56
        radius: 12
        color: page.theme.colors.control
        Words { anchors.centerIn: parent; text: stepper.text; font.pixelSize: 20; elide: Text.ElideNone }
        Words { anchors.horizontalCenter: parent.horizontalCenter; y: 1; text: "\u25b4"; font.pixelSize: 9; color: page.theme.colors.textTertiary }
        Words { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 1; text: "\u25be"; font.pixelSize: 9; color: page.theme.colors.textTertiary }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => stepper.stepped(mouse.y < height / 2 ? 1 : -1)
            onWheel: wheel => stepper.stepped(wheel.angleDelta.y > 0 ? 1 : -1)
        }
    }

    // ---- The time ----
    Card {
        id: face
        width: 340
        height: 390

        Item {
            id: dial
            width: 240
            height: 240
            anchors.horizontalCenter: parent.horizontalCenter
            y: 18

            Rectangle { anchors.fill: parent; radius: width / 2; color: page.theme.colors.control }
            Repeater {
                model: 60
                Item {
                    id: mark
                    required property int index
                    anchors.centerIn: parent
                    rotation: index * 6
                    Rectangle {
                        x: -width / 2
                        y: -114
                        width: mark.index % 5 ? 1 : 3
                        height: mark.index % 5 ? 6 : 12
                        radius: 1
                        color: mark.index <= page.time.getSeconds() ? page.theme.colors.accent : page.theme.colors.textTertiary
                    }
                }
            }
            Repeater {
                model: [
                    { turn: (page.time.getHours() % 12 + page.time.getMinutes() / 60) * 30, reach: 62, thick: 7, warm: false },
                    { turn: (page.time.getMinutes() + page.time.getSeconds() / 60) * 6, reach: 92, thick: 5, warm: false },
                    { turn: page.time.getSeconds() * 6, reach: 98, thick: 2, warm: true }
                ]
                Item {
                    id: hand
                    required property var modelData
                    anchors.centerIn: parent
                    rotation: modelData.turn
                    Rectangle {
                        x: -width / 2
                        y: -hand.modelData.reach
                        width: hand.modelData.thick
                        height: hand.modelData.reach + 10
                        radius: width / 2
                        color: hand.modelData.warm ? page.theme.colors.accent : page.theme.colors.text
                    }
                }
            }
            Rectangle { anchors.centerIn: parent; width: 12; height: 12; radius: 6; color: page.theme.colors.accent }
        }
        Words { anchors.horizontalCenter: parent.horizontalCenter; y: 274; text: Qt.formatDateTime(page.time, "h:mm:ss AP"); font.pixelSize: 38; font.weight: 700; color: page.theme.colors.accent; elide: Text.ElideNone }
        Words { anchors.horizontalCenter: parent.horizontalCenter; y: 330; text: Qt.formatDateTime(page.time, "dddd, MMMM d, yyyy"); color: page.theme.colors.textSecondary; elide: Text.ElideNone }
    }

    // ---- Elsewhere ----
    Card {
        anchors.top: face.bottom
        anchors.topMargin: 12
        anchors.bottom: parent.bottom
        width: face.width

        Column {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 36
            spacing: 12
            Repeater {
                model: page.zones
                Item {
                    id: city
                    required property var modelData
                    // The city's wall clock, read back as UTC
                    readonly property date there: new Date(page.now + modelData.offset * 60000)
                    width: parent.width
                    height: 34
                    Words { anchors.verticalCenter: parent.verticalCenter; text: city.modelData.name; font.pixelSize: 14 }
                    Words {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: page.time12(city.there.getUTCHours(), city.there.getUTCMinutes())
                        font.pixelSize: 20
                        font.weight: 600
                        elide: Text.ElideNone
                    }
                }
            }
        }
    }

    // ---- Stopwatch ----
    Card {
        id: stopwatch
        x: face.width + 12
        width: 336
        height: parent.height

        Words { x: 18; y: 14; text: "Stopwatch"; font.pixelSize: 15; font.weight: 700 }
        Words { anchors.horizontalCenter: parent.horizontalCenter; y: 52; text: page.watch(page.elapsed); font.pixelSize: 52; font.weight: 700; elide: Text.ElideNone }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 128
            spacing: 8
            Pill {
                text: page.startedAt ? "Pause" : "Start"
                lit: true
                onPressed: {
                    page.tick = Date.now()
                    if (page.startedAt) {
                        page.banked += page.tick - page.startedAt
                        page.startedAt = 0
                    } else {
                        page.startedAt = page.tick
                    }
                }
            }
            Pill { text: "Lap"; onPressed: if (page.startedAt) page.laps = [Date.now() - page.startedAt + page.banked, ...page.laps] }
            Pill { text: "Reset"; onPressed: { page.startedAt = 0; page.banked = 0; page.laps = [] } }
        }
        ListView {
            x: 18
            y: 176
            width: parent.width - 36
            height: parent.height - 190
            clip: true
            model: page.laps
            boundsBehavior: Flickable.StopAtBounds
            delegate: Item {
                id: lap
                required property real modelData
                required property int index
                width: ListView.view.width
                height: 30
                Words { anchors.verticalCenter: parent.verticalCenter; text: "Lap " + (page.laps.length - lap.index); color: page.theme.colors.textSecondary }
                Words { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: page.watch(lap.modelData); elide: Text.ElideNone }
            }
        }
    }

    // ---- Timers ----
    Card {
        id: timers
        x: stopwatch.x + stopwatch.width + 12
        width: parent.width - x
        height: 300

        Words { x: 16; y: 14; text: "Timers"; font.pixelSize: 15; font.weight: 700 }
        Grid {
            x: 16
            y: 44
            columns: 6
            spacing: 4
            Repeater {
                model: [1, 5, 10, 15, 30, 60]
                Pill {
                    required property int modelData
                    text: modelData + "m"
                    onPressed: page.alarms.runTimer(modelData * 60, "")
                }
            }
        }
        Row {
            x: 16
            y: 84
            spacing: 8
            Stepper { text: page.minutes; onStepped: by => page.minutes = Math.max(1, Math.min(600, page.minutes + by)) }
            Words { anchors.verticalCenter: parent.verticalCenter; text: "minutes"; color: page.theme.colors.textSecondary; elide: Text.ElideNone }
            Pill { anchors.verticalCenter: parent.verticalCenter; text: "Start"; lit: true; onPressed: page.alarms.runTimer(page.minutes * 60, "") }
        }
        ListView {
            x: 12
            y: 150
            width: parent.width - 24
            height: parent.height - 160
            clip: true
            spacing: 6
            model: page.alarms.timers
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
                id: countdown
                required property var modelData
                readonly property real remaining: modelData.paused ? modelData.paused : Math.max(0, (modelData.endsAt - page.alarms.now) / 1000)
                width: ListView.view.width
                height: 40
                radius: 12
                color: page.theme.colors.control
                Words { x: 14; anchors.verticalCenter: parent.verticalCenter; text: page.span(countdown.remaining); font.pixelSize: 18; elide: Text.ElideNone }
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Pill {
                        text: countdown.modelData.paused ? "Resume" : "Pause"
                        onPressed: countdown.modelData.paused ? page.alarms.resumeTimer(countdown.modelData.id) : page.alarms.pauseTimer(countdown.modelData.id)
                    }
                    Pill { text: "\u00d7"; onPressed: page.alarms.cancelTimer(countdown.modelData.id) }
                }
            }
        }
    }

    // ---- Alarms ----
    Card {
        x: timers.x
        width: timers.width
        anchors.top: timers.bottom
        anchors.topMargin: 12
        anchors.bottom: parent.bottom

        Words { x: 16; y: 14; text: "Alarms"; font.pixelSize: 15; font.weight: 700 }
        Row {
            x: 16
            y: 44
            spacing: 6
            Stepper { text: page.hour % 12 || 12; onStepped: by => page.hour = (page.hour + by + 24) % 24 }
            Stepper { text: String(page.minute).padStart(2, "0"); onStepped: by => page.minute = (page.minute + by * 5 + 60) % 60 }
            Pill { anchors.verticalCenter: parent.verticalCenter; text: page.hour < 12 ? "AM" : "PM"; onPressed: page.hour = (page.hour + 12) % 24 }
            Pill { anchors.verticalCenter: parent.verticalCenter; text: page.daily ? "Daily" : "Once"; onPressed: page.daily = !page.daily }
            Pill { anchors.verticalCenter: parent.verticalCenter; text: "Add"; lit: true; onPressed: page.alarms.saveAlarm(0, page.hour, page.minute, page.daily ? [0, 1, 2, 3, 4, 5, 6] : [], "") }
        }
        ListView {
            x: 12
            y: 110
            width: parent.width - 24
            height: parent.height - 120
            clip: true
            spacing: 6
            model: page.alarms.alarms
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
                id: alarm
                required property var modelData
                width: ListView.view.width
                height: 40
                radius: 12
                color: page.theme.colors.control
                Words { x: 14; anchors.verticalCenter: parent.verticalCenter; text: page.time12(alarm.modelData.hour, alarm.modelData.minute); font.pixelSize: 16; opacity: alarm.modelData.on ? 1 : 0.45; elide: Text.ElideNone }
                Words { x: 104; anchors.verticalCenter: parent.verticalCenter; text: alarm.modelData.name || (alarm.modelData.days.length === 0 ? "Once" : alarm.modelData.days.length === 7 ? "Daily" : alarm.modelData.days.length + " days"); font.pixelSize: 11; color: page.theme.colors.textSecondary }
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Pill { text: alarm.modelData.on ? "On" : "Off"; lit: alarm.modelData.on; onPressed: page.alarms.turnAlarm(alarm.modelData.id, !alarm.modelData.on) }
                    Pill { text: "\u00d7"; onPressed: page.alarms.removeAlarm(alarm.modelData.id) }
                }
            }
        }
    }
}

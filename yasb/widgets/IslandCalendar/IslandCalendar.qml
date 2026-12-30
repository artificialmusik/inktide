pragma ComponentBehavior: Bound

import QtQuick
import Yasb

// The island's calendar page: a month with its events on the days, and the list
// for whichever day is chosen (or everything coming up).
Item {
    id: page

    required property var theme
    required property real now
    required property var money
    property bool hideMoney: false
    property bool shown: false
    signal privacyToggled
    signal closeRequested

    readonly property string yasb: "{{HOME_FWD}}/.config/yasb/"
    readonly property date today: new Date(now)
    property int shift: 0          // months from this one
    property string picked: ""     // a day's key, or "" for everything coming
    readonly property date first: new Date(today.getFullYear(), today.getMonth() + shift, 1)
    readonly property var events: (agenda.data?.events ?? []).filter(e => e.end > now)
    readonly property var days: {
        const out = {}
        for (const e of events) {
            // An event over several days shows on each of them
            const from = new Date(Math.max(e.start, new Date(today.getFullYear(), today.getMonth(), today.getDate())))
            for (let d = new Date(from.getFullYear(), from.getMonth(), from.getDate()); d.getTime() < e.end; d.setDate(d.getDate() + 1)) {
                const k = key(d)
                out[k] = (out[k] ?? []).concat([e])
            }
        }
        return out
    }
    readonly property var listed: picked === "" ? events : days[picked] ?? []

    function key(d) { return d.getFullYear() + "-" + d.getMonth() + "-" + d.getDate() }
    function title(e) { return hideMoney ? money(e.title) : e.title }
    function open(command) {
        launcher.command = command
        launcher.start()
        closeRequested()
    }

    onShownChanged: if (!shown) { shift = 0; picked = "" }

    Process {
        id: agenda
        command: ["pwsh", "-NoProfile", "-File", page.yasb + "calendar.ps1", "-Days", "45"]
        format: "json"
        interval: 300000
        active: page.shown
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
        width: word.implicitWidth + 22
        height: 28
        radius: 14
        color: lit ? page.theme.colors.accent : hit.containsMouse ? page.theme.colors.hover : page.theme.colors.control
        Words { id: word; anchors.centerIn: parent; text: pill.text; font.pixelSize: 12; elide: Text.ElideNone; color: pill.lit ? page.theme.colors.textOnAccent : page.theme.colors.text }
        MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pill.pressed() }
    }

    // ---- The month ----
    Card {
        id: month
        width: 692
        height: parent.height

        Words { x: 18; y: 14; text: Qt.formatDateTime(page.first, "MMMM yyyy"); font.pixelSize: 22; font.weight: 700; elide: Text.ElideNone }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 14
            y: 15
            spacing: 6
            Pill { text: "\u2039"; onPressed: page.shift-- }
            Pill { text: "Today"; onPressed: { page.shift = 0; page.picked = page.key(page.today) } }
            Pill { text: "\u203a"; onPressed: page.shift++ }
        }

        Row {
            x: 10
            y: 56
            Repeater {
                model: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
                Words {
                    required property string modelData
                    width: 96
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    font.pixelSize: 11
                    color: page.theme.colors.textTertiary
                }
            }
        }

        Grid {
            x: 10
            y: 76
            columns: 7
            Repeater {
                model: 42
                Item {
                    id: day
                    required property int index
                    readonly property date date: new Date(page.first.getFullYear(), page.first.getMonth(), 1 - page.first.getDay() + index)
                    readonly property string k: page.key(date)
                    readonly property var here: page.days[k] ?? []
                    readonly property bool isToday: k === page.key(page.today)
                    readonly property bool inside: date.getMonth() === page.first.getMonth()
                    width: 96
                    height: (month.height - 84) / 6

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: 10
                        color: page.picked === day.k ? page.theme.colors.selected : hit.containsMouse ? page.theme.colors.hover
                            : day.inside ? page.theme.colors.control : "transparent"
                        border.width: day.isToday ? 2 : 0
                        border.color: page.theme.colors.accent
                        clip: true

                        Words { x: 8; y: 4; text: day.date.getDate(); font.pixelSize: 12; font.weight: day.isToday ? 700 : 400; color: day.isToday ? page.theme.colors.accent : day.inside ? page.theme.colors.text : page.theme.colors.textTertiary }
                        Words { anchors.right: parent.right; anchors.rightMargin: 7; y: 5; visible: day.here.length > 2; text: "+" + (day.here.length - 2); font.pixelSize: 10; color: page.theme.colors.textTertiary }
                        Column {
                            x: 5
                            y: 24
                            width: parent.width - 10
                            spacing: 2
                            Repeater {
                                model: day.here.slice(0, 2)
                                Rectangle {
                                    id: chip
                                    required property var modelData
                                    width: parent.width
                                    height: 16
                                    radius: 5
                                    color: Qt.alpha(page.theme.colors.accent, 0.22)
                                    Words { x: 4; width: parent.width - 6; anchors.verticalCenter: parent.verticalCenter; text: page.title(chip.modelData); font.pixelSize: 9 }
                                }
                            }
                        }
                    }
                    MouseArea {
                        id: hit
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: page.picked = page.picked === day.k ? "" : day.k
                    }
                }
            }
        }
    }

    // ---- The list ----
    Card {
        x: month.width + 12
        width: parent.width - x
        height: parent.height

        Words {
            x: 14
            y: 14
            width: parent.width - 28
            text: page.picked === "" ? "Coming up" : (() => { const p = page.picked.split("-"); return Qt.formatDateTime(new Date(p[0], p[1], p[2]), "dddd, MMMM d") })()
            font.pixelSize: 15
            font.weight: 700
        }

        Words {
            anchors.centerIn: parent
            visible: page.listed.length === 0
            text: !agenda.data ? "Reading your calendar\u2026" : agenda.data.state === "none" ? "No calendar linked yet" : "Nothing here"
            color: page.theme.colors.textTertiary
        }

        ListView {
            x: 10
            y: 44
            width: parent.width - 20
            height: parent.height - 92
            clip: true
            spacing: 6
            boundsBehavior: Flickable.StopAtBounds
            model: page.listed

            delegate: Rectangle {
                id: event
                required property var modelData
                width: ListView.view.width
                height: text.implicitHeight + 16
                radius: 12
                color: page.theme.colors.control

                Rectangle { x: 8; y: 8; width: 3; height: parent.height - 16; radius: 2; color: page.theme.colors.accent }
                Column {
                    id: text
                    x: 18
                    y: 8
                    width: parent.width - 28
                    spacing: 2
                    Words { width: parent.width; text: page.title(event.modelData); font.pixelSize: 12; font.weight: 600; wrapMode: Text.Wrap; maximumLineCount: 2 }
                    Words { width: parent.width; text: [event.modelData.calendar, Qt.formatDateTime(new Date(event.modelData.start), event.modelData.allDay ? "ddd d MMM" : "ddd d MMM  h:mm AP")].filter(Boolean).join("  \u00B7  "); font.pixelSize: 11; color: page.theme.colors.textSecondary }
                    Words { width: parent.width; visible: !!event.modelData.location; text: event.modelData.location ?? ""; font.pixelSize: 11; color: page.theme.colors.textTertiary }
                }
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 12
            spacing: 6
            Pill { text: page.hideMoney ? "Show amounts" : "Hide amounts"; lit: page.hideMoney; onPressed: page.privacyToggled() }
            Pill { text: "Edit links"; onPressed: page.open(["cmd.exe", "/c", "start", "", "notepad.exe", "%LOCALAPPDATA%\\YASB\\calendar-urls.txt"]) }
            Pill { text: "Open"; onPressed: page.open(["explorer.exe", "https://calendar.google.com/"]) }
        }
    }
}

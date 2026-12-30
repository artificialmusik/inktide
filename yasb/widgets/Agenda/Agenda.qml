pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Yasb
import Yasb.Bar
import Yasb.Common
import Yasb.Themes

// The next calendar event. Just an icon until something is close or hovered.
Item {
    id: root

    required property BarBase bar
    readonly property Theme theme: bar.theme
    readonly property string edge: bar.edge
    readonly property string family: theme.popup.font.family

    property var result: ({ state: "loading", events: [], message: "" })
    property double now: Date.now()
    readonly property var upcoming: (result.events ?? []).filter(event => event.end > now)
    // What the bar names: today's next timed event, else an all-day one for today, else whatever comes next
    readonly property var next: upcoming.find(event => !event.allDay && day(event.start) === "Today")
        ?? upcoming.find(event => day(event.start) === "Today") ?? upcoming[0] ?? null
    readonly property real minutes: next && !next.allDay ? (next.start - now) / 60000 : Infinity
    readonly property bool soon: minutes <= 15
    // Out on its own for anything today; hover for whatever comes later
    readonly property bool open: next !== null && (day(next.start) === "Today" || hover.hovered)

    function time(ms) { return Qt.formatTime(new Date(ms), "h:mm AP") }
    function day(ms) {
        const date = new Date(Math.max(ms, now))
        const days = Math.round((new Date(date).setHours(0, 0, 0, 0) - new Date(now).setHours(0, 0, 0, 0)) / 86400000)
        return days === 0 ? "Today" : days === 1 ? "Tomorrow" : Qt.formatDate(date, "dddd, MMM d")
    }
    function when(event) {
        if (event.allDay)
            return day(event.start) === "Today" ? "today" : Qt.formatDate(new Date(event.start), "ddd d MMM")
        const wait = Math.ceil((event.start - now) / 60000)
        if (wait <= 0)
            return "now"
        if (wait < 60)
            return `in ${wait}m`
        return day(event.start) === "Today" ? time(event.start) : `${Qt.formatDate(new Date(event.start), "ddd d")}, ${time(event.start)}`
    }

    Timer { interval: 15000; running: true; repeat: true; onTriggered: root.now = Date.now() }

    Process {
        id: reader
        command: ["pwsh", "-NoProfile", "-File", "{{HOME_FWD}}/.config/yasb/calendar.ps1"]
        format: "json"
        interval: 300000
        onFinished: {
            root.result = data ?? root.result
            root.now = Date.now()
        }
    }

    // Opens the list of links in Notepad, making it first if it is not there
    Process {
        id: edit
        command: ["pwsh", "-NoProfile", "-WindowStyle", "Hidden", "-Command",
            "$f = \"$env:LOCALAPPDATA\\YASB\\calendar-urls.txt\"; if (-not (Test-Path $f)) { Set-Content $f '# Paste one calendar .ics link per line, then save.' }; Start-Process notepad $f"]
    }

    implicitWidth: row.implicitWidth + 12
    implicitHeight: 30

    function togglePopup() {
        if (popup.visible) {
            popup.close()
        } else {
            now = Date.now()
            popup.place(root, root.edge, root.theme.popup.gap, "center")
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

    HoverHandler { id: hover }

    Row {
        id: row

        anchors.centerIn: parent
        scale: hover.hovered ? 1.12 : 1
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "\uf073"
            font.family: "JetBrainsMono NFP"
            font.pixelSize: 14
            color: root.soon ? root.theme.colors.accent : root.theme.colors.text
            Behavior on color { ColorAnimation { duration: 500 } }
        }

        Item {
            anchors.verticalCenter: parent.verticalCenter
            clip: true
            height: label.implicitHeight
            width: root.open ? label.implicitWidth + 7 : 0
            opacity: root.open ? 1 : 0
            Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 220 } }

            Words {
                id: label
                x: 7
                text: root.next ? `${root.next.title.length > 24 ? root.next.title.slice(0, 23) + "\u2026" : root.next.title}  \u00B7  ${root.when(root.next)}` : ""
                textFormat: Text.PlainText
                color: root.soon ? root.theme.colors.accent : root.theme.colors.text
                font.family: root.theme.bar.font.family
                font.pixelSize: root.theme.bar.font.pixelSize
                elide: Text.ElideNone
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => mouse.button === Qt.LeftButton ? root.togglePopup() : reader.run()
    }

    ToolTip {
        popupType: Popup.Window
        y: parent.height + 12
        visible: hover.hovered && !popup.visible
        delay: 300
        text: "Calendar"
    }

    BackdropPopup {
        id: popup

        property real reveal: 0

        objectName: "menu"
        title: "Calendar"
        width: 360
        height: Math.min(460, content.implicitHeight + 28)
        anchor: root
        theme: root.theme
        backdropItem: surface
        enter: NumberAnimation { target: popup; property: "reveal"; to: 1; duration: root.theme.popup.openDuration; easing.type: Easing.OutCubic }
        exit: NumberAnimation { target: popup; property: "reveal"; to: 0; duration: root.theme.popup.closeDuration; easing.type: Easing.InCubic }
        onVisibleChanged: if (!visible) reveal = 0

        Rectangle {
            id: surface

            anchors.fill: parent
            radius: root.theme.popup.radius
            color: root.theme.popup.background
            border.width: 1
            border.color: root.theme.popup.border
            opacity: popup.reveal
            scale: 0.85 + popup.reveal * 0.15
            transformOrigin: root.edge === "bottom" ? Item.Bottom : Item.Top

            Flickable {
                anchors.fill: parent
                anchors.margins: 14
                contentHeight: content.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: content

                    width: parent.width
                    spacing: 6

                    Words { text: "Calendar"; font.pixelSize: 16; font.weight: 600 }

                    Words {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        visible: text !== ""
                        color: root.theme.colors.textSecondary
                        text: root.result.state === "loading" ? "Reading your calendar\u2026"
                            : root.result.state === "none" ? "No calendar linked yet. Open the link list, paste your calendar's .ics link on its own line and save. Then right-click the calendar icon."
                            : root.result.message || (root.upcoming.length ? "" : "Nothing in the next two weeks.")
                    }

                    Repeater {
                        model: root.upcoming

                        Column {
                            id: entry

                            required property var modelData
                            required property int index
                            readonly property string heading: root.day(modelData.start)

                            width: content.width
                            spacing: 4

                            Words {
                                topPadding: 6
                                visible: entry.index === 0 || root.day(root.upcoming[entry.index - 1].start) !== entry.heading
                                text: entry.heading
                                color: root.theme.colors.textTertiary
                                font.pixelSize: 11
                            }

                            Rectangle {
                                width: parent.width
                                height: lines.implicitHeight + 12
                                radius: 10
                                color: root.theme.colors.card

                                Rectangle {
                                    x: 8
                                    y: 7
                                    width: 3
                                    height: parent.height - 14
                                    radius: 2
                                    color: entry.modelData.start <= root.now && !entry.modelData.allDay ? root.theme.colors.accent : root.theme.colors.warning
                                }

                                Column {
                                    id: lines
                                    x: 20
                                    y: 6
                                    width: parent.width - 30

                                    Words { width: parent.width; text: entry.modelData.title; textFormat: Text.PlainText }
                                    Words {
                                        width: parent.width
                                        text: [entry.modelData.calendar, entry.modelData.allDay ? "All day" : `${root.time(entry.modelData.start)} \u2013 ${root.time(entry.modelData.end)}`, entry.modelData.location].filter(Boolean).join("  \u00B7  ")
                                        textFormat: Text.PlainText
                                        color: root.theme.colors.textSecondary
                                        font.pixelSize: 11
                                    }
                                }
                            }
                        }
                    }

                    Words {
                        topPadding: 8
                        text: "Open the link list"
                        color: root.theme.colors.accent
                        TapHandler { onTapped: { edit.start(); popup.close() } }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                    }
                }
            }
        }
    }
}

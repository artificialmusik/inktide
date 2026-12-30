pragma ComponentBehavior: Bound

import QtQuick
import Yasb

// The island's alerts page: the phone's health beside every notification, by app.
Item {
    id: page

    required property var theme
    required property var feed        // the notification center
    required property var phoneNotes
    required property var gigabytes
    property bool shown: false
    property string start: ""         // "Phone" when opened on the phone tab
    signal closeRequested

    property string only: start       // "" for everything, "Phone", or an app's name
    onStartChanged: only = start
    onShownChanged: if (!shown) only = start

    readonly property var all: feed.notifications ?? []
    readonly property var apps: {
        const count = {}
        for (const n of all)
            count[n.appName] = (count[n.appName] ?? 0) + 1
        return Object.keys(count).sort().map(name => ({ name: name, count: count[name] }))
    }
    readonly property var listed: only === "" ? all : only === "Phone" ? phoneNotes : all.filter(n => n.appName === only)

    // Android over adb gives the most; otherwise whatever Bluetooth reports
    readonly property var info: phone.data?.state === "ok" ? phone.data
        : bluetooth.data?.state === "ok" ? bluetooth.data : (phone.data ?? ({}))
    readonly property bool connected: info.state === "ok"
    readonly property bool full: info.temp !== undefined

    Process {
        id: bluetooth
        command: ["pwsh", "-NoProfile", "-File", "{{HOME_FWD}}/.config/yasb/phone_bt.ps1"]
        format: "json"
        interval: 60000
        active: page.shown
    }
    Process {
        id: phone
        command: ["{{HOME_FWD}}/.config/yasb/yasb-query.exe", "phone"]
        format: "json"
        interval: 15000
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
        width: word.implicitWidth + 24
        height: 30
        radius: 15
        color: lit ? page.theme.colors.accent : hit.containsMouse ? page.theme.colors.hover : page.theme.colors.control
        Words { id: word; anchors.centerIn: parent; text: pill.text; font.pixelSize: 12; elide: Text.ElideNone; color: pill.lit ? page.theme.colors.textOnAccent : page.theme.colors.text }
        MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pill.pressed() }
    }

    // ---- Phone and filters ----
    Card {
        id: health
        width: 300
        height: 290

        Words { x: 18; y: 14; width: parent.width - 36; text: page.connected ? page.info.model : "Phone"; font.pixelSize: 15; font.weight: 700 }
        Words {
            x: 18
            y: 50
            width: parent.width - 36
            visible: !page.connected
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            color: page.theme.colors.textSecondary
            text: page.info.state === "unauthorized" ? "Unlock the phone and allow USB debugging."
                : page.info.state ? "No phone connected. For an iPhone, connect it in Phone Link over Bluetooth."
                : "Checking\u2026"
        }
        Column {
            x: 18
            y: 50
            width: parent.width - 36
            visible: page.connected
            spacing: 8
            Words { text: page.info.level + "%"; font.pixelSize: 52; font.weight: 700; elide: Text.ElideNone }
            Rectangle {
                width: parent.width
                height: 8
                radius: 4
                color: page.theme.colors.control
                Rectangle {
                    width: parent.width * (page.info.level ?? 0) / 100
                    height: 8
                    radius: 4
                    color: page.info.level <= 20 ? page.theme.colors.critical : page.theme.colors.accent
                }
            }
            Words { text: !page.full ? "Battery, over Bluetooth" : page.info.charging ? "Charging" : "On battery"; color: page.theme.colors.textSecondary }
            Words { visible: page.full; text: page.info.temp + "\u00B0C  \u00B7  health " + page.info.health; color: page.theme.colors.textSecondary }
            Words { visible: page.full && page.info.total > 0; text: page.full ? page.gigabytes(page.info.free) + " free of " + page.gigabytes(page.info.total) : ""; color: page.theme.colors.textSecondary }
        }
        Pill {
            x: 18
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            text: "Open Phone Link"
            onPressed: {
                launcher.command = ["explorer.exe", "ms-phone:"]
                launcher.start()
                page.closeRequested()
            }
        }
    }

    Card {
        anchors.top: health.bottom
        anchors.topMargin: 12
        anchors.bottom: parent.bottom
        width: health.width

        Words { x: 18; y: 14; text: "Show"; font.pixelSize: 15; font.weight: 700 }
        ListView {
            x: 12
            y: 46
            width: parent.width - 24
            height: parent.height - 56
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: [{ name: "", label: "Everything", count: page.all.length }, { name: "Phone", label: "From your phone", count: page.phoneNotes.length }]
                .concat(page.apps.map(a => ({ name: a.name, label: a.name, count: a.count })))
            delegate: Rectangle {
                id: choice
                required property var modelData
                readonly property bool on: page.only === modelData.name
                width: ListView.view.width
                height: 34
                radius: 10
                color: on ? page.theme.colors.selected : over.containsMouse ? page.theme.colors.hover : page.theme.colors.control
                Words { x: 12; width: parent.width - 56; anchors.verticalCenter: parent.verticalCenter; text: choice.modelData.label }
                Words { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: choice.modelData.count; color: page.theme.colors.textTertiary; elide: Text.ElideNone }
                MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.only = choice.modelData.name }
            }
        }
    }

    // ---- The notifications ----
    Card {
        x: health.width + 12
        width: parent.width - x
        height: parent.height

        Words { x: 18; y: 14; text: page.only === "" ? "Notifications" : page.only === "Phone" ? "From your phone" : page.only; font.pixelSize: 15; font.weight: 700 }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 14
            y: 10
            spacing: 6
            Pill { text: "Quiet"; lit: page.feed.doNotDisturb ?? false; onPressed: page.feed.doNotDisturb = !page.feed.doNotDisturb }
            Pill {
                text: page.only === "" ? "Clear all" : "Clear these"
                visible: page.listed.length > 0
                onPressed: {
                    if (page.only === "")
                        page.feed.clearAll()
                    else
                        page.listed.map(n => n.id).forEach(id => page.feed.dismiss(id))
                }
            }
        }
        Words {
            anchors.centerIn: parent
            visible: page.listed.length === 0
            text: page.feed.allowed === false ? "Windows has notification access turned off" : "You're all caught up"
            color: page.theme.colors.textTertiary
        }
        ListView {
            x: 12
            y: 50
            width: parent.width - 24
            height: parent.height - 60
            clip: true
            spacing: 6
            boundsBehavior: Flickable.StopAtBounds
            model: page.listed
            delegate: Rectangle {
                id: note
                required property var modelData
                width: ListView.view.width
                height: Math.max(58, lines.implicitHeight + 20)
                radius: 12
                color: open.containsMouse ? page.theme.colors.hover : page.theme.colors.control

                MouseArea {
                    id: open
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { page.feed.activate(note.modelData.id); page.closeRequested() }
                }
                Image { x: 12; y: 12; width: 32; height: 32; source: note.modelData.logo || note.modelData.icon; sourceSize: Qt.size(64, 64) }
                Column {
                    id: lines
                    x: 56
                    y: 10
                    width: parent.width - 100
                    spacing: 2
                    Words { width: parent.width; text: note.modelData.title || note.modelData.appName; font.weight: 600 }
                    Words { width: parent.width; text: note.modelData.body; wrapMode: Text.Wrap; maximumLineCount: 3; font.pixelSize: 12; color: page.theme.colors.textSecondary }
                    Words { text: note.modelData.appName + "  \u00B7  " + Qt.formatDateTime(new Date(note.modelData.time), "ddd h:mm AP"); font.pixelSize: 10; color: page.theme.colors.textTertiary }
                }
                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    y: 12
                    width: 26
                    height: 26
                    radius: 13
                    color: gone.containsMouse ? page.theme.colors.accent : "transparent"
                    Words { anchors.centerIn: parent; text: "\u00d7"; font.pixelSize: 16; color: gone.containsMouse ? page.theme.colors.textOnAccent : page.theme.colors.textTertiary; elide: Text.ElideNone }
                    MouseArea { id: gone; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.feed.dismiss(note.modelData.id) }
                }
            }
        }
    }
}

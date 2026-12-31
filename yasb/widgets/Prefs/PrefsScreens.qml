pragma ComponentBehavior: Bound

import QtQuick
import "screens.js" as Screens

// The monitors plugged in: where they sit, what you call them, and which have a bar.
Item {
    id: view

    required property var prefs
    readonly property var theme: prefs.theme
    readonly property var plugged: Array.from(Qt.application.screens)
    property string note: ""

    // The arrangement, drawn to scale
    readonly property rect space: {
        const all = plugged.map(Screens.area)
        const left = Math.min(...all.map(a => a.x)), top = Math.min(...all.map(a => a.y))
        const right = Math.max(...all.map(a => a.x + a.width)), bottom = Math.max(...all.map(a => a.y + a.height))
        return Qt.rect(left, top, right - left, bottom - top)
    }

    function rename(monitor, name) {
        const names = Object.assign({}, prefs.names)
        if (name.trim())
            names[monitor] = name.trim()
        else
            delete names[monitor]
        prefs.names = names
        prefs.call(prefs.script("screen-name", { monitor: monitor, name: name.trim() }), prefs.takeScreens)
    }
    function added(data) {
        note = data?.error ?? data?.note ?? "No answer"
        prefs.call(prefs.script("screens"), prefs.takeScreens)
    }

    // Each screen says its name for a moment, to tell them apart
    Component {
        id: card
        Window {
            id: tag
            property string words
            property rect area
            flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
            color: "transparent"
            width: 460
            height: 170
            x: area.x + (area.width - width) / 2
            y: area.y + (area.height - height) / 2
            visible: true
            Rectangle {
                anchors.fill: parent
                radius: 28
                color: view.theme.colors.background
                border.width: 3
                border.color: view.theme.colors.accent
                PrefsText { theme: view.theme; anchors.centerIn: parent; width: parent.width - 40; horizontalAlignment: Text.AlignHCenter; text: tag.words; font.pixelSize: 40; font.weight: 700 }
            }
            Timer { interval: 2600; running: true; onTriggered: tag.destroy() }
        }
    }
    function identify() {
        for (const s of plugged)
            card.createObject(null, { screen: s, words: Screens.label(s, plugged, prefs.names), area: Qt.rect(s.virtualX, s.virtualY, s.width, s.height) })
    }

    PrefsText { theme: view.theme; text: "Screens"; font.pixelSize: 18; font.weight: 600 }
    PrefsText {
        theme: view.theme
        y: 26
        width: parent.width - 220
        text: view.note || "Name each screen as you think of it. Leave a name empty to go by its position."
        font.pixelSize: 12
        color: view.note ? view.theme.colors.accent : view.theme.colors.textTertiary
    }
    PrefsChip {
        theme: view.theme
        anchors.right: parent.right
        label: "Show names on screens"
        onPressed: view.identify()
    }

    Item {
        id: map
        y: 56
        width: parent.width
        height: 210
        readonly property real scale_: Math.min(width / view.space.width, height / view.space.height)

        Repeater {
            model: view.plugged
            Rectangle {
                id: box
                required property var modelData
                readonly property var real: Screens.area(modelData)
                x: (map.width - view.space.width * map.scale_) / 2 + (modelData.virtualX - view.space.x) * map.scale_ + 2
                y: (modelData.virtualY - view.space.y) * map.scale_ + 2
                width: real.width * map.scale_ - 4
                height: real.height * map.scale_ - 4
                radius: 8
                color: view.theme.colors.control
                border.width: Screens.isMain(modelData) ? 2 : 0
                border.color: view.theme.colors.accent
                PrefsText {
                    theme: view.theme
                    anchors.centerIn: parent
                    width: parent.width - 8
                    horizontalAlignment: Text.AlignHCenter
                    text: Screens.label(box.modelData, view.plugged, view.prefs.names)
                    font.weight: 600
                }
            }
        }
    }

    ListView {
        y: map.y + map.height + 14
        width: parent.width
        height: parent.height - y
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        spacing: 6
        model: view.plugged

        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool main: Screens.isMain(modelData)
            readonly property string bar: view.prefs.keys[modelData.name] ?? ""
            width: ListView.view.width
            height: 46
            radius: 12
            color: view.theme.colors.control

            Rectangle {
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 190
                height: 32
                radius: 10
                color: view.theme.colors.card
                border.width: field.activeFocus ? 1 : 0
                border.color: view.theme.colors.accent

                TextInput {
                    id: field
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    maximumLength: 24
                    text: view.prefs.names[row.modelData.name] ?? ""
                    color: view.theme.colors.text
                    font.family: view.theme.popup.font.family
                    font.pixelSize: 13
                    onEditingFinished: if (text.trim() !== (view.prefs.names[row.modelData.name] ?? "")) view.rename(row.modelData.name, text)
                }
                PrefsText {
                    theme: view.theme
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    visible: field.text === "" && !field.activeFocus
                    text: Screens.byPlace(row.modelData, view.plugged)
                    color: view.theme.colors.textTertiary
                }
            }
            PrefsText {
                theme: view.theme
                x: 212
                width: parent.width - x - 180
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.name + "   " + Math.round(row.modelData.width * row.modelData.devicePixelRatio) + " \u00d7 "
                    + Math.round(row.modelData.height * row.modelData.devicePixelRatio) + (row.main ? "   main display" : "")
                font.pixelSize: 12
                color: view.theme.colors.textSecondary
            }
            PrefsText {
                theme: view.theme
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                visible: row.main || row.bar !== ""
                text: "Has its bar"
                font.pixelSize: 11
                color: view.theme.colors.textTertiary
            }
            PrefsChip {
                theme: view.theme
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                visible: !row.main && row.bar === ""
                label: "+ Add a bar"
                onPressed: {
                    view.prefs.keep("")
                    view.prefs.call(view.prefs.script("bars-add", row.modelData.name), view.added)
                }
            }
        }
    }
}

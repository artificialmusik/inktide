pragma ComponentBehavior: Bound

import QtQuick

// Which pages the island's tabs offer. A change shows straight away: nothing is rebuilt.
Item {
    id: view

    required property var prefs
    readonly property var theme: prefs.theme
    readonly property var island: prefs.island
    readonly property var pages: island.orderedPages()
        .map(key => island.pageInfo.find(p => p.key === key)).filter(p => p && p.hint !== undefined)

    // A row being dragged, and the place it would land
    property int from: -1
    property int to: -1
    readonly property int step: 48

    function shift(index) {
        if (from < 0 || index === from) return 0
        if (from < index && index <= to) return -step
        if (to <= index && index < from) return step
        return 0
    }
    function move(a, b) {
        const keys = pages.map(p => p.key)
        keys.splice(b, 0, keys.splice(a, 1)[0])
        island.setOrder(keys.concat("settings"))
    }

    PrefsText { theme: view.theme; text: "Island"; font.pixelSize: 18; font.weight: 600 }
    PrefsText {
        theme: view.theme
        y: 26
        width: parent.width - 190
        text: "Drag to reorder. The island opens on the top one; Settings is always last."
        font.pixelSize: 12
        color: view.theme.colors.textTertiary
    }
    PrefsChip {
        theme: view.theme
        anchors.right: parent.right
        label: "Back to automatic"
        enabled: Object.keys(view.island.pageChoice).length > 0
        onPressed: view.island.resetTabs()
    }

    Item {
        y: 56
        width: parent.width
        height: view.pages.length * view.step

        Repeater {
            model: view.pages
            Item {
                id: slot
                required property var modelData
                required property int index
                readonly property bool on: view.island.inTabs(modelData.key)
                y: index * view.step
                width: view.width
                height: view.step - 6
                z: grab.drag.active ? 1 : 0

                Rectangle {
                    id: card
                    width: parent.width
                    height: parent.height
                    y: view.shift(slot.index)
                    radius: 14
                    color: grab.drag.active ? view.theme.colors.hover : view.theme.colors.control
                    border.width: grab.drag.active ? 1 : 0
                    border.color: view.theme.colors.accent
                    Behavior on y { enabled: view.from >= 0 && !grab.drag.active; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    onYChanged: if (grab.drag.active)
                        view.to = Math.max(0, Math.min(view.pages.length - 1, Math.round((slot.y + card.y) / view.step)))

                    // Under the switch, so the switch keeps its own clicks
                    MouseArea {
                        id: grab
                        anchors.fill: parent
                        cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        drag.target: card
                        drag.axis: Drag.YAxis
                        drag.minimumY: -slot.y
                        drag.maximumY: (view.pages.length - 1) * view.step - slot.y
                        drag.onActiveChanged: if (drag.active) { view.to = slot.index; view.from = slot.index }
                        onReleased: {
                            const a = view.from, b = view.to
                            view.from = -1
                            if (a >= 0 && a !== b)
                                view.move(a, b)
                            else
                                card.y = Qt.binding(() => view.shift(slot.index))
                        }
                    }

                    Text {
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\ue700"
                        font.family: view.theme.popup.iconFont.family
                        font.pixelSize: 13
                        color: view.theme.colors.textTertiary
                    }
                    Text {
                        x: 44
                        anchors.verticalCenter: parent.verticalCenter
                        text: slot.modelData.glyph
                        font.family: view.theme.popup.iconFont.family
                        font.pixelSize: 16
                        color: slot.on ? view.theme.colors.accent : view.theme.colors.textTertiary
                    }
                    PrefsText { theme: view.theme; x: 74; anchors.verticalCenter: parent.verticalCenter; text: slot.modelData.name }
                    PrefsText {
                        theme: view.theme
                        x: 200
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 270
                        text: slot.modelData.hint + (view.island.onBarAlready(slot.modelData.key) ? "  \u00b7  also on the bar" : "")
                        font.pixelSize: 12
                        color: view.theme.colors.textTertiary
                    }
                    PrefsSwitch {
                        theme: view.theme
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        on: slot.on
                        onPressed: view.island.setInTabs(slot.modelData.key, !slot.on)
                    }
                }
            }
        }
    }
}

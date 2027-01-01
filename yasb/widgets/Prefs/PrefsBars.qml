pragma ComponentBehavior: Bound

import QtQuick
import "screens.js" as Screens

// What is on each bar: drag a widget to another place, take it off, or add one.
Item {
    id: view

    required property var prefs
    readonly property var theme: prefs.theme
    property var state: null
    property string chosen: "main"
    property string wrong: ""
    property string note: ""
    property string adding: ""        // which row is being added to
    readonly property var sides: [["left", "Left"], ["center", "Middle"], ["right", "Right"]]
    readonly property var saved: state?.bars ?? []      // as config.yaml has them
    property var edits: ({})                            // bar name -> what you changed, until Save
    readonly property bool dirty: Object.keys(edits).length > 0
    readonly property var bars: saved.map(b => Object.assign({}, b, edits[b.name]))
    readonly property var bar: bars.find(b => b.name === chosen) ?? bars[0] ?? null
    // Screens plugged in now, and those of them that have no bar yet
    readonly property var plugged: Array.from(Qt.application.screens)
    readonly property var bare: state === null ? [] : plugged.filter(s => !(s.virtualX === 0 && s.virtualY === 0)
        && !bars.some(b => b.name !== "dock" && b.screens.includes(s.name)))
    function screenName(screen) { return Screens.label(screen, plugged, prefs.names) }
    function title(bar) {
        if (bar.name === "dock")
            return "Dock"
        const screen = bar.name === "main" ? plugged.find(Screens.isMain) : plugged.find(s => bar.screens.includes(s.name))
        if (screen)
            return screenName(screen) + " screen"
        const monitor = bar.screens[0] ?? bar.name
        // A new install has a second bar waiting for its monitor (written apart so the installer leaves it alone)
        if (monitor === "SECOND_" + "SCREEN_NAME")
            return "Second screen (not set up)"
        return (prefs.names[monitor] ?? monitor) + " (not plugged in)"
    }

    function label(name) {
        return state?.available?.find(w => w.name === name)?.label ?? name
    }
    function take(data) {
        wrong = data?.error ?? (data ? "" : "No answer")
        if (data?.bars) {
            state = data
            note = data.note
            edits = differing(edits, data.bars)
        }
    }
    // Only what still differs from config.yaml counts as a change
    function differing(all, saved) {
        const left = {}
        for (const bar of saved) {
            const part = {}
            for (const [field, value] of Object.entries(all[bar.name] ?? {}))
                if (JSON.stringify(value) !== JSON.stringify(bar[field]))
                    part[field] = value
            if (Object.keys(part).length)
                left[bar.name] = part
        }
        return left
    }
    function change(part) {
        const all = Object.assign({}, edits)
        all[bar.name] = Object.assign({}, all[bar.name], part)
        edits = differing(all, saved)
        adding = ""
        note = ""
    }
    function save() {
        prefs.keep(chosen)
        prefs.call(prefs.script("bars-save", bars.filter(b => edits[b.name])), take)
    }
    function discard() {
        edits = ({})
        note = ""
    }
    function take_off(side, index) {
        const rows = {}
        rows[side] = bar[side].filter((name, i) => i !== index)
        change(rows)
    }
    function add(side, name) {
        const rows = {}
        rows[side] = bar[side].concat([name])
        change(rows)
    }
    function move(from, index, to, at) {
        if (from === to && index === at)
            return
        const rows = {}
        const source = bar[from].slice()
        const name = source.splice(index, 1)[0]
        const target = from === to ? source : bar[to].slice()
        target.splice(at, 0, name)
        rows[from] = source
        rows[to] = target
        change(rows)
    }

    Component.onCompleted: {
        if (prefs.detail)
            chosen = prefs.detail
        prefs.call(prefs.script("bars"), take)
    }

    // ---- dragging
    property var held: null           // { side, index, name }
    property point pointer
    function place(y) {
        const column = Math.max(0, Math.min(2, Math.floor(pointer.x / (width / 3))))
        const list = lists.itemAt(column)
        if (!list)
            return null
        return { side: sides[column][0], at: list.slot(y) }
    }
    readonly property var target: held ? place(pointer.y) : null

    PrefsText { theme: view.theme; text: "Bars"; font.pixelSize: 18; font.weight: 600 }
    PrefsText {
        theme: view.theme
        y: 26
        width: parent.width - 200
        text: view.wrong || view.note || "Drag a widget to move it. Nothing changes until you press Save."
        font.pixelSize: 12
        color: view.wrong || view.note ? view.theme.colors.accent : view.theme.colors.textTertiary
    }
    PrefsChip {
        theme: view.theme
        anchors.right: parent.right
        visible: !view.dirty
        label: "Undo" + (view.state?.undo ? "  (" + view.state.undo + ")" : "")
        enabled: (view.state?.undo ?? 0) > 0
        onPressed: {
            view.prefs.keep(view.chosen)
            view.prefs.call(view.prefs.script("bars-undo"), view.take)
        }
    }

    Flow {
        id: which
        y: 52
        width: parent.width
        spacing: 6
        Repeater {
            model: view.bars
            PrefsChip {
                required property var modelData
                theme: view.theme
                label: view.title(modelData) + (view.edits[modelData.name] ? "  \u2022" : "")
                on: view.bar?.name === modelData.name
                onPressed: {
                    view.adding = ""
                    view.note = ""
                    view.chosen = modelData.name
                }
            }
        }
        Repeater {
            model: view.bare
            PrefsChip {
                required property var modelData
                theme: view.theme
                label: "+ Add a bar for " + view.screenName(modelData)
                enabled: !view.dirty      // it writes at once, so save or discard first
                onPressed: {
                    view.prefs.keep(view.chosen)
                    view.prefs.call(view.prefs.script("bars-add", modelData.name), view.take)
                }
            }
        }
    }

    Row {
        y: which.y + Math.max(30, which.height) + 8
        spacing: 6
        visible: view.bar !== null
        PrefsText { theme: view.theme; height: 30; verticalAlignment: Text.AlignVCenter; text: "Edge"; color: view.theme.colors.textSecondary }
        Repeater {
            model: [["top", "Top"], ["bottom", "Bottom"]]
            PrefsChip {
                required property var modelData
                theme: view.theme
                label: modelData[1]
                on: view.bar?.edge === modelData[0]
                onPressed: view.change({ edge: modelData[0] })
            }
        }
        Item { width: 14; height: 1 }
        PrefsText { theme: view.theme; height: 30; verticalAlignment: Text.AlignVCenter; text: "Height"; color: view.theme.colors.textSecondary }
        PrefsChip { theme: view.theme; label: "\u2212"; enabled: (view.bar?.thickness ?? 0) > 24; onPressed: view.change({ thickness: view.bar.thickness - 2 }) }
        PrefsText { theme: view.theme; width: 30; height: 30; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: view.bar?.thickness ?? "" }
        PrefsChip { theme: view.theme; label: "+"; enabled: (view.bar?.thickness ?? 80) < 80; onPressed: view.change({ thickness: view.bar.thickness + 2 }) }
        Item { width: 14; height: 1 }
        PrefsChip {
            theme: view.theme
            label: view.bar?.enabled ? "This bar is on" : "This bar is off"
            on: view.bar?.enabled ?? false
            onPressed: view.change({ enabled: !view.bar.enabled })
        }
    }

    Item {
        id: board
        y: which.y + Math.max(30, which.height) + 50
        width: parent.width
        height: parent.height - y

        Repeater {
            id: lists
            model: view.sides

            delegate: Rectangle {
                id: column
                required property var modelData
                required property int index
                readonly property string side: modelData[0]
                readonly property var items: view.bar?.[side] ?? []
                // Where a widget dropped at this height would land
                function slot(y) {
                    return Math.max(0, Math.min(items.length, Math.floor((y - board.y - 40 + list.contentY + 16) / 32)))
                }

                x: index * (board.width + 8) / 3
                width: (board.width - 16) / 3
                height: board.height
                radius: 14
                color: view.theme.colors.control
                border.width: view.target?.side === side ? 2 : 0
                border.color: view.theme.colors.accent

                PrefsText { theme: view.theme; x: 12; y: 11; text: column.modelData[1]; font.weight: 600 }
                PrefsChip {
                    theme: view.theme
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    y: 6
                    height: 26
                    label: view.adding === column.side ? "Done" : "+ Add"
                    on: view.adding === column.side
                    onPressed: view.adding = view.adding === column.side ? "" : column.side
                }

                ListView {
                    id: list
                    visible: view.adding !== column.side
                    x: 6
                    y: 40
                    width: parent.width - 12
                    height: parent.height - y - 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: !view.held && contentHeight > height
                    model: column.items

                    delegate: Item {
                        id: row
                        required property string modelData
                        required property int index
                        width: ListView.view.width
                        height: 32
                        opacity: view.held?.side === column.side && view.held?.index === index ? 0.3 : 1

                        Rectangle {
                            anchors.fill: parent
                            anchors.topMargin: 2
                            anchors.bottomMargin: 2
                            radius: 9
                            color: grab.containsMouse ? view.theme.colors.hover : view.theme.colors.card

                            PrefsText {
                                theme: view.theme
                                x: 10
                                width: parent.width - 36
                                anchors.verticalCenter: parent.verticalCenter
                                text: view.label(row.modelData)
                                font.pixelSize: 12
                            }
                            MouseArea {
                                id: grab
                                anchors.fill: parent
                                hoverEnabled: true
                                preventStealing: true
                                cursorShape: view.held ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                property point from
                                onPressed: mouse => from = Qt.point(mouse.x, mouse.y)
                                onPositionChanged: mouse => {
                                    if (!pressed)
                                        return
                                    view.pointer = mapToItem(view, mouse.x, mouse.y)
                                    if (!view.held && Math.abs(mouse.x - from.x) + Math.abs(mouse.y - from.y) > 6)
                                        view.held = { side: column.side, index: row.index, name: row.modelData }
                                }
                                onReleased: {
                                    const held = view.held
                                    const to = view.target
                                    view.held = null
                                    if (held && to)
                                        // its own place counts as one of the gaps below it
                                        view.move(held.side, held.index, to.side, to.side === held.side && to.at > held.index ? to.at - 1 : to.at)
                                }
                                onCanceled: view.held = null
                            }
                            PrefsText {
                                theme: view.theme
                                anchors.right: parent.right
                                anchors.rightMargin: 9
                                anchors.verticalCenter: parent.verticalCenter
                                visible: grab.containsMouse || off.containsMouse
                                text: "\u00d7"
                                font.pixelSize: 15
                                MouseArea {
                                    id: off
                                    anchors.fill: parent
                                    anchors.margins: -7
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: view.take_off(column.side, row.index)
                                }
                            }
                        }
                    }
                }

                // Everything that could go here
                GridView {
                    visible: view.adding === column.side
                    x: 6
                    y: 40
                    width: parent.width - 12
                    height: parent.height - y - 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    cellWidth: Math.floor(width / 2)
                    cellHeight: 30
                    model: view.adding === column.side ? view.state?.available ?? [] : []

                    delegate: Item {
                        id: choice
                        required property var modelData
                        readonly property bool here: (view.bar?.left.concat(view.bar.center, view.bar.right) ?? []).includes(modelData.name)
                        width: GridView.view.cellWidth
                        height: GridView.view.cellHeight

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 2
                            radius: 8
                            color: put.containsMouse ? view.theme.colors.hover : view.theme.colors.card
                            opacity: choice.here ? 0.45 : 1

                            PrefsText {
                                theme: view.theme
                                x: 8
                                width: parent.width - 12
                                anchors.verticalCenter: parent.verticalCenter
                                text: choice.modelData.label
                                font.pixelSize: 11
                            }
                            MouseArea {
                                id: put
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: view.add(column.side, choice.modelData.name)
                            }
                        }
                    }
                }

                Rectangle {
                    visible: view.target?.side === column.side && view.adding !== column.side
                    x: 10
                    y: 40 + (view.target?.at ?? 0) * 32 - list.contentY
                    width: parent.width - 20
                    height: 2
                    radius: 1
                    color: view.theme.colors.accent
                }
            }
        }
    }

    Rectangle {
        visible: view.held !== null
        x: view.pointer.x - 20
        y: view.pointer.y - height / 2
        width: 170
        height: 28
        radius: 9
        color: view.theme.colors.accent
        PrefsText {
            theme: view.theme
            x: 10
            width: parent.width - 16
            anchors.verticalCenter: parent.verticalCenter
            text: view.held ? view.label(view.held.name) : ""
            font.pixelSize: 12
            color: view.theme.colors.textOnAccent
        }
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import Yasb

// One place to edit every icon set: drag to reorder, x to remove, click a name to
// rename, and add from the installed apps or by pasting a website, folder or program.
Item {
    id: editor

    required property var theme
    required property var store
    required property string group
    signal picked(string group)

    property var installed: []
    property string filter: ""
    readonly property var sets: [["media", "Media apps"], ["system", "System tools"], ["bar", "Bar shortcuts"], ["menu", "Menu"]]
    readonly property var shown: installed.filter(a => !filter || a.name.toLowerCase().includes(filter))

    function row(item) {
        return {
            name: item.name ?? "", picture: item.icon ?? "", symbol: item.glyph ?? "",
            letters: item.text ?? "", nerd: !!item.nerd, tone: item.tone ?? "", json: JSON.stringify(item)
        }
    }

    function current() {
        const out = []
        for (let i = 0; i < chosen.count; i++) {
            const entry = JSON.parse(chosen.get(i).json)
            entry.name = chosen.get(i).name
            out.push(entry)
        }
        return out
    }

    function fingerprint(list) {
        return JSON.stringify(list.map(i => [i.name, i.icon, i.tone ?? "", i.glyph, i.text, Array.from(i.run ?? []).join("|")]))
    }

    // Rebuilt only when the saved set really differs, so tiles don't blink after a save
    function fill() {
        const list = store.items(group)
        if (fingerprint(list) === fingerprint(current()))
            return
        chosen.clear()
        for (const item of list)
            chosen.append(row(item))
    }

    function keep() { store.save(group, current()) }

    function add(item) {
        chosen.append(row(item))
        keep()
        grid.positionViewAtEnd()
    }

    function has(item) {
        const wanted = Array.from(item.run).join("|").toLowerCase()
        return store.items(group).some(i => Array.from(i.run ?? []).join("|").toLowerCase() === wanted)
    }

    onGroupChanged: {
        chosen.clear()
        fill()
    }
    Component.onCompleted: {
        fill()
        finder.run()
        search.forceActiveFocus()
    }
    Connections {
        target: editor.store
        function onGroupsChanged() { if (!grid.dragging_) editor.fill() }
    }

    ListModel { id: chosen }
    Process {
        id: finder
        command: editor.store.args(["-Do", "apps"])
        format: "json"
        onFinished: editor.installed = data?.length ? Array.from(data) : []
    }
    Process {
        id: maker
        format: "json"
        onFinished: if (data?.name) { editor.add(data); link.text = "" }
    }

    component Words: Text {
        color: editor.theme.colors.text
        font.family: editor.theme.popup.font.family
        font.pixelSize: 13
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    component Chip: Rectangle {
        id: chip
        property string label: ""
        property bool on: false
        signal pressed
        height: 28
        width: words.implicitWidth + 24
        radius: 14
        color: on ? editor.theme.colors.accent : area.containsMouse ? editor.theme.colors.hover : editor.theme.colors.control
        Words {
            id: words
            anchors.centerIn: parent
            text: chip.label
            elide: Text.ElideNone
            color: chip.on ? editor.theme.colors.textOnAccent : editor.theme.colors.text
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.pressed()
        }
    }

    component Field: Rectangle {
        id: field
        property alias text: input.text
        property string hint: ""
        signal accepted
        function forceActiveFocus() { input.forceActiveFocus() }
        height: 34
        radius: 12
        color: editor.theme.colors.control
        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            color: editor.theme.colors.text
            selectionColor: editor.theme.colors.accent
            font.family: editor.theme.popup.font.family
            font.pixelSize: 13
            onAccepted: field.accepted()
        }
        Words {
            anchors.verticalCenter: parent.verticalCenter
            x: 12
            width: parent.width - 24
            visible: input.text === ""
            text: field.hint
            color: editor.theme.colors.textTertiary
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            cursorShape: Qt.IBeamCursor
        }
    }

    Row {
        id: tabs
        spacing: 6
        Repeater {
            model: editor.sets
            Chip {
                required property var modelData
                label: modelData[1]
                on: editor.group === modelData[0]
                onPressed: editor.picked(modelData[0])
            }
        }
    }

    Words {
        y: 38
        text: "Drag to reorder  \u00b7  \u00d7 to remove  \u00b7  click a name to rename"
        color: editor.theme.colors.textTertiary
        font.pixelSize: 11
    }
    Chip {
        anchors.right: left.right
        y: 0
        label: editor.group === "media" ? "Back to automatic" : "Back to defaults"
        onPressed: editor.store.reset(editor.group)
        id: undo
    }
    Chip {
        anchors.right: undo.left
        anchors.rightMargin: 6
        y: 0
        label: editor.store.matched ? "\u2713 Matching icons" : "Matching icons"
        on: editor.store.matched
        onPressed: editor.store.setMatched(!editor.store.matched)
    }

    // ---- What is in the set ----
    Rectangle {
        id: left
        y: 58
        width: parent.width - 348
        height: parent.height - y
        radius: 18
        color: editor.theme.colors.card

        Words {
            anchors.centerIn: parent
            visible: chosen.count === 0
            text: "Nothing here yet. Add something from the right."
            color: editor.theme.colors.textTertiary
        }

        GridView {
            id: grid
            property bool dragging_: false
            property int held: -1
            anchors.fill: parent
            anchors.margins: 10
            clip: true
            model: chosen
            cellWidth: Math.floor(width / 6)
            cellHeight: 100
            boundsBehavior: Flickable.StopAtBounds
            move: Transition { NumberAnimation { properties: "x,y"; duration: 160; easing.type: Easing.OutCubic } }
            moveDisplaced: Transition { NumberAnimation { properties: "x,y"; duration: 160; easing.type: Easing.OutCubic } }
            removeDisplaced: Transition { NumberAnimation { properties: "x,y"; duration: 160; easing.type: Easing.OutCubic } }

            delegate: Item {
                id: cell
                required property int index
                required property string name
                required property string picture
                required property string symbol
                required property string letters
                required property bool nerd
                required property string tone
                property bool renaming: false
                width: grid.cellWidth
                height: grid.cellHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: 14
                    color: hold.containsMouse ? editor.theme.colors.hover : editor.theme.colors.control
                    opacity: grid.held === cell.index ? 0.25 : 1

                    ShortcutIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 14
                        theme: editor.theme
                        picture: cell.picture
                        symbol: cell.symbol
                        letters: cell.letters
                        name: cell.name
                        nerd: cell.nerd
                        tone: cell.tone
                        matched: editor.store.matched
                    }
                    Words {
                        x: 6
                        y: 62
                        width: parent.width - 12
                        visible: !cell.renaming
                        horizontalAlignment: Text.AlignHCenter
                        text: cell.name
                        font.pixelSize: 11
                    }
                }

                MouseArea {
                    id: hold
                    property point start
                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: grid.dragging_ ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: mouse => { start = Qt.point(mouse.x, mouse.y); editor.forceActiveFocus() }
                    onPositionChanged: mouse => {
                        if (!pressed || (!grid.dragging_ && Math.hypot(mouse.x - start.x, mouse.y - start.y) < 8))
                            return
                        grid.dragging_ = true
                        grid.held = cell.index
                        const at = mapToItem(editor, mouse.x, mouse.y)
                        ghost.x = at.x - ghost.width / 2
                        ghost.y = at.y - ghost.height / 2
                        ghost.entry = chosen.get(cell.index)
                        const point = mapToItem(grid.contentItem, mouse.x, mouse.y)
                        const to = grid.indexAt(point.x, point.y)
                        if (to >= 0 && to !== cell.index) {
                            chosen.move(cell.index, to, 1)
                            grid.held = to
                        }
                    }
                    onReleased: mouse => {
                        if (grid.dragging_) {
                            grid.dragging_ = false
                            grid.held = -1
                            editor.keep()
                        } else if (mouse.y > 60) {
                            cell.renaming = true
                        }
                    }
                    onCanceled: { grid.dragging_ = false; grid.held = -1 }
                }

                // Renaming sits above the drag area, so the text can be selected
                Loader {
                    x: 8
                    y: 60
                    width: parent.width - 16
                    active: cell.renaming
                    sourceComponent: Rectangle {
                        height: 22
                        radius: 6
                        color: editor.theme.colors.card
                        TextInput {
                            anchors.fill: parent
                            anchors.margins: 3
                            clip: true
                            horizontalAlignment: TextInput.AlignHCenter
                            text: cell.name
                            color: editor.theme.colors.text
                            selectionColor: editor.theme.colors.accent
                            font.family: editor.theme.popup.font.family
                            font.pixelSize: 11
                            Component.onCompleted: { forceActiveFocus(); selectAll() }
                            onEditingFinished: {
                                cell.renaming = false
                                if (text.trim() && text !== cell.name) {
                                    chosen.setProperty(cell.index, "name", text.trim())
                                    editor.keep()
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    y: 2
                    width: 20
                    height: 20
                    radius: 10
                    visible: !grid.dragging_
                    color: cross.containsMouse ? editor.theme.colors.accent : editor.theme.colors.card
                    Words {
                        anchors.centerIn: parent
                        text: "\u00d7"
                        font.pixelSize: 14
                        color: cross.containsMouse ? editor.theme.colors.textOnAccent : editor.theme.colors.textSecondary
                    }
                    MouseArea {
                        id: cross
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { chosen.remove(cell.index); editor.keep() }
                    }
                }
            }
        }
    }

    // ---- What can be added ----
    Rectangle {
        x: parent.width - 336
        y: 0
        width: 336
        height: parent.height
        radius: 18
        color: editor.theme.colors.card

        Words { x: 16; y: 12; text: "Add"; font.pixelSize: 14; font.weight: 600 }

        Field {
            id: search
            x: 12
            y: 40
            width: parent.width - 24
            hint: "Search your apps"
            onTextChanged: editor.filter = text.trim().toLowerCase()
        }

        Words {
            anchors.centerIn: list
            visible: editor.installed.length === 0
            text: "Finding your apps\u2026"
            color: editor.theme.colors.textTertiary
        }

        ListView {
            id: list
            x: 12
            y: 82
            width: parent.width - 24
            height: link.y - y - 8
            clip: true
            model: editor.shown
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                id: found
                required property var modelData
                readonly property bool already: editor.has(modelData)
                width: ListView.view.width
                height: 36
                radius: 10
                color: over.containsMouse && !already ? editor.theme.colors.hover : "transparent"

                ShortcutIcon {
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    size: 22
                    theme: editor.theme
                    picture: found.modelData.icon ?? ""
                    name: found.modelData.name
                }
                Words {
                    x: 40
                    width: parent.width - 66
                    anchors.verticalCenter: parent.verticalCenter
                    text: found.modelData.name
                    opacity: found.already ? 0.45 : 1
                }
                Words {
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: found.already ? "\u2713" : "+"
                    color: editor.theme.colors.accent
                    font.pixelSize: 15
                }
                MouseArea {
                    id: over
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: found.already ? Qt.ArrowCursor : Qt.PointingHandCursor
                    onClicked: if (!found.already) editor.add(found.modelData)
                }
            }
        }

        Field {
            id: link
            x: 12
            y: parent.height - height - 12
            width: parent.width - 24
            hint: "Website, folder or program, then Enter"
            onAccepted: {
                if (!text.trim())
                    return
                maker.command = editor.store.args(["-Do", "add", "-Data", editor.store.pack(text.trim())])
                maker.run()
            }
        }
    }

    // The tile that follows the pointer while you drag
    Rectangle {
        id: ghost
        property var entry: null
        width: 88
        height: 88
        radius: 14
        visible: grid.dragging_ && entry !== null
        color: editor.theme.colors.hover
        border.color: editor.theme.colors.accent
        border.width: 1
        ShortcutIcon {
            anchors.centerIn: parent
            theme: editor.theme
            picture: ghost.entry?.picture ?? ""
            symbol: ghost.entry?.symbol ?? ""
            letters: ghost.entry?.letters ?? ""
            name: ghost.entry?.name ?? ""
            nerd: ghost.entry?.nerd ?? false
            tone: ghost.entry?.tone ?? ""
            matched: editor.store.matched
        }
    }
}

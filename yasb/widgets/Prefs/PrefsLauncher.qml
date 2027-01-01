pragma ComponentBehavior: Bound

import QtQuick

// The search popup: its shortcut key, what it searches and how it looks.
Item {
    id: view

    required property var prefs
    readonly property var theme: prefs.theme
    property var state: null
    property string wrong: ""
    property var edits: ({})          // setting -> new value, until Save
    readonly property bool dirty: Object.keys(edits).length > 0
    // The settings as the page shows them: what is saved, with your changes on top
    readonly property var now: state === null ? null : Object.assign({}, state, edits, {
        sources: state.sources.map(s => (s.key + ".enabled") in edits ? Object.assign({}, s, { on: edits[s.key + ".enabled"] }) : s) })
    readonly property var sources: now?.sources ?? []
    readonly property var keys: [["", "Off"], ["alt+space", "Alt + Space"], ["ctrl+space", "Ctrl + Space"], ["win+alt+space", "Win + Alt + Space"]]

    function take(data) {
        wrong = data?.error ?? (data ? "" : "No answer")
        if (data?.sources)
            state = data
    }
    function was(name) {
        return name.endsWith(".enabled") ? state.sources.find(s => s.key + ".enabled" === name)?.on : state[name]
    }
    function change(changes) {
        const all = Object.assign({}, edits, changes)
        for (const name of Object.keys(all))
            if (all[name] === was(name))
                delete all[name]
        edits = all
    }
    function setSource(key, on) {
        const changes = {}
        changes[key + ".enabled"] = on
        change(changes)
    }
    function typed() {
        return keys.some(k => k[0] === state?.hotkey) ? "" : (state?.hotkey ?? "")
    }
    function save() {
        prefs.keep("")
        prefs.call(prefs.script("launcher-save", edits), data => {
            take(data)
            if (data?.sources)
                edits = ({})
        })
    }
    function discard() {
        edits = ({})
        wrong = ""
        own.text = typed()
    }

    Component.onCompleted: prefs.call(prefs.script("launcher"), take)
    // The bar tries the key a moment after it is rebuilt, so look once more
    Timer { interval: 3000; running: true; onTriggered: view.prefs.call(view.prefs.script("launcher"), view.take) }

    component Label: PrefsText {
        theme: view.theme
        width: 112
        height: 30
        verticalAlignment: Text.AlignVCenter
        color: view.theme.colors.textSecondary
    }

    PrefsText { theme: view.theme; text: "Launcher"; font.pixelSize: 18; font.weight: 600 }
    PrefsText {
        theme: view.theme
        y: 26
        width: parent.width - 120
        readonly property string taken: view.state?.taken ? "Another program already uses that shortcut key: pick a different one." : ""
        text: view.wrong || taken || "The search icon on your bar. For a source with a prefix, type the prefix and a space."
        color: view.wrong || taken ? view.theme.colors.accent : view.theme.colors.textTertiary
        font.pixelSize: 12
    }
    PrefsChip {
        theme: view.theme
        anchors.right: parent.right
        visible: !view.dirty && view.prefs.widget("QuickLaunch") !== null
        label: "Try it"
        onPressed: view.prefs.widget("QuickLaunch")?.toggle()
    }

    Column {
        y: 54
        width: parent.width
        spacing: 8
        visible: view.state !== null

        Row {
            spacing: 6
            Label { text: "Shortcut key" }
            Repeater {
                model: view.keys
                PrefsChip {
                    required property var modelData
                    theme: view.theme
                    label: modelData[1]
                    on: view.now?.hotkey === modelData[0]
                    onPressed: {
                        own.text = ""
                        view.change({ hotkey: modelData[0] })
                    }
                }
            }
            Rectangle {
                width: 150
                height: 30
                radius: 15
                color: view.theme.colors.control
                TextInput {
                    id: own
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    text: view.typed()
                    color: view.theme.colors.text
                    font.family: view.theme.popup.font.family
                    font.pixelSize: 13
                    onTextEdited: view.change({ hotkey: text.toLowerCase().replace(/ /g, "") })
                }
                PrefsText {
                    theme: view.theme
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    visible: own.text === "" && !own.activeFocus
                    text: "or type one\u2026"
                    color: view.theme.colors.textTertiary
                }
            }
        }

        Row {
            spacing: 6
            Label { text: "Opens on" }
            Repeater {
                model: [["primary", "Main screen"], ["cursor", "Screen under the pointer"], ["active", "Focused screen"]]
                PrefsChip {
                    required property var modelData
                    theme: view.theme
                    label: modelData[1]
                    on: view.now?.hotkeyScreen === modelData[0]
                    onPressed: view.change({ hotkeyScreen: modelData[0] })
                }
            }
            PrefsText {
                theme: view.theme
                height: 30
                verticalAlignment: Text.AlignVCenter
                text: "needs the search icon on that bar"
                color: view.theme.colors.textTertiary
                font.pixelSize: 11
            }
        }

        Row {
            spacing: 6
            Label { text: "Look" }
            Repeater {
                model: [["compactMode", "Compact until you type"], ["homePage", "Home page of sources"], ["showIcons", "Icons"], ["rememberLastQuery", "Remember last search"]]
                PrefsChip {
                    required property var modelData
                    theme: view.theme
                    label: modelData[1]
                    on: view.now?.[modelData[0]] ?? false
                    onPressed: {
                        const changes = {}
                        changes[modelData[0]] = !on
                        view.change(changes)
                    }
                }
            }
        }

        Row {
            spacing: 6
            Label { text: "File search" }
            Repeater {
                model: [["auto", "Automatic"], ["everything", "Everything"], ["index", "Windows index"], ["disk", "Scan the disk"]]
                PrefsChip {
                    required property var modelData
                    theme: view.theme
                    label: modelData[1]
                    on: view.now?.backend === modelData[0]
                    onPressed: view.change({ backend: modelData[0] })
                }
            }
        }
    }

    PrefsText { theme: view.theme; y: 214; text: "What it searches"; font.weight: 600 }
    PrefsText {
        theme: view.theme
        y: 214
        anchors.right: parent.right
        text: "\u25cf  goes online"
        color: view.theme.colors.textTertiary
        font.pixelSize: 11
    }

    GridView {
        y: 238
        width: parent.width
        height: parent.height - y
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        cellWidth: Math.floor(width / 3)
        cellHeight: 46
        model: view.sources

        delegate: Item {
            id: cell
            required property var modelData
            width: GridView.view.cellWidth
            height: GridView.view.cellHeight

            Rectangle {
                anchors.fill: parent
                anchors.margins: 3
                radius: 12
                color: view.theme.colors.control

                PrefsText {
                    id: title
                    theme: view.theme
                    x: 12
                    y: 4
                    text: cell.modelData.label + (cell.modelData.online ? "  \u25cf" : "")
                }
                PrefsText {
                    theme: view.theme
                    x: 12
                    y: 22
                    width: parent.width - 68
                    text: (cell.modelData.prefix === "*" ? "" : cell.modelData.prefix + "   ") + cell.modelData.hint
                    color: view.theme.colors.textTertiary
                    font.pixelSize: 11
                }
                PrefsSwitch {
                    theme: view.theme
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    on: cell.modelData.on
                    onPressed: view.setSource(cell.modelData.key, !cell.modelData.on)
                }
            }
        }
    }
}

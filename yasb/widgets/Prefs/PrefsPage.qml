pragma ComponentBehavior: Bound

import QtQuick
import "../Ink"
import Yasb
import "../Shortcuts"

// Settings: a list of pages down the side, the chosen one beside it.
Item {
    id: page

    required property var theme
    required property var store       // the icon store: matching logos, and its base64
    required property var bar         // the bar this island sits on
    required property var alerts
    required property var bluetooth
    required property var island      // whose tabs the Island page chooses
    property string section: "launcher"
    signal picked(string section)
    signal jump(string tab)
    signal launched
    signal keep(string detail)        // about to make a change that rebuilds the bar
    property string detail: ""        // which part of a page to come back to

    // Changes on a page wait for Save. Leaving with some still waiting asks first.
    readonly property bool dirty: shown.item?.dirty ?? false
    property var after: null          // where you were going when asked
    function ask(leave) { after = leave }
    function leave(action) {
        if (dirty)
            ask(action)
        else
            action()
    }
    function answer(choice) {
        const go = after
        after = null
        if (choice === "save") {
            shown.item.save()
        } else if (choice === "discard") {
            shown.item.discard()
            go?.()
        }
    }
    property string undone: ""        // said once when a save had to be taken back

    readonly property string home: "{{HOME_FWD}}/.config/yasb/"

    function script(action, value) {
        const base = ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", home + "prefs.ps1", "-Do", action]
        return value === undefined ? base : base.concat(["-Data", store.pack(value)])
    }

    // Another widget on this bar, to ask it something
    function widget(name) {
        for (const slot of bar.slots)
            for (const child of slot.content.children)
                if (child.modelData?.name === name)
                    return child.item
        return null
    }

    // One command at a time, in order; `done` gets what it printed
    property var queue: []
    property var waiting: null
    property bool busy: false
    function call(command, done) {
        queue.push({ command: command, done: done })
        pump()
    }
    function pump() {
        if (waiting || !queue.length) {
            busy = waiting !== null
            return
        }
        waiting = queue.shift()
        busy = true
        worker.command = waiting.command
        patience.restart()
        worker.run()
    }
    function finish(data) {
        if (!waiting)
            return
        patience.stop()
        const done = waiting.done
        waiting = null
        try { done?.(data) } catch (e) { }    // the page that asked may have been left
        Qt.callLater(pump)
    }
    Process {
        id: worker
        format: "json"
        onFinished: page.finish(data)
        onFailed: page.finish(null)
    }
    Timer { id: patience; interval: 40000; onTriggered: page.finish(null) }

    // Each monitor's bar and your name for it, shared by the pages
    property var keys: ({})
    property var names: ({})
    function takeScreens(data) {
        if (data?.keys) {
            keys = data.keys
            names = data.names ?? {}
        }
    }

    readonly property var sections: [
        ["launcher", "\ue721", "Launcher"],
        ["switches", "\ue73a", "Switches"],
        ["screens", "\ue7f4", "Screens"],
        ["island", "\ue8a9", "Island"],
        ["bars", "\ue90c", "Bars"],
        ["backup", "\ue81c", "Backup"]
    ]
    readonly property var elsewhere: [
        ["icons", "\ue70f", "Icons"],
        ["walls", "\ue771", "Look"]
    ]

    // ---- search: settings by name, and installed apps
    readonly property var settings: [
        ["Shortcut key for search", "launcher", "hotkey launcher alt space"],
        ["What search looks through", "launcher", "files clipboard emoji calculator web windows sources"],
        ["File search", "launcher", "everything windows index disk"],
        ["Wi-Fi", "switches", "network internet"],
        ["Bluetooth", "switches", ""],
        ["Do not disturb", "switches", "quiet notifications silence"],
        ["Pin the dock", "switches", "auto hide bottom"],
        ["Second screen's bar", "switches", "side monitor"],
        ["Name your screens", "screens", "monitor display rename left right above identify"],
        ["Give another screen a bar", "screens", "monitor third display add"],
        ["Flip top and bottom", "switches", "edge swap"],
        ["Light mode", "switches", "dark theme"],
        ["Auto two tone", "switches", "colors from wallpaper"],
        ["Windows follows the bar", "switches", "accent color"],
        ["A look per workspace", "switches", "wallpaper theme"],
        ["Matching icons", "switches", "logos tint"],
        ["Widgets on the bars", "bars", "move add remove order layout"],
        ["Island tabs", "island", "pages add remove enable disable ai usage weather media calendar system clocks pomodoro timer stopwatch alarms order reorder notifications phone dashboard"],
        ["Bar height and edge", "bars", "thickness size top bottom"],
        ["Back up your settings", "backup", "save export copy"],
        ["Restore a backup", "backup", "import undo"],
        ["Shortcut icons", "icons", "media apps system tools logo menu"],
        ["Wallpapers and themes", "walls", "colors look picture"],
        ["Weather", "weather", "city location forecast"]
    ]
    property string query: ""
    property var apps: null          // asked for on the first search
    property int pick: 0
    readonly property var results: {
        const q = query.trim().toLowerCase()
        if (!q)
            return []
        const rank = name => name.toLowerCase().startsWith(q) ? 0 : name.toLowerCase().includes(" " + q) ? 1 : 2
        const found = settings.filter(s => (s[0] + " " + s[2]).toLowerCase().includes(q))
            .map(s => ({ name: s[0], section: s[1], rank: rank(s[0]) }))
        const installed = (apps ?? []).filter(a => a.name.toLowerCase().includes(q))
            .map(a => ({ name: a.name, run: a.run, icon: a.icon, rank: rank(a.name) }))
        return found.concat(installed).sort((a, b) => a.rank - b.rank || a.name.localeCompare(b.name)).slice(0, 40)
    }
    onQueryChanged: {
        pick = 0
        if (query && apps === null) {
            apps = []
            finder.run()
        }
    }
    Process {
        id: finder
        command: page.store.args(["-Do", "apps"])
        format: "json"
        onFinished: page.apps = data?.length ? Array.from(data) : []
    }
    Process { id: starter }
    function choose(found) {
        if (!found)
            return
        find.text = ""
        if (found.section !== section)
            leave(() => open(found))
    }
    function open(found) {
        if (found.run) {
            starter.command = Array.from(found.run)
            starter.start()
            launched()
        } else if (sections.some(s => s[0] === found.section)) {
            picked(found.section)
        } else {
            jump(found.section)
        }
    }
    Component.onCompleted: {
        find.forceActiveFocus()
        call(script("screens"), takeScreens)
        call(script("undone"), data => { if (data?.undone) undone = data.undone })
    }

    Rectangle {
        width: 168
        height: parent.height
        radius: 18
        color: page.theme.colors.card

        // The orange drop that flows to the page you are on
        Item {
            x: 10
            y: 10
            width: parent.width - 20
            Droplet { id: railDrop; vertical: true; radius: 14; color: page.theme.colors.accent }
        }

        Column {
            x: 10
            y: 10
            width: parent.width - 20
            spacing: 4

            Rectangle {
                width: parent.width
                height: 34
                radius: 12
                color: page.theme.colors.control

                TextInput {
                    id: find
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    color: page.theme.colors.text
                    font.family: page.theme.popup.font.family
                    font.pixelSize: 13
                    onTextChanged: page.query = text
                    onAccepted: page.choose(page.results[page.pick])
                    Keys.onDownPressed: page.pick = Math.min(page.results.length - 1, page.pick + 1)
                    Keys.onUpPressed: page.pick = Math.max(0, page.pick - 1)
                }
                PrefsText {
                    theme: page.theme
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    visible: find.text === ""
                    text: "Search\u2026"
                    color: page.theme.colors.textTertiary
                }
            }
            Item { width: 1; height: 6 }

            Repeater {
                model: page.sections.concat([["", "", ""]], page.elsewhere)
                delegate: Item {
                    id: entry
                    required property var modelData
                    readonly property bool gap: modelData[0] === ""
                    readonly property bool away: page.elsewhere.some(e => e[0] === modelData[0])
                    width: parent.width
                    height: gap ? 14 : 38
                    readonly property bool chosen: page.section === modelData[0]
                    onChosenChanged: if (chosen) railDrop.target = entry
                    Component.onCompleted: if (chosen) railDrop.target = entry

                    Rectangle {
                        visible: !entry.gap
                        anchors.fill: parent
                        radius: 12
                        color: page.section !== entry.modelData[0] && over.containsMouse ? page.theme.colors.hover : "transparent"

                        Text {
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: entry.modelData[1]
                            font.family: page.theme.popup.iconFont.family
                            font.pixelSize: 15
                            color: page.section === entry.modelData[0] ? page.theme.colors.textOnAccent : page.theme.colors.text
                            Behavior on color { ColorAnimation { duration: 240; easing.type: Easing.InQuad } }
                        }
                        PrefsText {
                            theme: page.theme
                            x: 40
                            anchors.verticalCenter: parent.verticalCenter
                            text: entry.modelData[2] + (page.dirty && page.section === entry.modelData[0] ? "  \u2022" : "")
                            color: page.section === entry.modelData[0] ? page.theme.colors.textOnAccent : page.theme.colors.text
                            Behavior on color { ColorAnimation { duration: 240; easing.type: Easing.InQuad } }
                        }
                        PrefsText {
                            theme: page.theme
                            visible: entry.away
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\u203a"
                            color: page.theme.colors.textTertiary
                        }
                        MouseArea {
                            id: over
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const key = entry.modelData[0], away = entry.away
                                if (key !== page.section)
                                    page.leave(() => away ? page.jump(key) : page.picked(key))
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        x: 180
        width: parent.width - x
        height: parent.height
        radius: 18
        color: page.theme.colors.card

        Loader {
            id: shown
            anchors.fill: parent
            anchors.margins: 18
            anchors.bottomMargin: page.dirty || page.undone ? 64 : 18
            visible: page.query === ""
            sourceComponent: page.section === "switches" ? switches : page.section === "bars" ? bars : page.section === "backup" ? backup : page.section === "screens" ? screens : page.section === "island" ? islandTabs : launcher
        }
    }
    // Search results take the page's place while there is something typed
    Item {
        x: 180
        width: parent.width - x
        height: parent.height
        visible: page.query !== ""

        PrefsText {
            theme: page.theme
            x: 18
            y: 18
            visible: page.results.length === 0
            text: finder.running ? "Finding your apps\u2026" : "Nothing by that name"
            color: page.theme.colors.textSecondary
        }
        ListView {
            id: hits
            anchors.fill: parent
            anchors.margins: 12
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            spacing: 4
            model: page.results
            currentIndex: page.pick
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

            delegate: Rectangle {
                id: hit
                required property var modelData
                required property int index
                width: ListView.view.width
                height: 40
                radius: 12
                color: index === page.pick ? page.theme.colors.hover : page.theme.colors.control

                ShortcutIcon {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    size: 24
                    theme: page.theme
                    picture: hit.modelData.icon ?? ""
                    symbol: hit.modelData.run ? "" : "\ue713"
                    name: hit.modelData.name
                    matched: false
                }
                PrefsText { theme: page.theme; x: 48; anchors.verticalCenter: parent.verticalCenter; text: hit.modelData.name }
                PrefsText {
                    theme: page.theme
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: hit.modelData.run ? "Open app" : "Setting"
                    font.pixelSize: 11
                    color: page.theme.colors.textTertiary
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: page.pick = hit.index
                    onClicked: page.choose(hit.modelData)
                }
            }
        }
    }

    // Unsaved changes, or word that a save was taken back
    Rectangle {
        x: 192
        y: parent.height - height - 12
        width: parent.width - x - 12
        height: 44
        radius: 14
        visible: page.query === "" && (page.dirty || page.undone !== "")
        color: page.theme.colors.control
        border.width: 1
        border.color: page.theme.colors.accent

        PrefsText {
            theme: page.theme
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - buttons.width - 36
            text: page.dirty ? "\u2022  Unsaved changes. They are lost if you leave without saving." : page.undone
            color: page.theme.colors.accent
        }
        Row {
            id: buttons
            anchors.right: parent.right
            anchors.rightMargin: 7
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            PrefsChip { theme: page.theme; visible: page.dirty; label: "Discard"; onPressed: shown.item.discard() }
            PrefsChip { theme: page.theme; visible: page.dirty; label: "Save"; on: true; onPressed: shown.item.save() }
            PrefsChip { theme: page.theme; visible: !page.dirty; label: "OK"; onPressed: page.undone = "" }
        }
    }

    // Asked on the way out
    Rectangle {
        anchors.fill: parent
        radius: 18
        color: Qt.alpha("black", 0.6)
        visible: page.after !== null && page.dirty

        MouseArea { anchors.fill: parent; hoverEnabled: true }
        Rectangle {
            anchors.centerIn: parent
            width: 440
            height: 150
            radius: 18
            color: page.theme.colors.card
            border.width: 2
            border.color: page.theme.colors.accent

            PrefsText { theme: page.theme; x: 22; y: 20; text: "You have unsaved changes"; font.pixelSize: 17; font.weight: 600 }
            PrefsText { theme: page.theme; x: 22; y: 52; text: "If you leave now, they will be lost."; color: page.theme.colors.textSecondary }
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 18
                y: 100
                spacing: 8
                PrefsChip { theme: page.theme; label: "Keep editing"; onPressed: page.answer("stay") }
                PrefsChip { theme: page.theme; label: "Discard and leave"; onPressed: page.answer("discard") }
                PrefsChip { theme: page.theme; label: "Save"; on: true; onPressed: page.answer("save") }
            }
        }
    }

    Component { id: launcher; PrefsLauncher { prefs: page } }
    Component { id: switches; PrefsSwitches { prefs: page } }
    Component { id: bars; PrefsBars { prefs: page } }
    Component { id: backup; PrefsBackup { prefs: page } }
    Component { id: screens; PrefsScreens { prefs: page } }
    Component { id: islandTabs; PrefsIsland { prefs: page } }
}

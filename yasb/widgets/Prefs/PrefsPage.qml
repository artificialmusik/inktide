pragma ComponentBehavior: Bound

import QtQuick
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
    property string section: "launcher"
    signal picked(string section)
    signal jump(string tab)
    signal launched
    signal keep(string detail)        // about to make a change that rebuilds the bar
    property string detail: ""        // which part of a page to come back to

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
    }

    Rectangle {
        width: 168
        height: parent.height
        radius: 18
        color: page.theme.colors.card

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

                    Rectangle {
                        visible: !entry.gap
                        anchors.fill: parent
                        radius: 12
                        color: page.section === entry.modelData[0] ? page.theme.colors.accent : over.containsMouse ? page.theme.colors.hover : "transparent"

                        Text {
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: entry.modelData[1]
                            font.family: page.theme.popup.iconFont.family
                            font.pixelSize: 15
                            color: page.section === entry.modelData[0] ? page.theme.colors.textOnAccent : page.theme.colors.text
                        }
                        PrefsText {
                            theme: page.theme
                            x: 40
                            anchors.verticalCenter: parent.verticalCenter
                            text: entry.modelData[2]
                            color: page.section === entry.modelData[0] ? page.theme.colors.textOnAccent : page.theme.colors.text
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
                                if (entry.away)
                                    page.jump(entry.modelData[0])
                                else
                                    page.picked(entry.modelData[0])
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
            anchors.fill: parent
            anchors.margins: 18
            visible: page.query === ""
            sourceComponent: page.section === "switches" ? switches : page.section === "bars" ? bars : page.section === "backup" ? backup : page.section === "screens" ? screens : launcher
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

    Component { id: launcher; PrefsLauncher { prefs: page } }
    Component { id: switches; PrefsSwitches { prefs: page } }
    Component { id: bars; PrefsBars { prefs: page } }
    Component { id: backup; PrefsBackup { prefs: page } }
    Component { id: screens; PrefsScreens { prefs: page } }
}

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Shapes
import Yasb
import Yasb.Bar
import Yasb.Common
import "../IslandFront"
import "../IslandPlayer"
import "../IslandMonitor"
import "../IslandAtlas"
import "../IslandCalendar"
import "../IslandClock"
import "../IslandWeather"
import "../IslandQuota"
import "../IslandInbox"
import "../Ink"
import "../Shortcuts"
import "../Prefs"

// A dynamic island: a pill on the bar that grows into Media, Today, Weather and Wallpaper tabs,
// and drops a card for each new notification.
Item {
    id: root

    required property BarBase bar
    readonly property var theme: bar.theme

    // Over a full-screen game the bar sits underneath it. This brings the bar under the pointer to the
    // front and hands it the keyboard, so the game lets go of the mouse; click the game to go back.
    Hotkey {
        keys: "ctrl+alt+b"
        screen: "cursor"
        onActivated: root.reach()
    }

    // A game that holds itself on top still covers the bar, so a second press opens the island,
    // whose drop-down sits above it.
    function reach() {
        const window = root.Window.window
        if (window.active) {
            toggle()
            return
        }
        window.raise()
        window.requestActivate()
    }

    property string tab: "media"
    // Money in calendar titles is masked while this is on; remembered in a small file
    property bool hideMoney: false
    readonly property string privacyFile: FileStore.dataPath(root, "hide-money")

    function money(title) {
        return String(title).replace(/\$\s?\d[\d,]*(\.\d+)?/g, "$\u2022\u2022\u2022")
    }

    function togglePrivacy() {
        hideMoney = !hideMoney
        FileStore.write(privacyFile, hideMoney ? "1" : "0")
    }

    Component.onCompleted: {
        hideMoney = FileStore.exists(privacyFile) && FileStore.read(privacyFile) === "1"
        overGame.run()
    }

    // Lifts the bar over a full-screen game while the Start menu is open (one watcher for all bars)
    Process {
        id: overGame
        command: ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "{{HOME_FWD}}/.config/yasb/over_game.ps1", "-Start"]
    }
    property real now: Date.now()
    readonly property var icons: ({ previous: "\uf8ac", play: "\uf5b0", pause: "\uf8ae", next: "\uf8ad",
        shuffle: "\ue8b1", repeat: "\ue8ee", repeatOne: "\ue8ed", music: "\ue8d6", close: "\ue711" })

    // The next running timer, for the pill
    readonly property var nextTimer: alarms.timers.find(timer => !timer.paused)

    function time12(hour, minute) {
        return `${hour % 12 || 12}:${String(minute).padStart(2, "0")} ${hour < 12 ? "AM" : "PM"}`
    }

    function gigabytes(bytes) {
        return bytes >= 1099511627776 ? `${(bytes / 1099511627776).toFixed(1)} TB` : `${(bytes / 1073741824).toFixed(bytes < 107374182400 ? 1 : 0)} GB`
    }

    function speed(rate) {
        return rate >= 1048576 ? `${(rate / 1048576).toFixed(1)} MB/s` : `${(rate / 1024).toFixed(0)} KB/s`
    }

    function showRinging() {
        if (alarms.ringing !== undefined && Window.window) {
            toast.hide()
            attach(bell)
            bell.show()
        } else {
            bell.hide()
        }
    }

    // The Nexus fire effect's colours: deep red, orange, ember yellow
    function flame(level) {
        const mix = (a, b, t) => Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1)
        const x = Math.max(0, Math.min(1, level))
        return x < 0.5 ? mix(Qt.darker(root.theme.colors.accent, 1.4), root.theme.colors.accent, x * 2)
            : mix(root.theme.colors.accent, root.theme.colors.warning, x * 2 - 1)
    }

    readonly property Gradient blaze: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: Qt.darker(root.theme.colors.accent, 1.8) }
        GradientStop { position: 0.65; color: root.theme.colors.accent }
        GradientStop { position: 1; color: root.theme.colors.warning }
    }

    function weatherGlyph(name) {
        if (name.startsWith("sunny")) return "\u2600\ufe0f"
        if (name.startsWith("clear")) return "\ud83c\udf19"
        if (name.startsWith("cloudy")) return "\u2601\ufe0f"
        if (name.startsWith("foggy")) return "\ud83c\udf2b\ufe0f"
        if (name.startsWith("drizzle") || name.startsWith("rainy")) return "\ud83c\udf27\ufe0f"
        if (name.startsWith("snowy")) return "\u2744\ufe0f"
        if (name.startsWith("thunder")) return "\u26c8\ufe0f"
        return "\ud83c\udf21\ufe0f"
    }

    function clockText(seconds) {
        const total = Math.max(0, Math.floor(seconds))
        const pad = v => String(v).padStart(2, "0")
        const h = Math.floor(total / 3600)
        const m = Math.floor(total % 3600 / 60)
        return h > 0 ? `${h}:${pad(m)}:${pad(total % 60)}` : `${m}:${pad(total % 60)}`
    }

    // What the pop-out is showing: the page tabs, and the bar item it hangs under
    property list<string> group: []
    property Item anchorItem: root
    // Going to a page from inside the island gives it a tab for now, chosen or not
    function showTab(key) {
        if (!group.includes(key))
            group = Array.from(group).concat(key)
        tab = key
    }
    readonly property bool showing: panel.target === 1
    property real shutAt: 0
    property Item shutAnchor: null

    // Pages that have their own icon on the bar, and that icon's widget
    readonly property var owners: ({ media: "MediaPill", ai: "AiUsage", weather: "WeatherPill", notes: "Notices", phone: "Notices" })
    readonly property var allPages: ["dash", "media", "today", "notes", "phone", "weather", "alarms", "system", "ai", "walls", "settings"]

    function onBar(name) {
        return bar.slots.some(slot => Array.from(slot.content.children).some(child => child.modelData?.name === name))
    }

    // Each page's tab. The ones with a hint can be turned on or off under Settings, Island.
    readonly property var pageInfo: [
        { key: "dash", glyph: "\ue80a", name: "Dashboard", hint: "Everything at once" },
        { key: "media", glyph: "\ue8d6", name: "Media", hint: "Playing now and your apps" },
        { key: "today", glyph: "\ue787", name: "Today", hint: "Calendar and what is coming" },
        { key: "notes", glyph: "\uea8f", name: "Alerts", hint: "Notifications" },
        { key: "phone", glyph: "\ue8ea", name: "Phone", hint: "Your phone's alerts" },
        { key: "weather", glyph: "\ue706", name: "Weather", hint: "Forecast" },
        { key: "alarms", glyph: "\ue823", name: "Clocks", hint: "Pomodoro, timers and alarms" },
        { key: "system", glyph: "\ue7f4", name: "System", hint: "This PC's readings" },
        { key: "ai", glyph: "\ue99a", name: "AI", hint: "AI usage limits" },
        { key: "walls", glyph: "\ue8b9", name: "Wallpapers", hint: "Pictures and colors" },
        { key: "icons", glyph: "\ue70f", name: "Icons" },
        { key: "settings", glyph: "\ue713", name: "Settings" }
    ]

    // Your choices; a page you have not chosen for is offered unless its own bar item already opens it
    readonly property string tabsFile: FileStore.dataPath(root, "island-pages")
    property var pageChoice: ({})
    function readTabs() {
        let read = {}
        if (FileStore.exists(tabsFile))
            try { read = JSON.parse(FileStore.read(tabsFile)) } catch (e) { }
        pageChoice = read
    }
    function onBarAlready(key) {
        return key !== "media" && !!owners[key] && onBar(owners[key])
    }
    function inTabs(key) {
        return key === "settings" || (pageChoice[key] ?? !onBarAlready(key))
    }
    // Your order; pages it does not name keep their usual place at the end
    function orderedPages() {
        const saved = (pageChoice.order ?? []).filter(key => allPages.includes(key))
        return saved.concat(allPages.filter(key => !saved.includes(key)))
    }
    function tabPages() {
        readTabs()
        return orderedPages().filter(inTabs)
    }
    function setOrder(keys) {
        keepTabs(Object.assign({}, pageChoice, { order: keys }))
    }
    function setInTabs(key, on) {
        const next = Object.assign({}, pageChoice)
        next[key] = on
        keepTabs(next)
    }
    function resetTabs() { keepTabs({}) }
    function keepTabs(choice) {
        pageChoice = choice
        FileStore.write(tabsFile, JSON.stringify(choice))
        group = orderedPages().filter(inTabs)      // the open tabs follow at once
    }

    // The date opens the pages chosen for the island, on the first of them
    function toggle() {
        const pages = tabPages()
        openPages(pages, pages[0], root)
    }

    // Settings with changes not yet saved: ask before they are thrown away
    function held(leave) {
        const page = settingsPage.item
        if (!page?.dirty || !panel.visible || panel.target !== 1 || tab !== "settings")
            return false
        page.ask(leave)
        return true
    }

    function openPages(keys, key, from) {
        if (held(() => openPages(keys, key, from)))
            return
        const open = panel.visible && panel.target === 1
        if (open && anchorItem === from) {
            close()
            return
        }
        // The same click that took focus away from the pop-out must not reopen it
        if (!open && shutAnchor === from && Date.now() - shutAt < 350)
            return
        toast.hide()
        group = keys
        anchorItem = from
        tab = key
        place()
        panel.target = 1
        panel.show()
        panel.requestActivate()
    }

    // A bubble just under the bar, in the middle of its screen
    function place() {
        const middle = root.mapToItem(null, root.width / 2, 0).x
        const span = root.bar.islands?.find(span => middle >= span[0] && middle <= span[1])
        panel.notch = span ? span[1] - span[0] + 2 * panel.shoulder : 260
        panel.x = Math.round(root.Screen.virtualX + (root.Screen.width - panel.width) / 2)
        panel.y = root.edgeY(panel)
    }

    function close() {
        if (held(() => close()))
            return
        if (panel.target === 1) {
            shutAt = Date.now()
            shutAnchor = anchorItem
        }
        panel.target = 0
    }

    // A bar icon opens its own page under itself, and closes it on a second click
    function openTab(key, from) {
        openPages(key === "notes" ? ["notes", "phone"] : [key], key, from ?? root)
    }

    // The icon editor: media apps, system tools, bar shortcuts and the logo menu
    property string editGroup: "media"
    function editIcons(which, from) {
        if (held(() => editIcons(which, from)))
            return
        editGroup = which
        if (panel.visible && panel.target === 1) {
            if (!group.includes("icons"))
                group = Array.from(group).concat("icons")
            tab = "icons"
            return
        }
        openPages(tabPages().concat("icons"), "icons", from ?? root)
    }

    // Settings, opened on its own from the logo menu
    property string settingsSection: "launcher"
    property string settingsDetail: ""
    // Saving a bar or launcher setting rebuilds the bar, this widget with it: leave a note
    // so the new one reopens the page where it was
    readonly property string reopenFile: FileStore.dataPath(root, "settings-reopen")
    function keepSettings(detail) {
        FileStore.write(reopenFile, JSON.stringify({ at: Date.now(), section: settingsSection, detail: detail,
            screen: root.Screen.virtualX + "," + root.Screen.virtualY }))
    }
    Timer {
        interval: 500
        running: true
        onTriggered: {
            if (!FileStore.exists(root.reopenFile))
                return
            let note = null
            try { note = JSON.parse(FileStore.read(root.reopenFile)) } catch (e) { return }
            if (Date.now() - note.at > 9000 || note.screen !== root.Screen.virtualX + "," + root.Screen.virtualY)
                return
            FileStore.write(root.reopenFile, "{}")
            root.settingsSection = note.section
            root.settingsDetail = note.detail
            root.openSettings(root)
        }
    }
    function openSettings(from) {
        if (panel.visible && panel.target === 1) {
            if (!group.includes("settings"))
                group = Array.from(group).concat("settings")
            tab = "settings"
            return
        }
        openPages(tabPages(), "settings", from ?? root)
    }

    ShortcutStore {
        id: shortcuts
        // Widgets on this bar with icons of their own read the change too
        onChanged: {
            for (const slot of root.bar.slots)
                for (const child of slot.content.children)
                    child.item?.reloadShortcuts?.()
        }
    }

    readonly property var phoneNotes: center.notifications.filter(n => /YourPhone|PhoneLink|CrossDevice/i.test(n.appId) || n.appName === "Phone Link")

    // Over the pill, flush with the screen's edge, so the island itself appears to grow
    // The bar may be along the bottom of the screen, and then everything opens upward
    readonly property bool low: root.bar.edge === "bottom"
    function edgeY(popup) {
        return low ? Window.window.y + Window.window.height - popup.height : Window.window.y
    }

    function attach(popup) {
        popup.x = Math.round(mapToGlobal(width / 2, 0).x - popup.width / 2)
        popup.y = edgeY(popup)
    }

    implicitWidth: pill.implicitWidth
    implicitHeight: 30

    Component.onDestruction: {
        panel.hide()
        toast.hide()
        bell.hide()
    }

    // An alarm that was ringing when YASB restarted comes back once the bar's window exists
    Timer { interval: 1500; running: true; onTriggered: root.showRinging() }

    readonly property var clockwork: alarms
    AlarmClock {
        id: alarms
        onRingingChanged: root.showRinging()
    }

    NowPlaying {
        id: player
        positionInterval: panel.visible ? 500 : 1000
    }

    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.now = Date.now() }

    WeatherForecast {
        id: weather
        units: "imperial"
        timeFormat: "12h"
        updateInterval: 900000
        hideDecimal: true
        Component.onCompleted: setLocation({ name: "New York", latitude: 40.7128, longitude: -74.006 })
    }


    // The AI page's numbers, read while it is showing
    Process {
        id: aiData
        readonly property bool wanted: panel.visible && root.tab === "ai"
        command: ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "{{HOME_FWD}}/.config/yasb/ai_usage.ps1"]
        format: "json"
        interval: 120000
        onWantedChanged: if (wanted) run()
    }

    // Kept alive with the bar, so the dashboard's switch knows the state the moment it opens
    BluetoothMonitor {
        id: radio
        Component.onCompleted: refresh()
    }

    NotificationCenter {
        id: center

        property var seen: null

        onNotificationsChanged: {
            const ids = notifications.map(n => n.id)
            // The first list is what was already there, not news
            if (seen !== null && !doNotDisturb && root.Screen.virtualX === 0 && root.Screen.virtualY === 0
                    && !panel.visible && alarms.ringing === undefined) {
                const fresh = notifications.find(n => !seen.includes(n.id) && Date.now() - n.time < 60000)
                if (fresh)
                    toast.present(fresh)
            }
            seen = ids
        }
    }

    component NoteList: Item {
        id: list

        property string title
        property var notes: []
        property string empty
        property bool clearable: false

                Words { text: list.title; font.weight: 600 }
                Words {
                    anchors.right: parent.right
                    visible: list.clearable && list.notes.length > 0
                    text: "Clear all"
                    color: root.theme.colors.accent
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: center.clearAll()
                    }
                }
                Words {
                    anchors.centerIn: parent
                    visible: list.notes.length === 0
                    text: list.empty
                    color: root.theme.colors.textTertiary
                }

                ListView {
                    y: 26
                    width: parent.width
                    height: parent.height - 26
                    clip: true
                    spacing: 6
                    model: list.notes
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        id: note

                        required property var modelData

                        width: ListView.view.width
                        height: 54
                        radius: 12
                        color: root.theme.colors.card

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                center.activate(note.modelData.id)
                                root.close()
                            }
                        }
                        Image {
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: 28
                            height: 28
                            source: note.modelData.logo || note.modelData.icon
                            sourceSize: Qt.size(56, 56)
                        }
                        Column {
                            x: 48
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 76
                            Words { width: parent.width; text: note.modelData.title || note.modelData.appName; font.weight: 600; font.pixelSize: 12 }
                            Words { width: parent.width; text: note.modelData.body.replace(/\n/g, " "); color: root.theme.colors.textSecondary; font.pixelSize: 11 }
                        }
                        Glyph {
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.icons.close
                            font.pixelSize: 11
                            color: root.theme.colors.textTertiary
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -8
                                cursorShape: Qt.PointingHandCursor
                                onClicked: center.dismiss(note.modelData.id)
                            }
                        }
                    }
                }
    }

    component Glyph: Text {
        color: root.theme.colors.text
        font.family: root.theme.popup.iconFont.family
        font.pixelSize: 16
    }

    component Words: Text {
        color: root.theme.colors.text
        font.family: root.theme.popup.font.family
        font.pixelSize: 13
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    component Round: Item {
        id: round

        property string source: ""
        property real size: 20

        width: size
        height: size

        Image {
            id: picture
            anchors.fill: parent
            source: round.source
            sourceSize: Qt.size(round.size * 2, round.size * 2)
            fillMode: Image.PreserveAspectCrop
            visible: false
        }
        Rectangle { id: mask; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true }
        MultiEffect {
            anchors.fill: parent
            source: picture
            maskEnabled: true
            maskSource: mask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            visible: picture.status === Image.Ready
        }
        Glyph {
            anchors.centerIn: parent
            visible: picture.status !== Image.Ready
            text: root.icons.music
            font.pixelSize: round.size * 0.6
        }
    }

    component Control: Rectangle {
        id: control

        property string glyph
        property bool lit: false
        property bool primary: false
        signal pressed

        width: primary ? 40 : 30
        height: width
        radius: width / 2
        color: primary ? root.theme.colors.accent : over.containsMouse ? root.theme.colors.hover : "transparent"
        opacity: enabled ? 1 : 0.3

        Glyph {
            anchors.centerIn: parent
            text: control.glyph
            color: control.primary ? root.theme.colors.textOnAccent
                : control.lit ? root.theme.colors.accent : root.theme.colors.text
        }
        MouseArea {
            id: over
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: control.pressed()
        }
    }

    component Pill: Rectangle {
        id: button

        property string text
        property bool solid: false
        signal pressed

        width: word.implicitWidth + 18
        height: 28
        radius: 14
        color: solid ? root.theme.colors.accent : touch.containsMouse ? root.theme.colors.hover : root.theme.colors.control

        Words {
            id: word
            anchors.centerIn: parent
            text: button.text
            elide: Text.ElideNone
            font.pixelSize: 12
            color: button.solid ? root.theme.colors.textOnAccent : root.theme.colors.text
        }
        MouseArea {
            id: touch
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.pressed()
        }
    }

    // A number with buttons above and below; the wheel works too
    component Stepper: Rectangle {
        id: stepper

        property string text
        signal stepped(int by)

        width: 40
        height: 54
        radius: 12
        color: root.theme.colors.card

        Words { anchors.centerIn: parent; text: stepper.text; font.pixelSize: 18; elide: Text.ElideNone }
        Glyph { anchors.horizontalCenter: parent.horizontalCenter; y: 3; text: "\ue70e"; font.pixelSize: 9; color: root.theme.colors.textTertiary }
        Glyph { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 3; text: "\ue70d"; font.pixelSize: 9; color: root.theme.colors.textTertiary }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => stepper.stepped(mouse.y < height / 2 ? 1 : -1)
            onWheel: wheel => stepper.stepped(wheel.angleDelta.y > 0 ? 1 : -1)
        }
    }

    component Meter: Rectangle {
        id: meter

        property string title
        property string value
        property string detail
        property real level: 0

        width: 125
        height: 96
        radius: 14
        color: root.theme.colors.card

        Column {
            x: 12
            y: 9
            width: parent.width - 24
            spacing: 2
            Words { text: meter.title; color: root.theme.colors.textTertiary; font.pixelSize: 11 }
            Words { text: meter.value; font.pixelSize: 24; font.weight: 600; elide: Text.ElideNone }
            Words { width: parent.width; text: meter.detail; color: root.theme.colors.textSecondary; font.pixelSize: 11 }
        }
        Rectangle {
            x: 12
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 9
            width: parent.width - 24
            height: 4
            radius: 2
            color: root.theme.colors.control
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, meter.level))
                height: parent.height
                radius: 2
                color: meter.level >= 0.95 ? root.theme.colors.critical : root.theme.colors.warning
                gradient: meter.level >= 0.8 ? null : root.blaze
                Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
            }
        }
    }

    HoverHandler { id: pillHover }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggle()
        onWheel: wheel => {
            if (wheel.angleDelta.y !== 0)
                player.switchSession(wheel.angleDelta.y > 0 ? -1 : 1)
        }
    }

    Row {
        id: pill

        anchors.verticalCenter: parent.verticalCenter
        height: parent.height
        spacing: 10

        Words {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.nextTimer !== undefined
            text: root.nextTimer ? `\u23f3 ${root.clockText((root.nextTimer.endsAt - alarms.now) / 1000)}` : ""
            elide: Text.ElideNone
            color: root.theme.colors.accent
            font: root.theme.bar.font
        }

        Words {
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.formatDateTime(new Date(root.now), "ddd dd MMM  h:mm AP")
            elide: Text.ElideNone
            font: root.theme.bar.font
        }
    }

    // ---- The open island ----
    PopupWindow {
        id: panel

        property int target: 0
        property real open: target
        onTargetChanged: if (target === 1) {
            shortcuts.load()
            drip.restart()
        }
        // One drop lets go of the foot as the island arrives
        property real fall: 0
        SequentialAnimation {
            id: drip
            PropertyAction { target: panel; property: "fall"; value: 0 }
            PauseAnimation { duration: 280 }
            NumberAnimation { target: panel; property: "fall"; from: 0; to: 1; duration: 440; easing.type: Easing.InQuad }
        }
        readonly property real shoulder: 18
        // How wide the island is on the bar; the panel grows out of exactly that
        property real notch: 260
        // The dashboard is the big view; every other tab keeps the small one
        readonly property bool big: ["dash", "media", "system", "walls", "today", "alarms", "ai", "weather", "notes", "phone", "icons", "settings"].includes(root.tab)
        readonly property real fullWidth: root.tab === "dash" ? 1180 : big ? 1108 : 588
        readonly property real fullHeight: root.tab === "dash" ? 780 : big ? 700 : 310
        // What is drawn glides between the two sizes
        property real drawnWidth: fullWidth
        property real drawnHeight: fullHeight
        Behavior on drawnWidth { enabled: panel.open === 1; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        Behavior on drawnHeight { enabled: panel.open === 1; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        onFullWidthChanged: if (visible) Qt.callLater(root.place)

        // Spare room for the spring to overshoot into
        width: fullWidth + 48
        height: fullHeight + 32

        Behavior on open { NumberAnimation { duration: panel.target ? 420 : 260; easing.type: panel.target ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 1.1 } }
        onOpenChanged: if (open === 0 && target === 0) hide()
        onActiveChanged: if (!active && visible && !holding) root.close()

        // Changing the desktop picture takes the focus for a moment; that is not a click away
        property bool holding: false
        Timer {
            id: hold
            interval: 3000
            onTriggered: {
                panel.holding = false
                if (panel.visible)
                    panel.requestActivate()
            }
        }

        // A close that lands before the opening has moved leaves "open" at 0 with no
        // change to react to; without this the folded window would stay over the bar
        Timer {
            running: panel.visible && panel.target === 0
            interval: 450
            onTriggered: panel.hide()
        }

        Shortcut { sequence: "Escape"; onActivated: root.close() }

        Rectangle {
            width: 13 - 5 * panel.fall
            height: width + 6 * panel.fall
            radius: width / 2
            x: (parent.width - width) / 2 + panel.drawnWidth * 0.16
            y: root.low ? parent.height - body.height - height - 2 - 18 * panel.fall : body.height + 2 + 18 * panel.fall
            visible: panel.fall > 0 && panel.fall < 1 && panel.target === 1
            opacity: 1 - panel.fall * panel.fall
            color: Qt.alpha(root.theme.popup.background, Math.max(root.theme.popup.background.a, 0.92))
        }

        Item {
            id: body


            anchors.horizontalCenter: parent.horizontalCenter
            y: root.low ? parent.height - height : 0
            width: panel.notch + (panel.drawnWidth - panel.notch) * panel.open
            height: root.bar.height + (panel.drawnHeight - root.bar.height) * panel.open
            clip: true

            // The notch itself, stretched: flush with the screen's edge, curving in where it joins
            Ink {
                anchors.fill: parent
                flipped: root.low
                tint: Qt.alpha(root.theme.popup.background, Math.max(root.theme.popup.background.a, root.theme.colors.background.hslLightness > 0.5 ? 0.97 : 0.9))
                fillet: panel.shoulder
                foot: 32
            }

            // Solid behind the bar's own date and weather, so they don't show through
            Rectangle {
                // Only once the island is actually out, never over the folded bar
                visible: panel.open > 0.05
                anchors.horizontalCenter: parent.horizontalCenter
                width: panel.notch - 2 * panel.shoulder
                height: root.bar.height
                y: root.low ? parent.height - height : 0
                color: root.theme.colors.background
                topLeftRadius: root.low ? 16 : 0
                topRightRadius: root.low ? 16 : 0
                bottomLeftRadius: root.low ? 0 : 16
                bottomRightRadius: root.low ? 0 : 16
            }

            // Content keeps its full size and is uncovered as the island grows
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: panel.fullWidth - 2 * panel.shoulder
                height: panel.fullHeight
                y: root.low ? parent.height - height : 0
                opacity: Math.max(0, panel.open * 2 - 1)

                // A click on the empty header folds the island away, like clicking the pill
                MouseArea {
                    width: parent.width
                    height: 46
                    onClicked: root.close()
                }

                Rectangle {
                    x: 12
                    y: 8
                    width: tabs.width + 8
                    height: 36
                    radius: 18
                    color: root.theme.colors.card
                    // A click that misses a tab by a hair must not fold the island away
                    MouseArea { anchors.fill: parent }
                }
                Item {
                    x: 16
                    y: 12
                    width: tabs.width
                    height: 28
                    Droplet { id: tabDrop; color: root.theme.colors.accent }
                }

                Row {
                    id: tabs
                    x: 16
                    y: 12
                    spacing: 4

                    Repeater {
                        model: root.group.map(key => root.pageInfo.find(page => page.key === key)).filter(page => page)

                        Rectangle {
                            id: chip

                            required property var modelData
                            readonly property bool chosen: root.tab === modelData.key
                            onChosenChanged: if (chosen) tabDrop.target = chip
                            Component.onCompleted: if (chosen) tabDrop.target = chip

                            height: 28
                            width: chipRow.implicitWidth + 20
                            radius: 14
                            color: !chosen && chipArea.containsMouse ? root.theme.colors.hover : "transparent"
                            Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                            Row {
                                id: chipRow
                                anchors.centerIn: parent
                                spacing: 6
                                Glyph {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: chip.modelData.glyph
                                    font.pixelSize: 13
                                    color: chip.chosen ? root.theme.colors.textOnAccent : root.theme.colors.text
                                    Behavior on color { ColorAnimation { duration: 240; easing.type: Easing.InQuad } }
                                }
                                Words {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: chip.chosen
                                    text: chip.modelData.name
                                    elide: Text.ElideNone
                                    color: chip.chosen ? root.theme.colors.textOnAccent : root.theme.colors.text
                                    Behavior on color { ColorAnimation { duration: 240; easing.type: Easing.InQuad } }
                                }
                            }
                            MouseArea {
                                id: chipArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const key = chip.modelData.key
                                    if (key !== root.tab && !root.held(() => root.tab = key))
                                        root.tab = key
                                }
                            }
                        }
                    }
                }

                Words {
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    y: 18
                    visible: root.anchorItem === root
                    text: Qt.formatDateTime(new Date(root.now), "ddd d MMM  ·  h:mm AP")
                    color: root.theme.colors.textSecondary
                    elide: Text.ElideNone
                }

                Item {
                    id: pages
                    x: 16
                    y: 52
                    width: parent.width - 32
                    height: parent.height - 66

                    // A new tab fades up into place
                    ParallelAnimation {
                        id: arrive
                        NumberAnimation { target: pages; property: "opacity"; from: 0; to: 1; duration: 240; easing.type: Easing.OutCubic }
                        NumberAnimation { target: pages; property: "y"; from: 62; to: 52; duration: 280; easing.type: Easing.OutCubic }
                    }
                    Connections {
                        target: root
                        function onTabChanged() { arrive.restart() }
                    }

                    IslandFront {
                        anchors.fill: parent
                        visible: root.tab === "dash"
                        shown: panel.visible && panel.target === 1 && root.tab === "dash"
                        theme: root.theme
                        player: player
                        weather: weather
                        now: root.now
                        glyphFor: root.weatherGlyph
                        alerts: center
                        bluetooth: radio
                        hideMoney: root.hideMoney
                        money: root.money
                        onPrivacyToggled: root.togglePrivacy()
                        onSettingsRequested: root.openSettings(root)
                        onCloseRequested: root.close()
                    }

                    // AI plans: usage, pace and ways in
                    Loader {
                        anchors.fill: parent
                        active: panel.visible && root.tab === "ai"
                        sourceComponent: IslandQuota {
                            theme: root.theme
                            usage: aiData.data
                            now: root.now
                            onCloseRequested: root.close()
                        }
                    }

                    // Media: player, mixer and media apps
                    IslandPlayer {
                        anchors.fill: parent
                        visible: root.tab === "media"
                        shown: panel.visible && panel.target === 1 && root.tab === "media"
                        theme: root.theme
                        player: player
                        icons: root.icons
                        store: shortcuts
                        onEditRequested: root.editIcons("media")
                    }

                    // The calendar: a month with its events, and the chosen day's list
                    Loader {
                        anchors.fill: parent
                        active: panel.visible && root.tab === "today"
                        sourceComponent: IslandCalendar {
                            theme: root.theme
                            now: root.now
                            money: root.money
                            hideMoney: root.hideMoney
                            shown: panel.visible && panel.target === 1
                            onPrivacyToggled: root.togglePrivacy()
                            onCloseRequested: root.close()
                        }
                    }

                    // Every notification and the phone's health; the phone tab starts on the phone's
                    Loader {
                        anchors.fill: parent
                        active: panel.visible && (root.tab === "notes" || root.tab === "phone")
                        sourceComponent: IslandInbox {
                            theme: root.theme
                            feed: center
                            phoneNotes: root.phoneNotes
                            gigabytes: root.gigabytes
                            start: root.tab === "phone" ? "Phone" : ""
                            shown: panel.visible && panel.target === 1
                            onCloseRequested: root.close()
                        }
                    }


                    // Weather
                    Loader {
                        anchors.fill: parent
                        active: panel.visible && root.tab === "weather"
                        sourceComponent: IslandWeather {
                            theme: root.theme
                            forecast: weather
                            glyph: root.weatherGlyph
                            onCloseRequested: root.close()
                        }
                    }

                    // Clock, stopwatch, timers and alarms. Kept loaded so a running stopwatch survives.
                    IslandClock {
                        anchors.fill: parent
                        visible: root.tab === "alarms"
                        theme: root.theme
                        alarms: root.clockwork
                        icons: root.icons
                        now: root.now
                        shown: panel.visible && root.tab === "alarms"
                    }

                    // This PC. The readers only run while the tab is open.
                    Loader {
                        anchors.fill: parent
                        active: panel.visible && root.tab === "system"
                        sourceComponent: IslandMonitor {
                            theme: root.theme
                            store: shortcuts
                            onEditRequested: root.editIcons("system")
                            onCloseRequested: root.close()
                        }
                    }

                    // Add, remove and reorder the shortcut icons
                    Loader {
                        anchors.fill: parent
                        active: panel.visible && root.tab === "icons"
                        sourceComponent: ShortcutEditor {
                            theme: root.theme
                            store: shortcuts
                            group: root.editGroup
                            onPicked: which => root.editGroup = which
                        }
                    }

                    // Settings: the launcher, switches, bars and backups
                    Loader {
                        id: settingsPage
                        anchors.fill: parent
                        active: panel.visible && root.tab === "settings"
                        sourceComponent: PrefsPage {
                            theme: root.theme
                            store: shortcuts
                            bar: root.bar
                            island: root
                            alerts: center
                            bluetooth: radio
                            section: root.settingsSection
                            detail: root.settingsDetail
                            onKeep: detail => root.keepSettings(detail)
                            onPicked: which => root.settingsSection = which
                            onJump: tab => tab === "icons" ? root.editIcons(root.editGroup) : root.showTab(tab)
                            onLaunched: root.close()
                        }
                    }

                    // Wallpapers and color schemes
                    IslandAtlas {
                        onCloseRequested: root.close()
                        onChanging: { panel.holding = true; hold.restart() }
                        anchors.fill: parent
                        visible: root.tab === "walls"
                        shown: panel.visible && panel.target === 1 && root.tab === "walls"
                        theme: root.theme
                    }
                }
            }
        }
    }

    // ---- An alarm or timer going off: stays until you answer it ----
    PopupWindow {
        id: bell

        width: 420
        height: 108
        flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.NoDropShadowWindowHint
            | Qt.WindowDoesNotAcceptFocus

        Rectangle {
            anchors.fill: parent
            color: "transparent"

            Ink {
                anchors.fill: parent
                flipped: root.low
                tint: root.theme.popup.background
                foot: 26
            }

            Words {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 16
                text: !alarms.ringing ? "" : `\u23f0  ${alarms.ringing.name || (alarms.ringing.kind === "timer" ? "Timer done" : "Alarm")}`
                font.pixelSize: 18
                font.weight: 600
                elide: Text.ElideNone
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 16
                spacing: 10

                Pill { text: "Stop"; solid: true; onPressed: alarms.stop() }
                Pill { text: "Snooze 5 min"; onPressed: alarms.snooze(5) }
            }
        }
    }

    // ---- A new notification drops out of the island ----
    PopupWindow {
        id: toast

        property var note: null
        property int target: 0
        property real open: target

        function present(entry) {
            note = entry
            root.attach(toast)
            target = 1
            show()
            dismissal.restart()
        }

        width: 460
        height: 84
        flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.NoDropShadowWindowHint
            | Qt.WindowDoesNotAcceptFocus

        Behavior on open { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        onOpenChanged: if (open === 0 && target === 0) hide()

        Timer {
            id: dismissal
            interval: 5000
            onTriggered: toastArea.containsMouse ? restart() : toast.target = 0
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 220 + 240 * toast.open
            height: parent.height * toast.open
            y: root.low ? parent.height - height : 0
            clip: true
            color: "transparent"

            Ink {
                anchors.fill: parent
                tint: Qt.alpha(root.theme.colors.background, 0.98); foot: 26
                flipped: root.low
            }

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 460
                height: 84
                opacity: Math.max(0, toast.open * 2 - 1)

                Image {
                    x: 40
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -2
                    fillMode: Image.PreserveAspectFit
                    width: 36
                    height: 36
                    source: toast.note ? toast.note.logo || toast.note.icon : ""
                    sourceSize: Qt.size(72, 72)
                }
                Column {
                    x: 90
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -2
                    width: parent.width - x - 38
                    Words { width: parent.width; text: toast.note?.appName ?? ""; color: root.theme.colors.textTertiary; font.pixelSize: 11 }
                    Words { width: parent.width; text: toast.note?.title ?? ""; font.weight: 600 }
                    Words { width: parent.width; text: (toast.note?.body ?? "").replace(/\n/g, " "); color: root.theme.colors.textSecondary; font.pixelSize: 12 }
                }
            }

            MouseArea {
                id: toastArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    center.activate(toast.note.id)
                    toast.target = 0
                }
            }
        }
    }
}

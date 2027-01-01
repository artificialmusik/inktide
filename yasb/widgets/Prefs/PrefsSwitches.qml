pragma ComponentBehavior: Bound

import QtQuick
import Yasb
import "screens.js" as Screens

// Every on/off in one place. Each one is the same setting as the toggle it has elsewhere.
Item {
    id: view

    required property var prefs
    readonly property var theme: prefs.theme
    property string wrong: ""

    // The same PowerShell each script's own toggle uses
    function powershell(script, extra) {
        const shell = script === "windows_colors.ps1" ? ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass"] : ["pwsh", "-NoProfile"]
        return shell.concat(["-File", prefs.home + script], extra)
    }

    // ---- bars
    property var pinned: null
    property var second: null
    function takePin(d) { if (d) pinned = d.pinned ?? false }
    function takeSecond(d) { if (d) second = d.on ?? true }
    // These three rewrite config.yaml, so they wait for Save and go in together
    property var want: ({})
    readonly property bool dirty: Object.keys(want).length > 0
    function stage(key, value, saved) {
        const all = Object.assign({}, want)
        if (value === saved)
            delete all[key]
        else
            all[key] = value
        want = all
    }
    function save() {
        prefs.keep("")
        prefs.call(prefs.script("toggle", Object.keys(want)), data => {
            if (!data?.done)
                return
            want = ({})
            prefs.call(powershell("dock_pin.ps1", []), takePin)
            prefs.call(powershell("second_bar.ps1", []), takeSecond)
        })
    }
    function discard() { want = ({}) }

    // ---- looks
    property var windows: null
    property var realm: null
    function takeWindows(d) { if (d) windows = d.on ?? false }
    function takeRealm(d) { if (d) realm = d.on ?? false }
    function askWindows() { prefs.call(powershell("windows_colors.ps1", ["-Do", "info"]), takeWindows) }
    function askRealm() { prefs.call(powershell("looks.ps1", ["-Do", "info"]), takeRealm) }

    readonly property bool light: theme.colors.background.hslLightness > 0.5
    readonly property string autoFile: FileStore.dataPath(view, "theme-auto")
    readonly property string linkFile: FileStore.dataPath(view, "theme-link")
    property bool auto: false
    property string link: "colors"

    Process { id: painter }
    function paint(extra) {
        painter.command = ["conhost.exe", "--headless", "pwsh", "-NoProfile", "-File", prefs.home + "theme.ps1"].concat(extra)
        painter.start()
    }
    WifiNetworks { id: wifi; watching: true }

    Component.onCompleted: {
        if (FileStore.exists(autoFile))
            auto = FileStore.read(autoFile) === "1"
        if (FileStore.exists(linkFile))
            link = FileStore.read(linkFile)
        prefs.call(powershell("dock_pin.ps1", []), takePin)
        prefs.call(powershell("second_bar.ps1", []), takeSecond)
        askWindows()
        askRealm()
    }

    component Line: Rectangle {
        id: line
        property string title
        property string hint
        property bool on: false
        property bool toggles: true
        signal pressed
        width: parent.width
        height: 44
        radius: 12
        color: view.theme.colors.control

        PrefsText { theme: view.theme; x: 12; y: line.hint ? 4 : 13; text: line.title }
        PrefsText {
            theme: view.theme
            x: 12
            y: 23
            width: parent.width - 68
            text: line.hint
            font.pixelSize: 11
            color: view.theme.colors.textTertiary
        }
        PrefsSwitch {
            visible: line.toggles
            theme: view.theme
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            on: line.on
            enabled: line.enabled
            onPressed: line.pressed()
        }
    }
    component Heading: PrefsText {
        theme: view.theme
        font.weight: 600
        topPadding: 6
        bottomPadding: 2
    }

    PrefsText { theme: view.theme; text: "Switches"; font.pixelSize: 18; font.weight: 600 }
    PrefsText {
        theme: view.theme
        y: 26
        width: parent.width
        text: "The same settings as the toggles around the bar. The three under Bars wait for Save."
        font.pixelSize: 12
        color: view.theme.colors.textTertiary
    }

    Column {
        id: left
        y: 50
        width: (parent.width - 14) / 2
        spacing: 6

        Heading { text: "Connections" }
        Line {
            title: "Wi-Fi"
            on: wifi.available && wifi.enabled
            enabled: wifi.available
            hint: wifi.available ? "" : "No adapter found"
            onPressed: wifi.setEnabled(!wifi.enabled)
        }
        Line {
            title: "Bluetooth"
            on: view.prefs.bluetooth.radioOn
            onPressed: view.prefs.bluetooth.setRadio(!view.prefs.bluetooth.radioOn)
        }
        Line {
            title: "Do not disturb"
            hint: "Notifications stay quiet"
            on: view.prefs.alerts.doNotDisturb
            enabled: view.prefs.alerts.doNotDisturbAvailable
            onPressed: view.prefs.alerts.setDoNotDisturb(!view.prefs.alerts.doNotDisturb)
        }

        Heading { text: "Bars" }
        Line {
            title: "Pin the dock"
            hint: "Always shown, with room kept for it"
            on: (view.want.pin ?? view.pinned) === true
            enabled: view.pinned !== null
            onPressed: view.stage("pin", !(view.want.pin ?? view.pinned), view.pinned)
        }
        Line {
            readonly property var other: Array.from(Qt.application.screens)
                .find(s => view.prefs.keys[s.name] === "side") ?? null
            title: other ? Screens.label(other, Array.from(Qt.application.screens), view.prefs.names) + " screen's bar" : "Second screen's bar"
            on: (view.want.second ?? view.second) === true
            enabled: view.second !== null
            onPressed: view.stage("second", !(view.want.second ?? view.second), view.second)
        }
        Line {
            title: "Flip top and bottom"
            hint: "Swaps which edge each bar sits on"
            toggles: false

            PrefsChip {
                theme: view.theme
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                label: "Flip"
                on: view.want.flip === true
                onPressed: view.stage("flip", !view.want.flip, false)
            }
        }
    }

    Column {
        y: 50
        x: left.width + 14
        width: left.width
        spacing: 6

        Heading { text: "Colors" }
        Line {
            title: "Light mode"
            on: view.light
            onPressed: view.paint(["-Mode", view.light ? "dark" : "light"])
        }
        Line {
            title: "Auto two tone"
            hint: "Both colors are taken from the picture showing"
            on: view.auto
            onPressed: {
                view.auto = !view.auto
                FileStore.write(view.autoFile, view.auto ? "1" : "0")
                if (view.auto)
                    view.paint(["-Scheme", "match"])
            }
        }
        Line {
            title: "Windows follows the bar"
            hint: "Accent color and dark or light"
            on: view.windows === true
            enabled: view.windows !== null
            onPressed: {
                view.windows = !view.windows
                view.prefs.call(view.powershell("windows_colors.ps1", ["-Do", view.windows ? "on" : "off"]), () => view.askWindows())
            }
        }
        Line {
            title: "A look per workspace"
            hint: "Each workspace keeps its colors and wallpaper"
            on: view.realm === true
            enabled: view.realm !== null
            onPressed: {
                view.realm = !view.realm
                view.prefs.call(view.powershell("looks.ps1", ["-Do", view.realm ? "on" : "off"]), () => view.askRealm())
            }
        }
        Line {
            title: "Matching icons"
            hint: "App logos drawn in the theme's color"
            on: view.prefs.store.matched
            onPressed: view.prefs.store.setMatched(!view.prefs.store.matched)
        }

        Heading { text: "Wallpaper and colors" }
        Row {
            spacing: 6
            Repeater {
                model: [["colors", "Colors follow"], ["picture", "Picture follows"], ["apart", "Separate"]]
                PrefsChip {
                    required property var modelData
                    theme: view.theme
                    label: modelData[1]
                    on: view.link === modelData[0]
                    onPressed: {
                        view.link = modelData[0]
                        FileStore.write(view.linkFile, view.link)
                        if (view.link === "picture" && view.auto) {
                            view.auto = false
                            FileStore.write(view.autoFile, "0")
                        }
                    }
                }
            }
        }
        PrefsText {
            theme: view.theme
            width: parent.width
            text: view.link === "colors" ? "Pick a wallpaper: the colors follow it"
                : view.link === "picture" ? "Pick a theme: its wallpaper follows" : "Each changes on its own"
            font.pixelSize: 11
            color: view.theme.colors.textSecondary
        }
    }
}

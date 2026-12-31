pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Yasb
import "../WallBloom"
import "../WallSplash"
import "../Prefs/screens.js" as Screens

// The island's wallpaper page: the pictures in the wallpapers folder, and the
// color scheme, which theme.ps1 takes from whichever one is showing.
Item {
    id: page

    required property var theme
    property bool shown: false
    signal changing      // the desktop picture is about to change
    signal closeRequested

    readonly property string yasb: "{{HOME_FWD}}/.config/yasb/"
    readonly property string folder: yasb + "wallpapers"
    readonly property string choiceFile: FileStore.dataPath(page, "theme-scheme")
    property string scheme: "fire"
    property string chosen: ""

    // "colors": picking a wallpaper recolors. "picture": picking colors changes the
    // wallpaper. "apart": each is changed on its own.
    property string link: "colors"
    readonly property string linkFile: FileStore.dataPath(page, "theme-link")
    readonly property var taken: ["match", "vivid", "soft"]
    // The wallpaper each theme was made around
    readonly property var pictures: ({ fire: "ember-smoke", mono: "graphite", gruvbox: "gruvbox-ridges", kanagawa: "kanagawa-swell", catppuccin: "catppuccin-lights", crimson: "ambxst-crimson", olive: "ambxst-olive", forest: "ambxst-forest", ocean: "ambxst-ocean", violet: "ambxst-violet", rose: "ambxst-rose", slate: "ambxst-slate", onyx: "ambxst-onyx", retro: "ambxst-retro", cream: "ambxst-cream" })
    property string style: "match"

    // What a pick changes: every screen, or just one, wallpaper and bar colors alike
    property string target: "all"
    property var spot: null        // that screen's "x,y"
    // Which bar belongs to which monitor; its colors and workspace looks go by that name.
    // A screen with no bar ("none") only has a wallpaper to change.
    property var keys: ({})
    property var names: ({})
    Process {
        id: who
        command: ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", page.yasb + "prefs.ps1", "-Do", "screens"]
        format: "json"
        onFinished: if (data?.keys) { page.keys = data.keys; page.names = data.names ?? {} }
    }
    readonly property var screens: [{ key: "all", name: "All screens", spot: null }].concat(
        Array.from(Qt.application.screens).map(s => {
            const primary = s.virtualX === 0 && s.virtualY === 0
            return {
                key: primary ? "main" : keys[s.name] || "none",
                name: Screens.label(s, Array.from(Qt.application.screens), names),
                spot: s.virtualX + "," + s.virtualY
            }
        }))

    function paint(to, picture) {
        scheme = to
        FileStore.write(choiceFile, to)
        if (taken.includes(to))
            style = to
        const extra = picture ? ["-Wallpaper", picture] : []
        painter.command = ["conhost.exe", "--headless", "pwsh", "-NoProfile", "-File", page.yasb + "theme.ps1", "-Scheme", to, "-Target", target, ...extra]
        if (target !== "none") painter.start()
    }

    // The new picture splashes over the desktop, from where it was picked, then is set for real
    property var flying: []
    property var from: null      // where it was picked, in desktop coordinates
    function show_(path) {
        burst(path, target === "all", () => settle(path))
    }
    // `after` runs once the splash covers the screen. `moving`: the splash shows a still of the
    // live wallpaper, so it lingers while Frame comes back and then fades into it.
    function burst(path, everywhere, after, moving, each) {
        for (const old of flying)
            old.destroy()
        flying = []
        const screens = Array.from(Qt.application.screens).filter(s => everywhere || spot === s.virtualX + "," + s.virtualY)
        const at = from
        from = null
        for (const s of screens) {
            const here = at && at.x >= s.virtualX && at.x < s.virtualX + s.width && at.y >= s.virtualY && at.y < s.virtualY + s.height
            const one = splashes.createObject(null, {
                path: String(each?.[s.virtualX + "," + s.virtualY] || path), melts: moving === true, area: Qt.rect(s.virtualX, s.virtualY, s.width, s.height),
                origin: here ? Qt.point(at.x - s.virtualX, at.y - s.virtualY) : Qt.point(s.width / 2, s.height / 2)
            })
            one.finished.connect(() => { flying = flying.filter(w => w !== one); one.destroy() })
            if (flying.length === 0)
                one.covered.connect(after)
            flying.push(one)
        }
        if (screens.length === 0)
            after()
    }
    function settle(path) {
        if (target === "all") {
            live("hide")
            walls.setWallpaper(path)
        } else
            live("still", ["-Picture", String(path)])
    }

    // A wallpaper was clicked
    function use(path) {
        chosen = path
        changing()
        if (path === liveStill) {
            // Frame plays on every screen, so this splash covers them all
            burst(path, true, () => live("play"), true, still.data?.screens)
            if (auto)
                paint("match", path)
            else if (link === "colors")
                paint(taken.includes(scheme) ? scheme : style, path)
            return
        }
        show_(path)
        if (auto)
            return paint("match", path)
        if (link !== "colors")
            return
        // A wallpaper with a theme of its own brings that; any other is read for its colors
        const file = String(path).replace(/\\/g, "/").split("/").pop().replace(/\.\w+$/, "")
        const own = Object.keys(pictures).find(key => pictures[key] === file)
        paint(own ?? (taken.includes(scheme) ? scheme : style), path)
    }

    // A color scheme was clicked
    function pick(to) {
        if (auto)
            setAuto(false)
        const name = pictures[to]
        const found = link === "picture" && name
            ? walls.images.find(image => String(image.path).replace(/\\/g, "/").split("/").pop().replace(/\.\w+$/, "") === name) : null
        if (found) {
            chosen = found.path
            changing()
            show_(found.path)
        }
        paint(to, chosen)
    }

    // Choosing how they're linked applies it straight away, so it can be seen to work
    function join(to) {
        link = to
        FileStore.write(linkFile, to)
        if (to === "picture") {
            if (auto)
                setAuto(false)
            pick(scheme)
        }
        else if (to === "colors" && chosen !== "")
            use(chosen)
    }

    // Dark or light, for whichever colors are in use
    readonly property bool light: theme.colors.background.hslLightness > 0.5
    function setMode(mode) {
        painter.command = ["conhost.exe", "--headless", "pwsh", "-NoProfile", "-File", page.yasb + "theme.ps1", "-Mode", mode, "-Target", target]
        if (target !== "none") painter.start()
    }

    // The main color from a spectrum: the second is taken a step along from it
    function main(hue) {
        first = Qt.hsva(hue, 0.95, 1, 1)
        second = Qt.hsva((hue + 0.09) % 1, 0.85, 1, 1)
        edit(0)
        applyOwn()
    }
    readonly property real solid: theme.bar.background.a
    function setSolid(share) {
        painter.command = ["conhost.exe", "--headless", "pwsh", "-NoProfile", "-File", page.yasb + "theme.ps1",
            "-Opacity", String(Math.round(share * 100)), "-Target", target]
        if (target !== "none") painter.start()
    }

    // While a slider is held the bar is recolored directly, so it follows the pointer.
    // Letting go has theme.ps1 work out the exact colors and save them.
    function copy(c) { return Qt.rgba(c.r, c.g, c.b, c.a) }
    function between(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1) }
    function strength(c, factor) {
        const top = Math.max(c.r, c.g, c.b)
        const part = v => Math.max(0, Math.min(1, top - (top - v) * factor))
        return Qt.rgba(part(c.r), part(c.g), part(c.b), 1)
    }
    function accentIs(a) {
        const c = page.theme.colors
        c.accent = a
        c.hover = Qt.alpha(a, 0.22)
        c.pressed = Qt.alpha(a, 0.14)
        c.selected = Qt.alpha(a, 0.26)
        c.textOnAccent = 0.2126 * a.r + 0.7152 * a.g + 0.0722 * a.b > 0.3 ? "#0E0E10" : "#FFFFFF"
    }
    function previewHue(hue) {
        const factor = level("Saturation") / 50
        accentIs(strength(Qt.hsva(hue, 0.95, 1, 1), factor))
        page.theme.colors.warning = strength(Qt.hsva((hue + 0.09) % 1, 0.85, 1, 1), factor)
    }
    function previewSolid(share) {
        const fill = Qt.alpha(page.theme.colors.background, share)
        page.theme.bar.background = fill
        page.theme.popup.background = fill
    }
    // The colors as they were when a contrast or saturation slider was picked up
    property var held: null
    function hold(name) {
        const c = page.theme.colors, kept = { level: level(name) }
        for (const k of ["accent", "warning", "text", "textSecondary", "textTertiary", "card", "control", "controlHover", "border"])
            kept[k] = copy(c[k])
        held = kept
    }
    function previewLevel(name, at) {
        if (!held)
            return
        const c = page.theme.colors
        if (name === "Saturation") {
            if (held.level === 0)
                return
            accentIs(strength(held.accent, at / held.level))
            c.warning = strength(held.warning, at / held.level)
            return
        }
        const step = (at - held.level) / 50
        const ink = light ? Qt.rgba(0, 0, 0, 1) : Qt.rgba(1, 1, 1, 1)
        const move = (k, more, less) => step >= 0 ? between(held[k], ink, step * more) : between(held[k], c.background, -step * less)
        c.text = move("text", 1, 0.25)
        c.textSecondary = move("textSecondary", 0.8, 0.3)
        c.textTertiary = move("textTertiary", 0.7, 0.35)
        for (const k of ["card", "control", "controlHover"])
            c[k] = move(k, 0.16, 0.8)
        const edge = move("border", 0.16, 0.8)
        c.border = edge; c.cardBorder = edge; c.divider = edge; c.controlBorder = edge
        page.theme.bar.border = edge
        page.theme.popup.border = edge
    }

    // Contrast and saturation, as last saved for the chosen screen
    Process {
        id: levels
        command: ["powershell.exe", "-NoProfile", "-Command", "Get-Content (Join-Path $env:LOCALAPPDATA 'YASB\\" + (page.target.startsWith("side") ? "theme-" + page.target + ".json" : "theme.json") + "') -Raw"]
        format: "json"
        interval: 30000
        active: page.shown
        onFinished: page.asked = ({})
    }
    property var asked: ({})    // just set, until the file is read again
    function level(name) { return asked[name] ?? levels.data?.[name.toLowerCase()] ?? 50 }
    function setLevels(changes) {
        asked = Object.assign({}, asked, changes)
        painter.command = ["conhost.exe", "--headless", "pwsh", "-NoProfile", "-File", page.yasb + "theme.ps1", "-Target", target,
            ...Object.keys(changes).reduce((all, n) => all.concat("-" + n, String(changes[n])), [])]
        if (target !== "none") painter.start()
    }

    // The hue the saturation track is drawn in; kept while the color is turned all the way to grey
    property real trackHue: 0.06
    readonly property real liveHue: theme.colors.accent.hsvHue
    onLiveHueChanged: if (liveHue >= 0) trackHue = liveHue

    // A look for each workspace
    Process {
        id: realm
        command: ["pwsh", "-NoProfile", "-WindowStyle", "Hidden", "-File", page.yasb + "looks.ps1", "-Do", "info"]
        format: "json"
        interval: 4000
        active: page.shown
    }
    Process { id: realmSet; timeout: 30000; onFinished: realm.run() }
    function looks(action) {
        realmSet.command = ["pwsh", "-NoProfile", "-File", page.yasb + "looks.ps1", "-Do", action, "-Screen", target]
        if (target !== "none") realmSet.run()
    }
    readonly property bool realmOn: realm.data?.on ?? false
    readonly property var realmHere: realm.data?.[target === "all" ? "main" : target] ?? ({})

    // Two colors of your own
    property string tab: "themes"
    property color first: "#FF5C05"
    property color second: "#38B6FF"
    property int editing: 0
    property real hue: 0
    property real sat: 1
    property real val: 1

    function hex(c) { return "#" + [c.r, c.g, c.b].map(v => Math.round(v * 255).toString(16).padStart(2, "0")).join("").toUpperCase() }
    function edit(which) {
        editing = which
        const c = which === 0 ? first : second
        if (c.hsvHue >= 0)
            hue = c.hsvHue
        sat = c.hsvSaturation
        val = c.hsvValue
    }
    function mix() {
        const c = Qt.hsva(hue, sat, val, 1)
        if (editing === 0)
            first = c
        else
            second = c
    }
    // The eyedropper covers the screen, so the island folds away for it
    function dropper() {
        eyedropper.command = ["conhost.exe", "--headless", "powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden",
            "-File", page.yasb + "pick_color.ps1", "-Well", editing === 0 ? "main" : "second"]
        eyedropper.start()
        closeRequested()
    }
    function applyOwn() {
        if (auto)
            setAuto(false)
        scheme = "custom"
        FileStore.write(choiceFile, "custom")
        painter.command = ["conhost.exe", "--headless", "pwsh", "-NoProfile", "-File", page.yasb + "theme.ps1", "-Scheme", "custom", "-Target", target, "-Accent", hex(first), "-Second", hex(second)]
        if (target !== "none") painter.start()
    }

    // Auto: both colors are taken from whatever picture is showing
    property bool auto: false
    readonly property string autoFile: FileStore.dataPath(page, "theme-auto")
    function setAuto(on) {
        auto = on
        FileStore.write(autoFile, on ? "1" : "0")
        if (on)
            paint("match", chosen)
    }
    readonly property color liveMain: theme.colors.accent
    readonly property color liveSecond: theme.colors.warning
    onLiveMainChanged: if (auto) { first = liveMain; edit(editing) }
    onLiveSecondChanged: if (auto) { second = liveSecond; edit(editing) }

    // Your own themes: a name and two colors
    property var mine: []
    readonly property string mineFile: FileStore.dataPath(page, "my-themes.json")
    function keep(name) {
        const label = name.trim()
        if (label === "")
            return false
        mine = mine.filter(t => t.name !== label).concat([{ name: label, a: hex(first), b: hex(second) }])
        FileStore.write(mineFile, JSON.stringify(mine))
        return true
    }
    function forget(name) {
        mine = mine.filter(t => t.name !== name)
        FileStore.write(mineFile, JSON.stringify(mine))
    }
    function wear(a, b) {
        first = a
        second = b
        edit(editing)
        applyOwn()
    }

    Component.onCompleted: {
        if (FileStore.exists(autoFile))
            auto = FileStore.read(autoFile) === "1"
        if (FileStore.exists(mineFile)) {
            try { mine = JSON.parse(FileStore.read(mineFile)) } catch (e) { mine = [] }
        }
        if (FileStore.exists(choiceFile))
            scheme = FileStore.read(choiceFile)
        if (FileStore.exists(linkFile))
            link = FileStore.read(linkFile)
        // Start the picker from the colors in use
        first = page.theme.colors.accent
        second = page.theme.colors.warning
        edit(0)
    }
    // The picker zooms up into place each time it opens
    transformOrigin: Item.Top
    ParallelAnimation {
        id: arrive
        NumberAnimation { target: page; property: "scale"; from: 0.82; to: 1; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
        NumberAnimation { target: page; property: "opacity"; from: 0; to: 1; duration: 220; easing.type: Easing.OutCubic }
    }

    onShownChanged: if (shown) {
        arrive.restart()
        who.run()
        walls.refresh()
        // The eyedropper, theme.ps1 and the Settings page write these from outside
        if (FileStore.exists(choiceFile))
            scheme = FileStore.read(choiceFile)
        if (FileStore.exists(autoFile))
            auto = FileStore.read(autoFile) === "1"
        if (FileStore.exists(linkFile))
            link = FileStore.read(linkFile)
        first = theme.colors.accent
        second = theme.colors.warning
        edit(editing)
    }

    WallpaperLibrary {
        id: walls
        folders: [page.folder]
        // the splash is the transition
        transition: ""
        transitionDuration: 0
    }
    Process {
        id: still
        command: ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden",
            "-File", page.yasb + "live_wallpaper.ps1", "-Do", "info", ...(page.spot ? ["-Screen", page.spot] : [])]
        format: "json"
        interval: page.auto ? 20000 : 60000
        active: page.shown || page.auto
    }
    readonly property string liveStill: still.data?.preview ?? ""
    // Auto also follows a live wallpaper changed from inside Frame
    onLiveStillChanged: if (auto && liveStill !== "" && still.data?.playing) paint("match", liveStill)
    // The live wallpaper's still, then the pictures in the folder
    function everything() {
        const list = walls.images?.length ? Array.from(walls.images) : []
        return liveStill === "" ? list : [{ path: liveStill, live: true }].concat(list)
    }
    Process { id: painter }
    // Windows wearing the bar's accent and dark or light mode
    Process {
        id: windows
        command: ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden",
            "-File", page.yasb + "windows_colors.ps1", "-Do", "info"]
        format: "json"
        interval: 60000
        active: page.shown
    }
    Process {
        id: windowsSet
        onFinished: windows.run()
    }
    property var windowsAsked: null    // what was just clicked, until the script answers
    readonly property bool windowsFollows: windowsAsked ?? (windows.data?.on ?? false)
    function followWindows(on) {
        windowsAsked = on
        windowsSet.command = ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass",
            "-File", page.yasb + "windows_colors.ps1", "-Do", on ? "on" : "off"]
        windowsSet.run()
    }
    Process { id: eyedropper }
    Process { id: livePaper }
    function live(action, more) {
        livePaper.command = ["conhost.exe", "--headless", "powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden",
            "-File", page.yasb + "live_wallpaper.ps1", "-Do", action, ...(spot ? ["-Screen", spot] : []), ...(more ?? [])]
        livePaper.start()
    }

    // The full-screen fan; the island folds away behind it
    WallBloom {
        id: fan
        theme: page.theme
        onPicked: path => { page.from = Qt.point(fan.x + fan.hubX, fan.y + fan.hubY); page.use(path) }
        onStudio: { page.live("open"); page.closeRequested() }
    }
    function fanOut() {
        const screen = page.Screen
        const spot = [screen.virtualX, screen.virtualY, screen.width, screen.height]
        const list = everything()
        const current = chosen
        closeRequested()
        fan.open(list, current, ...spot)
    }
    Component { id: splashes; WallSplash {} }
    Process { id: explorer; command: ["explorer.exe", page.folder.replace(/\//g, "\\")] }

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
        signal pressed
        height: 34
        radius: 17
        color: hit.containsMouse ? page.theme.colors.hover : page.theme.colors.control
        Words { anchors.centerIn: parent; text: pill.text; elide: Text.ElideNone }
        MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pill.pressed() }
    }

    // One theme to pick: its two colors and its name
    component Swatch: Rectangle {
        id: swatch

        required property var modelData
        readonly property bool mine: modelData.mine === true
        readonly property bool on: mine ? page.scheme === "custom" && page.hex(page.theme.colors.accent) === modelData.a
            : page.scheme === modelData.key

        width: 88
        height: 40
        radius: 12
        color: on ? page.theme.colors.selected : over.containsMouse ? page.theme.colors.hover : page.theme.colors.control
        border.width: on ? 2 : 0
        border.color: page.theme.colors.accent

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 7
            spacing: 3
            Repeater {
                // Themes read from the wallpaper show the colors in use
                model: [swatch.modelData.a || page.theme.colors.accent, swatch.modelData.b || page.theme.colors.warning]
                Rectangle { required property var modelData; width: 9; height: 9; radius: 5; color: modelData }
            }
        }
        Words { anchors.horizontalCenter: parent.horizontalCenter; y: 20; text: swatch.modelData.name; font.pixelSize: 11; elide: Text.ElideNone }
        MouseArea {
            id: over
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => {
                if (!swatch.mine)
                    page.pick(swatch.modelData.key)
                else if (mouse.button === Qt.RightButton)
                    page.forget(swatch.modelData.name)
                else
                    page.wear(swatch.modelData.a, swatch.modelData.b)
            }
        }
    }

    Card {
        id: gallery
        width: parent.width - 312
        height: parent.height

        Words {
            anchors.centerIn: parent
            visible: walls.images.length === 0
            text: walls.scanning ? "Looking for wallpapers" : "Add pictures to the wallpapers folder"
            color: page.theme.colors.textTertiary
        }

        GridView {
            anchors.fill: parent
            anchors.margins: 10
            clip: true
            cellWidth: width / 3
            cellHeight: cellWidth * 0.52
            boundsBehavior: Flickable.StopAtBounds
            model: page.shown ? page.everything() : []

            delegate: Item {
                id: tile
                required property var modelData
                width: GridView.view.cellWidth
                height: GridView.view.cellHeight

                WallpaperThumbnail {
                    id: thumb
                    path: tile.modelData.live ? "" : tile.modelData.path
                    size: Qt.size(504, 260)
                }
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 5
                    radius: 14
                    color: page.theme.colors.control
                    border.width: hit.containsMouse || page.chosen === tile.modelData.path ? 3 : 0
                    border.color: page.theme.colors.accent
                    scale: hit.containsMouse ? 1.03 : 1
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    // A bounce on the picture that was just chosen
                    transform: Scale { id: spring; property real by: 1; origin.x: (tile.width - 10) / 2; origin.y: (tile.height - 10) / 2; xScale: by; yScale: by }
                    SequentialAnimation {
                        id: bounce
                        NumberAnimation { target: spring; property: "by"; to: 0.86; duration: 90; easing.type: Easing.OutQuad }
                        NumberAnimation { target: spring; property: "by"; to: 1; duration: 620; easing.type: Easing.OutElastic; easing.amplitude: 1.3; easing.period: 0.42 }
                    }
                    Rectangle {
                        visible: tile.modelData.live === true
                        z: 1
                        x: 10
                        y: 10
                        width: badge.implicitWidth + 16
                        height: 22
                        radius: 11
                        color: page.theme.colors.accent
                        Words { id: badge; anchors.centerIn: parent; text: "\u25cf LIVE"; color: page.theme.colors.textOnAccent; font.pixelSize: 11; font.weight: 700 }
                    }
                    Image {
                        anchors.fill: parent
                        anchors.margins: 3
                        source: tile.modelData.live ? "file:///" + tile.modelData.path : thumb.source
                        fillMode: Image.PreserveAspectCrop
                        clip: true
                    }
                }
                MouseArea {
                    id: hit
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: m => { bounce.restart(); page.from = mapToGlobal(m.x, m.y); page.use(tile.modelData.path) }
                }
            }
        }
    }

    Card {
        x: gallery.width + 12
        width: 300
        height: parent.height

        Column {
            id: head
            x: 14
            y: 14
            width: parent.width - 28
            spacing: 6

            Flow {
                width: 272
                spacing: 4
                Repeater {
                    model: page.screens
                    Rectangle {
                        id: where
                        required property var modelData
                        readonly property bool on: modelData.key === "all" ? page.target === "all" : page.target !== "all" && page.spot === modelData.spot
                        width: page.screens.length > 3 ? 134 : (272 - 4 * (page.screens.length - 1)) / page.screens.length
                        height: 28
                        radius: 14
                        color: on ? page.theme.colors.accent : page.theme.colors.control
                        Words { anchors.centerIn: parent; text: where.modelData.name; font.pixelSize: 11; elide: Text.ElideNone; color: where.on ? page.theme.colors.textOnAccent : page.theme.colors.text }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { page.spot = where.modelData.spot; page.target = where.modelData.key; still.run() }
                        }
                    }
                }
            }
            Words {
                visible: page.target === "none"
                width: 272
                wrapMode: Text.WordWrap
                text: "This screen has no bar yet: only its wallpaper changes. Add one under Settings, Bars."
                font.pixelSize: 11
                color: page.theme.colors.textSecondary
            }
            Words { text: "Link"; font.pixelSize: 14; font.weight: 600 }
            Row {
                spacing: 4
                Repeater {
                    model: [["colors", "Colors follow"], ["picture", "Picture follows"], ["apart", "Separate"]]
                    Rectangle {
                        id: joint
                        required property var modelData
                        readonly property bool on: page.link === modelData[0]
                        width: 88
                        height: 30
                        radius: 15
                        color: on ? page.theme.colors.accent : page.theme.colors.control
                        Words {
                            anchors.centerIn: parent
                            text: joint.modelData[1]
                            font.pixelSize: 11
                            elide: Text.ElideNone
                            color: joint.on ? page.theme.colors.textOnAccent : page.theme.colors.text
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.join(joint.modelData[0]) }
                    }
                }
            }
            Words {
                width: parent.width
                text: page.link === "colors" ? "Pick a wallpaper: the colors follow it"
                    : page.link !== "picture" ? "Each changes on its own"
                    : page.pictures[page.scheme] ? "Pick a theme: its wallpaper follows" : "This theme has no wallpaper of its own"
                font.pixelSize: 11
                color: page.theme.colors.textSecondary
            }

            Row {
                spacing: 4
                Repeater {
                    model: [["themes", "Themes"], ["own", "Two tone"]]
                    Rectangle {
                        id: leaf
                        required property var modelData
                        readonly property bool on: page.tab === modelData[0]
                        width: 134
                        height: 30
                        radius: 10
                        color: on ? page.theme.colors.selected : page.theme.colors.control
                        border.width: on ? 2 : 0
                        border.color: page.theme.colors.accent
                        Words { anchors.centerIn: parent; text: leaf.modelData[1]; font.pixelSize: 12; elide: Text.ElideNone }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.tab = leaf.modelData[0] }
                    }
                }
            }

            Row {
                spacing: 4
                Repeater {
                    model: [["dark", "Dark"], ["light", "Light"]]
                    Rectangle {
                        id: shade
                        required property var modelData
                        readonly property bool on: page.light === (modelData[0] === "light")
                        width: 134
                        height: 28
                        radius: 14
                        color: on ? page.theme.colors.accent : page.theme.colors.control
                        Words { anchors.centerIn: parent; text: shade.modelData[1]; font.pixelSize: 12; elide: Text.ElideNone; color: shade.on ? page.theme.colors.textOnAccent : page.theme.colors.text }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.setMode(shade.modelData[0]) }
                    }
                }
            }

            Flickable {
            id: sheet
            width: parent.width
            height: head.parent.height - head.y - y - buttons.height - 24
            contentHeight: sheetColumn.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { width: 4; policy: sheet.contentHeight > sheet.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }

            Column {
            id: sheetColumn
            width: parent.width
            spacing: 6

            Words { text: "Main color"; font.pixelSize: 12; color: page.theme.colors.textSecondary }
            Rectangle {
                width: 272
                height: 18
                radius: 9
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.000; color: "#FF0000" }
                    GradientStop { position: 0.167; color: "#FFFF00" }
                    GradientStop { position: 0.333; color: "#00FF00" }
                    GradientStop { position: 0.500; color: "#00FFFF" }
                    GradientStop { position: 0.667; color: "#0000FF" }
                    GradientStop { position: 0.833; color: "#FF00FF" }
                    GradientStop { position: 1.000; color: "#FF0000" }
                }
                Rectangle {
                    x: (spectrum.pressed ? spectrum.at : Math.max(0, page.theme.colors.accent.hsvHue)) * (parent.width - width)
                    width: 18
                    height: 18
                    radius: 9
                    color: page.theme.colors.accent
                    border.width: 3
                    border.color: "#FFFFFF"
                }
                MouseArea {
                    id: spectrum
                    property real at: 0
                    anchors.fill: parent
                    preventStealing: true
                    cursorShape: Qt.PointingHandCursor
                    function set(m) { at = Math.max(0, Math.min(0.999, m.x / width)); page.previewHue(at) }
                    onPressed: m => set(m)
                    onPositionChanged: m => set(m)
                    onReleased: page.main(at)
                }
            }
            Words { text: "Opacity  " + Math.round((dim.pressed ? dim.at : page.solid) * 100) + "%"; font.pixelSize: 12; color: page.theme.colors.textSecondary }
            Rectangle {
                width: 272
                height: 18
                radius: 9
                color: "#2A2A2E"
                Canvas {
                    anchors.fill: parent
                    property color tint: page.theme.colors.accent
                    onTintChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d")
                        c.reset()
                        c.beginPath(); c.roundedRect(0, 0, width, height, height / 2, height / 2); c.clip()
                        c.fillStyle = "#8A8A90"
                        for (let x = 0; x < width; x += 6)
                            for (let y = 0; y < height; y += 6)
                                if ((x + y) % 12 === 0) c.fillRect(x, y, 6, 6)
                        const g = c.createLinearGradient(0, 0, width, 0)
                        g.addColorStop(0, Qt.rgba(tint.r, tint.g, tint.b, 0.15))
                        g.addColorStop(1, Qt.rgba(tint.r, tint.g, tint.b, 1))
                        c.fillStyle = g
                        c.fillRect(0, 0, width, height)
                    }
                }
                Rectangle {
                    x: ((dim.pressed ? dim.at : page.solid) - 0.3) / 0.7 * (parent.width - width)
                    width: 18
                    height: 18
                    radius: 9
                    color: "transparent"
                    border.width: 3
                    border.color: "#FFFFFF"
                }
                MouseArea {
                    id: dim
                    property real at: 0.8
                    anchors.fill: parent
                    preventStealing: true
                    cursorShape: Qt.PointingHandCursor
                    function set(m) { at = 0.3 + 0.7 * Math.max(0, Math.min(1, m.x / width)); page.previewSolid(at) }
                    onPressed: m => set(m)
                    onPositionChanged: m => set(m)
                    onReleased: page.setSolid(at)
                }
            }
            Repeater {
                model: ["Contrast", "Saturation"]
                Column {
                    id: knob
                    required property string modelData
                    spacing: 6
                    Words { text: knob.modelData + "  " + (slide.pressed ? slide.at : page.level(knob.modelData)); font.pixelSize: 12; color: page.theme.colors.textSecondary }
                    Rectangle {
                        id: track
                        width: 272
                        height: 18
                        radius: 9
                        readonly property bool colors: knob.modelData === "Saturation"
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: track.colors ? Qt.hsva(0, 0, 0.75, 1) : "#2E2E33" }
                            GradientStop { position: 0.5; color: track.colors ? Qt.hsva(page.trackHue, 0.6, 0.9, 1) : "#77777E" }
                            GradientStop { position: 1; color: track.colors ? Qt.hsva(page.trackHue, 1, 1, 1) : "#FFFFFF" }
                        }
                        // Contrast: the same letters, faint at one end and crisp at the other
                        Text { visible: !track.colors; x: 14; anchors.verticalCenter: parent.verticalCenter; text: "Aa"; font.pixelSize: 12; font.weight: 700; color: "#55555C" }
                        Text { visible: !track.colors; anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; text: "Aa"; font.pixelSize: 12; font.weight: 700; color: "#000000" }
                        Rectangle {
                            x: (slide.pressed ? slide.at : page.level(knob.modelData)) / 100 * (parent.width - width)
                            width: 18
                            height: 18
                            radius: 9
                            color: "transparent"
                            border.width: 3
                            border.color: "#FFFFFF"
                            Rectangle { anchors.fill: parent; anchors.margins: -1; radius: 10; color: "transparent"; border.color: "#66000000" }
                        }
                        MouseArea {
                            id: slide
                            property int at: 50
                            anchors.fill: parent
                            preventStealing: true
                            cursorShape: Qt.PointingHandCursor
                            function set(m) { at = Math.round(100 * Math.max(0, Math.min(1, m.x / width))); page.previewLevel(knob.modelData, at) }
                            onPressed: m => { page.hold(knob.modelData); set(m) }
                            onPositionChanged: m => set(m)
                            onReleased: page.setLevels({ [knob.modelData]: at })
                        }
                    }
                }
            }
            Pill {
                width: 272
                visible: page.level("Contrast") !== 50 || page.level("Saturation") !== 50
                text: "Reset contrast and saturation"
                onPressed: page.setLevels({ Contrast: 50, Saturation: 50 })
            }
            // Side by side when a third screen has pushed the screen chips onto a second row
            Flow {
                readonly property bool crowded: page.screens.length > 3
                width: 272
                spacing: 4
                Pill {
                    width: parent.crowded ? 134 : 272
                    text: (parent.crowded ? "Windows: " : "Windows follows: ") + (page.windowsFollows ? "on" : "off")
                    onPressed: page.followWindows(!page.windowsFollows)
                }
                Pill {
                    width: parent.crowded ? 134 : 272
                    text: (parent.crowded ? "Looks: " : "Workspace looks: ") + (page.realmOn ? "on" : "off")
                    onPressed: page.looks(page.realmOn ? "off" : "on")
                }
            }
            Row {
                visible: page.realmOn
                spacing: 8
                Pill {
                    width: 176
                    text: page.target === "all" ? "Keep for these workspaces" : "Keep for workspace " + (page.realmHere.at ?? "")
                    onPressed: page.looks("keep")
                }
                Pill {
                    width: 88
                    text: "Forget"
                    onPressed: page.looks("forget")
                }
            }
            Words {
                visible: page.realmOn
                font.pixelSize: 11
                color: page.theme.colors.textSecondary
                text: "Workspace " + (page.realmHere.at ?? "?") + (page.realmHere.saved ? " has its own look" : " shows the everyday look")
            }

            Column {
            visible: page.tab === "themes"
            width: parent.width
            spacing: 6
            Words { visible: page.mine.length > 0; text: "Yours  \u00b7  right-click removes"; font.pixelSize: 14; font.weight: 600 }
            Grid {
                visible: page.mine.length > 0
                columns: 3
                spacing: 4
                Repeater {
                    model: page.mine.map(t => ({ key: "", name: t.name, a: t.a, b: t.b, mine: true }))
                    Swatch {}
                }
            }
            Words { text: "Made for Ambxst wallpapers"; font.pixelSize: 14; font.weight: 600 }
            Grid {
                columns: 3
                spacing: 4
                Repeater {
                    model: [
                    { key: "crimson", name: "Crimson", a: "#FF5436", b: "#FF9A5C" },
                    { key: "olive", name: "Olive", a: "#D6E63A", b: "#9BB81E" },
                    { key: "forest", name: "Forest", a: "#5BE03C", b: "#A8F28A" },
                    { key: "ocean", name: "Ocean", a: "#2E9BFF", b: "#4FD8E8" },
                    { key: "violet", name: "Violet", a: "#A66BFF", b: "#E08BFF" },
                    { key: "rose", name: "Rose", a: "#FF3D6E", b: "#FF8FA8" },
                    { key: "slate", name: "Slate", a: "#C9CAD1", b: "#8E9099" },
                    { key: "onyx", name: "Onyx", a: "#EDEDED", b: "#7A7A7A" },
                    { key: "retro", name: "Retro", a: "#D79921", b: "#689D6A" },
                    { key: "cream", name: "Cream", a: "#EBDBB2", b: "#FB4934" }
                    ]
                    Swatch {}
                }
            }
            Words { text: "Colors"; font.pixelSize: 14; font.weight: 600 }
            Grid {
                columns: 3
                spacing: 4
                Repeater {
                    model: [
                    { key: "fire", name: "Fire", a: "#FF5C05", b: "#FFBD0D" },
                    { key: "match", name: "Match", a: "", b: "" },
                    { key: "vivid", name: "Vivid", a: "", b: "" },
                    { key: "soft", name: "Soft", a: "", b: "" },
                    { key: "mono", name: "Mono", a: "#E4E4EA", b: "#A6A6B0" },
                    { key: "gruvbox", name: "Gruvbox", a: "#FE8019", b: "#FABD2F" },
                    { key: "kanagawa", name: "Kanagawa", a: "#7E9CD8", b: "#E6C384" },
                    { key: "catppuccin", name: "Catppuccin", a: "#CBA6F7", b: "#F5C2E7" }
                    ]
                    Swatch {}
                }
            }
            }

            // ---- Two colors of your own ----
            Column {
                visible: page.tab === "own"
                width: parent.width
                spacing: 10

                Pill {
                    width: parent.width
                    text: page.auto ? "\u25cf  Auto from the picture: on" : "Auto from the picture: off"
                    color: page.auto ? page.theme.colors.selected : page.theme.colors.control
                    border.width: page.auto ? 2 : 0
                    border.color: page.theme.colors.accent
                    onPressed: page.setAuto(!page.auto)
                }

                Row {
                    spacing: 8
                    Repeater {
                        model: ["Main", "Second"]
                        Rectangle {
                            id: well
                            required property string modelData
                            required property int index
                            readonly property color value: index === 0 ? page.first : page.second
                            width: 132
                            height: 52
                            radius: 12
                            color: page.theme.colors.control
                            border.width: page.editing === index ? 2 : 0
                            border.color: page.theme.colors.accent
                            Rectangle { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; radius: 16; color: well.value }
                            Words { x: 52; y: 9; text: well.modelData; font.pixelSize: 11; color: page.theme.colors.textSecondary }
                            Words { x: 52; y: 26; text: page.hex(well.value); font.pixelSize: 12; elide: Text.ElideNone }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.edit(well.index) }
                        }
                    }
                }

                // Across: how strong. Down: how bright.
                Item {
                    width: parent.width
                    height: 170
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: "#FFFFFF" }
                            GradientStop { position: 1; color: Qt.hsva(page.hue, 1, 1, 1) }
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#00000000" }
                            GradientStop { position: 1; color: "#FF000000" }
                        }
                    }
                    Rectangle { x: page.sat * parent.width - 8; y: (1 - page.val) * parent.height - 8; width: 16; height: 16; radius: 8; color: "transparent"; border.width: 2; border.color: "#FFFFFF" }
                    MouseArea {
                        anchors.fill: parent
                        preventStealing: true
                        cursorShape: Qt.CrossCursor
                        function set(m) {
                            page.sat = Math.max(0, Math.min(1, m.x / width))
                            page.val = Math.max(0, Math.min(1, 1 - m.y / height))
                            page.mix()
                        }
                        onPressed: m => set(m)
                        onPositionChanged: m => set(m)
                        onReleased: page.applyOwn()
                    }
                }

                Item {
                    width: parent.width
                    height: 20
                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.000; color: "#FF0000" }
                            GradientStop { position: 0.167; color: "#FFFF00" }
                            GradientStop { position: 0.333; color: "#00FF00" }
                            GradientStop { position: 0.500; color: "#00FFFF" }
                            GradientStop { position: 0.667; color: "#0000FF" }
                            GradientStop { position: 0.833; color: "#FF00FF" }
                            GradientStop { position: 1.000; color: "#FF0000" }
                        }
                    }
                    Rectangle { x: page.hue * (parent.width - 20); width: 20; height: 20; radius: 10; color: Qt.hsva(page.hue, 1, 1, 1); border.width: 3; border.color: "#FFFFFF" }
                    MouseArea {
                        anchors.fill: parent
                        preventStealing: true
                        cursorShape: Qt.PointingHandCursor
                        function set(m) {
                            page.hue = Math.max(0, Math.min(0.999, m.x / width))
                            page.mix()
                        }
                        onPressed: m => set(m)
                        onPositionChanged: m => set(m)
                        onReleased: page.applyOwn()
                    }
                }

                Pill {
                    width: parent.width
                    text: "\u2316  Pick " + (page.editing === 0 ? "main" : "second") + " color from screen"
                    onPressed: page.dropper()
                }

                Row {
                    width: parent.width
                    spacing: 8
                    Rectangle {
                        width: parent.width - 80
                        height: 34
                        radius: 17
                        color: page.theme.colors.control
                        border.width: naming.activeFocus ? 1 : 0
                        border.color: page.theme.colors.accent
                        TextInput {
                            id: naming
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            verticalAlignment: TextInput.AlignVCenter
                            maximumLength: 14
                            clip: true
                            color: page.theme.colors.text
                            selectionColor: page.theme.colors.accent
                            font.family: page.theme.popup.font.family
                            font.pixelSize: 12
                            onAccepted: if (page.keep(text)) clear()
                            Words { visible: naming.text === ""; anchors.verticalCenter: parent.verticalCenter; text: "Name these colors"; font.pixelSize: 12; color: page.theme.colors.textTertiary }
                        }
                    }
                    Pill { width: 72; text: "Save"; onPressed: if (page.keep(naming.text)) naming.clear() }
                }

                Words { text: "Drag in the square or the strip; it applies when you let go."; width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone; font.pixelSize: 11; color: page.theme.colors.textSecondary }
            }
            }
            }
        }

        Column {
            id: buttons
            x: 14
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            width: parent.width - 28
            spacing: 8
            Row {
                width: parent.width
                spacing: 8
                Pill {
                    width: (parent.width - 16) / 3
                    text: "Fan view"
                    onPressed: page.fanOut()
                }
                Pill {
                    width: (parent.width - 16) / 3
                    text: "Surprise"
                    onPressed: if (walls.images.length) page.use(walls.images[Math.floor(Math.random() * walls.images.length)].path)
                }
                Pill {
                    width: (parent.width - 16) / 3
                    text: "Folder"
                    onPressed: explorer.start()
                }
            }
            Row {
                width: parent.width
                spacing: 8
                Pill {
                    width: (parent.width - 16) / 3
                    text: "Open Frame"
                    onPressed: { page.live("open"); page.closeRequested() }
                }
                Pill {
                    width: (parent.width - 16) / 3
                    text: "Pause"
                    onPressed: page.live("pause")
                }
                Pill {
                    width: (parent.width - 16) / 3
                    text: "Next"
                    onPressed: page.live("next")
                }
            }
        }
    }
}

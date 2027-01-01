pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import Yasb
import Yasb.Bar
import Yasb.Common
import "../Shortcuts"

// The logo menu: ink that pours out of the bar's corner, sags like liquid and settles.
Item {
    id: root

    required property BarBase bar
    readonly property var theme: bar.theme
    readonly property bool low: bar.edge === "bottom"

    implicitWidth: 24
    implicitHeight: 20

    function run(command) {
        launcher.command = command
        launcher.start()
    }

    function island() {
        for (const slot of bar.slots)
            for (const child of slot.content.children)
                if (child.modelData?.name === "Island")
                    return child.item
        return null
    }

    function reloadShortcuts() { store.load() }

    // What the menu lists; change it from "Customize menu"
    ShortcutStore { id: store }

    Process { id: launcher }

    readonly property var own: store.items("menu")
    readonly property var rows: own.concat([
        { name: "Settings", glyph: "\ue713", page: "settings" },
        { name: "Customize menu", glyph: "\ue70f", page: "icons" }
    ])
    // A line sits between your entries and the two that belong to the bar
    readonly property int gap: 15
    function rowY(index) { return index * 40 + (index >= own.length ? gap : 0) }

    // The drop under the pointer: its two ends travel at different speeds, so it stretches
    property int at: -1
    property bool down: true
    property bool glide: false
    property real blobTop: 0
    property real blobBottom: 0
    Behavior on blobTop { enabled: root.glide; NumberAnimation { duration: root.down ? 290 : 130; easing.type: Easing.OutCubic } }
    Behavior on blobBottom { enabled: root.glide; NumberAnimation { duration: root.down ? 130 : 290; easing.type: Easing.OutCubic } }
    function hover(index) {
        down = index > at
        glide = at >= 0
        at = index
        blobTop = rowY(index) + 2
        blobBottom = rowY(index) + 38
    }

    property real shutAt: 0
    property real logoX: 24

    function toggle() {
        if (panel.visible && panel.target === 1) {
            close()
            return
        }
        // The click that took focus from the menu must not open it again
        if (Date.now() - shutAt < 350)
            return
        store.load()
        at = -1
        logoX = Math.round(mapToGlobal(width / 2, 0).x - root.Screen.virtualX)
        panel.x = root.Screen.virtualX
        panel.y = low ? Window.window.y + Window.window.height - panel.height : Window.window.y
        panel.target = 1
        panel.show()
        panel.requestActivate()
        pour.restart()
    }

    function close() {
        if (panel.target === 1)
            shutAt = Date.now()
        panel.target = 0
    }

    function choose(index) {
        const row = rows[index]
        if (!row)
            return
        // Gone at once, so it does not take the focus back from what it opens
        shutAt = Date.now()
        panel.target = 0
        panel.hide()
        Qt.callLater(() => {
            if (row.page === "settings")
                root.island()?.openSettings(root)
            else if (row.page === "icons")
                root.island()?.editIcons("menu", root)
            else
                root.run(Array.from(row.run))
        })
    }

    Text {
        anchors.centerIn: parent
        scale: press.containsMouse ? 1.12 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        text: "\ue62a"
        color: root.theme.colors.text
        font.family: "JetBrainsMono NFP"
        font.pixelSize: 16
    }

    MouseArea {
        id: press
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggle()
    }

    ToolTip {
        popupType: Popup.Window
        y: parent.height + 12
        visible: press.containsMouse && !panel.visible
        delay: 300
        text: "Menu"
    }

    PopupWindow {
        id: panel

        property int target: 0
        property real open: target
        Behavior on open { NumberAnimation { duration: panel.target ? 430 : 220; easing.type: panel.target ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.25 } }
        onOpenChanged: if (open === 0 && target === 0) hide()
        onActiveChanged: if (!active && visible) root.close()

        readonly property real fillet: 18
        readonly property real head: root.bar.height
        readonly property real fullWidth: 262
        readonly property real fullHeight: head + 8 + root.rows.length * 40 + root.gap + 16

        // The ink's size as it pours; how far its foot still hangs; the drip that falls off it
        readonly property real w: root.logoX + 22 + (fullWidth - root.logoX - 22) * open
        readonly property real h: Math.max(1, head + (fullHeight - head) * open)
        property real sag: 0
        property real fall: 0

        width: fullWidth + 56
        height: fullHeight + 72

        SequentialAnimation {
            id: pour
            PropertyAction { target: panel; property: "sag"; value: 0 }
            PropertyAction { target: panel; property: "fall"; value: 0 }
            ParallelAnimation {
                SequentialAnimation {
                    PauseAnimation { duration: 110 }
                    NumberAnimation { target: panel; property: "sag"; to: 30; duration: 170; easing.type: Easing.OutQuad }
                    SpringAnimation { target: panel; property: "sag"; to: 0; spring: 2.6; damping: 0.16; epsilon: 0.2 }
                }
                SequentialAnimation {
                    PauseAnimation { duration: 270 }
                    NumberAnimation { target: panel; property: "fall"; from: 0; to: 1; duration: 430; easing.type: Easing.InQuad }
                }
            }
        }

        // A close that lands before the opening has moved leaves no change to react to
        Timer {
            running: panel.visible && panel.target === 0
            interval: 450
            onTriggered: panel.hide()
        }

        Shortcut { sequence: "Escape"; onActivated: root.close() }
        Shortcut { sequence: "Down"; onActivated: root.hover((root.at + 1) % root.rows.length) }
        Shortcut { sequence: "Up"; onActivated: root.hover((Math.max(0, root.at) + root.rows.length - 1) % root.rows.length) }
        Shortcut { sequences: ["Return", "Enter"]; onActivated: root.choose(root.at) }

        // ---- The ink, flush with the screen's corner; mirrored for a bar along the bottom ----
        Item {
            anchors.fill: parent
            transform: Scale { origin.y: panel.height / 2; yScale: root.low ? -1 : 1 }

            Shape {
                id: ink
                readonly property color tint: Qt.alpha(root.theme.popup.background, Math.max(root.theme.popup.background.a, root.theme.colors.background.hslLightness > 0.5 ? 0.98 : 0.96))
                readonly property real f: Math.min(panel.fillet, panel.h / 2)
                readonly property real r: Math.max(0, Math.min(30, panel.h - f, panel.w / 2))
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    fillColor: ink.tint
                    strokeWidth: -1
                    startX: 0
                    startY: 0
                    PathLine { x: panel.w + ink.f; y: 0 }
                    PathQuad { x: panel.w; y: ink.f; controlX: panel.w; controlY: 0 }
                    PathLine { x: panel.w; y: panel.h - ink.r }
                    PathQuad { x: panel.w - ink.r; y: panel.h; controlX: panel.w; controlY: panel.h }
                    // The foot hangs, heaviest in the middle, and wobbles until it settles
                    PathCubic {
                        x: ink.f; y: panel.h
                        control1X: panel.w * 0.72; control1Y: panel.h + panel.sag * 1.5
                        control2X: panel.w * 0.36; control2Y: panel.h + panel.sag * 0.4
                    }
                    // and it clings to the screen's edge on the way out
                    PathQuad { x: 0; y: panel.h + ink.f; controlX: 0; controlY: panel.h }
                    PathLine { x: 0; y: 0 }
                }
            }

            Rectangle {
                width: 13 - 5 * panel.fall
                height: width + 6 * panel.fall
                radius: width / 2
                x: panel.w * 0.62 - width / 2
                y: panel.h + 8 + 42 * panel.fall
                visible: panel.fall > 0 && panel.fall < 1 && panel.target === 1
                opacity: 1 - panel.fall * panel.fall
                color: ink.tint
            }
        }

        // ---- What floats on it ----
        Item {
            id: content
            y: root.low ? panel.height - height : 0
            width: panel.w
            height: panel.h
            clip: true

            // The logo again, where it was on the bar; it closes the menu
            Item {
                y: root.low ? content.height - height : 0
                width: parent.width
                height: panel.head

                Text {
                    x: root.logoX - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\ue62a"
                    color: root.theme.colors.accent
                    font.family: "JetBrainsMono NFP"
                    font.pixelSize: 17
                    rotation: 360 * panel.open
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.close()
                }
            }

            Item {
                x: 10
                y: (root.low ? content.height - panel.fullHeight + 12 : panel.head + 8)
                width: panel.fullWidth - 20
                height: root.rows.length * 40 + root.gap

                Rectangle {
                    y: root.blobTop
                    width: parent.width
                    height: Math.max(20, root.blobBottom - root.blobTop)
                    // Thinner while stretched, round again when it lands
                    radius: 18
                    scale: 1 - Math.min(0.07, Math.max(0, height - 36) / 600)
                    visible: root.at >= 0
                    color: root.theme.colors.accent
                }

                Rectangle {
                    x: 14
                    y: root.own.length * 40 + 7
                    width: parent.width - 28
                    height: 1
                    color: root.theme.colors.divider
                    opacity: Math.max(0, Math.min(1, panel.open * 2 - 1))
                }

                Repeater {
                    model: root.rows

                    Item {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property bool under: root.at === index
                        // Each line surfaces a moment after the one above it
                        readonly property real shown: Math.max(0, Math.min(1, (panel.open - 0.3 - index * 0.045) * 4))

                        x: -16 * (1 - shown)
                        y: root.rowY(index)
                        width: parent.width
                        height: 40
                        opacity: shown

                        ShortcutIcon {
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            theme: root.theme
                            size: 22
                            picture: row.modelData.icon ?? ""
                            symbol: row.modelData.glyph ?? ""
                            letters: row.modelData.text ?? ""
                            name: row.modelData.name ?? ""
                            nerd: row.modelData.nerd ?? false
                            tone: row.modelData.tone ?? ""
                            matched: store.matched
                            tint: row.under ? root.theme.colors.textOnAccent : root.theme.colors.accent
                            scale: row.under ? 1.15 : 1
                            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                        }
                        Text {
                            x: row.under ? 52 : 46
                            width: parent.width - 60
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.name ?? ""
                            color: row.under ? root.theme.colors.textOnAccent : root.theme.colors.text
                            font.family: root.theme.popup.font.family
                            font.pixelSize: 13
                            font.weight: row.under ? 600 : 400
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: 140 } }
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.hover(row.index)
                            onClicked: root.choose(row.index)
                        }
                    }
                }
            }
        }
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import Yasb
import Yasb.Bar
import "../Ink"
import Yasb.Common
import Yasb.Themes

// The tiling layout's icon. Its name slides out on hover, and for a few seconds after
// a change. Click for every layout; right click or scroll to step through them.
Item {
    id: root

    required property BarBase bar
    readonly property Theme theme: bar.theme
    readonly property string edge: bar.edge
    property bool side: false
    readonly property string screenKey: side ? "side" : "primary"
    readonly property string exe: "{{HOME_FWD}}/.config/yasb/yasb-panel.exe"
    readonly property string icon: state.data?.icon ?? "--"
    readonly property string layout: state.data?.layout ?? ""
    property string previous: ""
    readonly property bool open: area.containsMouse || hold.running

    implicitWidth: glyph.implicitWidth + 8 + drawer.width
    implicitHeight: glyph.implicitHeight

    onLayoutChanged: {
        if (previous !== "" && layout !== previous)
            hold.restart()
        if (layout !== "")
            previous = layout
    }

    Timer {
        id: hold
        interval: 3000
    }

    Process {
        id: state
        command: ["{{HOME_FWD}}/.config/yasb/yasb-query.exe", "layout", root.screenKey]
        format: "json"
        interval: 1000
    }

    Text {
        id: glyph

        x: 4
        anchors.verticalCenter: parent.verticalCenter
        text: root.icon
        scale: area.containsMouse ? 1.12 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        color: root.theme.colors.text
        font.family: "JetBrainsMono NFP"
        font.pixelSize: 17
    }

    Item {
        id: drawer

        x: glyph.x + glyph.implicitWidth
        height: parent.height
        width: root.open ? word.implicitWidth + 8 : 0
        clip: true

        Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

        Text {
            id: word

            x: 8
            anchors.verticalCenter: parent.verticalCenter
            text: root.layout
            color: root.theme.colors.text
            opacity: root.open ? 1 : 0
            font: glyph.font

            Behavior on opacity { NumberAnimation { duration: 200 } }
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => mouse.button === Qt.LeftButton ? root.togglePopup() : root.run(["layout-next", root.screenKey])
        onWheel: wheel => root.run([wheel.angleDelta.y > 0 ? "layout-previous" : "layout-next", root.screenKey])
    }

    Process { id: sender }
    Timer { id: after; interval: 200; onTriggered: state.run() }

    function run(args) {
        sender.command = [exe, ...args]
        sender.start()
        after.restart()
    }

    function togglePopup() {
        if (popup.visible) {
            popup.close()
        } else {
            popup.place(root, root.edge, root.bar.height - root.mapToItem(null, 0, 0).y - root.height, "center")
            popup.open()
        }
    }

    Component.onDestruction: popup.hide()

    Connections {
        target: root.Window.window
        function onVisibleChanged() {
            if (!root.Window.window?.visible)
                popup.hide()
        }
    }

    BackdropPopup {
        id: popup

        property real reveal: 0

        objectName: "menu"
        title: "Layouts"
        width: 324
        height: grid.implicitHeight + 24
        anchor: root
        theme: root.theme
        backdropItem: surface
        enter: NumberAnimation { target: popup; property: "reveal"; to: 1; duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        exit: NumberAnimation { target: popup; property: "reveal"; to: 0; duration: root.theme.popup.closeDuration; easing.type: Easing.InCubic }
        onVisibleChanged: if (!visible) reveal = 0

        // The drop-down hangs from the bar as one piece with it
        Ink {
                flipped: root.bar.edge === "bottom"
                tint: root.theme.popup.background
            x: surface.x - fillet
            y: surface.y
            width: surface.width + 2 * fillet
            height: surface.height
            opacity: surface.opacity
        }

        Rectangle {
            id: surface

            width: parent.width
            // Grows out from the bar; the contents fade in once there is room for them
            height: parent.height * (0.25 + 0.75 * popup.reveal)
            y: root.edge === "bottom" ? parent.height - height : 0
            clip: true
            color: "transparent"
            opacity: Math.min(1, popup.reveal * 2.5)

            Grid {
                opacity: Math.max(0, popup.reveal * 2 - 1)
                id: grid

                x: 12
                y: 12
                columns: 2
                spacing: 6

                Repeater {
                    // Astur's own cycle order, with its Material Design icons
                    model: [
                        { key: "dwindle", code: 0xF0574 }, { key: "master", code: 0xF06FD },
                        { key: "columns", code: 0xF056D }, { key: "rows", code: 0xF0729 },
                        { key: "grid", code: 0xF0570 }, { key: "monocle", code: 0xF0293 },
                        { key: "scrolling", code: 0xF056C }, { key: "scrolling_vertical", code: 0xF056F },
                        { key: "mosaic", code: 0xF056E }, { key: "floating", code: 0xF05B2 }
                    ]

                    Rectangle {
                        id: tile

                        required property var modelData
                        readonly property string name: modelData.key.replace("_", " ")
                        readonly property bool chosen: root.layout === name

                        width: 147
                        height: 36
                        radius: 10
                        color: chosen ? root.theme.colors.accent : over.containsMouse ? root.theme.colors.hover : root.theme.colors.card

                        Text {
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: String.fromCodePoint(tile.modelData.code)
                            font.family: "JetBrainsMono NFP"
                            font.pixelSize: 16
                            color: tile.chosen ? root.theme.colors.textOnAccent : root.theme.colors.accent
                        }
                        Text {
                            x: 34
                            anchors.verticalCenter: parent.verticalCenter
                            text: tile.name.charAt(0).toUpperCase() + tile.name.slice(1)
                            font.family: root.theme.popup.font.family
                            font.pixelSize: 12
                            color: tile.chosen ? root.theme.colors.textOnAccent : root.theme.colors.text
                        }
                        MouseArea {
                            id: over
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.run(["layout-set", root.screenKey, tile.modelData.key])
                                popup.close()
                            }
                        }
                    }
                }
            }
        }
    }
}

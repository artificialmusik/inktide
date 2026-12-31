import QtQuick
import QtQuick.Controls
import Yasb
import Yasb.Bar
import "../Shortcuts"

// The app shortcuts on the bar. Right-click any of them to add, remove or reorder.
Item {
    id: root

    required property BarBase bar
    readonly property var theme: bar.theme
    readonly property var apps: store.items("bar")

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    function island() {
        for (const slot of bar.slots)
            for (const child of slot.content.children)
                if (child.modelData?.name === "Island")
                    return child.item
        return null
    }

    function edit() { island()?.editIcons("bar", root) }
    function reloadShortcuts() { store.load() }

    ShortcutStore { id: store }

    Process {
        id: launcher
    }

    Row {
        id: row

        height: parent.height
        spacing: 4

        Repeater {
            model: root.apps

            delegate: Item {
                id: app
                required property var modelData

                width: 24
                height: row.height

                ShortcutIcon {
                    anchors.centerIn: parent
                    size: app.modelData.icon ? 16 : 22
                    theme: root.theme
                    picture: app.modelData.icon ?? ""
                    symbol: app.modelData.glyph ?? ""
                    letters: app.modelData.text ?? ""
                    name: app.modelData.name
                    nerd: !!app.modelData.nerd
                    tint: root.theme.colors.text
                    tone: app.modelData.tone ?? ""
                    matched: store.matched
                    opacity: press.containsMouse ? 1 : 0.75
                    scale: press.containsMouse ? 1.12 : 1
                    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                }

                MouseArea {
                    id: press

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            root.edit()
                        } else {
                            launcher.command = Array.from(app.modelData.run)
                            launcher.start()
                        }
                    }
                }

                // Below the bar, so it never sits under the pointer and swallows the click
                ToolTip {
                    popupType: Popup.Window
                    y: parent.height + 12
                    visible: press.containsMouse
                    delay: 300
                    text: app.modelData.name
                }
            }
        }

        // With nothing in the set there is still a way back in
        Item {
            visible: root.apps.length === 0
            width: 24
            height: row.height

            Text {
                anchors.centerIn: parent
                text: "+"
                color: root.theme.colors.text
                opacity: empty.containsMouse ? 1 : 0.6
                font.pixelSize: 16
            }
            MouseArea {
                id: empty
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.edit()
            }
        }
    }
}

import QtQuick
import QtQuick.Controls
import Yasb
import Yasb.Bar

Item {
    id: root

    required property BarBase bar
    readonly property var theme: bar.theme
    readonly property var apps: [
        { icon: "\uf121", name: "OpenCode", command: ["cmd", "/c", "start", "", "shell:AppsFolder\\ai.opencode.desktop"] },
        { icon: "T3", name: "T3 Code", command: ["cmd", "/c", "start", "", "shell:AppsFolder\\com.t3tools.t3code"] },
    ]

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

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
                required property var modelData

                width: 24
                height: row.height

                Text {
                    anchors.centerIn: parent
                    text: parent.modelData.icon
                    color: root.theme.colors.text
                    opacity: press.containsMouse ? 1 : 0.75
                    scale: press.containsMouse ? 1.12 : 1
                    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                    font.family: "JetBrainsMono NFP"
                    font.pixelSize: 15
                }

                MouseArea {
                    id: press

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        launcher.command = parent.modelData.command
                        launcher.start()
                    }
                }

                // Below the bar, so it never sits under the pointer and swallows the click
                ToolTip {
                    popupType: Popup.Window
                    y: parent.height + 12
                    visible: press.containsMouse
                    delay: 300
                    text: modelData.name
                }
            }
        }
    }
}

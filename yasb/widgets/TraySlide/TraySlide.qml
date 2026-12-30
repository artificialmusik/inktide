pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Yasb
import Yasb.Bar

// The system tray, sliding out along the bar. Point at the arrow to open it; click the arrow to
// keep it open. Alt-click an icon to keep that one always out.
Item {
    id: root

    required property BarBase bar
    readonly property var theme: bar.theme
    property bool pinned: false
    property bool wanted: false
    property real open: wanted || pinned || tray.menuOpen ? 1 : 0
    Behavior on open { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

    readonly property string pinFile: FileStore.dataPath(root, "tray-pinned")
    Component.onCompleted: pinned = FileStore.exists(pinFile) && FileStore.read(pinFile) === "1"

    implicitWidth: row.implicitWidth
    implicitHeight: 28

    SystrayModel {
        id: tray
        screenName: root.bar.screenName
        useHook: true
    }

    component Icon: Item {
        id: button

        required property int iconId
        required property string tip
        required property string source

        width: 26
        height: parent ? parent.height : 28    // centred, whatever height the bar gives

        Rectangle {
            anchors.centerIn: parent
            width: 24
            height: 24
            radius: 6
            color: over.containsMouse ? root.theme.colors.hover : "transparent"
        }
        Image {
            anchors.centerIn: parent
            width: 16
            height: 16
            sourceSize: Qt.size(32, 32)
            source: button.source
            scale: over.containsMouse ? 1.15 : 1
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        }
        MouseArea {
            id: over
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.LeftButton && (mouse.modifiers & Qt.AltModifier))
                    tray.togglePinned(button.iconId)
                else
                    tray.click(button.iconId, mouse.button)
            }
            onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) tray.doubleClick(button.iconId) }
        }
        ToolTip {
            popupType: Popup.Window
            y: root.bar.edge === "bottom" ? -implicitHeight - 4 : button.height + 10
            visible: over.containsMouse && button.tip !== ""
            delay: 400
            text: button.tip
        }
    }

    Row {
        id: row
        height: parent.height

        // The folded icons
        Item {
            height: parent.height
            width: Math.ceil(folded.implicitWidth * root.open)
            clip: true
            opacity: root.open

            Row {
                id: folded
                anchors.right: parent.right
                height: parent.height
                Repeater {
                    model: tray.unpinnedIcons
                    Icon {}
                }
            }
        }

        // Icons kept out
        Repeater {
            model: tray.pinnedIcons
            Icon {}
        }

        Item {
            width: 20
            height: parent.height
            Text {
                anchors.centerIn: parent
                text: "\udb80\udd41"
                rotation: root.open * 180
                color: root.pinned ? root.theme.colors.accent : root.theme.colors.text
                opacity: arrow.containsMouse || root.pinned ? 1 : 0.55
                font.family: "JetBrainsMono NFP"
                font.pixelSize: 16
            }
            MouseArea {
                id: arrow
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.wanted = true
                onClicked: {
                    root.pinned = !root.pinned
                    FileStore.write(root.pinFile, root.pinned ? "1" : "0")
                }
            }
        }
    }

    HoverHandler {
        onHoveredChanged: hovered ? leave.stop() : leave.restart()
    }
    Timer {
        id: leave
        interval: 900
        onTriggered: root.wanted = false
    }
}

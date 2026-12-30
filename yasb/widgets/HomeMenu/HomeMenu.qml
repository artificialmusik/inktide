import QtQuick
import QtQuick.Controls
import Yasb
import Yasb.Bar

Item {
    id: root

    required property BarBase bar
    readonly property var theme: bar.theme

    property real closedAt: 0

    implicitWidth: 24
    implicitHeight: 20

    function open(command) {
        launcher.command = command
        launcher.start()
    }

    Process {
        id: launcher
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
        // Held a little in from the screen's edge; any closer and it flips onto the next monitor
        // The press itself may already have closed the menu, so a close a moment ago counts as open
        property bool wasOpen: false
        onPressed: wasOpen = menu.visible || Date.now() - root.closedAt < 400
        onClicked: wasOpen ? menu.close() : menu.popup(8, root.height + 6)
    }

    ToolTip {
        popupType: Popup.Window
        y: parent.height + 12
        visible: press.containsMouse && !menu.visible
        delay: 300
        text: "Menu"
    }

    Menu {
        id: menu

        onClosed: root.closedAt = Date.now()

        popupType: Popup.Window

        MenuItem {
            text: "About this PC"
            onTriggered: root.open(["cmd", "/c", "start", "ms-settings:about"])
        }
        MenuItem {
            text: "System settings"
            onTriggered: root.open(["cmd", "/c", "start", "ms-settings:"])
        }
        MenuItem {
            text: "Task Manager"
            onTriggered: root.open(["taskmgr.exe"])
        }
        MenuItem {
            text: "User home"
            onTriggered: root.open(["explorer.exe", "{{HOME_ESC}}"])
        }
        MenuItem {
            text: "Downloads"
            onTriggered: root.open(["explorer.exe", "{{HOME_ESC}}\\Downloads"])
        }
        MenuItem {
            text: "Documents"
            onTriggered: root.open(["explorer.exe", "{{HOME_ESC}}\\Documents"])
        }
        MenuItem {
            text: "Pictures"
            onTriggered: root.open(["explorer.exe", "{{HOME_ESC}}\\Pictures"])
        }
        MenuItem {
            text: "Lock"
            onTriggered: root.open(["rundll32.exe", "user32.dll,LockWorkStation"])
        }
    }
}

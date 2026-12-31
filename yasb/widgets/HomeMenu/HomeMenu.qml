import QtQuick
import QtQuick.Controls
import QtQml.Models
import Yasb
import Yasb.Bar
import "../Shortcuts"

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

    function island() {
        for (const slot of bar.slots)
            for (const child of slot.content.children)
                if (child.modelData?.name === "Island")
                    return child.item
        return null
    }

    function reloadShortcuts() { store.load() }

    // What the menu lists; change it from "Edit shortcuts"
    ShortcutStore { id: store }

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

        Instantiator {
            model: store.items("menu")
            delegate: MenuItem {
                required property var modelData
                text: modelData.name
                onTriggered: root.open(Array.from(modelData.run))
            }
            onObjectAdded: (index, object) => menu.insertItem(index, object)
            onObjectRemoved: (index, object) => menu.removeItem(object)
        }
        MenuSeparator {}
        MenuItem {
            text: "Settings\u2026"
            onTriggered: root.island()?.openSettings(root)
        }
        MenuItem {
            text: "Edit shortcuts\u2026"
            onTriggered: root.island()?.editIcons("menu", root)
        }
    }
}

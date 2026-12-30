import QtQuick
import Yasb.Widgets

// YASB's PowerMenu with the same hover lift as the other items, and buttons that arrive one after another
PowerMenu {
    id: menu

    implicitWidth: 24
    scale: hover.hovered ? 1.12 : 1
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    onOpenedChanged: if (opened) Qt.callLater(unfold)

    function buttons(item, found) {
        for (const child of item.children) {
            if (child.objectName.startsWith("power-"))
                found.push(child)
            else
                buttons(child, found)
        }
        return found
    }

    function unfold() {
        if (!opened)
            return
        buttons(opened.contentItem, []).forEach((button, index) => {
            button.opacity = 0
            button.scale = 0.5
            arrive.createObject(button, { button: button, wait: 80 + index * 90 }).start()
        })
    }

    Component {
        id: arrive

        SequentialAnimation {
            required property Item button
            required property int wait

            PauseAnimation { duration: wait }
            ParallelAnimation {
                NumberAnimation { target: button; property: "opacity"; to: 1; duration: 180 }
                NumberAnimation { target: button; property: "scale"; to: 1; duration: 320; easing.type: Easing.OutBack }
            }
        }
    }

    HoverHandler {
        id: hover
    }
}

import QtQuick
import Yasb.Widgets

// Windows and app updates as an accented icon, shown only while there are some
Updates {
    id: updates

    implicitWidth: shown ? 24 : 0

    scale: hover.hovered ? 1.12 : 1
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    onTextChanged: if (shown) nudge.restart()

    HoverHandler {
        id: hover
    }

    settings {
        // No number on the bar: the label is only watched for changes, and hidden below
        label: "{count}"
        textColor: updates.theme.colors.accent
        // Wide enough that names and versions are not cut off
        popupWidth: 620
        maxListHeight: 720
    }

    function findByName(item, name) {
        for (const child of item.children) {
            if (child.objectName === name)
                return child
            const inner = findByName(child, name)
            if (inner)
                return inner
        }
        return null
    }
    Component.onCompleted: {
        const label = findByName(updates, "label")
        if (label)
            label.visible = false
    }

    // The icon dips when the count changes
    SequentialAnimation {
        id: nudge
        NumberAnimation { target: drop; property: "y"; to: 3; duration: 140; easing.type: Easing.OutCubic }
        NumberAnimation { target: drop; property: "y"; to: 0; duration: 260; easing.type: Easing.OutBounce }
    }
    transform: Translate { id: drop }
}

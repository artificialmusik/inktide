import QtQuick
import Yasb.Widgets

// YASB's Volume, showing its level, red while muted, with the same hover lift as the other items
Volume {
    id: root

    scale: hover.hovered ? 1.12 : 1
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    settings {
        label: "{level}"
        textColor: root.text === settings.mutedText ? theme.colors.critical : theme.colors.text
    }

    HoverHandler {
        id: hover
    }
}

import QtQuick
import Yasb.Widgets

// Do not disturb; lit in the accent colour while on
Dnd {
    implicitWidth: 24
    scale: hover.hovered ? 1.12 : 1
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    HoverHandler {
        id: hover
    }
}
